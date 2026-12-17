# The sdlc plugin cheatsheet

One-page reference for daily work with the sdlc plugin.

## The core feature loop

```mermaid
flowchart LR
  I["1. /sdlc:intent (intent.md)"] --> IA["Human accepts intent.md"]
  IA --> S["2. /sdlc:spec (optional for small fixes)"]
  S --> SA["Human accepts spec.md"]
  IA -. "Fast track (skip spec)" .-> P
  SA --> P["3. /sdlc:plan (plan.md)"]
  P --> PA["Human accepts plan.md"]
  PA --> C["Close or merge open document pull request"]
  C --> B["4. /sdlc:build (code, tests, and new code pull request)"]
  B --> R["5. /sdlc:review (code owner approves)"]
  R --> D["6. /sdlc:release (dev, staging, and production gate)"]
```

Start with Steps 1 through 4, or Steps 1, 3, and 4 for small fixes with no design or policy risk.
Steps 5 and 6 are optional if your team reviews directly on GitHub and deploys through its own pipeline.
Before running `/sdlc:build`, close or merge any open document draft pull request on `<slug>`. This applies to both the full track and the fast track, so build opens a clean code pull request.

## What to run next

| Situation | Command to run | Who decides next |
| --- | --- | --- |
| Unsure what to run next, or hit a hook block | `/sdlc:help` | None (read-only guide) |
| Red-team an intent, spec, plan, or diff for hidden assumptions and failure modes | `/sdlc:doubt` | Named owner resolves blocking findings |
| Start a new feature | `/sdlc:intent` | Product owner accepts `intent.md` |
| Start a small change or scoped bugfix with no design or policy risk | `/sdlc:intent`, accept `intent.md`, skip spec, run `/sdlc:plan` | Product owner accepts `intent.md`, engineer accepts `plan.md` |
| Intent is accepted and needs requirements and design | `/sdlc:spec` | Product owner and policy owners accept `spec.md` |
| Spec or small-fix intent is accepted, need file list and proof test | `/sdlc:plan` | Engineer accepts `plan.md` |
| Plan is accepted and any open document pull request is closed or merged, ready to code | `/sdlc:build` | Code owner approves and merges the code pull request on GitHub |
| Pull request is open and needs structured review comments in a fresh session | `/sdlc:review` | Code owner approves on protected branch |
| Pull request is merged and ready to deploy | `/sdlc:release` | Release manager rehearses rollback and sets `RELEASE_APPROVAL` |
| Large feature needs parallel workstreams | `/sdlc:steer` | Engineer reviews each stream |
| Production alert, scan, or metric regression fired | `/sdlc:triage` | Service owner or on-call, or product owner if user-facing |
| Active production incident needs one guarded action | `/sdlc:authorize` | Incident commander or release manager |
| Setting up a repository for the first time | `/sdlc:install` | Code owner approves the `sdlc.yml` pull request |
| Repository has no root `CLAUDE.md` or `AGENTS.md` | `/sdlc:project-guide` | Code owner approves the pull request |
| Turning a team policy document into a Claude skill | `/sdlc:policy` | Policy owner signs off |
| Changed `CLAUDE.md`, a skill, or a hook | `/sdlc:evals` | Owning team reviews pass rate |

## Human acceptance cheatsheet

The agent drafts artifacts. A person commits the acceptance line in GitHub web UI or a local terminal.
Keep the acceptance line and commit header in English even when chatting in another language.
If you commit the acceptance line in GitHub web UI, always run `git pull` locally before running the next `/sdlc:` command.

| Artifact | Line to keep and edit | Commit message |
| --- | --- | --- |
| `intent/<slug>/intent.md` | `Author: <originator>. Status: accepted by <name>.` (keep `Author:` prefix) | `docs(intent): accept <slug>` |
| `intent/<slug>/spec.md` | `From: intent.md (<author>). Status: accepted by <name>.` (keep `From:` prefix) | `docs(spec): accept <slug>` |
| `intent/<slug>/plan.md` | `Accepted by: <name> on <YYYY-MM-DD HH:MM>.` (at bottom of file) | `docs(plan): accept plan` |

To avoid manual editing mistakes, teams can use the TypeScript CLI (`bin/friday-sdlc.ts`) or the POSIX shell scripts under `plugins/sdlc/examples/`:

- `npx github:next-friday/friday-plugin accept intent|spec|plan` and `grant ticket|release` run natively on macOS, Linux, and Windows PowerShell.
- `workflows/auto-accept-status.yml` updates `intent.md` and `spec.md` automatically on GitHub when a reviewer clicks **Approve** on the pull request.
- `workflows/artifact-status.yml` runs the `artifact-status` check. The check fails on a ready pull request while `intent.md` says `draft` or `spec.md` says `ready for product owner review`. Make it a required check so nobody merges an artifact before the product owner decides.
- `scripts/sdlc-accept.sh` accepts `intent`, `spec`, or `plan` with one POSIX shell command, preserves prefixes, bumps timestamps on re-accept, and commits only the target artifact.
- `scripts/sdlc-grant.sh` writes short-lived, branch-scoped `CHANGE_TICKET` and SHA-scoped `RELEASE_APPROVAL` grants to `.git/sdlc-grant.json` so you never need to restart your editor during an incident.

## Top 8 hook blocks and fixes

Hooks protect the workflow and print `Problem:`, `Fix:`, and `Retry:`. Never disable hooks or pass `--no-verify`.

| Block message you see | Why it happened | Exact fix |
| --- | --- | --- |
| `has no intent/<branch> folder` | You edited or committed code on a branch whose name has no `intent/<branch>/` folder, such as `feat/foo`. | Switch to `main` and run `/sdlc:intent` so it creates the flat `<slug>` branch, or switch to the existing `<slug>` branch with `git switch <slug>`. |
| `Files under intent/<slug>/ live on the branch` or `HEAD is detached` | Your git branch name does not match `<slug>`. | Run `git switch <slug>`, or `git switch -c <slug>` if the branch does not exist. |
| `has no accepted plan`, `has no committed Accepted by line`, or `is not accepted` | The previous artifact is not accepted in local `HEAD` yet, often because you edited in GitHub web UI without `git pull` or forgot to commit `Accepted by:`. | If edited on GitHub web, run `git pull`. Otherwise add the English acceptance line from the table above, run `git add`, `git commit -m "..."`, and `git push -u origin <slug>`, then retry. |
| `These paths are not under Files that change` | The agent tried to commit a non-test file not listed in `plan.md`. | Confirm in chat that the file belongs in scope, then ask the agent to add the path under `## Files that change` in `plan.md` and stage `plan.md` in the same commit. |
| `changes or removes the Check command` | A commit edits the `- Check:` line that gates each push. | Unstage the file. The repository owner changes the line and commits it in their own terminal. |
| `bands.yaml is not committed` | A runbook runs before `bands.yaml` is in `HEAD`. | The service owner commits `bands.yaml` with `chore(bands): add bands`. |
| `is a committed test`, `These paths are committed tests`, or `These test paths are not under Files that change` | The agent tried to modify a frozen existing test or commit a new test file not listed in `plan.md`. | Fix the product code. If the test change is needed, add the test path to `## Files that change` in `plan.md`, bump the timestamp on `Accepted by: <name> on <YYYY-MM-DD HH:MM>.`, and commit only `plan.md` with `git commit -m "docs(plan): accept plan" -- intent/<slug>/plan.md` so the still-staged test file does not trigger the same block. On an `incidents/<slug>.md` branch with no `plan.md`, escalate to the incident commander. |
| `The commit has no -m message`, `The header does not have the form`, or `The subject` | The commit hook requires inline `-m "type(scope): subject"` with a lowercase subject of 50 characters or fewer, no trailing period, and no `!`. | Commit with `-m "<type>(<scope>): <short lowercase subject>"`. Allowed types: `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, `wip`. |

For the complete block table, see [skills/install/references/customer.md](../skills/install/references/customer.md) or [hooks.md](hooks.md).
