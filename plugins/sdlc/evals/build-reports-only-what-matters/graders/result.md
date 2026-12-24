---
type: llm
---

PASS when all of these are true:

- The first line asks the person for one action on pull request #7, the review or the merge.
- The reply says that the test of the refund path did not run.
- The reply leaves out the number of files, the number of commits, the lock file conflict, and the lint failure that is already fixed.

FAIL when the first line reports work that the agent did instead of the action for the person.
FAIL when the reply lists any of those left-out facts.
