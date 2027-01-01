---
name: intent
description: Drafts intent.md with the originator and stops for the product owner to merge or close its pull request. Use before you write intent.md.
argument-hint: "<idea>"
---

Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.
Ask in the originator's language.
Read what the originator already wrote, in their own words. No formal language is required.
Brainstorm with the originator until the idea is concrete.
Ask the questions that an analyst asks, one at a time, about each point that is still in doubt:

- **Problem.** What does the originator want, and what is missing today?
- **Success.** What does better look like, and how does the originator see that it works?
- **Users.** Who is affected, and who else needs it?
- **Scope.** What stays out of this change?
- **Constraints.** What limits apply, such as data, access, cost, or a date?

A point is settled when the originator states it, or when the repository proves it.
Find the affected systems in the repository yourself.
Shape each question around this idea. For a claim status page, ask whether loss adjusters see it too, not "who are the users?".
Write what stays out of scope under Constraints.

These questions ask for the outcome the originator wants.
A new capability is not a bug. Name it as the capability to add, such as `Add a LINE sales channel for B2B customers`, not as a failure, such as `B2B customers cannot buy through LINE`.
Use that capability name in the title and the slug. Under Problem, write what is missing today, such as `The store has no LINE sales channel.`
Write the proposed title and the Problem line in the same message as the first question, above that question. That message asks nothing else, so a doubt about whether the request is a bug waits for a later question.
For a new capability, do not ask for a bug, a reproduction, or a root cause, because a new capability has no defect to reproduce.
Every change starts with an intent, except a small bug fix that a person approves. This includes a new product capability, a change to what users see, and a CI, dependency, config, or tooling change.
A small bug fix restores behavior that the team already agreed. It touches no migration, money, permission, personal data, or data deletion.
You never decide that a bug is small. When the originator reports a bug that fits both sentences, ask one question after Problem and Success are settled: a small bug fix in one pull request, or the full order.
When the originator picks the small bug fix, write no `intent.md`. Write the line `Small bug fix approved by <name>.` in English in any chat language, because the stop hook reads it. Name `/sdlc:plan <slug>` as the next command, and stop.
For a change that users do not see, the originator is the engineer, and the outcome is what the team gets.
When the originator reports a bug, record what fails today under Problem and what fixed behavior looks like under Proposed outcome.

When an answer is vague, ask for a concrete example.

Read `${CLAUDE_PLUGIN_ROOT}/references/writing.md` before you write the file, and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, write in English, put one fact in each sentence, use the present tense, and name the actor.
Keep the headings below in this order.
The hook rewrites the file to the headings below, in English.
The hook blocks the write when Problem or Proposed outcome has no answer.

The file path is `intent/<slug>/intent.md`.
The repo is the source of truth for this file.
When the work already has a ticket or a record ID, write it in the title as `# Intent: <name> (<record id>)`.
`<slug>` is lowercase words joined by single hyphens.
The git branch name is `<slug>`.

```markdown
# Intent: <name>
Author: <originator>. Status: draft.

## Problem

## Proposed outcome

## Affected users and systems

## Constraints

## Open questions
```

When no file exists, use these steps. When the originator corrects a draft, use them again.

1. Brainstorm the five points above with the originator.
   Problem and Success need an answer from the originator, because the hook blocks a file without them.
   Users, Scope, and Constraints each need an answer, or a line under Open questions when the originator does not know.
   Done when each of the five points is settled or is under Open questions.
2. When the branch `<slug>` does not exist, create it.
   Write the file from the template above on that branch.
   Read the file back, and fix each sentence that breaks a rule in `writing.md`.
   Explain the file in the originator's language, and edit it until the originator confirms that it states their meaning.
   Commit `intent.md` on the branch `<slug>` with the header `docs(intent): <subject>`, for example `docs(intent): add pay intent`.
   The commit records the author and the time.
   Push the branch and open a pull request, ready for review, for the product owner. Write its body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`, and keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Proof, Risks, Known bugs, Review, and Next in order.
   Put the pull request URL in the chat, and say that the product owner reviews it there.
   Done when the originator confirms that meaning, every sentence follows `writing.md`, the file is committed, and the pull request is open.
3. Wait for the decision while the pull request is open, and start no next command.
   Tell the originator that the product owner accepts the intent by merging the pull request, or rejects it by closing the pull request.
   Read `${CLAUDE_PLUGIN_ROOT}/references/pull-request-checks.md` and follow it. Its last step watches the pull request, so never ask anyone to report the merge. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch the checks until they pass, and read the state of the pull request when the person writes again.
   Done when the pull request is open, the originator has that message, and the watch runs.

When a draft exists and the product owner decides, use these steps.

1. Read the file with the product owner.
   Apply the product owner's corrections on the branch `<slug>`, commit them, and push them to the pull request.
   Done when those corrections are in the pull request.
2. The product owner decides on the pull request in GitHub.
   The branch rule of the default branch decides who approves before the merge.
   The product owner merges the pull request to accept the intent, or closes it without a merge to reject the intent.
   You never approve, merge, or close the pull request, and you never edit the status line to record the decision.
   Check the decision yourself with `gh pr view <pr> --json state,mergedAt`.
   Done when the pull request state is `MERGED` or `CLOSED`.
3. Stop.
   For a `MERGED` pull request, run `git fetch origin`, `git switch <slug>`, and `git merge origin/<default-branch>`, so the next file starts from the merged intent.
   Name `/sdlc:spec` as the next command for every merged intent, including a small change.
   For a `CLOSED` pull request, the intent stays out of the default branch, and you name no next command.
   Done when you have named the next command or stated that the product owner closed the intent.
