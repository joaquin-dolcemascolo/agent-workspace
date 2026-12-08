# agent-workspace

Template repository for building small software projects with autonomous AI agents (Claude Code).

Each project is a monorepo: application code, planning, and the rules that agents follow live in one place.

## Structure of a generated project

```
<project>/
├── CLAUDE.md                     # Always-loaded instructions for Claude Code (imports AGENTS.md)
├── AGENTS.md                     # Protocol: roles, criticality, claims, reviews, merges
├── .claude/agents/               # Subagents: critical-worker, standard-worker, light-worker, task-reviewer
├── planning/                     # Source of truth: tasks, contracts, backlog, decisions, metrics
│   ├── README.md
│   ├── BACKLOG.md                # Index of tasks, status and dependencies
│   ├── CONTRACTS.md              # Cross-cutting decisions (APIs, data models, states, roles)
│   ├── DEPENDENCIES.md
│   ├── GLOSSARY.md
│   ├── DEV_ENV.md                # How to run the project locally
│   ├── METHODOLOGY_VERSION       # Version of agent-workspace this project was created from
│   ├── tasks/                    # One file per task: PRJ-<TRACK>-<NNN>.md
│   ├── coordination/             # decisions.md and blockers.md
│   ├── metrics/tasks.csv         # One line per finished task
│   ├── templates/task.md
│   └── kickoff/orchestrator.md   # Prompt and launch command for the orchestrator
└── apps/                         # Application code (backend, web, mobile, ...)
```

## Creating a new project

Requirements: `git`, GitHub CLI (`gh`) authenticated, and this repository published on GitHub as a template repository.

```powershell
.\scripts\new-project.ps1 -Name my-app -Prefix MYA -Owner <github-user>
```

The script creates a private repository from this template, replaces the `PRJ` placeholder with your prefix, removes itself, and pushes an initial commit.

Alternative without the script: on GitHub, click "Use this template", then replace `PRJ` in the files yourself.

## Using it

1. Fill in `planning/CONTRACTS.md`, `GLOSSARY.md` and `DEV_ENV.md`.
2. Create the first tasks in `planning/tasks/` from `planning/templates/task.md`, and list them in `planning/BACKLOG.md`.
3. Start the orchestrator with the command in `planning/kickoff/orchestrator.md`.
4. The orchestrator classifies tasks, dispatches subagents in isolated worktrees, reviews, and merges. Humans intervene only in the cases listed in `AGENTS.md`.

## Key conventions

- The `status:` field in a task file is the source of truth, and only the orchestrator writes it, on `main`.
- Contracts marked `ACCEPTED` change only through a human-approved `CONTRACT` task.
- One pull request per task, on a branch named `feat/PRJ-<ID>-<slug>`.
- Acceptance criteria are not edited to make a task pass.
