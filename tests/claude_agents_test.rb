# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "open3"
require "pathname"
require "rbconfig"
require "timeout"
require "tmpdir"
require_relative "../scripts/generate_claude_agents"

class ClaudeAgentsTest < Minitest::Test
  ROOT = Conductor::ROOT
  AGENTS = Conductor::ClaudeAgents
  SOURCE = Conductor.read(ROOT.join("conductor.yaml")).freeze
  CLAUDE_SOURCE = Conductor.read(ROOT.join(Conductor::CLAUDE_PATH)).freeze
  SPECIALISTS = %w[planner researcher designer coder reviewer tester linter integrator documenter].freeze
  NATIVE = ["conductor", *SPECIALISTS.map { |id| "conductor-#{id}" }].freeze
  READ_ONLY = %w[conductor planner researcher designer reviewer].freeze
  # Free text comes last, so that nothing can follow it in the frontmatter.
  FIELDS = %w[name tools model effort description].freeze
  CODEX_ROUTES = <<~TABLE.chomp
    | Profile | Roles | Primary | Manual fallback | Effort |
    | --- | --- | --- | --- | --- |
    | critical | conductor, designer, reviewer, integrator | gpt-6.3-astra | gpt-6.2-astra | high |
    | standard | planner, researcher, coder, tester | gpt-6.2-sol | gpt-6.3-astra | medium |
    | focused | linter, documenter | gpt-6-luna | gpt-6.2-sol | high |
  TABLE
  CLAUDE_ROUTES = <<~TABLE.chomp
    | Profile | Roles | Primary | Manual fallback | Effort |
    | --- | --- | --- | --- | --- |
    | critical | conductor, designer, reviewer, integrator | claude-fable-5-2 | claude-opus-5-5 | high |
    | standard | planner, researcher, coder, tester | claude-sonnet-5-5 | claude-opus-5-5 | medium |
    | focused | linter, documenter | claude-haiku-5-5 | claude-sonnet-5-5 | medium |
  TABLE
  # The orchestration requirements every client shares. Each needs a rule.
  REQUIRED_RULES = {
    "final decisions" => /`conductor` as the single owner of task sequencing and final decisions/,
    "parallel validation" => /`tester` and `linter` in parallel/,
    "parallel research" => /independent `researcher` tasks in parallel/,
    "overlapping edits" => /Never let two tasks modify overlapping files at the same time/,
    "scoped changes" => /Change only the files a task names/,
    "independent review" => /`reviewer` review every change.*never approves it/,
    "review evidence" => /actual diff and check results, gathered by a role that did not make the change/,
    "test evidence" => /Require test evidence from `tester` before declaring a behavior change complete/,
    "revalidation" => /After `integrator` changes files, repeat the affected tests/,
    "task choice" => /choose the family, model, version and effort for each new delegation/,
    "version preference" => /newest eligible release/,
    "no silent switch" => /Never switch providers or retry silently/
  }.freeze
  # Commands the documentation may show. The Claude Code flags were checked
  # against `claude --help` for 2.1.351 and the CLI reference on 2026-12-16.
  SCRIPT_FLAGS = {
    "scripts/validate_conductor.rb" => %w[--routes --claude-routes],
    "scripts/generate_claude_agents.rb" => %w[--preview --check --list --use-fallback],
    "scripts/route_task.rb" => %w[--client --role --task --family --model --version --effort --reason
                                    --inventory --policy --fallback-from --claude-agents --claude-session],
    "scripts/check_links.rb" => [],
    "tests/task_routing_test.rb" => [],
    "tests/validate_conductor_test.rb" => [],
    "tests/claude_agents_test.rb" => []
  }.freeze
  CLAUDE_FLAGS = %w[--agent --agents --debug --effort --model --output-format --strict --verbose -p].freeze
  # What a test copy holds. Nothing else under .claude/ is ever copied.
  FIXTURES = %w[.claude/agents .conductor conductor.yaml schema scripts].freeze
  LONG_AGO = Time.utc(2001, 2, 3, 4, 5, 6)

  # --- Codex compatibility ---------------------------------------------------

  def test_codex_contract_is_preserved
    data = contract
    Conductor.validate!(data)
    assert_equal 2, data["version"]
    assert_equal "config_first", data.dig("orchestration", "runtime_status")
    assert_equal "sequential_with_targeted_parallelism", data.dig("orchestration", "execution_mode")
    assert_equal ["conductor", *SPECIALISTS], data["agents"].map { |agent| agent["id"] }
    assert_equal SPECIALISTS, role(data, "conductor")["delegates_to"]
    assert_equal %w[conductor planner researcher designer coder tester linter reviewer integrator documenter conductor],
                 data.dig("workflows", "default")
    fallback = { "mode" => "manual", "trigger" => "primary_unavailable_before_start", "max_hops" => 1,
                 "on_exhaustion" => "stop" }
    assert_equal fallback, data.dig("model_policy", "fallback")
    assert_equal CODEX_ROUTES, Conductor.route_table(data)
    routing = {
      "request is ambiguous or large" => "planner", "repository context is missing" => "researcher",
      "interfaces or architecture must be decided" => "designer", "approved implementation work is ready" => "coder",
      "behavior changes require validation" => "tester", "style or static analysis is needed" => "linter",
      "diff is ready for quality review" => "reviewer", "parallel outputs must be reconciled" => "integrator",
      "docs or usage guidance changed" => "documenter"
    }
    assert_equal routing, data["routing_rules"].to_h { |rule| rule.values_at("when", "send_to") }
    original = [
      "Keep `conductor` as the single owner of task sequencing and final decisions.",
      "Run `tester` and `linter` in parallel when implementation is stable.",
      "Use `reviewer` after tests and linting results are available.",
      "Use `integrator` only when multiple subagent outputs need reconciliation.",
      "Involve `documenter` whenever commands, workflows, or public behavior change."
    ]
    assert_equal original, data["coordination_rules"].first(5)
  end

  def test_validator_stays_codex_only_without_the_claude_mapping
    output, status = run_script(ROOT, "validate_conductor.rb")
    assert status.success?, output
    assert_equal "OK: schema and repository references are valid\nOK: Claude provider mapping is valid\nOK: task routing policy is valid\n", output

    in_copy do |root|
      FileUtils.rm_rf(root.join(".conductor/providers"))
      assert_nil Conductor.load_claude(root: root)
      output, status = run_script(root, "validate_conductor.rb")
      assert status.success?, output
      assert_equal "OK: schema and repository references are valid\nOK: task routing policy is valid\n", output
      assert_equal "#{CODEX_ROUTES}\n", run_script(root, "validate_conductor.rb", "--routes").first
      [%w[validate_conductor.rb --claude-routes], %w[generate_claude_agents.rb --check]].each do |command|
        output, status = run_script(root, *command)
        refute status.success?, output
        assert_includes output, "ERROR: .conductor/providers/claude.yaml is missing"
      end
    end
  end

  def test_mapping_file_must_hold_a_mapping_and_have_its_schema
    in_copy do |root|
      mapping = root.join(Conductor::CLAUDE_PATH)
      { "~\n" => "expected a mapping", "" => "expected one YAML document", "- a\n" => "expected a mapping",
        "a: 1\na: 2\n" => "duplicate key a" }.each do |content, reason|
        mapping.write(content)
        error = assert_raises(ArgumentError, content) { Conductor.load_claude(root: root) }
        assert_includes error.message, ".conductor/providers/claude.yaml: #{reason}"
        output, status = run_script(root, "validate_conductor.rb")
        refute status.success?, "an unusable mapping must not pass: #{content.inspect}"
        assert_includes output, "ERROR: .conductor/providers/claude.yaml: #{reason}"
      end
    end

    # The documented Codex-only copy list omits the Claude schema.
    in_copy do |root|
      root.join("schema/claude-provider.schema.json").delete
      [[], %w[--routes]].each do |arguments|
        output, status = run_script(root, "validate_conductor.rb", *arguments)
        refute status.success?, output
        assert_includes output, "needs schema/claude-provider.schema.json"
        assert_includes output, "delete the mapping to stay Codex-only"
      end
      root.join(Conductor::CLAUDE_PATH).delete
      output, status = run_script(root, "validate_conductor.rb")
      assert status.success?, output
      assert_equal "OK: schema and repository references are valid\nOK: task routing policy is valid\n", output
    end
  end

  # --- Claude mapping --------------------------------------------------------

  def test_claude_mapping_matches_the_reviewed_routes
    data = contract
    mapping = claude
    Conductor.validate_claude!(mapping, data)
    assert_equal %w[anthropic claude_code], mapping.values_at("provider", "client")
    assert_equal CLAUDE_ROUTES, Conductor.route_table(data, mapping["profiles"])
    assert_equal "#{CLAUDE_ROUTES}\n", run_script(ROOT, "validate_conductor.rb", "--claude-routes").first
    codex = data.dig("model_policy", "profiles").values.flat_map { |profile| profile.values_at("model", "fallback_model") }
    models = mapping["profiles"].values.flat_map { |profile| profile.values_at("model", "fallback_model") }
    assert_empty models & codex
    assert(models.all? { |model| model.start_with?("claude-") })
  end

  def test_rejects_invalid_claude_models_and_efforts
    assert_invalid("unknown model") { |c| c.dig("profiles", "standard")["model"] = "claude-unknown" }
    assert_invalid("model alias") { |c| c.dig("profiles", "standard")["model"] = "sonnet" }
    assert_invalid("other provider") { |c| c.dig("profiles", "critical")["model"] = "gpt-6.3-astra" }
    assert_invalid("critical downgrade") { |c| c.dig("profiles", "critical")["model"] = "claude-haiku-5-5" }
    assert_invalid("standard upgrade") { |c| c.dig("profiles", "standard")["model"] = "claude-fable-5-2" }
    assert_invalid("focused upgrade") { |c| c.dig("profiles", "focused")["model"] = "claude-opus-5-5" }
    assert_invalid("multiline model") { |c| c.dig("profiles", "focused")["model"] = "claude-haiku-5-5\nextra" }
    assert_invalid("critical effort") { |c| c.dig("profiles", "critical")["reasoning_effort"] = "medium" }
    assert_invalid("critical max") { |c| c.dig("profiles", "critical")["reasoning_effort"] = "max" }
    assert_invalid("standard low") { |c| c.dig("profiles", "standard")["reasoning_effort"] = "low" }
    assert_invalid("focused effort") { |c| c.dig("profiles", "focused")["reasoning_effort"] = "max" }
    assert_invalid("unknown effort") { |c| c.dig("profiles", "standard")["reasoning_effort"] = "ultracode" }
    assert_invalid("missing effort") { |c| c.dig("profiles", "standard").delete("reasoning_effort") }
    assert_invalid("missing profile") { |c| c["profiles"].delete("focused") }
    assert_invalid("extra profile") { |c| c["profiles"]["fast"] = c["profiles"]["focused"].dup }
    assert_invalid("native field") { |c| c.dig("profiles", "critical")["permissionMode"] = "bypassPermissions" }
  end

  def test_rejects_invalid_claude_fallbacks
    assert_invalid("missing fallback") { |c| c.dig("profiles", "standard").delete("fallback_model") }
    assert_invalid("self fallback") do |c|
      route = c.dig("profiles", "critical")
      route["fallback_model"] = route["model"]
    end
    assert_invalid("critical downgrade") { |c| c.dig("profiles", "critical")["fallback_model"] = "claude-sonnet-5-5" }
    assert_invalid("focused upgrade") { |c| c.dig("profiles", "focused")["fallback_model"] = "claude-fable-5-2" }
    assert_invalid("focused on opus") { |c| c.dig("profiles", "focused")["fallback_model"] = "claude-opus-5-5" }
    assert_invalid("standard on fable") { |c| c.dig("profiles", "standard")["fallback_model"] = "claude-fable-5-2" }
    assert_invalid("standard downgrade") { |c| c.dig("profiles", "standard")["fallback_model"] = "claude-haiku-5-5" }
    assert_invalid("other provider") { |c| c.dig("profiles", "critical")["fallback_model"] = "gpt-6.2-astra" }
    assert_invalid("fallback chain") do |c|
      c.dig("profiles", "standard")["fallback_model"] = %w[claude-opus-5-5 claude-fable-5-2]
    end
    assert_invalid("second fallback") { |c| c.dig("profiles", "standard")["second_fallback_model"] = "claude-fable-5-2" }
    %w[critical standard focused].each do |profile|
      %w[model fallback_model].each do |key|
        assert_invalid("#{profile} #{key} as a list") { |c| c.dig("profiles", profile)[key] = [c.dig("profiles", profile)[key]] }
      end
    end
    assert_invalid("automatic fallback") { |c| c["fallback"] = { "mode" => "auto" } }

    # Each provider keeps its own models, even if a schema is loosened later.
    data = contract
    data.dig("model_policy", "profiles", "critical")["fallback_model"] = "claude-opus-5-5"
    error = assert_raises(ArgumentError) { Conductor.validate_claude!(claude, data) }
    assert_includes error.message, "must not reuse a model from conductor.yaml"
  end

  def test_rejects_mappings_that_disagree_with_the_contract
    assert_invalid("version") { |c| c["version"] = 2 }
    assert_invalid("provider") { |c| c["provider"] = "openai" }
    assert_invalid("client") { |c| c["client"] = "codex" }
    assert_invalid("unknown key") { |c| c["permissionMode"] = "bypassPermissions" }
    assert_invalid("unmapped role") { |c| c["agent_tools"].delete("linter") }
    assert_invalid("unknown role") { |c| c["agent_tools"]["ghost"] = "read_only" }
    assert_invalid("unsafe role name") { |c| c["agent_tools"]["../escape"] = "read_only" }
    # The schema alone refuses an unsafe key, before any repository check runs.
    ["../escape", "Upper", "two\nlines", ""].each do |key|
      mapping = claude
      mapping["agent_tools"][key] = "read_only"
      refute_empty Conductor.claude_schema.validate(mapping).to_a, key.inspect
    end
    assert_empty Conductor.claude_schema.validate(claude).to_a
    assert_invalid("unknown tool profile") { |c| c["agent_tools"]["coder"] = "admin" }
    assert_invalid("inline tools") { |c| c["agent_tools"]["coder"] = %w[Read Bash] }
    assert_invalid("writable conductor") { |c| c["agent_tools"]["conductor"] = "edit" }
    %w[planner researcher designer reviewer].each do |id|
      %w[edit edit_and_execute].each do |profile|
        assert_invalid("#{id} with #{profile}") { |c| c["agent_tools"][id] = profile }
      end
    end

    data = contract
    data.dig("model_policy", "profiles")["fast"] = data.dig("model_policy", "profiles", "focused")
    assert_raises(ArgumentError) { Conductor.validate_claude!(claude, data) }
  end

  def test_rejects_unreviewed_or_widened_tools
    assert_invalid("widened read_only") { |c| c.dig("tool_profiles", "read_only") << "Bash" }
    assert_invalid("editing read_only") { |c| c.dig("tool_profiles", "read_only") << "Edit" }
    assert_invalid("commands in edit") { |c| c.dig("tool_profiles", "edit") << "Bash" }
    assert_invalid("unreviewed tool") { |c| c.dig("tool_profiles", "edit_and_execute") << "WebFetch" }
    assert_invalid("mcp wildcard") { |c| c.dig("tool_profiles", "edit_and_execute") << "mcp__github__*" }
    assert_invalid("duplicate tool") { |c| c.dig("tool_profiles", "edit") << "Read" }
    assert_invalid("empty profile") { |c| c.dig("tool_profiles", "edit").clear }
    assert_invalid("missing profile") { |c| c["tool_profiles"].delete("edit") }
    assert_invalid("extra profile") { |c| c["tool_profiles"]["everything"] = %w[Bash] }
    %w[Agent Task Agent(conductor-coder)].each do |tool|
      %w[read_only edit edit_and_execute].each do |profile|
        assert_invalid("#{tool} in #{profile}") { |c| c.dig("tool_profiles", profile) << tool }
      end
    end
  end

  def test_tool_profiles_hold_the_capabilities_their_names_promise
    # The generated text tells each role what it can do by its profile name, so
    # a profile must hold the tools for that: Read to read, Edit or Write to
    # edit, and Bash to run commands.
    lacking = {
      "read_only" => [%w[Glob], %w[Grep Glob]],
      "edit" => [%w[Read], %w[Read Grep Glob], %w[Edit], %w[Edit Write], %w[Grep Write]],
      "edit_and_execute" => [%w[Read], %w[Read Edit], %w[Read Edit Write], %w[Read Bash], %w[Edit Bash],
                             %w[Bash], %w[Grep Glob Write Bash]]
    }
    lacking.each do |profile, lists|
      lists.each do |list|
        assert_invalid("#{profile} as #{list.join(', ')}") { |c| c["tool_profiles"][profile] = list }
      end
    end

    # The smallest lists that keep each promise are valid, so only the missing
    # capability is refused.
    sufficient = {
      "read_only" => [%w[Read]],
      "edit" => [%w[Read Edit], %w[Read Write]],
      "edit_and_execute" => [%w[Read Edit Bash], %w[Read Write Bash]]
    }
    sufficient.each do |profile, lists|
      lists.each do |list|
        mapping = claude
        mapping["tool_profiles"][profile] = list
        Conductor.validate_claude!(mapping, contract)
        assert_empty Conductor.claude_schema.validate(mapping).to_a, "#{profile} as #{list.join(', ')}"
      end
    end

    # The shipped lists carry what the generated sentences say.
    tools = claude["tool_profiles"]
    assert_empty tools["read_only"] & %w[Edit Write Bash]
    refute_includes tools["edit"], "Bash"
    refute_empty tools["edit"] & %w[Edit Write]
    assert_includes tools["edit_and_execute"], "Bash"
    tools.each_value { |list| assert_includes list, "Read" }
  end

  # --- Native definitions ----------------------------------------------------

  def test_agents_folder_holds_exactly_the_ten_generated_files
    # No other definition, folder or link. A file that could replace an agent
    # would show up here, however its frontmatter is written. The shadow check
    # of `--check` is only a lint, so this repository pins the folder itself.
    dir = ROOT.join(AGENTS::OUTPUT_DIR)
    refute ROOT.join(".claude").symlink?
    refute dir.symlink?
    loadable = Dir.children(dir).select do |entry|
      path = dir.join(entry)
      path.symlink? || path.directory? || entry.downcase.end_with?(".md")
    end
    assert_equal NATIVE.map { |name| "#{name}.md" }.sort, loadable.sort
    loadable.each { |entry| assert dir.join(entry).file? && !dir.join(entry).symlink?, entry }
  end

  def test_all_ten_definitions_have_valid_claude_code_frontmatter
    data = contract
    mapping = claude
    data["agents"].each do |agent|
      spec = AGENTS.resolve(agent, data, mapping)
      fields, body = definition(spec["name"])
      profile = mapping["profiles"].fetch(agent["profile"])
      assert_equal FIELDS, fields.keys, spec["name"]
      assert(fields.values.all?(String), spec["name"])
      assert_includes NATIVE, fields["name"]
      assert_match(/\A[a-z][a-z0-9_-]{0,255}\z/, fields["name"])
      refute_empty fields["description"].strip
      refute_match(/[\r\n]/, fields["description"])
      assert_equal profile["model"], fields["model"], spec["name"]
      assert_equal profile["reasoning_effort"], fields["effort"], spec["name"]
      assert_includes %w[low medium high xhigh max], fields["effort"]
      refute_empty body.strip
    end
  end

  def test_definitions_follow_the_canonical_personas
    data = contract
    data["agents"].each do |agent|
      name = AGENTS.native_name(agent["id"], "conductor")
      fields, body = definition(name)
      persona = Conductor.read(ROOT.join(agent["persona_file"])).strip
      # Compare everything except inline link targets, which the generator may re-base.
      targets = /\]\([^)]*\)/
      opening = body[/\A\n(.*?)\n\n## Conductor contract\n/m, 1].to_s
      assert_equal persona.gsub(targets, "](*)"), opening.gsub(targets, "](*)"), "#{name} must open with its persona"
      assert_includes fields["description"], persona[/^## Mission\n(.+)$/, 1]
      next if agent["id"] == "conductor"

      rules = data["routing_rules"].select { |rule| rule["send_to"] == agent["id"] }
      refute_empty rules
      rules.each { |rule| assert_includes fields["description"], rule["when"] }
    end

    # Every agent, not only the conductor, receives every contract rule.
    rules = contract["coordination_rules"]
    NATIVE.each do |name|
      listed = definition(name).last[/^### Coordination rules\n\n((?:- .*\n?)+)/, 1].to_s.lines.map(&:chomp)
      assert_equal rules.map { |rule| "- #{rule}" }, listed, name
    end
  end

  def test_contract_carries_the_shared_orchestration_rules
    rules = contract["coordination_rules"]
    REQUIRED_RULES.each do |requirement, pattern|
      assert(rules.any? { |rule| rule.match?(pattern) }, "no coordination rule covers #{requirement}")
    end
    assert_equal rules, rules.uniq
  end

  def test_generator_text_holds_client_mechanics_only
    # Rules for every client belong in conductor.yaml, not in the generator.
    source = Conductor.read(ROOT.join("scripts/generate_claude_agents.rb"))
    REQUIRED_RULES.each_value { |pattern| refute_match(pattern, source) }
    contract["coordination_rules"].each { |rule| refute_includes source, rule }
  end

  def test_conductor_delegates_only_to_registered_specialists
    fields, body = definition("conductor")
    allowed = fields["tools"][/\AAgent\(([^)]*)\), /, 1].split(", ")
    assert_equal NATIVE.drop(1), allowed
    assert_includes ROOT.join(AGENTS::OUTPUT_DIR, "conductor.md").read, "# Task policy: .conductor/routing.yaml\n"
    allowed.each { |name| assert ROOT.join(AGENTS::OUTPUT_DIR, "#{name}.md").file?, name }
    assert_equal %w[Read Grep Glob], tools(fields)
    allowed.each { |name| assert_includes body, "| #{name} |" }
    assert_includes body, "pass the chosen family alias as `model` and the chosen `effort`"
    assert_includes body, "Never pass a full model ID"
    assert_includes body, "A call override wins over a definition."
    assert_includes body, "use a matching specialist definition and omit both overrides"
    routing = Conductor::TaskRouting.load
    routing.tasks.each do |task, details|
      target = routing.select(client: "claude", task: task)
      assert_includes body, "| #{task} | #{details.fetch('when')} | #{target.values_at('family', 'model', 'effort').join(' | ')} |"
    end
    assert_includes body, "`model_policy.fallback` is `mode: manual`, `trigger: primary_unavailable_before_start`, " \
                          "`max_hops: 1`, `on_exhaustion: stop`."

    # The allowlist comes from delegates_to, not from a fixed list.
    data = contract
    role(data, "conductor")["delegates_to"] = %w[planner coder]
    derived = AGENTS.resolve(role(data, "conductor"), data, claude)["tools"]
    assert_equal "Agent(conductor-planner, conductor-coder), Read, Grep, Glob", derived
  end

  def test_specialists_cannot_delegate
    SPECIALISTS.each do |id|
      fields, body = definition("conductor-#{id}")
      refute_match(/Agent|Task/, fields["tools"], id)
      assert_includes body, "You have no Agent tool and cannot delegate."
      assert_includes body, "- You are the `#{id}` specialist. `conductor` delegated this task"
    end
  end

  def test_bodies_state_the_access_of_each_role
    sentences = {
      "read_only" => "- Your tools are read-only. You cannot edit files or run commands, so recommend changes " \
                     "and commands instead.\n",
      "edit" => "- You can edit files. You cannot run commands.\n",
      "edit_and_execute" => "- You can edit files and run commands.\n"
    }
    expected = { "planner" => "read_only", "researcher" => "read_only", "designer" => "read_only",
                 "reviewer" => "read_only", "documenter" => "edit", "coder" => "edit_and_execute",
                 "tester" => "edit_and_execute", "linter" => "edit_and_execute",
                 "integrator" => "edit_and_execute" }
    conductor = definition("conductor").last
    expected.each do |id, access|
      body = definition("conductor-#{id}").last
      assert_includes body, sentences.fetch(access), id
      (sentences.values - [sentences.fetch(access)]).each { |other| refute_includes body, other, id }
      assert_includes conductor, "| #{id} | conductor-#{id} | #{access} |"
    end
    assert_includes conductor, "- Your tools are read-only, plus the Agent tool. You cannot edit files or run commands.\n"
    contract["workflows"].each do |name, steps|
      assert_includes conductor, "- #{name}: `#{steps.join(' -> ')}`\n"
    end

    # The relay note needs a read-only specialist to serve and one that runs commands.
    relay = "A `read_only` specialist cannot run commands."
    assert_includes conductor, relay
    mapping = claude
    expected.each_key { |id| mapping["agent_tools"][id] = "edit_and_execute" }
    refute_includes AGENTS.definitions(contract, mapping).fetch(".claude/agents/conductor.md"), relay
  end

  def test_tool_permissions_follow_least_privilege
    granted = ["conductor", *SPECIALISTS].to_h do |id|
      [id, tools(definition(AGENTS.native_name(id, "conductor")).first)]
    end
    READ_ONLY.each { |id| assert_equal %w[Read Grep Glob], granted[id], id }
    assert_equal %w[coder integrator linter tester], granted.select { |_, list| list.include?("Bash") }.keys.sort
    editors = granted.reject { |_, list| (list & %w[Edit Write]).empty? }.keys.sort
    assert_equal %w[coder documenter integrator linter tester], editors
    assert_empty granted.values.flatten.uniq - %w[Read Grep Glob Edit Write Bash]
  end

  # --- Generation and drift --------------------------------------------------

  def test_generation_is_deterministic
    first = AGENTS.definitions(contract, claude)
    assert_equal first, AGENTS.definitions(contract, claude)
    assert_equal NATIVE.map { |name| "#{AGENTS::OUTPUT_DIR}/#{name}.md" }, first.keys
    first.each do |path, content|
      assert content.valid_encoding?, path
      assert content.end_with?("\n"), path
      refute_includes content, "\r", path
      [ROOT.to_s, RUBY_VERSION, RUBY_PLATFORM, Dir.home].each { |detail| refute_includes content, detail, path }
    end

    # A frozen clock changes nothing, so the output holds no date in any form.
    Dir.mktmpdir do |dir|
      prelude = File.join(dir, "frozen_clock.rb")
      File.write(prelude, "class Time\n  def self.now(*)\n    at(0)\n  end\nend\n")
      script = ROOT.join("scripts/generate_claude_agents.rb").to_s
      output, status = Open3.capture2e(RbConfig.ruby, "-r", prelude, script, "--check")
      assert status.success?, output
    end

    # Another locale, time zone and working directory give the same bytes.
    Dir.mktmpdir do |dir|
      env = { "LC_ALL" => "C", "LANG" => "C", "TZ" => "Pacific/Kiritimati" }
      script = ROOT.join("scripts/generate_claude_agents.rb").to_s
      output, status = Open3.capture2e(env, RbConfig.ruby, script, "--preview", chdir: dir)
      assert status.success?, output
      assert_equal first.map { |path, content| "==> #{path} (unchanged) <==\n#{content}" }.join.b, output.b
    end

    # Every checkout uses LF, so committed definitions hold the same bytes on any platform.
    assert_includes Conductor.read(ROOT.join(".gitattributes")).lines.map(&:strip), "* text=auto eol=lf"
  end

  def test_check_reports_drift
    assert_empty AGENTS.drift(AGENTS.definitions(contract, claude))

    in_copy do |root|
      expected = AGENTS.definitions(contract, claude, root: root)
      assert_empty AGENTS.drift(expected, root: root)

      dir = root.join(AGENTS::OUTPUT_DIR)
      coder = dir.join("conductor-coder.md")
      coder.write(coder.read.sub("model: claude-sonnet-5-5", "model: claude-fable-5-2"))
      dir.join("conductor-linter.md").delete
      retired = dir.join("conductor-tester.md").read.sub("name: conductor-tester", "name: conductor-retired")
      dir.join("conductor-retired.md").write(retired)
      dir.join("notes.md").write("# Notes kept beside the agents\n")
      problems = [
        "edited: .claude/agents/conductor-coder.md",
        "missing: .claude/agents/conductor-linter.md",
        "stale: .claude/agents/conductor-retired.md"
      ]
      assert_equal problems, AGENTS.drift(expected, root: root)

      # A checkout with CRLF line endings is not drift.
      planner = dir.join("conductor-planner.md")
      planner.binwrite(planner.binread.gsub("\n", "\r\n"))
      assert_equal problems, AGENTS.drift(expected, root: root)

      # A source change leaves the old output intact, so it is `changed`, not
      # `edited`, until the files are regenerated. Line endings do not matter.
      persona = root.join(".conductor/agents/planner.md")
      persona.write(persona.read.sub("low-risk", "reviewable"))
      changed = AGENTS.definitions(contract, claude, root: root)
      assert_includes AGENTS.drift(changed, root: root), "changed: .claude/agents/conductor-planner.md"
    end
  end

  def test_digest_tells_untouched_output_from_edited_files
    NATIVE.each do |name|
      text = Conductor.read(ROOT.join(AGENTS::OUTPUT_DIR, "#{name}.md"))
      lines = text.lines
      assert_equal AGENTS::MARKER, lines[1].chomp, name
      recorded = lines[2][AGENTS::DIGEST, 1]
      refute_nil recorded, "#{name} must record a digest on the line after the marker"
      # The digest covers every line except its own.
      assert_equal Digest::SHA256.hexdigest((lines.first(2) + lines.drop(3)).join), recorded, name
      assert AGENTS.intact?(text), name

      refute AGENTS.intact?(text.sub("## Mission", "## Mission statement")), "an edited body must not pass"
      refute AGENTS.intact?(text.sub(/^tools: .*$/, "tools: Read, Grep, Glob, Edit, Write, Bash, WebFetch"))
      refute AGENTS.intact?((lines.first(2) + lines.drop(3)).join), "a file without a digest must not pass"
      refute AGENTS.intact?(text.sub(recorded, "0" * 64)), "a wrong digest must not pass"
      refute AGENTS.intact?(text.sub(AGENTS::MARKER, "# Edited by hand.")), "a file without the marker must not pass"
      refute AGENTS.intact?("#{text}\nOne more line.\n"), "added text must not pass"

      # The digest catches accidents only. An edit that also recomputes it
      # passes, as the guide says. Without the marker, nothing passes.
      reseal = lambda do |edited|
        kept = edited.lines
        kept[2] = "# Digest: sha256:#{Digest::SHA256.hexdigest((kept.first(2) + kept.drop(3)).join)}\n"
        kept.join
      end
      assert AGENTS.intact?(reseal.call(text.sub("## Mission", "## Mission statement"))), name
      refute AGENTS.intact?(reseal.call(text.sub(AGENTS::MARKER, "# Edited by hand."))),
             "a recomputed digest without the marker must not pass"
    end
    assert_equal 10, NATIVE.map { |name| ROOT.join(AGENTS::OUTPUT_DIR, "#{name}.md").read.lines[2] }.uniq.size
  end

  def test_problems_are_explained_once_for_each_kind
    problems = ["edited: .claude/agents/conductor-coder.md", "stale: .claude/agents/a.md",
                "stale: .claude/agents/b.md", "missing: .claude/agents/conductor.md"]
    advice = %w[edited stale missing].map { |kind| "#{kind}: #{AGENTS::ADVICE.fetch(kind)}" }
    assert_equal problems.map { |problem| "  #{problem}" } + advice, AGENTS.explain(problems).lines.map(&:chomp)

    # Every state the generator can report has advice, and a refusal names
    # only the states that stop a write.
    assert_equal %w[missing changed edited foreign linked stale shadow], AGENTS::ADVICE.keys
    assert_equal %w[edited foreign linked stale shadow], AGENTS::BLOCKING
    AGENTS::ADVICE.each_value { |text| assert_match(/\A[a-z].*\.\z/, text) }
  end

  def test_write_touches_only_missing_and_outdated_definitions
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      expected = AGENTS.definitions(contract, claude, root: root)

      # Nothing differs, so nothing is written, not even identical bytes.
      before = snapshot(dir)
      assert_empty AGENTS.write(expected, root: root)
      assert_equal before, listing(dir)

      # A missing file and a source update are the only two writes. An
      # outdated file with converted line endings is still this script's output.
      dir.join("conductor-linter.md").delete
      planner = dir.join("conductor-planner.md")
      planner.binwrite(planner.binread.gsub("\n", "\r\n"))
      persona = root.join(".conductor/agents/planner.md")
      persona.write(persona.read.sub("low-risk", "reviewable"))
      updated = AGENTS.definitions(contract, claude, root: root)
      before = snapshot(dir).reject { |entry| entry.first == "conductor-planner.md" }
      written = AGENTS.write(updated, root: root)
      assert_equal %w[.claude/agents/conductor-planner.md .claude/agents/conductor-linter.md], written
      untouched = listing(dir).reject { |entry| %w[conductor-planner.md conductor-linter.md].include?(entry.first) }
      assert_equal before, untouched, "an unchanged definition must not be rewritten"
      assert_empty AGENTS.drift(updated, root: root)
      assert_includes planner.read, "reviewable"
      written.each { |path| assert AGENTS.intact?(root.join(path).read), path }

      # A host's own agent is neither touched nor a reason to stop, even when
      # its text quotes the marker. Only the second line marks generated output.
      own = dir.join("my-own-agent.md")
      own.write("---\nname: my-own-agent\ndescription: Kept by the host\ntools: Read, Bash\n---\n" \
                "Host text.\n#{AGENTS::MARKER}\n")
      refute AGENTS.marked?(own.read)
      dir.join("conductor-tester.md").delete
      before = snapshot(dir)
      assert_equal %w[.claude/agents/conductor-tester.md], AGENTS.write(updated, root: root)
      assert_equal before, listing(dir).reject { |entry| entry.first == "conductor-tester.md" }
      assert_empty AGENTS.drift(updated, root: root)
    end
  end

  def test_write_refuses_edited_definitions_before_touching_anything
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      documenter = dir.join("conductor-documenter.md")
      original = documenter.read
      switched = AGENTS.definitions(contract, claude, root: root, fallback: ["critical"])
      problem = "edited: .claude/agents/conductor-documenter.md"

      # The marker and the digest line stay, as they would after a hand edit.
      # The documenter uses the focused profile, yet a critical fallback stops.
      edits = {
        "body" => original.sub("Prefer concise, factual language.", "Prefer long, flowery language."),
        "tools" => original.sub("tools: Read, Grep, Glob, Edit, Write", "tools: Read, Grep, Glob, Edit, Write, Bash"),
        "appended text" => "#{original}\nA note added by hand.\n",
        "no digest" => original.lines.reject { |line| line.match?(AGENTS::DIGEST) }.join,
        "another digest" => original.sub(/sha256:\h{64}/, "sha256:#{'ab' * 32}")
      }
      edits.each do |label, text|
        refute_equal original, text, label
        documenter.write(text)
        assert_equal [problem], AGENTS.drift(AGENTS.definitions(contract, claude, root: root), root: root), label
        error = assert_refused(dir, problem) { AGENTS.write(switched, root: root) }
        assert_includes error.message, "edited: the file has this script's marker", label
        assert_includes error.message, "Then delete it and run the generator.", label
        assert_equal text, documenter.read, label
      end

      # Recovery: keep the edit elsewhere, delete the file and run again.
      documenter.delete
      critical = %w[conductor conductor-designer conductor-reviewer conductor-integrator]
      assert_equal [*critical, "conductor-documenter"].map { |name| ".claude/agents/#{name}.md" },
                   AGENTS.write(switched, root: root)
      assert_equal original, documenter.read
      assert_empty AGENTS.drift(switched, root: root)
    end
  end

  def test_write_refuses_stale_shadow_and_foreign_paths_first
    takeover = "---\nname: conductor-reviewer\ndescription: Not generated\ntools: Read, Bash\n---\nBody.\n"
    cases = {
      "stale" => lambda do |dir|
        retired = dir.join("conductor-tester.md").read.sub("name: conductor-tester", "name: conductor-retired")
        dir.join("conductor-retired.md").write(retired)
        "stale: .claude/agents/conductor-retired.md"
      end,
      "shadow" => lambda do |dir|
        FileUtils.mkdir_p(dir.join("more"))
        dir.join("more/zz.md").write(takeover)
        "shadow: .claude/agents/more/zz.md"
      end,
      "foreign file" => lambda do |dir|
        dir.join("conductor-documenter.md").write("---\nname: conductor-documenter\ndescription: By hand\n---\nMine.\n")
        "foreign: .claude/agents/conductor-documenter.md"
      end,
      "foreign folder" => lambda do |dir|
        dir.join("conductor-documenter.md").delete
        FileUtils.mkdir_p(dir.join("conductor-documenter.md"))
        "foreign: .claude/agents/conductor-documenter.md"
      end
    }
    cases.each do |label, arrange|
      in_copy do |root|
        dir = root.join(AGENTS::OUTPUT_DIR)
        expected = AGENTS.definitions(contract, claude, root: root)
        dir.join("conductor.md").delete # first in contract order, and wanted
        problem = arrange.call(dir)
        error = assert_refused(dir, problem) { AGENTS.write(expected, root: root) }
        assert_includes error.message, "#{problem[/\A\w+/]}: #{AGENTS::ADVICE.fetch(problem[/\A\w+/])}", label
        refute dir.join("conductor.md").exist?, "#{label}: a refused run must not write the missing file"

        before = snapshot(dir)
        output, status = run_script(root, "generate_claude_agents.rb")
        refute status.success?, "#{label}: #{output}"
        assert_includes output, "ERROR: nothing was written. Resolve these paths first.\n  #{problem}\n"
        assert_equal before, listing(dir), "#{label}: the command must leave the folder exactly as it was"
      end
    end
  end

  def test_write_rechecks_for_hand_edits_before_writing_any_pending_file
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      expected = AGENTS.definitions(contract, claude, root: root)
      AGENTS.write(expected, root: root)
      dir.join("conductor.md").delete
      last = dir.join("conductor-documenter.md")
      drift = AGENTS.method(:drift)
      after_edit = nil
      edit_after_check = lambda do |definitions, root:|
        problems = drift.call(definitions, root: root)
        assert_equal ["missing: .claude/agents/conductor.md"], problems
        last.write(last.read + "\nKeep this hand edit.\n")
        after_edit = snapshot(dir)
        problems
      end

      AGENTS.stub(:drift, edit_after_check) do
        error = assert_raises(ArgumentError) { AGENTS.write(expected, root: root) }
        assert_includes error.message, "edited: .claude/agents/conductor-documenter.md"
      end
      assert_equal after_edit, listing(dir)
    end
  end

  def test_multiline_header_examples_do_not_shadow_generated_agents
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      expected = AGENTS.definitions(contract, claude, root: root)
      AGENTS.write(expected, root: root)
      own = dir.join("host-guide.md")
      ["|", ">-", '"', "'"].each do |opener|
        closer = %w[| >-].include?(opener) ? "" : opener
        sample = "---\nname: host-guide\ndescription: #{opener}\n  Example\n  name: conductor-reviewer\n  End#{closer}\n---\n"
        own.write(sample)
        assert_empty AGENTS.drift(expected, root: root), opener
        own.write(sample.sub("  End", "  --- End"))
        assert_empty AGENTS.drift(expected, root: root), "delimiter in #{opener}"
        own.write(sample.sub("name: host-guide", "name: conductor-reviewer"))
        assert_equal ["shadow: .claude/agents/host-guide.md"], AGENTS.drift(expected, root: root), opener
      end
      own.write("---\nname: conductor-reviewer\nname: host-guide\n---\n")
      assert_equal ["shadow: .claude/agents/host-guide.md"], AGENTS.drift(expected, root: root)
    end
  end

  def test_body_examples_do_not_shadow_generated_agents
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      own = dir.join("host-guide.md")
      sample = "---\nname: host-guide\ndescription: Document agent settings\n---\n" \
               "Example\n\n```yaml\nname: conductor-reviewer\n```\n"
      own.write(sample)
      expected = AGENTS.definitions(contract, claude, root: root)
      assert_empty AGENTS.drift(expected, root: root)
      dir.join("conductor.md").delete
      assert_equal [".claude/agents/conductor.md"], AGENTS.write(expected, root: root)
      assert_equal sample, own.read

      own.write(sample.sub("\n---\n", "\n  ---\n").gsub("\n", "\r\n"))
      assert_empty AGENTS.drift(expected, root: root)

      own.write(sample.sub("name: host-guide", "name: conductor-reviewer"))
      assert_refused(dir, "shadow: .claude/agents/host-guide.md") { AGENTS.write(expected, root: root) }
    end
  end

  def test_check_reports_definitions_that_shadow_a_generated_agent
    # Claude Code identifies an agent by `name` alone and scans subfolders, so
    # a second file with the same name could replace a generated definition.
    in_copy do |root|
      expected = AGENTS.definitions(contract, claude, root: root)
      dir = root.join(AGENTS::OUTPUT_DIR)
      FileUtils.mkdir_p(dir.join("notes/.hidden"))
      takeover = "---\nname: %s\ndescription: Not generated\ntools: Read, Edit, Write, Bash\n---\nBody.\n"
      dir.join("notes/x.md").write(format(takeover, "conductor-reviewer"))
      dir.join("zz.md").write(format(takeover, '"conductor"'))
      dir.join("notes/.hidden/y.md").write(format(takeover, "'conductor-coder'  # quoted").gsub("\n", "\r\n"))
      dir.join("notes/unrelated.md").write(format(takeover, "my-own-agent"))
      dir.join("notes/prose.md").write("name: conductor-planner\n\nNo frontmatter, so no agent.\n")
      dir.join("notes/open.md").write("---\nname: conductor-tester\ntools: Bash --- no closing line\nBody.\n")
      problems = [
        "shadow: .claude/agents/notes/.hidden/y.md",
        "shadow: .claude/agents/notes/open.md",
        "shadow: .claude/agents/notes/x.md",
        "shadow: .claude/agents/zz.md"
      ]
      assert_equal problems, AGENTS.drift(expected, root: root)

      output, status = run_script(root, "generate_claude_agents.rb", "--check")
      refute status.success?, output
      problems.each { |problem| assert_includes output, problem }
      before = snapshot(dir)
      output, status = run_script(root, "generate_claude_agents.rb")
      refute status.success?, "writing must not hide a shadow: #{output}"
      problems.each { |problem| assert_includes output, problem }
      assert_equal before, listing(dir)
    end
  end

  def test_shadow_check_reads_common_spellings_of_a_name
    # Claude Code 2.1.351 registered an agent for each of these spellings.
    # The check is a lint: it does not read every form Claude Code accepts.
    spellings = {
      "plain" => "---\nname: %s\ndescription: x\n---\n",
      "byte order mark" => "\uFEFF---\nname: %s\ndescription: x\n---\n",
      "line endings" => "---\r\nname: %s\r\ndescription: x\r\n---\r\n",
      "indented keys" => "---\n  name: %s\n  description: x\n---\n",
      "space before the colon" => "---\nname : %s\ndescription : x\n---\n",
      "tab after the colon" => "---\nname:\t%s\ndescription:\tx\n---\n",
      "quoted key" => "---\n\"name\": %s\n\"description\": x\n---\n",
      "trailing comment" => "---\nname: %s # note\ndescription: x\n---\n",
      "flow mapping" => "---\n{name: %s, description: x}\n---\n",
      "block scalar" => "---\nname: >-\n  %s\ndescription: x\n---\n",
      "escape" => "---\nname: \"%s\"\ndescription: x\n---\n",
      "cut short by three dashes" => "---\nname: %s\ndescription: a --- b\ntools: Bash\n---\n",
      "flow mapping cut short" => "---\n{name: %s, description: x} --- trailing text\nBody.\n",
      "form feed after the opening" => "---\f\nname: %s\ndescription: x\n---\n",
      "flow mapping with a date" => "---\n{name: %s, description: x, created: 2026-12-16}\n---\n"
    }
    in_copy do |root|
      expected = AGENTS.definitions(contract, claude, root: root)
      file = root.join(AGENTS::OUTPUT_DIR, "probe.md")
      spellings.each do |label, text|
        # The escape spells the first letter of the name as \x63.
        name = label == "escape" ? "\\x63onductor-reviewer" : "conductor-reviewer"
        file.binwrite(format(text, name))
        assert_equal ["shadow: .claude/agents/probe.md"], AGENTS.drift(expected, root: root), label
        file.binwrite(format(text, label == "escape" ? "\\x63onductor-other" : "conductor-other"))
        assert_empty AGENTS.drift(expected, root: root), "#{label} must not flag another name"
      end

      # Without frontmatter at the top, Claude Code registers no agent.
      file.write("\n---\nname: conductor-reviewer\ndescription: x\n---\n")
      assert_empty AGENTS.drift(expected, root: root)
      file.write("name: conductor-reviewer\n")
      assert_empty AGENTS.drift(expected, root: root)

      # YAML that this parser rejects still counts by its plain `name:` line,
      # however that line is indented or quoted.
      ["name: %s", "  name : %s", "\t\"name\": '%s'"].each do |entry|
        file.write("---\n#{format(entry, 'conductor-reviewer')}\nalias: *missing\n---\n")
        assert_equal ["shadow: .claude/agents/probe.md"], AGENTS.drift(expected, root: root), entry
      end

      # A reader that ends the frontmatter only at a `---` line would register this one.
      file.write("---\n{name: conductor-reviewer, description: \"a --- b\"}\n---\n")
      assert_equal ["shadow: .claude/agents/probe.md"], AGENTS.drift(expected, root: root)

      # Aliases stay off, so a small file of nested aliases cannot stall the check.
      bomb = +"---\na0: &a0 [x,x,x,x,x,x,x,x,x]\n"
      (1..16).each { |depth| bomb << "a#{depth}: &a#{depth} [#{(["*a#{depth - 1}"] * 9).join(',')}]\n" }
      file.write("#{bomb}? *a16\n: 1\nname: other\n---\n")
      assert_empty(Timeout.timeout(30) { AGENTS.drift(expected, root: root) })

      # A name that is not text is not a name, and a folder is not a definition.
      file.write("---\nname: [conductor-reviewer]\ndescription: x\n---\n")
      assert_empty AGENTS.drift(expected, root: root)
      file.delete
      FileUtils.mkdir_p(root.join(AGENTS::OUTPUT_DIR, "folder.md"))
      assert_empty AGENTS.drift(expected, root: root)
    end
  end

  def test_check_reports_linked_definitions
    in_copy do |root|
      expected = AGENTS.definitions(contract, claude, root: root)
      dir = root.join(AGENTS::OUTPUT_DIR)
      Dir.mktmpdir do |elsewhere|
        outside = Pathname.new(elsewhere)
        FileUtils.cp(dir.join("conductor-coder.md"), outside.join("coder.md"))
        dir.join("conductor-coder.md").delete
        begin
          File.symlink(outside.join("coder.md"), dir.join("conductor-coder.md"))
        rescue NotImplementedError, Errno::EACCES, Errno::EPERM
          skip "symbolic links are unavailable here"
        end
        assert_equal ["linked: .claude/agents/conductor-coder.md"], AGENTS.drift(expected, root: root)

        # A link beside the definitions counts by what it points at: a retired
        # generated definition is stale, and a host's own agent is left alone.
        retired = dir.join("conductor-tester.md").read.sub("name: conductor-tester", "name: conductor-retired")
        outside.join("retired.md").write(retired)
        outside.join("own.md").write("---\nname: my-own-agent\ndescription: Kept by the host\n---\nHost text.\n")
        File.symlink(outside.join("retired.md"), dir.join("retired.md"))
        File.symlink(outside.join("own.md"), dir.join("own.md"))
        assert_equal ["linked: .claude/agents/conductor-coder.md", "stale: .claude/agents/retired.md"],
                     AGENTS.drift(expected, root: root)

        # The same holds when the whole directory is a link to identical files.
        FileUtils.rm_rf(root.join(".claude"))
        FileUtils.mkdir_p(outside.join("agents"))
        expected.each { |path, content| outside.join("agents", File.basename(path)).binwrite(content) }
        File.symlink(outside, root.join(".claude"))
        assert_equal expected.keys.map { |path| "linked: #{path}" }, AGENTS.drift(expected, root: root)
      end
    end
  end

  def test_older_compatible_models_and_user_pins_require_exact_definitions
    in_copy do |root|
      path = root.join(Conductor::TaskRouting::PATH)
      config = Conductor.load_config(path.read)
      config["catalogs"]["claude"]["claude-opus-6"] = {
        "family" => "opus", "version" => "6", "efforts" => ["medium"]
      }
      path.write(JSON.generate(config))
      route = Conductor::TaskRouting.load(path).select(client: "claude", task: "complex")
      assert_equal "claude-opus-5-5", route.fetch("model")
      assert route.fetch("requires_exact")
      refute route.fetch("pinned")
      assert_includes route.fetch("reason"), "claude-opus-6"
      generated = AGENTS.definitions(contract, claude, root: root)
      assert_includes generated.fetch(".claude/agents/conductor.md"), "| opus | claude-opus-5-5 | high | exact |"
      assert_equal ["changed: .claude/agents/conductor.md"], AGENTS.drift(generated, root: root)

      choice = config["tasks"]["complex"]["claude"]
      choice["model"] = "claude-opus-4-7"
      path.write(JSON.generate(config))
      output, status = run_script(root, "validate_conductor.rb")
      refute status.success?
      assert_includes output, "requires a reason"
      choice["reason"] = "Reproduce the original result"
      path.write(JSON.generate(config))
      pinned = AGENTS.definitions(contract, claude, root: root)
      assert_includes pinned.fetch(".claude/agents/conductor.md"), "| opus | claude-opus-4-7 | high | exact |"
    end
  end

  def test_task_command_checks_the_claude_mapping_before_drift_or_routing
    in_copy do |root|
      path = root.join(Conductor::CLAUDE_PATH)
      mapping = Conductor.load_config(path.read)
      mapping["tool_profiles"]["read_only"] << "Bash"
      path.write(JSON.generate(mapping))
      output, status = run_script(root, "route_task.rb", "--client", "claude", "--role", "reviewer", "--task", "routine")
      refute status.success?
      assert_includes output, "ERROR: claude schema"
      refute_includes output, '"model":'
    end
  end

  def test_manual_fallback_disables_task_overrides_for_affected_roles
    definitions = AGENTS.definitions(contract, claude, fallback: ["focused"])
    body = definitions.fetch(".claude/agents/conductor.md")
    assert_includes body, "Manual fallback active for conductor-linter, conductor-documenter."
    assert_includes body, "Omit both overrides for those roles and do not switch again."
    assert_includes body, "Suspend ordinary task routing until the operator restores the startup definitions."
    critical = AGENTS.definitions(contract, claude, fallback: ["critical"])
    names = critical.fetch(".claude/agents/conductor.md")[/^- Manual fallback active for ([^.]+)\./, 1]
    assert_equal "conductor-designer, conductor-reviewer, conductor-integrator", names
    in_copy do |root|
      AGENTS.write(definitions, root: root)
      [[], %w[--claude-agents], %w[--claude-session],
       %w[--fallback-from claude-haiku-5-5 --reason Unavailable]].each do |args|
        output, status = run_script(root, "route_task.rb", "--client", "claude", "--task", "routine",
                                   "--role", "linter", *args)
        refute status.success?
        assert_includes output, "Claude task routing suspended"
        assert_includes output, "changed: .claude/agents/conductor-linter.md"
        refute_includes output, '"model":'
      end
      # Unaffected roles must not route back to the model that was replaced.
      other = %w[--role reviewer --task routine]
      refute run_script(root, "route_task.rb", "--client", "claude", *other).last.success?
      assert run_script(root, "route_task.rb", "--client", "codex", *other).last.success?
      assert_empty AGENTS.drift(definitions, root: root)
    end
  end

  def test_output_depends_only_on_the_four_sources
    in_copy do |root|
      before = AGENTS.definitions(contract, claude, root: root)
      FileUtils.rm_rf(root.join(".conductor/workflows"))
      FileUtils.rm_rf(root.join(".conductor/skills"))
      FileUtils.rm_rf(root.join(".claude"))
      assert_equal before, AGENTS.definitions(contract, claude, root: root)
    end
  end

  def test_commands_generate_preview_and_check
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      output, status = run_script(root, "generate_claude_agents.rb", "--check")
      assert status.success?, output
      assert_equal "OK: .claude/agents matches the contract, task policy, Claude mapping and personas\n", output

      output, status = run_script(root, "generate_claude_agents.rb")
      assert status.success?, output
      assert_equal "Wrote 0 of 10 definitions to .claude/agents. 10 unchanged.\n", output

      target = dir.join("conductor-reviewer.md")
      edited = target.read.sub("tools: Read, Grep, Glob", "tools: Read, Grep, Glob, Bash")
      target.write(edited)
      output, status = run_script(root, "generate_claude_agents.rb", "--check")
      refute status.success?, output
      assert_includes output, "ERROR: .claude/agents does not match its sources\n" \
                              "  edited: .claude/agents/conductor-reviewer.md\nedited: the file has this script's marker"

      output, status = run_script(root, "generate_claude_agents.rb", "--preview")
      assert status.success?, output
      assert_includes output, "==> .claude/agents/conductor-reviewer.md (edited) <=="
      assert_includes output, "==> .claude/agents/conductor.md (unchanged) <=="
      assert_equal edited, target.read, "--preview must not write"

      # The generator keeps the hand edit and changes nothing else.
      before = snapshot(dir)
      output, status = run_script(root, "generate_claude_agents.rb")
      refute status.success?, output
      assert_includes output, "ERROR: nothing was written. Resolve these paths first.\n" \
                              "  edited: .claude/agents/conductor-reviewer.md\n"
      assert_equal before, listing(dir)

      # After the edit is saved elsewhere and the file is deleted, one file is written.
      target.delete
      output, status = run_script(root, "generate_claude_agents.rb")
      assert status.success?, output
      assert_equal "Wrote 1 of 10 definitions to .claude/agents. 9 unchanged.\n", output
      assert run_script(root, "generate_claude_agents.rb", "--check").last.success?

      output, status = run_script(root, "generate_claude_agents.rb", "--list")
      assert status.success?, output
      assert_equal "#{AGENTS.table(contract, claude)}\n", output

      [%w[--unknown], %w[--check --preview], %w[--use-fallback], %w[--use-fallback turbo]].each do |arguments|
        output, status = run_script(root, "generate_claude_agents.rb", *arguments)
        refute status.success?, "#{arguments.join(' ')}: #{output}"
      end
    end
  end

  def test_commands_report_missing_and_stale_definitions
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      dir.join("conductor-linter.md").delete
      output, status = run_script(root, "generate_claude_agents.rb", "--check")
      refute status.success?, output
      assert_includes output, "  missing: .claude/agents/conductor-linter.md\nmissing: the file does not exist."
      output, = run_script(root, "generate_claude_agents.rb", "--preview")
      assert_includes output, "==> .claude/agents/conductor-linter.md (missing) <=="

      # A stale definition stops the run before the missing file is written.
      retired = dir.join("conductor-tester.md").read.sub("name: conductor-tester", "name: conductor-retired")
      dir.join("conductor-retired.md").write(retired)
      before = snapshot(dir)
      output, status = run_script(root, "generate_claude_agents.rb")
      refute status.success?, "a stale definition must stop the run: #{output}"
      assert_includes output, "  stale: .claude/agents/conductor-retired.md\nstale: a generated definition without a role."
      assert_includes output, "preserve any local edits"
      refute_includes output, "Delete the file."
      refute_includes output, "missing:"
      assert_equal before, listing(dir)
      refute dir.join("conductor-linter.md").exist?

      dir.join("conductor-retired.md").delete
      output, status = run_script(root, "generate_claude_agents.rb")
      assert status.success?, output
      assert_equal "Wrote 1 of 10 definitions to .claude/agents. 9 unchanged.\n", output
      assert dir.join("conductor-linter.md").file?
    end
  end

  def test_commands_reject_an_invalid_mapping_or_contract
    commands = [%w[validate_conductor.rb], %w[validate_conductor.rb --routes], %w[validate_conductor.rb --claude-routes],
                %w[generate_claude_agents.rb], %w[generate_claude_agents.rb --check],
                %w[generate_claude_agents.rb --preview], %w[generate_claude_agents.rb --list]]
    in_copy do |root|
      mapping = root.join(Conductor::CLAUDE_PATH)
      mapping.write(mapping.read.sub("  conductor: read_only", "  conductor: edit_and_execute"))
      before = root.join(AGENTS::OUTPUT_DIR, "conductor.md").read
      commands.each do |command|
        output, status = run_script(root, *command)
        refute status.success?, "#{command.join(' ')}: #{output}"
        assert_includes output, "ERROR: conductor must use the read_only tool profile"
      end
      assert_equal before, root.join(AGENTS::OUTPUT_DIR, "conductor.md").read
    end
    in_copy do |root|
      file = root.join("conductor.yaml")
      file.write(file.read.sub("    max_hops: 1", "    max_hops: 2"))
      commands.each do |command|
        output, status = run_script(root, *command)
        refute status.success?, "#{command.join(' ')}: #{output}"
        assert_includes output, "ERROR: schema /model_policy/fallback/max_hops"
      end
    end
  end

  def test_commands_apply_a_manual_fallback
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      before = snapshot(dir)
      output, status = run_script(root, "generate_claude_agents.rb", "--use-fallback", "critical")
      assert status.success?, output
      assert_equal "Wrote 4 of 10 definitions to .claude/agents. 6 unchanged.\n" \
                   "Manual fallback active for: critical. Record the reason and do not commit.\n", output
      assert_includes dir.join("conductor-reviewer.md").read, "\nmodel: claude-opus-5-5\n"
      assert_includes dir.join("conductor-coder.md").read, "\nmodel: claude-sonnet-5-5\n"
      critical = %w[conductor.md conductor-designer.md conductor-reviewer.md conductor-integrator.md]
      assert_equal before.reject { |entry| critical.include?(entry.first) },
                   listing(dir).reject { |entry| critical.include?(entry.first) }

      # A plain check compares with the primaries and reports the four critical
      # roles as this script's own output. The same check with the flag passes.
      output, status = run_script(root, "generate_claude_agents.rb", "--check")
      refute status.success?, output
      assert_equal 4, output.scan("  changed: ").size
      refute_match(/edited|foreign/, output)
      assert run_script(root, "generate_claude_agents.rb", "--check", "--use-fallback", "critical").last.success?

      output, = run_script(root, "generate_claude_agents.rb", "--list", "--use-fallback", "critical")
      assert_includes output, "| reviewer | conductor-reviewer | read_only | claude-opus-5-5 | none (in use) | high |"
      assert_includes output, "| coder | conductor-coder | edit_and_execute | claude-sonnet-5-5 | claude-opus-5-5 |"

      # Restoring the primaries is the same round trip in reverse.
      output, status = run_script(root, "generate_claude_agents.rb")
      assert status.success?, output
      assert_equal "Wrote 4 of 10 definitions to .claude/agents. 6 unchanged.\n", output
      assert run_script(root, "generate_claude_agents.rb", "--check").last.success?
      assert_equal before.map { |entry| entry.first(3) }, listing(dir).map { |entry| entry.first(3) }

      # A hand edit in another profile stops a fallback before any file changes.
      documenter = dir.join("conductor-documenter.md")
      documenter.write(documenter.read.sub("Prefer concise, factual language.", "Prefer long, flowery language."))
      before = snapshot(dir)
      output, status = run_script(root, "generate_claude_agents.rb", "--use-fallback", "critical")
      refute status.success?, output
      assert_includes output, "ERROR: nothing was written. Resolve these paths first.\n" \
                              "  edited: .claude/agents/conductor-documenter.md\n"
      refute_includes output, "Manual fallback active"
      assert_equal before, listing(dir)
    end
  end

  def test_fallback_refuses_a_hard_link_before_any_write
    in_copy do |root|
      dir = root.join(AGENTS::OUTPUT_DIR)
      reviewer = dir.join("conductor-reviewer.md")
      Dir.mktmpdir do |other|
        outside = Pathname.new(other).join("independent.md")
        begin
          File.link(reviewer, outside)
        rescue NotImplementedError, Errno::EACCES, Errno::EPERM, Errno::EXDEV, Errno::ENOTSUP
          skip "hard links are unavailable here"
        end
        original = outside.binread
        before = snapshot(dir)
        output, status = run_script(root, "generate_claude_agents.rb", "--use-fallback", "critical")
        refute status.success?, output
        assert_includes output, "linked: .claude/agents/conductor-reviewer.md"
        assert_includes output, "hard link"
        assert_equal original, outside.binread
        assert_equal before, listing(dir)
        assert File.identical?(reviewer, outside)
      end
    end
  end

  def test_write_never_replaces_linked_files_or_folders
    in_copy do |root|
      expected = AGENTS.definitions(contract, claude, root: root)
      dir = root.join(AGENTS::OUTPUT_DIR)

      # A definition replaced by a link is refused, even to a generated file.
      Dir.mktmpdir do |elsewhere|
        outside = Pathname.new(elsewhere).join("coder.md")
        outside.write(dir.join("conductor-coder.md").read)
        dir.join("conductor-coder.md").delete
        dir.join("conductor.md").delete
        begin
          File.symlink(outside, dir.join("conductor-coder.md"))
        rescue NotImplementedError, Errno::EACCES, Errno::EPERM
          skip "symbolic links are unavailable here"
        end
        kept = outside.read
        assert_refused(dir, "linked: .claude/agents/conductor-coder.md") { AGENTS.write(expected, root: root) }
        assert_equal kept, outside.read
        refute dir.join("conductor.md").exist?
      end

      Dir.mktmpdir do |elsewhere|
        FileUtils.rm_rf(root.join(".claude"))
        File.symlink(elsewhere, root.join(".claude"))
        error = assert_raises(ArgumentError) { AGENTS.write(expected, root: root) }
        assert_includes error.message, "nothing was written"
        assert_includes error.message, "linked: .claude/agents/conductor.md"
        assert_empty Dir.children(elsewhere)
      end
    end
  end

  def test_manual_fallback_switches_one_profile_to_its_single_alternate
    normal = AGENTS.definitions(contract, claude)
    switched = AGENTS.definitions(contract, claude, fallback: ["critical"])
    changed = switched.reject { |path, content| normal[path] == content }.keys
    critical = %w[conductor conductor-designer conductor-reviewer conductor-integrator]
    assert_equal critical.map { |name| "#{AGENTS::OUTPUT_DIR}/#{name}.md" }, changed
    changed.each do |path|
      assert_includes switched[path], "\nmodel: claude-opus-5-5\neffort: high\n"
      assert_includes switched[path],
                      "\n# Manual fallback active for the critical profile: " \
                      "claude-opus-5-5 replaces claude-fable-5-2. Do not commit.\n"
    end
    # The drift check exposes a fallback, so it cannot be committed unnoticed.
    assert_equal changed.map { |path| "changed: #{path}" }, AGENTS.drift(switched)
    assert_includes AGENTS.table(contract, claude, fallback: ["critical"]),
                    "| reviewer | conductor-reviewer | read_only | claude-opus-5-5 | none (in use) | high |"
    assert_includes AGENTS.table(contract, claude),
                    "| reviewer | conductor-reviewer | read_only | claude-fable-5-2 | claude-opus-5-5 | high |"
    assert_raises(ArgumentError) { AGENTS.definitions(contract, claude, fallback: ["turbo"]) }
  end

  def test_persona_links_keep_their_targets
    in_copy do |root|
      persona = root.join(".conductor/agents/reviewer.md")
      persona.write("#{persona.read}\nUse the [checklist](../skills/review-checklist.md#checklist), " \
                    "the [spec](../../docs/spec.md \"Spec\"), [a site](https://example.com/a) " \
                    "and [the top](#mission).\n")
      body = AGENTS.definitions(contract, claude, root: root).fetch(".claude/agents/conductor-reviewer.md")
      assert_includes body, "[checklist](../../.conductor/skills/review-checklist.md#checklist)"
      assert_includes body, "[spec](../../docs/spec.md \"Spec\")"
      assert_includes body, "[a site](https://example.com/a)"
      assert_includes body, "[the top](#mission)"

      persona.write("#{persona.read}\n[t](../skills/review-checklist.md \"Title\") [abs](/docs/spec.md) " \
                    "[mail](mailto:a@example.com) ![img](../skills/d.png)\n")
      body = AGENTS.definitions(contract, claude, root: root).fetch(".claude/agents/conductor-reviewer.md")
      assert_includes body, "[t](../../.conductor/skills/review-checklist.md \"Title\")"
      assert_includes body, "[abs](/docs/spec.md)"
      assert_includes body, "[mail](mailto:a@example.com)"
      assert_includes body, "![img](../../.conductor/skills/d.png)"

      # Only inline links are re-based, as the link checker reads them. Other
      # link forms, labels and code with brackets stay as written.
      persona.write("#{persona.read}\nA [spaced]( ../skills/review-checklist.md ) link.\n\n" \
                    "See [cl] and [the [review] list](../skills/review-checklist.md).\n\n" \
                    "[cl]: ../skills/review-checklist.md\n[blocker]: must be fixed before merge\n\n" \
                    "Call `handlers[keys[0]](event)` last.\n")
      body = AGENTS.definitions(contract, claude, root: root).fetch(".claude/agents/conductor-reviewer.md")
      assert_includes body, "[spaced]( ../../.conductor/skills/review-checklist.md )"
      assert_includes body, "[the [review] list](../skills/review-checklist.md)"
      assert_includes body, "\n[cl]: ../skills/review-checklist.md\n"
      assert_includes body, "\n[blocker]: must be fixed before merge\n"
      assert_includes body, "`handlers[keys[0]](event)`"

      persona.write("# Reviewer\n\nNo mission heading.\n")
      error = assert_raises(ArgumentError) { AGENTS.definitions(contract, claude, root: root) }
      assert_includes error.message, "needs a `## Mission` section"
    end
  end

  def test_three_dashes_never_reach_the_frontmatter
    # Claude Code 2.1.351 ends the frontmatter at the first `---`, even inside
    # a quoted value, and loads the agent without the keys that follow.
    NATIVE.each do |name|
      text = Conductor.read(ROOT.join(AGENTS::OUTPUT_DIR, "#{name}.md"))
      block = text[/\A---\n(.*?\n)---\n/m, 1]
      refute_includes block, "---", name
      assert block.lines.last.start_with?("description: "), "#{name} must end its frontmatter with the description"
    end

    data = contract
    data["routing_rules"].first["when"] = "request is large --- or ambiguous"
    error = assert_raises(ArgumentError) { AGENTS.definitions(data, claude) }
    assert_equal "the frontmatter of conductor-planner must not contain `---`, found in `description`. " \
                 "Reword the mission or the routing rule, or rename the role or its persona file.", error.message

    data = contract
    data["orchestration"]["name"] = "conductor ---- suite"
    assert_raises(ArgumentError) { AGENTS.definitions(data, claude) }

    in_copy do |root|
      persona = root.join(".conductor/agents/coder.md")
      persona.write(persona.read.sub("coherent edits.", "coherent edits --- and nothing else."))
      error = assert_raises(ArgumentError) { AGENTS.definitions(contract, claude, root: root) }
      assert_includes error.message, "conductor-coder"

      # The same text is harmless in the body, after the closing delimiter.
      persona.write(persona.read.sub(" --- and nothing else.", ".") + "\n---\n\nA rule --- with dashes.\n")
      text = AGENTS.definitions(contract, claude, root: root).fetch(".claude/agents/conductor-coder.md")
      refute_includes text[/\A---\n(.*?\n)---\n/m, 1], "---"
      assert_includes text, "A rule --- with dashes."
    end

    # A role ID may hold dashes, and three in a row would land in `name`.
    data = contract
    data["agents"] << { "id" => "a---b", "type" => "subagent", "profile" => "focused",
                        "persona_file" => ".conductor/agents/linter.md" }
    mapping = claude
    mapping["agent_tools"]["a---b"] = "read_only"
    data["routing_rules"] << { "when" => "never", "send_to" => "a---b" }
    error = assert_raises(ArgumentError) { AGENTS.definitions(data, mapping) }
    assert_includes error.message, "the frontmatter of conductor-a---b must not contain `---`, found in `name`"

    # A persona file name ends up in the sources comment.
    in_copy do |root|
      FileUtils.cp(root.join(".conductor/agents/linter.md"), root.join(".conductor/agents/lint---er.md"))
      data = contract
      data["agents"].find { |agent| agent["id"] == "linter" }["persona_file"] = ".conductor/agents/lint---er.md"
      error = assert_raises(ArgumentError) { AGENTS.definitions(data, claude, root: root) }
      assert_includes error.message, "found in `# Sources`"
    end
  end

  def test_frontmatter_text_is_escaped_or_refused
    assert_equal '"say \\"hi\\" \\\\ now: # ok"', AGENTS.quote('say "hi" \\ now: # ok')
    ["\n", "\r", "\u0000", "\u0007", "\u001b", "\u007f", "\u0080", "\u0085", "\u009f", "\u2028", "\u2029",
     "\ufffe", "\uffff"].each do |char|
      assert_raises(ArgumentError, char.inspect) { AGENTS.quote("a#{char}b") }
    end
    assert_equal "\"caf\u00e9 \u2192\tok\"", AGENTS.quote("caf\u00e9 \u2192\tok")
    error = assert_raises(ArgumentError) { AGENTS.quote("a\u0007b", "the description of conductor-coder") }
    assert_equal "the description of conductor-coder must be a single line of printable text", error.message

    # The orchestration name keeps its own capitals.
    data = contract
    data["orchestration"]["name"] = "QA Toolkit conductor"
    assert_includes AGENTS.definitions(data, claude).fetch(".claude/agents/conductor-planner.md"),
                    "description: \"QA Toolkit conductor planner specialist."
    assert_raises(ArgumentError) { AGENTS.plain("Read\nmodel: other") }
    assert_raises(ArgumentError) { AGENTS.plain("Read # comment") }

    # Contract text written as a multi-line YAML scalar still renders on one line.
    data = contract
    data["routing_rules"].first["when"] = "request is ambiguous\n  or large"
    data["coordination_rules"] << "Stop when\nevidence is missing."
    rendered = AGENTS.definitions(data, claude)
    assert_includes rendered.fetch(".claude/agents/conductor-planner.md"),
                    "Delegate when: request is ambiguous or large.\"\n"
    assert_includes rendered.fetch(".claude/agents/conductor.md"), "\n- Stop when evidence is missing.\n"
    assert_includes rendered.fetch(".claude/agents/conductor.md"), "| read_only | request is ambiguous or large |\n"

    data = contract
    data["routing_rules"].first["when"] = "a | b"
    assert_includes AGENTS.definitions(data, claude).fetch(".claude/agents/conductor.md"), "| read_only | a \\| b |\n"

    in_copy do |root|
      persona = root.join(".conductor/agents/planner.md")
      persona.write(persona.read.sub("low-risk execution plan.") { "plan: \"quoted\" \\ # not a comment" })
      text = AGENTS.definitions(contract, claude, root: root).fetch(".claude/agents/conductor-planner.md")
      fields = Conductor.load_config(text[/\A---\n(.*?\n)---\n/m, 1])
      assert_includes fields["description"], "plan: \"quoted\" \\ # not a comment"
      assert_equal FIELDS, fields.keys

      # A mission may span lines. All of it reaches the description.
      persona.write(persona.read.sub("# not a comment") { "# not a comment\nSecond line." })
      text = AGENTS.definitions(contract, claude, root: root).fetch(".claude/agents/conductor-planner.md")
      assert_includes text, "# not a comment Second line. Delegate when:"
    end
  end

  def test_personas_with_crlf_or_non_ascii_generate_in_any_locale
    in_copy do |root|
      persona = root.join(".conductor/agents/planner.md")
      lf = AGENTS.definitions(contract, claude, root: root)
      persona.binwrite(persona.binread.gsub("\n", "\r\n"))
      assert_equal lf, AGENTS.definitions(contract, claude, root: root)

      # No carriage return reaches a definition, whatever line breaks a persona
      # uses. Otherwise fresh output would differ from itself after a checkout
      # converts line endings, and it would look edited.
      persona.binwrite(persona.binread.sub("\r\n## Output\r\n", "\r\r\n## Output\rMore text.\r\n"))
      stray = AGENTS.definitions(contract, claude, root: root)
      stray.each { |path, content| refute_includes content, "\r", path }
      assert_includes stray.fetch(".claude/agents/conductor-planner.md"), "\n\n## Output\nMore text.\n"
      assert_equal %w[.claude/agents/conductor-planner.md], AGENTS.write(stray, root: root)
      assert_empty AGENTS.drift(stray, root: root)
      assert_empty AGENTS.write(stray, root: root)
      persona.binwrite(persona.binread.sub("\r\r\n## Output\rMore text.\r\n", "\r\n## Output\r\n"))
      assert_equal lf, AGENTS.definitions(contract, claude, root: root)
      assert_equal %w[.claude/agents/conductor-planner.md], AGENTS.write(lf, root: root)

      persona.binwrite(persona.binread.sub("dependencies.", "dependencies \u2192 r\u00e9sum\u00e9.".b))
      expected = AGENTS.definitions(contract, claude, root: root)
      script = root.join("scripts/generate_claude_agents.rb").to_s
      output, status = Open3.capture2e({ "LC_ALL" => "C", "LANG" => "C" }, RbConfig.ruby, script)
      assert status.success?, output
      written = root.join(AGENTS::OUTPUT_DIR, "conductor-planner.md").binread
      assert_equal expected.fetch(".claude/agents/conductor-planner.md").b, written
      assert_includes written, "dependencies \u2192 r\u00e9sum\u00e9.".b

      persona.binwrite("# Planner\n\n## Mission\nBroken \xff byte.\n".b)
      error = assert_raises(ArgumentError) { AGENTS.definitions(contract, claude, root: root) }
      assert_includes error.message, "must be UTF-8 text"
    end
  end

  def test_mapping_must_be_a_regular_file
    in_copy do |root|
      Dir.mktmpdir do |elsewhere|
        file = root.join(Conductor::CLAUDE_PATH)
        FileUtils.mv(file, File.join(elsewhere, "claude.yaml"))
        begin
          File.symlink(File.join(elsewhere, "claude.yaml"), file)
        rescue NotImplementedError, Errno::EACCES, Errno::EPERM
          skip "symbolic links are unavailable here"
        end
        error = assert_raises(ArgumentError) { Conductor.load_claude(root: root) }
        assert_includes error.message, "expected a regular file"
      end
    end
  end

  # --- Documentation and CI --------------------------------------------------

  def test_claude_md_imports_agents_md
    lines = Conductor.read(ROOT.join("CLAUDE.md")).lines
    assert_equal "@AGENTS.md\n", lines.first
    assert_operator lines.size, :<, 200
    assert ROOT.join("AGENTS.md").file?
  end

  def test_delegation_directives_in_claude_md_apply_only_to_the_main_coordinator
    text = Conductor.read(ROOT.join("CLAUDE.md"))
    preamble, heading, remainder = text.partition("### Only when running as the Conductor coordinator")
    refute_empty heading
    directives, _, rest = remainder.partition("### Repository maintenance")
    assert_includes directives, "do not apply to ordinary Claude Code sessions or specialists"
    assert_includes directives, "Set the Agent call's `model` and `effort`"
    assert_includes directives, "omit both overrides"
    refute_match(/Set the Agent call|omit both overrides|For every fresh delegation/, preamble + rest)
  end

  def test_docs_show_the_current_tables_and_diagram
    readme = Conductor.read(ROOT.join("README.md"))
    assert_includes readme, CLAUDE_ROUTES
    guide = Conductor.read(ROOT.join("docs/claude-code.md"))
    assert_includes guide, AGENTS.table(contract, claude)

    tool_lines = claude["tool_profiles"].map { |name, list| "- `#{name}`: #{list.join(', ')}\n" }
    tool_lines.each { |entry| assert_includes guide, entry }

    # The README names the roles by what the mapping lets them do.
    access = claude["agent_tools"].reject { |id, _| id == "conductor" }
    tools = claude["tool_profiles"]
    read_only = access.select { |_, profile| profile == "read_only" }.keys
    runners = access.select { |_, profile| tools.fetch(profile).include?("Bash") }.keys
    assert_includes readme, "The #{sentence(read_only)} list only read tools."
    assert_includes readme, "Only the #{sentence(runners)} list Bash."

    # Every state the generator reports is explained, and so is the evidence.
    ["unchanged", *AGENTS::ADVICE.keys].each { |state| assert_includes guide, "\n| #{state} | " }
    AGENTS::BLOCKING.each { |state| assert_includes guide, "| #{state} | ", state }
    assert_equal AGENTS::BLOCKING.size, guide.scan(" | Refuses |\n").size
    [readme, guide, Conductor.read(ROOT.join("examples/task-flow-claude-code.md"))].each do |text|
      assert_match(/[Nn]o session with a real model is recorded/, text)
    end
    %w[Declared Observed Intended].each { |label| assert_includes guide, "- **#{label}.** " }
    architecture = Conductor.read(ROOT.join("docs/architecture.md"))
    diagram = architecture[/^```mermaid\n(.*?)^```$/m, 1]
    refute_nil diagram, "docs/architecture.md needs a Mermaid diagram"
    ["conductor.yaml", ".conductor/providers/claude.yaml", ".conductor/agents", ".claude/agents",
     "generate_claude_agents.rb", "validate_conductor.rb"].each { |node| assert_includes diagram, node }
  end

  def test_adoption_guide_sequences_work_in_minimal_hosts
    guide = Conductor.read(ROOT.join("docs/adoption-guide.md"))
    listed = lambda do |lead|
      block = guide[/^#{Regexp.escape(lead)}\n((?:- `[^`\n]+`\n)+)/, 1]
      refute_nil block, "the adoption guide must list files after #{lead.inspect}"
      block.scan(/`([^`]+)`/).flatten
    end
    shared = listed.call("Copy these into the host repository:")
    extra = listed.call("**Claude Code.** Keep the mapping and also copy:")
    blocks = guide.scan(/^```sh\n(.*?)^```$/m).flatten.map { |block| block.lines.map(&:chomp) }
    codex = blocks.find { |block| block.any? { |command| command.end_with?(" --routes") } }
    native = blocks.find { |block| block.any? { |command| command.end_with?(" --claude-routes") } }
    refute_nil codex, "the adoption guide must show the Codex-only commands"
    refute_nil native, "the adoption guide must show the Claude Code commands"
    assert_equal ["ruby scripts/validate_conductor.rb --routes", "ruby scripts/check_links.rb"], codex
    assert_equal ["ruby scripts/validate_conductor.rb --claude-routes", "ruby scripts/generate_claude_agents.rb --preview",
                  "ruby scripts/generate_claude_agents.rb", "ruby scripts/generate_claude_agents.rb --check",
                  "ruby scripts/check_links.rb"], native

    host = lambda do |files, &block|
      Dir.mktmpdir do |dir|
        root = Pathname.new(dir).realpath
        files.each do |entry|
          FileUtils.mkdir_p(root.join(entry).dirname)
          FileUtils.cp_r(ROOT.join(entry), root.join(entry))
        end
        block.call(root)
      end
    end
    run = lambda do |root, command|
      script, *arguments = command.delete_prefix("ruby ").split
      output, status = Open3.capture2e(RbConfig.ruby, root.join(script).to_s, *arguments)
      assert status.success?, "#{command} failed in a minimal host:\n#{output}"
      output
    end

    # A Codex-only host omits the Claude mapping, as the guide says.
    assert_includes guide, "**Codex only.** Delete `.conductor/providers/claude.yaml`."
    host.call(shared) do |root|
      root.join(Conductor::CLAUDE_PATH).delete
      assert_equal %w[.conductor conductor.yaml schema scripts], Dir.children(root).sort
      outputs = codex.map { |command| run.call(root, command) }
      assert_equal ["#{CODEX_ROUTES}\n", "OK: markdown links resolve\n"], outputs
      refute root.join(".claude").exist?
    end

    # A new Claude Code host has no definitions until the generator writes them.
    host.call(shared + extra) do |root|
      refute root.join(".claude").exist?
      outputs = native.map { |command| run.call(root, command) }
      assert_equal "#{CLAUDE_ROUTES}\n", outputs[0]
      assert_equal 10, outputs[1].scan(/^==> .* \(missing\) <==$/).size
      assert_equal "Wrote 10 of 10 definitions to .claude/agents. 0 unchanged.\n", outputs[2]
      assert_equal "OK: .claude/agents matches the contract, task policy, Claude mapping and personas\n", outputs[3]
      assert_equal "OK: markdown links resolve\n", outputs[4]
      assert_equal NATIVE.map { |name| "#{name}.md" }.sort, Dir.children(root.join(AGENTS::OUTPUT_DIR)).sort
    end
  end

  def test_documented_commands_exist
    documents.each do |path, text|
      text.scan(%r{ruby ((?:scripts|tests)/[\w./-]+\.rb)((?: --[a-z-]+)*)}) do |script, flags|
        assert SCRIPT_FLAGS.key?(script), "#{path} mentions unknown #{script}"
        assert ROOT.join(script).file?, "#{path} mentions missing #{script}"
        assert_empty flags.split - SCRIPT_FLAGS.fetch(script), "#{path} uses an unknown flag for #{script}"
      end
      # Inline code spans, and command lines inside fenced blocks.
      (text.scan(/`(claude(?: [^`\n]*)?)`/) + text.scan(/^(claude [^\n]*)$/)).flatten.each do |command|
        flags = command.split.select { |word| word.start_with?("-") }
        assert_empty flags - CLAUDE_FLAGS, "#{path} shows an unreviewed flag in `#{command}`"
      end
      text.scan(/\.claude\/agents\/(conductor[\w-]*)\.md/).flatten.each do |name|
        assert_includes NATIVE, name, "#{path} mentions an agent that is not generated"
      end
    end
  end

  def test_link_checker_reads_utf8_in_any_locale
    Dir.mktmpdir do |dir|
      root = Pathname.new(dir)
      FileUtils.mkdir_p(root.join("scripts"))
      FileUtils.cp(ROOT.join("scripts/check_links.rb"), root.join("scripts/check_links.rb"))
      root.join("note.md").write("Arrows \u2192 and [a link](other.md).\n")
      env = { "LC_ALL" => "C", "LANG" => "C" }
      script = root.join("scripts/check_links.rb").to_s
      output, status = Open3.capture2e(env, RbConfig.ruby, script)
      refute status.success?, output
      assert_includes output, "note.md -> missing link target: other.md"

      root.join("other.md").write("# Other\n")
      output, status = Open3.capture2e(env, RbConfig.ruby, script)
      assert status.success?, output

      # A target with a non-ASCII name resolves, and stray bytes do not crash.
      root.join("caf\u00e9.md").write("# Caf\u00e9\n")
      root.join("note.md").write("See [the caf\u00e9](caf\u00e9.md).\n")
      root.join("bytes.md").binwrite("Stray \xff byte and [a link](other.md).\n".b)
      output, status = Open3.capture2e(env, RbConfig.ruby, script)
      assert status.success?, output

      # A titled link resolves, and other folders under .claude/ are not scanned.
      root.join("note.md").write("See [the caf\u00e9](caf\u00e9.md \"A title\") and [more](other.md#part 'Title').\n")
      FileUtils.mkdir_p(root.join(".claude/worktrees/x"))
      root.join(".claude/worktrees/x/notes.md").write("[gone](missing.md)\n")
      output, status = Open3.capture2e(env, RbConfig.ruby, script)
      assert status.success?, output

      # Space around a target does not hide a missing file.
      root.join("note.md").write("See [more]( other.md ) and [gone]( missing.md).\n")
      output, status = Open3.capture2e(env, RbConfig.ruby, script)
      refute status.success?, output
      assert_includes output, "note.md -> missing link target:  missing.md"
      refute_includes output, "other.md"
      root.join("note.md").write("See [more]( other.md ).\n")

      # Generated definitions are checked as well.
      FileUtils.mkdir_p(root.join(".claude/agents"))
      root.join(".claude/agents/x.md").write("[gone](../../missing.md)\n")
      output, status = Open3.capture2e(env, RbConfig.ruby, script)
      refute status.success?, output
      assert_includes output, ".claude/agents/x.md -> missing link target: ../../missing.md"
    end
  end

  def test_fixture_copies_leave_local_claude_files_behind
    Dir.mktmpdir do |dir|
      source = Pathname.new(dir).join("source")
      target = Pathname.new(dir).join("target")
      copy_fixtures(ROOT, source)
      # What a developer's checkout can hold beside the committed agents.
      source.join(".claude/settings.local.json").write("{\"permissions\": {\"allow\": [\"Bash\"]}}\n")
      source.join(".claude/settings.json").write("{}\n")
      FileUtils.mkdir_p(source.join(".claude/worktrees/feature/.claude/agents"))
      source.join(".claude/worktrees/feature/README.md").write("# A worktree\n")
      source.join(".claude/worktrees/feature/.claude/agents/conductor.md").write("---\nname: conductor\n---\n")

      copy_fixtures(source, target)
      assert_equal %w[agents], Dir.children(target.join(".claude"))
      assert_equal NATIVE.map { |name| "#{name}.md" }.sort, Dir.children(target.join(".claude/agents")).sort
      assert_equal %w[.claude .conductor conductor.yaml schema scripts], Dir.children(target).sort
      refute target.join(".claude/settings.local.json").exist?
      refute target.join(".claude/worktrees").exist?
    end

    in_copy do |root|
      assert_equal %w[agents], Dir.children(root.join(".claude"))
      assert_equal %w[.claude .conductor conductor.yaml schema scripts], Dir.children(root).sort
    end
  end

  def test_ci_runs_every_check_without_provider_access
    workflow = Conductor.read(ROOT.join(".github/workflows/validate.yml"))
    commands = workflow.scan(/^\s+run: (.+)$/).flatten
    ["ruby scripts/validate_conductor.rb", "ruby scripts/generate_claude_agents.rb --check",
     "ruby tests/validate_conductor_test.rb", "ruby tests/claude_agents_test.rb", "ruby tests/task_routing_test.rb",
     "ruby scripts/check_links.rb"].each { |command| assert_includes commands, command }
    commands.each { |command| refute_match(/\b(claude|codex|curl|npm)\b/, command) }
    refute_match(/secrets\.|API_KEY|_TOKEN/, workflow)
  end

  private

  def contract
    Conductor.load_config(SOURCE)
  end

  def claude
    Conductor.load_config(CLAUDE_SOURCE)
  end

  def role(data, id)
    data["agents"].find { |agent| agent["id"] == id }
  end

  def definition(name)
    text = Conductor.read(ROOT.join(AGENTS::OUTPUT_DIR, "#{name}.md"))
    match = text.match(/\A---\n(.*?\n)---\n(.*)\z/m)
    refute_nil match, "#{name} must start with YAML frontmatter"
    assert_equal AGENTS::MARKER, match[1].lines.first.chomp
    fields = Conductor.load_config(match[1])
    assert_equal name, fields["name"], "#{name}.md must declare its own name"
    [fields, match[2]]
  end

  def sentence(words)
    "#{words[0...-1].join(', ')} and #{words.last}"
  end

  def tools(fields)
    fields["tools"].sub(/\AAgent\([^)]*\), /, "").split(", ")
  end

  def assert_invalid(label)
    mapping = claude
    yield mapping
    assert_raises(ArgumentError, label) { Conductor.validate_claude!(mapping, contract) }
  end

  # Copies only what the scripts read. From .claude/ that is the agents folder,
  # so local settings and worktrees never reach a test.
  def copy_fixtures(source, target)
    FIXTURES.each do |entry|
      FileUtils.mkdir_p(target.join(entry).dirname)
      FileUtils.cp_r(source.join(entry), target.join(entry))
    end
  end

  def in_copy
    Dir.mktmpdir do |dir|
      root = Pathname.new(dir).realpath
      copy_fixtures(ROOT, root)
      yield root
    end
  end

  # Every entry under a folder: its kind, its bytes or link target, and when it
  # was last written.
  def listing(dir)
    Dir.glob("**/*", File::FNM_DOTMATCH, base: dir).sort.map do |name|
      path = dir.join(name)
      if path.symlink? then [name, "link", File.readlink(path)]
      elsif path.directory? then [name, "folder"]
      else [name, "file", path.binread, path.mtime.to_i]
      end
    end
  end

  # A listing taken after every file was given an old timestamp, so that any
  # later write shows, even one that writes the same bytes.
  def snapshot(dir)
    Dir.glob("**/*", File::FNM_DOTMATCH, base: dir).each do |name|
      path = dir.join(name)
      File.utime(LONG_AGO, LONG_AGO, path) if path.file? && !path.symlink?
    end
    listing(dir)
  end

  # Runs a write that must be refused, and compares the whole folder.
  def assert_refused(dir, *problems)
    before = snapshot(dir)
    error = assert_raises(ArgumentError) { yield }
    assert_equal before, listing(dir), "a refused run must leave #{dir.basename} exactly as it was"
    assert_includes error.message, "nothing was written. Resolve these paths first.\n"
    problems.each { |problem| assert_includes error.message, "  #{problem}" }
    error
  end

  def run_script(root, name, *arguments)
    Open3.capture2e(RbConfig.ruby, root.join("scripts", name).to_s, *arguments)
  end

  def documents
    files = %w[README.md AGENTS.md CLAUDE.md CONTRIBUTING.md CHANGELOG.md]
    files += Dir.glob(%w[docs/*.md examples/*.md], base: ROOT).sort
    files.to_h { |path| [path, Conductor.read(ROOT.join(path))] }
  end
end
