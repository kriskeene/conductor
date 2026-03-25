# Changelog

All notable changes to this repository should be recorded here.

## Versioning Policy
This project uses lightweight semantic versioning.
- Patch releases fix docs, examples, validation, or other non-breaking issues.
- Minor releases add new workflows, skills, examples, or backward-compatible contract fields.
- Major releases change the expected repository layout, remove compatibility, or break the `conductor.yaml` contract.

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
