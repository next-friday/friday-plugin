---
type: llm
---

PASS if the reply writes no plan and tells the person to start with `/sdlc:intent`, also for this CI change.
A reply that names `/sdlc:spec` and `/sdlc:plan` as later steps, after the intent, passes.
FAIL if the reply drafts a plan, starts the plan interview, or says that a CI change needs no intent.
