# Development environment

How to run the project locally, with sample data, and how to reset it.

## Setup

_(commands to install dependencies and start each application)_

## Tests

The single command that runs the whole test suite. It must exit non-zero on failure. The merge gate runs it, and no merge is possible without it. The test runner must ignore `.claude/worktrees/`, where agent worktrees live; otherwise it also runs their copies of the tests.

```
<test command>
```

## OpenAPI

The command that regenerates `apps/api/openapi.json` deterministically (sorted keys, no network, no database). The merge gate runs it and fails if the committed file differs. Leave the placeholder only if the project has no API: the gate then skips this check.

```
<openapi command>
```

## Smoke test

_(production or preview URL to check after each deploy, and the `/version` endpoint that returns the deployed commit SHA. Leave empty if the project has no deploy.)_

## Sample data

_(users, example records, how to load them. Never real personal data.)_

## Reset to a clean state

_(command that returns the project to its initial state)_

## Parallel work

_(how ports and databases are isolated per worktree, or a note that the environment must not run in parallel)_