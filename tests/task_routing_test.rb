# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "pathname"
require "rbconfig"
require "tmpdir"
require "yaml"

# Exercise the public command without installing a client or contacting a model.
class TaskRoutingTest < Minitest::Test
  ROOT = Pathname(__dir__).parent.realpath
  SCRIPT = ROOT.join("scripts/route_task.rb").to_s

  def test_one_specialist_can_take_different_routes_for_each_task
    expected = {
      "routine" => [%w[luna high], %w[haiku low]],
      "standard" => [%w[sol medium], %w[sonnet medium]],
      "complex" => [%w[astra high], %w[opus high]],
      "critical" => [%w[astra xhigh], %w[fable xhigh]]
    }
    expected.each do |task, routes|
      %w[codex claude].zip(routes).each do |client, (family, effort)|
        result = route(client: client, role: "coder", task: task)
        assert_equal [client, "coder", task, family, effort],
                     result.values_at("client", "role", "task", "family", "effort")
        entry = policy.fetch("catalogs").fetch(client).fetch(result.fetch("model"))
        assert_equal [family, entry.fetch("version")], [entry.fetch("family"), result.fetch("version")]
        assert_includes entry.fetch("efforts"), effort
        refute result.fetch("pinned")
        refute result.fetch("requires_exact")
        assert_equal "policy", result.fetch("source")
        refute_empty result.fetch("reason").strip
      end
    end
  end

  def test_newest_release_can_be_pinned_by_an_equivalent_numeric_version_or_id
    [{ version: "6.0" }, { model: "gpt-6-luna" }].each do |constraint|
      result = route(task: "routine", **constraint)
      assert_equal %w[gpt-6-luna 6], result.values_at("model", "version")
      assert result.fetch("pinned")
      assert result.fetch("requires_exact")
    end
    ["06", "6.00", "6.beta", "6..", "6\n"].each { |version| reject_route(task: "routine", version: version) }
  end

  def test_newest_version_uses_numeric_components_within_the_chosen_family
    models = {
      "gpt-6.10-astra" => model("astra", "6.10"),
      "gpt-7-sol" => model("sol", "7"),
      "gpt-6.9-astra" => model("astra", "6.9")
    }
    with_file("client" => "codex", "models" => models) do |path|
      result = route(inventory: path)
      assert_equal %w[gpt-6.10-astra 6.10], result.values_at("model", "version")
      assert_equal "gpt-7-sol", route(inventory: path, family: "sol").fetch("model")
      assert_equal "gpt-7-sol", route(inventory: path, model: "gpt-7-sol").fetch("model")
    end
  end

  def test_compatibility_can_justify_an_older_release_but_never_lower_the_requested_effort
    models = {
      "gpt-7-astra" => model("astra", "7", ["medium"]),
      "gpt-6.10-astra" => model("astra", "6.10", ["high"])
    }
    with_file("client" => "codex", "models" => models) do |path|
      result = route(inventory: path)
      assert_equal %w[gpt-6.10-astra high], result.values_at("model", "effort")
      assert_includes result.fetch("reason"), "gpt-7-astra lacks high effort."
      assert result.fetch("requires_exact")
      refute result.fetch("pinned")
      assert_equal "gpt-7-astra", route(inventory: path, effort: "medium").fetch("model")
      reject_route(inventory: path, effort: "xhigh")
      reject_route(inventory: path, model: "gpt-7-astra")
      reject_route(inventory: path, family: "luna")
    end
  end

  def test_inventory_replaces_offline_choices_without_silently_switching_clients
    available = { "gpt-6.2-astra" => policy.fetch("catalogs").fetch("codex").fetch("gpt-6.2-astra") }
    with_file("client" => "codex", "models" => available) do |path|
      selected = route(inventory: path)
      assert_equal %w[codex gpt-6.2-astra high], selected.values_at("client", "model", "effort")
      assert_includes selected.fetch("reason"), "gpt-6.3-astra is absent from the inventory."
      assert selected.fetch("requires_exact")
      refute selected.fetch("pinned")
      assert_equal "inventory", selected.fetch("source")
      assert_includes reject_route(inventory: path, model: "gpt-6.3-astra"), "absent from the codex inventory"
      reject_route(inventory: path, client: "claude")
    end
  end

  def test_older_pins_need_a_reason_and_conflicting_requests_fail
    reason = "Reproduce a regression on the previous release"
    models = {
      "gpt-6.9-astra" => model("astra", "6.9"),
      "gpt-6.10-astra" => model("astra", "6.10"),
      "gpt-6.9-sol" => model("sol", "6.9")
    }
    with_file("client" => "codex", "models" => models) do |path|
      reject_route(inventory: path, model: "gpt-6.9-astra")
      reject_route(inventory: path, version: "6.9", reason: "  ")
      pinned = route(inventory: path, version: "6.9", reason: reason)
      assert_equal %w[astra gpt-6.9-astra 6.9], pinned.values_at("family", "model", "version")
      assert pinned.fetch("pinned")
      assert pinned.fetch("requires_exact")
      assert_includes pinned.fetch("reason"), reason
      assert_includes pinned.fetch("reason"), "Explicit older release in place of gpt-6.10-astra."
      assert_equal "gpt-6.9-sol", route(inventory: path, family: "sol", version: "6.9").fetch("model")
      reject_route(inventory: path, model: "gpt-6.9-astra", family: "sol", reason: reason)
      reject_route(inventory: path, model: "gpt-6.9-astra", version: "6.10", reason: reason)
      reject_route(inventory: path, version: "999", reason: reason)
    end
  end

  def test_policy_pin_survives_matching_constraints_and_effort_overrides
    config = policy
    choice = config.fetch("tasks").fetch("complex").fetch("claude")
    choice.merge!("model" => "claude-opus-4-7", "reason" => "Match the archived baseline")
    with_file(config) do |path|
      args = { client: "claude", role: "reviewer", policy: path }
      [{}, { family: "opus" }, { effort: "xhigh" }, { model: "claude-opus-4-7" },
       { version: "4.7.0" }, { family: "opus", effort: "low", reason: "Confirm the error path" }].each do |options|
        result = route(**args, **options)
        assert_equal "claude-opus-4-7", result.fetch("model")
        assert_equal options.fetch(:effort, "high"), result.fetch("effort")
        assert result.fetch("pinned")
        assert result.fetch("requires_exact")
        assert_includes result.fetch("reason"), choice.fetch("reason")
        assert_includes result.fetch("reason"), options[:reason] if options[:reason]
        refute result.key?("displaced_pin")
      end
      # An inventory that lacks the pin cannot implicitly upgrade the task.
      models = config.fetch("catalogs").fetch("claude").slice("claude-opus-5-5")
      with_file("client" => "claude", "models" => models) do |inventory|
        reject_route(**args, family: "opus", inventory: inventory)
      end
    end
  end

  def test_replacing_a_policy_pin_records_it_without_reusing_its_reason
    config = policy
    choice = config.fetch("tasks").fetch("complex").fetch("claude")
    choice.merge!("model" => "claude-opus-4-7", "reason" => "Match the archived baseline")
    config["catalogs"]["claude"]["claude-opus-sample"] = model("opus", "4.6")
    with_file(config) do |path|
      args = { client: "claude", policy: path }
      reject_route(**args, version: "4.6")
      [
        [{ family: "sonnet" }, "claude-sonnet-5-5"],
        [{ model: "claude-opus-5-5" }, "claude-opus-5-5"],
        [{ version: "4.6", reason: "Check an earlier regression" }, "claude-opus-sample"]
      ].each do |options, expected|
        result = route(**args, **options)
        assert_equal expected, result.fetch("model")
        assert_equal choice.slice("family", "model", "reason").merge("version" => "4.7"),
                     result.fetch("displaced_pin")
        refute_includes result.fetch("reason"), choice.fetch("reason")
      end
    end
  end

  def test_older_policy_pins_also_require_a_rationale
    config = policy
    choice = config.fetch("tasks").fetch("complex").fetch("codex")
    choice["model"] = "gpt-6.2-astra"
    with_file(config) { |path| reject_route(policy: path) }
    choice["reason"] = "Compare against the previous baseline"
    with_file(config) do |path|
      pinned = route(policy: path)
      assert_equal choice.fetch("model"), pinned.fetch("model")
      assert_includes pinned.fetch("reason"), choice.fetch("reason")
    end
  end

  def test_users_can_add_tasks_and_model_families_in_policy
    config = policy
    config["catalogs"]["codex"]["gpt-sample-v2"] = model("sample", "2")
    config["tasks"]["checks"] = {
      "when" => "Review a reproducible failure",
      "codex" => { "family" => "sample", "effort" => "high" },
      "claude" => { "family" => "sonnet", "effort" => "medium" }
    }
    with_file(config) do |path|
      result = route(policy: path, task: "checks", role: "reviewer")
      assert_equal %w[reviewer sample gpt-sample-v2 2 high],
                   result.values_at("role", "family", "model", "version", "effort")
    end
    config["tasks"]["checks"]["codex"]["family"] = "missing"
    with_file(config) { |path| reject_route(policy: path, task: "checks") }
  end

  def test_ambiguous_invalid_and_cross_client_inventories_are_rejected
    [
      { "gpt-a" => model("astra", "7"), "gpt-b" => model("astra", "7") },
      { "gpt-a" => model("astra", "7"), "gpt-b" => model("astra", "7.0") },
      { "gpt-a" => model("astra", "7.beta") },
      { "gpt-a" => model("astra", 7.1) },
      { "gpt-a" => model("astra", "7", []) },
      { "gpt-a" => model("astra", "7").merge("tools" => ["Bash"]) },
      { "claude-opus-5-5" => model("astra", "7") },
      { "gpt-bad\nname" => model("astra", "7") },
      {}
    ].each do |models|
      with_file("client" => "codex", "models" => models) { |path| reject_route(inventory: path) }
    end
    with_file("client" => "claude", "models" => { "sample-v7" => model("opus", "7") }) do |path|
      assert_includes reject_route(client: "claude", inventory: path), "sample-v7 does not belong to claude"
    end
    with_file("client" => "codex", "models" => { "gpt-a" => model("astra", "7") }, "extra" => true) do |path|
      reject_route(inventory: path)
    end
  end

  def test_inventory_can_narrow_but_never_widen_policy_efforts
    models = { "gpt-6.2-astra" => model("astra", "6.2.0", ["high"]) }
    with_file("client" => "codex", "models" => models) do |path|
      assert_equal "gpt-6.2-astra", route(inventory: path).fetch("model")
      reject_route(inventory: path, effort: "medium")
    end
    models["gpt-6.2-astra"] = model("astra", "6.2", %w[high max])
    with_file("client" => "codex", "models" => models) do |path|
      assert_includes reject_route(inventory: path), "inventory widens the allowed efforts of gpt-6.2-astra"
    end
  end

  def test_inventory_cannot_relabel_known_models_or_grant_claude_ultra_effort
    [model("astra", "8"), model("sample", "6.3")].each do |entry|
      with_file("client" => "codex", "models" => { "gpt-6.3-astra" => entry }) do |path|
        reject_route(inventory: path, model: "gpt-6.3-astra")
      end
    end
    models = { "claude-opus-7" => model("opus", "7", %w[high ultra]) }
    with_file("client" => "claude", "models" => models) do |path|
      reject_route(client: "claude", inventory: path, effort: "ultra")
      reject_route(client: "claude", inventory: path, effort: "high")
    end
  end

  def test_invalid_requests_never_emit_a_route
    reject_route("--client", "codex")
    reject_route("--effort", "medium", effort: "high")
    assert_includes reject_route("--reason", "--model"), "missing value for --reason"
    reject_route(client: "other")
    reject_route(role: "conductor")
    reject_route(role: "../planner")
    reject_route(task: "unknown")
    reject_route(effort: "unknown")
    assert_includes reject_route(client: "claude", model: "gpt-6.3-astra"), "absent from the claude policy catalog"
    reject_route(claude_agents: true)
    reject_route(unrecognized: true)
  end

  def test_new_claude_family_uses_an_exact_session_definition_without_guessing_an_alias
    models = { "claude-sample-2" => model("sample", "2") }
    with_file("client" => "claude", "models" => models) do |path|
      args = { client: "claude", role: "reviewer", family: "sample", inventory: path }
      result = route(**args)
      assert result.fetch("requires_exact")
      refute result.fetch("pinned")
      agents = route(**args, claude_agents: true)
      assert_equal "claude-sample-2", agents.dig("conductor-reviewer", "model")
      assert_equal %w[Glob Grep Read], agents.dig("conductor-reviewer", "tools").sort
    end
  end

  def test_claude_session_pin_preserves_the_coordinator_and_specialist_boundaries
    before = definitions
    agents = route(client: "claude", role: "reviewer", model: "claude-opus-4-7", effort: "xhigh",
                   reason: "Reproduce an older review", claude_agents: true)
    assert_equal %w[conductor conductor-reviewer], agents.keys.sort
    reviewer = agents.fetch("conductor-reviewer")
    assert_equal %w[claude-opus-4-7 xhigh], reviewer.values_at("model", "effort")
    assert_equal %w[Glob Grep Read], reviewer.fetch("tools").sort
    contract = YAML.safe_load_file(ROOT.join("conductor.yaml"))
    delegates = contract.fetch("agents").find { |agent| agent["id"] == "conductor" }
    names = delegates.fetch("delegates_to").map { |id| "conductor-#{id}" }.join(", ")
    assert_equal ["Agent(#{names})", "Glob", "Grep", "Read"], agents.fetch("conductor").fetch("tools").sort
    pin = agents.fetch("conductor").fetch("prompt").partition("### Session pin").last
    %w[conductor-reviewer claude-opus-4-7 xhigh].each { |term| assert_includes pin, term }
    assert_includes pin, "This pin takes precedence over task defaults."
    assert_includes pin, "This instruction is advisory. A call override wins over the definition."
    assert_match(/omit.*model.*effort/i, pin)
    agents.each do |name, definition|
      refute_empty definition.fetch("description")
      persona = ROOT.join(".conductor/agents/#{name.delete_prefix('conductor-')}.md").read
      assert_includes definition.fetch("prompt"), persona.lines.first.strip
      assert_includes definition.fetch("prompt"), "### Coordination rules"
    end
    assert_equal before, definitions
  end

  def test_every_shipped_task_has_one_manual_alternate_independent_of_role
    reason = "Operator confirmed the primary unavailable before starting"
    %w[codex claude].each do |client|
      policy.fetch("tasks").each_key do |task|
        args = { client: client, role: "reviewer", task: task }
        primary = route(**args)
        from = primary.fetch("model")
        target = policy.fetch("fallbacks").fetch(client).fetch(from)
        result = route(**args, fallback_from: from, reason: reason)
        assert_equal [client, "reviewer", task, target, primary.fetch("effort"), from, 1],
                     result.values_at("client", "role", "task", "model", "effort", "fallback_from", "fallback_hops")
        assert result.fetch("requires_exact")
        assert_includes result.fetch("reason"), reason
        refute primary.key?("fallback_from")
      end
    end
  end

  def test_fallback_cannot_chain_or_override_constraints
    args = { task: "routine", fallback_from: "gpt-6-luna", reason: "Confirmed outage" }
    reject_route(**args.except(:reason))
    reject_route(**args, fallback_from: "gpt-6.2-sol") # The first alternate has a fallback of its own.
    reject_route(**args, fallback_from: "claude-haiku-5-5")
    reject_route(**args, family: "luna")
    reject_route(**args, model: "gpt-6-luna")
    reject_route(**args, version: "6")
    config = policy
    config["tasks"]["routine"]["codex"]["model"] = "gpt-6-luna"
    with_file(config) { |path| assert_includes reject_route(**args, policy: path), "policy pin" }
  end

  def test_manual_alternate_must_support_the_selected_effort_in_the_inventory
    args = { fallback_from: "gpt-6.3-astra", effort: "xhigh", reason: "Confirmed outage" }
    alternate = { "gpt-6.2-astra" => model("astra", "6.2", %w[xhigh]) }
    with_file("client" => "codex", "models" => alternate) do |path|
      result = route(**args, inventory: path)
      assert_equal %w[gpt-6.2-astra xhigh inventory], result.values_at("model", "effort", "source")
      reject_route(**args, effort: "high", inventory: path)
    end
    with_file("client" => "codex", "models" => { "gpt-6.2-sol" => model("sol", "6.2", %w[xhigh]) }) do |path|
      reject_route(**args, inventory: path)
    end
  end

  def test_fallback_map_requires_distinct_known_ids_in_one_catalog_with_a_shared_effort
    config = policy
    ["gpt-6-luna", "gpt-unknown", "claude-sonnet-5-5", ["gpt-6.2-sol"]].each do |alternate|
      config["fallbacks"]["codex"] = { "gpt-6-luna" => alternate }
      with_file(config) { |path| reject_route(policy: path) }
    end
    config["fallbacks"]["codex"] = { "gpt-unknown" => "gpt-6-luna" }
    with_file(config) { |path| reject_route(policy: path) }
    config["catalogs"]["codex"]["gpt-only-low"] = model("sample", "1", %w[low])
    config["fallbacks"]["codex"] = { "gpt-only-low" => "gpt-6.2-astra" }
    with_file(config) { |path| assert_includes reject_route(policy: path), "no shared effort" }
    config = policy
    config["fallbacks"]["unknown"] = {}
    with_file(config) { |path| assert_includes reject_route(policy: path), "/fallbacks" }
    config.delete("fallbacks")
    with_file(config) do |path|
      assert_equal "gpt-6.3-astra", route(policy: path).fetch("model")
      reject_route(policy: path, fallback_from: "gpt-6.3-astra", reason: "Confirmed outage")
    end
  end

  def test_critical_fallback_never_starts_the_coordinator_on_the_unavailable_primary
    args = { client: "claude", role: "reviewer", task: "critical", fallback_from: "claude-fable-5-2",
             reason: "Primary unavailable before startup" }
    plan = route(**args, claude_session: true)
    alternate = "claude-opus-5-5"
    assert_equal alternate, plan.dig("env", "CLAUDE_CODE_SUBAGENT_MODEL")
    assert_equal "xhigh", plan.dig("env", "CLAUDE_CODE_EFFORT_LEVEL")
    assert_equal 1, plan.dig("route", "fallback_hops")
    [plan.fetch("agents"), route(**args, claude_agents: true)].each do |agents|
      assert_equal alternate, agents.dig("conductor", "model")
      assert_equal alternate, agents.dig("conductor-reviewer", "model")
      assert_equal %w[Read Grep Glob], agents.dig("conductor-reviewer", "tools")
    end
    config = policy
    config["fallbacks"]["claude"]["claude-fable-5-2"] = "claude-sonnet-5-5"
    with_file(config) do |path|
      error = reject_route(**args, policy: path, claude_session: true)
      assert_includes error, "differs from the coordinator fallback"
    end
  end

  def test_dedicated_session_limits_forced_settings_to_a_single_specialist
    before = definitions
    args = { client: "claude", role: "reviewer", task: "routine", claude_session: true,
             fallback_from: "claude-haiku-5-5", reason: "Confirmed outage" }
    plan = route(**args)
    assert_equal %w[agents env route], plan.keys.sort
    assert_equal %w[claude-sonnet-5-5 low claude-haiku-5-5], plan.fetch("route").values_at("model", "effort", "fallback_from")
    assert_equal({ "CLAUDE_CODE_SUBAGENT_MODEL" => "claude-sonnet-5-5", "CLAUDE_CODE_SUBAGENT_MODEL_FORCE" => "1",
                   "CLAUDE_CODE_EFFORT_LEVEL" => "low" }, plan.fetch("env"))
    agents = plan.fetch("agents")
    assert_equal %w[conductor conductor-reviewer], agents.keys.sort
    assert_equal %w[Agent(conductor-reviewer) Glob Grep Read], agents["conductor"].fetch("tools").sort
    assert_equal %w[Glob Grep Read], agents["conductor-reviewer"].fetch("tools").sort
    assert_equal %w[claude-sonnet-5-5 low], agents["conductor-reviewer"].values_at("model", "effort")
    assert_equal "low", agents["conductor"].fetch("effort")
    assert_equal "claude-fable-5-2", agents["conductor"].fetch("model")
    %w[prompt description].each { |key| refute_includes agents["conductor"].fetch(key), "claude --agent conductor" }
    refute_includes agents["conductor"].fetch("prompt"), "### Workflows"
    assert_equal before, definitions
    reject_route(**args, claude_agents: true)
    reject_route(claude_session: true)
  end

  def test_advisory_session_renders_the_supplied_policy_table
    config = policy
    config["tasks"]["complex"]["claude"] = { "family" => "sonnet", "effort" => "xhigh" }
    with_file(config) do |path|
      agents = route(client: "claude", policy: path, claude_agents: true)
      prompt = agents.fetch("conductor").fetch("prompt")
      assert_includes prompt, "| sonnet | claude-sonnet-5-5 | xhigh | prefer newest |"
      refute_includes prompt, "| opus | claude-opus-5-5 | high | prefer newest |"
      assert_equal %w[claude-sonnet-5-5 xhigh], agents.fetch("conductor-coder").values_at("model", "effort")
    end
  end

  private

  def policy
    YAML.safe_load_file(ROOT.join(".conductor/routing.yaml"))
  end

  def definitions
    Dir.glob(ROOT.join(".claude/agents/*.md")).to_h { |path| [path, File.binread(path)] }
  end

  def model(family, version, efforts = ["high"])
    { "family" => family, "version" => version, "efforts" => efforts }
  end

  def with_file(data)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "fixture.json")
      File.write(path, JSON.generate(data))
      yield path
    end
  end

  def invoke(options, *extra)
    args = { client: "codex", role: "coder", task: "complex" }.merge(options).flat_map do |key, value|
      flag = "--#{key.to_s.tr('_', '-')}"
      value == true ? [flag] : [flag, value]
    end
    Open3.capture3(RbConfig.ruby, SCRIPT, *args, *extra)
  end

  def route(**options)
    stdout, stderr, status = invoke(options)
    assert status.success?, "#{options.inspect}: #{stderr}"
    JSON.parse(stdout)
  end

  def reject_route(*extra, **options)
    stdout, stderr, status = invoke(options, *extra)
    refute status.success?, [options, *extra].inspect
    assert_empty stdout, options.inspect
    refute_empty stderr, options.inspect
    stderr
  end
end
