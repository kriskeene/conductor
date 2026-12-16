# Repository Guidelines

## Repository layout

Keep agent profiles, delegation and workflow order in `conductor.yaml`. Define responsibilities in `.conductor/agents/` and keep model IDs out of persona files. The project is a contract and validation toolkit. Describe proposed runtime behavior as future work.

## Development checks

Use Ruby 3.4. Install `json_schemer` once with `gem install json_schemer -v 2.5.0 --no-document`. Run all three checks from the repository root.

```sh
ruby scripts/validate_conductor.rb
ruby tests/validate_conductor_test.rb
ruby scripts/check_links.rb
```

Copy the output of `ruby scripts/validate_conductor.rb --routes` into the README table after a policy change. Review `schema/conductor.schema.json`, `docs/spec.md` and `docs/schema.md` together. Keep the validator offline.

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
