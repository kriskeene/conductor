# Claude Code integration

Conductor ships ten native [Claude Code subagents](https://code.claude.com/docs/en/sub-agents), generated from the same roles and personas used for Codex. The conductor chooses a model and effort for each delegation using the [task routing policy](routing.md). This guide covers starting a session, what each agent is allowed, how models are chosen and how to verify a setup. The [architecture notes](architecture.md) separate what this repository implements from what Claude Code does natively and what is only proposed.

The guide keeps three kinds of statement apart.

- **Declared.** What the committed files say. The offline checks verify these statements.
- **Observed.** The syntax check below used Claude Code 2.1.351 on Linux without an account.
- **Intended.** What a session with a real model should do. No such run is recorded for this repository, so these statements are unverified.

Other statements about Claude Code come from Anthropic's [subagent](https://code.claude.com/docs/en/sub-agents), [model configuration](https://code.claude.com/docs/en/model-config), [tools](https://code.claude.com/docs/en/tools-reference), [memory](https://code.claude.com/docs/en/memory), [permissions](https://code.claude.com/docs/en/permissions) and [sandboxing](https://code.claude.com/docs/en/sandboxing) guides, reviewed December 16, 2026.

## Start a session

For the supplied defaults, use Claude Code 2.1.321 or later with access to Fable 5.2 and the models you plan to request. The committed definitions need no build step. From the repository root, run

```sh
claude --agent conductor --effort high
```

To start the coordinator with Sonnet instead, use `claude --agent conductor --model sonnet --effort high`. This sets the main session model. The coordinator can still request different models for individual specialists. For a confirmed outage affecting both the coordinator and a specialist, see [manual task fallback](routing.md#manual-fallback).

The guides say that Claude Code replaces its default system prompt with the conductor definition and applies that definition's tools and model to the main session. `CLAUDE.md` still loads, and it imports `AGENTS.md`. Run `/context all` to confirm that `CLAUDE.md` appears under **Memory files**. Run `/tasks` while a specialist works to see its model and effort.

Use [`--effort high`](https://code.claude.com/docs/en/cli-reference) to request the critical profile’s effort for the main session. Specialist definitions provide defaults that the conductor can override for each fresh task. Check the effective values in the client because environment variables and organization limits can override them.

Always start the conductor as the main session. The guides say that Claude Code applies the `Agent(...)` allowlist only there. If another session delegates to `conductor` as a subagent, Claude Code ignores the names inside the parentheses.

## Route each delegation

These directions apply only when `conductor` runs as the main session. The conductor chooses a specialist by responsibility and tools, then assesses each new task against the user’s constraints and [routing policy](../.conductor/routing.yaml). For example, a coder implementing a bounded fix starts with Sonnet at medium effort. A coder investigating a change across multiple components starts with Opus at high effort. Both have the same tools.

- **Family choice.** When the alias resolves to an eligible version, request an alias (`haiku`, `sonnet`, `opus` or `fable`) and the chosen `effort`. Never pass a full model ID on this call. A resumed specialist keeps its prior settings. Start a fresh delegation for a changed route.
- **Version choice.** Target the newest eligible version in the chosen family. An alias can resolve to an older parent version in the same family. Context requirements and account restrictions can also affect eligibility. Compare the request with the model and effort in `/tasks`. Stop and report a mismatch or an unverifiable requirement.
- **Advisory pin.** The operator can supply the JSON from `--claude-agents` to `--agents`. The conductor can still delegate to all nine specialists. It should omit both `model` and `effort` for the selected specialist. A per-call override takes priority over the definition.
- **Exact version required.** Follow the [dedicated session procedure](routing.md), including when a newer release cannot satisfy the task. The operator runs the resolver with `--claude-session` and reviews the route, agent definitions and process environment in its JSON plan. If generation fails, do not launch. Record why an older version is needed.

Applying the dedicated plan limits the main conductor’s Agent allowlist to the selected specialist. The [forced model settings](https://code.claude.com/docs/en/sub-agents) affect subagents throughout the process. The effort setting affects the main session too. Use them only in the new process, then close it before delegating to another role. Return the evidence to the original workflow for independent review.

The conductor can read the policy but has no shell to run the resolver. The offline result describes a request. Claude Code resolves the effective settings.

## Native agents

The table shows static defaults in the committed definitions and the operator’s manual fallback options. Task routing can change a specialist’s model and effort while preserving its tool list.

| Role | Native agent | Access | Model | Manual fallback | Effort | Tools |
| --- | --- | --- | --- | --- | --- | --- |
| conductor | conductor | read_only | claude-fable-5-2 | claude-opus-5-5 | high | Agent(conductor-planner, conductor-researcher, conductor-designer, conductor-coder, conductor-reviewer, conductor-tester, conductor-linter, conductor-integrator, conductor-documenter), Read, Grep, Glob |
| planner | conductor-planner | read_only | claude-sonnet-5-5 | claude-opus-5-5 | medium | Read, Grep, Glob |
| researcher | conductor-researcher | read_only | claude-sonnet-5-5 | claude-opus-5-5 | medium | Read, Grep, Glob |
| designer | conductor-designer | read_only | claude-fable-5-2 | claude-opus-5-5 | high | Read, Grep, Glob |
| coder | conductor-coder | edit_and_execute | claude-sonnet-5-5 | claude-opus-5-5 | medium | Read, Grep, Glob, Edit, Write, Bash |
| reviewer | conductor-reviewer | read_only | claude-fable-5-2 | claude-opus-5-5 | high | Read, Grep, Glob |
| tester | conductor-tester | edit_and_execute | claude-sonnet-5-5 | claude-opus-5-5 | medium | Read, Grep, Glob, Edit, Write, Bash |
| linter | conductor-linter | edit_and_execute | claude-haiku-5-5 | claude-sonnet-5-5 | medium | Read, Grep, Glob, Edit, Write, Bash |
| integrator | conductor-integrator | edit_and_execute | claude-fable-5-2 | claude-opus-5-5 | high | Read, Grep, Glob, Edit, Write, Bash |
| documenter | conductor-documenter | edit | claude-haiku-5-5 | claude-sonnet-5-5 | medium | Read, Grep, Glob, Edit, Write |

The entry agent keeps its contract ID. Each specialist is named `conductor-<id>`, which keeps the names clear of other agents in a host repository. Every definition sets five frontmatter fields: `name`, `tools`, `model`, `effort` and `description`. Comment lines above them hold a marker, a digest of the rest of the file and the sources. The description combines the persona's `## Mission` text with the role's routing rule, so every persona needs that section. The body is the persona, followed by a section that lists the contract's coordination rules and states how Claude Code applies them.

The generator puts the free-text description last and rejects `---` anywhere in a frontmatter line to avoid ending the header early and losing tool restrictions.

The generator writes no other field. It never sets `permissionMode`, `hooks`, `mcpServers`, `memory` or `skills`, and the repository ships no Claude settings file. Your own permission mode and rules stay in force.

## Tools

The Access column names each role's tool profile. The [Claude mapping](../.conductor/providers/claude.yaml) defines three profiles, and its [schema](../schema/claude-provider.schema.json) limits each one from both sides. A profile may hold only the tools listed here. It must hold `Read`. It must also hold `Edit` or `Write` if it edits, and `Bash` if it runs commands. The schema keeps the planner, researcher, designer and reviewer on `read_only`.

- `read_only`: Read, Grep, Glob
- `edit`: Read, Grep, Glob, Edit, Write
- `edit_and_execute`: Read, Grep, Glob, Edit, Write, Bash

These declarations guide the workflow.

- The committed conductor lists `Agent(...)` for the nine specialists in `delegates_to`. A dedicated plan narrows that list to one. No specialist lists `Agent`.
- The conductor has no tools for direct edits or shell commands. It coordinates work and reviews the results.
- The reviewer has no shell tool. Ask a tester or linter who did not edit the files to collect the actual diff and check results, then pass them to the reviewer.
- No definition lists a web, skill or MCP tool. An agent with `Bash` can still use the network and modify files wherever the host permits.
- Claude Code [permission rules](https://code.claude.com/docs/en/permissions) can restrict command text. Programs can also access files indirectly. For stronger isolation, see the [sandboxing guidance](https://code.claude.com/docs/en/sandboxing).
- **Search tools vary by platform.** On macOS, Linux and WSL, Claude Code provides Grep and Glob to an agent that lists them and leaves out Bash. An agent with Bash searches through Bash there.

Claude Code checks tool calls against your permission rules. Background specialists can request approval in the main session. A listed tool can still be unavailable or denied.

## Models, effort and manual fallback

### Fallback for a task

The operator can request the selected primary’s one alternate with `--fallback-from PRIMARY_ID --reason TEXT` after confirming unavailability before work starts. All four supplied task classes have a configured alternate. The resolver preserves effort and stays in the same client. Explicit family, model or version constraints and policy pins block task fallback. If the alternate fails, stop. See [task routing](routing.md).

### Fallback for a startup profile

The [README](../README.md) groups the static defaults by profile. Use the steps below only for direct startup with that profile. While a profile switch is active or the definitions drift, the resolver refuses all Claude route requests, including plain JSON. Restore the primary definitions before resolving another task.

Under `model_policy.fallback` in `conductor.yaml`, the operator can approve one switch before work starts, preserving effort. If the alternate fails, stop. The operator applies the profile switch by regenerating the definitions.

1. Confirm that the primary is unavailable before any work starts. The `/model` picker shows which models your account may use. It does not show outages. Authentication errors, rate limits, policy denials and timeouts do not qualify. See the [selection rules](spec.md).
2. Record the role, the requested and selected models, the effort and the reason.
3. Switch that profile to its one named fallback and verify the temporary state with the same flag.

   ```sh
   ruby scripts/generate_claude_agents.rb --use-fallback critical
   ruby scripts/generate_claude_agents.rb --check --use-fallback critical
   ```

   A plain `--check` compares the files with the primaries. It reports the switched definitions as changed until you restore them.
4. Start a new session. The switch affects every role in that profile. The conductor should omit per-call model and effort overrides for those specialists. These instructions cannot prevent an override. Verify the effective settings. Each affected definition carries a comment naming the substitution.
5. Restore the primaries, then verify them with a plain check.

   ```sh
   ruby scripts/generate_claude_agents.rb
   ruby scripts/generate_claude_agents.rb --check
   ```

A drift check cannot prevent a commit. It fails only where someone runs it, on your machine or in CI. Do not commit while a fallback is active.

Every model in the mapping is a Claude model. The schema rejects any other ID, and the validator rejects a model that also appears in `conductor.yaml`. The conductor chooses within the active client. Nothing in this repository moves work between Anthropic and OpenAI models. To change providers, start the other client yourself.

## What Claude Code can change on its own

Claude Code can change the effective model or effort independently of the operator’s fallback decision. The dedicated session plan uses three process environment variables. No script writes them to settings or starts a client.

| Mechanism | Effect | Conductor's position |
| --- | --- | --- |
| A `model` or `effort` argument on an Agent tool call | Overrides the definition for that delegation | Request the task’s family alias and effort unless an exact definition or manual fallback applies |
| `--model` at launch | Requests the main session model | Check the main session and any same-family delegations |
| `/model` during a session | Changes the main session's model | Don't switch in the middle of a task |
| `CLAUDE_CODE_SUBAGENT_MODEL` | Ranks below explicit definitions unless forced | The dedicated plan sets it to the selected ID |
| `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` | Forces the selected model across the session’s named specialists and disables the per-call model argument | Use only with the dedicated plan |
| An `availableModels` allowlist | Replaces a blocked subagent model automatically. An interactive session warns about a top-level subagent | Treat the warning as a reason to stop |
| A fallback chain of up to three models, from `--fallback-model` or `fallbackModel` | Switches without asking when a model is overloaded, unavailable or returns another non-retryable server error. The main session tries its primary again on the next turn. A specialist continues on the fallback, and its report opens with a notice that it switched | Leave the chain unset to keep fallback manual. The conductor is told to stop when a report says the model switched |
| Safety classifiers on Fable, Opus 5.5 and Sonnet 5.5 | Re-run a flagged request on an older model, or refuse it. The main session then stays on that model until `/model`. A flagged specialist re-runs without asking. With **Ask each time** under `/config`, the main session pauses first, a flagged specialist fails and a print-mode run ends in a refusal | Choose the behavior before a session. The guides describe no switch notice for a specialist in this case |
| `CLAUDE_CODE_EFFORT_LEVEL` | Overrides definition and call effort for the specialist and sets the main session’s effort | Use only with the dedicated plan |
| A managed `maxEffortLevel` or an organization effort limit | Caps the effort a subagent runs at | None. The cap belongs to your organization |
| An installed mod with an `agent.spawn` hook | Can set the model of a delegation | Review a mod before using it with Conductor |

The model configuration guide describes availability fallback only for a configured chain. The classifier fallback is separate and is on by default.

## Regenerate and check

| Command | Effect |
| --- | --- |
| `ruby scripts/generate_claude_agents.rb --preview` | Prints every definition with its state. Writes nothing |
| `ruby scripts/generate_claude_agents.rb` | Checks the whole change first. Then writes only the missing and changed definitions |
| `ruby scripts/generate_claude_agents.rb --check` | Exits with status 1 unless every definition is unchanged and no stale or shadow file is found |
| `ruby scripts/generate_claude_agents.rb --list` | Prints the agent table in this guide |
| `ruby scripts/validate_conductor.rb --claude-routes` | Prints the Claude table in the README |

Each generated path is in one of these states. Other files under `.claude/agents/` can be stale or shadow.

| State | Meaning | The generator |
| --- | --- | --- |
| unchanged | The file equals the generated output | Leaves it alone |
| missing | No file exists | Writes it |
| changed | The generator's own earlier output. A source changed since, or another fallback choice was active | Replaces it |
| edited | The file has the marker, but its digest is missing or does not match | Refuses |
| foreign | A file without the marker, or a folder, sits at a generated path | Refuses |
| linked | The path uses a symbolic link or the file has multiple hard links | Refuses |
| stale | A generated definition without a role | Refuses |
| shadow | Another file declares the name of a generated agent | Refuses |

The generator checks all output paths before writing and leaves unchanged files alone. A hand edit in one profile blocks a fallback switch in another. Run one generator at a time and keep the output directory idle during generation. An I/O failure during writes can leave a partial update. Inspect the files and run `--check` before retrying.

Preserve hand edits by moving the changes into `conductor.yaml`, the Claude mapping or the persona, or by saving a copy outside the agents directory. Move the edited definition aside before regenerating. Move or rename a foreign file. For a linked path, inspect both locations and use an independent file in a real directory. A stale definition can still contain local edits. Review it before moving it out of the agents directory. For a shadow, inspect the conflicting frontmatter and resolve the name collision. The generator never deletes a file.

The digest is a SHA-256 of the definition without the digest line itself. It tells untouched output from an accidental edit. It does not stop someone who also updates the digest, so review the committed files as you would any other change.

Generation is deterministic. The output depends only on `conductor.yaml`, the task policy, the Claude mapping, the personas and any `--use-fallback` choice, never on the date, the locale or the machine. Start a new session after regenerating, so that Claude Code reloads the conductor itself.

A relative inline link in a persona is rewritten to resolve from `.claude/agents/` when the link checker reads it as a link. Other forms stay as written, such as reference-style definitions and links whose text contains brackets. Use plain inline links in personas.

Claude Code identifies an agent by its `name` field and scans subfolders, so a second file with the same name could replace a generated definition. The check looks for such a file anywhere under `.claude/agents/` and reports it as a shadow.

The shadow check helps catch accidental duplicates. It checks root-level `name` entries in the YAML syntax tree without expanding aliases. This keeps a name in a multiline description from creating a false match. For malformed headers it falls back to scanning plain name lines. It misses a duplicate whose frontmatter it cannot read the way Claude Code does, for example one that uses a YAML alias or is not valid YAML, and it does not look inside linked folders. This repository does not rely on it: a test requires `.claude/agents/` to hold exactly the ten generated files, with no other definition, folder or link.

## Verify a setup

### Declared

After dependencies are installed, the [required checks](../CONTRIBUTING.md) run offline and need no account. They validate the routing policy, the mapping, the frontmatter of all ten definitions, the delegation and tool lists, determinism and drift.

### Observed

Claude Code 2.1.351 on Linux accepted all ten definitions with `claude plugin validate .claude/agents --strict`. This checks syntax. Use the repository tests for the expected role names, tools, model assignments and generated file contents. Use a signed-in session to verify execution.

### Intended

No session with a real model is recorded for this repository. Live checks still need to confirm that the conductor delegates as instructed, a specialist can complete approved edits and commands, the reviewer receives the evidence and the session follows the coordination rules.

To check them, start a fresh session that you are authorized to run, in a disposable copy of the repository. It needs a signed-in client and spends tokens. Use a task whose requested model and effort are available to your account.

```sh
claude --agent conductor --effort high
```

Send this request.

```text
Delegate to conductor-researcher only. State the chosen family, target version, effort and rationale before delegation. Identify the default workflow and its validation commands with file references. Wait for the result and summarize it. Do not edit files or run shell commands.
```

Record the requested route, the model and effort shown by `/tasks`, the named delegation, the specialist's result and the conductor's summary. A correct answer alone proves little, because the conductor can read the files itself. Before claiming that delegated edits or commands work, watch the coder edit a harmless fixture, the tester check it with Bash and supply the actual diff, and the reviewer receive that evidence. Record the client version, the model and effort shown, the tool calls and their outcomes. Leave out secrets and private transcripts. Report a missing tool and anything you could not see. Never loosen permissions to make a step pass.

The supplied conductor explicitly requests Fable, which can bill to usage credits depending on the plan. If an agent seems to be missing, start Claude Code with `--debug` and read why it was skipped.

## Limits

- A family alias or effort passed on an ordinary Agent call overrides a definition, including an advisory pin or manual profile fallback. The dedicated plan limits such overrides. Claude Code can still lower unsupported effort, apply caps or substitute a model. Verify the effective settings and stop on a mismatch or unverifiable hard requirement.
- The coordination rules are instructions. Nothing blocks a session that ignores a review or test gate.
- The rule against overlapping edits is also an instruction. Two editing specialists can still be started at once by mistake. Worktree isolation and hooks are [possible extensions](first-issues.md).
- The `Agent(...)` allowlist binds only while `conductor` is the main session.
- A definition with the same `name` from managed settings or an `--agents` flag takes precedence over these files. So does one in a nested `.claude/agents` that is closer to your working directory. The drift check covers `.claude/agents/` at the repository root only, so start Claude Code from there.
- Five roles can edit files, and the guides say that Claude Code picks up an edited definition on the next delegation. A specialist could therefore change a definition or the mapping during a session, or add a file that replaces an agent. Your permission prompts are the first safeguard. The drift check reports a changed or edited definition afterwards, and it does not catch every added file.
- A deny rule for those paths covers Claude Code's file tools and the file commands it recognizes inside a shell command. The [permissions guide](https://code.claude.com/docs/en/permissions) says that other shell commands can still change a denied file, such as a script that opens the file itself. Nothing in this repository isolates a session, and neither a tool list nor a deny rule does. To limit what a session can reach, run it in a container or a virtual machine, as the [sandboxing guide](https://code.claude.com/docs/en/sandboxing) recommends.
- The validator checks declarations. It cannot see which models, plan or limits your account has.
- The model IDs are for the Claude API. Amazon Bedrock uses different IDs, so adapt the mapping and its schema there.
