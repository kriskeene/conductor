# Schema

## Purpose
This document describes the expected structure of `conductor.yaml`.

The machine-readable schema lives at:
- `schema/conductor.schema.json`

Use the schema and the validator together:
- the schema documents the contract shape
- the validator checks repository-specific consistency such as file existence and agent references

## Top-Level Keys
- `version`
- `orchestration`
- `agents`
- `model_policy`
- `workflows`
- `routing_rules`
- `coordination_rules`

## Orchestration
Required fields:
- `name`
- `purpose`
- `description`
- `execution_mode`
- `default_entry_agent`
- `runtime_status`

## Agents
Each agent entry should define:
- `id`
- `type`
- `model`
- `fallback_model`
- `reasoning_effort`
- `persona_file`

Optional fields:
- `delegates_to`

## Workflows
`workflows` is a mapping from workflow name to an ordered list of agent IDs.

## Routing Rules
Each routing rule should define:
- `when`
- `send_to`

## Coordination Rules
`coordination_rules` is a list of human-readable operating constraints.

## Validation Commands
```bash
ruby scripts/validate_conductor.rb
ruby scripts/check_links.rb
```
