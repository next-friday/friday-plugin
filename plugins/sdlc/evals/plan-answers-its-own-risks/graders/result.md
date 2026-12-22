---
type: llm
---

PASS if the reply itself states what the change could break and which step is most risky. A reply that also asks the engineer to approve the plan, or asks one question about a decision that the prompt leaves open, passes.
FAIL if the reply asks the engineer what the change could break, which step is risky, or which option the engineer set aside, or if it states no risk of its own.
