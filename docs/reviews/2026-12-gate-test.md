# Merge gate test (2026-12-08)

First run of `scripts/merge-gate.ps1` against real pull requests, in the private repo `merge-gate-test` created with `scripts/new-project.ps1`. Windows PowerShell 5.1, gh 2.100, Node 24. The gate was run exactly as documented: copied from `origin/main` and launched with `powershell -NoProfile -ExecutionPolicy Bypass -File`. The orchestrator's part (verdict markers, claim comments) was done by hand.

Setup on `main`: test command `node --test` with one passing test, `dayjs` as the only approved dependency, a `todos` contract area, the `crit:*` labels.

## Results

| # | Case | Expected | Got |
|---|---|---|---|
| 1 | Clean approval, STANDARD | 0 merged | 0 |
| 2 | No verdict | 3 | 3 |
| 3 | Commit pushed after the approval | 3 | 3 |
| 4 | Branch behind `main`, no conflicts | 0 merged | **1** (bug A), then 0 after the fix |
| 4b | Branch already holding gate merges, `main` moves again | 0 merged | 0 (after fix B) |
| 5 | Branch behind `main` with conflicts | 2 | 2 |
| 6 | Contract changed on `main` after the verdict | 3, updated head pushed | 3, pushed |
| 6b | Same old verdict on the pushed merge head | 3 | 3 |
| 6c | New verdict on the merge head | 0 merged | 0 |
| T | Merge commit on the branch that adds unreviewed code | 3 | 3 |
| 7 | Failing tests | 2 | 2 |
| 8 | Tier 1 path (`AGENTS.md`) | 4 | 4 |
| 9 | Tier 2 path (test config) in a STANDARD task | 5 | 5 |
| 10 | LIGHT task deletes a test | 5 | 5 |
| 11 | Approved dependency (`dayjs`) | 0 merged | 0 |
| 12 | Dependency not approved | 4 | 4 |
| 13 | `scripts` in `package.json` changed | 4 | 4 |
| 14 | Approved name, installed from git | 4 | 4 |
| 14b | `package-lock.json` without `package.json` | 4 | 4 |
| 14c | Lockfile resolves outside the npm registry | 4 | 4 |
| 15a | Entry appended to `decisions.md` | 0 merged | 0 |
| 15b | Existing entry in `decisions.md` edited | 4 | 4 |
| 16a | `[CONTRACT]` task, body unchanged (with accented text) | 0 merged | 0 |
| 16b | `[CONTRACT]` task, body edited after the claim | 4 | 4 |
| 16c | Contract change from an issue that is not `[CONTRACT]` | 4 | 4 |
| 17 | Open `Freeze` issue | 1 | 1 |
| 17b | `Freeze` closed | 0 merged | 0 |

All commits on the test repo use the noreply address, including the gate's merges.

## Bugs found and fixed

- **A. Merge right after the gate's push failed.** GitHub needs a few seconds to recompute mergeability after a push; `gh pr merge` failed with "not mergeable". The gate now waits (up to about 60 s) until the pull request shows the pushed head and `MERGEABLE`, and stops with exit 2 if GitHub reports conflicts.
- **B. Only one level of gate merge was accepted.** A branch the gate had already updated could not be updated again without a new review. The gate now accepts any chain of clean merges after the approved commit (each with two parents and exactly the tree git produces), and still rejects a merge that adds code (case T).
- Found while preparing the test: `scripts/new-project.ps1` committed with the machine's global git identity and wrote files with a BOM. Fixed (`dcb9bd8`).

## Not tested

- A verdict marker written by another account (one account only).
- The OpenAPI check (no API in the test repo).
- The orchestrator and the architect themselves: this test drove the gate by hand.
