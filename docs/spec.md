# Conductor Spec

## Purpose
`conductor.yaml` is the canonical orchestration contract for this repository.

That means it is the single machine-readable file that answers these questions:
- which agents exist
- which persona file defines each agent
- which model and fallback model each agent should use
- which workflows are valid
- which routing rules and coordination rules apply

The Markdown files under `.conductor/` are the human-readable detail layer. `conductor.yaml` is the index and registry that ties them together.

## Why This File Exists
Without a central contract, the repository would only be a loose collection of Markdown files. `conductor.yaml` gives the project one source of truth that can be:
- validated
- documented consistently
- consumed by future tooling
- copied into another repository without guessing how the pieces fit together

Today this repository is config-first, not runner-first. In other words, `conductor.yaml` is not yet executed by a dedicated runtime in this repo. It defines the structure that people and future tooling should follow.

## Required Structure
At minimum, `conductor.yaml` should define:
- `version`
- `orchestration`
- `agents`
- `workflows`
- `routing_rules`
- `coordination_rules`

Each agent entry should define:
- `id`
- `type`
- `model`
- `fallback_model`
- `reasoning_effort`
- `persona_file`

## Relationship To Other Files
- `.conductor/agents/*.md`: role behavior and output expectations
- `.conductor/workflows/*.md`: lifecycle playbooks
- `.conductor/skills/*.md`: reusable checklists and decision support
- `README.md`: onboarding and usage guidance
- `AGENTS.md`: contributor-facing repository guidance

## Validation
Run:

```bash
ruby scripts/validate_conductor.rb
```

The validator checks internal consistency, including required keys, referenced persona files, workflow agent IDs, and routing targets.

Schema reference:

```bash
cat schema/conductor.schema.json
```

## Future Direction
This spec is intentionally small and portable. A future runner can consume `conductor.yaml`, but the file remains useful even without one because it keeps the repository coherent and copyable.
