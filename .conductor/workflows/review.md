# Review Workflow

## Use When
Running a quality pass on an existing change, branch, or patch set.

## Default Lifecycle
`conductor -> researcher -> linter -> reviewer -> conductor`

## Focus
- Gather evidence before making claims.
- Prioritize correctness, regression risk, and missing validation.
- Escalate to `tester` or `integrator` only when gaps require it.

## Exit Criteria
- Findings are ordered by severity.
- Residual risks and test gaps are explicit.
- The review distinguishes real bugs from style-only comments.
