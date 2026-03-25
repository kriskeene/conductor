# Example Task Flow: Bug Fix

## Input Task
`Fix a configuration parser bug that crashes when a required field is missing.`

## Why This Lifecycle Fits
This task changes behavior in code, needs root-cause analysis, and should add regression protection. It benefits from a tighter implementation and validation loop than a documentation-only change.

Recommended lifecycle:

`conductor -> researcher -> planner -> coder -> tester -> linter -> reviewer -> conductor`

## Stage Breakdown
### 1. Conductor
- Confirm the task is a behavior bug rather than a new feature.
- Select a bug-fix lifecycle that emphasizes diagnosis and regression coverage.

### 2. Researcher
- Locate the parser, entry points, and failure path.
- Identify current validation behavior and likely affected tests.
- Gather evidence about how missing fields are handled today.

### 3. Planner
- Define the smallest defensible fix.
- Identify required regression coverage.
- Separate the code change from any optional cleanup.

### 4. Coder
- Implement the fix in the parser or validation path.
- Preserve surrounding behavior that is not part of the defect.
- Keep the change scoped to the failure mode.

### 5. Tester
- Add or update tests for the missing-field case.
- Cover both the failure condition and the expected safe behavior.

### 6. Linter
- Run formatting and static checks.
- Flag any style or static-analysis issues introduced by the fix.

### 7. Reviewer
- Confirm the bug is actually addressed.
- Check for behavioral regressions or incomplete validation.
- Verify the tests meaningfully cover the failure mode.

### 8. Conductor
- Summarize the fix, validation, and any residual risk.

## Likely Outputs
- a targeted parser or validation code change
- regression tests covering the missing-field path
- lint-clean diffs ready for merge

## What This Example Demonstrates
- code changes should usually start with repository evidence, not implementation guesses
- bug fixes should prefer the smallest safe change
- tests and review are part of the fix, not optional follow-up
