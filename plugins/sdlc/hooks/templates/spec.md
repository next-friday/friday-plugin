# spec.md

Path: `intent/<slug>/spec.md`.
The status line stays `Status: ready for product owner review.`.
The product owner accepts the file by merging its pull request, or rejects it by closing the pull request.
The hook blocks the write when `intent.md` in the same folder is not on the default branch.
Requirements state what the change must do, numbered `R1`, `R2`, and so on.
Design states the design.
Under How each constraint in the intent is met, map each constraint to the requirement or design choice that satisfies it (for example in a `Constraint | Met by` table).
Under Areas of concern, list each risk or policy conflict with its proposed mitigation and its named owner.
The hook blocks the write when Requirements, Design, or How each constraint in the intent is met has no answer.
When no brand, security, compliance, or UX skill exists, write `Skills applied: none.`
Otherwise write each skill with the commit of its `SKILL.md`, for example `Skills applied: secure-api-review (a1b2c3d).`
Use these lines in this order.

```markdown
# Spec: <name>
From: intent.md (<author>). Status: ready for product owner review.
Skills applied: none.

## Requirements

- R1. <behavior>

## Design

## How each constraint in the intent is met

| Constraint | Met by |
| --- | --- |
| <constraint from intent> | <requirement or design choice> |

## Open questions from the intent

## Areas of concern

- <concern>. Proposed mitigation: <mitigation>. Owner: <policy owner>.
```
