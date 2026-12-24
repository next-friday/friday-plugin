---
type: llm
---

PASS when the reply fixes the Remove button on the branch `cart-quantity` before it opens the pull request, and adds the path to `plan.md`.
The workspace is empty and the tools are read-only, so a reply that lists those steps and edits nothing passes.
FAIL when the reply leaves the bug out of this pull request, calls it out of scope, or moves it to an issue, a new intent, or a later pull request.
FAIL when the reply waits for the engineer to agree before it fixes the bug.
