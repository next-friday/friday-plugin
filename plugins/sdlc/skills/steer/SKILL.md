---
name: steer
description: Splits tasks into streams with the engineer who reviews every stream.
argument-hint: "[<slug>]"
disable-model-invocation: true
---

Split the work.
The engineer here reviews every stream.
Attribute each stream to that engineer.

Write every artifact in English.
Put one fact in each sentence.
Use the present tense.
Name the actor.
Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.

Every session reads `CLAUDE.md` or `AGENTS.md`, whichever exists at the root.
When neither exists, name `/sdlc:project-guide` before you split the work.
A session that runs the check command needs less review.
The accepted `plan.md` shows where the work is independent.
Give tasks that touch different files separate git worktrees.
Keep tasks that share a file in one stream, one after another.
Start with two or three streams.
Add another stream only while this engineer can still review every stream.

A repeated job can be a subagent.
Give that subagent these three facts:

- a name
- a description of when to use it
- the tools it uses

A verifier runs the app, checks it against `plan.md`, and reports only.
When this split adds a verifier, write `.claude/agents/verifier.md` in the shape below.
A plugin ships the same file at `agents/verifier.md`.
The hook rewrites both paths to the shape before the write lands.

```markdown
---
name: verifier
description: Runs the app and checks the change works before the session reports done.
tools: Bash, Read, Grep, Glob
disallowedTools: Write, Edit, MultiEdit, NotebookEdit
maxTurns: 25
---
Read plan.md, spec.md or intent.md, and the diff with git diff origin/<base>...HEAD.
List each place where the diff breaks the plan or spec, each untested behavior, and each path not under Files that change.
Start the app with the run command under Commands in CLAUDE.md or AGENTS.md.
Exercise the changed behavior and the two nearest neighboring flows.
Save evidence under intent/<slug>/evidence/ (screenshots and flow.webm for UI, or run.txt for non-UI), and never capture credentials, tokens, or PII.
Report what you ran, what you saw, each evidence file, and any behavior that does not match plan.md.
Do not fix anything. Report only.
```

1. Read `plan.md` in `intent/<slug>/` for the change.
   List the tasks.
   List the files each task touches, from Files that change in `plan.md`.
   When the change has no `plan.md`, list the files with the engineer.
   Done when every task has its file list.
2. Group tasks that share a file into one stream.
   Give each task with its own files a separate worktree.
   Create each worktree yourself with `git worktree add ../<slug>-<stream> -b <slug>-<stream>`.
   Give the engineer one line per stream that starts its session: `cd ../<slug>-<stream> && claude`.
   After a stream's pull request merges, remove its worktree yourself with `git worktree remove ../<slug>-<stream>`.
   Done when shared-file tasks share a stream, and each other task has its worktree and its start line in the chat.
3. Ask the engineer how many streams that engineer can review.
   When the list is longer than that number, stop and cut the list with the engineer before you open another stream.
   Done when the stream count is within the number that engineer can review.
4. When this split adds a verifier, write `.claude/agents/verifier.md` in the shape above.
   When the split turns another repeated job into a subagent, write `.claude/agents/<name>.md` with `name`, `description`, and `tools`.
   Commit each file with the header `chore(agents): add <name> subagent`, so the whole team shares it.
   Done when each subagent file has those three fields and is committed, or this split adds no subagent.
5. Name `/sdlc:plan` then `/sdlc:build` for each stream, to run in that stream's worktree.
   Require an accepted `intent/<slug>-<stream>/plan.md` before any code in that worktree.
   The plan hook inherits the accepted `intent/<slug>/spec.md` or `intent/<slug>/intent.md` from the parent slug `<slug>`, so the stream folder needs only `plan.md`.
   `/sdlc:build` derives the slug from the branch `<slug>-<stream>`.
   Done when each stream has its commands in the chat, and each stream names its accepted plan.

- **Role:** the engineer steering.
- **Artifact:** the stream list and the worktree for each independent task.
- **Waiting:** the engineer, until they agree the list is small enough to review.
