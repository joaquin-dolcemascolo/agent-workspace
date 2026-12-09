# Design proposal: starting a new project with an architect

Status: **applied** (2026-12-08), with these changes from the text below: the architect has two modes (bootstrap and change) in `planning/kickoff/architect.md`; `planning/ARCHITECTURE.md` uses "Current decisions" (IDs A1…), "Pending" and "History"; first contracts follow option A limited to the areas the first issues need; Rule 2 in `AGENTS.md` now says agents never merge and people may (no special "exception"); agents propose changes with `ARCH` issues, which the orchestrator never dispatches. This file is kept as the record of the reasoning.

## Problem

The template assumes a project that already has a stack, apps, test commands, and contracts. Nothing helps to get there. Every early task (create the backend, create the web app) touches manifests, lockfiles, and build configuration, so the path rule sends all of them to a person anyway. The orchestrator adds cost and no value in that phase.

## Proposal: a bootstrap phase before the orchestrator

```
new-project.ps1 → architect session (dialog → research → decisions → skeleton → first issues) → orchestrator
```

The architect is the owner's main Claude Code session (default), because it needs a dialog. It never dispatches workers and never runs the gate.

### 1. Dialog

The architect asks questions until the minimum set below is decided. The questions are a short list inside its kickoff prompt, with no fixed versions and no preferred stack (default: no separate stack-profile files):

- Product: what it does, for whom, the main user flow, what is out of scope.
- Clients: web, mobile (PWA by default), admin, none.
- Data: what is stored, personal data, expected volume, offline needs.
- Users and access: roles, sign-in method.
- Operation: where it runs, budget, who maintains it.
- Constraints: languages or tools the owner knows, or wants to avoid.

### 2. Research

When an answer has more than one reasonable option, the architect researches it with web search and, for larger questions, general-purpose subagents told to only read. Each option comes with trade-offs and official sources. Default: no dedicated `researcher` agent file in the first version.

### 3. Decisions

`planning/ARCHITECTURE.md` lists each decision: the question, the options considered, the choice, and the reason. A decision not taken yet is written as "Pending: revisit when …". **(owner, D3)** Proposed: no status column; the owner's merge of the file is the acceptance, as with contracts. The file joins the path rule.

Minimum set before the skeleton:
- the apps, each in `apps/<app>/`; if there is an API, the backend is `apps/api/` (the gate and the contracts index expect `apps/api/openapi.json`);
- the stack of each app and the data store;
- the sign-in method;
- the test command, which must install dependencies itself, because the gate runs it in a fresh worktree;
- the OpenAPI command, if there is an API;
- how the end-to-end check is done (for example, a browser test tool);
- how parallel worktrees avoid port and database clashes ("Parallel work" in `planning/DEV_ENV.md`).

### 4. Skeleton

**(owner, D2)** Proposed: the architect session builds the skeleton on one branch and opens one pull request. The owner reviews it and merges it by hand, without the gate. This is the only pull request outside the gate, and `AGENTS.md` says so explicitly. It contains:

- one folder per app, with one passing test each;
- the test command and the OpenAPI command in `planning/DEV_ENV.md`, run once in a clean worktree before the pull request is opened;
- the stack line in `CLAUDE.md`, and `.gitignore` entries for the chosen stack;
- `planning/ARCHITECTURE.md`;
- the Global rules in `planning/contracts/README.md`.

**(owner, contracts)** Two options for the first contract areas (for a to-do app, `todos`):
- A: the skeleton writes them too; the owner's merge approves them, and the owner adds one entry in `planning/coordination/decisions.md`.
- B: the skeleton writes only the Global rules; each area becomes a `CONTRACT` issue in `Proposed` and goes through the normal flow.

### 5. First issues

The architect drafts the first issues from `planning/templates/task.md`, with `Contracts:` and `Depends on:` filled in. They are created as `Proposed`, without `crit:*` labels (only the orchestrator sets those). The owner moves them to `Todo`.

### Done criterion

The architect stops when: the minimum set is decided, the skeleton is merged, the tests pass on `main`, and the first issues exist as `Proposed`. Then the owner starts the orchestrator.

## Files this would add or change

- `planning/kickoff/architect.md`: launch command (model and effort) and prompt: questions, research, decisions, skeleton, first issues, done criterion.
- `planning/ARCHITECTURE.md`: template.
- `AGENTS.md`: the bootstrap exception to "nothing reaches `main` except through the gate", and `planning/ARCHITECTURE.md` in the path rule (also in `scripts/merge-gate.ps1`).
- `README.md` "Using it": the bootstrap phase replaces steps 1 and 2.
- `scripts/new-project.ps1` (default, D6): create the `crit:*` labels and the project board. Unverified: whether `gh` can add the extra Status options (`Proposed`, `In review`, `Blocked`); if not, a manual step in `README.md`, next to turning off "Item closed". No `Freeze` issue is created: an open `Freeze` issue stops every merge.

## Decisions

| | Decision | Default |
|---|---|---|
| D1 | Architect = owner's main session | yes |
| D2 | **(owner)** Skeleton = one pull request merged by hand, outside the gate | recommended |
| D3 | **(owner)** `ARCHITECTURE.md` without status column; the merge is the acceptance | recommended |
| Contracts | **(owner)** First areas in the skeleton (A) or as `CONTRACT` issues (B) | B is safer, A is faster |
| D4 | No dedicated researcher agent in the first version | yes |
| D5 | Stack questions inside the architect prompt | yes |
| D6 | `new-project.ps1` creates labels and the board | yes |
