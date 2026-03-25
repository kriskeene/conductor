# Test Strategy

## Purpose
Use this checklist when deciding what automated coverage a change needs.

## Checklist
- Identify the highest-risk behavior touched by the change.
- Add regression coverage for known failures first.
- Cover main flow before adding low-value edge cases.
- Prefer deterministic unit or integration tests over brittle end-to-end checks.
- If coverage is not practical, document the gap and manual verification plan.
