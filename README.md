# Conductor

A starter kit for coordinating coding agents in Claude Code or Codex. Give one coordinator a task. It picks from nine specialists, decides what can run in parallel and brings the evidence back for review.

## Quick start

Use a signed-in client. You can try the included agents without installing Ruby or generating files.

```sh
git clone https://github.com/kriskeene/conductor.git
cd conductor
```

**Claude Code** · Start the coordinator with Sonnet for a first run.

```sh
claude --agent conductor --model sonnet --effort high
```

Omit `--model sonnet` to use the configured coordinator, Fable 5.2. This choice only sets the main session. Check your plan for model access and usage costs.

**Codex** · Run `codex` in the same directory. The [project instructions](AGENTS.md) tell the coordinator how to delegate using the Markdown personas. Codex does not register the YAML as native agents.

**Try this read-only task in either client**

> Act as Conductor. Ask only the researcher to read conductor.yaml and the workflow files. Which checks can run in parallel, and when can the reviewer start? Cite the files. Do not edit anything or run the checks.

Look for a researcher handoff and an answer you can verify in [conductor.yaml](conductor.yaml). Testing and linting can overlap once the change is stable and their writes won't conflict. Review follows both results. If delegation is unavailable, ask the client to read the [researcher persona](.conductor/agents/researcher.md) directly.

To use Conductor in your own project, follow the [adoption guide](docs/adoption-guide.md).

## How it works

For a [bug fix](.conductor/workflows/bugfix.md), the researcher traces the failure, the planner scopes the fix and the coder makes the change. The tester and linter supply evidence for an independent reviewer. The coordinator brings in a designer, integrator or documenter only when needed. See the [worked examples](examples/README.md).

**Choose the role for the work and the model for the task.** The same reviewer might use Haiku at low effort for a spelling fix and Fable at a higher effort for a migration that could lose data. Its permissions stay the same.

- Set constraints in your prompt or change the [task defaults](.conductor/routing.yaml). The coordinator chooses the family, model, version and reasoning effort for each delegation.
- Prefer the newest compatible version in the chosen family. Record why an older one is needed. The bundled catalog is a snapshot. You can [supply a current inventory or pin a version](docs/routing.md).
- If a primary is unavailable before work starts, you can approve [one manual fallback](docs/routing.md#manual-fallback) at the same effort. Conductor never retries work automatically.

This is a configuration-first project (`runtime_status: config_first`). Your client runs the agents and controls actual access. The optional scripts validate files, resolve a requested route offline and generate Claude Code definitions. They do not contact providers, discover models or enforce the workflow. No session with a real model is recorded here.

<details>
<summary>Client behavior, permissions and startup profiles</summary>

### Claude Code

The [ten native definitions](.claude/agents) include a coordinator with read tools and permission to delegate to nine specialists. The planner, researcher, designer and reviewer list only read tools. Only the coder, tester, linter and integrator list Bash. Shell access depends on the host. Review your client permissions before allowing changes.

A call can override a definition. Use a [dedicated session](docs/routing.md#dedicated-claude-session) for an exact version. See the [Claude Code guide](docs/claude-code.md) for verification and limits.

### Codex

When supported, the coordinator requests a model and reasoning effort for each new subagent. Custom TOML settings can override those requests. Check the [Codex subagent guide](https://learn.chatgpt.com/docs/agent-configuration/subagents) and verify model access in your client.

### Startup profiles

These are the defaults before a task-specific choice. The [Claude mapping](.conductor/providers/claude.yaml) and [Codex contract](conductor.yaml) each allow one manual alternate per startup profile. A temporary Claude profile fallback suspends ordinary task routing until you restore the normal definitions.

**Claude Code**

| Profile | Roles | Primary | Manual fallback | Effort |
| --- | --- | --- | --- | --- |
| critical | conductor, designer, reviewer, integrator | claude-fable-5-2 | claude-opus-5-5 | high |
| standard | planner, researcher, coder, tester | claude-sonnet-5-5 | claude-opus-5-5 | medium |
| focused | linter, documenter | claude-haiku-5-5 | claude-sonnet-5-5 | medium |

**Codex**

| Profile | Roles | Primary | Manual fallback | Effort |
| --- | --- | --- | --- | --- |
| critical | conductor, designer, reviewer, integrator | gpt-6.3-astra | gpt-6.2-astra | high |
| standard | planner, researcher, coder, tester | gpt-6.2-sol | gpt-6.3-astra | medium |
| focused | linter, documenter | gpt-6-luna | gpt-6.2-sol | high |

</details>

## Inspect the policy

For maintainers, use Ruby 3.4 and install the validator once. Compare two routes for the same reviewer without starting a model.

```sh
gem install json_schemer -v 2.5.0 --no-document
ruby scripts/route_task.rb --client claude --role reviewer --task routine
ruby scripts/route_task.rb --client claude --role reviewer --task critical
```

Use `--client codex` to compare Codex routes. To change a definition, edit the source [personas](.conductor/agents) or configuration, then run `ruby scripts/generate_claude_agents.rb`. The generator refuses to overwrite hand edits.

<details>
<summary>Run the same checks as CI</summary>

```sh
ruby scripts/validate_conductor.rb
ruby scripts/generate_claude_agents.rb --check
ruby tests/validate_conductor_test.rb
ruby tests/claude_agents_test.rb
ruby tests/task_routing_test.rb
ruby scripts/check_links.rb
```

Add `--routes` or `--claude-routes` to the validation command to print the startup tables.

</details>

[Architecture](docs/architecture.md) · [Schemas](docs/schema.md) · [Contract and migration](docs/spec.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md) · [License](LICENSE)
