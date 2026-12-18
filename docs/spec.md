# Conductor contract v2

[conductor.yaml](../conductor.yaml) registers roles, workflow rules and startup profiles. The [task policy](../.conductor/routing.yaml) supplies model choices for individual delegations. The [personas](../.conductor/agents) specify responsibilities and deliverables. The [workflow playbooks](../.conductor/workflows) are examples for people adapting the default sequence.

## Resolve a role

1. Match the task to a `routing_rules[].when` condition. The conductor chooses which rule applies. Conditions are prose.
2. Find `send_to` in `agents[].id`. Begin and end the workflow with `orchestration.default_entry_agent`.
3. Read the role's `persona_file` and agree on the expected evidence before work starts. Keep the role’s responsibilities, tool limits and review boundaries in force across all model choices.

## Resolve a new delegation

1. Assess the work for this handoff. Choose a task class by scope, ambiguity and impact. The conductor makes this judgment. The [offline resolver](routing.md) takes the chosen class as input.
2. Start with that task’s family and effort for the active client. Honor the user’s explicit family, model, version and effort constraints. Stop on conflicting or unsupported requirements.
3. Choose the newest eligible version in that family that supports the required effort. Compare dotted versions numerically. Use a trusted current inventory when available. The bundled catalog is a snapshot. Its Codex effort lists are project choices, unverified against any live client. An explicit older pin requires a reason, such as reproducing a regression.
4. Record the role, task, chosen family, model ID, version, effort and reason. Confirm permissions, context, tool availability and cost before proceeding. Verify the effective settings in the client and report any mismatch.

For example, a reviewer checking a spelling change can take a routine route. The same reviewer checking a migration that could drop data can take a critical route. Both reviews stay independent of implementation.

## Startup profiles and manual fallback

For the static defaults, read `model`, `fallback_model` and `reasoning_effort` together from `model_policy.profiles[agent.profile]`. Claude Code uses the corresponding profile in the [Claude mapping](../.conductor/providers/claude.yaml). The generated definitions set its primary model and effort. These IDs are terminal choices and never refer to another profile.

Fallback is a separate operator decision. Both paths below preserve effort and allow one hop within the same client.

- **Task route.** Use the primary model ID in the task policy’s `fallbacks` map for the active client. All four supplied task classes have an alternate. Only the operator can request it with `--fallback-from PRIMARY_ID --reason TEXT`. Explicit family, model or version constraints and a policy pin block substitution. See [task routing](routing.md).
- **Direct startup.** Use the profile’s named alternate. In Claude Code, `--use-fallback` changes all definitions in a profile. While the definitions drift, including during this switch, every Claude route request stops until the primary definitions are restored.

| Situation | Operator action |
| --- | --- |
| Primary model and configured effort are available and permitted | Select the primary. |
| The primary is confirmed unavailable before work begins | Check the one named fallback in the same client and provider. Confirm effort, context capacity, tools, permissions and budget. Record the role, requested and selected models, effort and reason before proceeding. |
| Fallback unavailable, incompatible effort, unknown availability or unclear cost | Stop and return the unresolved role to the conductor. No chaining or implicit client default. |
| Authentication or permission failure, policy denial, rate limit, timeout or tool error | Stop and resolve the cause. These failures do not authorize substitution. |
| Work has begun or may have produced side effects | Preserve evidence and reconcile the current state before deciding how to resume. Never replay the task through fallback. |

A task that grows in scope goes back to the conductor for replanning. Keep the same approval boundaries when changing a model.

The [Claude Code guide](claude-code.md) covers both procedures and the model changes Claude Code can make on its own.

## Migration from version 1

Version 2 changes the wire format. Existing readers must support v2 before adopting the new file. The schema rejects mixed versions.

- Move repeated `model`, `fallback_model` and `reasoning_effort` fields from each agent to a named profile under `model_policy.profiles`. Use `profile` on the agent, including the conductor.
- Replace the former policy prose and example strings with `model_policy.fallback` and the three profile definitions. Keep a single effort for both models in a profile.
- Keep role IDs, persona paths, delegation, workflow order and routing conditions. Remove pinned model and effort lines from personas. Review custom keys against the [closed schema](schema.md).
- Update the schema, validator and tests together. Install the dependency and run the [required checks](../CONTRIBUTING.md). Copy the output of `ruby scripts/validate_conductor.rb --routes` into the README table.

## Native integration

The contract stays `config_first`. The resolver computes a route offline. Only the client can start a specialist.

**Claude Code.** The [generator](../scripts/generate_claude_agents.rb) renders one native definition per role into [.claude/agents](../.claude/agents), mapping `reasoning_effort` to `effort`. Claude Code loads and runs them. The conductor can request a family alias and effort per Agent call. A per-call argument can override a definition, including a manual profile substitution. For an exact version, use the [dedicated session plan](routing.md). Its allowlist contains only the selected specialist. Its effort also applies to the main session. See the [Claude Code guide](claude-code.md) and the [architecture notes](architecture.md).

**Codex.** Where [local Codex](https://learn.chatgpt.com/docs/agent-configuration/subagents) supports it, request the model and reasoning effort explicitly for each spawn. A custom agent TOML setting for either field takes precedence over that request. Conductor does not register agents. A future adapter could export reviewed personas to TOML, mapping `reasoning_effort` to `model_reasoning_effort`. It could inspect every page of the target provider's [app-server model/list](https://learn.chatgpt.com/docs/app-server) response and compare the visible model IDs and supported efforts. That work would need separate permission, failure-handling and integration tests.
