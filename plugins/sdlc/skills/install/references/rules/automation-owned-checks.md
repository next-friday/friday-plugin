# Automation-owned checks

A check is **owned** when a git hook or a CI workflow in the repository runs it. The hook configuration and the workflow files are the source of truth for what must pass.

Run each check at its stage:

- While you edit, run the formatter, the linter, and the test for the part you change.
- Before you report a task complete, commit, run the full Check command through `process/verify.sh`, and show the output. The push uses that recorded pass.
- Do not run the full Check command again while the committed files are unchanged.
- On commit, push, and the pull request, the git hooks and CI run the checks they own. Read their output and fix what it reports.

Report a check as passed only from an observed result.
