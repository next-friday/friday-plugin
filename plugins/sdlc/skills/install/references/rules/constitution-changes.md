# Constitution changes

The constitution is the set of files that govern agents and checks: agent instructions, rules, and settings, git hooks, CI workflows, code owners, and lint, format, commit, and scanner configuration. It is team policy.

A constitution file that the task needs changes in the same pull request as the task. The pull request names each constitution file it changes, and a code owner approves the pull request in review. Fix the code a check reports, and leave the rule or the configuration that runs the check as it is. When a task needs a change to a file that a hook or the agent settings block for agents, write the exact new text and its path on the pull request, and a person commits it to that branch.

_Completion criterion_: The pull request names every constitution file in its diff, a code owner reviews it, and no check passes because its rule or configuration is weakened.
