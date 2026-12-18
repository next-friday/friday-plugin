# Quickstart: ship your first feature

You only need four commands to ship a feature with the sdlc plugin:

1. `/sdlc:intent` records the problem and desired outcome.
2. `/sdlc:spec` defines requirements and design. Skip this step for small changes or scoped bugfixes with no design or policy risk.
3. `/sdlc:plan` lists the files to edit and the proof test command.
4. `/sdlc:build` writes the code, runs the proof and verifier, and opens a green code pull request.

Ignore the other commands until this core loop feels familiar.
Run `/sdlc:help` inside Claude Code when you are unsure what to run next or hit a hook block.

## Prerequisites

Run these four checks in your terminal before starting Claude Code:

```sh
jq --version
perl -v
gh auth status
claude --version
```

Fix any missing tool before continuing:

- Windows: install Git for Windows. Claude Code treats it as optional, but the plugin needs it. Git Bash runs the default POSIX shell dispatchers (`dispatch/write.sh`, `dispatch/bash.sh`, and `dispatch/mcp.sh`) with `jq` and `perl`. The TypeScript engine (`dispatch/run.ts` and `dispatch/hook-engine.ts`, Node.js 22.18 or newer) replaces `jq` only. The gate (`process/gate.sh`), the `Stop` hook (`process/stop.sh`), and the suppression gate (`process/suppression.pl`) always run under `bash` and `perl`, so native PowerShell or CMD without Git Bash blocks every `Bash`, `mcp__.*`, and file-write call until Git Bash and `perl` are on `PATH`.
- Missing `jq` on macOS: run `brew install jq`, then restart Claude Code from that shell.
- Missing `perl` on minimal Linux or WSL: install `perl` with your package manager, because missing `perl` blocks commits and writes.
- Missing `gh`: install GitHub CLI, for example `brew install gh`, then run `gh auth login`.
- Failing `gh auth status`: run `gh auth login`.

## Install the plugin

**Try on one repository first.** Clone `friday-plugin` locally if you do not have a copy yet. Open a terminal in your own app repository and pass `--plugin-dir` pointing to `plugins/sdlc`:

```sh
cd /path/to/your-app-repo
claude --plugin-dir /path/to/friday-plugin/plugins/sdlc
```

Pass `--plugin-dir` each time you start Claude Code until you install the plugin globally.

**Install globally for daily use.** On Claude Code 2.1.328 or later, run one command inside Claude Code:

```text
/plugin install sdlc --marketplace next-friday/friday-plugin
```

On earlier Claude Code versions, add the marketplace first and install:

```text
/plugin marketplace add next-friday/friday-plugin
/plugin install sdlc@friday-plugins
```

Installing globally activates the commit-header, default-branch push, and production-deploy hooks across every repository you open in Claude Code.
To keep personal scratch repositories unaffected, install with `--scope project` or set `"env": { "SDLC_HOOK_SCOPE": "repo" }` in `~/.claude/settings.json` so workflow hooks run only in repositories with `sdlc.yml`, `intent/`, `incidents/`, or `.claude/protected-paths` (secret scanning stays active everywhere).

## Before Step 1: two quick rules

- **Start on `main`.** Do not pre-create a `feat/...` or `fix/...` branch. `/sdlc:intent` creates the flat `<slug>` branch `pay-status` so the branch name matches `intent/pay-status/`.
- **Solo or small-team walkthrough.** One person can act as both product owner and engineer during this walkthrough by putting their own name on the acceptance lines. On a protected GitHub branch, a second reviewer still approves the pull request because GitHub forbids self-approval.

## Walkthrough: add a payment status endpoint

This walkthrough ships a small change named `pay-status` from `main` to a green code pull request.

### Step 1: record the intent

In Claude Code on `main`, type:

```text
/sdlc:intent Add a GET /pay/status endpoint so support staff can check whether a payment settled without querying the database directly.
```

What happens next:

- The agent asks you one question at a time about affected users, success criteria, constraints, and what is out of scope.
- Answer each question in plain language.
- The agent creates branch `pay-status`, commits `intent/pay-status/intent.md` with `Status: draft.`, and opens a draft pull request for review.

Accept the intent before moving on. The agent never writes an acceptance line for you.

- **Option A, in GitHub web UI.** Open `intent/pay-status/intent.md` on branch `pay-status` and click the pencil icon. Keep the `Author: <name>.` prefix on that line, and replace only `Status: draft.` with `Status: accepted by <your name>.`. Commit with `docs(intent): accept pay-status`, then sync your local branch before the next step:

```sh
git pull
```

- **Option B, in your terminal.** Edit `intent/pay-status/intent.md`. Keep the `Author: <name>.` prefix on that line, and replace only `Status: draft.` with `Status: accepted by <your name>.`. Then run:

```sh
git add intent/pay-status/intent.md
git commit -m "docs(intent): accept pay-status"
git push -u origin pay-status
```

**Fast track for small changes or scoped bugfixes.** If the change needs no design document or policy review, skip Step 2. Jump straight to Step 3 (`/sdlc:plan`) after accepting `intent.md`.

### Step 2: write the spec

Skip this step if you took the fast track above.
Switch back to Claude Code on branch `pay-status`, after running `git pull` if you edited on GitHub web, and type:

```text
/sdlc:spec
```

What happens next:

- The agent reads `intent/pay-status/intent.md` and drafts `intent/pay-status/spec.md` with numbered requirements (`R1`, `R2`), design, a constraint table, and areas of concern.
- If the repository has no policy skills yet, the agent asks whether to waive missing policies before writing `Skills applied: none.`.
- The agent commits `intent/pay-status/spec.md` with `Status: ready for product owner review.` and pushes it to the draft pull request.

Accept the spec using either option:

- **Option A, in GitHub web UI.** Open `intent/pay-status/spec.md` on branch `pay-status` and keep the `From: intent.md (<author>).` prefix on that line. Replace only `Status: ready for product owner review.` with `Status: accepted by <your name>.`, commit with `docs(spec): accept pay-status`, and run `git pull` locally.
- **Option B, in your terminal.** Edit `intent/pay-status/spec.md` and keep the `From: intent.md (<author>).` prefix on that line. Replace only `Status: ready for product owner review.` with `Status: accepted by <your name>.`, then run:

```sh
git add intent/pay-status/spec.md
git commit -m "docs(spec): accept pay-status"
git push -u origin pay-status
```

### Step 3: plan the files and proof

In Claude Code on branch `pay-status`, type:

```text
/sdlc:plan
```

What happens next:

- The agent asks you to press `Shift+Tab` until Plan Mode appears. It then reads the repository and asks one question at a time about files to change, step order, risks, and the proof command.
- Once you confirm the plan is clear and say go, press `Shift+Tab` to leave Plan Mode. The agent commits `intent/pay-status/plan.md`.

Accept the plan in your terminal so the build hook unlocks code edits on this branch.
Add the `Accepted by:` line at the bottom of `intent/pay-status/plan.md`, for example:

```markdown
- Command: npm test
- Pass shows: all tests in pay-status pass.

Accepted by: Ada Lovelace on 2026-12-05 09:30.
```

Append the line with the current UTC timestamp. `npx github:next-friday/friday-plugin accept` uses the same clock. Commit the line in one shell block, and replace `Ada Lovelace` with your name:

```sh
printf '\nAccepted by: Ada Lovelace on %s.\n' "$(date -u '+%Y-%m-%d %H:%M')" >> intent/pay-status/plan.md
git add intent/pay-status/plan.md
git commit -m "docs(plan): accept plan"
git push -u origin pay-status
```

### Before Step 4: clear the open document pull request

This step applies to both the full track and the fast track.
`/sdlc:build` opens a clean pull request for code review and stops if an open pull request on `pay-status` still holds files under `intent/pay-status/`.
Clear that draft pull request using either option:

- **Close the draft pull request.** This is the fastest path and needs no git branch reset. Close the draft pull request on GitHub and stay on branch `pay-status`.
- **Merge the document pull request into `main` first.** Make sure Step 3 pushed `plan.md` with `git push -u origin pay-status` so no local commit is lost. On GitHub, click **Ready for review**, merge the pull request into `main`, and delete the merged remote branch `pay-status` if GitHub does not delete it automatically. Then reset your local branch to updated `main`. Your local `pay-status` branch now holds the merged `intent.md`, `spec.md`, and accepted `plan.md`:

```sh
git switch main && git pull && git switch -C pay-status
```

### Step 4: build and open a green code pull request

In Claude Code on branch `pay-status`, type:

```text
/sdlc:build
```

What happens next:

1. The agent checks that `plan.md` is accepted and no open document pull request blocks `pay-status`.
2. The agent edits only the files listed under `## Files that change` in `plan.md`.
3. The agent runs the `Command:` under `## Proof` and verifies the `Pass shows:` output.
4. A fresh-context verifier subagent checks the diff and saves evidence under `intent/pay-status/evidence/`, using screenshots and video for screen changes or `run.txt` for backend and CLI changes.
5. The agent pushes the branch, opens a new code pull request with proof output and verifier evidence, watches CI checks, and replies to review comments.
6. The agent prints the pull request URL and stops so the code owner approves and merges it on GitHub.

## What if a hook blocks you?

Every hook block prints `Problem:`, `Fix:`, and `Retry:`.
Read the `Fix:` line first, run `/sdlc:help` and paste the message, or open [cheatsheet.md](cheatsheet.md#top-8-hook-blocks-and-fixes) for the eight most common fixes.

## Next steps

- Run `/sdlc:help` to see your current branch status and exact next step.
- Run `/sdlc:doubt` to red-team an intent, spec, plan, or diff in a fresh read-only context before coding or merging.
- Bookmark [cheatsheet.md](cheatsheet.md) for daily command selection and hook fixes.
- Read [README.md](../README.md) when you need the remaining commands (`/sdlc:review`, `/sdlc:release`, `/sdlc:triage`, and others).
- Share [install.md](install.md) and [organization.md](organization.md) with your tech lead or platform administrator to finish repository branch protection and CI rules.
- To avoid manual status-line edits and environment restarts, copy `examples/workflows/auto-accept-status.yml` for GitHub pull request approval automation and use `npx github:next-friday/friday-plugin` for `doctor`, `accept`, and `grant`.
  The workflow accepts only an approval from a reviewer whom CODEOWNERS on the base branch names, either as `@<login>` or as a member of an `@<org>/<team>` entry.
  A team entry needs an `SDLC_ACCEPT_TOKEN` secret that can read organization team memberships.
  When the workflow cannot read them, it skips the accept and leaves a comment.
  Without that file on the base branch, the workflow accepts nothing.
  A push with `GITHUB_TOKEN` starts no other workflow, so set an `SDLC_ACCEPT_TOKEN` secret to run CI on the accept commit.
  The workflow starts `artifact-status.yml` on the accept commit, so the `artifact-status` check runs without that secret.
- Copy `examples/workflows/artifact-status.yml`, and list `artifact-status` as a required check in the branch rule. The check fails while an intent or a spec in the pull request waits for the product owner. Copy `examples/workflows/auto-accept-status.yml` with it. Without that workflow, an approval does not accept the file, and only `npx github:next-friday/friday-plugin accept` does.
  Leave **Dismiss stale pull request approvals when new commits are pushed** off, because the accept commit would dismiss the approval that made it.
