# Skills vs MCP

## Purpose
This repository currently treats skills and MCP as complementary, not competing.

## Current Repository Direction
- Use Markdown-based skills in `.conductor/skills/` for guidance, checklists, best practices, and decision support.
- Use workflows in `.conductor/workflows/` for repeatable orchestration patterns.
- Keep personas in `.conductor/agents/` focused on role behavior and outputs.
- Do not introduce MCP just to store instructions or reusable knowledge.

## When Skills Are The Right Fit
Use a skill when the need is primarily informational or procedural:
- best practices
- review checklists
- triage guidance
- release readiness checks
- testing strategy notes

Skills in this repository are intentionally lightweight and portable. They are meant to improve context quality, not to provide hard-edged system integration.

## When MCP Would Be The Right Fit
Consider MCP only when the repository needs deterministic tool execution against external systems or structured local services:
- invoking stable APIs with validated inputs and outputs
- performing repeatable multi-step actions where composition matters
- integrating with external platforms, services, or developer tooling
- exposing a tool surface that benefits from testing and shared implementation

## Decision Rule
Ask this first:

`Do we need information delivery or tool execution?`

- If the answer is information delivery, add or improve a skill or workflow.
- If the answer is tool execution, evaluate MCP or another explicit integration layer.

## Repository Policy
- Prefer skills for knowledge and operating guidance.
- Prefer YAML, JSON, Markdown, Bash, Python, or Ruby for repository artifacts.
- Do not add MCP-related structure until there is a real integration target and a clear deterministic workflow to support.
