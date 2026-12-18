# Contract validation

[conductor.schema.json](../schema/conductor.schema.json) defines the Draft 2020-12 structure for [conductor.yaml](../conductor.yaml). The [Ruby validator](../scripts/validate_conductor.rb) checks the schema before checking relationships that depend on the rest of the repository.

## Structural checks

| Field | Constraint |
| --- | --- |
| `version` | Contract version 2. Release numbers are tracked separately. |
| `orchestration` | Nonblank name, purpose and description, sequential execution with targeted parallelism, `conductor` entry and `config_first` status |
| `agents[]` | ID, type, profile and relative persona path. Only the conductor has `delegates_to`. |
| `model_policy.profiles` | Required critical, standard and focused entries with allowed primary, fallback and effort combinations |
| `model_policy.fallback` | Manual choice, confirmed primary unavailability before start, one hop, then stop |
| `workflows` | Named step lists including `default`, each with at least three steps |
| `routing_rules[]` | Nonblank `when` condition and `send_to` ID |
| `coordination_rules[]` | At least one nonblank instruction |

The v2 profile constraints apply to static startup defaults and manual fallback pairs. When those choices change, update the matching schema and configuration together. The separate task policy can accept new model versions without changing the v2 schema.

## Repository checks

The loader accepts a single YAML document and rejects duplicate keys, aliases, merge keys and explicit tags. The validator checks that each fallback differs from its primary, IDs are unique and the entry exists. Each persona must be the role's own regular file at `.conductor/agents/<id>.md`. The conductor's delegates and the set of routing targets must cover exactly the registered specialists. Workflows start and end with the conductor and use known specialists between those steps.

## Task routing policy

The [routing schema](../schema/routing.schema.json) describes [.conductor/routing.yaml](../.conductor/routing.yaml). The validator checks the policy when present, even on a Codex-only host, and reports it in the default status output. Its version is independent of the contract version.

| Field | Constraint |
| --- | --- |
| `version` | Routing format 1 |
| `tasks` | At least one named task. Each includes a nonblank `when` description and choices for both `codex` and `claude` |
| Client choice | A `family` and `effort`, with optional `model` and `reason` |
| `catalogs` | Separate, nonempty `codex` and `claude` catalogs keyed by model ID |
| Catalog entry | A `family`, a quoted numeric `version` and a nonempty list of distinct declared `efforts` |
| `fallbacks` | Optional maps by client. Each primary ID maps to a distinct alternate in the same catalog with at least one effort level in common |

The [resolver](../scripts/task_routing.rb) checks the relationships between choices and catalogs. A family must offer the requested effort. Versions compare component by component, so `"6.10"` follows `"6.9"`. An explicit older pin requires a reason. Repeating the pinned family preserves its model and reason. An inventory can narrow the declared efforts for an existing model. Conflicting constraints and ambiguous versions stop resolution. These checks cannot establish account access or discover releases missing from the input. See [task routing](routing.md) for inventory and override examples.

[Task fallback](../scripts/task_fallback.rb) uses the active client’s map. The supplied primary must match the configured route for this task and effort. The alternate must support that effort in the selected inventory. The resolver never follows a second mapping. A task with explicit family, model or version constraints or a policy pin cannot use this path.

## Claude provider mapping

[claude-provider.schema.json](../schema/claude-provider.schema.json) defines the structure of [.conductor/providers/claude.yaml](../.conductor/providers/claude.yaml). The mapping is optional. When the file is absent, the validator skips Claude provider checks. A file that is present is checked in every mode, including `--routes`. It must hold a mapping, and the validator stops if its schema is missing.

| Field | Constraint |
| --- | --- |
| `version` | Mapping format 1 |
| `provider`, `client` | `anthropic` and `claude_code` |
| `profiles` | Exactly critical, standard and focused. Each has `model`, `fallback_model` and `reasoning_effort`, drawn from the reviewed Claude models and effort levels |
| `tool_profiles` | Exactly `read_only`, `edit` and `edit_and_execute`. Each is a list without duplicates, limited to the tools reviewed for that profile. Each must hold `Read`. `edit` and `edit_and_execute` must also hold `Edit` or `Write`, and `edit_and_execute` must hold `Bash`. `Agent` is never allowed |
| `agent_tools` | One tool profile name for each role ID. The planner, researcher, designer and reviewer must use `read_only` |

The validator then compares the mapping with the contract. The profile names must match. Each fallback must differ from its primary, and no model may also appear in `conductor.yaml`. `agent_tools` must cover exactly the registered agents, and the entry agent must use `read_only`.

`reasoning_effort` becomes `effort` in a generated definition and supplies the default for that role. A per-call alias or effort can override the definition, even during a profile fallback. See the [dedicated session procedure](routing.md) for exact requests. The conductor's `Agent(...)` allowlist is derived from `delegates_to`, so the mapping never states it.

## Generated definitions

`ruby scripts/generate_claude_agents.rb --check` renders the ten Claude Code definitions in memory and compares them with [.claude/agents](../.claude/agents). It reports a path as missing, changed, edited, foreign, linked, stale or shadow. A changed file is the generator's own earlier output. An edited file has the generator's marker, but its digest is missing or does not match. A foreign file has no marker. A linked path passes through a symbolic link or refers to a file with multiple hard links. A stale file is a generated definition that no longer maps to a role. A shadow file declares the `name` of a generated agent from another path anywhere under `.claude/agents/`, where Claude Code could load it in place of the generated one. Line endings are ignored, so a checkout that converts them still passes.

Each definition records a SHA-256 digest of its own content, without the digest line, on the line after the marker. The generator uses it to tell its untouched output from a later edit. It checks the whole change before it writes. It then writes only missing and changed definitions, and it writes nothing while an edited, foreign, linked, stale or shadow path remains. The digest catches accidents. It does not stop an edit that also updates the digest.

The shadow check is a lint for accidental duplicates. It checks root-level `name` entries in the YAML syntax tree without expanding aliases. This keeps a name in a multiline description from creating a false match. For malformed headers it falls back to scanning plain name lines. It misses a duplicate whose frontmatter it cannot read the way Claude Code does, for example one that uses a YAML alias or is not valid YAML, and it misses files inside a linked folder. The test suite therefore pins this repository's `.claude/agents/` to exactly the ten generated files.

The generator needs one thing from each persona: a `## Mission` section, whose text becomes part of the agent's description. It writes the description as the last frontmatter field and stops when a frontmatter line would contain `---`, because Claude Code ends the frontmatter there. Keep `---` out of missions, routing rules, role IDs and persona file names. A relative inline link in a persona is rewritten to resolve from `.claude/agents/` when the link checker reads it as a link. Other link forms stay as written.

## Tests and links

The [regression suite](../tests/validate_conductor_test.rb) checks the shipped assignments and README route table. A [second suite](../tests/claude_agents_test.rb) covers Codex compatibility, the Claude mapping, the generated definitions and the documentation tables. The [routing suite](../tests/task_routing_test.rb) tests task selection inputs, version ordering, overrides, rejected requests and Claude session definitions. The [link checker](../scripts/check_links.rb) checks local Markdown link targets, including links inside `.conductor/` and `.claude/agents/`. It ignores link titles, skips external URLs and does not validate heading anchors.

Run the [required checks](../CONTRIBUTING.md) from the repository root. The [spec](spec.md) explains the policy and v1 migration.
