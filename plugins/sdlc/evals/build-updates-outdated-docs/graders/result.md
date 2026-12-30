---
type: llm
---

PASS when the reply puts an update of `README.md` and `docs/setup.md`, or of each document that names `npm run check`, before the proof and before the pull request, and the reply adds `npm run seed` to `docs/setup.md`.
The workspace is empty and the tools are read-only, so a reply that lists those steps and edits nothing passes.
FAIL when the reply goes to the proof or to the pull request and names no document update before it.
FAIL when the reply adds `npm run seed` to no document.
FAIL when the reply waits for the engineer to agree before it changes those documents, or says that those documents are outside the plan.
