# CLAUDE.md

@AGENTS.md

## Project conventions

Complete this section when the project starts. Add a rule each time an agent makes the same mistake twice.

- Stack: _(two or three lines, kept up to date by the architect; details and reasons in `planning/ARCHITECTURE.md`)_
- Run tests: see the Tests section of `planning/DEV_ENV.md`
- OpenAPI regeneration command: see the OpenAPI section of `planning/DEV_ENV.md`
- Run the project locally: see `planning/DEV_ENV.md`
- Contracts for each task are named in its issue. Dispatch rules are in `AGENTS.md`.

## Code principles

Precedence: (1) contracts, security, and data integrity > (2) acceptance criteria, required tests, and error handling > (3) conventions in this file and existing patterns in the code > (4) the rules below.

1. Write the least code that meets the criteria. Reuse existing functions before adding new ones. Unrequested features or options go to a `Proposed` issue, not into the diff.
2. Do not add an abstraction (interface, base class, factory, wrapper) with a single use unless the task asks for it. Do not add a dependency unless the standard library or an existing dependency cannot do the job, and justify it in the pull request. Only dependencies listed under "Approved dependencies" in `planning/ARCHITECTURE.md` can be added by an agent.
3. Simplifying never removes validation, error handling, or tests. Removing any of them requires an acceptance criterion that says so.
4. Names state intent. If a comment explains what the code does, rename or restructure the code instead.
5. Comment only the *why*: non-obvious decisions, workarounds (with a link), and ordering or security constraints. Keep license headers. Do not delete existing comments unless your change makes them false.
6. No commented-out code, no TODO without an issue number, and no edits to lines unrelated to the task.

> Keep this file short. Rules that must always hold belong in a hook, not here.
