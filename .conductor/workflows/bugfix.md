# Bugfix Workflow

## Use When
Fixing incorrect behavior, regressions, crashes, or broken integrations.

## Default Lifecycle
`conductor -> researcher -> planner -> coder -> tester -> linter -> reviewer -> conductor`

## Focus
- Reproduce and understand the failure before changing code.
- Prefer the smallest defensible fix.
- Add regression coverage for the observed failure mode.

## Exit Criteria
- Root cause is identified or strongly evidenced.
- The bug no longer reproduces.
- Regression protection exists or the testing gap is documented.
