# Agent protocol

Goal: agents work in parallel, leave a trace that the next session can resume from, and merge automatically only when checks pass. Humans intervene only where this file says so.

Branching is trunk-based: `main` is the only long-lived branch. Versions are marked with tags.

## Roles

| Role | Does | Runs as |
|---|---|---|
| Architect | Decides the stack with the owner, keeps `planning/ARCHITECTURE.md`, builds the bootstrap skeleton, writes migration issues. Merges only its own pull requests, after the owner's explicit OK in the session. Never dispatches workers. | Owner's session: `claude --model claude-opus-5-5 --effort high` (see `planning/kickoff/architect.md`) |
| Orchestrator | Reconciles state, claims tasks, classifies criticality, dispatches, publishes verdicts, merges. **Never writes product code.** | Main session: `claude --model claude-opus-5-5 --effort medium` |
| `critical-worker` | Contracts, auth, state machines, migrations, security, build and test config, P0 tasks that block others | Subagent |
| `standard-worker` | P0/P1 features and normal chores | Subagent |
| `light-worker` | P2 work, docs, renames, bounded cleanup, non-security config | Subagent |
| `task-reviewer` | Reviews a pull request and returns a verdict as text. Does not publish, does not merge. | Subagent: effort high for CRITICAL, medium for STANDARD |

## State

- Each task is a GitHub issue. The issue body holds context, scope, acceptance criteria, and `Depends on: #N`.
- Status is the **Status** field of the project board: `Proposed`, `Todo`, `In progress`, `In review`, `Blocked`, `Done`.
- The orchestrator resolves field and option IDs by name at session start (`gh project field-list`). The orchestrator is the only writer of status. Of the project's two default automations, "Item closed" is turned off when the project is created (web UI only): otherwise a task a person discards becomes `Done` and unblocks the tasks that depend on it. "Pull request merged" can stay on: it only moves pull request items, and pull requests are not added to the board.
- Criticality is a label on the issue: `crit:light`, `crit:standard`, `crit:critical`.
- Git and GitHub hold the facts. Status is reconciled from the facts at session start.

### Reconciliation (session start)

| Fact | Status |
|---|---|
| PR merged | `Done` (close the issue if still open) |
| PR open, valid verdict for its head | `In review` (ready for the gate) |
| PR open, no valid verdict | `In review` |
| PR closed without merge | `Blocked`, with a comment |
| Issue closed, and no merged PR closes it (only task issues; not a `Freeze` issue) | `Blocked`, with a comment (the task was discarded) |
| Branch exists, no PR, last activity within 24 h | `In progress` |
| Branch exists, no PR, last activity older than 24 h | Orphan (see Orphans) |
| No branch | `Todo` |

Rows are checked top to bottom; the first match wins. Reconciliation never changes `Proposed`, `Blocked`, or `Done`. Once `Done`, a task stays `Done`. The only backward move is releasing an orphan (see Orphans).

## Criticality

Answer these four questions in order. The first **yes** makes the task CRITICAL.

1. Does it change a contract, a shared DTO, an endpoint shape, or state/role names?
2. Does it touch authentication, authorization, security configuration (CORS, CSRF, secrets), personal data, CI, build and test configuration, or a dependency (`package.json`, lockfiles)?
3. Does it touch a state machine, migrations, or existing data (changing or deleting records that already exist; only adding new records does not count)?
4. Is it P0, and does another task consume its output through a contract or data?

If all answers are **no**: STANDARD for P0/P1 work, LIGHT for P2 work, docs, renames, dead-code removal, and non-security config. If in doubt, go up one level.

**Path rule (overrides everything).** The full lists are in `scripts/merge-gate.ps1`.

- **Tier 1, always a person (gate exit 4):** the rules of the game and anything that runs on the gate's machine. `AGENTS.md`, `CLAUDE.md`, `.claude/**`, `planning/kickoff/**`, `scripts/**`, `.github/**`, `planning/DEV_ENV.md`, `planning/ARCHITECTURE.md`, `planning/coordination/**` (except appending to `decisions.md`), `.npmrc`, `.gitattributes`, `Makefile`, `Dockerfile*`, `docker-compose*`, package-manager configuration (`.yarnrc*`, `.pnpmfile.cjs`, `bunfig.toml`, `pnpm-workspace.yaml`), every lockfile except `package-lock.json`, and every manifest that is not `package.json` (`pom.xml`, `requirements*.txt`, `pyproject.toml`, `go.mod`, `Cargo.toml`, `*.csproj`, and similar).
- **Tier 2, automatic only for a `crit:critical` task (otherwise exit 5):** `planning/contracts/**` (only from a `[CONTRACT]` issue whose body has not changed since the claim), appending entries to `planning/coordination/decisions.md`, test and build configuration (`*.config.*`, `tsconfig*.json`, `pytest.ini`, `conftest.py`, and similar), and npm `package.json` and `package-lock.json`. For npm, every added or changed direct dependency must be listed under "Approved dependencies" in `planning/ARCHITECTURE.md` on `main` and come from the registry; `package-lock.json` must change together with its own `package.json` and resolve only to the npm registry; a change to `scripts`, `overrides`, `resolutions`, `workspaces`, `packageManager`, or bundled dependencies goes to a person. The gate cannot check the review effort: the high-effort review of tier 2 relies on the orchestrator's instructions. Transitive dependencies are only checked for their source: an accepted risk.

**Reclassification:** an implementer that finds a **yes** while working stops and reports it. The orchestrator reclassifies the task.

| Criticality | Implementer | Review | Merge |
|---|---|---|---|
| CRITICAL | `critical-worker` | Mandatory, high effort | Gate, unless tier 1 applies or a tier 2 check fails |
| STANDARD | `standard-worker` | Mandatory, medium effort | Gate, unless tier 1 or tier 2 applies |
| LIGHT | `light-worker` | None (`LIGHT_OK` marker) | Gate, unless tier 1 or tier 2 applies |

## Claim

After picking a task, the orchestrator claims it with the helper script (add `-Fix` for a fix task):

```
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/claim.ps1 -Issue <issue> -Session <session id>
```

The script creates the branch `feature/PRJ-<issue>` (or `fix/PRJ-<issue>`) from `main` through the API. Creating a ref is atomic, so this works even with more than one session. Then it comments on the issue with `<!-- claim v1 branch=<branch> body-sha256=<hash> -->` and the session ID (the hash of the issue body lets the gate tell if the approved text changed later), and sets the status to `In progress`.

- Exit 0: claimed. Exit 10: the branch already exists, the task is taken: skip it. Exit 1: any other error: stop and report it. The code is in the script's last line (see Helper scripts).

## Helper scripts and permissions

Board status, verdicts, claims, tests, and the gate go through scripts in `scripts/`, run as `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/<name>.ps1 ...`: `claim.ps1`, `set-status.ps1 -Issue <n> -Status "<name>"`, `post-verdict.ps1 -Pr <n> -Sha <sha> -Result <result>`, `run-tests.ps1`, and `gate.ps1 -Pr <n> -Issue <n>`. Use them instead of writing the same steps by hand.

Run them from the Bash tool: in our tests, Claude Code's PowerShell tool refused to start a nested `powershell`. Each script prints `<name>: exit=<code>` as its last line: read the result from there. No `exit=` line means exit 1 (for example, a wrong parameter). If the output is too long to show, the last line is in the file the Bash tool saves.

**One command per tool call, for every agent.** Do not chain with `&&`, `;` or `|`, and do not use shell variables, environment-variable prefixes (`VAR=x cmd`, `$env:VAR = ...`), `git -C`, `git -c` or `$(...)`. Claude Code checks each part of a compound command, and a part outside the allow list turns the whole call into a permission prompt, which a non-interactive run refuses. It also does not match a `git` command with global options such as `-C` against the allow list, and it matches an allow rule past only a few known-safe variables. Subagents never use `cd`: they start in their worktree, and `cd` does not carry over to the next call. In a main session, change folder with `cd <dir>` alone in its own call; never combine `cd` with `git`. Write multi-line text (pull request bodies, commit messages, notes) with the Write tool under `.agent-tmp/`, and pass the file (`gh pr create --body-file`, `gh pr edit --body-file`, `git commit -F`). The `&&` that joins the lines of the test command in `planning/DEV_ENV.md` is not affected: the scripts run it, not the agent.

`.claude/settings.json` allows these scripts, the `git` and `gh` subcommands agents need, and file edits. It asks before `gh api`, `gh pr merge`, and edits to `scripts/` or `.claude/`, and denies the usual forms of pushing to `main` or force-pushing, changing a pull request's base, and the git options that run a program on the other end (`--upload-pack`, `--receive-pack`, `--exec`, also abbreviated). In a non-interactive run (`claude -p`) an ask is denied. These rules are a brake, not a security boundary: one account runs everything (for example, any agent can change `crit:*` labels with `gh issue edit`, and the gate trusts them). The architect adds the stack's commands (for example `node`, `npm`) to the allow list in the skeleton.

## Dispatch

Dispatch the implementer for the criticality, with `isolation: "worktree"`, and pass the issue body. Contracts rules:
- Each issue has a `Contracts:` line: area names from `planning/contracts/README.md`, or `none`. Do not dispatch if it is missing, or if it names an area that is not `accepted` in the index. A `CONTRACT` task may name the area it creates, or `global` for the Global rules of the index.
- Prompts to the implementer and the reviewer carry the area names, not file contents. Both read the index and those files from their worktree.
- A change to `apps/api/openapi.json` touches the areas named by its operations' tags. If the diff changes the API, `none` is invalid.
- Implementer: if the change needs an undeclared area, a new area, or two rules contradict each other, stop and report. Never create or edit files in `planning/contracts/`, except in a `CONTRACT` task.
- Reviewer: if the diff touches an undeclared area, return `CHANGES REQUESTED` with `undeclared area: <name>`.
- If the acceptance criteria need an undeclared area, the orchestrator sets the task `Blocked`.

The implementer works on the claimed branch without creating a local branch for it (`git checkout --detach origin/<branch>`, `git push origin HEAD:<branch>`), makes the change, opens a pull request against `main` that contains `Closes #<issue>` (and closes no other issue), and reports. If the orchestrator gives a pull request number (a fix round), the implementer pushes to that branch and opens no new pull request; it fixes the body with `gh pr edit` if needed, and resolves conflicts by merging `origin/main`, never by rebasing. It does not change status or labels, and it does not merge.

Agents write scratch files (such as verdict notes) under `.agent-tmp/`, which is git-ignored. Claude Code creates agent worktrees under `.claude/worktrees/`, which is git-ignored. Test runners must exclude that folder (see `planning/DEV_ENV.md`). The merge gate uses its own temporary worktree outside the repository.

### CONTRACT tasks

A `CONTRACT` task creates or changes a file in `planning/contracts/`. It is always `crit:critical`, and `critical-worker` does it.

- The issue body carries the contract text itself: states, fields, rules, errors. The owner approves that text by moving the issue from `Proposed` to `Todo`.
- The worker writes that text into the area file and the index, with status `accepted`, and appends one entry to `planning/coordination/decisions.md` (date, issue, decision, "approved by the owner in #<issue>"). It needs no tests and no end-to-end check.
- The reviewer checks that the files say what the issue body says, nothing more.
- The gate merges it like any tier 2 change, and refuses if the issue body changed after the claim. An edit between the owner's move to `Todo` and the claim is not detected: claim `CONTRACT` tasks soon after they reach `Todo`. To reject a change after the fact, the owner opens a new `CONTRACT` issue.

## Review

When the implementer returns, the orchestrator reads the pull request head once: `gh pr view <n> --json headRefOid`. That SHA is the one checked, reviewed, and written in the marker. Never use a head read later.

Before the review, the orchestrator checks the diff of that SHA. If a LIGHT task deletes a test file or removes an assertion, or if its diff touches `apps/api/openapi.json`, it is reclassified to STANDARD and goes through review. A LIGHT task that passes this check gets no review: the orchestrator writes the marker with `result=LIGHT_OK` and that SHA.

For CRITICAL and STANDARD:

1. The orchestrator dispatches `task-reviewer` with `isolation: "worktree"`, passing the issue body, the area names, the pull request number, and the SHA. For a STANDARD task it sets `effort: "medium"` on the dispatch; a CRITICAL task keeps the reviewer's default (high).
2. The reviewer returns `APPROVED` or `CHANGES REQUESTED` and the list of issues as `file:line`. If it could not check out the SHA, it returns no verdict: dispatch it once more, and if it fails again, set the task `Blocked`.
3. The orchestrator publishes the verdict with `scripts/post-verdict.ps1` (the reviewer's list goes in `-NotesFile`, written to `.agent-tmp/verdict-<pr>.md` in the orchestrator's checkout; the script deletes it after a successful post). The comment starts with this marker:

   `<!-- verdict v1 sha=<40-hex> result=APPROVED|CHANGES_REQUESTED|LIGHT_OK -->`

   Only the orchestrator writes this marker. The gate accepts `LIGHT_OK` only for `crit:light` tasks, and `APPROVED` only for the others.
4. On `CHANGES REQUESTED`, dispatch a **new** implementer for the task's current criticality, with `isolation: "worktree"`, passing the issue body, the pull request number, and the reviewer's list. Never resume an earlier subagent (for example with SendMessage): Claude Code may already have removed its worktree, and in our tests a resumed worker ran in the main checkout. Then this section starts again on the new head.

**Review budget:** at most three verdict markers per pull request, counting `APPROVED`, `CHANGES_REQUESTED`, and `LIGHT_OK` written by the orchestrator's account. Every new verdict counts, whatever the cause: changes requested, a gate failure, or a contract change on `main`. When a fourth verdict would be needed, the task becomes `Blocked` with a comment.

## Merge gate

`scripts/merge-gate.ps1` is the only path to a merge. The orchestrator runs it through `scripts/gate.ps1 -Pr <n> -Issue <n>`, which refuses to start if the launcher differs from `origin/main`, and runs the gate copied from `origin/main`, never from a working tree. After the merge, the gate deletes the branch.

1. Find the latest verdict marker on the pull request. It must be `APPROVED`, or `LIGHT_OK` for a `crit:light` task.
2. Before running any code from the pull request, check the diff against `origin/main`:
   - If tier 1 applies, or a tier 2 check fails, stop (exit 4) and leave the pull request for a human; the task stays `In review`. If tier 2 applies to a task that is not `crit:critical`, stop (exit 5) and reclassify it. Do not run the gate again on a pull request whose latest gate comment is `exit=4`: list it in the report. The human merges it or closes it.
   - If a `crit:light` task touches `apps/api/openapi.json` or deletes tests, stop (exit 5) and reclassify it.
3. Accept the verdict if its SHA is the current head, or if every commit after it that is not on `main` is a clean merge (two parents, and exactly the tree git produces from them). This covers branches the gate already updated with `main` once or more.
4. If the branch is behind `main` with conflicts, the task goes back to the implementer (a new one, as in Review step 4, passing the gate's comment instead of a reviewer's list). No merge. The new head needs a new verdict (see Review budget).
5. If the branch is behind `main` without conflicts, update it with `main`. Then, on the new head, the gate runs these checks itself. There is no CI to wait for.
   - (a) If `planning/contracts/` changed on `origin/main` after the verdict's SHA (`git log <verdict-sha>..origin/main -- planning/contracts/` is not empty), push the updated head if the update made one, and stop. The new head needs a new review: follow the Review section again automatically, reading the head SHA after the gate's push. The next run passes this check, because the approved head will include the new contracts.
   - (b) Run the test suite with the command in `planning/DEV_ENV.md`. If it fails, stop.
   - (c) Regenerate the OpenAPI file with the command in the OpenAPI section of `planning/DEV_ENV.md` (skipped if that section still holds only the placeholder). If `git diff --exit-code -- apps/api/openapi.json` shows changes, stop: the committed file was stale.
   - A failure in (b) or (c) sends the task back to the implementer (a new one, as in Review step 4, passing the gate's comment). The new head needs a new verdict (see Review budget).
6. Check again that the pull request targets `main` and closes exactly the task's issue, then merge with `gh pr merge --squash --match-head-commit <head>`. One merge at a time.

## After merge

- Set the status to `Done` (`scripts/set-status.ps1`). GitHub closes the issue through the `Closes #N` reference; nobody closes it by hand.
- If `planning/DEV_ENV.md` defines a smoke URL, check the production `/version` endpoint until it reports the merged SHA, then run the smoke test.
- If the smoke test fails: freeze merges by opening an issue titled `Freeze` (the gate refuses to merge while one is open; a person closes it to unfreeze), create a CRITICAL `fix/` task with the failure output, and notify the human. **There is no automatic revert.**

## Failing main

If the tests fail on `main` (Session start, step 3), the orchestrator dispatches nothing new. It creates a CRITICAL `fix/` task with the test output, with secrets and local paths removed. That fix goes through the normal review. If the fix fails twice, a human decides.

## Migrations

Migrations are always CRITICAL. They move forward only, in two steps (expand, then contract). They are never reverted automatically. Previews use their own database, never production's.

## Orphans

**Last activity** is the newer of two dates: the last commit on the branch beyond `main`, and the claim comment (the orchestrator's comment with the `claim v1` marker). The claim date comes from GitHub; commit dates come from the client and may be slightly off.

A task is orphaned when its branch exists, there is no pull request, and its last activity is older than 24 hours.

- If the issue has no claim comment, another session may be claiming it right now. Comment `<!-- orphan-seen v1 branch=<branch> -->` and do nothing else. At a later session start, if that comment is older than 24 hours and there is still no claim comment, set `Blocked` with a comment.
- If the branch has no commits beyond `main`: delete the branch and set the status to `Todo`.
- If the branch has commits: set `Blocked` with a comment. A human decides, because the work may be valuable.

## Session start

1. Check `gh auth status`: the expected account, and the scopes `repo` and `project`. If anything differs, stop.
2. Read `CLAUDE.md`, `planning/README.md`, `planning/ARCHITECTURE.md`, `planning/contracts/`, and `planning/DEV_ENV.md`.
3. Run the tests on `main`. If the Tests section of `planning/DEV_ENV.md` still holds the placeholder, stop and tell the owner to run the architect in bootstrap mode. If the tests fail, follow "Failing main" and dispatch nothing else.
4. Resolve the project's field and option IDs by name.
5. Reconcile the board from the facts (table above).
6. Release or block orphans.
7. Pick tasks: status `Todo`, every `Depends on` issue is `Done`, no `feature/PRJ-<issue>` or `fix/PRJ-<issue>` branch on `origin` (after `git fetch --prune`), no `Proposed` tasks, and no `ARCH` tasks.

## Proposed tasks

Agents may create issues, but they always add them to the board with Status `Proposed` (an issue with an empty Status would be reconciled to `Todo`). The orchestrator never takes a `Proposed` task. A human moves it to `Todo`.

## Unblocking a task

Reconciliation never changes `Blocked`. To send a blocked task back to work, a person moves it to `Todo`, reopens the issue if it was closed, and then either deletes its branch (`git push origin --delete <branch>`: the next claim starts from `main`) or, to keep the work on it, opens a pull request from that branch (the next session reviews it). Otherwise the leftover branch makes the task look taken.

## Architecture

`planning/ARCHITECTURE.md` holds the technology and structure decisions. Only the architect proposes changes to it, in a pull request (`planning/kickoff/architect.md`), in a session the owner runs; the owner's merge accepts it. Workers and the reviewer read it and never edit it: if a task contradicts it, stop and report.

An agent that finds an architecture problem creates an issue with track `ARCH`, as `Proposed`. The orchestrator never dispatches an `ARCH` issue, even in `Todo`: the owner handles it in an architect session, which turns it into a decision and migration issues.

## Rules

1. Only the orchestrator writes status, labels, verdict markers, and merges. One exception: any agent that creates an issue adds it to the board with Status `Proposed`, never empty.
2. Agents never push to `main`; workers push only to their own branch. Code reaches `main` only through the merge gate, through a tier 1 pull request a person merges, or through the architect: in the owner's session, for its own skeleton or architecture pull request, after the owner's explicit OK there, and after an `owner-ok` comment (see `planning/kickoff/architect.md`). No hook enforces this yet: it relies on the agents' instructions.
3. Accepted contracts change only through a `CONTRACT` task (see "CONTRACT tasks"), recorded in `planning/coordination/decisions.md`. The only other way in is the bootstrap skeleton.
4. Acceptance criteria are never edited to make a task pass. If one is wrong, say so in the pull request.
5. Scope creep becomes a new issue, created as `Proposed`. The current task is not expanded.
6. A feature is done only after an end-to-end check, not only a unit test. An automated end-to-end test that runs the real entry point of the app counts; the reviewer checks that it exists and passes. `CONTRACT` tasks are exempt.
7. Humans intervene only for: `Blocked` tasks, tier 1 pull requests (and tier 2 ones the gate sends back to a person), approving `Proposed` tasks (including the text of `CONTRACT` tasks), `ARCH` issues and architect sessions, and a fix that fails twice.

## If you are a subagent

- Work only on the task you were given. Do not claim tasks, do not change status or labels, do not push to `main`.
- If a criticality question answers **yes**, stop and report it.
- Your report includes: what changed, the tests you ran and their result, the pull request link, and anything another task must know.
- Pull request descriptions end with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- Commit messages end with the co-author trailer that your session's system notice gives. Do not copy a trailer from another model.
