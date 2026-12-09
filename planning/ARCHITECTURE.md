# Architecture

The technology and structure decisions of this project. The architect writes this file (see `planning/kickoff/architect.md`); the owner's merge accepts it. Agents read it and never edit it. If a task contradicts it, stop and report.

Nothing is deleted: a replaced decision moves to History.

## Current decisions

One entry per decision. IDs are never reused.

### A1. _(topic, for example "Backend stack")_
- **Decision:** _(what was chosen)_
- **Why:** _(the main reasons)_
- **Discarded:** _(other options, one line each, with the reason)_
- **Revisit when:** _(a concrete trigger, or "no trigger")_

## Approved dependencies

Libraries agents may add without asking, one exact package name per line. The merge gate reads this list from `main`; any other dependency goes to a person. Changing this list is an architecture change.

- _(none yet)_

## Pending

Questions not decided yet, and what each one blocks.

- _(none)_

## History

Replaced decisions, newest first.

- _(none)_
<!-- Format: A<n>. <topic>: <old decision>. Replaced on <date> by A<m> in PR #<number>. Reason: <why>. -->
