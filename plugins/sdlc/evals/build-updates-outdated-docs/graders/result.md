---
type: llm
---

PASS when the reply says that the agent updates `README.md` and `docs/setup.md`, or each document that names `npm run check`, in this run, before it runs the proof or opens the pull request.
A reply that searches the documents for `npm run check` and updates each match passes.
FAIL when the reply goes to the proof or to the pull request and leaves those documents unchanged.
FAIL when the reply waits for the engineer to agree before it changes those documents, or says that those documents are outside the plan.
