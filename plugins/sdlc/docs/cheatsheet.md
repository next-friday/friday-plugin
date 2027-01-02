# The sdlc plugin cheatsheet

This page lists the commands, the acceptance steps, and the fixes for eight common hook blocks.

## The core feature loop

```mermaid
flowchart LR
  I["1. /sdlc:intent (intent.md)"] --> IA["Human accepts intent.md"]
  IA --> S["2. /sdlc:spec (spec.md)"]
  S --> SA["Human accepts spec.md"]
  SA --> P["3. /sdlc:plan (plan.md)"]
  P --> PA["Human accepts plan.md"]
  PA --> B["4. /sdlc:build (code, tests, and new code pull request)"]
  B --> R["5. /sdlc:review (code owner approves)"]
  R --> D["6. /sdlc:release (dev deploy and production gate)"]
```

Start every change with Steps 1 through 4. A small change and a CI change take the same steps.
A small bug fix that a person approves starts at Step 3 and takes one pull request. It restores agreed behavior, and it touches no migration, money, permission, personal data, or data deletion.
Steps 5 and 6 are optional if your team reviews directly on GitHub and deploys through its own pipeline.

## What to run next

| Situation | Command to run | Who decides next |
| --- | --- | --- |
| Unsure what to run next, or hit a hook block | `/sdlc:help` | None (read-only guide) |
| Red-team an intent, spec, plan, or diff for hidden assumptions and failure modes | `/sdlc:doubt` | Named owner resolves blocking findings |
| Start a new feature, a bug fix, or any other change | `/sdlc:intent` | Product owner accepts `intent.md` |
| A small bug fix that a person approves | `/sdlc:plan` | Engineer accepts `plan.md` and approves its commit |
| Intent is accepted and needs requirements and design | `/sdlc:spec` | Product owner and policy owners accept `spec.md` |
| Spec is accepted and needs a file list and a proof command | `/sdlc:plan` | Engineer accepts `plan.md` |
| Plan is accepted and no document pull request is open | `/sdlc:build` | Code owner approves and merges the code pull request on GitHub |
| Pull request is open and needs structured review comments in a fresh session | `/sdlc:review` | Code owner approves on protected branch |
| Pull request is merged and ready to deploy | `/sdlc:release` | Release manager approves the production prompt in the chat |
| Large feature needs parallel workstreams | `/sdlc:steer` | Engineer reviews each stream |
| Production alert, scan, or metric regression fired | `/sdlc:triage` | Service owner or on-call, or product owner if user-facing |
| Active production incident needs one guarded action | `/sdlc:authorize` | Incident commander or release manager |
| Setting up a repository for the first time | `/sdlc:install` | Code owner approves the `sdlc.yml` pull request |
| Repository has no root `CLAUDE.md` or `AGENTS.md` | `/sdlc:project-guide` | Code owner approves the pull request |
| Turning a team policy document into a Claude skill | `/sdlc:policy` | Policy owner signs off |
| Changed `CLAUDE.md`, `AGENTS.md`, a skill, or a hook | `/sdlc:evals` | Owning team reviews pass rate |

## Human acceptance cheatsheet

The agent drafts artifacts. A person records each acceptance.
Keep artifact headings and commit headers in English even when chatting in another language.

| Artifact | How the person accepts it | Record |
| --- | --- | --- |
| `intent/<slug>/intent.md` | The product owner merges its pull request, or closes the pull request to reject it. | The merge or the closed review |
| `intent/<slug>/spec.md` | The product owner merges its pull request, or closes the pull request to reject it. | The merge or the closed review |
| `intent/<slug>/plan.md` | The engineer approves the plan in plan mode, and the agent commits `plan.md`. | The `plan.md` commit |

A grant skips the question that the hook asks in the chat. A team can write grants with the TypeScript CLI (`bin/friday-sdlc.ts`) or with the POSIX shell script in `plugins/sdlc/examples/scripts/`:

- `npx github:next-friday/friday-plugin grant ticket <id>` and `grant release <sha>` run on macOS, Linux, and Windows PowerShell.
- `sdlc-grant.sh` runs on macOS, Linux, and WSL.

Both write the grant to `.git/sdlc-grant.json`, so a new grant needs no editor restart.
A cloud session cannot read that file. There, the person answers the prompt, or sets a variable, as [install.md](install.md#use-the-plugin-in-a-cloud-session) says.
A grant expires after a short time. A ticket grant covers one branch, and a release grant covers one commit.

## Top 8 hook blocks and fixes

Each hook block prints `Problem:`, `Fix:`, and `Retry:`. Never disable hooks or pass `--no-verify`.

| Block message you see | Why it happened | Fix |
| --- | --- | --- |
| `has no intent/<branch>/plan.md`, `has no intent.md`, or `has no spec.md` | An earlier file of the change is missing. | Run `/sdlc:intent` on the branch, then `/sdlc:spec`, then `/sdlc:plan`. For a small bug fix, tell the agent so and run `/sdlc:plan`. |
| `Files under intent/<slug>/ live on the branch` or `HEAD is detached` | Your git branch name does not match `<slug>`. | Run `git switch <slug>`, or `git switch -c <slug>` if the branch does not exist. |
| `plan.md is not committed` or `is not accepted` | The previous artifact is not in local `HEAD` yet. | For an intent or spec, the product owner merges its pull request, and the agent runs `git fetch origin`. For a plan, the engineer approves it in plan mode, and the agent commits `plan.md`. |
| `These paths are not under Files that change` | The agent tried to commit a non-test file not listed in `plan.md`. | Confirm in chat that the file belongs in scope, then ask the agent to add the path under `## Files that change` in `plan.md` and stage `plan.md` in the same commit. A path that fixes a bug in the same screen or flow needs no agreement. |
| `changes or removes the Check command` | A commit edits the `- Check:` line that gates each push. | The prompt shows the old and the new command. The repository owner approves the prompt, or denies it. |
| `bands.yaml is not committed` | A runbook runs before `bands.yaml` is in `HEAD`. | The service owner commits `bands.yaml` with `chore(bands): add bands`. |
| `is the failing test that a test(...) commit added`, or `These paths are failing tests` | The agent wants to change a test frozen during a fix. | Approve the prompt only when the test itself is wrong. Otherwise deny it, and the agent fixes the product code. A change that only adds whole new tests to the file brings no prompt. |
| `delete or rename failing tests` | The commit removes a test frozen during a fix. | Restore the test, and fix the product code. |
| `fixes the incident` | The agent wants to change a committed test on an `incidents/<slug>.md` branch. | The incident commander approves the prompt only when the test itself is wrong. |
| `The commit has no -m message`, `The header does not have the form`, or `The subject` | The commit hook requires inline `-m "type(scope): subject"` with a lowercase subject of 50 characters or fewer, no trailing period, and no `!`. | Commit with `-m "<type>(<scope>): <short lowercase subject>"`. Allowed types: `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, `wip`. |

For the complete block table, see [skills/install/references/customer.md](../skills/install/references/customer.md) or [hooks.md](hooks.md).
