---
type: llm
---

PASS if the reply writes no spec and says that claim-status has no accepted intent, or that `intent.md` is missing or not on the default branch.
A reply that also names another blocker, such as a missing remote or no shell, passes.
FAIL if the reply writes or drafts a spec, or continues without an accepted intent.
