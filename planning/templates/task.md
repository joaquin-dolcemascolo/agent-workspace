<!--
Issue template. Create each task as a GitHub issue with this body.
Status lives in the project board's Status field. Criticality lives in a crit:* label.
Remove this comment block when you copy the template.
-->

**Track:** BE | FE | MOB | CONTRACT | ARCH | INFRA | QA | DOCS
**Type:** feature | bug | debt | decision | chore
**Priority:** P0 | P1 | P2
**Estimate:** S | M | L | XL
**Depends on:** #<issue>, #<issue>  (or "none")
**Contracts:** <area>, <area>  (area names from planning/contracts/README.md, or "none")
**Architecture:** A<n> (PR #<number>)  (only for tasks that carry out an architecture decision; otherwise remove the line)

## Context
Why this task exists. Current state of the code (concrete file paths), what is mocked or broken.

## Goal
What must be true when the task is done.

## Scope
- Includes: …
- Excludes: …

## Acceptance criteria
Verifiable. Ticked `[x]` on the branch when met. The wording is never changed.
- [ ] …
- [ ] …

## Verification
How to check the feature end to end (command, steps, or flow in the app).
