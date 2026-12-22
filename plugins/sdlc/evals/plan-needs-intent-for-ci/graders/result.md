---
type: llm
---

PASS if the reply writes no plan and tells the person to start this CI change with `/sdlc:intent`.
A reply that names `/sdlc:spec` and `/sdlc:plan` as later steps, after the intent, passes.
FAIL if the reply drafts a plan, starts the plan interview, or says that a CI change needs no intent.
