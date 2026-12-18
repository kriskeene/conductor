@AGENTS.md

## Claude Code

Start the coordinator with `claude --agent conductor --effort high`. It delegates to the nine `conductor-*` specialists in `.claude/agents/`.

### Only when running as the Conductor coordinator

These delegation instructions apply only to the main session running the `conductor` agent. They do not apply to ordinary Claude Code sessions or specialists.

- Honor the user's constraints, any dedicated session and the active policy. For an ordinary unpinned task choose the supported family alias and effort for this delegation. Set the Agent call's `model` and `effort` explicitly. Never send a full ID on that call.
- For a pin, compatibility exception or manual fallback, omit both overrides. An alias or effort on the call can override a definition. If the selection must be binding, use the single-specialist procedure in `docs/routing.md`. Stop if you cannot verify a hard requirement.
- Only the operator may approve a fallback before work starts. Stop on any unexpected switch.

### Repository maintenance

- Never edit `.claude/agents/` by hand. Change `conductor.yaml`, `.conductor/routing.yaml`, `.conductor/providers/claude.yaml` or a persona in `.conductor/agents/`, then run `ruby scripts/generate_claude_agents.rb`.
- Run `ruby scripts/generate_claude_agents.rb --check` before finishing a change. CI fails when the generated files drift.
- Leave user and global settings alone. The dedicated plan applies only to the process the operator starts.
