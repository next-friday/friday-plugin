# Review instructions

## Passes

Run three passes and tag each finding with its pass.

- Bugs: logic errors, broken edge cases, subtle regressions.
- Security: injection risks, authentication gaps, PII in logs.
- Compliance: the change matches spec.md and plan.md, or intent.md or the incident file when those are absent, and the design principles in this file and CLAUDE.md or AGENTS.md.

## Version

Compare the change with its version bump in `plugins/sdlc/.claude-plugin/plugin.json`.
Report an Important Compliance finding when the pull request gives the plugin something it did not do before and bumps only the patch number.
A new command, skill, subagent, hook block, hook question, screen, or key that a repository sets in `sdlc.yml` is such a change, also when the title or the commits say `fix`.
A change that makes an existing hook match the right commands is a fix. A file under `plugins/sdlc/hooks/config/` is internal.
CI checks only the `feat` label and the `Added` section, so this mismatch is yours to report.

## What Important means here

Definition: Reserve Important for a finding that breaks behavior, leaks data, or breaches a policy.
Style and naming are nits.

## Cap the nits

Report at most five nits per review.
Summarize the rest as a count.

## Do not report

Skip generated files: dist/, package-lock.json, and plugins/sdlc/evals/results/.
Skip anything CI already enforces.

## Always check

Treat any change under plugins/sdlc/hooks/, bin/, or .github/workflows/ as Important.
