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
- When `deploy.dev` declares a `command` or `workflow`, run that command or watch that workflow.
- Otherwise run the `Deploy dev:` command under Commands in `CLAUDE.md` or `AGENTS.md`, whichever exists at the root.

When neither `sdlc.yml` nor the repo project guide names a development deploy path, stop before the production gate and name the missing `Deploy dev:` line.
Rollback is one command, listed as `Rollback:` under Commands in `CLAUDE.md` or `AGENTS.md`.
The release manager rehearses that command in staging before each production release.
The release manager records the command, its timestamp, and its output in the release runbook.
Show the diff, the check, and the rollback command in the chat.

1. Read the merged pull request with `gh pr view <number> --comments`.
   When the pull request is not merged, stop and say so in the chat.
   Show its review findings and its checks.
   When the pull request has no review findings, stop and name `/sdlc:review`.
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
   Tell the release manager to rehearse it in staging before production. Require the command, its timestamp, and its output in the release runbook.
   Leave execution of that command to the release manager.
   Done when the rollback command and the rehearsal request are in the chat, or you stop and say the rollback is missing.
4. Stop before production.
   Read the merged commit SHA with `gh pr view <number> --json mergeCommit --jq .mergeCommit.oid`, and verify that local `git rev-parse HEAD` matches that SHA on the default branch. When local `HEAD` differs, stop and tell the release manager to pull or check out the merged commit first.
   Post a release audit summary comment on the merged pull request.
   The comment names the merged commit SHA, the checks, the development deploy result, and the rollback command.
   Write the comment to a new file outside the repository with the Write tool, then run `gh pr comment <number> --body-file <path>`.
   The hooks read a heredoc body as commands.
   Show the verified commit SHA in the chat.
   Tell the release manager to grant that commit in their own terminal without restarting Claude Code (`npx github:next-friday/friday-plugin grant release <sha>`, or, when `${CLAUDE_PLUGIN_ROOT}` is set, `sh "${CLAUDE_PLUGIN_ROOT}/examples/scripts/sdlc-grant.sh" release <sha>`), or export `RELEASE_APPROVAL=<sha>` in the shell that starts the editor.
   Otherwise, tell the release manager to run the production deploy in their own terminal.
   Leave `RELEASE_APPROVAL` for the release manager to set, and never set it yourself.
   The production hook blocks any command containing `prod`, `production`, or the prod command or workflow declared in `sdlc.yml` until `RELEASE_APPROVAL` matches that commit.
   A deploy naming none of those passes the hook.
   The MCP production hook applies the same rule to a production MCP release tool.
   The release manager confirms the target of each deploy before the command runs.
   Say that no other command runs next for this change, and that the release manager runs the production deploy.
   Done when you have stopped, the verified merged commit SHA is in the chat and on the pull request, and the release manager has confirmed the production target in the chat.

- **Role:** release manager.
- **Artifact:** the pull request's findings and checks, the diff, the check, the development deploy output, and the production gate.
- **Waiting:** the release manager, until they authorize production.
