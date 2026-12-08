# Agent protocol

Goal: several agents work in parallel without overlapping, leave enough trace for the next session to resume with no prior context, and merge autonomously when checks pass.

## Roles

| Role | Does | Runs as |
|---|---|---|
| Orchestrator | Reads `planning/`, claims tasks, classifies criticality, dispatches, reviews results, merges. **Never writes product code.** | Main Claude Code session, started with the command in `planning/kickoff/orchestrator.md` |
| `critical-worker` | Contracts, authentication, authorization, state machines, migrations, security, P0 tasks that block others | Subagent |
| `standard-worker` | P0/P1 features and normal chores | Subagent |
| `light-worker` | P2 tasks, docs, renames, bounded cleanup, non-security configuration | Subagent |
| `task-reviewer` | Audits a pull request against acceptance criteria and contracts. Does not implement. | Subagent |

## Criticality

Answer these in order. The first **yes** makes the task CRITICAL.

1. Does it change a contract, a shared DTO, an endpoint shape, or state/role names?
2. Does it touch authentication, authorization, security configuration (CORS, CSRF, secrets, CI), or personal data?
3. Does it touch a state machine, migrations, or existing data?
4. Is it P0, and does another task consume its output through a contract or data?

If all answers are **no**: STANDARD for P0/P1 features and chores; LIGHT for P2 tasks, docs, renames, dead-code removal, and non-security configuration.

If in doubt, go up one level.

**Reclassification:** an implementer that finds a **yes** while working stops and reports it. The orchestrator reclassifies the task and dispatches the right level.

| Criticality | Implementer | Review | Merge |
|---|---|---|---|
| CRITICAL | `critical-worker` | `task-reviewer`, mandatory | Automatic when review approves and tests pass |
| STANDARD | `standard-worker` | `task-reviewer`, mandatory | Automatic when review approves and tests pass |
| LIGHT | `light-worker` | None | Automatic when tests pass |

## Task lifecycle

1. **Pick.** Status `todo`, no owner, and every `depends_on` is `done`. A task with unmet dependencies is skipped and stays `todo`.
2. **Claim** (orchestrator only). Pull `main`. Set `status: in-progress`, `owner: orchestrator-<session>`, and `claimed_at: <timestamp>`. Commit and push to `main`. If the push is rejected, another session claimed the task: pull and pick another.
3. **Dispatch.** Start the implementer in an isolated worktree on branch `feat/PRJ-<ID>-<slug>`. Pass the task file path and the relevant sections of `CONTRACTS.md`, pasted in full.
4. **Implement.** The implementer writes the code and tests, ticks its acceptance criteria on its own branch, and opens a pull request that references the task ID. It does **not** change `status:` and does **not** push to `main`.
5. **Review** (CRITICAL and STANDARD). The reviewer works in its own worktree on the pull request branch and returns `APPROVED` or `CHANGES REQUESTED`, with `file:line` references.
   - On `CHANGES REQUESTED`, the orchestrator dispatches the same implementer on the same branch. **Maximum two rounds.**
   - If the task is still not approved after two rounds, the orchestrator sets `status: blocked` and records the reason in `coordination/blockers.md`. A human decides next.
6. **Merge** (orchestrator). Merge when the review is `APPROVED` (or the task is LIGHT) and the test suite passes on the pull request branch. Record the merge in the task file's `Notes`.
7. **Done.** At the start of the next session, the orchestrator sets `status: done` on every task whose pull request is merged, appends a line to `metrics/tasks.csv`, and commits to `main`.

## Orphan claims

A claim is orphaned when its session died and nothing has moved since.

- **Activity** = the last commit on `feat/PRJ-<ID>-*`, or `claimed_at` if there is no branch.
- **Threshold:** 24 hours without activity.
- **No branch:** the orchestrator releases the claim itself (`status: todo`, `owner: unassigned`, `claimed_at` cleared) and notes why in the task. Nothing is lost.
- **With a branch:** the orchestrator sets `status: blocked` and records it in `blockers.md`. A human decides, because the branch may still be in use.

## Session start

1. Read `CLAUDE.md`, `planning/BACKLOG.md`, and `planning/coordination/*.md`.
2. Read `git log` for recent activity.
3. Run the test suite on `main`. If it fails, stop and record a blocker: do not dispatch on a broken base.
4. Mark merged tasks as `done` (step 7 above).
5. Release or block orphan claims (see above).
6. Pick and dispatch tasks.

## Rules

1. Only the orchestrator writes `status:` and claims, and only on `main`. There is one orchestrator per project.
2. Implementers and reviewers work only on the task they were given.
3. **Contracts:** contracts marked `PENDING` can be completed during setup. Contracts marked `ACCEPTED` change only through a `PRJ-CONTRACT-<NNN>` task, approved by a human, with an entry in `coordination/decisions.md`.
4. **Criteria and tests** are not edited to make a task pass. If a criterion is wrong, report it in the pull request.
5. **Scope creep:** new work becomes a new task file and a `BACKLOG.md` entry. The current task is not expanded.
6. **Verification:** a feature is done only after an end-to-end check (a test that exercises the real flow, or real use). A unit test alone is not enough when the feature crosses layers.
7. **Human intervention** only for: `blocked` tasks, contract changes, and a reclassification the orchestrator cannot resolve.

## If you are a subagent (implementer or reviewer)

- Work only on the task you were given. Do not claim tasks, do not change `status:` on `main`, and do not push to `main`.
- If a criticality question has a **yes** answer, stop and report it. Do not continue at your level.
- Your report must include: what changed, tests run and their result, the pull request link, and any impact on other tasks.
- Pull request descriptions end with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- Commit messages end with `Co-Authored-By: Claude <noreply@anthropic.com>`.
