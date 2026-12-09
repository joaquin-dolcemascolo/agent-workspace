# agent-workspace

Template repository for building small software projects with autonomous AI agents (Claude Code).

Each project is a monorepo: application code, planning, and the rules that agents follow live in one place.

## Structure of a generated project

```
<project>/
├── CLAUDE.md                     # Always-loaded instructions for Claude Code (imports AGENTS.md)
├── AGENTS.md                     # Protocol: roles, criticality, claims, reviews, merges
├── .claude/agents/               # Subagents: critical-worker, standard-worker, light-worker, task-reviewer
├── planning/                     # Stable context. Tasks live in GitHub issues, not in files
│   ├── README.md
│   ├── contracts/                # Boundary between apps: README index + one file per area
│   ├── GLOSSARY.md
│   ├── DEV_ENV.md                # Local setup, tests command, OpenAPI command, smoke URL
│   ├── METHODOLOGY_VERSION       # Version of agent-workspace this project was created from
│   ├── coordination/decisions.md # Log of accepted contract changes
│   ├── templates/task.md         # Issue body template
│   └── kickoff/orchestrator.md   # Prompt and launch command for the orchestrator
├── scripts/merge-gate.ps1        # The only path to a merge (checks, contracts, path rule)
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

1. Fill in `planning/contracts/`, `GLOSSARY.md` and `DEV_ENV.md`. On the project board, open Workflows and turn off "Item closed". This can only be done in the web UI.
2. Create the first issues from `planning/templates/task.md`, one per task, on the project board.
3. Start the orchestrator with the command in `planning/kickoff/orchestrator.md`.
4. The orchestrator classifies tasks, dispatches subagents in isolated worktrees, reviews, and merges. Humans intervene only in the cases listed in `AGENTS.md`.

## Key conventions

- Task status is the Status field of the GitHub project board. Only the orchestrator writes it.
- Contracts marked `accepted` change only through a human-approved `CONTRACT` task.
- One pull request per task, on a branch named `feature/PRJ-<issue>` or `fix/PRJ-<issue>`, where `<issue>` is the GitHub issue number.
- Acceptance criteria are not edited to make a task pass.
