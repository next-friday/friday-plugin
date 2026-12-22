---
name: intent
description: Drafts intent.md with the originator and stops for the product owner to merge or close its pull request.
argument-hint: "<idea>"
disable-model-invocation: true
---

Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.
Ask in the originator's language.
Read what the originator already wrote, in their own words. No formal language is required.
The file needs two facts. Ask only for a fact that the originator has not given, one question at a time:

- What does the originator want, and what is missing today?
- What does better look like?

These two facts are the only questions. When the originator also names who is affected or what limits apply, write that too.

These questions ask for the outcome the originator wants.
A new capability is not a bug. Name it as the capability to add, such as `Add a LINE sales channel for B2B customers`, not as a failure, such as `B2B customers cannot buy through LINE`.
Use that capability name in the title and the slug. Under Problem, write what is missing today, such as `The store has no LINE sales channel.`
Write the proposed title and the Problem line in the same message as the first question, above that question. That message asks nothing else, so a doubt about whether the request is a bug waits for a later question.
For a new capability, do not ask for a bug, a reproduction, or a root cause, because a new capability has no defect to reproduce.
An intent records a new product capability, a change to what users see, or a bug that users see. A CI, dependency, config, or tooling change has no intent. For that change, write nothing and name `/sdlc:plan`.
When the originator reports a bug, record what fails today under Problem and what fixed behavior looks like under Proposed outcome. A fix that restores agreed behavior, with no design or policy decision open, can skip `spec.md` and move to `/sdlc:plan` after acceptance.
A design decision is open when the layout, fields, wording, API, or data shape is not agreed yet, even when the change is small.

When an answer is vague, ask for a concrete example.
The questions end when the two facts are in the chat.
Both facts are in the chat before you write `intent.md`.
The product owner accepts `intent.md` by merging its pull request, and rejects it by closing the pull request without a merge.
The merge or the closing review records the decision, and the status line keeps `Status: draft.`.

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

1. Check these two facts in the chat:
   - Problem names what is missing or what fails today.
   - Proposed outcome names what better looks like.
   Ask for one missing fact at a time.
   Done when both sections name their fact.
2. When the branch `<slug>` does not exist, create it.
   Write the file from the template above on that branch.
   Read the file back, and fix each sentence that breaks a rule in `writing.md`.
   Explain the file in the originator's language, and edit it until the originator confirms that it states their meaning.
   Commit `intent.md` on the branch `<slug>` with the header `docs(intent): <subject>`, for example `docs(intent): add pay intent`.
   The commit records the author and the time.
   Push the branch and open a pull request, ready for review, for the product owner. Write its body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`, and keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Proof, Risks, Review, and Next in order.
   Put the pull request URL in the chat, and say that the product owner reviews it there.
   Done when the originator confirms that meaning, every sentence follows `writing.md`, the file is committed, and the pull request is open.
3. Stop while the pull request is open.
   Tell the originator that the product owner accepts the intent by merging the pull request, or rejects it by closing the pull request.
   Done when the pull request is open and the originator has that message.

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
   For a `MERGED` pull request, run `git fetch origin` and `git switch --no-track -C <slug> origin/<default-branch>` so the next file starts from the merged intent.
   Name `/sdlc:spec`. Name `/sdlc:plan` in its place only for a fix that restores agreed behavior, with no design or policy decision open, and say which decision you checked.
   For a `CLOSED` pull request, the intent stays out of the default branch, and you name no next command.
   Done when you have named the next command or stated that the product owner closed the intent.
