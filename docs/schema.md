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

The model and effort constraints encode a reviewed subset of choices for this project. They do not promise account access. Change the schema and configuration together when a new model enters that subset.

## Repository checks

The loader accepts a single YAML document and rejects duplicate keys, aliases, merge keys and explicit tags. The validator checks that each fallback differs from its primary, IDs are unique and the entry exists. Each persona must be the role's own regular file at `.conductor/agents/<id>.md`. The conductor's delegates and the set of routing targets must cover exactly the registered specialists. Workflows start and end with the conductor and use known specialists between those steps.

The [regression suite](../tests/validate_conductor_test.rb) checks the shipped assignments and README route table. The [link checker](../scripts/check_links.rb) checks local Markdown link targets, including links inside `.conductor/`. It skips external URLs and does not validate heading anchors.

Run the [required checks](../CONTRIBUTING.md) from the repository root. The [spec](spec.md) explains the policy and v1 migration.
