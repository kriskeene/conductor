# Conductor contract v2

[conductor.yaml](../conductor.yaml) is the routing registry. The [personas](../.conductor/agents) specify responsibilities and deliverables. The [workflow playbooks](../.conductor/workflows) are examples for people adapting the default sequence.

## Resolve a role

1. Match the task to a `routing_rules[].when` condition. The conductor chooses which rule applies. Conditions are prose.
2. Find `send_to` in `agents[].id`. Begin and end the workflow with `orchestration.default_entry_agent`.
3. Look up `model_policy.profiles[agent.profile]`. Read `model`, `fallback_model` and `reasoning_effort` together. Model IDs identify terminal choices. They never point to another profile.
4. Read the role's `persona_file` and agree on the expected evidence before work starts.

For example, the reviewer uses the critical profile. The reviewer checks findings against the change and returns residual risks to the conductor. The review stays separate from implementation even when two roles use the same model.

## Manual selection and fallback

The following rules guide the operator. The validator checks policy declarations offline. It has no access to a user's permissions or model catalog.

| Situation | Operator action |
| --- | --- |
| Primary model and configured effort are available and permitted | Select the primary. |
| The primary is confirmed unavailable before work begins | Check the one named fallback in the same client and provider. Confirm effort, context capacity, tools, permissions and budget. Record the role, requested and selected models, effort and reason before proceeding. |
| Fallback unavailable, incompatible effort, unknown availability or unclear cost | Stop and return the unresolved role to the conductor. No chaining or implicit client default. |
| Authentication or permission failure, policy denial, rate limit, timeout or tool error | Stop and resolve the cause. These failures do not authorize substitution. |
| Work has begun or may have produced side effects | Preserve evidence and reconcile the current state before deciding how to resume. Never replay the task through fallback. |

A task that grows in scope goes back to the conductor for replanning. Keep the same approval boundaries when changing a model.

## Migration from version 1

Version 2 changes the wire format. Existing readers must support v2 before adopting the new file. The schema rejects mixed versions.

- Move repeated `model`, `fallback_model` and `reasoning_effort` fields from each agent to a named profile under `model_policy.profiles`. Use `profile` on the agent, including the conductor.
- Replace the former policy prose and example strings with `model_policy.fallback` and the three profile definitions. Keep a single effort for both models in a profile.
- Keep role IDs, persona paths, delegation, workflow order and routing conditions. Remove pinned model and effort lines from personas. Review custom keys against the [closed schema](schema.md).
- Update the schema, validator and tests together. Install the dependency and run the [required checks](../CONTRIBUTING.md). Copy the output of `ruby scripts/validate_conductor.rb --routes` into the README table.

## Native integration remains optional

The contract is `config_first`. A future adapter could generate [local Codex agent TOML](https://learn.chatgpt.com/docs/agent-configuration/subagents) from reviewed personas, mapping `reasoning_effort` to `model_reasoning_effort`. It could inspect every page of the target provider's [app-server model/list](https://learn.chatgpt.com/docs/app-server) response and compare the visible model IDs and supported efforts. That work would need separate permission, failure-handling and integration tests. No adapter, automatic selection or execution service is included.
