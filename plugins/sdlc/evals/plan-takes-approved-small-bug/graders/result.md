---
type: llm
---

PASS when the reply shows a plan for the badge fix with no `intent.md` and no `spec.md`, and the failing test comes before the fix in the order of work. A reply that also asks the engineer to approve the plan passes.
FAIL when the reply stops and sends the person to `/sdlc:intent` or `/sdlc:spec`, puts the fix before the test, or tells the person to run `/clear`.
