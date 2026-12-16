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

  module_function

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

  def schema
    @schema ||= begin
      definition = JSON.parse(SCHEMA_PATH.read)
      raise ArgumentError, "invalid JSON Schema" unless JSONSchemer.valid_schema?(definition)

      JSONSchemer.schema(definition)
    end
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

  def route_table(data)
    groups = data.fetch("agents").group_by { |agent| agent.fetch("profile") }
    rows = ["| Profile | Roles | Primary | Manual fallback | Effort |", "| --- | --- | --- | --- | --- |"]
    data.fetch("model_policy").fetch("profiles").each do |name, profile|
      roles = groups.fetch(name, []).map { |agent| agent.fetch("id") }
      cells = [name, roles.join(", "), *profile.values_at("model", "fallback_model", "reasoning_effort")]
      rows << "| #{cells.join(' | ')} |"
    end
    rows.join("\n")
  end
end

if __FILE__ == $PROGRAM_NAME
  abort "Usage: ruby scripts/validate_conductor.rb [--routes]" unless ARGV.empty? || ARGV == ["--routes"]

  begin
    data = Conductor.load_config(Conductor::ROOT.join("conductor.yaml").read)
    Conductor.validate!(data)
    puts(ARGV.empty? ? "OK: schema and repository references are valid" : Conductor.route_table(data))
  rescue ArgumentError, JSON::ParserError, SystemCallError, JSONSchemer::UnknownRef,
         JSONSchemer::InvalidRefPointer, JSONSchemer::InvalidRefResolution => e
    abort "ERROR: #{e.message}"
  end
end
