# Repository Guidelines

## Repository layout

Keep agent profiles, delegation and workflow order in `conductor.yaml`. Define responsibilities in `.conductor/agents/` and keep model IDs out of persona files. Keep startup profiles in the contract and `.conductor/providers/claude.yaml`. The latter also defines Claude tools. Keep task criteria and model catalogs in `.conductor/routing.yaml`. The files in `.claude/agents/` are generated from those sources, so never edit them by hand. The project is a contract, validation and generation toolkit that starts no agents. Describe proposed runtime behavior as future work.

## Only when acting as the conductor

Read `conductor.yaml`, `.conductor/routing.yaml` and the relevant personas. Choose the specialist for its responsibility and tools. For every new delegation assess scope, uncertainty, cost, risk and the evidence needed. Choose the family, model, version and reasoning effort for that work within the active client. Task defaults are adjustable. Honor user constraints and explicit pins. Use the newest compatible release in the chosen family supported by current trusted evidence. Record the reason for an older release. If the task changes, reassess it before starting a fresh specialist.

For local Codex, request the selected model ID and reasoning effort explicitly at spawn when supported. Provide the persona and bounded task. Check custom agent TOML settings, which can override the request. In Claude Code these instructions apply only to the main `conductor` session. Use the Agent instructions in its generated definition. A per-call alias can supersede an advisory pin. Require a dedicated session when exact selection is essential. Report the requested route and the effective settings where visible. Never imply that a request proves execution. Stop on conflicts, unverifiable hard requirements or failed routes. Only the operator can approve a configured fallback. See `docs/routing.md` for examples.

## Development checks

Use Ruby 3.4. Install `json_schemer` once with `gem install json_schemer -v 2.5.0 --no-document`. Run all six checks from the repository root.

```sh
ruby scripts/validate_conductor.rb
ruby scripts/generate_claude_agents.rb --check
ruby tests/validate_conductor_test.rb
ruby tests/claude_agents_test.rb
ruby tests/task_routing_test.rb
ruby scripts/check_links.rb
```

Run `ruby scripts/generate_claude_agents.rb` after changing the contract, task policy, Claude mapping or a persona. After a startup profile change, copy the output of `ruby scripts/validate_conductor.rb --routes` and `ruby scripts/validate_conductor.rb --claude-routes` into the README tables, and the output of `ruby scripts/generate_claude_agents.rb --list` into `docs/claude-code.md`. Review `schema/conductor.schema.json`, `schema/claude-provider.schema.json` and `schema/routing.schema.json` together with `docs/spec.md` and `docs/schema.md`. Keep the validator and the generator offline.

## Style and tests

Use two spaces for Ruby, YAML and JSON. Add regression cases under `tests/` for new constraints and bug fixes. Keep samples portable and free of account-specific details.

## Commit & Pull Request Guidelines
Use short, imperative commit messages such as `Add initial CLI scaffold` or `Fix config parsing`.

Pull requests should include:
- a brief description of the change
- linked issue or task reference, if applicable
- test evidence or commands run
- screenshots only for UI changes

## Agent-Specific Instructions
Keep this file current when repository structure or tooling changes. Contributor guidance should track the real project, not an aspirational one.

Use `.conductor/skills/` for knowledge, checklists, and decision support. Do not introduce MCP-related structure unless the repository has a real deterministic integration need that cannot be served cleanly by the current Markdown, YAML, JSON, Bash, Python, or Ruby toolset.

## Portability & Publishing
This repository is intended for public, reusable distribution. Keep all documentation and configuration workspace-agnostic.

- Use relative paths such as `.conductor/agents` and `conductor.yaml`
- Do not commit machine-specific paths such as `/Users/<name>/...`
- Avoid examples that assume one editor, shell profile, or local mount layout
- Replace environment-specific values with descriptive placeholders when needed
