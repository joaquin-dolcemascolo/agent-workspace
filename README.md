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
│   ├── ARCHITECTURE.md           # Technology decisions (current + history), written by the architect
│   ├── contracts/                # Boundary between apps: README index + one file per area
│   ├── GLOSSARY.md
│   ├── DEV_ENV.md                # Local setup, tests command, OpenAPI command, smoke URL
│   ├── METHODOLOGY_VERSION       # Version of agent-workspace this project was created from
│   ├── coordination/decisions.md # Log of accepted contract changes
│   ├── templates/task.md         # Issue body template
│   └── kickoff/                  # Prompts and launch commands: architect.md, orchestrator.md
├── .claude/settings.json         # Shared permissions: helper scripts, git and gh subcommands
├── scripts/                      # gate.ps1 + merge-gate.ps1 (the only path to a merge), claim, set-status, post-verdict, run-tests
└── apps/                         # Application code (backend, web, mobile, ...)
```

## Creating a new project

Requirements: `git`, GitHub CLI (`gh`) authenticated, and this repository published on GitHub as a template repository.

```powershell
.\scripts\new-project.ps1 -Name my-app -Prefix MYA -Owner <github-user>
```

The script creates a private repository from this template, replaces the `PRJ` placeholder with your prefix, removes itself, pushes an initial commit, creates the `crit:*` labels, and creates the project board with its six Status options, linked to the repository.

Alternative without the script: on GitHub, click "Use this template", then replace `PRJ` in the files yourself.

## Using it

1. Open a terminal in the project folder, run `claude` once, accept the trust dialog, and exit. `claude -p` never shows this dialog, and until the folder is trusted Claude Code ignores the allow rules in `.claude/settings.json` (ask and deny rules still apply), so agents can run almost nothing. See [Project allow rules and workspace trust](https://code.claude.com/docs/en/permissions#project-allow-rules-and-workspace-trust). On Windows, agents run the helper scripts from the Bash tool, which needs Git Bash: if Git is not installed in its default folder, set `CLAUDE_CODE_GIT_BASH_PATH` to its `bash.exe` (see [Environment variables](https://code.claude.com/docs/en/env-vars)).
2. On the project board, open Workflows and turn off "Item closed". This can only be done in the web UI.
3. **Bootstrap:** start the architect with `planning/kickoff/architect.md`, in bootstrap mode. Together you decide the stack and write `planning/ARCHITECTURE.md`; the architect opens one pull request with the skeleton (apps, `DEV_ENV.md`, first contracts) and drafts the first issues as `Proposed`. You review the skeleton and say OK in the session; the architect merges it. Then you move the first issues to `Todo`.
4. Start the orchestrator with the command in `planning/kickoff/orchestrator.md`. It classifies tasks, dispatches subagents in isolated worktrees, reviews, and merges. Humans intervene only in the cases listed in `AGENTS.md`.
5. **Changing the architecture later:** start the architect again, in change mode, and say what should change. It proposes options, updates `planning/ARCHITECTURE.md` in a pull request it merges after your OK, and writes the migration as `Proposed` issues.

## Key conventions

- Task status is the Status field of the GitHub project board. Only the orchestrator writes it.
- Contracts marked `accepted` change only through a human-approved `CONTRACT` task.
- One pull request per task, on a branch named `feature/PRJ-<issue>` or `fix/PRJ-<issue>`, where `<issue>` is the GitHub issue number.
- Acceptance criteria are not edited to make a task pass.
