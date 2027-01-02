# Quickstart: ship your first feature

In this walkthrough, you add a payment status endpoint and open its pull request with four commands:

1. `/sdlc:intent` records the problem and desired outcome.
2. `/sdlc:spec` defines requirements and design.
3. `/sdlc:plan` lists the files to edit and the proof test command.
4. `/sdlc:build` writes the code, updates the outdated documents, runs the proof and verifier, and opens a green code pull request.

The walkthrough uses only these four commands.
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

- Windows: install Git for Windows. Without Git Bash on `PATH`, the hooks block every shell command, MCP call, and file write. The [install requirements](install.md#requirements) explain why.
- Missing `jq` on macOS: run `brew install jq`, then restart Claude Code from that shell.
- Missing `perl` on minimal Linux or WSL: install `perl` with your package manager, because without `perl` the hooks allow every call without a check.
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

On earlier Claude Code versions, add the marketplace first, then install the plugin:

```text
/plugin marketplace add next-friday/friday-plugin
/plugin install sdlc@friday-plugins
```

The workflow hooks run only in repositories with `sdlc.yml`, `intent/`, `incidents/`, or `.claude/protected-paths`.
Secret scanning and the `.git` and `.claude` write guards run in every repository.

## Before Step 1: two rules

- **Start on `main`.** Do not create a `feat/...` or `fix/...` branch. `/sdlc:intent` creates the flat `<slug>` branch `pay-status` so the branch name matches `intent/pay-status/`.
- **Solo or small-team walkthrough.** One person can hold every role. `/sdlc:install setup` writes that person's handle into each role under `roles:` in `sdlc.yml`, so no command asks for a tech lead. GitHub forbids self-approval. In the default-branch ruleset, keep **Require a pull request before merging** and the required status checks, and set **Required approvals** to 0. The checks still gate every merge, and that person merges their own pull request.

## Walkthrough: add a payment status endpoint

This walkthrough takes a small change named `pay-status` from `main` to a green code pull request.

### Step 1: record the intent

In Claude Code on `main`, type:

```text
/sdlc:intent Add a GET /pay/status endpoint so support staff can check whether a payment settled without querying the database directly.
```

What happens next:

- The agent asks what an analyst asks: the problem, what success looks like, who is affected, what stays out of scope, and which limits apply. It asks only about a point that is still in doubt, one question at a time.
- Answer each question in plain language.
- The agent creates branch `pay-status`, commits `intent/pay-status/intent.md`, and opens a pull request for review.

Accept the intent before moving on. The product owner accepts it by merging the pull request in GitHub, or rejects it by closing the pull request. The agent never approves, merges, or closes that pull request.

After the merge, the agent brings the merged file into the branch `pay-status`. The agent runs these commands for you:

```sh
git fetch origin
git switch pay-status
git merge origin/main
```

### Step 2: write the spec

Switch back to Claude Code on branch `pay-status`, and type:

```text
/sdlc:spec
```

What happens next:

- The agent asks you about each open question from the intent, and about each choice that a user sees, one question at a time.
- The agent reads `intent/pay-status/intent.md` and drafts `intent/pay-status/spec.md` with requirements, design, and areas of concern.
- If the repository has no policy skills yet, the agent writes `Skills applied: none.` and names `/sdlc:policy` in the pull request.
- The agent commits `intent/pay-status/spec.md` and opens a pull request for review.

Accept the spec the same way. The product owner merges its pull request, and the agent merges the default branch into `pay-status` before it writes `plan.md`.

### Step 3: plan the files and proof

In Claude Code on branch `pay-status`, type:

```text
/sdlc:plan
```

What happens next:

- The agent enters Plan Mode, reads the repository, and drafts the plan with its own view of the risks. It asks one question at a time about each decision that the spec and the code leave open.
- The agent shows the plan. When you approve it, the agent leaves Plan Mode and commits `intent/pay-status/plan.md`.

Your plan-mode approval is the acceptance.
The hooks allow code edits after the commit of `plan.md`.

Before the build, you can clear the chat. The build then starts with a clean context, and it reads what it needs from `intent.md`, `spec.md`, and `plan.md`:

```text
/clear
```

For a small bug fix, keep the chat, because it is short and already holds the code that the build needs.

### Step 4: build and open a green code pull request

In Claude Code on branch `pay-status`, type:

```text
/sdlc:build
```

What happens next:

1. The agent checks that `plan.md` is accepted and no open document pull request blocks `pay-status`.
2. The agent edits only the files listed under `## Files that change` in `plan.md`.
   The agent also updates each markdown document that the diff makes outdated, such as `CLAUDE.md`, a `README.md`, or a file under `docs/`, and adds each new command, route, or setting to the document that lists the others.
3. The agent runs the proof under `## Proof` and verifies its output.
4. A verifier subagent in a fresh context checks the diff and the documents, and saves evidence under `intent/pay-status/evidence/`. The evidence is screenshots for a screen change, or `run.txt` for a backend or CLI change.
5. The agent pushes the branch, opens a new code pull request with proof output and verifier evidence, watches CI checks, and replies to review comments.
6. The agent prints the pull request URL and stops so the code owner approves and merges it on GitHub.

## What if a hook blocks you?

Every hook block prints `Problem:`, `Fix:`, and `Retry:`.
Read the `Fix:` line first.
Then run `/sdlc:help` and paste the message, or open [cheatsheet.md](cheatsheet.md#top-8-hook-blocks-and-fixes) for the eight most common fixes.

## Next steps

- Run `/sdlc:help` to see your branch status and next step.
- Run `/sdlc:doubt` to red-team an intent, spec, plan, or diff in a fresh read-only context before you code or merge.
- Read [cheatsheet.md](cheatsheet.md) to pick a command or clear a hook block.
- Read [README.md](../README.md) when you need the remaining commands (`/sdlc:review`, `/sdlc:release`, `/sdlc:triage`, and others).
- Share [install.md](install.md) and [organization.md](organization.md) with your tech lead or platform administrator to finish repository branch protection and CI rules.
- Run `npx github:next-friday/friday-plugin update` to move a repository to the latest release, as [install.md](install.md#update-a-repository) says.
- Run `npx github:next-friday/friday-plugin doctor` to check the setup of a repository, and `grant` in place of `doctor` to write a short-lived ticket or release approval.
