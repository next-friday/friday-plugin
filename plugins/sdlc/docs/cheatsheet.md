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
  PA --> B["4. /sdlc:build (code, tests, and new code pull request)"]
  B --> R["5. /sdlc:review (code owner approves)"]
  R --> D["6. /sdlc:release (dev deploy and production gate)"]
```

Start with Steps 1 through 4, or Steps 1, 3, and 4 for a fix that restores agreed behavior with no design or policy decision open.
Steps 5 and 6 are optional if your team reviews directly on GitHub and deploys through its own pipeline.

## What to run next

| Situation | Command to run | Who decides next |
| --- | --- | --- |
| Unsure what to run next, or hit a hook block | `/sdlc:help` | None (read-only guide) |
| Red-team an intent, spec, plan, or diff for hidden assumptions and failure modes | `/sdlc:doubt` | Named owner resolves blocking findings |
| Start a new feature | `/sdlc:intent` | Product owner accepts `intent.md` |
| Start a fix that restores agreed behavior with no design or policy decision open | `/sdlc:intent`, accept `intent.md`, skip spec, run `/sdlc:plan` | Product owner accepts `intent.md`, engineer accepts `plan.md` |
| Start a change that users do not see, such as a CI, dependency, config, or tooling change | `/sdlc:plan` | Engineer accepts `plan.md` |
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

The agent drafts artifacts. A person records each acceptance.
Keep artifact headings and commit headers in English even when chatting in another language.

| Artifact | How the person accepts it | Record |
| --- | --- | --- |
| `intent/<slug>/intent.md` | The product owner merges its pull request, or closes the pull request to reject it. | The merge or the closed review |
| `intent/<slug>/spec.md` | The product owner merges its pull request, or closes the pull request to reject it. | The merge or the closed review |
| `intent/<slug>/plan.md` | The engineer approves the plan in plan mode, and the agent commits `plan.md`. | The `plan.md` commit |

To avoid manual editing mistakes, teams can use the TypeScript CLI (`bin/friday-sdlc.ts`) or the POSIX shell scripts under `plugins/sdlc/examples/`:

- `npx github:next-friday/friday-plugin grant ticket|release` runs natively on macOS, Linux, and Windows PowerShell.
- `scripts/sdlc-grant.sh` writes short-lived, branch-scoped `CHANGE_TICKET` and SHA-scoped `RELEASE_APPROVAL` grants to `.git/sdlc-grant.json` so you never need to restart your editor during an incident.

## Top 8 hook blocks and fixes

Hooks protect the workflow and print `Problem:`, `Fix:`, and `Retry:`. Never disable hooks or pass `--no-verify`.

| Block message you see | Why it happened | Exact fix |
| --- | --- | --- |
| `has no intent/<branch>/plan.md` | You edited or committed code on a branch with no `intent/<branch>/plan.md`. | Run `/sdlc:intent` on the branch for a feature or a bug that users see. Run `/sdlc:plan` only for a change that users do not see, such as a CI, dependency, config, or tooling change. |
| `Files under intent/<slug>/ live on the branch` or `HEAD is detached` | Your git branch name does not match `<slug>`. | Run `git switch <slug>`, or `git switch -c <slug>` if the branch does not exist. |
| `plan.md is not committed` or `is not accepted` | The previous artifact is not in local `HEAD` yet. | For an intent or spec, the product owner merges its pull request, and the agent runs `git fetch origin`. For a plan, the engineer approves it in plan mode, and the agent commits `plan.md`. |
| `These paths are not under Files that change` | The agent tried to commit a non-test file not listed in `plan.md`. | Confirm in chat that the file belongs in scope, then ask the agent to add the path under `## Files that change` in `plan.md` and stage `plan.md` in the same commit. |
| `changes or removes the Check command` | A commit edits the `- Check:` line that gates each push. | Unstage the file. The repository owner changes the line and commits it in their own terminal. |
| `bands.yaml is not committed` | A runbook runs before `bands.yaml` is in `HEAD`. | The service owner commits `bands.yaml` with `chore(bands): add bands`. |
| `is the failing test that a test(...) commit added` or `fixes the incident` | The agent tried to modify a test frozen during a fix. | Fix the product code. When the test itself is wrong, the engineer edits it. On an `incidents/<slug>.md` branch, escalate to the incident commander. |
| `The commit has no -m message`, `The header does not have the form`, or `The subject` | The commit hook requires inline `-m "type(scope): subject"` with a lowercase subject of 50 characters or fewer, no trailing period, and no `!`. | Commit with `-m "<type>(<scope>): <short lowercase subject>"`. Allowed types: `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, `wip`. |

For the complete block table, see [skills/install/references/customer.md](../skills/install/references/customer.md) or [hooks.md](hooks.md).
