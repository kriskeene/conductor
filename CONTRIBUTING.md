# Contributing

Thanks for contributing to Conductor.

## What To Change
This repository is config-first. Most contributions will touch one or more of:
- `conductor.yaml` for the canonical orchestration contract
- `.conductor/agents/` for agent personas
- `.conductor/workflows/` for lifecycle playbooks
- `.conductor/skills/` for reusable guidance and checklists
- `README.md`, `AGENTS.md`, or `docs/` for public documentation

## Contribution Rules
- Keep the repository workspace-agnostic.
- Prefer relative paths in docs and examples.
- Keep code-writing and code-review roles on Codex-family models when possible.
- Keep support roles token-conscious and lightweight when possible.
- Do not add new structure without documenting why it belongs.

## Required Checks
Run before opening a pull request:

```bash
ruby scripts/validate_conductor.rb
ruby scripts/check_links.rb
```

## When Adding Or Changing Agents
- Update `conductor.yaml`
- Update or add the matching file in `.conductor/agents/`
- Review workflows, examples, and docs for impact

## When Adding Or Changing Workflows
- Add or update the workflow file in `.conductor/workflows/`
- Confirm the referenced agent IDs exist in `conductor.yaml`
- Add an example if the workflow introduces a new usage pattern

## When Adding Or Changing Skills
- Keep skills knowledge-oriented and reusable
- Prefer concise checklists and decision support over long essays
- Link the new skill from `README.md` if it is generally useful

## Pull Request Expectations
Include:
- a brief summary of the change
- why the change belongs in this repository
- validation results or commands run
- documentation updates if repository behavior changed

## Versioning
This repository uses lightweight semantic versioning.
- Patch: documentation fixes, validation improvements, small clarifications
- Minor: new workflows, skills, examples, or non-breaking contract extensions
- Major: breaking changes to `conductor.yaml`, file layout, or contribution model
