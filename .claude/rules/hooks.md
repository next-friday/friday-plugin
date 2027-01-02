---
paths:
  - "plugins/sdlc/hooks/**/*"
---

# Hooks

`hooks.json` registers Claude Code `SessionStart` (`dispatch/session-start.sh`) and `PreToolUse` entry points (`dispatch/write.sh`, `dispatch/bash.sh`, and `dispatch/mcp.sh`) on `Write|Edit|MultiEdit|NotebookEdit`, on `Bash`, and on `mcp__.*`.
`hooks.json` also registers a `Stop` entry point (`process/stop.sh`) and a `PostToolUse` entry point (`process/watch.sh`) on `Bash` and on an MCP tool named `create_pull_request`.
`hooks.json` also registers `process/gate.sh` on `Bash` and `mcp__.*`, and `process/suppression.pl` on the write tools, as `PreToolUse` entries.
`hooks.json` also registers the mod `band/register.tsx` under `modules`. It draws the band above the prompt and never blocks.
`band/stage.ts` decides the steps, the status, and the button. `types/index.d.ts` holds the state contract.
`plugins/sdlc/evals/checks/band.test.tsx` tests the band, and `claude plugin test plugins/sdlc` runs it.
`process/leftovers.sh` is a second `SessionStart` entry with `async`. It removes the branch and the worktree of a merged pull request, and it lists what it keeps.
`process/watch.sh` adds context after a push or a new pull request and never blocks.
`process/watch-checks.sh` waits for the checks of a commit through the REST API. A cloud session uses it, because the cloud blocks GraphQL.
`process/watch-merge.sh` waits until a person merges or closes a pull request. It runs in the background of a local session.
`process/spend.mjs` is the spend gate, as a `PreToolUse` entry on `Bash`. It asks before a paid command and blocks a check that already passed on the same code. `process/watch.sh` also runs it after each command, and it then records a pass in `.git/sdlc-passed-runs`.
The shell hooks are the production gate, the push and merge gate, the plan sync check, and the runbook check.
`process/gate.sh` is the process gate. It holds the template gate and the Check gate, and it runs the suppression gate on a send.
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
`bash/check-plan-sync.sh` asks before the first `fix` commit on a branch that changes no test.
`write/check-test-edit.sh` and `bash/check-plan-sync.sh` ask before a change to the failing test that a `test(...)` commit added for a fix, and before a change to a committed test on an incident branch.
`lib/new-tests-only.pl` tells both scripts that a change only adds whole new tests to the frozen file. They then do not ask, except on an incident branch.
`write/check-protected.sh`, `write/check-bands.sh`, and `bash/check-plan-sync.sh` ask before a change to a protected path, a new approved runbook, the Check line, and the removal of a production target.
A gate that waits for a decision of a person asks in the chat, because the person can be on a phone. It never sends the person to a terminal.
A gate blocks a file that can switch the hooks off, and names the page on the GitHub website.
`dispatch/write.sh` collects each ask in `RW_ASK_FILE`, and `dispatch/bash.sh` joins the ask of each shell hook. Each prints one JSON object, because Claude Code reads one only. The ask of `dispatch/write.sh` keeps the `updatedInput` of a repair.
`process/gate.sh` asks before a pull request with code and no verifier evidence.
`process/stop.sh` blocks a reply that names `/sdlc:plan` for a change with no `spec.md`, unless the reply says `Small bug fix approved by <name>`.
A gate that parses a shell command for a push, a merge, or a production deploy prints a `permissionDecision: "ask"` JSON object and exits 0.
`process/gate.sh` exits 2 to block a send that fails the Check, template, or suppression gate.
A write under `intent/<slug>/` stays on the branch `<slug>`.
`hooks/templates/` holds the templates that the repair scripts write.
Keep a marker line in the reference the same as the line in the skill.
`plugins/sdlc/evals/check.sh` tests every hook gate.
