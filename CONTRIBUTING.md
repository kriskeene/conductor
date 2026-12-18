# Contributing

Thanks for contributing to Conductor.

## What To Change
This repository is config-first. Most contributions will touch one or more of:
- `conductor.yaml` for the canonical orchestration contract
- `.conductor/agents/` for agent personas
- `.conductor/routing.yaml` for task classes, client catalogs, effort choices and task alternates
- `.conductor/providers/claude.yaml` for Claude startup defaults, manual alternatives and tool access
- `.conductor/workflows/` for lifecycle playbooks
- `.conductor/skills/` for reusable guidance and checklists
- `README.md`, `AGENTS.md`, or `docs/` for public documentation

## Contribution Rules
- Keep the repository workspace-agnostic.
- Prefer relative paths in docs and examples.
- Keep implementation and review separate. Verify model IDs and effort options with the target client and the official guides linked in [README.md](README.md). Mark unverified effort lists as project choices.
- Keep per-task model choices in [the shared policy](.conductor/routing.yaml). Quote numeric versions and list supported efforts for each model. A pin to an older release needs a reason. If a task needs a manual alternate, map its primary ID to one same-client model that supports the chosen effort. Test policy changes in `tests/task_routing_test.rb` and document changes to the selection rules in [the routing guide](docs/routing.md).
- Keep startup defaults and their manual fallback pairs in the YAML profiles. Copy the output of `ruby scripts/validate_conductor.rb --routes` and `ruby scripts/validate_conductor.rb --claude-routes` into the README tables and review the schema constraints when the approved models change. Update the pinned tables in `tests/claude_agents_test.rb` too.
- Never edit `.claude/agents/` by hand. Change the contract, the task policy, the Claude mapping or a persona, then run `ruby scripts/generate_claude_agents.rb` and commit the result. The generator will not overwrite an edited definition. Preserve the edit in a source or a separate copy, move the edited file aside and regenerate.
- Keep delegation instructions scoped to the conductor. Test advisory definitions and single-specialist session plans separately. Document any setting that affects the entire session.
- Do not add new structure without documenting why it belongs.

## Required Checks
Use Ruby 3.4 with RubyGems and Minitest. Install the schema validator once.

```sh
gem install json_schemer -v 2.5.0 --no-document
```

Run these checks before opening a pull request.

```bash
ruby scripts/validate_conductor.rb
ruby scripts/generate_claude_agents.rb --check
ruby tests/validate_conductor_test.rb
ruby tests/claude_agents_test.rb
ruby tests/task_routing_test.rb
ruby scripts/check_links.rb
```

## When Adding Or Changing Agents
- Update the profile reference, conductor delegation list and routing rules in `conductor.yaml` as needed.
- Update the expected assignments in `tests/validate_conductor_test.rb` and `tests/claude_agents_test.rb` for intentional role changes.
- Update or add the matching file in `.conductor/agents/`
- Give the role a tool profile under `agent_tools` in `.conductor/providers/claude.yaml`, then regenerate `.claude/agents/`
- Copy the output of `ruby scripts/generate_claude_agents.rb --list` into `docs/claude-code.md`
- Give each persona a `## Mission` section. The Claude Code generator uses it for the agent's description
- Use plain inline links in personas. The generator rewrites only links that the link checker reads
- Keep `---` out of missions, routing rules, role IDs and persona file names. The generator refuses it, because Claude Code would cut the frontmatter short
- Check the docs for role counts such as ten agents or nine specialists
- Review workflows, examples, and docs for impact

## When Adding A Provider
The Codex startup models sit in `model_policy.profiles`, as contract version 2 defines. Every other provider gets its own mapping.
- Add `.conductor/providers/<provider>.yaml`, keyed by the critical, standard and focused profiles, with a schema under `schema/`
- Validate it in `scripts/validate_conductor.rb`, including the check that no model appears in another provider's mapping
- To support task routing for the client, extend the routing policy, schema, resolver and tests together
- Add a generator only if the client has a native agent format
- Add tests for the mapping and its invalid forms, and document the client in `README.md` and `docs/`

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
