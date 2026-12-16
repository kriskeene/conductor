# frozen_string_literal: true

require "minitest/autorun"
require "pathname"
require "tmpdir"
require_relative "../scripts/validate_conductor"

class ValidateConductorTest < Minitest::Test
  SOURCE = File.read(File.join(Conductor::ROOT, "conductor.yaml")).freeze

  def test_checked_in_contract_and_specialist_assignments
    data = Conductor.load_config(SOURCE)
    Conductor.validate!(data)
    groups = data["agents"].group_by { |agent| agent["profile"] }
    expected = {
      "critical" => %w[conductor designer integrator reviewer],
      "standard" => %w[coder planner researcher tester],
      "focused" => %w[documenter linter]
    }
    assert_equal expected, groups.transform_values { |agents| agents.map { |a| a["id"] }.sort }
  end

  def test_readme_lists_current_routes
    routes = Conductor.route_table(Conductor.load_config(SOURCE))
    refute_empty routes
    assert_includes File.read(File.join(Conductor::ROOT, "README.md")), routes
  end

  def test_rejects_ambiguous_or_unsafe_yaml
    [
      "nested:\n  model: a\n  model: b\n",
      "nested:\n  <<: {model: a}\n  model: b\n",
      "version: 2\n---\nversion: 1\n",
      "a: &first value\nb: *first\n",
      "object: !ruby/object:Object {}\n",
      "agents: ["
    ].each do |source|
      assert_raises(ArgumentError, source) { Conductor.load_config(source) }
    end
  end

  def test_rejects_legacy_or_malformed_contracts
    assert_invalid("v1") { |d| d["version"] = 1 }
    assert_invalid("inline model") { |d| d["agents"].first["model"] = "override" }
    assert_invalid("runtime claim") { |d| d["orchestration"]["runtime_status"] = "running" }
    assert_invalid("missing policy") { |d| d.delete("model_policy") }
    assert_invalid("malformed agent") { |d| d["agents"] << nil }
    assert_invalid("unknown profile") { |d| d["agents"].last["profile"] = "unknown" }
    assert_invalid("missing profile") { |d| d["model_policy"]["profiles"].delete("focused") }
  end

  def test_rejects_unapproved_models_and_efforts
    assert_invalid("unknown model") do |d|
      d.dig("model_policy", "profiles", "standard")["model"] = "unknown"
    end
    assert_invalid("missing fallback") do |d|
      d.dig("model_policy", "profiles", "standard").delete("fallback_model")
    end
    assert_invalid("self fallback") do |d|
      route = d.dig("model_policy", "profiles", "critical")
      route["fallback_model"] = route["model"]
    end
    assert_invalid("critical downgrade") do |d|
      profiles = d.dig("model_policy", "profiles")
      profiles["critical"]["fallback_model"] = profiles["focused"]["model"]
    end
    assert_invalid("unsupported effort") do |d|
      d.dig("model_policy", "profiles", "focused")["reasoning_effort"] = "low"
    end
  end

  def test_rejects_automatic_or_unbounded_fallback
    invalid = { "mode" => "auto", "trigger" => "any_error", "max_hops" => 2, "on_exhaustion" => "retry" }
    invalid.each do |key, value|
      assert_invalid(key) { |d| d.dig("model_policy", "fallback")[key] = value }
    end
  end

  def test_rejects_invalid_delegation
    assert_invalid("duplicate id") { |d| d["agents"] << d["agents"].last.dup }
    assert_invalid("missing conductor") { |d| d["agents"].delete(role(d, "conductor")) }
    assert_invalid("second coordinator") { |d| role(d, "coder")["type"] = "agent" }
    assert_invalid("unreachable role") { |d| role(d, "conductor")["delegates_to"].pop }
    assert_invalid("self delegation") { |d| role(d, "conductor")["delegates_to"] << "conductor" }
    assert_invalid("unknown delegate") { |d| role(d, "conductor")["delegates_to"] << "unknown" }
  end

  def test_rejects_invalid_steps_and_rules
    assert_invalid("unknown step") { |d| d["workflows"]["default"][1] = "unknown" }
    assert_invalid("early return") { |d| d["workflows"]["default"][1] = "conductor" }
    assert_invalid("open workflow") { |d| d["workflows"]["default"].pop }
    assert_invalid("blank condition") { |d| d["routing_rules"].first["when"] = "   " }
    assert_invalid("unknown target") { |d| d["routing_rules"].first["send_to"] = "unknown" }
    assert_invalid("unrouted role") { |d| d["routing_rules"].reject! { |rule| rule["send_to"] == "coder" } }
  end

  def test_rejects_missing_or_mismatched_personas
    assert_invalid("wrong persona") do |d|
      role(d, "coder")["persona_file"] = role(d, "reviewer")["persona_file"]
    end
    assert_invalid("path traversal") { |d| d["agents"].first["persona_file"] = "../README.md" }
    Dir.mktmpdir do |dir|
      data = Conductor.load_config(SOURCE)
      assert_raises(ArgumentError) { Conductor.validate!(data, root: Pathname.new(dir)) }
    end
  end

  private

  def role(data, id)
    data["agents"].find { |agent| agent["id"] == id }
  end

  def assert_invalid(label)
    data = Conductor.load_config(SOURCE)
    yield data
    assert_raises(ArgumentError, label) { Conductor.validate!(data) }
  end
end
