# Planning

Source of truth for the project: context, tasks, contracts, and decisions. Agents read this before touching code.

```
planning/
├── README.md             # This file
├── BACKLOG.md            # Index: one row per task, with status and dependencies
├── CONTRACTS.md          # Cross-cutting decisions that affect many tasks
├── DEPENDENCIES.md       # Dependency graph
├── GLOSSARY.md           # Domain vocabulary
├── DEV_ENV.md            # Local development environment
├── METHODOLOGY_VERSION   # agent-workspace version this project started from
├── templates/task.md     # Task template
├── tasks/                # PRJ-<TRACK>-<NNN>.md, one task per file
├── coordination/         # decisions.md and blockers.md
├── metrics/tasks.csv     # One line per finished task
└── kickoff/              # Orchestrator prompt and launch command
```

## Tracks

| Track | Prefix | What it covers |
|---|---|---|
| Contract | `CONTRACT` | Blocking cross-cutting definitions. Done first. |
| Backend | `BE` | Server logic and API |
| Frontend | `FE` | Web interface |
| Mobile | `MOB` | Mobile application |
| Infrastructure | `INFRA` | Environment, CI, deployment |
| Quality | `QA` | Testing, technical debt |
| Docs | `DOCS` | Documentation |

Remove the tracks the project does not use, and add the ones it needs.

## Statuses

`todo` → `in-progress` → `in-review` → `done`, with `blocked` as a side state for external blockers or human decisions.

- `status:` in a task's front matter is the source of truth.
- Only the orchestrator writes it, and only on `main`.
- `BACKLOG.md` must reflect it.

## Definition of done

Describe here what must be true for the project to be considered ready. For example: the main user flow works end to end.
