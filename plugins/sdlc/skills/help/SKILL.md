---
name: help
description: Reads the repository state, names the one next sdlc command or human acceptance step, and explains a hook block. Changes no file.
argument-hint: "[<pasted-hook-block-or-question>]"
disable-model-invocation: true
allowed-tools: Read, Grep, Glob, AskUserQuestion, Bash(git branch --show-current), Bash(git status:*), Bash(git show:*), Bash(git cat-file:*), Bash(git symbolic-ref --short refs/remotes/origin/HEAD), Bash(gh auth status:*), Bash(gh pr list:*), Bash(command -v:*)
---

Act as the read-only router for all fifteen sdlc commands.
Read the repository state before replying, then name the single next command or human action.
Name the exact `/sdlc:*` command for the person to start, and do not invoke it yourself.
Before asking a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every read-only check first, and route directly from the table and rules in this file.

Reply in the person's language when they ask in chat.
When you reply in another language, keep these Conventional Commit headers in English, because the hooks check them: `docs(intent): add <slug>`, `docs(spec): add <slug>`, `docs(plan): add <slug> plan`, and `docs(incident): add lessons`.
Put one fact in each sentence, use the present tense, and name the actor.

- **Role:** engineer, product owner, or reviewer asking what to run next.
- **Artifact:** none. This command prints read-only guidance in chat.
- **Waiting:** the person decides whether to run the suggested step.

## Steps

1. **Inspect prerequisites and repository state using read-only commands.**
   Run these checks before replying:
   - Run `command -v jq`, `command -v perl`, and `gh auth status`. Skip the GitHub API calls when the machine is offline or `gh` is not signed in.
   - Run `git branch --show-current`. An empty answer means a detached `HEAD`. Read the default branch from `git symbolic-ref --short refs/remotes/origin/HEAD`, then fall back to `main`, `master`, or `trunk`.
   - Check whether `sdlc.yml`, the root `CLAUDE.md` or `AGENTS.md`, `intent/<branch>/`, and `incidents/<branch>.md` exist in committed `HEAD`, for example with `git cat-file -e "HEAD:incidents/<branch>.md"`. Check the same paths in the working tree.
   - Read `intent.md`, `spec.md`, and `plan.md` from committed `HEAD`, for example with `git show HEAD:intent/<slug>/intent.md`, because the hooks read committed `HEAD`. Run `git status --short intent/<slug>/` for the uncommitted edits.
   - When `gh` is signed in, run `gh pr list --head <slug> --state all --json url,state,isDraft,title,files,statusCheckRollup`.
   Done when every applicable read-only check has run and branch, `HEAD` artifacts, working-tree edits, and pull request state are known.

2. **Route a pasted hook block or a non-core task.**
   - **Hook block pasted:** when `${CLAUDE_PLUGIN_ROOT}` is set, read `${CLAUDE_PLUGIN_ROOT}/docs/cheatsheet.md` and `${CLAUDE_PLUGIN_ROOT}/skills/install/references/customer.md`. When `${CLAUDE_PLUGIN_ROOT}` is not set, as in a standalone skill install, route directly from the table below. State the cause in one sentence, name who clears it, and give the fix from the row for that exact block message. The block message carries its own `Fix:` line, so repeat that line. For `These paths are not under Files that change`, write the words `the engineer agrees`.
   - **Non-core task asked:** read `${CLAUDE_PLUGIN_ROOT}/docs/cheatsheet.md` when `${CLAUDE_PLUGIN_ROOT}` is set. Name the exact `/sdlc:*` command from this list and the person who decides:
     - `/sdlc:doubt` for a red-team or pre-mortem check.
     - `/sdlc:install` for onboarding.
     - `/sdlc:project-guide` for the project guide.
     - `/sdlc:policy` for a policy skill.
     - `/sdlc:steer` for parallel streams.
     - `/sdlc:evals` for evals.
     - `/sdlc:triage` for an alert or a scan.
     - `/sdlc:authorize` for an active incident.
     - `/sdlc:release` for a release.
   Done when a pasted block or non-core task is answered with its owner and command, or neither applies and you proceed to step 3.

3. **Pick the first matching state from step 1.**

   | Repository state (first match wins) | Next step and actor |
   | --- | --- |
   | `jq` or `perl` missing | Engineer installs `jq` (`brew install jq`) or `perl` and restarts Claude Code from that shell. |
   | `HEAD` detached | Ask the person for the slug. The next `/sdlc:` command runs `git switch <slug>`. |
   | `incidents/<branch>.md` on disk or in `HEAD`, no `intent/<branch>/` | Incident branch: recommend `/sdlc:authorize` or the incident pull request. Keep off `/sdlc:intent`. |
   | On default branch | Recommend `/sdlc:intent <idea>` (and `/sdlc:install` if `sdlc.yml` is missing during onboarding). |
   | On `<slug>`, neither `intent.md` nor `plan.md` exists (a stream branch `<slug>-<stream>` of an accepted `intent/<slug>/plan.md` skips this) | Recommend `/sdlc:intent`, or `/sdlc:plan` when the person calls the change a small bug fix. Warn if branch contains `/` (must be flat lowercase-with-hyphens). |
   | The pull request of `intent.md` or `spec.md` is closed without a merge | Report that the product owner closed it, and recommend `git switch <default-branch>`. |
   | `intent.md` is committed on `<slug>` and not on the default branch | The product owner merges the pull request of `intent.md` to accept it, or closes it to reject it. After the merge, the next command runs `git fetch origin && git switch <slug> && git merge origin/<default-branch>` itself. |
   | `intent.md` is on the default branch; `spec.md` and `plan.md` missing | Recommend `/sdlc:spec`. |
   | `spec.md` is committed on `<slug>` and not on the default branch | The product owner merges the pull request of `spec.md` to accept it, or closes it to reject it. After the merge, the next command runs `git fetch origin && git switch <slug> && git merge origin/<default-branch>` itself. |
   | `spec.md` is on the default branch; `plan.md` missing | Recommend `/sdlc:plan`. |
   | `plan.md` is written and not committed | The engineer approves the plan in plan mode, then the agent commits `plan.md`. |
   | Code pull request (changes outside `intent/<slug>/`) is merged and no open pull request remains | When `deploy.prod.method` in `sdlc.yml` is `ci` or `platform`, recommend `git switch <default-branch> && git pull`. The merge starts the development deploy, and the agent checks it. Name `deploy.prod.workflow` and its `gate` as the production path, and name no `/sdlc:release` step. Otherwise recommend `/sdlc:release` (deploy flow) or `git switch <default-branch> && git pull` (four-command loop). |
   | `plan.md` committed | Recommend `/sdlc:build` (or if a ready code pull request is open and `statusCheckRollup` passes, `/sdlc:review` or code owner approval on GitHub). |

   Done when one exact next step and human actor are selected from the table.

4. **Print these two items, in this order.**
   - **Next step.** The reply starts with `You need to <one action>` when the person acts, or `You do not need to do anything now. <name> <does what>.` when another person acts. Put no heading or label before that sentence. Write the whole reply in the language that the person writes, with words that are natural in that language. That includes the words of these two forms, so a reply in another language holds no `You need to`. Give one exact command or one complete script, alone in a code block so that the app shows a copy button, and name the person who runs it. A git step that the next command runs is not a step for the person.
   - **Where you are.** State the branch and the current stage in one line. State the pull request state when `gh` is signed in. Name `gh auth login` only when the next step depends on that state.
   Name the core loop or the documents only when the person asks about them.
   Done when both items are in the chat and no repository file or git ref has changed.

## Guardrails

- Keep the repository untouched. Use read-only commands only, and never create, edit, or delete files.
- Leave merges, approvals, and `grant` to the person. Name the next command, which runs the other git steps itself, such as `git fetch` and `git switch`.
- Leave acceptance to the named owner. The engineer accepts a plan in plan mode.
- Keep every hook active. Route every hook block through its documented owner and fix instead of suggesting `--no-verify` or editing `.claude/settings.json`.
