# Changelog

All notable changes to this repository should be recorded here.

## Versioning Policy
This project uses lightweight semantic versioning.
- Patch releases fix docs, examples, validation, or other non-breaking issues.
- Minor releases add new workflows, skills, examples, or backward-compatible contract fields.
- Major releases change the expected repository layout, remove compatibility, or break the `conductor.yaml` contract.

## Unreleased

- **Breaking contract change.** Version 2 moves model, fallback and effort into named profiles. See the [migration guide](docs/spec.md).
- Keep the conductor, nine specialists, original handoffs and `config_first` status. Declare one manual fallback per profile.
- Use Ruby 3.4 in CI. Validate the Draft 2020-12 schema with `json_schemer` 2.5.0 and check repository references. Add a local route report and regression tests to keep the README current.
- Include persona links in Markdown checks.
- Add native Claude Code support. `claude --agent conductor --effort high` runs the conductor as the main session with nine `conductor-*` specialists. The Codex startup profiles, registered delegates, workflows and `config_first` status are unchanged. See the [Claude Code guide](docs/claude-code.md).
- Add an optional Claude mapping in `.conductor/providers/claude.yaml` with its own schema. It maps the existing critical, standard and focused profiles to Claude models and assigns each role a least-privilege tool profile. The schema requires each tool profile to hold the tools its name promises.
- Add `scripts/generate_claude_agents.rb` to generate, preview and drift-check the ten definitions in `.claude/agents/`. The check also reports edited, foreign, linked and stale definitions, and it looks for other files that declare a generated agent's name. Each definition records a digest of its content. The generator checks the whole change first, writes only missing and changed definitions, and writes nothing while a hand-edited definition or another of those problems remains. It refuses `---` in a definition's frontmatter, where Claude Code would cut it short. Add `CLAUDE.md`, which imports `AGENTS.md`.
- Expand the coordination rules in `conductor.yaml`. They cover workflow choice, task briefs, parallel research, overlapping edits, scoped changes, replanning, independent review and its evidence, test evidence, revalidation after integration, and model selection for each new delegation. The contract schema is unchanged.
- Add [task routing](docs/routing.md) for both clients in `.conductor/routing.yaml` with its own schema. Select the newest eligible version within a chosen family, honor explicit user constraints and require a reason to pin an older release. Role responsibilities and tool access stay fixed.
- Add `scripts/route_task.rb` to resolve a task against a reviewed catalog or a supplied inventory offline. Repeating a policy pin’s family preserves the pin. Claude route requests stop on definition drift, including an active startup profile fallback.
- Scope task selection to the conductor. Distinguish advisory Claude Code definitions from a dedicated session plan that limits delegation to one specialist. The plan’s effort also applies to the main session. The client controls execution and effective settings.
- Add manual task fallback by primary ID for both clients. Each supplied task has a same-client alternate at the requested effort. Only the operator may request a single substitution after confirming unavailability before work starts. If the unavailable model also starts the Claude coordinator, a session plan uses the alternate for both roles only when their policies agree.
- `scripts/validate_conductor.rb` also validates the Claude mapping, prints its routes with `--claude-routes` and reports the mapping and task policy when present.
- Fix `scripts/check_links.rb` failing on non-ASCII Markdown when the locale is not UTF-8. Check links in `.claude/agents/` too, and accept a link that carries a title.
- Run the drift check and all three test suites in CI. The checks run offline after setup and need no provider credentials.
- Add `.gitattributes` to keep LF line endings on every platform, so generated files compare equal.
- Add [architecture notes](docs/architecture.md) and a [Claude Code example](examples/task-flow-claude-code.md).

## [0.1.0] - 2026-03-25
Initial public release.

### Added
- `conductor.yaml` as the canonical orchestration contract
- agent personas under `.conductor/agents/`
- workflow playbooks under `.conductor/workflows/`
- reusable skills under `.conductor/skills/`
- architecture guidance under `.conductor/architecture/`
- worked examples under `examples/`
- validation scripts under `scripts/`
- repository documentation including `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, and `docs/spec.md`
