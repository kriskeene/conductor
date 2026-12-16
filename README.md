# Conductor

Conductor is a configuration-first toolkit for dividing software changes among a coordinator and nine specialist roles. It records who owns each step, which model to select and what evidence to bring back for review.

[conductor.yaml](conductor.yaml) defines the roles, model choices, handoffs and default workflow. The [personas](.conductor/agents) describe what each role returns. You can validate the contract and print its routes locally without a Codex account.

**Execution boundary.** `runtime_status: config_first` means a person or a separate tool applies these instructions. The scripts don't start agents, call models, detect availability, retry work or enforce approvals.

## Inspect the policy

Use Ruby 3.4 with RubyGems and its bundled Minitest. Install the schema validator once, then run these commands from the repository root.

```sh
gem install json_schemer -v 2.5.0 --no-document
ruby scripts/validate_conductor.rb --routes
ruby tests/validate_conductor_test.rb
ruby scripts/check_links.rb
```

The first Ruby command validates the JSON Schema, YAML and repository references before printing the table below. Omit `--routes` for a short status. The tests compare the table against this README and exercise invalid configurations. The [CI workflow](.github/workflows/validate.yml) runs the same checks. See the [v2 migration notes](docs/spec.md) for changes to the agent fields.

## Model routing

| Profile | Roles | Primary | Manual fallback | Effort |
| --- | --- | --- | --- | --- |
| critical | conductor, designer, reviewer, integrator | gpt-6.3-astra | gpt-6.2-astra | high |
| standard | planner, researcher, coder, tester | gpt-6.2-sol | gpt-6.3-astra | medium |
| focused | linter, documenter | gpt-6-luna | gpt-6.2-sol | high |

The critical roles resolve design tradeoffs, review risk or reconcile work across components. Sol handles bounded planning, implementation and testing. Luna handles mechanical checks and edits to known facts. Hand a design question found during a documentation edit back to the designer.

These are project choices based on OpenAI's [model guide](https://learn.chatgpt.com/docs/models) and [subagent guide](https://learn.chatgpt.com/docs/agent-configuration/subagents), reviewed December 16, 2026. Availability varies by account, workspace and client.

**Before starting a role**, check the model and effort in the target Codex client, for example with `/model` in the CLI. If the primary is confirmed unavailable, an operator may select the listed fallback once at the same effort. Confirm access, task fit and cost first. Stop if either the reason or the alternative is unclear. Never follow another row's fallback. The [selection rules](docs/spec.md) cover denials, partial work and handoffs.

## Follow a change

For a [bug fix](.conductor/workflows/bugfix.md), the conductor asks the researcher to identify the failure path. The planner proposes the smallest fix. The coder implements it, then the tester supplies a regression case and the linter reports static checks. The reviewer checks the diff against that evidence. The conductor records remaining risks and returns the result.

For example, suppose the reviewer is about to start and the workspace lacks the primary Astra model. Check whether the alternate Astra model supports high effort. If it does, record the substitution and the reason. Otherwise leave the review pending. A successful lint pass cannot close the review.

The full default sequence is

`conductor → planner → researcher → designer → coder → tester → linter → reviewer → integrator → documenter → conductor`

The [conductor](.conductor/agents/conductor.md) selects the smallest useful workflow. Once changes are stable, testing and linting may overlap if they won't write to the same files. Review follows both results. Use the integrator only when outputs need reconciliation.

| Handoff | Expected evidence |
| --- | --- |
| [Planner](.conductor/agents/planner.md) and [researcher](.conductor/agents/researcher.md) | Ordered steps, dependencies, file references and open questions |
| [Designer](.conductor/agents/designer.md) | Interfaces, tradeoffs and constraints |
| [Coder](.conductor/agents/coder.md) | Scoped diff and implementation notes |
| [Tester](.conductor/agents/tester.md) and [linter](.conductor/agents/linter.md) | Results, coverage gaps and outstanding failures |
| [Reviewer](.conductor/agents/reviewer.md) | Findings by severity and residual risks |
| [Integrator](.conductor/agents/integrator.md) | Resolved conflicts and verification of the combined change |
| [Documenter](.conductor/agents/documenter.md) | Updated usage guidance and remaining gaps |

Other playbooks cover [features](.conductor/workflows/feature.md), [refactors](.conductor/workflows/refactor.md), [documentation](.conductor/workflows/docs.md) and [review](.conductor/workflows/review.md). The [worked examples](examples/README.md) show how to shorten the sequence.

## Use with Codex

Local Codex clients can delegate to subagents. Project-specific agents use `.codex/agents/*.toml` with `name`, `description` and `developer_instructions`. The optional `model` and `model_reasoning_effort` fields set their model preferences. Subagents inherit parent permissions. The [official configuration guide](https://learn.chatgpt.com/docs/agent-configuration/subagents) describes precedence and limits.

This repository supplies Markdown personas and a project-specific YAML contract. Codex does not automatically register them as native agents. To use a persona manually, select the model and effort yourself and give Codex a bounded task like this one.

> Read `.conductor/agents/reviewer.md` and `.conductor/skills/review-checklist.md`. Review the current diff without editing files. Report findings in severity order with file references, missing tests and residual risk.

A TOML exporter, a live model check and a workflow runner are possible extensions. None ships here.

## Adapt the toolkit

Use the [adoption guide](docs/adoption-guide.md) to integrate the files with an existing build. Read the [schema guide](docs/schema.md) before changing the [JSON Schema](schema/conductor.schema.json). The [skills directory](.conductor/skills) holds Markdown checklists. See [skills and MCP](.conductor/architecture/skills-vs-mcp.md) for the integration boundary.

[Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md) · [Possible extensions](docs/first-issues.md)
