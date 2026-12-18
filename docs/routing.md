# Choose a route for each delegation

The coordinator makes two decisions. First it chooses the specialist with the right responsibilities and tool access. Then it chooses the model and reasoning effort for the work that specialist is about to do. A different model never grants new permissions.

For example, ask a reviewer to check that a public option was renamed consistently. A short search and a known list of files might be enough. If the reviewer then discovers that old clients can silently lose data, stop that task and plan a new review at higher effort. The reviewer stays read-only.

## Start with the task

These examples show the shipped defaults in [routing.yaml](../.conductor/routing.yaml). Users can change them, add task classes or give instructions for a single delegation.

| Assessment | Example for the same reviewer | Codex family and effort | Claude family and effort |
| --- | --- | --- | --- |
| `routine` | Confirm a mechanical rename | Luna high | Haiku low |
| `standard` | Check a bounded fix against its regression test | Sol medium | Sonnet medium |
| `complex` | Trace inconsistent results across three components | Astra high | Opus high |
| `critical` | Check a migration that could destroy data | Astra xhigh | Fable xhigh |

Effort levels are specific to each model. [OpenAI recommends starting Luna at high](https://learn.chatgpt.com/docs/models). The per-model Codex effort lists are project choices and remain unverified in a live client. Check your client before use.

1. Use the user's permitted client, model constraints, cost limits and data boundaries. Check access, tools and context requirements. If constraints conflict, report the conflict.
2. Assess the scope, uncertainty, required evidence and cost of a mistake for this handoff. Use the task's family and effort as a starting point. Adjust either with a task-specific explanation. A short, high-impact change can justify more effort than a large mechanical edit.
3. Within that family, choose the newest eligible release supporting the required effort. Prefer a trusted current inventory. Never infer release order from ID spelling, picker position or a provider's default flag. If release order or availability is unknown, say so.
4. Record the task, role, family, model ID, version, effort, source and reason. Record effective settings separately where visible. Report unexpected substitutions and stop on a mismatch or unverifiable hard requirement.
5. Reassess when the scope changes. Start a fresh specialist for a changed route. Keep the original review and approval boundaries.

The coordinator interprets the request in the client. The [offline command](../scripts/route_task.rb) resolves a **structured assessment** and prints one JSON object. It does not classify prose, query accounts or dispatch work. An operator can run it and give its result to a read-only coordinator.

## Override one decision

Run these commands from the repository root after [setup](../README.md#inspect-the-policy).

```sh
ruby scripts/route_task.rb --client codex --role reviewer --task standard
ruby scripts/route_task.rb --client codex --role reviewer --task standard \
  --family astra --effort high --reason "Trace the intermittent failure across services"
ruby scripts/route_task.rb --client claude --role reviewer --task complex \
  --version 4.7 --reason "Reproduce the original review against the same release"
```

An explicit `--model` supplies its family unless `--family` also constrains it. A version without a model selects within the requested family or the task's default family. Restating a policy pin's family, model or numeric version keeps that pin and its rationale. An effort override by itself does the same. A different family, model or version can replace a pin. The result records the original selection under `displaced_pin`. Its reason never justifies a different older release. All explicit constraints must agree. If no eligible model matches, the command exits nonzero without printing a route.

An older pin requires a nonblank reason. Give a concrete constraint such as reproducing a result or a verified incompatibility with the current release. For an automatic compatibility exception, the resolver records that newer releases are missing or lack the required effort. It never silently lowers effort. A nonblank check cannot judge whether an explanation is persuasive.

## Supply current model information

The bundled catalog is an offline snapshot. New releases become candidates as soon as you put their reviewed metadata in a trusted inventory or update the policy. Confirm release identity and supported effort in the target client and provider documentation. A model listing alone may lack version history. In Codex, check `/model`. An external adapter could read all pages of [app-server model/list](https://learn.chatgpt.com/docs/app-server) and match the returned IDs and supported efforts against reviewed release metadata. No such adapter ships here.

For example, save this YAML as `inventory.yaml` if these are the available Astra choices for this request.

```yaml
client: codex
models:
  gpt-6.3-astra: {family: astra, version: "6.3", efforts: [medium, high, xhigh]}
  gpt-6.2-astra: {family: astra, version: "6.2", efforts: [medium, high]}
```

```sh
ruby scripts/route_task.rb --client codex --role reviewer --task complex --inventory inventory.yaml
```

The inventory **replaces** the eligible set for that request. Omit releases excluded by workspace, plan, context or cost limits. The bundled catalog still identifies known newer releases for the explanation. An inventory can narrow supported efforts for a known ID and introduce new IDs. Widening an existing effort list requires a reviewed policy change. Supply only verified information. Input validation cannot authenticate a catalog or confirm provider access.

Use exact IDs, stable family names and quoted dotted numeric release versions. An inventory cannot relabel a known ID. Version requests compare numerically, so `6.0` also matches `"6"`. Within one client and family, each numeric release must be unique. For instance, `"6.10"` follows `"6.9"`, and `"7"` and `"7.0"` would tie. A different model line can have its own family key. Use Claude API IDs beginning with `claude-` for Claude Code. Model IDs and metadata never set tools.

## Change the defaults

For a private experiment, copy the complete policy and pass `--policy my-routing.yaml`. This affects one resolver invocation, including the task table in advisory session output. To share changes, edit the [policy](../.conductor/routing.yaml) and regenerate the Claude definitions. Add a release under its client's catalog. To add a task, provide `when` and a choice for each client. For example, this entry under `tasks` requests a reproducible comparison.

```yaml
comparison:
  when: "Compare a result against a previous baseline."
  codex: {family: astra, effort: high, model: gpt-6.2-astra, reason: "Match the archived baseline"}
  claude: {family: opus, effort: high, model: claude-opus-4-7, reason: "Match the archived baseline"}
```

Omit `model` to follow compatible releases. A previously current pin without a reason fails validation once the policy includes a newer release. New families and releases use the existing [task schema](../schema/routing.schema.json). New effort vocabulary or client protocols may require code changes. The separately validated startup profiles remain available for direct use and configured fallback.

## Apply the decision in a client

**Codex.** In a local client that supports explicit spawn settings, request the selected model ID and reasoning effort. Give the specialist its persona, scope and evidence requirements. [Custom agent TOML fields](https://learn.chatgpt.com/docs/agent-configuration/subagents) take precedence over requested values. Leave those fields unset when the conductor should choose. The repository does not install TOML agents.

**Claude Code.** These delegation instructions apply only to the main `conductor` session. For an ordinary task, request a supported [family alias and effort](https://code.claude.com/docs/en/sub-agents) on a fresh Agent call when the alias resolves to an eligible release. Never send a full ID as an Agent argument. A matching parent family can retain an older version. Check the effective model and effort in `/tasks`. Stop and report a mismatch or an unverifiable hard requirement.

All Claude outputs check the generated definitions against repository sources first. A temporary profile fallback or other drift suspends task routing, including the plain JSON form. Inspect the differences and restore the normal definitions before resuming. A private `--policy` applies in memory after this check.

| Output | Scope | What it establishes |
| --- | --- | --- |
| No output flag | Either client | Requested route and rationale. Starts nothing |
| `--claude-agents` | Conductor plus a specialist override, full nine-role allowlist | Advisory definitions for `--agents`. The coordinator is asked to omit overrides. A call can still replace the model or effort |
| `--claude-session` | Dedicated conductor with only the chosen specialist | A JSON plan containing `route`, `agents` and `env`. Apply both the agent definitions and the three process variables together |

### Dedicated Claude session

Use this path when the exact version matters, including an older compatibility selection, a family with no supported alias or a manual substitution. The result's `requires_exact` flag indicates that the alias is insufficient. A binding effort requirement also warrants a dedicated session.

Generate and inspect a plan offline. The command clears the previous variable on failure.

```sh
plan=$(ruby scripts/route_task.rb --client claude --role reviewer --task complex \
  --model claude-opus-4-7 --effort xhigh --reason "Match the archived baseline" --claude-session) &&
  printf '%s\n' "$plan"
```

The [forced model variables](https://code.claude.com/docs/en/sub-agents) apply to subagents throughout the process. The coordinator's Agent allowlist therefore includes only the requested specialist. The [effort variable](https://code.claude.com/docs/en/model-config) sets effort for the coordinator too. Use a compatible client, verify charges and review the plan before launching. Claude Code can lower unsupported effort, apply organizational limits or change models under its own rules. These settings cannot guarantee the model ultimately served by the provider.

The following optional shell command **starts Claude Code** with the reviewed plan. Use only output you trust, in the same shell. It passes arguments directly and declines to override conflicting environment settings. It leaves global and project settings alone.

```sh
ruby -rjson -e '
  plan = JSON.parse(ARGV.fetch(0))
  settings = plan.fetch("env")
  keys = %w[CLAUDE_CODE_SUBAGENT_MODEL CLAUDE_CODE_SUBAGENT_MODEL_FORCE CLAUDE_CODE_EFFORT_LEVEL]
  abort "Unexpected plan" unless settings.keys.sort == keys.sort
  keys.each do |key|
    abort "Conflicting setting #{key}" if ENV.key?(key) && ENV[key] != settings.fetch(key)
  end
  exec(settings, "claude", "--agents", JSON.generate(plan.fetch("agents")), "--agent", "conductor")
' "${plan:?Generate a dedicated plan first}"
```

Ask only for the selected role's task. Verify the named delegation, effective settings and returned evidence. Close the dedicated session before continuing with other roles. The normal coordinator retains all nine specialists.

## Manual fallback

After confirming primary unavailability **before work starts**, the operator can request the single named alternate for that task's primary. This example assumes the operator has confirmed the outage and checked permission and cost.

```sh
ruby scripts/route_task.rb --client claude --role reviewer --task routine \
  --fallback-from claude-haiku-5-5 --reason "Confirmed unavailable before review"
```

The [task policy](../.conductor/routing.yaml) maps exact primary IDs to terminal alternates for each client. This example selects Sonnet at the same low effort for the reviewer. Add `--claude-session` to generate the dedicated plan for the alternate. On Codex request the returned ID and effort at spawn.

If the same outage affects the coordinator, the session plan must cover both roles. For example, after confirming Fable is unavailable, run `ruby scripts/route_task.rb --client claude --role reviewer --task critical --fallback-from claude-fable-5-2 --reason "Confirmed unavailable before startup" --claude-session`. With the supplied policy the [dedicated session](#dedicated-claude-session) requests Opus 5.5 at xhigh for both roles. If the coordinator and specialist policies name different alternates for that primary, the resolver refuses the plan.

- The primary must match the unpinned policy choice for this task and effort. With `--inventory`, the policy identifies the prior primary and the inventory must support the alternate. It need not include the unavailable primary. A new inventory-only primary requires an updated policy before it can use a fallback.
- Explicit family, model or version constraints and policy pins block this substitution. A selected alternate must support the original effort. A missing or incompatible mapping stops the request. No provider switch or second hop is authorized.
- The command records the primary, reason and hop count. It does not verify the outage or remember earlier commands. The operator owns approval and must stop after one hop. Never route around a denial or replay a partially completed task.
- Direct startup still uses the separate [profile procedure](claude-code.md#models-effort-and-manual-fallback). The generator's `--use-fallback` affects the entire profile. Its instruction to omit overrides is advisory. Restore the normal project definitions before using task routes again.
