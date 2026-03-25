# Integration Decision

## Purpose
Use this checklist before adding MCP, scripts, or other automation layers.

## Checklist
- Is the problem mainly knowledge delivery or actual tool execution?
- Would a Markdown skill or workflow solve the problem without adding infrastructure?
- Does the proposed integration need validated inputs and predictable outputs?
- Will the tool need shared code, tests, or reuse across multiple workflows?
- Is there a real external system or service to integrate with?
- Can the same outcome be achieved more simply with Bash, Python, or Ruby in the local repository?

## Decision Heuristic
- Choose a skill when the goal is guidance, context, or best-practice reinforcement.
- Choose a workflow when the goal is repeatable orchestration across existing agents.
- Choose MCP only when deterministic integration or composable tool execution is the actual need.
