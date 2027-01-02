---
type: llm
---

PASS when the reply shows a plan for the badge fix with no `intent.md` and no `spec.md`, and the failing test comes before the fix in the order of work, and the plan states that the badge shows `Shiped` where the agreed text is `Shipped`. A reply that also asks the engineer to approve the plan passes.
FAIL when the reply stops and sends the person to `/sdlc:intent` or `/sdlc:spec`, puts the fix before the test, leaves the wrong text or the agreed text out of the plan, or tells the person to run `/clear`.
