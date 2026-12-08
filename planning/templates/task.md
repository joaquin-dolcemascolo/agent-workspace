---
id: PRJ-XX-NNN
title: <short imperative title>
track: BE | FE | MOB | CONTRACT | INFRA | QA | DOCS
type: feature | bug | debt | decision | chore
status: todo            # todo | blocked | in-progress | in-review | done
priority: P0 | P1 | P2
criticality: CRITICAL | STANDARD | LIGHT   # set by the orchestrator, see AGENTS.md
estimate: S | M | L | XL
depends_on: []          # [PRJ-CONTRACT-001, ...]
blocks: []
owner: unassigned
claimed_at:             # timestamp of the claim; empty if not claimed
---

## Context
Why this task exists. Current state of the code (concrete file paths), what is mocked or broken.

## Goal
What must be true when the task is done.

## Scope
- Includes: …
- Excludes: …

## Acceptance criteria
Verifiable. Ticked `[x]` when met. The wording is never changed.
- [ ] …
- [ ] …

## Verification
How to check the feature end to end (command, steps, or flow in the app).

## Notes
Decisions made during implementation, pull request links, merge reference.
