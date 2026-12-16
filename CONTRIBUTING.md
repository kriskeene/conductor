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
- Keep implementation and review separate. Verify model IDs and effort options against the official Codex guides linked in [README.md](README.md).
- Keep model assignments in the YAML profiles. Copy the output of `ruby scripts/validate_conductor.rb --routes` into the README table and review the schema constraints when the approved models change.
- Do not add new structure without documenting why it belongs.

## Required Checks
Use Ruby 3.4 with RubyGems and Minitest. Install the schema validator once.

```sh
gem install json_schemer -v 2.5.0 --no-document
```

Run these checks before opening a pull request.

```bash
ruby scripts/validate_conductor.rb
ruby tests/validate_conductor_test.rb
ruby scripts/check_links.rb
```

## When Adding Or Changing Agents
- Update the profile reference, conductor delegation list and routing rules in `conductor.yaml` as needed.
- Update the expected assignments in `tests/validate_conductor_test.rb` for intentional role changes.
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
