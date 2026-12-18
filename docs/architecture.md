# Architecture

Conductor separates what a team of agents should do from how a particular client runs it. The contract describes roles and coordination. A task policy guides model selection for each delegation. Offline scripts check declarations, resolve a requested route and render native definitions for Claude Code. No script starts an agent or calls a model.

```mermaid
flowchart TB
  subgraph shared["Shared orchestration contract"]
    contract["conductor.yaml<br/>roles, delegation, workflows, routing,<br/>coordination rules, fallback policy"]
    personas[".conductor/agents/*.md<br/>canonical responsibilities"]
    policy[".conductor/routing.yaml<br/>tasks, catalogs and manual alternates"]
  end

  subgraph provider["Provider-specific configuration"]
    codexmap["model_policy.profiles in conductor.yaml<br/>Codex startup defaults"]
    claudemap[".conductor/providers/claude.yaml<br/>Claude startup defaults and tool profiles"]
  end

  subgraph checks["Validation boundary: offline, no credentials"]
    validator["scripts/validate_conductor.rb<br/>contract and provider checks"]
    resolver["scripts/route_task.rb<br/>one requested route"]
    generator["scripts/generate_claude_agents.rb<br/>write, --preview, --check"]
    suite["tests and CI"]
  end

  subgraph native["Generated definitions in .claude/agents"]
    lead["conductor.md<br/>main session, Agent allowlist, read-only tools"]
    workers["conductor-*.md<br/>nine specialists, no Agent tool"]
  end

  codex["Codex client, outside this repository<br/>roles and requested spawn settings"]
  claude["Claude Code client, outside this repository<br/>claude --agent conductor --effort high"]

  shared --> validator
  provider --> validator
  validator --> generator
  policy --> resolver
  resolver -. "requested model and effort" .-> codex
  resolver -. "definitions or single-role plan" .-> claude
  generator --> native
  suite -. "checks limits and drift" .-> native
  shared --> codex
  codexmap --> codex
  native --> claude
  lead -. "delegates with the Agent tool" .-> workers
```

## Decisions

1. **The v2 contract owns orchestration.** Roles, delegation, workflows, role selection and coordination rules live in [conductor.yaml](../conductor.yaml) under the [v2 schema](../schema/conductor.schema.json). The generator copies the coordination rules into every definition and adds Claude Code instructions.
2. **Personas stay the single source of responsibilities.** The generator copies each [persona](../.conductor/agents) into its native definition and changes only relative inline links, so that they keep pointing at the same files. A test compares the two.
3. **The task guides each model choice.** The conductor assesses every new handoff using [.conductor/routing.yaml](../.conductor/routing.yaml). The [resolver](routing.md) takes that classification and any user constraints, then selects the newest eligible version within the chosen family. It can also emit advisory Claude Code definitions or a dedicated plan for an exact request. It cannot inspect an account or enforce a choice at runtime.
4. **Startup defaults are separate.** The v2 Codex profiles stay in `model_policy.profiles`. [.conductor/providers/claude.yaml](../.conductor/providers/claude.yaml) uses the same three profile names with a separate [schema](../schema/claude-provider.schema.json). A Codex-only host can omit the Claude mapping.
5. **Native definitions are generated and committed.** A fresh clone works without a build step. A drift check keeps the committed files equal to their sources. It also reports a symbolic link in a generated path or a definition with multiple hard links, and it looks for other files that declare the name of a generated agent. That second check is a lint, so a test also requires `.claude/agents/` in this repository to hold exactly the ten generated files. The generator checks the whole change before it writes. A digest in each definition tells its own untouched output from a later edit. It writes nothing while an edited or foreign file, or a linked, stale or shadow path, is present, and it leaves unchanged files alone. It also refuses `---` in a definition's frontmatter, where Claude Code would cut the frontmatter short and could drop the tool list.
6. **Access is least privilege, checked before anything is generated.** The schema fixes three tool profiles, requires each one to hold the tools its name promises and keeps the planner, researcher, designer and reviewer on `read_only`. The validator requires the entry agent to be read-only. The `Agent(...)` allowlist comes from `delegates_to`. The dedicated session plan narrows it to one specialist because the model setting applies across subagents. Effort affects the main session too. No tool profile can contain `Agent`.
7. **Fallback stays manual and inside one provider.** Before work starts, the operator can select one named alternate at the same effort. Task alternates are keyed by primary ID. Startup alternates belong to profiles. Switching a Claude startup profile changes generated files and blocks Claude task resolution until the primaries are restored.
8. **No runtime is added.** `runtime_status` stays `config_first`. Claude Code supplies execution, permissions and model access. The scripts stay offline and need no credentials.

## Boundaries

| Layer | What it covers |
| --- | --- |
| Implemented in this repository | The v2 contract and personas, task policy, offline resolver, session plans, the Claude mapping, schemas and validation, the generator with preview and drift check, ten committed definitions, [CLAUDE.md](../CLAUDE.md), offline tests and CI |
| Native Claude Code capability | Loading `.claude/agents/`, running `conductor` as the main session, delegating with the Agent tool, applying each `tools` list and the `Agent(...)` allowlist, choosing models and effort, permission prompts and `CLAUDE.md` imports. See the [Claude Code guide](claude-code.md) for client limits and live verification |
| Local Codex | The operator supplies personas or registers agents. Supported clients accept model and effort requests per spawn. Custom agent TOML settings take precedence. See the [spec](spec.md) |
| Proposed extensions | A Codex exporter, a live model check, enforcement hooks, worktree isolation and a workflow runner. See [possible extensions](first-issues.md) |

## Validation boundary

| Check | Where it runs | What it covers |
| --- | --- | --- |
| `ruby scripts/validate_conductor.rb` | Locally and in CI | Contract and provider schemas, repository references, Claude mapping and task policy when present |
| `ruby scripts/generate_claude_agents.rb --check` | Locally and in CI | Committed definitions equal the generated output. Also reports linked and stale definitions and plainly declared duplicates |
| `ruby tests/validate_conductor_test.rb` | Locally and in CI | The contract, its invalid forms and the Codex table in the README |
| `ruby tests/claude_agents_test.rb` | Locally and in CI | Codex compatibility, the mapping and its invalid forms, frontmatter, the exact contents of `.claude/agents/`, delegation and tool limits, determinism, drift and documentation |
| `ruby tests/task_routing_test.rb` | Locally and in CI | Per-task choices, declared efforts, version ordering, user constraints, invalid inputs and Claude session requests |
| `ruby scripts/check_links.rb` | Locally and in CI | Local Markdown links, including the generated definitions |
| `claude plugin validate .claude/agents --strict` | Locally, optional | Claude Code can parse each definition's frontmatter |
| A live session | By hand. None is recorded | A real model delegates and follows the rules. See the procedure in the [Claude Code guide](claude-code.md) |

Nothing here checks account access, model availability or whether a session followed the coordination rules. Those remain the operator's responsibility. Nothing here isolates a session either. A tool list limits which tools an agent is offered, and a role with Bash can still do through the shell whatever the host allows.
