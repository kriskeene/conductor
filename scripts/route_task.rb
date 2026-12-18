#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "validate_conductor"

module Conductor
  module RouteTask
    FLAGS = %w[client role task family model version effort reason inventory policy fallback-from].freeze
    SWITCHES = %w[claude-agents claude-session].freeze
    USAGE = "ruby scripts/route_task.rb --client codex|claude --role ROLE --task TASK " \
            "[--family NAME] [--model ID] [--version VERSION] [--effort LEVEL] [--reason TEXT] " \
            "[--inventory FILE] [--policy FILE] [--fallback-from ID] [--claude-agents | --claude-session]"
    module_function

    def parse(args)
      options = {}
      until args.empty?
        flag = args.shift
        key = flag.delete_prefix("--")
        unless flag.start_with?("--") && (FLAGS.include?(key) || SWITCHES.include?(key)) && !options.key?(key)
          raise ArgumentError, "unknown or repeated option #{flag}. Usage: #{USAGE}"
        end
        value = SWITCHES.include?(key) ? true : args.shift
        if !value || (value.is_a?(String) && (value.start_with?("--") || value.strip.empty?))
          raise ArgumentError, "missing value for #{flag}"
        end
        options[key] = value
      end
      raise ArgumentError, "Usage: #{USAGE}" unless (%w[client role task] - options.keys).empty?

      options
    end

    # Every Claude output describes a fresh delegation. Refuse drift, including
    # an active startup fallback. Validate disk against the repository policy
    # before rendering any one-off policy in memory.
    def checked_definitions(data, mapping)
      require_relative "generate_claude_agents"
      expected = ClaudeAgents.definitions(data, mapping)
      problems = ClaudeAgents.drift(expected)
      unless problems.empty?
        raise ArgumentError, "Claude task routing suspended. Check for active startup fallback or drift.\n" \
                             "#{ClaudeAgents.explain(problems)}"
      end
      expected
    end

    def session_agents(data, mapping, expected, result, policy, dedicated:)
      owner = ClaudeAgents.entry(data)
      specialist = ClaudeAgents.native_name(result.fetch("role"), owner)
      coordinator = data.fetch("agents").find { |agent| agent["id"] == owner }
      if dedicated
        # The model override applies to every subagent in the process.
        # Limit the coordinator's Agent tool to this single specialist.
        coordinator = coordinator.merge("delegates_to" => [result.fetch("role")])
      end
      lead = ClaudeAgents.render(coordinator, data, mapping, ROOT, [], routing: policy, dedicated: dedicated)
      worker = expected.fetch("#{ClaudeAgents::OUTPUT_DIR}/#{specialist}.md")
      { owner => lead, specialist => worker }.to_h do |name, content|
        _, header, prompt = content.split(/^---\n/, 3)
        fields = Conductor.load_config(header)
        fields.delete("name")
        # Keep Agent(a, b, ...) as one entry in the tools array.
        fields["tools"] = fields["tools"].split(/, (?![^()]*\))/)
        if name == specialist
          fields.merge!(result.slice("model", "effort"))
        else
          # Do not start the coordinator on the very model the operator
          # declared unavailable. Never infer a second or unrelated switch.
          if fields.fetch("model") == result["fallback_from"]
            alternate = mapping.fetch("profiles").fetch(coordinator.fetch("profile")).fetch("fallback_model")
            unless alternate == result.fetch("model")
              raise ArgumentError, "task alternate differs from the coordinator fallback. Choose a compatible policy."
            end

            fields["model"] = alternate
            prompt += "\nThe operator selected `#{alternate}` for both roles. No further fallback is available.\n"
          end
          prompt += "\n### Session pin\n\nFor this task, use `#{specialist}` with its session definition " \
                    "(`#{result.fetch('model')}`, `#{result.fetch('effort')}`). Omit both `model` and `effort` " \
                    "on that Agent call. This pin takes precedence over task defaults.\n"
          if dedicated
            fields["effort"] = result.fetch("effort")
            prompt += "Only `#{specialist}` is available. The session effort applies to you too. " \
                      "Return other tasks to the operator for a separate session.\n"
          else
            prompt += "This instruction is advisory. A call override wins over the definition. " \
                      "Stop if a binding version or effort is required.\n"
          end
        end
        [name, fields.merge("prompt" => prompt.strip)]
      end
    end

    def run(options)
      data = Conductor.load_config(Conductor.read(ROOT.join("conductor.yaml")))
      Conductor.validate!(data)
      role = options.delete("role")
      owner = data.fetch("orchestration").fetch("default_entry_agent")
      coordinator = data.fetch("agents").find { |agent| agent["id"] == owner }
      raise ArgumentError, "unknown specialist #{role}" unless coordinator.fetch("delegates_to").include?(role)

      overlay = options.delete("claude-agents")
      dedicated = options.delete("claude-session")
      raise ArgumentError, "choose one Claude output format" if overlay && dedicated
      if options.fetch("client") == "claude"
        mapping = Conductor.load_claude
        raise ArgumentError, "#{CLAUDE_PATH} is missing" unless mapping

        Conductor.validate_claude!(mapping, data)
        expected = checked_definitions(data, mapping)
      elsif overlay || dedicated
        raise ArgumentError, "Claude session options require --client claude"
      end

      custom = options.delete("policy")
      policy = TaskRouting.load(custom || ROOT.join(TaskRouting::PATH))
      from = options.delete("fallback-from")
      request = options.transform_keys(&:to_sym)
      result = from ? policy.manual_fallback(from: from, **request) : policy.select(**request)
      result["role"] = role
      return result unless overlay || dedicated

      agents = session_agents(data, mapping, expected, result, custom && policy, dedicated: dedicated)
      return agents unless dedicated

      # A launch plan only. Do not modify ENV, run a client or write settings.
      {
        "route" => result,
        "agents" => agents,
        "env" => {
          "CLAUDE_CODE_SUBAGENT_MODEL" => result.fetch("model"),
          "CLAUDE_CODE_SUBAGENT_MODEL_FORCE" => "1",
          "CLAUDE_CODE_EFFORT_LEVEL" => result.fetch("effort")
        }
      }
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  begin
    command = Conductor::RouteTask
    puts JSON.generate(command.run(command.parse(ARGV.dup)))
  rescue ArgumentError, JSON::ParserError, SystemCallError, JSONSchemer::UnknownRef,
         JSONSchemer::InvalidRefPointer, JSONSchemer::InvalidRefResolution => e
    abort "ERROR: #{e.message}"
  end
end
