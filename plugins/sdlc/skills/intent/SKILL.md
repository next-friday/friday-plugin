---
name: intent
description: Drafts intent.md with the originator and stops for the product owner to merge or close its pull request.
argument-hint: "<problem-or-idea>"
disable-model-invocation: true
---

Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.
Ask in the originator's language.
This command requires Claude Code, so a product owner without Claude Code gives the decisions in the chat to an engineer who runs this command.
Collect all four answers in the chat before you write `intent.md`.

Ask the first question below.
Wait for the answer.
Then ask the next question, in the order of this list:

- What can the originator not do today?
- Who is affected?
- What does better look like?
- What limits apply, and what is out of scope?

These questions ask for the outcome the originator wants.
For a new capability, do not ask for a bug, a reproduction, or a root cause, because a new capability has no defect to reproduce.
When the originator reports a bug, record what fails today under Problem and what fixed behavior looks like under Proposed outcome. A scoped bugfix can skip `spec.md` and move directly to `/sdlc:plan` after acceptance.

When an answer is vague, ask for a concrete example before the next question.
The questions end when those four answers are in the chat.
The product owner accepts `intent.md` by merging its pull request, and rejects it by closing the pull request without a merge.
The merge or the closing review records the decision, and the status line keeps `Status: draft.`.

Write every artifact in English, including the body under each heading.
Put one fact in each sentence.
Use the present tense.
Name the actor.
Keep the headings below in this order.
The hook rewrites the file to the headings below, in English.
The hook blocks the write when Problem, Proposed outcome, Affected users and systems, or Constraints has no answer.

The file path is `intent/<slug>/intent.md`.
The repo is the source of truth for this file.
When the work already has a ticket or a record ID, write it in the title as `# Intent: <name> (<record id>)`.
`<slug>` is lowercase words joined by single hyphens.
The git branch name is `<slug>`.
When that branch does not exist, create it.
Write this file on that branch.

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

1. When any of the four answers is missing, stop.
   Ask the missing question again through the question UI.
   Done when all four answers are in the chat.
2. Confirm these four facts:
   - Problem names who cannot do the thing today.
   - Proposed outcome names what better looks like.
   - Affected users and systems names a person or a system.
   - Constraints names a limit.
   Ask one missing question through the question UI.
   Done when each of those four sections names its fact.
3. When the branch `<slug>` does not exist, create it.
   Write the file from the template above on that branch.
   Read the file back.
   Explain the file in the originator's language, and edit it until the originator confirms that it states their meaning.
   Commit `intent.md` on the branch `<slug>` with the header `docs(intent): <subject>`, for example `docs(intent): add pay intent`.
   The commit records the author and the time.
   Push the branch and open a draft pull request for the product owner. Write its body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`, and keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Type, Breaking change, Issue, Test plan, Checklist, Artifacts, Proof, Risks, Review, and Next in order.
   Put the draft pull request URL in the chat, and say that the product owner reviews it there.
   Read `${CLAUDE_PLUGIN_ROOT}/references/keep-pr-green.md` and follow it. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch checks until green (stopping after three failed rounds), reply to every review thread, escalate security or high-severity findings to the tech lead, policy or area-of-concern findings to the policy owner even when tagged `Important` or high severity, a security, privacy, auth, billing, data, or migration finding that is also on policy or an area of concern to the tech lead, and scope changes to the product owner, and never merge or approve the pull request.
   Done when the originator confirms that meaning, the file is committed, the draft pull request is open, and the pull request is green.
4. Stop while the pull request is open.
   Tell the originator that the product owner accepts the intent by merging the pull request, or rejects it by closing the pull request.
   Done when the pull request is open and the originator has that message.

When a draft exists and the product owner decides, use these steps.

1. Read the file with the product owner.
   Apply the product owner's corrections on the branch `<slug>`, commit them, and push them to the pull request.
   Done when those corrections are in the pull request.
2. The product owner decides on the pull request in GitHub.
   The originator marks the draft pull request ready for review.
   The branch rule of the default branch decides who approves before the merge.
   The product owner merges the pull request to accept the intent, or closes it without a merge to reject the intent.
   For a higher-risk change, a technical lead also approves the pull request before the merge.
   You never approve, merge, or close the pull request, and you never edit the status line to record the decision.
   Check the decision yourself with `gh pr view <pr> --json state,mergedAt`.
   Done when the pull request state is `MERGED` or `CLOSED`.
3. Stop.
   For a `MERGED` pull request, run `git fetch origin` and `git switch -C <slug> origin/<default-branch>` so the next file starts from the merged intent.
   Name `/sdlc:spec` for features with design or policy concerns, or `/sdlc:plan` directly as the fast track for small changes and scoped bugfixes.
   For a `CLOSED` pull request, the intent stays out of the default branch, and you name no next command.
   Done when you have named the next command or stated that the product owner closed the intent.
