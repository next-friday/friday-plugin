# Automation-owned checks

A check is **owned** when a git hook or a CI workflow in the repository runs it. The hook configuration and the workflow files are the source of truth for what must pass.

Run any check by hand when you need its result to verify your work. The hooks and CI still run it on commit, push, and the pull request. Read their output and fix what it reports. Report a check as passed only from an observed result.
