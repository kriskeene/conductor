#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "pathname"
require "yaml"

begin
  gem "json_schemer", "= 2.5.0"
  require "json_schemer"
rescue LoadError
  abort "Install the schema validator with gem install json_schemer -v 2.5.0"
end

module Conductor
  ROOT = Pathname(__dir__).parent.realpath
  SCHEMA_PATH = ROOT.join("schema/conductor.schema.json")
  CLAUDE_PATH = ".conductor/providers/claude.yaml"
  CLAUDE_SCHEMA_PATH = ROOT.join("schema/claude-provider.schema.json")

  module_function

  # Read as UTF-8 whatever the locale, so results do not depend on LANG.
  def read(path)
    Pathname(path).read(encoding: "UTF-8")
  end

  def load_config(source)
    # safe_load alone would ignore extra documents and overwrite duplicate keys.
    stream = YAML.parse_stream(source)
    raise ArgumentError, "expected one YAML document" unless stream.children.one?

    stream.each do |node|
      raise ArgumentError, "explicit YAML tags are unsupported" if node.respond_to?(:tag) && node.tag
      next unless node.is_a?(Psych::Nodes::Mapping)

      keys = {}
      node.children.each_slice(2) do |key, _|
        unless key.is_a?(Psych::Nodes::Scalar) && key.value != "<<"
          raise ArgumentError, "expected a scalar key, without YAML merges"
        end
        raise ArgumentError, "duplicate key #{key.value} at line #{key.start_line + 1}" if keys[key.value]

        keys[key.value] = true
      end
    end
    YAML.safe_load(source, permitted_classes: [], aliases: false)
  rescue Psych::Exception => e
    raise ArgumentError, "invalid YAML: #{e.message}"
  end

  def compile_schema(path)
    definition = JSON.parse(read(path))
    raise ArgumentError, "invalid JSON Schema" unless JSONSchemer.valid_schema?(definition)

    JSONSchemer.schema(definition)
  end

  def schema
    @schema ||= compile_schema(SCHEMA_PATH)
  end

  def claude_schema
    unless CLAUDE_SCHEMA_PATH.file?
      raise ArgumentError, "#{CLAUDE_PATH} needs schema/claude-provider.schema.json. " \
                           "Copy the schema, or delete the mapping to stay Codex-only."
    end

    @claude_schema ||= compile_schema(CLAUDE_SCHEMA_PATH)
  end

  # The Claude mapping is optional. A repository without the file stays
  # Codex-only. A file that is present must hold a mapping.
  def load_claude(root: ROOT)
    path = root.join(CLAUDE_PATH)
    return nil unless path.exist? || path.symlink?
    raise ArgumentError, "expected a regular file at #{CLAUDE_PATH}" unless path.file? && path.realpath == path

    mapping = begin
      load_config(read(path))
    rescue ArgumentError => e
      raise ArgumentError, "#{CLAUDE_PATH}: #{e.message}"
    end
    raise ArgumentError, "#{CLAUDE_PATH}: expected a mapping" unless mapping.is_a?(Hash)

    mapping
  end

  def validate!(data, root: ROOT)
    error = schema.validate(data).first
    raise ArgumentError, "schema #{error['data_pointer']}: #{error['error']}" if error

    profiles = data.fetch("model_policy").fetch("profiles")
    profiles.each do |name, profile|
      if profile["model"] == profile["fallback_model"]
        raise ArgumentError, "#{name} fallback must differ from the primary"
      end
    end

    agents = data.fetch("agents")
    ids = agents.map { |agent| agent.fetch("id") }
    raise ArgumentError, "duplicate agent IDs" unless ids.uniq == ids

    entry = data.fetch("orchestration").fetch("default_entry_agent")
    owner = agents.find { |agent| agent["id"] == entry }
    raise ArgumentError, "missing entry agent #{entry}" unless owner

    specialists = ids - [entry]
    unless owner.fetch("delegates_to").sort == specialists.sort
      raise ArgumentError, "#{entry} must delegate to exactly the registered specialists"
    end

    agents.each do |agent|
      id = agent.fetch("id")
      raise ArgumentError, "unknown profile for #{id}" unless profiles.key?(agent["profile"])

      path = root.join(".conductor/agents/#{id}.md")
      unless path == root.join(agent["persona_file"]) && path.file? && path.realpath == path
        raise ArgumentError, "expected a regular persona file at .conductor/agents/#{id}.md"
      end
    end

    data.fetch("workflows").each do |name, steps|
      unless steps.first == entry && steps.last == entry
        raise ArgumentError, "workflow #{name} must start and finish with #{entry}"
      end
      unknown = steps[1...-1] - specialists
      raise ArgumentError, "invalid specialists in #{name}: #{unknown.join(', ')}" unless unknown.empty?
    end

    targets = data.fetch("routing_rules").map { |rule| rule.fetch("send_to") }
    unless targets.uniq.sort == specialists.sort
      raise ArgumentError, "routing rules must cover exactly the registered specialists"
    end
  end

  # Call after validate!. Checks the Claude mapping against the contract.
  def validate_claude!(claude, data)
    error = claude_schema.validate(claude).first
    raise ArgumentError, "claude schema #{error['data_pointer']}: #{error['error']}" if error

    contract_profiles = data.fetch("model_policy").fetch("profiles")
    profiles = claude.fetch("profiles")
    unless profiles.keys.sort == contract_profiles.keys.sort
      raise ArgumentError, "claude profiles must match the contract profiles"
    end

    # A provider mapping never borrows a model from another provider's mapping.
    other_models = contract_profiles.values.flat_map { |profile| profile.values_at("model", "fallback_model") }
    profiles.each do |name, profile|
      models = profile.values_at("model", "fallback_model")
      raise ArgumentError, "claude #{name} fallback must differ from the primary" if models.uniq.one?
      unless (models & other_models).empty?
        raise ArgumentError, "claude #{name} must not reuse a model from conductor.yaml"
      end
    end

    ids = data.fetch("agents").map { |agent| agent.fetch("id") }
    tools = claude.fetch("agent_tools")
    unless tools.keys.sort == ids.sort
      raise ArgumentError, "claude agent_tools must cover exactly the registered agents"
    end

    entry = data.fetch("orchestration").fetch("default_entry_agent")
    unless tools.fetch(entry) == "read_only"
      raise ArgumentError, "#{entry} must use the read_only tool profile"
    end
  end

  def route_table(data, profiles = data.fetch("model_policy").fetch("profiles"))
    groups = data.fetch("agents").group_by { |agent| agent.fetch("profile") }
    rows = ["| Profile | Roles | Primary | Manual fallback | Effort |", "| --- | --- | --- | --- | --- |"]
    profiles.each do |name, profile|
      roles = groups.fetch(name, []).map { |agent| agent.fetch("id") }
      cells = [name, roles.join(", "), *profile.values_at("model", "fallback_model", "reasoning_effort")]
      rows << "| #{cells.join(' | ')} |"
    end
    rows.join("\n")
  end
end

require_relative "task_routing"

if __FILE__ == $PROGRAM_NAME
  unless [[], ["--routes"], ["--claude-routes"]].include?(ARGV)
    abort "Usage: ruby scripts/validate_conductor.rb [--routes | --claude-routes]"
  end

  begin
    data = Conductor.load_config(Conductor.read(Conductor::ROOT.join("conductor.yaml")))
    Conductor.validate!(data)
    routing = Conductor::ROOT.join(Conductor::TaskRouting::PATH)
    task_policy = Conductor::TaskRouting.load(routing) if routing.exist? || routing.symlink?
    claude = Conductor.load_claude
    Conductor.validate_claude!(claude, data) if claude

    case ARGV.first
    when "--routes"
      puts Conductor.route_table(data)
    when "--claude-routes"
      raise ArgumentError, "#{Conductor::CLAUDE_PATH} is missing" unless claude

      puts Conductor.route_table(data, claude.fetch("profiles"))
    else
      puts "OK: schema and repository references are valid"
      puts "OK: Claude provider mapping is valid" if claude
      puts "OK: task routing policy is valid" if task_policy
    end
  rescue ArgumentError, JSON::ParserError, SystemCallError, JSONSchemer::UnknownRef,
         JSONSchemer::InvalidRefPointer, JSONSchemer::InvalidRefResolution => e
    abort "ERROR: #{e.message}"
  end
end
