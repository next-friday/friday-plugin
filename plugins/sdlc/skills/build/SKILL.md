---
name: build
description: Implements an accepted plan, runs the proof, opens a pull request, and fixes its failing checks and review comments until it is green.
argument-hint: "[<slug>]"
disable-model-invocation: true
---

Implement the accepted plan.
Change the paths under Files that change in `plan.md`.
When the implementation departs from the plan, update `plan.md` in the same commit.
Add a path to Files that change only after the engineer asks for it or agrees in the chat.
A bug that the pull request causes or exposes, or that is on the same screen or in the same flow, needs no such agreement. Fix it in this pull request, even when the base branch already has it, and update `plan.md` and `spec.md` in the same pull request.
A markdown document that the diff makes outdated needs no line under Files that change.
When the change fixes a bug, commit the failing test with the header `test(<scope>): <subject>`. That commit freezes the test. Fix product code until the test passes. When the test itself is wrong, name the wrong line and the reason in the chat, then correct it in a new commit. The hook asks the engineer before the edit and before the commit.
This command keeps the pull request green.
Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.
The code owner reviews that pull request after it is green.
When a reply ends a turn of work, or answers what to do next, its first sentence says who acts now, in the active voice. While checks run, the person does not act. After that, when the person in the chat is the code owner or the product owner who decides next, the person acts, so write to that person as `you`. Use one of these forms:

- When the person acts: `You need to <one action, with the control to click>: <link>`
- When the person types or pastes: `You need to <one action>:`, then the text alone in a code block on the next line.
- When the person does not act: `You do not need to do anything now. <Who> <does what>. I will tell you when I need you.`

While checks run, or while another person holds the next step, the last form is the whole reply, unless a risk or a known bug is open. It names no merge, approval, or other later step, also when the person asks what to do.
Write the whole reply in the language that the person writes, with words that are natural in that language. That includes the words of each form above, so a reply in another language holds no `You need to`. Use literal words, with no metaphor, idiom, or label before the sentence. Keep commands, paths, links, button labels, and each exact line that a command asks for as they are.
When more than one pull request is ready, ask only for the merge that comes first.
When a test did not run, or a risk or a known bug is open, the first sentence asks the person to decide about it, and names it. It does not ask for an approval or a merge. Then give two or three options, state what happens after each one, and say which one you recommend and why.
Say that another person acts only when that person already has the request. Otherwise request the review on the pull request yourself, or give the person the message to send, alone in a code block.
When you ask for an approval, say who merges. The product owner merges an intent or a spec, and the code owner merges code. When the person reviews a pull request, name **Approve** and then **Merge pull request** for a right change, and **Request changes** for a wrong change. When the person acts on one pull request and a second one waits for it, say only that the second one waits, and name no control or step for it. The author of a pull request cannot approve it, so name only the merge to its author.
Below the first sentence, report only a fact that changes what the person does or decides, such as a failure, a risk, a known bug, or a check that did not run. Report a defect that you see on a screen or in output, also when your change did not cause it. That report is one extra line, also in a reply that only says to wait. Report a result only when you saw it. Leave out what you cannot do yourself, unless it changes what the person does.
When a bug is still open after two verifier rounds, open the draft pull request first, without a question. Then ask the code owner to decide about that bug, and say that the pull request is a draft and is not ready to merge until the bug is fixed or the code owner accepts that bug.
Leave out what already passed, what you already fixed, and counts of files, commits, and tests. The pull request body holds them.
One reply holds one topic and asks for one action.

A call with an API key that costs money is a payment, also inside a test suite, the proof command, or a subagent.

- Make the call only when `plan.md` names the key, where the key comes from, the highest number of runs, and the highest cost, and the total stays inside them.
- Otherwise stop before the run and ask the engineer. Name the key, where the key comes from, what the run is for, the number of calls, and the highest cost. When you do not know the cost, say so.
- Use the key of a deployed environment only when `plan.md` names that environment as its source, or when the engineer says yes to that key. Access to a key is not permission to spend with it.
- After a failure, run only the cases that failed and the cases that the fix affects. Run the full suite one time, at the end.
- After each paid run, check the amount used, and stop at the limit. Write the total under Proof in the pull request body.

When a hook says that jq is not installed, stop and tell the engineer to install jq.
Before you change a protected path, name the path and the reason in the chat, with the ticket id when its line ends in `ticket`. The hook then asks the engineer. This command never sets `CHANGE_TICKET`.
Run git by its real subcommand name, because the hooks expand a git alias to the command it runs.

Write every artifact in English.
Put one fact in each sentence.
Use the present tense.
Name the actor.

The person who runs this command passes the slug as the argument, such as `/sdlc:build pay-status`.
When the person passes no argument, the slug is the current git branch name, when that name is a slug.
When neither exists, ask the person who runs this command for the slug through the question UI.
The git branch name is `<slug>`.
On a stream branch `<slug>-<stream>` that `/sdlc:steer` made, stay on that branch.
Open the pull request from the current branch.
The diff and its tests are the artifact.
The pull request carries the pass output.

1. Read `plan.md`.
   When `git log -1 -- intent/<slug>/plan.md` shows a commit, continue.
   On an uncommitted plan, stop and name `/sdlc:plan`.
   Read `${CLAUDE_PLUGIN_ROOT}/references/roles.md` and follow it.
   Done when the plan is accepted, or you have stopped and named `/sdlc:plan`.
2. Change the paths under Files that change in `plan.md`.
   Do every step under Order of work in one run. After each step, commit, and start the next step in the same turn.
   While you work, run only the tests for the part you change. Leave the full suite to the Check command, which runs one time before the push.
   Do not end the turn to report a step or to ask whether to go on. End the turn only at a stop that this file names.
   When the change fixes a bug:
     Write a test that reproduces the bug first.
     Run that test and confirm that it fails for the reason under Problem in `intent.md`, or for the reason in the first step under Order of work in `plan.md` when a small bug fix has no `intent.md`.
     When that step states no reason, use the reason that the engineer gives in the chat, or ask for it.
     When it fails for another reason, ask the engineer which behavior is the bug.
     Commit that test with the header `test(<scope>): <subject>`, then make it pass without editing it.
   When the change creates new behavior:
     Do not ask the engineer for a bug, a reproduction, or a root cause.
     Write the test that proves the new behavior.
   When the change has a user interface, test it as a tester does, with a browser tool that the session has.
     Open each changed screen, and go through the changed flow from start to finish.
     Click, type, and wait for each result on the screen. A screenshot of a page that only loads is not a test.
     Check each state that `spec.md` or the mock shows, and the error state.
     Take a screenshot of each state. When a mock exists, compare the screenshot with it.
     Fix each bug you find, such as a broken click, a wrong state, clipped text, a layout overflow, or a console error. Then test again.
     Stop after three rounds. A bug that is still open goes under Known bugs, and the draft rule in `references/verify.md` covers it.
   Commit the diff and its tests on the branch `<slug>` with the header `feat(<scope>): <subject>` for a new behavior, or `fix(<scope>): <subject>` for a bug fix.
   The scope is lower case and names the area changed.
   After the last step under Order of work, update the documents in the same run:
     Run `git diff --name-only origin/<default-branch>...HEAD` to list the paths that the diff changes.
     Search `CLAUDE.md`, `AGENTS.md`, each `README.md`, `docs/`, and `.claude/rules/` with `grep -rn` for each behavior, command, path, name, and setting that the diff alters.
     Update each line that the diff makes outdated. Do not ask the engineer first.
     A new thing has no old text to find. For each command, route, module, setting, and environment variable that the diff adds, search for the things of the same kind that a document already lists, and add the new one there.
     In each document that you open, also correct each line about the changed area that the code no longer matches, even when an earlier change caused it.
     Keep `CLAUDE.md` and `AGENTS.md` under a page. Add a line there only when a new joiner needs it.
     Leave out decision records, files under `intent/` or `incidents/`, `CHANGELOG.md`, and `.claude/rules/sdlc/`.
     Commit the documents with the header `docs(<scope>): <subject>`.
   Then push the branch one time. Each push runs the Check command, and on an open pull request it starts every workflow again.
   The step is done when these are true:
   - Each changed path is listed.
   - A bug's test is committed before its fix.
   - The diff is committed and pushed.
   - Each document that the diff makes outdated or incomplete is updated and pushed, or you have a reason why no document needs a change.
   - The interface test finds no open bug, or three rounds are spent.
3. Prove the change with the command under Proof in `plan.md`.
   When the Check command passed on this code and its output shows the tests of that command, use that output, and do not run them again.
   Otherwise run the command.
   Keep the pass output for the pull request body.
   Confirm that the command you used exits 0, and that the output shows the result on the `Pass shows:` line when Proof has one.
   When neither command has run, say that and stop.
   When the command exits 0 but the output lacks that result, stop and ask the engineer.
   Done when the exit code is 0, and the output shows that result, or you have stopped and asked.
4. When the diff changes only markdown files, go to step 5.
   Otherwise read `references/verify.md` in this skill folder and follow it.
   A verifier in a fresh context reviews the diff, runs the app, and saves screenshots (or `run.txt` for headless backend or CLI changes) as evidence.
   A change with a screen needs a screenshot from a browser test before the pull request opens. When no browser tool exists, stop and ask the engineer, as `references/verify.md` says.
   Open the pull request after you push the evidence. A bug still open after two verifier rounds goes under the Known bugs heading, and the pull request opens as a draft.
   Done when that file's last step is done, or you have stopped where it says to stop.
5. Open a pull request from the branch `<slug>`.
   Open it as a draft while Known bugs lists a bug that nobody has fixed and the code owner has not accepted.
   When the plan title has a record ID, put it in the pull request title.
   Write the pull request body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`. Keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Proof, Risks, Known bugs, Review, and Next in order.
   When an issue asks for this change, write `Closes #<number>` in the pull request body, so the merge closes the issue.
   Include the proof command and its pass output in the pull request body.
   Write the `Docs:` line in the pull request body. It names each document that step 2 updates, or it says `Docs: none` with the reason.
   Add the verifier's evidence under the `## Review` heading, as `references/verify.md` says.
   Post the pull request URL in the chat.
   Done when the pull request URL is in the chat and its body has the pass output and the evidence lines.
6. Read `${CLAUDE_PLUGIN_ROOT}/references/pull-request-checks.md` and follow it. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch checks until green, reply to every review thread, and never merge or approve the pull request.
   Done when that file's last step is done, or you have stopped where it says to stop.
7. Stop.
   Leave approval and merging to the code owner.
   On a draft pull request, name each open bug and say that the pull request is not ready to merge.
   Put the pull request URL in the chat.
   When the team uses `/sdlc:review`, name it as the next command. It runs in a forked fresh context, so the author session can run it.
   Done when the pull request URL is in the chat, and `/sdlc:review` is named if the team uses it.

- **Role:** engineer.
- **Artifact:** the diff, its tests, and the pull request.
- **Waiting:** the code owner on GitHub (or after `/sdlc:review` when the team uses it).
