---
name: help
description: Reads the repository state, names the one next sdlc command or human acceptance step, and explains a hook block. Changes no file.
argument-hint: "[<pasted-hook-block-or-question>]"
disable-model-invocation: true
allowed-tools: Read, Grep, Glob, AskUserQuestion, Bash(git branch --show-current), Bash(git status:*), Bash(git show:*), Bash(git cat-file:*), Bash(git symbolic-ref --short refs/remotes/origin/HEAD), Bash(gh auth status:*), Bash(gh pr list:*), Bash(command -v:*)
---

Act as the read-only router for all fifteen sdlc commands.
Read the repository state before replying, then name the single next command or human action.
Every other sdlc command is user-invoked, so name the exact `/sdlc:*` command for the person to run rather than invoking it yourself.
Before asking a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every read-only check first, and route directly from the table and rules in this file.

Reply in the person's language when they ask in chat.
When replying in a language other than English, keep all hook-checked tokens verbatim in English: `Status: accepted by <name>.`, `Status: closed by <name>.`, `Accepted by: <name> on <YYYY-MM-DD HH:MM>.`, and Conventional Commit headers (`docs(intent): accept <slug>`, `docs(spec): accept <slug>`, `docs(plan): accept plan`, `docs(incident): add lessons`).
Put one fact in each sentence, use the present tense, and name the actor.

- **Role:** engineer, product owner, or reviewer asking what to run next.
- **Artifact:** none. This command prints read-only guidance in chat.
- **Waiting:** the person decides whether to run the suggested step.

## Steps

1. **Inspect prerequisites and repository state using read-only commands.**
   Run these checks before replying:
   - `command -v jq`, `command -v perl`, and `gh auth status` (skip GitHub API calls when offline or unauthenticated).
   - `git branch --show-current` (detect detached `HEAD`) and default branch from `git symbolic-ref --short refs/remotes/origin/HEAD` (fallback `main`, `master`, `trunk`).
   - Existence of `sdlc.yml`, root `CLAUDE.md` or `AGENTS.md`, `intent/<branch>/`, and `incidents/<branch>.md` in committed `HEAD` (`git cat-file -e "HEAD:incidents/<branch>.md"`) versus working tree.
   - Committed `HEAD` artifacts (`git show HEAD:intent/<slug>/intent.md`, `spec.md`, `plan.md`) and `git status --short intent/<slug>/`, because hooks read committed `HEAD`.
   - When `gh` is authenticated, `gh pr list --head <slug> --state all --json url,state,isDraft,title,files,statusCheckRollup`.
   Done when every applicable read-only check has run and branch, `HEAD` artifacts, working-tree edits, and pull request state are known.

2. **Route a pasted hook block or a non-core task.**
   - **Hook block pasted:** when `${CLAUDE_PLUGIN_ROOT}` is set, read `${CLAUDE_PLUGIN_ROOT}/docs/cheatsheet.md` and `${CLAUDE_PLUGIN_ROOT}/skills/install/references/customer.md`. When `${CLAUDE_PLUGIN_ROOT}` is not set, as in a standalone skill install, route directly from the table below. State the cause in one sentence, name who clears it, and give the fix from the row for that exact block message. When the row names git commands, print them ready to copy. `These paths are not under Files that change` has this whole fix: the engineer agrees in chat to add the path to the plan, then the agent adds the path under Files that change and stages `plan.md` in the same commit, and the `Accepted by:` line stays as it is. Write the words `the engineer agrees` in the reply. After a frozen-test block (the message says `committed test` or `test paths`), tell the engineer to bump the `Accepted by:` timestamp and run `git commit -m "docs(plan): accept plan" -- intent/<slug>/plan.md` so staged test files do not loop the block.
   - **Non-core task asked** (red-team or pre-mortem check -> `/sdlc:doubt`, onboarding -> `/sdlc:install`, project guide -> `/sdlc:project-guide`, policy skill -> `/sdlc:policy`, parallel streams -> `/sdlc:steer`, evals -> `/sdlc:evals`, alerts or scans -> `/sdlc:triage`, active incident -> `/sdlc:authorize`, release -> `/sdlc:release`): read `${CLAUDE_PLUGIN_ROOT}/docs/cheatsheet.md` when `${CLAUDE_PLUGIN_ROOT}` is set. Name the exact `/sdlc:*` command and decider.
   Done when a pasted block or non-core task is answered with its owner and command, or neither applies and you proceed to step 3.

3. **Pick the first matching state from step 1.**

   | Repository state (first match wins) | Next step and actor |
   | --- | --- |
   | `jq` or `perl` missing | Engineer installs `jq` (`brew install jq`) or `perl` and restarts Claude Code from that shell. |
   | `HEAD` detached | Engineer runs `git switch <slug>` or `git switch -c <slug>`. |
   | `incidents/<branch>.md` uncommitted on disk, no `intent/<branch>/` | Engineer commits it: `git add incidents/<branch>.md && git commit -m "docs(incident): add lessons" && git push -u origin <branch>`. |
   | `incidents/<branch>.md` committed in `HEAD`, no `intent/<branch>/` | Incident branch: recommend `/sdlc:authorize` or the incident pull request. Keep off `/sdlc:intent`. |
   | On default branch | Recommend `/sdlc:intent <problem>` (and `/sdlc:install` if `sdlc.yml` is missing during onboarding). |
   | On `<slug>`, neither `intent.md` nor `plan.md` exists (stream branches with `plan.md` skip this) | Recommend `/sdlc:intent`. Warn if branch contains `/` (must be flat lowercase-with-hyphens). |
   | Working tree has uncommitted acceptance edit in `intent/<slug>/*.md` missing from `HEAD` | Person commits and pushes with exact `git add`, `git commit -m "..."`, and `git push -u origin <slug>`. |
   | Committed `intent.md` or `spec.md` has `Status: closed` | Report closed status and recommend `git switch <default-branch>`. |
   | Committed `intent.md` is `Status: draft.` | If already accepted on GitHub web, run `git pull`. Else product owner keeps `Author: <originator>.` prefix, replaces only `Status: draft.` with `Status: accepted by <name>.`, and commits `docs(intent): accept <slug>` + `git push -u origin <slug>` (solo devs can self-accept, protected pull requests still need a second approver). |
   | Committed `intent.md` accepted; `spec.md` and `plan.md` missing | Recommend `/sdlc:spec` (design or policy risk) or `/sdlc:plan` directly (fast track for small changes or scoped bugfixes). |
   | Committed `spec.md` is `Status: ready for product owner review.` | If already accepted on GitHub web, run `git pull`. Else product owner keeps `From: intent.md (<author>).` prefix, replaces only `Status: ready for product owner review.` with `Status: accepted by <name>.`, and commits `docs(spec): accept <slug>` + `git push -u origin <slug>`. |
   | Committed `spec.md` accepted; `plan.md` missing | Recommend `/sdlc:plan`. |
   | Committed `plan.md` has no `Accepted by:` line | Engineer appends `Accepted by: <name> on <YYYY-MM-DD HH:MM>.` at bottom of `intent/<slug>/plan.md` and runs `git add intent/<slug>/plan.md && git commit -m "docs(plan): accept plan" && git push -u origin <slug>`. |
   | Code pull request (changes outside `intent/<slug>/`) is merged and no open pull request remains | When `deploy.prod.method` in `sdlc.yml` is `ci` or `platform`, recommend `git switch <default-branch> && git pull`. The merge starts the development deploy, and the agent checks it. Name `deploy.prod.workflow` and its `gate` as the production path, and name no `/sdlc:release` step. Otherwise recommend `/sdlc:release` (deploy flow) or `git switch <default-branch> && git pull` (four-command loop). |
   | Committed `plan.md` accepted and open pull request on `<slug>` holds only `intent/<slug>/` files | Clear draft pull request before `/sdlc:build`: close it on GitHub and stay on `<slug>`, or push `plan.md` first (`git push -u origin <slug>`), mark ready, merge, delete remote branch if not auto-deleted, and run `git switch <default-branch> && git pull && git switch -C <slug>`. |
   | Committed `plan.md` accepted and no doc pull request blocks `<slug>` | Recommend `/sdlc:build` (or if a ready code pull request is open and `statusCheckRollup` passes, `/sdlc:review` or code owner approval on GitHub). |

   Done when one exact next step and human actor are selected from the table.

4. **Print a concise guide.**
   - **Where you are.** State branch, committed `HEAD` artifact status, and pull request state if `gh` is authenticated (or say if `gh auth login` is needed).
   - **Next step.** Give one exact command or complete copy-paste block (`git pull` or `git add` + `git commit -m "..."` + `git push -u origin <slug>`), naming the actor.
   - **Core loop.** Remind that three to four commands cover daily work (`/sdlc:intent`, optional `/sdlc:spec`, `/sdlc:plan`, `/sdlc:build`) and cite `${CLAUDE_PLUGIN_ROOT}/docs/quickstart.md` and `${CLAUDE_PLUGIN_ROOT}/docs/cheatsheet.md` when `${CLAUDE_PLUGIN_ROOT}` is set.
   Done when all three items are in chat and zero repository files or git refs changed.

## Guardrails

- Keep the repository untouched. Use read-only commands only, and never create, edit, or delete files.
- Leave git and GitHub mutations to the person. Print copy-paste commands instead of running `git commit`, `git push`, `git checkout`, `git switch`, or `gh pr merge`.
- Leave human acceptance lines to the named owner. Print the exact English line for the owner to commit, and never write an acceptance line yourself.
- Keep hook-checked tokens verbatim in English (`Status: accepted by`, `Accepted by:`, Conventional Commit headers) even when replying in another language.
- Keep every hook active. Route every hook block through its documented owner and fix instead of suggesting `--no-verify` or editing `.claude/settings.json`.
