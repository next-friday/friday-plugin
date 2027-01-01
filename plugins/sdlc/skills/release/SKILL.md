---
name: release
description: Deploys to development, prepares the release, and stops for the release manager to authorize production.
argument-hint: "[<pr-number>]"
disable-model-invocation: true
---

Prepare the release.
The release manager authorizes production.
Wait for the release manager before production.
Keep the release summary in the chat. Write no release file.

Write every artifact in English.
Put one fact in each sentence.
Use the present tense.
Name the actor.
Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.

The agent deploys to development.
Check `deploy.dev` in `sdlc.yml` at the repo root first:

- When `deploy.dev.method` is `platform` or `ci`, verify the automatic development deploy run and show its status and URL in the chat.
- When `deploy.dev` declares a `command` or `workflow`, run that command or watch that workflow. When the value still holds a placeholder in angle brackets, stop and name the `deploy.dev` line.
- Otherwise run the `Deploy dev:` command under Commands in `CLAUDE.md` or `AGENTS.md`, whichever exists at the root.

When neither `sdlc.yml` nor the repo project guide names a development deploy path, stop before the production gate and name the missing `Deploy dev:` line.
Rollback is one command, listed as `Rollback:` under Commands in `CLAUDE.md` or `AGENTS.md`.
Rehearse that command in staging when a staging environment exists and the command changed since its last rehearsal, and record the command, its timestamp, and its output in the release runbook.
Show the diff, the check, and the rollback command in the chat.

1. Read the merged pull request with `gh pr view <number> --comments`.
   When the pull request is not merged, stop and say so in the chat.
   Show its review findings and its checks. When it has no finding, say `Review findings: none`.
   Show the diff.
   Show the check.
   Done when the pull request's findings and checks, the diff, and the check are in the chat.
2. Deploy to development using `deploy.dev` in `sdlc.yml`, or the `Deploy dev:` command from `CLAUDE.md` or `AGENTS.md`.
   Show the deploy output or platform deploy status in the chat.
   Done when the output or status is in the chat, or you have stopped before the production gate and named the missing `Deploy dev:` line.
3. Read the `Rollback:` command in `CLAUDE.md` or `AGENTS.md`.
   When that line names no command, or still holds a placeholder in angle brackets, stop.
   Tell the release manager that the release has no rollback.
   Show that command in the chat.
   When staging exists and the command changed since its last rehearsal, run it in staging yourself and record it in the release runbook.
   Done when the rollback command is in the chat, or you stop and say the rollback is missing.
4. Stop before production until the release manager says go.
   Read the merged commit SHA with `gh pr view <number> --json mergeCommit --jq .mergeCommit.oid`, and verify that local `git rev-parse HEAD` matches that SHA on the default branch. When local `HEAD` differs, run `git fetch origin && git switch <default-branch> && git pull --ff-only`. Stop only on a dirty tree or a branch that cannot fast-forward.
   Post a release audit summary comment on the merged pull request.
   The comment names the merged commit SHA, the checks, the development deploy result, and the rollback command.
   Write the comment to a new file outside the repository with the Write tool, then run `gh pr comment <number> --body-file <path>`.
   The hooks read a heredoc body as commands.
   Show the verified commit SHA in the chat.
   Ask the release manager for go, with the one command they run in their own terminal, alone in a code block: `npx github:next-friday/friday-plugin grant release <sha>`.
   When `CLAUDE_CODE_REMOTE` is `true`, give the steps under Grants in `${CLAUDE_PLUGIN_ROOT}/references/cloud.md` in place of that command.
   After the go, run the production deploy yourself. Before you run it, run `npx github:next-friday/friday-plugin grant status` yourself. In a cloud session, read `RELEASE_APPROVAL` in place of that command. Run the action only when the release grant names that exact SHA, or `RELEASE_APPROVAL` in your environment equals it. Otherwise say that the grant is missing, and wait.
   Leave `RELEASE_APPROVAL` for the release manager to set, and never set it yourself.
   The production hook asks the person before the prod command or workflow that `sdlc.yml` declares, until a release grant or `RELEASE_APPROVAL` names that commit.
   Any other deploy command passes the hook, even when it says `prod`.
   The MCP production hook asks the same way before a release tool whose name or input says `prod` or `production`.
   The release manager confirms the target of each deploy before the command runs.
   Done when the production deploy has run after the go, or you wait for the grant with the verified merged commit SHA in the chat and on the pull request.

- **Role:** release manager.
- **Artifact:** the pull request's findings and checks, the diff, the check, the development deploy output, and the production gate.
- **Waiting:** the release manager, until they authorize production.
