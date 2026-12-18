# Adoption guide

## Try Conductor in an existing project

For a first run, you only need the files your client reads. Start on a working branch and preserve any existing instructions or agent definitions with the same names.

1. Copy `conductor.yaml` and `.conductor/` to the project root. Merge the “Only when acting as the conductor” section of [AGENTS.md](../AGENTS.md) into your project instructions.
2. For Codex, skip to step 3. For Claude Code, also copy the ten [Conductor definitions](../.claude/agents) into `.claude/agents/`. Merge the coordinator instructions from [CLAUDE.md](../CLAUDE.md), including the import of `AGENTS.md` if needed. Leave your other settings alone.
3. Start a fresh session using the [quick start](../README.md#quick-start). Try the read-only prompt before giving the coordinator a change to make.

If you only use the supplied definitions, you can stop here. To change the policy, regenerate agents or run validation, follow the setup below.

## Maintain the configuration in your project

### 1. Start With The Contract
Copy these into the host repository:
- `conductor.yaml`
- `.conductor/`
- `schema/conductor.schema.json`
- `schema/routing.schema.json`
- `scripts/validate_conductor.rb`
- `scripts/task_routing.rb`
- `scripts/task_fallback.rb`
- `scripts/route_task.rb`
- `scripts/check_links.rb`

The shared [task policy](routing.md) arrives in `.conductor/routing.yaml`. Merge the conductor instructions from [AGENTS.md](../AGENTS.md) into your client instructions. For Claude Code also review [CLAUDE.md](../CLAUDE.md). Keep the model-selection instructions scoped to the conductor. Preserve existing host instructions and adapt references to any guides you omit. Keep both client catalogs in the policy even if you only use one client. The Claude Code mapping is separate.

**Codex only.** Delete `.conductor/providers/claude.yaml`. The validator still checks the contract and shared task policy.

**Claude Code.** Keep the mapping and also copy:
- `schema/claude-provider.schema.json`
- `scripts/generate_claude_agents.rb`

While the mapping is present, every mode of the validator checks it, `--routes` included, and stops if its schema is missing.

Keep the [spec](spec.md) and [schema guide](schema.md) available for reference. The upstream regression tests check this repository’s exact roles and README. If you copy them, adapt those expectations to the host project.

Do not change the host repository’s application layout just to match Conductor.

### 2. Preserve Existing Engineering Workflow
Keep the host repository’s:
- build commands
- test commands
- lint commands
- deployment flow
- review process

Conductor should describe orchestration around the work, not replace the host project’s engineering system.

### 3. Adapt Personas To The Host Repository
Update:
- agent descriptions
- workflow playbooks
- reusable skills

Focus on the host repository’s reality:
- architecture
- commands
- testing approach
- release constraints

### 4. Start Small
Adopt only the workflows you actually need first:
- `bugfix`
- `docs`
- `review`

Add `feature` or `refactor` flows later if they prove useful.

### 5. Validate Early
Use Ruby 3.4 and install the schema validator once. Both sequences validate the task policy. The printed tables show startup defaults and manual alternatives. Check which models and efforts your client supports before assigning a task.

```sh
gem install json_schemer -v 2.5.0 --no-document
```

**Codex only.** Validate the contract while printing its routes, then check the links.

```sh
ruby scripts/validate_conductor.rb --routes
ruby scripts/check_links.rb
```

**Claude Code.** Validate the contract and the mapping while printing the Claude routes. Preview the definitions, write them, confirm that nothing drifts, then check the links. The check comes after the first write, because a new host has no definitions yet.

```sh
ruby scripts/validate_conductor.rb --claude-routes
ruby scripts/generate_claude_agents.rb --preview
ruby scripts/generate_claude_agents.rb
ruby scripts/generate_claude_agents.rb --check
ruby scripts/check_links.rb
```

### 6. Document The Local Usage Pattern
Add a short section to the host repository README covering:
- what Conductor is used for
- where the contract lives
- which workflows are currently adopted
- which commands remain owned by the host repository

### 7. Onboard Each Client Separately
For each new delegation, the conductor chooses a specialist for the work and a task class for its scope and risk. Review the [routing examples](routing.md) and adapt the policy to your approved models. Update the catalog or supply a trusted current inventory to the offline resolver. The newest eligible version depends on that input.

**Codex**
1. Supply the persona and a bounded task, as the [README](../README.md) shows. Conductor does not register Codex agents.
2. Request the selected model and reasoning effort for each spawn where supported. Check custom agent TOML settings, which take precedence over requests.
3. Verify the effective settings. Only the operator may request a task or startup fallback under the [selection rules](spec.md).

**Claude Code**
1. Adapt the personas and the tool profiles in `.conductor/providers/claude.yaml` to the host repository.
2. Run `ruby scripts/generate_claude_agents.rb` after each change to a source and commit `.claude/agents/`. The generator prefixes specialists with `conductor-` to avoid name clashes. It writes nothing while an agent file it did not write, or one edited after it was generated, sits at a generated path.
3. If the host has `AGENTS.md` and you want Claude Code to load those instructions alongside an existing `CLAUDE.md` or `CLAUDE.local.md`, add `@AGENTS.md` to `CLAUDE.md` once. Preserve the host's existing instructions. Skip the import when `AGENTS.md` is absent.
4. Start the coordinator from the host repository root with `claude --agent conductor --effort high`.
5. For ordinary delegations the conductor requests a family alias and effort. Check `/tasks`. An Agent call can override a definition. For an exact version use the [dedicated session procedure](routing.md), which permits only the selected specialist and sets effort for the main session too.
6. Read the [Claude Code guide](claude-code.md) for fallback, verification and limits. It separates checked declarations from behavior that still needs a live session.

## Common Mistakes
- rewriting the host repo structure to fit the scaffold
- editing `.claude/agents/` by hand instead of changing a source and regenerating
- copying examples without adapting them
- overloading `AGENTS.md` instead of adding focused skills or workflows
- treating Conductor as a runtime before deciding how it will be consumed

## Rule Of Thumb
Conductor should make an existing repository easier to reason about, not heavier to maintain.
