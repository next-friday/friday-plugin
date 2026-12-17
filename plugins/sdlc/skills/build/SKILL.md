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
A test file that existed before the change joins Files that change only after the engineer accepts the plan again.
When the engineer accepts the plan again, the engineer rewrites the line as `Accepted by: <name> on <YYYY-MM-DD HH:MM>.` and commits it outside this command with the header `docs(plan): accept plan`.
The new date makes the line change, so the hooks read the new plan as accepted.
This command never writes an acceptance line, and the plugin hook blocks an agent that tries.
When the change fixes a bug, commit the failing test with the header `test(<scope>): <subject>`. That commit freezes the test. Fix product code until the test passes.
This command keeps the pull request green.
Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.
The code owner reviews that pull request after it is green.
When a hook says that jq is not installed, stop and tell the engineer to install jq.
When a hook says that a protected path needs a change ticket, ask the engineer for the ticket.
The engineer exports `CHANGE_TICKET`, and this command never sets it.
Run git by its real subcommand name, because the hooks expand a git alias to the command it runs.

Write every artifact in English.
Put one fact in each sentence.
Use the present tense.
Name the actor.

The person who runs this command passes the slug as the argument, such as `/sdlc:build pay-status`.
When the person passes no argument, the slug is the current git branch name, when that name is a slug.
When neither exists, ask the person who runs this command for the slug through the question UI.
The git branch name is `<slug>`.
Open the pull request from that branch.
The diff and its tests are the artifact.
Show the pass output in the chat.
The pull request carries that same output.

1. Read `plan.md`.
   When the file contains `Accepted by:` with a name and a date, continue.
   On any other plan, stop and name `/sdlc:plan`.
   Check `gh pr list --head <slug> --state open` before changing any file.
   When an open pull request from the branch `<slug>` holds the intent or the spec, ask the engineer one decision before the first edit: merge or close that pull request. When the engineer chooses close, run `gh pr close <number>` yourself. When the engineer chooses merge, the engineer merges. After the merge, run `git fetch origin` and `git merge origin/<default-branch>` on the branch `<slug>`, so the branch holds the merged intent or spec. Then continue.
   Read each name on that acceptance line as an approver.
   When the line names a tech lead or an architect, stop and ask that person to confirm acceptance in the chat.
   Wait until every named approver confirms before changing any file.
   Done when no open intent or spec pull request blocks `<slug>`, every named approver has confirmed, or you have stopped and named `/sdlc:plan`.
2. Change the paths under Files that change in `plan.md`.
   When the change fixes a bug:
     Write a test that reproduces the bug first.
     Run that test and confirm it fails for the reason the engineer confirms in the chat.
     Commit that test with the header `test(<scope>): <subject>`, then make it pass without editing it.
   When the change creates new behavior:
     Do not ask the engineer for a bug, a reproduction, or a root cause.
     Write the test that proves the new behavior.
   When the change has a user interface, compare a screenshot with the mock.
   Adjust and compare again, up to three rounds.
   Commit the diff and its tests on the branch `<slug>` with the header `feat(<scope>): <subject>` for a new behavior, or `fix(<scope>): <subject>` for a bug fix.
   The scope is lower case and names the area changed.
   Push the branch.
   The step is done when these are true:
   - Each changed path is listed.
   - A bug's test is committed before its fix.
   - The diff is committed and pushed.
   - The interface matches the mock, or three rounds are spent.
3. Run the command under Proof in `plan.md`.
   Show the pass output in the chat.
   Confirm the command exits 0 and the output shows the result on the `Pass shows:` line.
   When the command has not run, say that and stop.
   When the command exits 0 but the output lacks the `Pass shows:` result, stop and ask the engineer.
   Done when the pass output is in the chat, the exit code is 0, and the output shows that result, or you have stopped and asked.
4. When the diff changes only markdown files, go to step 5.
   Otherwise read `references/verify.md` in this skill folder and follow it.
   A verifier in a fresh context reviews the diff, runs the app, and saves screenshots and a video (or `run.txt` for headless backend or CLI changes) as evidence.
   Open the pull request only after the verifier reports nothing to fix and the evidence is pushed.
   Done when that file's last step is done, or you have stopped where it says to stop.
5. Open a pull request from the branch `<slug>`.
   When the plan title has a record ID, put it in the pull request title.
   Write the pull request body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`. Keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Type, Breaking change, Issue, Test plan, Checklist, Artifacts, Proof, Risks, Review, and Next in order.
   Include the proof command and its pass output in the pull request body.
   Add the verifier's evidence under the `## Review` heading, as `references/verify.md` says.
   Post the pull request URL in the chat.
   Done when the pull request URL is in the chat and its body has the pass output and the evidence lines.
6. Read `${CLAUDE_PLUGIN_ROOT}/references/keep-pr-green.md` and follow it. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch checks until green (stopping after three failed rounds), reply to every review thread, escalate security or high-severity findings to the tech lead, policy or area-of-concern findings to the policy owner even when tagged `Important` or high severity, a security, privacy, auth, billing, data, or migration finding that is also on policy or an area of concern to the tech lead, and scope changes to the product owner, and never merge or approve the pull request.
   Done when that file's last step is done, or you have stopped where it says to stop.
7. Stop.
   Leave approval and merging to the code owner.
   Put the pull request URL in the chat.
   When the team uses `/sdlc:review`, name it as the next command and say to run it in a new session, because review needs a session other than the one that writes the diff.
   Done when the pull request URL is in the chat, and `/sdlc:review` is named if the team uses it.

- **Role:** engineer.
- **Artifact:** the diff, its tests, and the pull request.
- **Waiting:** the code owner on GitHub (or after `/sdlc:review` when the team uses it).
