# Example Task Flow: Architecture Spike

## Input Task
`Explore whether conductor workflows should support a future runner without changing the current repository contract.`

## Why This Lifecycle Fits
This task is exploratory. It is about evaluating architecture, constraints, and future direction rather than implementing a feature immediately.

Recommended lifecycle:

`conductor -> planner -> researcher -> designer -> documenter -> conductor`

## Stage Breakdown
### 1. Conductor
- Confirm the task is exploratory and should not default to implementation.
- Choose a lifecycle that emphasizes analysis and documentation.

### 2. Planner
- Define the spike scope and success criteria.
- Limit the task to recommendations, tradeoffs, and next steps.

### 3. Researcher
- Inspect the current contract, validators, examples, and file layout.
- Identify constraints that a future runner would need to respect.

### 4. Designer
- Propose one or more runner-compatible directions.
- Preserve backward compatibility with the current config-first model where possible.
- Identify what should remain human-readable versus machine-consumable.

### 5. Documenter
- Capture conclusions, tradeoffs, and recommended next steps in `docs/`.
- Avoid presenting exploratory guidance as a committed roadmap.

### 6. Conductor
- Summarize the architectural options.
- Recommend whether to proceed, defer, or reject the idea.

## Likely Outputs
- an architecture note in `docs/`
- a shortlist of constraints for any future runner
- explicit non-goals to prevent accidental scope creep

## What This Example Demonstrates
- not every task should reach `coder`
- architecture work can end in documentation instead of implementation
- conductor should protect the repository from speculative complexity
