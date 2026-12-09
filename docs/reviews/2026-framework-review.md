# Framework review: pending work and known problems

Record of the review rounds on the methodology, kept in the repo so the next session can pick them up. Status values: **fixed** (in the local working tree, not yet tested), **pending** (not done), **decision** (needs the owner).

## 1. Merge gate (`scripts/merge-gate.ps1`)

A review agent tested the previous version in a scratch repo. The problems it found, and what happened to each:

| # | Problem | Status |
|---|---|---|
| 1 | A merge head with code that was never reviewed passed the gate (no tree check). | fixed: the merge head must match `git merge-tree` of the approved commit and main. Not tested. |
| 2 | Anyone with comment access could write an APPROVED marker. | fixed: only comments by the gate's own account count. |
| 3 | The command wrapper returned output plus exit code, so every test run looked failed. | fixed: output goes to the host, only the exit code is returned. Not tested. |
| 4 | LIGHT tasks had no approval path, and the gate needed one. | fixed: `LIGHT_OK` marker, valid only for `crit:light`. |
| 5 | Test command read from the working tree, so a task could replace it. | fixed: read from `origin/main`. `planning/DEV_ENV.md` is in the path rule. |
| 6 | Git and gh errors were ignored; a failed `gh pr diff` skipped the path rule (failed open); PR code ran before the path rule. | fixed: path rule and LIGHT checks run before anything is executed, from `origin/main..origin/<branch>` diffs. Git failures stop the gate. |
| 7 | `worktree add -B` failed when the implementer still had the branch checked out. | fixed: `worktree add --detach`. |
| 8 | `pwsh` is not installed; the execution policy blocks scripts. | fixed in the header: `powershell -NoProfile -ExecutionPolicy Bypass`. Not run. |
| 9 | Rounds, freezes and state live only in the session. | partly fixed: codes 2 to 5 are posted as PR comments; the freeze issue is checked. Orphan detection defined in `AGENTS.md` (see section 2, item 4). |
| 10 | Several documents contradict each other (see section 3). | pending |
| 11 | Path rule list is closed and shorter than the wording in AGENTS.md. | partly fixed: added several config files. Still a closed list. |

**Tested on 2026-12-08:** see `docs/reviews/2026-12-gate-test.md` (27 cases, two bugs found and fixed). The paragraph below is the original test list.

Before that test, nothing here had run against a real pull request. The cases to test in a scratch repo: clean approval; behind main without conflicts; with conflicts; contracts changed on main; path rule; crit:light touching the API; a head that is already a merge when main moves again; a tree that does not match the approved commit; a marker written by another account.

**Fixed (not tested):** the orchestrator reads the PR head SHA once, the reviewer checks out exactly that SHA, and the marker carries it. `LIGHT_OK` is documented in `AGENTS.md`. The gate stops if its own push fails. Workers use a detached checkout of the claimed branch, because Claude Code starts each worktree on its own temporary branch. Agent worktrees live in `.claude/worktrees/` (git-ignored); the gate keeps its worktree in `%TEMP%` so its tests cannot pick up dependencies from the main checkout.

## 2. Framework decisions still open

1. ~~Who executes a `CONTRACT` task.~~ Decided: `critical-worker` writes the area file and the index (status `accepted`), the review is mandatory, and the gate stops at the path rule. The person updates the branch, runs the tests, merges, and writes the `decisions.md` entry. `draft` was removed. `global` names the Global rules. A pull request with `exit=4` is not re-gated.
2. ~~`decisions.md` is writable by agents and is not in the path rule.~~ Decided: `planning/coordination/**` is in the path rule (`AGENTS.md` and `scripts/merge-gate.ps1`). Approvals stay recorded in `decisions.md`, written by the person who approves. Impact notes moved to an `## Impact` section in the pull request body; dependent tasks read it from the PR that closed each `Depends on` issue.
3. The gate does not check that the OpenAPI tags match the area index. Proposed: rely on the reviewer for now.
4. ~~Orphan activity.~~ Decided: the newer of the last commit beyond `main` and the claim comment, which now carries a `claim v1` marker. 24 hours. No claim comment: wait one session, then `Blocked`.
5. ~~Claim errors.~~ Decided: on 422, check whether the branch exists. Yes: taken. No: stop and report.
6. ~~Board automations.~~ Decided: turn off "Item closed" (web UI only, listed in `README.md`); "Pull request merged" stays on but only moves PR items, which are not on the board. The orchestrator is the only writer of status. An issue closed without a merged PR that closes it becomes `Blocked`. Reconciliation rows are checked top to bottom.
7. ~~Budget per task.~~ Decided: at most three verdict markers per pull request, any cause; it replaces the "two rounds" rule. The reviewer runs at medium effort for STANDARD, high for CRITICAL.
8. One GitHub account runs everything, so authorship is not a control. Proposed later: a separate account or a limited token for agents.

## 2b. Autonomy (decided 2026-12-08)

The owner wants the least human intervention possible. Decided, after a security review:
- The path rule has two tiers. Tier 1 (rules of the game, the gate, `DEV_ENV.md`, `ARCHITECTURE.md`, non-npm manifests, anything that runs on the gate's machine) always goes to a person. Tier 2 (contracts, appending to `decisions.md`, test and build config, npm manifests and lockfiles) merges automatically for `crit:critical` tasks, with extra gate checks: approved dependency list read from `main`, no `scripts` changes, registry-only versions, append-only `decisions.md`, and an unchanged issue body for contracts (hash in the claim comment).
- The architect merges its own skeleton and architecture pull requests after the owner's explicit OK in the session, an `owner-ok` comment, and the permission prompt for `gh pr merge`.
- `CONTRACT` issues carry the contract text; moving them to `Todo` is the owner's approval.
- Only npm is automated for dependencies; other ecosystems stay tier 1 until the gate can read their manifests.
- Accepted risks: transitive npm dependencies are only checked for their source (the registry); one account writes everything, so the `owner-ok` comment and the claim author are a trace, not a proof; an issue body edited between `Todo` and the claim is not detected; the gate cannot verify the review effort; Windows PowerShell 5.1 may fail to parse a very large `package-lock.json`, which ends in exit 4 (safe side).

## 3. Known inconsistencies

Fixed: CI mentions (LIGHT merge row, failing main, `workflow` scope dropped), status location in `README.md`, branch names (`feature/PRJ-<issue>` everywhere), task IDs in the workers, co-author trailer (now the session's own), contract status values (`accepted` only), `apps/api/` in `apps/README.md`, the "planned" hook (now stated as not existing), `planning/DEV_ENV.md` in the path rule list of `AGENTS.md`, `Closes #<issue>` in every worker's pull request, and the gate treating `<placeholder>` commands in `DEV_ENV.md` as not defined.

Still open:
- The gate asks for a new review when contracts change on `main`, but not when `planning/ARCHITECTURE.md` changes. A pull request approved before an architecture change can still merge. Mitigated by the architect listing affected open work before its pull request.
- The `workflow` scope was dropped. If a person later adds `.github/workflows/` to `main`, the gate's push that updates a branch with `main` may be rejected (exit 1). Add the scope back if the project gets CI.
- `new-project.ps1` creates private repos, and branch protection may need a paid plan on private repos. Verify before relying on it.

## 4. Prompt for the next session

A reviewed prompt was checked against the repo. The corrected version is in the review that produced it; key points to keep: say that `CLAUDE.md`, `AGENTS.md` and `.claude/agents/` in this repo are the product being designed, not instructions for the session; list what is applied and what is only decided; list the known inconsistencies without fixing them unless the owner asks.

## 5. Repo state at the time of writing

- Published: commit `c63b20e` (version 0.2.0). No git tag exists yet.
- Local commits not pushed: everything after `c63b20e` (see `git log origin/main..main`).
- Git identity for this repo: the GitHub noreply address. Never a personal address.
