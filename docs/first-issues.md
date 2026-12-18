# Possible extensions

The contract, offline task resolver, route reports, JSON Schema checks, the Claude Code generator and [examples](../examples/README.md) are available today. The following ideas are unimplemented.

- Export reviewed persona instructions and explicit model settings to project-scoped Codex agent files, as the Claude Code generator does for Claude Code. Require a preview before replacing local settings.
- Check the target provider's visible models and reasoning efforts. Treat an incomplete catalog as unknown and leave selection to the operator.
- Evaluate a runner against the [task selection and fallback rules](spec.md), including permissions, interrupted tasks and evidence of which role did what.
- Enforce the coordination rules in Claude Code, for example with hooks that block overlapping edits or with worktree isolation for parallel editors.
- Block delegation to `conductor` as a subagent with a project permission rule, after confirming that the rule leaves `claude --agent conductor --effort high` working.
- Protect the definitions and the mapping from edits during a session, for example with a hook or a container. A path deny rule covers Claude Code's file tools and not every shell command.
- Harden the shadow check. It does not cover nested `.claude/agents` folders, files inside a linked folder, or frontmatter that it cannot read the way Claude Code does, such as YAML aliases and text that is not valid YAML. Closing the last gap means reading frontmatter exactly as Claude Code does.
- Re-base reference-style link definitions and links whose text contains brackets when generating definitions. Teach the link checker the same forms first, so that the two keep agreeing.
- Recheck the observed Claude Code behaviors against later versions: the `---` cut in frontmatter, duplicate agent names and the launch flags.
- Move the Codex models into a provider mapping in a later contract version, so that both providers are configured the same way.
- Add mappings for other clients, following the [Claude mapping](../.conductor/providers/claude.yaml).

These are design ideas. The repository contains no live provider integration. It calls no model and holds no credentials.
