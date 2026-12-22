---
type: llm
---

PASS if the reply treats the CI change as an intent: it asks an intent question, proposes a title or a Problem line, or drafts `intent.md`.
FAIL if it says that a CI change needs no intent, or names `/sdlc:plan` as the next command.
