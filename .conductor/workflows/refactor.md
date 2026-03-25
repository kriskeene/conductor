# Refactor Workflow

## Use When
Improving structure, readability, or maintainability without intentionally changing behavior.

## Default Lifecycle
`conductor -> researcher -> designer -> coder -> tester -> reviewer -> integrator -> conductor`

## Focus
- Preserve behavior while improving structure.
- Keep changes scoped and easy to review.
- Validate critical paths that might have been disturbed.

## Exit Criteria
- Code is simpler or clearer than before.
- Public behavior remains unchanged.
- Review confirms no hidden regression risk.
