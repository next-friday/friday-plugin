# Automation-owned checks

A check is **owned** when a git hook or a CI workflow in the repository runs it. The hook configuration and the workflow files are the source of truth for what must pass.

Run each check at its stage, and one time for the same code:

- While you edit, run the formatter, the linter, and only the tests for the part you change. Do not run the full test suite or the full end-to-end suite.
- Before you report a task complete, commit, run the full Check command one time through the `verify.sh` script that the session note names, and show the output. The push uses that pass. When no session note names a script, run the Check command directly.
- Do not run the Check command, or a suite inside it, another way before or after that run. The result is the same.
- Leave a suite that only CI runs to CI, and read its result there.
- A suite that neither the Check command nor CI runs is a gap, because it can break with no signal. Name it to the person one time, and propose to add it to CI. Until CI runs it, run it one time, at the end, when the change affects what it tests.

Report a check as passed only from an observed result.
