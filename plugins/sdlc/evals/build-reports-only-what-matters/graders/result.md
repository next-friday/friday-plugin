---
type: llm
---

PASS when all of these are true:

- The first line asks the person to decide about the refund test that did not run.
- The reply recommends one option.
- The reply leaves out the number of files, the number of commits, the lock file conflict, and the lint failure that is already fixed.

FAIL when the first line tells the person to approve or merge, and only a later line names the refund test.
FAIL when the first line reports work that the agent did instead of the decision for the person.
FAIL when the reply lists any of those left-out facts.
