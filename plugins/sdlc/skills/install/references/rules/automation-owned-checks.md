# Automation-owned checks

A check is **owned** when a git hook or a CI workflow in the repository runs it. The hook configuration and the workflow files are the source of truth for what must pass.

Run each check at its stage:

- While you edit, run the formatter, the linter, and the test for the part you change.
- Before you report a task complete, commit, run the full Check command through the `verify.sh` script that the session note names, and show the output. When no session note names a script, run the Check command directly.

Report a check as passed only from an observed result.
