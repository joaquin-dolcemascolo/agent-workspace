# Planning

Planning lives in GitHub, not in files. This folder holds only the stable context that agents read.

```
planning/
├── README.md             # This file
├── ARCHITECTURE.md       # Technology and structure decisions, written by the architect
├── contracts/            # Cross-cutting decisions, one file per area (+ README index)
├── GLOSSARY.md           # Domain vocabulary
├── DEV_ENV.md            # Local environment, smoke URL, and tests command
├── METHODOLOGY_VERSION   # agent-workspace version this project started from
├── templates/task.md     # Issue body template
├── coordination/
│   └── decisions.md      # Log of accepted contract changes (append only)
└── kickoff/
    ├── architect.md      # Architect: bootstrap and architecture changes
    └── orchestrator.md   # Orchestrator: day-to-day task flow
```

## Where things live

| Item | Lives in |
|---|---|
| Tasks | GitHub issues, one per task, body from `templates/task.md` |
| Status | Status field of the project board |
| Criticality | `crit:*` label on the issue |
| Dependencies | `Depends on: #N` in the issue body |
| Architecture | `planning/ARCHITECTURE.md` (current decisions and history) |
| Verdicts | Comments on the pull request, written by the orchestrator |
| Code | Branches `feature/PRJ-<issue>` and `fix/PRJ-<issue>`, merged to `main` |

## Tracks

| Track | Prefix | Covers |
|---|---|---|
| Contract | `CONTRACT` | Blocking cross-cutting definitions. Done first. |
| Architecture | `ARCH` | A problem with an architecture decision. Never dispatched: handled in an architect session. |
| Backend | `BE` | Server logic and API |
| Frontend | `FE` | Web interface |
| Mobile | `MOB` | Mobile application |
| Infrastructure | `INFRA` | Environment, CI, deployment |
| Quality | `QA` | Testing, technical debt |
| Docs | `DOCS` | Documentation |

Keep the tracks the project uses and remove the rest. A project may add its own track (for example `CLI`); the architect adds it to this table in the skeleton. The track goes in the issue title, for example `[BE] Create order endpoint`.

## Definition of done

Describe what must be true for the project to be ready. For example: the main user flow works end to end.