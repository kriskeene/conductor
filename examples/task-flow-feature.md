# Example Task Flow: Feature Development

## Input Task
`Add a reusable validation checklist and link it from the main README.`

## Why This Lifecycle Fits
This task introduces a new reusable capability to the repository and changes public documentation. It benefits from planning, structure, documentation, and review, even though it does not require application code.

Recommended lifecycle:

`conductor -> planner -> researcher -> designer -> coder -> tester -> reviewer -> documenter -> conductor`

## Stage Breakdown
### 1. Conductor
- Confirm the task adds a new reusable repository capability.
- Select a feature-oriented lifecycle.

### 2. Planner
- Define the feature scope and expected deliverables.
- Separate required work from optional follow-up.

### 3. Researcher
- Inspect current skills, docs, and examples.
- Identify the most consistent location for the new feature.

### 4. Designer
- Decide whether the new capability belongs in `.conductor/skills/`, `docs/`, or both.
- Keep the interface lightweight and reusable.

### 5. Coder
- Create the new file or supporting script.
- Keep the change scoped to the requested feature.

### 6. Tester
- Validate the new feature in the smallest practical way.
- Add checks or examples if they materially improve confidence.

### 7. Reviewer
- Check that the feature is coherent, reusable, and consistent with repository policy.

### 8. Documenter
- Link the feature from `README.md` and any relevant supporting docs.

### 9. Conductor
- Summarize the delivered feature and any next-step improvements.

## Likely Outputs
- a new reusable file under `.conductor/skills/` or `docs/`
- README updates exposing the new capability
- optional example updates if discoverability matters

## What This Example Demonstrates
- features in this repository are often documentation or workflow features, not app code
- design still matters for repository structure
- documentation is part of feature completion
