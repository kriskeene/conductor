# frozen_string_literal: true

require_relative "task_fallback"

module Conductor
  # Resolve a structured task assessment using reviewed metadata. The coordinator
  # interprets the user's work. This module never invokes a client or a model.
  class TaskRouting
    include TaskFallback

    PATH = ".conductor/routing.yaml"
    SCHEMA = ROOT.join("schema/routing.schema.json")
    CLIENTS = %w[codex claude].freeze
    # Unrecognized families still work through an exact session definition.
    CLAUDE_ALIASES = %w[opus sonnet haiku fable].freeze
    attr_reader :tasks

    def self.load(path = ROOT.join(PATH))
      new(Conductor.load_config(Conductor.read(path)))
    end

    def self.schema
      @schema ||= Conductor.compile_schema(SCHEMA)
    end

    def initialize(config)
      check!(self.class.schema, config)
      @tasks = config.fetch("tasks")
      @catalogs = config.fetch("catalogs")
      @fallbacks = config.fetch("fallbacks", {})
      CLIENTS.each do |client|
        validate_models!(client, @catalogs.fetch(client))
        validate_fallbacks!(client, @catalogs.fetch(client))
        tasks.each_key { |task| select(client: client, task: task) }
      end
    end

    def select(client:, task:, family: nil, model: nil, version: nil, effort: nil, reason: nil, inventory: nil)
      raise ArgumentError, "unknown client #{client}" unless CLIENTS.include?(client)
      raise ArgumentError, "unknown task #{task}" unless tasks.key?(task)
      raise ArgumentError, "expected a nonblank reason" if reason && reason.strip.empty?

      choice = tasks.fetch(task).fetch(client)
      known = @catalogs.fetch(client)
      available = inventory ? inventory_models(client, inventory) : known
      if version
        unless self.class.schema.ref("#/$defs/model/properties/version").valid?(version)
          raise ArgumentError, "expected a numeric version with no leading zeros, such as 6 or 6.10"
        end
        version = Gem::Version.new(version)
      end

      # Restating the chosen family does not authorize a version change.
      pin = choice["model"]
      use_default = !model && !version && (!family || family == choice["family"])
      if use_default
        model = pin
        family = choice.fetch("family")
      end
      if model
        source = inventory ? "inventory" : "policy catalog"
        requested = available[model] || raise(ArgumentError, "#{model} is absent from the #{client} #{source}")
        family ||= requested.fetch("family")
      end
      family ||= choice.fetch("family")
      effort ||= choice.fetch("effort")
      candidates = available.select do |id, item|
        item["family"] == family && item["efforts"].include?(effort) &&
          (!model || model == id) && (!version || version == release(item))
      end
      if candidates.empty?
        raise ArgumentError, "no compatible #{client} model for #{task} (#{family}, #{effort}) with these constraints"
      end

      id, item = candidates.max_by { |_, row| release(row) }
      newest_id, newest = known.merge(available).select { |_, row| row["family"] == family }
                                .max_by { |_, row| release(row) }
      pinned = !!(model || version)
      # A pin's rationale only justifies that particular release.
      policy_reason = choice["reason"] if use_default || id == pin
      explanation = [reason, policy_reason].compact.uniq
      explanation << tasks.fetch(task).fetch("when") if explanation.empty?
      older = release(item) < release(newest)
      if older
        if pinned
          raise ArgumentError, "selecting #{id} over #{newest_id} requires a reason" unless reason || policy_reason
          explanation << "Explicit older release in place of #{newest_id}."
        else
          constraint = available.key?(newest_id) ? "lacks #{effort} effort" : "is absent from the inventory"
          explanation << "#{newest_id} #{constraint}. #{id} is the newest eligible release."
        end
      else
        explanation << "Newest compatible #{family} release in the supplied catalog."
      end
      result = {
        "client" => client, "task" => task, "family" => family, "model" => id,
        "version" => item.fetch("version"), "effort" => effort, "pinned" => pinned,
        "requires_exact" => pinned || older || (client == "claude" && !CLAUDE_ALIASES.include?(family)),
        "source" => inventory ? "inventory" : "policy",
        "reason" => explanation.map { |text| text.strip.sub(/(?<![.!?])\z/, ".") }.join(" ")
      }
      if pin && pin != id
        result["displaced_pin"] = choice.slice("family", "model", "reason")
                                        .merge("version" => known.fetch(pin).fetch("version"))
      end
      result
    end

    private

    def check!(schema, data)
      error = schema.validate(data).first
      raise ArgumentError, "routing #{error['data_pointer']}: #{error['error']}" if error
    end

    def release(item)
      Gem::Version.new(item.fetch("version"))
    end

    def validate_models!(client, models)
      other = @catalogs.fetch((CLIENTS - [client]).first)
      versions = {}
      models.each do |id, item|
        if other.key?(id) || (client == "claude" ? !id.start_with?("claude-") : id.downcase.start_with?("claude-"))
          raise ArgumentError, "#{id} does not belong to #{client}"
        end
        if client == "claude" && item["efforts"].include?("ultra")
          raise ArgumentError, "Claude Code does not accept ultra effort"
        end
        key = [item.fetch("family"), release(item).canonical_segments]
        raise ArgumentError, "ambiguous #{client} releases #{versions[key]} and #{id}" if versions.key?(key)

        versions[key] = id
      end
    end

    def inventory_models(client, path)
      inventory = Conductor.load_config(Conductor.read(path))
      unless inventory.is_a?(Hash) && inventory.size == 2 && inventory.key?("models") && inventory["client"] == client
        raise ArgumentError, "expected client #{client} and models in inventory"
      end
      models = inventory.fetch("models")
      check!(self.class.schema.ref("#/$defs/catalog"), models)
      known = @catalogs.fetch(client)
      models.each do |id, item|
        original = known[id]
        next unless original

        if original["family"] != item["family"] || release(original) != release(item)
          raise ArgumentError, "inventory changes the family or version of #{id}"
        end
        unless (item.fetch("efforts") - original.fetch("efforts")).empty?
          raise ArgumentError, "inventory widens the allowed efforts of #{id}"
        end
      end
      validate_models!(client, known.merge(models))
      models
    end
  end
end
