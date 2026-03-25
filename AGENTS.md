# Repository Guidelines

## Project Structure & Module Organization
This repository is currently a minimal scaffold with no committed source, test, or asset directories yet. Keep the top level clean and introduce structure deliberately as code is added.

Recommended layout:
- `src/` for application code
- `tests/` for automated tests
- `docs/` for design notes and contributor docs
- `assets/` for static files such as images or fixtures

Prefer small, focused modules. Name files after the feature they implement, for example `src/conductor_cli.py` or `src/api/client.ts`.

## Build, Test, and Development Commands
No standard build or test commands are defined in the current workspace. When tooling is added, expose a small, stable command set and document it here and in the main README.

Expected examples:
- `make test` or `npm test` to run the full test suite
- `make lint` or `npm run lint` for static checks
- `make dev` or `npm run dev` for local development

If you add a new toolchain, also add a single entry-point command contributors can run without guessing.

## Coding Style & Naming Conventions
Use consistent formatting and keep style enforcement automated. Prefer 2 spaces for front-end projects and 4 spaces for Python or other back-end code; follow the formatter for the language in use.

Naming patterns:
- `snake_case` for Python files and functions
- `camelCase` for JavaScript/TypeScript variables and functions
- `PascalCase` for classes and React components

Add a formatter and linter early and run them before opening a pull request.

## Testing Guidelines
Place tests under `tests/` and mirror the source layout where practical. Use descriptive test names such as `test_cli_rejects_missing_config` or `client.spec.ts`.

Every new feature or bug fix should include automated coverage where feasible. If coverage is not practical, explain the gap in the pull request.

## Commit & Pull Request Guidelines
Git history is not available in this workspace, so no repository-specific commit convention can be inferred. Use short, imperative commit messages such as `Add initial CLI scaffold` or `Fix config parsing`.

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
