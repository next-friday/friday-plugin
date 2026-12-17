# REVIEW.md

Path: `REVIEW.md` at the repo root.
The tech lead owns this file.
Use these lines in this order.

```markdown
# Review instructions

## Passes

Run three passes and tag each finding with its pass.
- Bugs: logic errors, broken edge cases, subtle regressions.
- Security: injection risks, authentication gaps, PII in logs.
- Compliance: the change matches spec.md and plan.md, or intent.md or the incident file when those are absent, and the design principles in this file and CLAUDE.md or AGENTS.md.

## What Important means here

Definition: Reserve Important for a finding that breaks behavior, leaks data, or breaches a policy.
Style and naming are nits.

## Cap the nits

Report at most five nits per review.
Summarize the rest as a count.

## Do not report

Skip generated files under src/gen/.
Skip anything CI already enforces.

## Always check

Treat any change under migrations/, auth/, or billing/ as Important.
```
