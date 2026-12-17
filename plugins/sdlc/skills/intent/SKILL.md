---
name: intent
description: Drafts intent.md with the originator and stops for the product owner to accept or close it.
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
Only the product owner sets `accepted` or `closed`.
Leave `Status: draft.` until the product owner says which.

Write the body under each heading in the originator's language.
Keep the headings, the status lines, and the commit headers in English.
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
   Edit until the originator confirms the file states their meaning in their language.
   Commit `intent.md` on the branch `<slug>` with the header `docs(intent): <subject>`, for example `docs(intent): add pay intent`.
   The commit records the author and the time.
   Push the branch and open a draft pull request for the product owner. Write its body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`, and keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Type, Breaking change, Issue, Test plan, Checklist, Artifacts, Proof, Risks, Review, and Next in order.
   Put the draft pull request URL in the chat, and say that the product owner reviews it there.
   Read `${CLAUDE_PLUGIN_ROOT}/references/keep-pr-green.md` and follow it. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch checks until green (stopping after three failed rounds), reply to every review thread, escalate security or high-severity findings to the tech lead, policy or area-of-concern findings to the policy owner even when tagged `Important` or high severity, a security, privacy, auth, billing, data, or migration finding that is also on policy or an area of concern to the tech lead, and scope changes to the product owner, and never merge or approve the pull request.
   Done when the originator confirms that meaning, the file is committed, the draft pull request is open, and the pull request is green.
4. Stop while the status line says `draft`.
   Tell the originator that the product owner accepts or closes the file.
   Done when the status line says `draft` and the originator has that message.

When a draft exists and the product owner decides, use these steps.

1. Read the file with the product owner.
   Apply the product owner's corrections on the branch `<slug>`.
   Done when those corrections are in the file.
2. The product owner states `accepted` or `closed` in the chat.
   The product owner opens branch `<slug>` in the GitHub web editor and edits `intent.md` to `Author: <originator>. Status: accepted by <product owner>.`. Then the product owner commits through the web UI with the header `docs(intent): accept <slug>`.
   For a closed intent, the product owner edits `closed by <product owner>` in its place in the GitHub web editor and commits through the web UI with the header `docs(intent): close <slug>`.
   A product owner with their own terminal writes and commits the same line in that terminal.
   This command never writes or commits that line, and the plugin hook blocks an agent that tries.
   Give the person the one command that writes, commits, and pushes the acceptance: `npx github:next-friday/friday-plugin accept intent`, run in their own terminal on branch `<slug>`.
   Add the technical lead's name as the last argument for a higher-risk change.
   For a product owner without a terminal, name the status line, the file, and the branch for the GitHub web editor.
   Done when the product owner confirms in the chat that the status commit is pushed.
3. Stop.
   Some teams review and merge each intent pull request separately. In those teams, the originator marks the draft pull request ready for review in GitHub. The product owner approves it for `accepted` or closes it for `closed`. When the originator and product owner are the same person, name a second approver because GitHub forbids self-approval. The engineer then runs the next command on branch `<slug>` after that merge.
   Other teams keep one draft document pull request across intent and spec, or take the fast track for a small change or scoped bugfix. Those teams keep the draft pull request open after the acceptance commit, and close or merge it before running `/sdlc:build`.
   When the product owner confirms `accepted`, name `/sdlc:spec` for features with design or policy concerns, or `/sdlc:plan` directly as the fast track for small changes and scoped bugfixes.
   For a `closed` status, keep the file closed.
   Done when the pull request approval rule is stated, a non-author approver is named when merging an intent pull request, and you have named the next command or left the file closed.

- **Role:** originator or product owner.
- **Artifact:** the path and its status.
- **Waiting:** the originator or the product owner, until they act.
