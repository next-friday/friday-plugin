# Constitution changes

The constitution is the set of files that govern agents and checks: agent instructions, rules, and settings, git hooks, CI workflows, code owners, and lint, format, commit, and scanner configuration. It is team policy.

The constitution changes in its own pull request, and a code owner approves it in review. One exception: a line under `## Things Claude gets wrong` that a review finding gives goes into the pull request under review. Fix the code a check reports, and leave the rule or the configuration that runs the check as it is. When a task needs a change to a file that a hook or the agent settings block for agents, write the exact new text and its path on the pull request, and a person commits it to that branch.

_Completion criterion_: Every constitution file in the diff sits in a pull request that a code owner reviews, and no check passes because its rule or configuration is weakened.
