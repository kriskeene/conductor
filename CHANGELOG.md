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
