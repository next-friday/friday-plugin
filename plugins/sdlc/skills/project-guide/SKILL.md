---
name: project-guide
description: Drafts the root CLAUDE.md or AGENTS.md and stops for a code owner to approve it.
argument-hint: "[CLAUDE.md|AGENTS.md]"
disable-model-invocation: true
---

Draft `CLAUDE.md` or `AGENTS.md`.
The code owner approves it in pull-request review.
The draft reaches the code owner as a pull request.
The draft stays off the base branch until the code owner approves it.
Later sessions read this file at the start.
Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.

Write every artifact in English.
Put one fact in each sentence.
Use the present tense.
Name the actor.
Keep the headings below in this order.

The file is `CLAUDE.md` or `AGENTS.md` at the repo root.
Keep it under a page.
Build, Test, and Lint each name an example of healthy output. Check is optional.
Run, Deploy dev, and Rollback are optional. Write them only when the repository has them.
The hook rewrites a new file to the headings below, in English.
The hook leaves a file that already has text alone, so add each missing heading and command line yourself.

```markdown
# <repo>

## Commands

- Build: <command> (healthy output: <example>)
- Test: <command> (healthy output: <example>)
- Lint: <command> (healthy output: <example>)
- Check: <one command that runs Build, Test, and Lint, and exits non-zero when any of them fails> (optional)
- Run: <command that starts the app> (optional)
- Deploy dev: <command that deploys to development> (optional)
- Rollback: <one rehearsed command that rolls back production> (optional)

## Conventions

## Architecture

## Things Claude gets wrong

## Verifying your work

While you work, run only the tests for the part you change.
Before reporting any task complete, run the Check command one time, and paste the output. When the session note names `verify.sh`, run it through that script. With no Check command, run the Test command.
If a test fails, fix the code, not the test.
Never skip or delete a failing test.
```

When the same mistake happens a second time, add one line under Things Claude gets wrong.

1. Pick one root guide file before you write.
   - When `CLAUDE.md` exists at the root, edit `CLAUDE.md` in place.
   - When `CLAUDE.md` is missing and `AGENTS.md` exists at the root, edit `AGENTS.md` in place.
   - When neither exists, ask the code owner whether to create `CLAUDE.md` or `AGENTS.md`.
   Edit only that single root file, and keep all guide content in it.
   Leave the other filename absent, and write no `@AGENTS.md` or `@CLAUDE.md` pointer file.
   In Claude Code, when you create `CLAUDE.md`, you may run `/init` and cut the result to the headings above.
   When you create `AGENTS.md`, write the file from the headings above.
   When the file already has text, compare each line with the code. Correct each line that the code no longer matches, and delete each line about a thing that no longer exists.
   Cut the file to what a new joiner needs on day one.
   Run only Build, Test, Lint, and Check when it exists.
   Copy one line of the healthy output of Build, Test, and Lint.
   Write Run, Deploy dev, and Rollback only when the repository already has those commands.
   Conventions and Things Claude gets wrong hold knowledge that the code does not show.
   Draft both from the code, the git history, and the review comments first. Then ask the engineer who knows the codebase which mistake is missing, as `ask.md` says.
   Done when the single root file matches the headings above, the repo commands, and the healthy output of Build, Test, and Lint.
2. On the default branch, create a branch first, for example `git switch -c project-guide`.
   Commit the change on that branch with the header `docs(guide): <subject>`, push it, and open it as a pull request. Write its body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`, and keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Proof, Risks, Known bugs, Review, and Next in order.
   Done when the pull request is open.
3. Read `${CLAUDE_PLUGIN_ROOT}/references/pull-request-checks.md` and follow it. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch checks until green, reply to every review thread, and never merge or approve the pull request.
   Done when that file's last step is done, or you have stopped where it says to stop.
4. Stop.
   Put the pull request URL in the chat, and name the code owner who approves it.
   Done when you have stopped, the pull request URL is in the chat, and the pull request waits for the code owner.
5. The code owner's review on the pull request is the record.
   An approval records approved, and a request for changes records a send-back.
   After a send-back, correct the file, push, and go to step 3.
   Done when the pull request shows an approval, or the send-back is pushed.

- **Role:** code owner.
- **Artifact:** `CLAUDE.md` or `AGENTS.md` and whether a code owner has approved it.
- **Waiting:** the code owner, until they approve the pull request.
