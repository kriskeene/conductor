# Conductor

Codex-oriented multi-agent orchestration starter kit, reference implementation, and reusable scaffold for conductor-style workflows.

## Multi-Agent Orchestration
The main orchestration file is [conductor.yaml](conductor.yaml), and each agent persona lives under [.conductor/agents](.conductor/agents).

The default flow is:
`conductor -> planner -> researcher -> designer -> coder -> tester -> linter -> reviewer -> integrator -> documenter -> conductor`

### Agent Roles
- `conductor`: owns sequencing, delegation, and final synthesis
- `planner`: turns requests into staged execution plans
- `researcher`: gathers repository context and constraints
- `designer`: defines interfaces, boundaries, and technical approach
- `coder`: implements approved changes
- `tester`: creates or updates automated tests
- `linter`: handles formatting, lint, and static-quality checks
- `reviewer`: reviews diffs for bugs, regressions, and risks
- `integrator`: reconciles multi-agent outputs into one coherent change
- `documenter`: updates README, guides, and contributor-facing docs

### Model Policy
- `gpt-5.4`: `conductor`, `planner`, `researcher`, `designer`
- `gpt-5.3-codex`: `coder`, `tester`, `reviewer`, `integrator`
- `gpt-5.4-mini`: `linter`, `documenter`

This split keeps higher-reasoning agents on GPT-5.4, routes code-writing and code-review work to Codex, and uses lower-cost models for mostly mechanical support roles.

### Model Fallback Policy
- Prefer same-family alternatives first.
- If the primary model is unavailable, use the smallest practical substitute that preserves the role intent.
- Keep code-writing and code-review roles on Codex-family models when possible.
- Keep support roles on mini models when available to conserve tokens.

Current fallbacks:
- `gpt-5.4 -> gpt-5.4-mini`
- `gpt-5.3-codex -> gpt-5.2-codex`
- `gpt-5.4-mini -> gpt-5.4`

## How To Use This Repo
Use [conductor.yaml](conductor.yaml) as the top-level orchestration definition. It is the repository's canonical contract: the single machine-readable registry for agents, model assignments, workflow definitions, routing rules, and coordination policy.

Use the files under [.conductor/agents](.conductor/agents) as the source of truth for each agent’s persona, responsibilities, and expected output format.

### File Layout
- [conductor.yaml](conductor.yaml): orchestration config
- [.conductor/agents/conductor.md](.conductor/agents/conductor.md): orchestrator persona
- [.conductor/agents/planner.md](.conductor/agents/planner.md): planning persona
- [.conductor/agents/researcher.md](.conductor/agents/researcher.md): repository-context persona
- [.conductor/agents/designer.md](.conductor/agents/designer.md): architecture persona
- [.conductor/agents/coder.md](.conductor/agents/coder.md): implementation persona
- [.conductor/agents/tester.md](.conductor/agents/tester.md): automated-testing persona
- [.conductor/agents/linter.md](.conductor/agents/linter.md): lint and formatting persona
- [.conductor/agents/reviewer.md](.conductor/agents/reviewer.md): code-review persona
- [.conductor/agents/integrator.md](.conductor/agents/integrator.md): integration persona
- [.conductor/agents/documenter.md](.conductor/agents/documenter.md): documentation persona
- [.conductor/workflows](.conductor/workflows): reusable lifecycle playbooks
- [.conductor/skills](.conductor/skills): reusable checklists and operating notes
- [.conductor/architecture](.conductor/architecture): architecture notes and decision guides
- [docs/spec.md](docs/spec.md): contract and validation details
- [docs/schema.md](docs/schema.md): schema overview
- [docs/repo-name-check.md](docs/repo-name-check.md): repository naming assessment
- [docs/first-issues.md](docs/first-issues.md): suggested future improvements
- [docs/adoption-guide.md](docs/adoption-guide.md): how to introduce Conductor into an existing repository
- [examples](examples): worked adoption and task-flow examples
- [CHANGELOG.md](CHANGELOG.md): release history and versioning policy
- [CONTRIBUTING.md](CONTRIBUTING.md): contribution workflow and expectations
- [schema/conductor.schema.json](schema/conductor.schema.json): machine-readable contract schema
- [scripts/check_links.rb](scripts/check_links.rb): Markdown link validator
- [scripts/validate_conductor.rb](scripts/validate_conductor.rb): internal consistency validator
- [.github/workflows/validate.yml](.github/workflows/validate.yml): CI for validation checks

### Usage Notes
- Start with `conductor` for any new task.
- Use `planner` and `researcher` first when requirements or repository context are unclear.
- Route any code-writing or code-review work to the Codex-backed agents.
- Keep `linter` and `documenter` on lower-cost models unless the task becomes unusually complex.
- Update both `conductor.yaml` and the relevant persona file when adding or changing an agent.
- Keep the repository workspace-agnostic: use relative paths, avoid user-specific filesystem references, and do not assume a fixed local directory layout.
- This repository is Codex-specific today, but its file layout is intended to be adaptable later.
- Validate changes with `ruby scripts/validate_conductor.rb`.
- Check documentation links with `ruby scripts/check_links.rb`.

### Recommended Lifecycles
Use these as defaults rather than forcing every task through the full pipeline.

- New feature:
  `conductor -> planner -> researcher -> designer -> coder -> tester -> linter -> reviewer -> integrator -> documenter -> conductor`
- Bug fix:
  `conductor -> researcher -> planner -> coder -> tester -> linter -> reviewer -> conductor`
- Refactor with behavior parity:
  `conductor -> researcher -> designer -> coder -> tester -> reviewer -> integrator -> conductor`
- Documentation-only update:
  `conductor -> researcher -> documenter -> reviewer -> conductor`
- Lint or formatting cleanup:
  `conductor -> researcher -> linter -> reviewer -> conductor`
- Test-only improvement:
  `conductor -> researcher -> tester -> reviewer -> conductor`
- Multi-branch or multi-agent merge:
  `conductor -> planner -> coder -> tester -> reviewer -> integrator -> documenter -> conductor`
- Architecture spike or feasibility study:
  `conductor -> planner -> researcher -> designer -> documenter -> conductor`

Choose the smallest lifecycle that still gives adequate planning, validation, and review for the change.

### Workflow Playbooks
- [feature.md](.conductor/workflows/feature.md): new capability workflow
- [bugfix.md](.conductor/workflows/bugfix.md): defect investigation and repair
- [refactor.md](.conductor/workflows/refactor.md): structure improvements with behavior parity
- [docs.md](.conductor/workflows/docs.md): documentation-only changes
- [review.md](.conductor/workflows/review.md): review-focused validation pass

### Reusable Skills
- [bug-triage.md](.conductor/skills/bug-triage.md): defect intake checklist
- [integration-decision.md](.conductor/skills/integration-decision.md): when to add skills, workflows, or MCP-style integrations
- [review-checklist.md](.conductor/skills/review-checklist.md): code and design review checklist
- [release-checklist.md](.conductor/skills/release-checklist.md): publish/share readiness checklist
- [test-strategy.md](.conductor/skills/test-strategy.md): testing scope checklist
- [portability-check.md](.conductor/skills/portability-check.md): public repo portability checklist

## Skills And MCP
This repository currently uses the term `skill` to mean lightweight, knowledge-oriented Markdown guidance. Skills here are for context enrichment, checklists, best practices, and reusable operating notes.

MCP is treated as a separate category: deterministic tool execution and external integration. That means this repository should not add MCP-related structure just to store instructions or reusable knowledge. A future MCP addition would only be justified if there is a real need for stable tool execution against external systems or services.

Use this decision rule:
- If the problem is information delivery, add a skill or workflow.
- If the problem is tool execution, evaluate MCP or another explicit integration layer.

See [skills-vs-mcp.md](.conductor/architecture/skills-vs-mcp.md) for the detailed rationale.

## Worked Examples
[examples/README.md](examples/README.md) contains concrete examples of how to apply this repository.

### Starting A New Repository
1. Copy `conductor.yaml`, `.conductor/`, `README.md`, `AGENTS.md`, `docs/`, `scripts/`, and `examples/` into the new repository.
2. Adjust agent personas, workflows, and skills to match the new project.
3. Validate with `ruby scripts/validate_conductor.rb`.
4. Use `conductor` as the entry point for new tasks.

### Adding To An Existing Repository
1. Copy `conductor.yaml`, `.conductor/`, `docs/`, `schema/`, `scripts/`, and any wanted `examples/` files into the existing repository.
2. Keep the host repository’s build and test commands in place; only adapt orchestration docs and personas.
3. Add project-specific workflows or skills instead of overloading `AGENTS.md`.
4. Validate the new layout and update the host repository README with the chosen usage pattern.

### Example Task Flow
Task:
`Add a new release checklist and make it part of contributor documentation.`

Recommended lifecycle:
`conductor -> planner -> researcher -> documenter -> reviewer -> conductor`

Likely outputs:
- a new or updated checklist in `.conductor/skills/`
- README updates linking the checklist
- AGENTS guidance if contributor behavior changed

Full walkthrough:
- [task-flow-architecture-spike.md](examples/task-flow-architecture-spike.md)
- [task-flow-feature.md](examples/task-flow-feature.md)
- [task-flow-bugfix.md](examples/task-flow-bugfix.md)
- [task-flow-refactor.md](examples/task-flow-refactor.md)
- [task-flow-release-checklist.md](examples/task-flow-release-checklist.md)

## Portability
This repository is intended to be safe to clone and use on any machine. Keep configuration and documentation portable.

- Use relative paths such as `.conductor/agents` or `conductor.yaml`.
- Do not hardcode local paths like `/Users/<name>/...` or machine-specific mount points.
- Avoid examples that depend on one editor, shell profile, or workstation layout.
- Prefer descriptive placeholders when an absolute path is unavoidable in an example.

## Contributing
See [CONTRIBUTING.md](CONTRIBUTING.md) for contribution rules, required checks, and versioning expectations.
