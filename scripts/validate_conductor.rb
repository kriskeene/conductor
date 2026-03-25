#!/usr/bin/env ruby
# frozen_string_literal: true

require "pathname"
require "yaml"

ROOT = Pathname(__dir__).parent
CONFIG_PATH = ROOT.join("conductor.yaml")

def fail!(message)
  warn("ERROR: #{message}")
  exit(1)
end

def require_hash!(value, label)
  fail!("#{label} must be a mapping") unless value.is_a?(Hash)
end

def require_array!(value, label)
  fail!("#{label} must be a list") unless value.is_a?(Array)
end

fail!("conductor.yaml not found") unless CONFIG_PATH.exist?

data = YAML.safe_load(CONFIG_PATH.read, permitted_classes: [], aliases: false)
require_hash!(data, "conductor.yaml")

%w[version orchestration agents workflows routing_rules coordination_rules].each do |key|
  fail!("missing top-level key: #{key}") unless data.key?(key)
end

orchestration = data["orchestration"]
require_hash!(orchestration, "orchestration")
%w[name purpose default_entry_agent runtime_status].each do |key|
  value = orchestration[key]
  fail!("missing orchestration.#{key}") if value.nil? || value.to_s.strip.empty?
end

agents = data["agents"]
require_array!(agents, "agents")
agent_ids = agents.map { |agent| agent["id"] }
fail!("agents contains duplicate ids") unless agent_ids.uniq.length == agent_ids.length

agents.each_with_index do |agent, index|
  require_hash!(agent, "agents[#{index}]")
  %w[id type model fallback_model reasoning_effort persona_file].each do |key|
    value = agent[key]
    fail!("agent missing required key: #{key}") if value.nil? || value.to_s.strip.empty?
  end

  persona_path = ROOT.join(agent["persona_file"])
  fail!("missing persona file: #{agent['persona_file']}") unless persona_path.exist?

  delegates = agent["delegates_to"] || []
  require_array!(delegates, "delegates_to for #{agent['id']}") unless delegates.is_a?(Array)
  delegates.each do |delegate|
    fail!("agent #{agent['id']} delegates to unknown agent: #{delegate}") unless agent_ids.include?(delegate)
  end
end

default_entry = orchestration["default_entry_agent"]
fail!("default_entry_agent references unknown agent: #{default_entry}") unless agent_ids.include?(default_entry)

workflows = data["workflows"]
require_hash!(workflows, "workflows")
workflows.each do |name, steps|
  require_array!(steps, "workflow #{name}")
  fail!("workflow #{name} has no steps") if steps.empty?
  steps.each do |step|
    fail!("workflow #{name} references unknown agent: #{step}") unless agent_ids.include?(step)
  end
end

routing_rules = data["routing_rules"]
require_array!(routing_rules, "routing_rules")
routing_rules.each_with_index do |rule, index|
  require_hash!(rule, "routing_rules[#{index}]")
  target = rule["send_to"]
  fail!("routing rule missing send_to") if target.nil? || target.to_s.strip.empty?
  fail!("routing rule references unknown agent: #{target}") unless agent_ids.include?(target)
end

coordination_rules = data["coordination_rules"]
require_array!(coordination_rules, "coordination_rules")
coordination_rules.each_with_index do |note, index|
  fail!("coordination_rules[#{index}] is empty") if note.to_s.strip.empty?
end

puts("OK: conductor.yaml is internally consistent")
