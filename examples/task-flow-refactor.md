# Example Task Flow: Refactor

## Input Task
`Restructure the README so onboarding is shorter and examples are easier to find, without changing repository behavior.`

## Why This Lifecycle Fits
This task changes structure and readability while preserving behavior. It is a good fit for a refactor-style workflow because the goal is clarity, not new capability.

Recommended lifecycle:

`conductor -> researcher -> designer -> coder -> reviewer -> integrator -> conductor`

## Stage Breakdown
### 1. Conductor
- Confirm the task is structural, not feature work.
- Choose a refactor lifecycle that prioritizes clarity and parity.

### 2. Researcher
- Identify current pain points in the README and related docs.
- Gather evidence about duplication, navigation issues, and weak onboarding paths.

### 3. Designer
- Propose a cleaner section order and a simpler information flow.
- Preserve the repository’s actual meaning while reducing friction.

### 4. Coder
- Rewrite and reorganize the affected documentation.
- Keep terminology and links consistent.

### 5. Reviewer
- Check that behavior and meaning did not drift during restructuring.
- Confirm that the resulting document is easier to scan.

### 6. Integrator
- Reconcile any cross-document references if multiple files changed together.

### 7. Conductor
- Send any files the integrator changed back to the reviewer before closing.
- Summarize the structural improvement and any remaining clarity gaps.

## Likely Outputs
- a reorganized README or related documentation
- updated internal links
- clearer onboarding flow without repository-behavior changes

## What This Example Demonstrates
- refactors in this repository often target information architecture
- design and review are the most important stages when behavior stays the same
- integrator is useful when clarity changes span multiple docs
