# Example Task Flow: Release Checklist

## Input Task
`Add a new release checklist and make it part of contributor documentation.`

## Why This Lifecycle Fits
This task is mostly documentation and process guidance. It does not require new product code, so a full implementation-heavy lifecycle would add unnecessary overhead.

Recommended lifecycle:

`conductor -> planner -> researcher -> documenter -> reviewer -> conductor`

## Stage Breakdown
### 1. Conductor
- Confirm the task is documentation-oriented.
- Choose a lightweight lifecycle.

### 2. Planner
- Break the task into two deliverables:
  - create or update the checklist
  - link it from contributor-facing docs
- Flag any need for portability or publishing review.

### 3. Researcher
- Inspect existing skills and docs.
- Identify the best target path, such as `.conductor/skills/release-checklist.md`.
- Identify where the checklist should be linked, such as `README.md` or `AGENTS.md`.

### 4. Documenter
- Create or update the checklist file.
- Add README links and short usage notes.
- Keep examples portable and repository-specific.

### 5. Reviewer
- Check that the guidance is clear, accurate, and not duplicated unnecessarily.
- Confirm all new links resolve and the wording matches repository policy.

### 6. Conductor
- Summarize what changed.
- Report any remaining documentation gaps.

## Likely Outputs
- a new or updated checklist in `.conductor/skills/`
- a README update linking the checklist
- optional AGENTS guidance if contributor expectations changed

## What This Example Demonstrates
- not every task needs the full default workflow
- documentation work can use a smaller, cheaper lifecycle
- skills are appropriate for reusable guidance
- conductor chooses the smallest workflow that still preserves quality
