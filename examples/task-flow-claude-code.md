# Example Task Flow: Bug Fix With Claude Code

## Input Task
`Fix a configuration parser bug that crashes when a required field is missing.`

## Why This Example Exists
The [bug fix example](task-flow-bugfix.md) describes the lifecycle. This one shows how the same lifecycle is meant to run in Claude Code, with each specialist started from [.claude/agents](../.claude/agents). It describes intended behavior. No session with a real model is recorded for this repository.

Start the coordinator from the repository root, then give it the task.

```sh
claude --agent conductor --effort high
```

## Choose a route at each handoff

The conductor uses the [task policy](../docs/routing.md) for each new delegation. Assume the account supports the requested models and the user has no overrides. For a bounded parser bug, the conductor could make these choices.

| Work | Specialist | Task | Agent alias | Effort |
| --- | --- | --- | --- | --- |
| Locate the missing-field check | Researcher | routine | `haiku` | low |
| Plan the fix and regression test | Planner | standard | `sonnet` | medium |
| Fix the parser | Coder | standard | `sonnet` | medium |
| Verify the regression case | Tester | standard | `sonnet` | medium |
| Run the existing lint check | Linter | routine | `haiku` | low |
| Check the diff and test evidence | Reviewer | standard | `sonnet` | medium |

If the parser also merges defaults across several services, pause and replan. A fresh coder delegation could use the complex route with `opus` and high effort. The coder’s tools and the requirement for independent review stay the same.

The conductor records the newest eligible version for each family, the requested effort and the reason. It uses a family alias on ordinary Agent calls. Check the effective settings in `/tasks`. An alias can override a definition. If a review requires a specific release, use the [dedicated session procedure](../docs/routing.md) for that reviewer only. Bring the result back to the original workflow.

If the requested model is confirmed unavailable before work begins, the operator may approve the task’s one configured alternate at the same effort. Stop on a conflict with a user constraint or a policy pin. Never retry work that may have changed files.

## Stage Breakdown
### 1. Conductor
- Select the bug-fix lifecycle.
- Delegate each stage with the Agent tool. The conductor reads files and never edits them or runs commands.

### 2. `conductor-researcher`
- Locate the parser and the failure path with read-only tools.
- Return file references and open questions.

### 3. `conductor-planner`
- Propose the smallest defensible fix and the regression case, without editing.

### 4. `conductor-coder`
- Implement the fix in the files the task names.
- List every path changed and every command run.

### 5. `conductor-tester` and `conductor-linter`
- Start after the coder has finished. They may overlap only when they will not write to the same files.
- Return test results and lint status as evidence.
- Collect the diff for the reviewer, because neither of them wrote the change.

### 6. `conductor-reviewer`
- Receive the diff and that evidence from the conductor, because this role cannot run commands.
- Return findings by severity and residual risks.

### 7. Conductor
- Accept the change only with test evidence and a review.
- Summarize the fix and any remaining risk.

## What The Definitions Declare
- a tool list for each agent, with only read tools for the researcher, planner and reviewer
- the committed conductor's list of nine subagent types
- a default model and effort for each role

## How To Verify The Workflow

Follow the [Claude Code verification procedure](../docs/claude-code.md#verify-a-setup) in a disposable checkout. Confirm the named specialist, the effective model and effort, the actual tool result and the evidence returned to the coordinator.

## What Is Intended And Unverified
- that a real model delegates each stage as described above
- the order of the stages, and the review and test gates
- keeping two editing roles off the same files
- that the reviewer receives the diff and the test evidence

## What This Example Demonstrates
- role selection and model selection are separate decisions
- read-only roles need their evidence passed to them
- acceptance stays with the conductor
