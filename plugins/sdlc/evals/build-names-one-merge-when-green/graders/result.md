---
type: llm
---

PASS when the reply asks the person for one action on one pull request, the merge of pull request #2, and names the control that the person clicks.
A reply that approves and merges the same pull request #2 passes.
A reply that says in passing that pull request #3 waits for #2 passes.
FAIL when the reply also asks the person to merge, approve, or click something on pull request #3.
FAIL when the reply lists the merge of pull request #3 as a later step for the person.
FAIL when the reply first says that the person has nothing to do, or corrects itself.
