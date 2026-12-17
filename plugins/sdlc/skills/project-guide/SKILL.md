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
Each command names an example of healthy output.
The hook rewrites the file to the headings below, in English.

```markdown
# <repo>

## Commands

- Build: <command> (healthy output: <example>)
- Test: <command> (healthy output: <example>)
- Lint: <command> (healthy output: <example>)
- Check: <one command that runs Build, Test, and Lint, and exits non-zero when any of them fails> (healthy output: <example>)
- Run: <command that starts the app> (healthy output: <example>)
- Deploy dev: <command that deploys to development> (healthy output: <example>)
- Rollback: <one rehearsed command that rolls back production> (healthy output: <example>)

## Conventions

## Architecture

## Things Claude gets wrong

## Verifying your work

Run Check before reporting any task complete, and paste the output.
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
   Cut the file to what a new joiner needs on day one.
   Run only Build, Test, Lint, and Check.
   Copy one line of the healthy output of Build, Test, Lint, and Check.
   Ask the code owner for one line of healthy output for Run, Deploy dev, and Rollback, and write it after each command.
   Done when the single root file matches the headings above, the repo commands, and the healthy output of each command.
2. On the default branch, create a branch first, for example `git switch -c project-guide`.
   Commit the change on that branch with the header `docs(guide): <subject>`, push it, and open it as a pull request. Write its body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`, and keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Type, Breaking change, Issue, Test plan, Checklist, Artifacts, Proof, Risks, Review, and Next in order.
   Done when the pull request is open.
3. Read `${CLAUDE_PLUGIN_ROOT}/references/keep-pr-green.md` and follow it. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch checks until green (stopping after three failed rounds), reply to every review thread, escalate security or high-severity findings to the tech lead, policy or area-of-concern findings to the policy owner even when tagged `Important` or high severity, a security, privacy, auth, billing, data, or migration finding that is also on policy or an area of concern to the tech lead, and scope changes to the product owner, and never merge or approve the pull request.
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
