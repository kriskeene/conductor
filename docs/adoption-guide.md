# Adoption Guide

## Purpose
This guide explains how to introduce Conductor into a mature existing repository without disrupting that repository's current build, test, or release process.

## Recommended Adoption Path
### 1. Start With The Contract
Copy these into the host repository:
- `conductor.yaml`
- `.conductor/`
- `schema/conductor.schema.json`
- `scripts/validate_conductor.rb`
- `scripts/check_links.rb`

Keep the [spec](spec.md) and [schema guide](schema.md) available for reference. The upstream regression tests check this repository’s exact roles and README. If you copy them, adapt those expectations to the host project.

Do not change the host repository’s application layout just to match Conductor.

### 2. Preserve Existing Engineering Workflow
Keep the host repository’s:
- build commands
- test commands
- lint commands
- deployment flow
- review process

Conductor should describe orchestration around the work, not replace the host project’s engineering system.

### 3. Adapt Personas To The Host Repository
Update:
- agent descriptions
- workflow playbooks
- reusable skills

Focus on the host repository’s reality:
- architecture
- commands
- testing approach
- release constraints

### 4. Start Small
Adopt only the workflows you actually need first:
- `bugfix`
- `docs`
- `review`

Add `feature` or `refactor` flows later if they prove useful.

### 5. Validate Early
Use Ruby 3.4 and install the schema validator once. Check the resolved profiles against the host workspace before assigning a task.

```sh
gem install json_schemer -v 2.5.0 --no-document
ruby scripts/validate_conductor.rb --routes
ruby scripts/check_links.rb
```

### 6. Document The Local Usage Pattern
Add a short section to the host repository README covering:
- what Conductor is used for
- where the contract lives
- which workflows are currently adopted
- which commands remain owned by the host repository

## Common Mistakes
- rewriting the host repo structure to fit the scaffold
- copying examples without adapting them
- overloading `AGENTS.md` instead of adding focused skills or workflows
- treating Conductor as a runtime before deciding how it will be consumed

## Rule Of Thumb
Conductor should make an existing repository easier to reason about, not heavier to maintain.
