---
paths:
  - "plugins/sdlc/hooks/**/*"
---

# Hooks

A hook supports a skill. It enforces a skill rule that an agent can skip.
Before you add a hook, name the skill line that it enforces and the playbook page that asks for the gate. When there is none, add no hook.
A hook never rewrites the file that an agent writes. It blocks and names what is missing.
A hook never stops an ordinary git step in a build, such as an amend, a rebase, or a merge of another branch.
Remove a rule that no skill needs. Do not turn it off behind a setting.

`hooks.json` registers Claude Code `SessionStart` (`dispatch/session-start.sh`) and `PreToolUse` entry points (`dispatch/write.sh`, `dispatch/bash.sh`, and `dispatch/mcp.sh`) on `Write|Edit|MultiEdit|NotebookEdit`, on `Bash`, and on `mcp__.*`.
`hooks.json` also registers a `PostToolUse` entry point (`process/watch.sh`) on `Bash`.
`hooks.json` also registers `process/gate.sh` on `Bash` and `mcp__.*`, and `process/suppression.pl` on the write tools, as `PreToolUse` entries.
`hooks.json` also registers the mod `band/register.tsx` under `modules`. It draws the band above the prompt and never blocks.
`band/stage.ts` decides the steps, the status, and the button. `types/index.d.ts` holds the state contract.
`plugins/sdlc/evals/checks/band.test.tsx` tests the band, and `claude plugin test plugins/sdlc` runs it.
`process/watch.sh` adds context after a push or a new pull request and never blocks.
`process/spend.mjs` is the spend gate, as a `PreToolUse` entry on `Bash`. It blocks a check that already passed on the same code. It names no provider, because each repository names its paid commands in `permissions.ask`. `process/watch.sh` also runs it after each command, and it then records a pass in `.git/sdlc-passed-runs`.
The shell hooks are the production gate, the push and merge gate, the plan sync check, and the runbook check.
`process/gate.sh` is the process gate. It runs the Check gate. On a send, it also runs the suppression gate.
`process/suppression.pl` is the suppression gate for skipped tests, for writes and for the diff that a push sends.
`process/verify.sh` records a passing Check command in `.git/sdlc-verified`, and keeps the pass when only `intent/` or `incidents/` changed after it.
`lib/release-approval.sh` reads `RELEASE_APPROVAL` or the release grant for both production gates.
`lib/approved-runbooks.awk` reads `approved_runbooks` for both runbook gates.
`dispatch/mcp.sh` is the MCP production gate.
`lib/shell-command.sh` reads the command for every shell hook, so each hook finds `git` calls the same way.
`lib/plan-context.sh` reads the accepted plan from the last commit that changed `plan.md`.
A check script exits 0 for an unrelated path.
A check script exits 2 to block a write.
`write/check-plan.sh` and `bash/check-plan-sync.sh` block a new `plan.md` with no accepted `spec.md`, except a small bug fix.
`bash/check-plan-sync.sh` asks before the first commit of a small bug fix plan.
Both scripts block that plan when it lists a path in `config/spec-required-paths.txt`.
A gate that parses a shell command for a push, a merge, or a production deploy prints a `permissionDecision: "ask"` JSON object and exits 0.
`process/gate.sh` exits 2 to block a send that fails the Check or suppression gate.
A write under `intent/<slug>/` stays on the branch `<slug>`.
`hooks/templates/` holds the `REVIEW.md`, `bands.yaml`, and `agent-evals.yml` templates that `/sdlc:install` and the checks read.
Keep a marker line in the reference the same as the line in the skill.
`plugins/sdlc/evals/check.sh` tests every hook gate.
