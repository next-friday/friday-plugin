# Changelog

This file records notable changes to `friday-plugin`, `sdlc@friday-plugins`, and `atelier@friday-plugins`.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Add the `atelier` plugin, version `1.0.0`, under `plugins/atelier/` with the `/atelier:monet` skill and three eval cases.

## [2.7.2] - 2027-01-02

### Fixed

- The test hook and the commit hook do not ask when a change only adds whole new tests to the file of a frozen test. Before, a second bug in the same flow brought the question, and its message told the engineer to deny a correct change. The hooks still ask when the change edits or removes a committed line, or adds any other line, such as a `return` in a committed test, a focused test, a module mock, or a hook for the whole file. They read new tests in JavaScript, TypeScript, Python, and Go. An incident branch still asks before every change to a committed test.

## [2.7.0] - 2027-01-02

### Added

- `/sdlc:plan` names `/clear` before `/sdlc:build`, so the build starts with a clean context. The step is optional. For a small bug fix, it names `/sdlc:build` only, because that chat is short.

### Fixed

- The session note comes back after `/clear`. Before, `dispatch/session-start.sh` ran on `startup`, `resume`, and `compact` only, so the agent lost the stage, the planned files, the push command, and the reply rule after `/clear`.
- The plan of a small bug fix states the wrong behavior, the agreed behavior, and the reason that the test fails, and `/sdlc:build` reads them there. Before, the build read the reason from the chat, so a new session or another engineer did not have it.

## [2.6.0] - 2027-01-01

### Added

- The agent watches a pull request that waits for a merge, and goes on by itself when the person merges or closes it. Before, the watch ended with the checks, so the person had to come back and report the merge. `/sdlc:intent` and `/sdlc:spec` said `Stop` at that point, and they now start the watch. `process/watch-merge.sh` reads the state every 60 seconds in the background. A cloud session does not use it, because its machine pauses.

### Fixed

- The agent runs the full Check command one time for the same code, through `verify.sh` before the push. Before, the guide and the rules asked for the full tests again before each report, so the agent ran the unit and end-to-end suites by hand and then again at the push.
- While the agent works, it runs only the tests for the part that it changes.
- `/sdlc:build` uses the output of the Check command as the proof when that output shows the tests of the Proof command. Before, it ran the same tests again after the push.
- A suite that only CI runs stays in CI. The agent names a suite that neither Check nor CI runs as a gap, and proposes to add it to CI. Until then it runs that suite one time, at the end, when the change affects what it tests.
- The verifier does not run the full test suite.

## [2.5.0] - 2027-01-01

### Added

- The hooks ask the person in the chat, in place of a block, so the person needs no terminal on a computer. They ask before a change to:
  - the failing test that a `test(...)` commit added for a fix, and a committed test on an incident branch
  - a path that `.claude/protected-paths` lists, also a `ticket` path with no `CHANGE_TICKET`
  - the `- Check:` line, a new runbook in `approved_runbooks`, and the removal of a production target from `sdlc.yml`
- One prompt lists every reason when a change needs more than one answer.
- The block on a file that can switch the hooks off, such as `.claude/settings.json`, gives the link to edit that file on the GitHub website.

### Changed

- `/sdlc:release` and `/sdlc:authorize` ask for the go in the chat, and the prompt of the production hook is the approval. Before, they told the person to run `grant release` in a terminal. A grant, `CHANGE_TICKET`, and `RELEASE_APPROVAL` still work, and they skip the question.
- The commit hook names a commit that deletes or renames a frozen test in its own block.

## [2.4.3] - 2027-01-01

### Fixed

- The agent writes everything that the person types or pastes alone in a code block, so the app shows a copy button. This covers a command such as `/sdlc:build <slug>`, a reply, a message, a value, and a line of a file. Before, the rule covered only a question, so the person typed a command by hand and made typing errors.
- A reply in another language holds no English form words, such as `You need to`.

## [2.4.2] - 2027-01-01

### Fixed

- A hook that waits for a release approval or a ticket names a step that works in the session. In a cloud session, it names the environment variables of the cloud environment, which a person can set from a phone. Before, it sent the person to a terminal that a cloud session does not have.
- The block on a change of the Check command, and the `update` command, also name the GitHub website. Before, they named only a terminal.
- `/sdlc:release` and `/sdlc:authorize` give the cloud steps in a cloud session.
- `docs/install.md` and `references/cloud.md` say how to update a repository without a computer, and `docs/install.md` names the step that selects the repository of a cloud session.

## [2.4.1] - 2027-01-01

### Fixed

- `references/cloud.md` gives the watch command with the full path of the plugin. Before, the command used `CLAUDE_PLUGIN_ROOT`, which has no value in a Bash call, so a copied command failed.
- `references/cloud.md` says that the GitHub calls need the repository attached to the cloud session, and names the tool that attaches it. Before, the agent met a 403 with no next step.
- `references/cloud.md` gives the correct reason to write the owner and the repository in each call.

## [2.4.0] - 2026-12-31

### Added

- The plugin works in a Claude Code cloud session. `references/cloud.md` names a REST call or a built-in GitHub tool for each `gh pr`, `gh issue`, and GraphQL command that the cloud blocks. The session note points the agent to that file. Before, the watch of the checks, the review replies, `/sdlc:review`, and `/sdlc:release` stopped with a 403.
- `process/watch-checks.sh` waits for the checks of a commit through the REST API.
- `docs/install.md` says how to add the plugin to a claude.ai account for cloud sessions, and what differs there.

### Fixed

- The post-push hook also runs after the MCP tool `create_pull_request`. Before, a pull request from that tool started no watch of its checks.

## [2.3.0] - 2026-12-30

### Added

- The `verifier` subagent checks `CLAUDE.md` and the other documents against the change. It lists each outdated line, and each new command, setting, or path that a document leaves out. The pull request body has a `Docs:` line with the documents that changed, or `none` and the reason. Before, only the author of the change looked, and nothing showed that the step was skipped.
- A turn no longer ends with a forgotten background command. The `Stop` hook sends the agent back one time to stop the command or to name it in the reply. Before, a server ran until the session closed, and a session can stay open for days.
- A session start removes each local branch and worktree whose pull request is merged with the same last commit, and it lists what it keeps. Before, nothing removed them.
- `/sdlc:evals` opens a pull request for a new case. The pull request of an incident fix also adds the eval case of that incident, because in many repositories the merge deploys the fix and no later step runs.
- `node scripts/version.ts verify-bump` requires a version bump for a change in `plugins/atelier/`.

### Changed

- The `agent-evals.yml` template cancels the earlier suite of the same pull request. It no longer starts the suite for a change that touches only `evals/`, because the suite runs the cases of the base branch.
- The example review workflows skip a pull request from Dependabot, which gets no API key.
- `/sdlc:intent`, `/sdlc:spec`, and `/sdlc:plan` continue an existing branch with `git switch <slug>` and `git merge origin/<base>`. Before, they named a command that the commit hook blocks.
- A scope-drift notice no longer approves the edit. The normal permission rules decide it.
- The additions table in `docs/organization.md` lists the accepted `intent.md` and `spec.md` before `plan.md`, and the open review thread, as differences from the playbook.

### Fixed

- The commit hook checks a commit of 500 files in about 2 seconds. Before, it took about a minute, and Claude Code stops a hook after 15 seconds.
- The push check reads all changed files with one `git` process, so a large branch passes the time limit.
- The secrets hook reads a line of 100 KB in under a second. It blocks a secret in a YAML list item. It no longer blocks a plain URL, a code path such as `form.password2`, or a region.
- The commit hook reads a path with parentheses, `&`, or `;`, such as `app/(auth)/page.tsx`.
- The commit hook checks the whole repository when `git add` or `git commit` gets only an exclusion, such as `':!notes.md'`.
- A merge of the default branch is no longer blocked for a key that only the default branch holds.
- The write hook and the test hook find the plan during a rebase.
- The spend gate no longer blocks a check in one package after the same command passed in another package. It no longer takes `pkill -f vitest` or `pip install pytest` for a check. It no longer records a script that hides a failed check. It no longer asks before a command that only lints, formats, moves, or deletes a file.
- The suppression gate no longer blocks `@Ignore` from Room and other libraries that are not test frameworks.
- The Check gate no longer checks the session repository for a push from another repository.
- `approval-ask-hook.sh` asks for a command after `if`, `then`, `!`, or `xargs`, and inside `find -exec`.
- `metrics-report.sh` fails when a GitHub query fails. Before, it wrote a report with zeros.

## [2.2.0] - 2026-12-29

### Added

- `examples/workflows/pr-review-action.yml` has a `LOCKFILES` setting. The review leaves out the root lockfiles that it names, because a large lockfile makes the review fail each time. A repository runs a dependency scanner on those files.

### Changed

- `examples/workflows/pr-review-action.yml` no longer starts on a comment in a review thread. That comment added a skipped job, and GitHub counts a skipped job as a success, so it could replace a failed review. A member writes `@claude` in the conversation of the pull request.

### Fixed

- `examples/workflows/pr-review-action.yml` fails when the review read only the start of a file. Before, the check looked for the name of each changed file and passed a diff that was cut off. The workflow now stores the diff in parts and searches for the full text of each part. A pull request can no longer hide a file from the review with `.gitattributes`. A repository that already has this workflow copies the new version.

## [2.1.2] - 2026-12-29

### Fixed

- The agent makes a setting change that the person ordered by name in the chat, also for a security setting. It uses the command line and shows the value before and after. Before, the agent opened the settings page and asked the person to click. An approval, a password, and a payment stay with the person.

## [2.1.1] - 2026-12-29

### Fixed

- The `update` command and `/sdlc:install setup` write the plugin block with an empty line above its heading. Before, `prettier --check` failed on `CLAUDE.md` after an update.

## [2.1.0] - 2026-12-29

### Added

- `npx github:next-friday/friday-plugin update` moves a repository to the latest release with one command. It updates the plugin rules in `.claude/rules/sdlc/`, the plugin block in `CLAUDE.md` or `AGENTS.md`, and the marketplace `ref` in `.claude/settings.json` together. Before, a repository could move the `ref` and keep the old rules. The command keeps a file with uncommitted changes and prints its name. The `ref` then stays at the old release. An agent that runs the command does not change `.claude/settings.json`.
- `/sdlc:install setup` and the `update` command write a short block in `CLAUDE.md` or `AGENTS.md`. The block names the plugin version and the rules folder. The text outside its markers stays as it is.

### Changed

- The commit hook no longer asks a person about git commands. A question during the build stopped the agent until a person answered. The playbook asks a person in the Deploy stage.
- The agent amends a local commit without a question.
- The commit hook blocks each command that can bring in commits that the plan check did not read, such as `git cherry-pick` without `-n`, `git am`, and a merge of another branch. Each block names the command that the agent runs in its place.
- The commit hook still asks before the first commit of a small bug fix plan with no spec, and before a first `fix` commit with no test.
- The commit hook blocks an amend of a commit that a remote branch holds, and an amend that removes the `test(<scope>)` header from a failing test.
- On an sdlc branch, `git merge --squash`, a merge of `origin/<branch>` for the same branch, and a `git reset` to an earlier commit of the same branch pass.

### Fixed

- The commit hook blocks a `git reset` that removes the frozen test commit from the branch. Before, `git reset --soft HEAD~1` let the next commit change that test.

## [2.0.0] - 2026-12-29

This version removes the second copy of the hooks. Every hook rule of `1.5.1` stays.

### Added

- Claude can open `/sdlc:intent` and `/sdlc:spec` when a task needs one of those files, because both skills drop `disable-model-invocation: true`. Before, the hooks required the files, but Claude could not open the skill that asks the questions. Claude then wrote the files from its own guesses. Claude does not open the skill every time, so a person can still type the command. Every other command still starts only from a person.

### Removed

- The environment variable `SDLC_HOOK_ENGINE` and the second hook engine in TypeScript. It repeated the shell hooks and was off by default. The shell hooks are the only hooks, and they need `jq`. Remove the variable from your shell or settings. The hooks ignore it.

### Changed

- The spend gate asks before a command that names a variable that ends in `_API_KEY`, for any provider. Before, the gate held a fixed list of nine AI keys, and it missed every other provider. The gate still asks before a command that names one of the three AI hosts. Each repository names its other paid commands in `permissions.ask` in `.claude/settings.json`.
- The commit hook now blocks `git commit --no-verify` and `git commit -n`. Before, the hook asked.

### Fixed

- The push hook now asks before a force or delete push that holds the flag in a group, such as `git push -uf`.
- A push that deletes one branch and sends another now runs the Check gate and the suppression gate. A push of a branch that is not checked out runs both gates on that branch.
- The spend gate no longer records a pass when a pipe, `;`, or `||` follows the check.
- The session note holds the rules of `asking-a-person.md`, not an older copy of them. It leaves them out when the repository holds the same file.
- The rules that `/sdlc:install` writes no longer tell the agent to use a browser tool for a fact that a command shows. The rules also tell the agent to find why a deploy did not start before it asks a person. The agent now reports a defect that it sees, also when its change did not cause it. When a reply only says to wait, the agent now also names an open risk or a known bug. `/sdlc:build` follows the same two rules. Run `/sdlc:install` again to take the new rules.

## [1.5.1] - 2026-12-29

### Fixed

- `examples/workflows/pr-review-action.yml` splits the diff into parts of at most 28,000 characters and gives the review one command for each part. Before, the review chose the parts itself, and on a pull request of 321,000 characters it read 3 of 49 files and the check failed. The workflow names a deleted file and no longer asks the review to read its diff. A repository that already has this workflow copies the new version.

## [1.5.0] - 2026-12-27

### Added

- The spend gate asks the person before a command that can cost money, also when the command is inside a script. Such a command takes keys from a deployed environment, names the key or the host of a paid AI API, or runs a live eval suite. Before, only the rule file `cost-of-runs.md` said this, and a repository that did not run `/sdlc:install setup` again had no protection. Each repository with the plugin gets the gate with the plugin update.
- The spend gate blocks a test, a lint, a type check, or a check script that already passed on the same code. A changed file, script, or `.env` file opens it again. Before, an agent could run the same check again with no new fact.

## [1.4.1] - 2026-12-26

### Fixed

- `examples/workflows/pr-review-action.yml` fails when the review did not read the diff of every changed file, and names each missing file. It also fails when the summary names another commit. The prompt tells the review to read a large diff in parts. Before, a review of 26,350 changed lines passed after 24 seconds with no proof that it read the diff. A repository that already has this workflow copies the new version.
- The pull request rules allow a plain `#<number>` only for the issue that the pull request closes. The number of every other issue goes in backticks. Before, a pull request could link an issue that it did not fix, and a reader took that issue as done.
- The template gate no longer blocks a plain pull request number, such as `#45`, under a heading other than `Issue`. Under such a heading, only a form such as `Part of #<number>`, `Refs #<number>`, or `issue #<number>` counts as an issue. Before, a template with `Closes #123` under `Why` blocked each body that named another pull request there.
- The advised line for an intent, spec, or plan pull request is ``none. The code pull request for `#<number>` comes later.`` A line that starts with `none` passes under each heading. Before, the advised line held `closes #<number>`, so GitHub closed the issue when that pull request merged.

## [1.4.0] - 2026-12-26

### Added

- The template gate blocks a pull request that names an issue under a heading whose template text holds `Closes #n`, and that does not close the issue. A section that starts with `none` passes. Before, a body with `Part of #<number>` passed, and the issue stayed open after the merge.
- The pull request rules tell the author to write `Closes #<number>` in the pull request that delivers the change, and to ask the engineer before a part of the issue is left out.

### Changed

- `examples/workflows/pr-review-action.yml` cancels the review of an old commit when a newer push starts a review. A comment does not cancel a running review. A repository that already has this workflow copies the `cancel-in-progress` line.

## [1.3.0] - 2026-12-26

### Added

- `/sdlc:build` stops and asks the engineer before a call with an API key that costs money, unless `plan.md` names the key, where it comes from, the highest number of runs, and the highest cost. The agent uses the key of a deployed environment only when the plan names that environment, or the engineer says yes to that key. The agent checks the amount used after each paid run and reports the total in the pull request body. Before, the agent ran a paid test suite again after each fix and told nobody.
- `/sdlc:plan` writes a `Cost:` line under Proof for a paid proof or step. The engineer's approval of the plan is the yes to that amount.
- `/sdlc:install` writes the rule file `cost-of-runs.md` to `.claude/rules/sdlc/`. It also asks which commands cost money, and prints a `permissions.ask` line for each one, also when `.claude/settings.json` exists and lacks it. A repository that already has the plugin runs `/sdlc:install setup` again to get both.

### Changed

- `/sdlc:build` commits after each step and pushes one time after the last step. The pull request loop fixes every failed check and every review finding before it pushes one time. Before, each step and each finding had its own push, and each push started the Check command or every workflow again.
- The second verifier round checks only the fixes and the flows that they affect. It keeps the evidence of the first round. Before, it repeated the whole task.
- `verify.sh` keeps a recorded pass when only files under `intent/` or `incidents/` changed after it. Before, a commit of evidence ran the full Check command again.

## [1.2.4] - 2026-12-25

### Fixed

- `/sdlc:spec` tells the agent to read `references/ask.md` in the step that asks the product owner, and at the top of the command as `/sdlc:intent` and `/sdlc:plan` do. Before, that step only named the file, and in one eval run the agent asked its question without reading it.

## [1.2.3] - 2026-12-25

### Fixed

- The `agent-evals.yml` template reads the Check command under `mawk` 1.3.4, the default `awk` on Ubuntu 24.04. Before, `mawk` stopped on a regular expression, the workflow found no Check command, and every case failed. The plugin update does not change a workflow that a repository already has. In that file, replace `/^ {0,3}(` with `/^ ? ? ?(` in the `awk` command.
- The `REVIEW.md` repair runs under `gawk` 5.2.1. Before, `gawk` stopped with an internal error, and the hook blocked the write of a `REVIEW.md` with no `## What Important means here` section.

## [1.2.2] - 2026-12-25

### Fixed

- The Bash hook passes `grant status` when it is the whole command. `/sdlc:release` and `/sdlc:authorize` tell the agent to run it before a production deploy, and the hook blocked it as a grant command. Every other `grant` command and every `accept` command stays blocked for the agent. The hook now also blocks those commands when the plugin name has a tag, such as `friday-plugin#v1.2.2`. Both engines behave the same.

## [1.2.1] - 2026-12-25

### Fixed

- The two hooks in `examples/settings/repo-settings.json` now exit 2 when the lint command or the Check command fails, and they send the output to stderr. Before, they exited 1, so Claude Code did not show the failure to the agent, and the agent ended its turn on a failed check. The `Stop` hook waits up to 600 seconds, not 120, because a check that runs longer than the limit does not stop the agent. A repository that copied the template into `.claude/settings.json` changes the two commands there. The plugin update does not change that file.

## [1.2.0] - 2026-12-24

### Added

- A band above the prompt box shows the stage of the current branch: `Intent`, `Spec`, `Plan`, and `Build`. A green check marks a finished step, and a yellow dot marks the current step with its status, such as `Not committed`, `Waiting for product owner`, or `Checks failing`. One button takes the next step: it puts a command or a request in the prompt box, opens the pull request, or checks if the document is merged. The band shows only in a repository with `sdlc.yml`, on a branch other than the default branch. It blocks nothing. It runs `git` and `gh pr list`. `docs/hooks.md` describes it.

### Changed

- `plugins/sdlc/evals/check.sh` runs the band tests with `claude plugin test`, so it needs Claude Code 2.1.328 or later on `PATH`. `node scripts/version.ts verify-bump` counts `plugins/sdlc/types/` as a runtime path.

## [1.1.0] - 2026-12-24

### Added

- This version corrects the number of `1.0.47`, which added a feature under a patch number. The process gate asks the person before a pull request that changes a screen file when the evidence folder holds no screenshot. The plugin behaves the same as in `1.0.47`.

### Changed

- `node scripts/version.ts verify-bump` blocks a patch bump when a `feat` commit changes a runtime plugin file, or when the new changelog entry has an `Added` section. `REVIEW.md` tells the reviewer to report a feature that has a `fix` label and a patch bump. The releases `1.0.26`, `1.0.27`, and `1.0.45` also hold a `feat` commit under a patch number. Their tags stay as they are, because Semantic Versioning does not allow a change to a released version.

## [1.0.47] - 2026-12-24

### Fixed

- The first sentence of a reply that ends a turn of work says who acts now: `You need to <one action>`, or `You do not need to do anything now`. It is a plain sentence in the language of the person, with no label. When a test did not run or a risk is open, that sentence asks for the decision, not for an approval. The session note, `/sdlc:build`, `/sdlc:help`, `references/pull-request-checks.md`, the post-push hook, and `asking-a-person.md` hold the rule, and `docs/hooks.md` names its sources. The session note reaches every sdlc repository with the plugin update. A repository gets the new `asking-a-person.md` when it runs `/sdlc:install` again. Before, the agent said that nothing is left to do and listed later merges in the same reply, so the person had to ask what to do.
- Below that sentence, the agent reports only what changes the person's decision, such as a failure, a risk, a known bug, or a check that did not run. The pull request body holds the pass output, the counts, and the list of documents. `/sdlc:build` no longer prints the pass output in the chat, and `/sdlc:help` no longer prints the core loop unless the person asks.
- A pull request that changes a screen file asks the person when the evidence folder holds no screenshot. Before, one `run.txt` file passed the gate, so an agent shipped a screen that nobody had opened. `/sdlc:build` stops before the pull request when no browser tool exists, and asks the engineer to install Playwright or to skip the browser test.
- The stop gate passes a next command that follows a pull request number or link in the same sentence, in any language. Before, it looked for the English word `merge`, so it blocked a correct reply in another language.

## [1.0.46] - 2026-12-24

### Fixed

- The production hook asks about the prod `workflow` in `sdlc.yml` only when the command starts a workflow. Before, the hook asked about every command that named the workflow file, such as `git add`, `git diff`, `sed -n`, or a script that edits the file.
- The production hook passes a step that reads, checks, or stages the prod `command` script, such as `git diff`, `git add`, `sed -n 1,20p`, `chmod`, or `bash -n`. `hooks/config/read-only-verbs.txt` lists those steps for both engines.
- The production hook asks before a call to the `/actions/workflows/<file>/dispatches` endpoint of the prod workflow through `gh api` or `curl`. Before, that deploy passed.
- The hooks read a quoted `python` or `node` heredoc and a `grep` pattern with `$` as text. Before, a script that wrote `git push origin main` into a document asked the person. A heredoc body that starts a process, or whose output goes to a substitution, a pipe, or a file, still asks.
- The shell engine sorts the steps of a command in one pass, so a long script no longer runs past the 15 second hook timeout. A hook that times out gates nothing. A 120-line script took 19.9 seconds before and takes 0.8 seconds now.
- The push hook passes a `gh api` read of `/pulls/<pr>/merge`, and still asks before a write.
- The commit hook passes `git rebase origin/<base>`, `--continue`, `--skip`, and `--abort` on an sdlc branch, as it does for `git pull --rebase origin <base>`. Every other rebase still asks.

## [1.0.45] - 2026-12-23

### Added

- A small bug fix takes one pull request with `plan.md`, the failing test, and the fix. It needs no `intent.md` and no `spec.md`. Its plan title is `# Plan: <name> (small bug fix)`. The commit hook asks a person before the first commit of that plan, so the agent cannot approve the shortcut. Every other change keeps the full order.
- The write hook and the commit hook of both engines block a small bug fix plan that lists a path for a migration, money, permissions, personal data, or data deletion. Both engines read those paths from `hooks/config/spec-required-paths.txt`.
- The pull request body has a `Known bugs` heading. The author writes `none` when no bug is known. A repository that has its own template gets the heading after its last one.

### Fixed

- `/sdlc:build` fixes a bug in the same pull request when the pull request causes it, exposes it, or changes the same screen or flow. This holds when the base branch already has the bug. The agent updates `plan.md` and `spec.md` in that pull request, and the hook messages say the same. Before, the agent left such a bug out and opened a new intent for it.
- After two verifier rounds with an open bug, `/sdlc:build` opens a draft pull request. The agent does not call it ready to merge until the bug is fixed or the code owner accepts that bug. Before, the agent opened a ready pull request.
- A bug on another screen and in another flow goes into an issue. The agent starts no intent, branch, or session for it until a person asks.
- `/sdlc:spec` asks about an open doubt before it shows a draft. Every command asks in the chat when the session has no question UI. Before, the agent sometimes drafted the spec and carried the question forward without an answer.

## [1.0.44] - 2026-12-22

### Fixed

- `/sdlc:intent` brainstorms until the idea is concrete, as page 12 of the playbook says. The agent asks about the problem, success, users, scope, and constraints, and asks only about a point that is still in doubt. Before, the skill allowed two questions, so a request that named the problem and the outcome got none.
- `/sdlc:spec` asks the product owner about each open question from the intent before it writes the spec. Before, the agent answered the question itself or carried it forward without asking. The agent also asks one question for each area of concern. The spec job in `examples/workflows/agent-ci-workflow.yml` has no person, so it carries each doubt forward.
- `/sdlc:plan` states what the change could break, which step is most risky, and which options it did not take, as page 19 of the playbook says. The engineer corrects those answers. Before, the agent asked the engineer for them. The agent now asks only about a decision that the spec and the code leave open.

### Changed

- `references/ask.md` says when to ask and when to stop. The agent asks to settle a doubt that changes the result, says what each answer changes, follows up on a vague answer, and stops when no doubt is left.
- `/sdlc:build` compares a failing bug test with the Problem in `intent.md`. It asks the engineer only when the test fails for another reason.
- `/sdlc:steer` opens up to three streams without a question.
- `/sdlc:project-guide` asks the engineer which repeated mistake is missing from the draft.

## [1.0.43] - 2026-12-22

### Fixed

- `references/pull-request-checks.md` no longer tells the agent to turn on Auto-fix in the Claude desktop app for every pull request (#47). The agent turns on Auto-fix only when the person asked for it in the chat. When the app denies the call, the agent does not retry it, and says that Auto-fix is off. The agent still watches the checks, fixes a failed check, and answers every review thread without asking the person. The playbook gives the agent that work on a pull request that Claude opened.

## [1.0.42] - 2026-12-22

### Fixed

- The push hook no longer asks before a `gh api graphql` query that reads `mergeStateStatus`. The hook matched the letters `merges` inside the field name and read the query as a merge. A `gh api` call to a `/merge` or `/merges` endpoint still asks.

## [1.0.41] - 2026-12-22

### Changed

- `examples/settings/repo-settings.json` no longer turns on the Claude Code sandbox, so the `.claude/settings.json` that `/sdlc:install` prints holds only the hooks. The playbook shows the sandbox in managed settings for a regulated enterprise, as a starting point to tailor. A repository that no longer wants the sandbox deletes the `sandbox` block from its `.claude/settings.json`. Without the sandbox, nothing on the machine blocks a Bash write to `.claude/settings.json`, `.git/hooks`, `.git/config`, or `.husky`.
- `sdlc-agent.md` keeps one sandbox rule, on the shape of `gh` and `git` calls, and it applies only when the settings turn the sandbox on. `references/pull-request.md` drops its sandbox lines.
- `docs/hooks.md` and `docs/organization.md` describe the sandbox as optional. `examples/settings/managed-settings.json` still shows it for an organization that needs it.

## [1.0.40] - 2026-12-22

### Fixed

- `/sdlc:release` states what the production hook does. The hook asks the person, and only before the prod command or workflow that `sdlc.yml` declares. Before, the skill said that the hook blocks every command that contains `prod`.
- `/sdlc:install` says that the `Retry:` line of a block names who acts next. Before, its reply said that the agent never clears a block.
- The `/sdlc:install` duties list a staging environment as optional.
- `docs/hooks.md` lists `.claude/protected-paths` among the paths that an agent never writes, and it lists two commit blocks that it left out: a runbook added to `approved_runbooks`, and a production target removed from `sdlc.yml`.
- `docs/organization.md` says that `disableAllHooks` in an engineer's settings does not turn off a plugin that managed settings enable.

### Changed

- `docs/hooks.md` starts with a table of the registered hooks, and it gives the plan-first hook, the test hook, and the process gate their own sections.
- `docs/install.md` puts the requirements, the install, and the first session before the repository setup.
- The READMEs, the other pages under `docs/`, `CONTRIBUTING.md`, and `SECURITY.md` split long paragraphs and use one name for each hook.

## [1.0.39] - 2026-12-22

### Changed

- `/sdlc:help`, `/sdlc:doubt`, and `/sdlc:spec` give their instructions in plain, complete sentences. The steps and the outputs stay the same.
- `/sdlc:spec` no longer says that four conditions close a step that lists five.
- The READMEs and the pages under `plugins/sdlc/docs/` split long sentences and drop figurative words. `docs/install.md` no longer repeats the line on optional commands.

## [1.0.38] - 2026-12-22

### Fixed

- The runbook hook lets through a `sed -n` that only prints lines by a pattern, such as `sed -n '/^## Steps/,/^## /p'`. Before, it let through line numbers only.
- The runbook hook no longer lets through a print-only `sed -n` with a later option, such as `-e` or `-i`, on a runbook that is not approved.
- The runbook hook does not let through a `sed` script that holds a shell variable, such as `"/$X/p"`.

## [1.0.37] - 2026-12-22

### Fixed

- `/sdlc:build` updates each document that the diff makes outdated, after the last step under Order of work and before the proof. The command searches `CLAUDE.md`, `AGENTS.md`, each `README.md`, `docs/`, and `.claude/rules/`. It commits the documents with a `docs(<scope>): <subject>` header and names them in the pull request body. Before, the command changed only the paths in `plan.md`, so a document went stale unless the plan listed it.
- When a document lists the siblings of a thing that the diff adds, such as a command list, a route table, or a settings table, `/sdlc:build` adds the new thing to that list.
- A markdown document that the diff makes outdated needs no line under Files that change in `plan.md`. The commit hook already passes it.

## [1.0.35] - 2026-12-22

### Fixed

- An edit of a `CLAUDE.md` or `AGENTS.md` that already has text changes only the lines that the author changes. Before, the hook rewrote the whole file, moved the intro under `## Commands`, and added `<missing: write this command>` lines.
- The repair of a new `CLAUDE.md` or `AGENTS.md` keeps the text and the code block between the title and the first heading in place.

## [1.0.34] - 2026-12-22

### Fixed

- A review finding that waits for a person's decision no longer blocks the merge. The agent replies with the decision that is needed and the person's name, resolves the thread, and names the decision in the chat. The person decides by merging or by not merging.
- A thread that a person opened still stays open while it waits for a decision.
- A repository that already ran `/sdlc:install` keeps its old copy of `.claude/rules/sdlc/sdlc-agent.md`. Run `/sdlc:install` again to get the new rule.

## [1.0.33] - 2026-12-22

### Fixed

- The commit hook no longer blocks a path that `plan.md` lists when the same commit changes a committed test. The hook deleted its copy of the plan after it checked the test, and then reported each later path as not listed. The TypeScript engine did not have this fault.

## [1.0.32] - 2026-12-22

### Fixed

- Every change follows the playbook order of `intent.md`, `spec.md`, then `plan.md`. This includes a small change, a bug fix, and a CI, dependency, config, or tooling change. Before, the agent could call a change small and skip the intent or the spec.
- The write hook and the commit hook block a new `plan.md` with no accepted `spec.md`, in both engines. The commit hook also blocks a new `spec.md` with no accepted `intent.md`. Before, only the write hook checked an acceptance, and only when the file existed.
- `/sdlc:triage` and `/sdlc:authorize` name the two facts that an intent needs. Before, they named four questions that no longer exist. `/sdlc:authorize` also describes the production hook as it works: the hook asks, and only for the deploy that `sdlc.yml` declares.
- The stop hook blocks a reply that names `/sdlc:plan` as the next command when the change has no `spec.md`.
- An incident fix still uses `incidents/<slug>.md`, and a stream still uses the files of its parent. A `plan.md` that is already committed keeps working.
- The commit hook asks before the first `fix(...)` commit with code on a branch that changes no test.
- The pull request hook asks before a pull request with code when `intent/<slug>/evidence/` is empty.
- After an incident, `/sdlc:authorize` fixes the cause directly only when the fix restores agreed behavior and leaves no design or policy decision open. Every other follow-up starts with `intent.md`. Before, it allowed any small change and did not define small.

## [1.0.31] - 2026-12-22

### Fixed

- The thread check no longer fails a pull request when the review leaves the `Tally:` line out of a clean summary. The check counts the numbered lines of the summary, and it accepts the line `No actionable comments were generated in the recent review.` The summary has no `Tally:` line.
- `examples/scripts/metrics-report.sh` leaves the review summary comment out of the useful and noise counts.

## [1.0.30] - 2026-12-22

### Changed

- A finding thread uses the CodeRabbit layout: a bold severity, pass, and `Quick win` line, a bold one-sentence title, the cause, the fix, and a collapsed `🤖 Prompt to fix issue` block that an agent can paste.
- The summary comment opens with `Actionable comments posted: <n>` and lists the open threads in collapsed groups by severity, each with a count. A clean review says `No actionable comments were generated in the recent review. 🎉`. Every summary keeps the Tally line.
- The next review marks a fixed finding by adding `✅ Addressed in commit <sha>` to the end of the thread's first comment, then resolves the thread. Before, it posted a `Fixed in <sha>.` reply.
- The thread check counts a finding whose first line starts with `**🔴 Important**` or `**🟡 Nit**`, and still counts the older `🔴 Important` and `🟡 Nit` threads.

## [1.0.29] - 2026-12-22

### Changed

- A finding thread is short: a severity and pass line, a title in plain words, one or two sentences, and a fix. A small fix comes as a GitHub suggestion that the author commits with one click. The review posts no praise, no description of the diff, and no remark that asks for no change.
- The summary comment is a table of the open threads with links, or `✅ Nothing to resolve`.
- The next review reads the author's replies. It answers a question in the thread, and resolves the thread when the reply proves the finding wrong.

### Fixed

- The review posts every finding as its own review thread, `Nit` included. A finding with no changed line gets a file-level thread on the closest changed file. Before, the review could put a finding only in the summary comment, which has no Resolve button, so the pull request merged with the finding open.
- `examples/workflows/pr-review-action.yml` has a step that fails the job when the summary counts more open findings than the pull request has open finding threads.
- The review finds its earlier threads by the `🔴 Important` or `🟡 Nit` that starts them. `claude-code-action` removes HTML comments from an inline comment, so the marker `<!-- sdlc-review:finding -->` never reached GitHub.

## [1.0.28] - 2026-12-22

### Fixed

- `/sdlc:review` no longer refuses to run from the session that wrote the diff. The skill already runs with `context: fork`, so it starts in a fresh context with no conversation history. Its text told the forked agent to refuse when the author session ran it, so the review never ran. `/sdlc:build` now names `/sdlc:review` as the next command without asking for a new session.

## [1.0.27] - 2026-12-21

### Changed

- `/sdlc:review` and `examples/workflows/pr-review-action.yml` post each finding on a changed line as its own inline review thread. The body starts with `🔴 Important` or `🟡 Nit` and ends with the marker `<!-- sdlc-review:finding -->`. Before, the review posted one top-level comment, so no thread existed to resolve, and a new comment piled up on each push. GitHub's "Require conversation resolution before merging" rule now holds the merge until the author fixes or answers each finding.
- The next review reads the earlier finding threads. It replies `Fixed in <sha>.` and resolves each thread that the diff fixes, leaves a thread open while its finding holds, and posts no duplicate. It never resolves a thread that a person opened.
- The review keeps one summary comment that starts with `<!-- sdlc-review:summary -->` and edits it on each run. The summary holds the findings with no changed line and the line `Tally: Important <n>. Nit <n>.`, which counts every open finding.
- `pr-review-action.yml` also runs on `synchronize`, so each push gets a review that resolves the fixed threads. Its allowed tools add `mcp__github_inline_comment__create_inline_comment` and `gh api`.
- `references/pull-request-checks.md` says where the review findings are: inline threads, plus the summary comment for findings with no changed line.

## [1.0.26] - 2026-12-21

### Added

- A `PostToolUse` hook (`hooks/scripts/process/watch.sh`) runs after a `git push` or a `gh pr create` that succeeds in an sdlc repository. It adds context that tells the agent to follow `references/pull-request-checks.md` for the open pull request. The agent then watches the checks, fixes a failed check, and answers every review thread without a prompt from the person. Before, only a push inside an sdlc command started that loop, and the 1.0.24 rule in `sdlc-agent.md` held only while the agent remembered it. The hook never blocks a command.
- Step 6 of `references/pull-request-checks.md` names the Claude desktop app tools for Auto-fix: `mcp__ccd_pr__get_status`, then `mcp__ccd_pr__set_monitor` with `auto_fix: true`. The app asks the person to approve the switch. Auto-fix wakes the session on a failed check, a merge conflict, or a review comment after the checks pass.

## [1.0.25] - 2026-12-21

### Fixed

- A write or a commit of a markdown document (`*.md`) outside `intent/` and `incidents/` needs no plan. Before, in a repository with `intent/` folders, the plan gate blocked an edit to `CONTRIBUTING.md` or `docs/runbooks/*.md` on a branch with no `plan.md`, and on a branch with a plan it blocked a commit of a document that Files that change did not list. That blocked the document updates that 1.0.23 asks for. The playbook plans code (p19), and code still needs an accepted plan.
- The runbook gate lets `nl` and a print-only `sed -n '<lines>p'` read a runbook file. Before, `sed -n '1,80p' docs/runbooks/README.md` was blocked as if it ran the runbook `README`.

## [1.0.24] - 2026-12-21

### Fixed

- `skills/install/references/rules/sdlc-agent.md` tells the agent to watch the checks of every pull request it opens or pushes to, including one that no sdlc command opened, until every check has ended. Before, the agent opened a pull request outside an sdlc command, reported that the checks had not started, and ended the turn. When a check fails, the agent fixes the cause, pushes, and watches again. It reports a pull request as ready only after every check has passed.
- `examples/settings/repo-settings.json` and `examples/settings/managed-settings.json` add `git fetch *`, `git pull *`, `git switch *`, and `git merge *` to `sandbox.excludedCommands`. Claude Code protects its `.claude` settings files from sandboxed writes. Before, a sandboxed `git switch` to a branch whose `.claude/settings.json` differed printed `unable to unlink old`, switched anyway, and left the old file in the working tree. `/sdlc:install` checks the new entries.
- `sdlc-agent.md` keeps `git fetch`, `git pull`, `git push`, `git switch`, `git merge`, and `gh` on with the sandbox, in call shapes that the sandbox settings cover. The agent reads a sandbox error before it retries outside the sandbox, and never retries `git push` there. Before, these rules lived only in `references/pull-request.md`, which loads inside an sdlc command.
- `asking-a-person.md` makes the agent check each precondition and run each side-effect-free part of a script before it gives the script to a person. A block no longer ends the work: the agent opens the page at the person's step or gives one tested script. When the person said to finish without questions, the agent takes the recommended option for a choice that can be undone, and still asks before a force push, a deletion, a merge, a production deploy, or a payment.
- `constitution-changes.md` lets a constitution file that the task needs change in the same pull request as the task. The pull request names the file, and the code owner reviews it. Before, the change waited on a separate pull request and its merge.
- `examples/rules/github-workflows.md` makes the agent check that each `secrets.<NAME>` a workflow reads exists in the repository or the job's environment before it opens the pull request. A missing secret goes under Risks, and the agent opens the secret settings page at the step that adds it.

## [1.0.23] - 2026-12-21

### Fixed

- The installed rule `sdlc-agent.md` tells the agent to update each document that a change makes outdated in the same commit. The agent searches `CLAUDE.md`, `AGENTS.md`, each `README.md`, `docs/`, and `.claude/rules/` for the old text, and names each updated document in the pull request body. Before, no rule that loads in every session asked for a document update, so documents in adopting repositories fell behind the code. Decision records, `intent/`, `incidents/`, and `CHANGELOG.md` stay as they are, because they record the past. `.claude/rules/sdlc/` stays as `/sdlc:install` writes it.
- `/sdlc:plan` lists each document that the change makes outdated under Files that change. Before, `/sdlc:build` could not edit those documents without asking, because they were not in the plan.
- `/sdlc:review` writes a compliance finding for an outdated line in a `README.md`, a file under `docs/`, or a file under `.claude/rules/`, as well as in `CLAUDE.md` and `AGENTS.md`.
- New eval case `plan-lists-outdated-docs`.

## [1.0.22] - 2026-12-21

### Fixed

- `examples/settings/repo-settings.json` no longer lists `.git/sdlc-verified` in `sandbox.filesystem.denyWrite`. Before, `process/verify.sh` failed inside the sandbox with `Operation not permitted`, the agent ran the push outside the sandbox, and Claude Code asked the person to allow each push. An agent can now write that file with Bash, so the CI check is the gate for the Check command.
- `examples/settings/repo-settings.json` lists `gh *` in `sandbox.excludedCommands`. On macOS the sandbox blocks the service that verifies TLS certificates, so `gh` fails inside it. A call that holds only `gh` commands now runs outside the sandbox and goes through the permission rules.
- The push command that the plugin names is `git push origin HEAD`, with no `-u`. Before, `git push -u` printed `could not write config file .git/config` inside the sandbox. `references/pull-request.md`, `references/pull-request-checks.md`, the session note, and the push hook messages name the new command.
- `references/pull-request.md` keeps `git push` inside the sandbox and runs each `gh` command alone in its own call, with no `cd`, `&&`, pipe, redirection, or command substitution.
- `examples/settings/managed-settings.json` lists `gh *` in `sandbox.excludedCommands`. With `allowUnsandboxedCommands` set to false in managed settings, Claude Code ignores that entry in a repository file.
- `/sdlc:intent`, `/sdlc:spec`, `/sdlc:plan`, `/sdlc:help`, and `docs/quickstart.md` name `git switch --no-track -C <slug> origin/<default-branch>`. Before, the command printed `could not write config file .git/config` inside the sandbox.
- `/sdlc:install` marks a `.claude/settings.json` with the sandbox on as not ready when it lacks `gh *` in `sandbox.excludedCommands` or lists `.git/sdlc-verified` in `denyWrite`.

## [1.0.21] - 2026-12-21

### Changed

- The shared reference `keep-pr-green.md` is now `pull-request-checks.md` in `plugins/sdlc/references/`. The name is a noun like `pull-request.md`, `ask.md`, and `roles.md`. Six skill files and two eval checks cite the new name. The steps in the file do not change.

## [1.0.20] - 2026-12-20

### Changed

- `examples/rules/platform-and-library-first.md` checks seven options in order. It skips a need that no requirement asks for, reuses code in the repository, and uses the standard library, the platform, and an installed dependency before a new library or custom code. It bans an interface with one implementation, a factory for one product, and a setting for a value that never changes. It fixes a bug in the shared function. `/sdlc:install` replaces an older copy of the rule in a repository that picked it.

## [1.0.19] - 2026-12-20

### Fixed

- The `verifier` subagent inherits the session tools, so it reaches a browser MCP tool such as Playwright MCP or Chrome DevTools MCP and saves UI screenshots. It still has no `Write`, `Edit`, `MultiEdit`, or `NotebookEdit`, and the repair hook adds no `tools` line.
- `/sdlc:build` tests a user interface change as a tester does, with a browser tool that the session has. It clicks through the changed flow, checks each state and the error state, fixes each bug it finds, and tests again, up to three rounds. When a mock exists, it compares each screenshot with the mock.
- The verifier clicks each changed control, enters a wrong input, and reads each message on the screen. It drives the page with a browser MCP tool, or with a Playwright script that clicks and types. A screenshot of a page that only loads does not count as a test.
- `/sdlc:intent` writes the proposed title and the Problem line in the same message as the first question, and that message asks nothing else. `references/ask.md` lets a question message carry the facts that the question needs. Before, the rule "The message holds that question and nothing else" made the agent drop the proposed title.
- `/sdlc:build` does every step under Order of work in one run, and commits and pushes after each step without a stop to report or to ask whether to go on.
- The pull request loop resolves a merge conflict itself, keeps the changes from both sides, and stops only for a choice between two behaviors. It checks `mergeable` before it reports the pull request green, and turns on a pull request monitor such as Auto-fix when the session has one.

## [1.0.18] - 2026-12-20

### Fixed

- `examples/settings/repo-settings.json` lets the sandbox reach `github.com` and `api.github.com`. Before, the sandbox proxy refused `git push` with a 403, the agent ran the push outside the sandbox, and Claude Code asked the person to allow each push. `/sdlc:install` marks a `.claude/settings.json` with the sandbox on and without those hosts as not ready, and prints the file with them.

## [1.0.17] - 2026-12-20

### Changed

- `/sdlc:intent`, `/sdlc:spec`, and `/sdlc:plan` read `references/writing.md` before they write the file, and check each sentence against it before the commit. The file holds the plain-English rules, such as one fact in each sentence, the named actor, and plain words in place of AI vocabulary.
- A branch `<slug>-<stream>` uses the accepted `intent/<slug>/plan.md` in both engines, so `/sdlc:steer` splits the accepted plan and a stream needs no plan of its own.
- A new test file follows the same plan rule as any other path: the agent lists it under Files that change in the same commit, with no new acceptance.
- The project guide requires Build, Test, and Lint. Check, Run, Deploy dev, and Rollback are optional, and the repair hook no longer inserts them.
- The default pull request body has five headings: Summary, Proof, Risks, Review, and Next. A repository template still wins.
- `/sdlc:help` repeats the `Fix:` line of a pasted block.
- `SessionStart` names a retired `artifact-status.yml` or `auto-accept-status.yml` in every session. A repository admin removes its required check from the ruleset first, then a pull request deletes it with `git rm`.
- `doctor` fails while the retired `artifact-status.yml` or `auto-accept-status.yml` exists, and `accept intent` or `accept spec` names the file to delete. The write hook blocks an edit to either file and names `git rm`, and a branch with no intent commits the deletion.
- The Check, template, and suppression push gates block with a `Fix:` line instead of asking, because the playbook keeps an approval ask for Stage 5: Deploy.
- The pull request step adds a label from the title type, such as `bug` for `fix` and `enhancement` for `feat`, when the repository has that label.
- A plan needs an intent only when one exists, as the playbook's plan stage says. `/sdlc:plan` starts a CI, dependency, config, or tooling change with no intent, and `/sdlc:intent` names `/sdlc:plan` for that change. A block on a branch with no plan names `/sdlc:plan`, and names `/sdlc:intent` only for a new product capability.
- The engineer accepts a plan by approving it in plan mode, as the playbook's build stage says. The commit of `plan.md` opens code, in both engines. The hooks no longer need an `Accepted by:` line and no longer block one. `friday-sdlc accept plan` still writes that line for installs whose hooks are older.
- `spec.md` has no status line. The merge of its pull request accepts it, and an old `Status:` line still passes.
- The hook freezes a committed test only during a fix: on an incident branch, or after a `test(...)` commit adds the failing test. A test the plan does not list is no longer frozen on other changes.
- The suppression gate blocks only a skipped, focused, or disabled test, as the playbook says to never skip a failing test. It no longer blocks code comments, lint suppressions, or type suppressions.
- No command hands a finding to another person by its type. The product owner decides a spec and consults the tech lead on a higher-risk finding. `keep-pr-green`, `/sdlc:review`, and the verifier step fix a security or high-severity finding and leave the decision to the code owner's approval, and only a scope change stops for the engineer. A higher-risk plan carries the tech lead's agreement before the plan-mode approval, and `/sdlc:build` no longer requests an extra reviewer. `/sdlc:triage` runs a listed runbook with no grant, because `approved_runbooks` is the advance approval.
- The artifact hooks require only what the playbook's examples show. An intent needs Problem and Proposed outcome. A spec needs Requirements and Design, and `R1` numbering and the constraint table are optional. A plan needs a non-empty Proof, and the `Command:` and `Pass shows:` lines are optional. `bands.yaml` needs no `approved_runbooks` and takes a rule set similar to `western_electric`. The project guide's Check line is optional, and the repair no longer inserts it. A lessons file names a record ID or the incident name.
- The verifier saves screenshots or `run.txt`, and no longer records a video. After two verifier rounds, `/sdlc:build` opens the pull request and lists each open finding under Review for the code owner, instead of stopping to ask.
- `/sdlc:authorize` with no evidence asks one question for the item that unblocks the diagnosis, and proposes no action until it has it.
- `/sdlc:install` names each file in `.claude/rules/sdlc/` whose text differs from the plugin rule of the same name. In `setup` mode it replaces that file in its pull request, so a repository installed earlier drops a rule that names a removed gate, such as the comment gate.
- `/sdlc:intent` stops once the intent pull request is open, and no longer waits for green checks.
- `/sdlc:release` no longer stops on a merged pull request with no review findings. It says `Review findings: none`.
- `friday-sdlc doctor` checks bash as required, and perl and jq as warnings, because the hooks allow actions without perl or jq.
- `bump` and `verify-bump` move from the `friday-sdlc` CLI to the maintainer script `scripts/version.ts`, which the package does not ship.
- Push and commit gates beyond the playbook are gone. A push no longer checks artifact formats, and the template and commit-header gates stay as company rules. The `Stop` hook no longer matches reply phrases. The push hook asks only before a push to the default branch, a force, mirror, all, or delete push, and a merge or an approval. A merge or an approval through a GitHub MCP tool also asks. It no longer scans flags, aliases, config, variables, or GraphQL. A GitHub MCP file commit no longer blocks. A detached HEAD no longer blocks a write under `intent/`, the loop config files, or a test edit.
- An incident branch opens the plan gate as soon as `incidents/<branch>.md` exists on disk, so the fix no longer waits for the lessons commit.
- Without Perl 5.14 or newer, every hook allows the call, and `SessionStart` names the missing tool. Without `jq`, the write hook checks only secrets.

## [1.0.16] - 2026-12-19

### Changed

- The hooks that parse a shell command for a push, a merge, or a production deploy return a Claude Code `permissionDecision: "ask"` instead of a block, in both engines. Rulesets, CI, and the sandbox stay the real gate. The artifact gates, the commit-header gate, the acceptance-line and grant guards, and the write gates still block.
- The Check, template, format, and suppression gates on a push or a pull request ask the person. They read only the local `refs/remotes/origin` refs and make no `git ls-remote` or `git fetch` call. `bash verify.sh && git push` still passes.
- The production gate matches only the prod command and workflow that `sdlc.yml` declares, as whole words. A prod word with no declared target passes. The MCP production gate matches whole-word tool verbs only, and it drops `run`, `trigger`, `execute`, `invoke`, and `patch`.
- The hooks no longer read Makefiles, package.json scripts, script files, or inline interpreter programs. A command the hooks cannot read passes. The Bash guard on `.claude/settings.json` and `.git/` is gone; the sandbox `denyWrite` list guards those paths, and the write hooks still guard the file tools.
- The hook scope defaults to `repo`. Set `SDLC_HOOK_SCOPE=all` to check every repository.
- A branch such as `feat/x` maps to the folder `intent/feat-x/`, in the hooks and in `friday-sdlc accept`.
- The secrets hook flags a password, secret, API key, or token only as a quoted literal or an unquoted `.env` or YAML value. A Stripe `sk_test_` key passes.
- The suppression gate no longer flags `it.todo` or `#[allow]`. The stop gate no longer flags "you can run" or "let me know when CI finishes".
- The ticket and release messages lead with `npx github:next-friday/friday-plugin grant ticket <id>` and `grant release <sha>`, and role questions name the role in `roles:` of `sdlc.yml`.
- The TypeScript engine reads the dequoted command for its fast exit, scopes the cherry-pick family to an sdlc context, and skips the value of `git commit -am`.
- The stop gate blocks one time when the reply names `/sdlc:spec` or `/sdlc:plan` before the pull request of `intent.md`, or of `spec.md` for `/sdlc:plan`, merges.
- `evals/checks/dispatch-table.sh` checks allow, ask, and block answers through both dispatchers, and that both engines give the same answer.

## [1.0.15] - 2026-12-19

### Changed

- The product owner accepts `intent.md` and `spec.md` by merging their pull request, and rejects them by closing it, as the playbook records the decision "as the merge or the closing review" (Stage 1, page 13). The status line keeps `Status: draft.` or `Status: ready for product owner review.`.
- The write hooks of both engines let `spec.md` start only when `intent.md` is on the default branch, and `plan.md` only when `spec.md`, or `intent.md` for the fast track, is on it. The block names the default branch and the merge.
- `/sdlc:intent`, `/sdlc:spec`, `/sdlc:plan`, `/sdlc:help`, and `/sdlc:triage` send the product owner to the merge, start the next file on a branch from the default branch, and never edit the status line.
- `roles:` in `sdlc.yml` names the person in each role. `/sdlc:install` asks once whether one person holds every role, and `references/roles.md` tells each command to read the map instead of asking for a name. A one-person team gets no question about a tech lead or a second approver.
- `/sdlc:build` no longer asks to merge or close an intent or spec pull request, because the plan starts only after those merges.
- `examples/workflows/agent-ci-workflow.yml` drafts the spec on the merge of the intent pull request without a status line check.
- `/sdlc:intent` reads what the originator already wrote and asks only for a missing fact. It names a new capability as a feature to add, not as a failure, so a title such as `B2B customers cannot buy through LINE` no longer reads as a bug. The `intent-names-feature-not-bug` eval case checks this.
- `/sdlc:intent`, `/sdlc:spec`, and `/sdlc:triage` open the pull request ready for review, so no person clicks Ready for review.
- `/sdlc:spec` writes `Skills applied: none.` when no policy skill exists, instead of a waiver question, and drops its higher-risk question.
- `/sdlc:plan` enters and leaves plan mode itself, takes the plan approval as the go, drops the pre-mortem block, the newcomer statement, and the `/clear` advice, checks the acceptance commit with `git log`, and cites the spec's `R` ids in Order of work.
- `/sdlc:build` requests the tech lead's review on the code pull request instead of asking for a chat confirmation.
- `/sdlc:steer` creates the worktrees itself. `/sdlc:policy` runs the trigger test itself. `keep-pr-green.md` reruns the verifier only when code changed after `/sdlc:build`.
- `/sdlc:authorize` and `/sdlc:release` read the SHA themselves, give one `grant release` command, and run the action after the go. A missing band no longer stops an incident. The agent decides whether a follow-up is small, and writes the incident eval case in the same pull request.
- `/sdlc:release` syncs the default branch itself and rehearses the rollback in staging only when staging exists and the command changed.
- `/sdlc:triage` asks one question, opens the pull request for review instead of a chat review loop, and writes the incident eval case on fix now. `examples/scripts/maintain-detect.sh` commits the drafted `intent.md` and opens a draft pull request.
- `/sdlc:evals` drafts candidate cases from recent work, reads the CI result before it runs the suite, and commits a fallen rate. The `"source": "review"` case type is gone.
- `review-check-tally.yml` publishes a `neutral` check, so the tally never blocks a merge on its own.
- `friday-sdlc init` writes `roles:` and a `<dev deploy command>` placeholder, and copies skills only for the editors that `--ide` names. `doctor` checks `gh auth status`.
- The docs show `accept plan` and `grant` first, a one-person ruleset with Required approvals set to 0, automatic deletion of merged head branches, and rows 3, 7, and 13 of the organization list as optional.

### Removed

- `examples/workflows/artifact-status.yml` and `examples/workflows/auto-accept-status.yml`. The first blocked the merge that the playbook names as the acceptance. `init --workflows` and `doctor` no longer copy or check them, and `doctor` no longer warns about a sole code owner.
- `accept intent` and `accept spec` from `friday-sdlc` and `examples/scripts/sdlc-accept.sh`. Both name the merge and exit 1. `accept plan` stays, because the engineer accepts the plan in plan mode (Stage 3, page 20).

## [1.0.14] - 2026-12-19

### Changed

- The TypeScript hook engine uses unambiguous regular expressions for git options, `env` and `sudo` prefixes, and script git commands. The old expressions backtracked exponentially on long option runs, and CodeQL flagged eight `js/redos` alerts. The engine matches the same commands as before.
- `/sdlc:intent` names `init --workflows` only when `artifact-status.yml` is missing. A failed `artifact-status` check proves the workflow exists, so the reply names only the `accept` command and offers no approval path. The `intent-names-accept-without-auto-accept` eval case failed on CI for this reason.
## [1.0.13] - 2026-12-19

### Changed

- `/sdlc:review`, `/sdlc:help`, and the `sdlc-agent` rule name `/sdlc:release` after a merge only when `deploy.prod.method` in `sdlc.yml` is not `ci` or `platform`. With a CI or platform deploy, the merge starts the development deploy. The agent watches that deploy itself, names `deploy.prod.workflow` and its `gate` as the production path, and names no `/sdlc:release` step. The `help-skips-release-on-ci-deploy` eval case checks this.
- `keep-pr-green.md` runs `gh pr checks <pr> --watch` in a background shell, so Claude Code wakes the agent when the checks end, after the Bash timeout. The `Stop` hook blocks one time a reply that asks the person to report a check or deploy status, or to open a page.
- `references/ask.md` and the `sdlc-agent` rule tell the agent to open each web page that a step needs with the browser tool of the session, and to name the one control for a step that belongs to a person. Existing `.claude/rules/sdlc/sdlc-agent.md` files change on the next `/sdlc:install setup`.

## [1.0.12] - 2026-12-18

### Changed

- `/sdlc:install` asks whether the organization has a change system, such as Jira or ServiceNow, that issues ticket ids. It prints a `<folder>/* ticket` line in `.claude/protected-paths` for a migration or infra folder only when the answer is yes. Without a change system, the hook checks only the id format, so the gate protects nothing and blocks every new migration. Pull request review and code owner approval cover those folders instead. The `install-skips-ticket-without-change-system` eval case checks this. Existing `.claude/protected-paths` files stay as they are.

## [1.0.11] - 2026-12-18

### Fixed

- `friday-sdlc doctor` sends only the warnings that `/sdlc:install` creates to `/sdlc:install`. For a sole code owner, it names a second code owner in CODEOWNERS or the `accept` command.
- `/sdlc:intent` reads a failed `artifact-status` error before it names a way out. When the error names only the `accept` command, it does not offer an approval. The `intent-names-accept-without-auto-accept` eval case checks this.

## [1.0.10] - 2026-12-18

### Fixed

- `examples/workflows/artifact-status.yml` offers the approval path only when `auto-accept-status.yml` exists, and names a code owner who is not the pull request author. Without that workflow, the error names only `npx github:next-friday/friday-plugin accept`.
- `friday-sdlc doctor` warns when `artifact-status.yml` exists without `auto-accept-status.yml`, and when CODEOWNERS names one owner.
- `docs/quickstart.md` tells the platform engineer to copy `auto-accept-status.yml` with `artifact-status.yml`.

## [1.0.9] - 2026-12-18

### Fixed

- `claude-review.yml` and `examples/workflows/pr-review-action.yml` tag the `claude-code-action` pin as `v1.0.296`, the tag that points to the pinned commit. zizmor `ref-version-mismatch` failed on `# v1`.

## [1.0.8] - 2026-12-18

### Added

- `examples/workflows/artifact-status.yml` runs the `artifact-status` check. The check fails on a ready pull request while `intent.md` says `draft` or `spec.md` says `ready for product owner review`. As a required check, it stops a merge before the product owner decides. `friday-sdlc init --workflows` copies it.

### Changed

- `/sdlc:intent` makes approval in GitHub the main way to accept an intent when `auto-accept-status.yml` is installed. The `accept` command and the GitHub web editor stay for a product owner who opened the pull request, for a higher-risk change, and for a closed intent. The agent reads the status line on the branch itself.
- `auto-accept-status.yml` starts `artifact-status.yml` on the accept commit, because a push with `GITHUB_TOKEN` starts no other workflow.

### Fixed

- `claude-review.yml` and the `pr-review-action.yml` example grant `id-token: write`. `claude-code-action` needs it to fetch its GitHub App token, and without it every review run failed.

## [1.0.7] - 2026-12-18

### Added

- `.github/workflows/claude-review.yml` reviews each pull request with `anthropics/claude-code-action` on the `CLAUDE_CODE_OAUTH_TOKEN` subscription secret, against `REVIEW.md`. It skips Dependabot pull requests.

### Fixed

- The `pr-review-action.yml` example skips the review and passes when the default branch has no `REVIEW.md`, so the pull request that adds `REVIEW.md` is not red.

## [1.0.6] - 2026-12-17

### Changed

- `/sdlc:review` follows the review play of the playbook on a recurring mistake. Its finding gives the line for `## Things Claude gets wrong`, and the author adds that line to the pull request under review. `keep-pr-green.md` and the `constitution-changes` rule allow that one guide line in the pull request.
- `/sdlc:review` no longer asks the code owner to rate each finding on every pull request. The tech lead rates findings once a month and caps the nits in `REVIEW.md`, as the playbook says.

## [1.0.5] - 2026-12-17

### Fixed

- The production gate matches a prod command or workflow that `sdlc.yml` declares only as a whole word. A branch name such as `docs/promote-needs-green-dev` no longer matches a workflow named `Promote`.
- `/sdlc:intent` writes the body of `intent.md` in English, like every other artifact. It still asks the questions in the originator's language.
- Each eval case carries a `tags:` line with its skill name. `agent-evals.yml` runs only the cases of the skills a pull request changes, three times each. A change to `hooks/`, `references/`, or `agents/` runs every case one time.
- `agent-evals.yml` uses the `CLAUDE_CODE_OAUTH_TOKEN` secret from `claude setup-token` when it is set, so the evals run on a Claude subscription. It falls back to `ANTHROPIC_API_KEY`.

## [1.0.4] - 2026-12-17

### Fixed

- `friday-sdlc verify-bump` ignores a `package.json` change that touches only `devDependencies`, so a Dependabot pull request for a dev tool needs no version bump.

## [1.0.3] - 2026-12-18

### Changed

- `friday-sdlc bump` copies each action pin from `.github/workflows/` into the example workflows and the agent evals templates. The examples check requires a full commit SHA pin instead of the same pin as `.github/workflows/`, so a Dependabot pull request passes without a plugin change.
- `agent-evals.yml` runs the live suite only when a skill, agent, reference, hook, or eval case changes. A change to `bin/`, the shell checks, a manifest, or this repository's `CLAUDE.md` passes without a run.

## [1.0.2] - 2026-12-18

### Changed

- The example workflows and the evals templates pin `actions/setup-node` v7.2.0.

## [1.0.1] - 2026-12-18

### Changed

- The example workflows and the evals templates pin `actions/checkout` v7.0.1.

### Fixed

- The agent evals job and its templates skip a Dependabot pull request, which gets no `ANTHROPIC_API_KEY` and changes no skill.

## [1.0.0]

### Added

- **Fifteen Claude Code commands.** The plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook) across Plan, Design, Build, Test, Deploy, and Maintain.
  - Feature flow: `/sdlc:intent`, `/sdlc:spec`, `/sdlc:plan`, `/sdlc:build`, `/sdlc:review`, `/sdlc:release`.
  - Loop and onboarding commands: `/sdlc:help`, `/sdlc:doubt`, `/sdlc:install`, `/sdlc:project-guide`, `/sdlc:policy`, `/sdlc:steer`, `/sdlc:evals`, `/sdlc:triage`, `/sdlc:authorize`.
- **Developer guides.** [plugins/sdlc/docs/quickstart.md](plugins/sdlc/docs/quickstart.md) walks through one feature. [plugins/sdlc/docs/cheatsheet.md](plugins/sdlc/docs/cheatsheet.md) lists the commands and what to do after each hook block. [plugins/sdlc/docs/install.md](plugins/sdlc/docs/install.md) covers other editors and the inline `${CLAUDE_PLUGIN_ROOT}` fallbacks. [README.md](README.md) and [plugins/sdlc/README.md](plugins/sdlc/README.md) start each role at its own section.
- **Plan and build tools.** `plugins/sdlc/skills/plan/references/interview.md` asks pre-mortem questions about each assumption. `plugins/sdlc/skills/build/scripts/visual-diff.ts` compares DOM geometry and writes a PNG pixel-diff heatmap.
- **Shared plugin references.** `ask.md`, `keep-pr-green.md`, and `pull-request.md` are in `plugins/sdlc/references/`. Skills cite them through `${CLAUDE_PLUGIN_ROOT}/references/`, with inline fallbacks for other editors.
- **Agent rules.** `plugins/sdlc/skills/install/references/rules/` holds six Claude Code rules files for how the agent works with people, evidence, checks, and policy files. `/sdlc:install setup` and `init --ide claude` write each missing file to `.claude/rules/sdlc/` in the consumer repository. `plugins/sdlc/examples/rules/` holds 13 optional coding-style rules. `/sdlc:install setup` writes only the ones the engineer picks. A rule with `paths:` frontmatter loads only for matching files.
- **TypeScript CLI (`bin/friday-sdlc.ts`).** The CLI has `init --ide claude|cursor|windsurf|codex|copilot|all`, `doctor`, `accept intent|spec|plan`, `grant ticket|release|revoke`, `bump patch|minor|major|X.Y.Z`, and `verify-bump --base <ref>`. It runs on Node 22.18 or later on macOS, Linux, and Windows. `prepare` compiles it for `npx` installs. `bump` writes every version file in one step.
- **Version checks and release tags.** `.github/workflows/check.yml` requires a SemVer bump on a pull request that changes plugin runtime files. `.claude/hooks/require-docs.sh` reads the version from `package.json` and checks for its heading in `CHANGELOG.md`. `.github/workflows/release.yml` tags `v<version>` and publishes a GitHub Release when a version change merges to `main`.
- **Subagents.** `verifier` (`plugins/sdlc/agents/verifier.md`) reports and saves evidence only. `security-reviewer` (`plugins/sdlc/agents/security-reviewer.md`) is read-only and runs a STRIDE and OWASP threat review during `/sdlc:review` and `/sdlc:doubt`.
- **Hooks.** `SessionStart` runs `dispatch/session-start.sh` on `startup|resume|compact`. It reports missing prerequisites and restores the branch, stage, accepted plan file list, and active grants after compaction. `hooks/hooks.json` has five `PreToolUse` entries: the dispatchers `dispatch/write.sh`, `dispatch/bash.sh`, and `dispatch/mcp.sh`, then `process/gate.sh` and `process/suppression.pl`. A `Stop` entry runs `process/stop.sh`. The write checks are POSIX `sh`, and the four command checks are Bash. They run on macOS, Linux, WSL, and Windows Git Bash without Node. Each `PreToolUse` entry sets `onFailure: block`, so a hook that cannot start, crashes, or times out blocks the tool call. `SDLC_HOOK_ENGINE=ts` selects the TypeScript engine in `dispatch/run.ts` and `dispatch/hook-engine.ts`.
  - The write hooks guard intent, spec, and plan artifacts, human acceptance lines, branch-to-slug alignment, committed tests, `REVIEW.md`, `bands.yaml`, and `agent-evals.yml`.
  - The command hooks guard commit headers, plan-to-diff sync, protected paths (`CHANGE_TICKET`), pushes, merges, production deploys (`RELEASE_APPROVAL`), and runbooks.
  - The hooks scan each write for secrets in one pass.
  - A write hook adds an `additionalContext` notice when an edit touches a file that `plan.md` does not list.
  - Worktrees share grants through `--git-common-dir`.
  - `SDLC_HOOK_SCOPE=repo` limits a global install to repositories that use the plugin.
- **MCP production gate.** `dispatch/mcp.sh` and `runMcp` in the TypeScript engine block an MCP release, deploy, promote, rollout, publish, ship, apply, upgrade, delete, destroy, drop, restart, scale, patch, sync, run, trigger, execute, migrate, invoke, or terminate tool that names `prod` or `production`. The gate blocks the call until `RELEASE_APPROVAL` or a release grant names the commit at `HEAD`. A production MCP tool whose name holds `rollback` or `runbook` passes only when committed `HEAD:bands.yaml` lists the full tool name under `approved_runbooks`. Both production gates read the approval through `hooks/scripts/lib/release-approval.sh`. Both runbook gates read the list through `hooks/scripts/lib/approved-runbooks.awk`.
- **Template and Check gates.** A pull request or issue must follow the repository's own template. A push or a pull request waits until the `- Check:` command of `CLAUDE.md` or `AGENTS.md` passes on the commit being sent. The MCP hook blocks the GitHub MCP merge tools.
- **The agent does the work.** A block that the agent can fix tells the agent to fix it, not to hand the command to a person. A block that holds a person's decision tells the agent to stop. The setup command writes the repository files into its pull request, and the owners approve them.
- **The shell comes first.** The installed agent rule tells the agent to use the shell before other tools.
- **Check and push in one call.** `verify.sh && git push` passes the Check gate, and the session start names that command.
- **The agent finishes its turn.** A `Stop` hook blocks one time when the reply leaves work for later, hands the person a step, or leaves planned files uncommitted.
- **Each check has one stage.** The installed rule names when each check runs. `verify.sh` does not run Check again for a tree that already passed.
- **Gate bypasses are closed.** Quoted or aliased pushes, a body file from another command, a changed `- Check:` line, an uncommitted `bands.yaml`, numbered production names, and destructive MCP verbs no longer pass. Both hook engines apply these rules.
- **Blocks with no fix are removed.** The setup branch can write its repository files. An offline merge of the base, a quoted `$` path, and a request that the person accept no longer block. A listed test freezes at its `test(...)` commit.
- **Ordinary commands pass.** A printed or searched text such as `echo "git push --force"` passes when the command has no redirect and no `exec`. A config read, `gh pr list --label merge`, `git commit -uno`, and `git push -n` no longer block. The stop gate reads only a first-person promise.
- **Both engines read run files.** The TypeScript engine reads a Makefile, a package script, and a script file that a command runs, as the shell engine does. The hooks do not read a file that a command only copies or prints.
- **Sandbox example.** `examples/settings/repo-settings.json` sets `sandbox.filesystem.denyWrite` on `.claude/settings.json`, `.claude/settings.local.json`, `.git/hooks`, `.git/config`, and `.husky`.
- **Repairs keep content.** A body line that starts with `Author:` stays in its section. A YAML list without an indent stays a list, so the verifier repair removes `Write` from it.
- **More gate bypasses are closed.** A branch switch with a bare push, `if ...; then gh pr create`, `gh api -X PUT`, `gh workflow run` on a production workflow, a camel-case MCP tool name, and more suppression forms block. An MCP read tool passes.
- **Hidden commands are blocked.** The hooks read `git` and `gh` after they drop empty quotes and backticks, in any letter case. A program from a `$(...)` or a backtick substitution is blocked. A write to a path from `git rev-parse --git-dir` or after `cd .claude`, and `sed --in-place`, are blocked. `git commit -na` counts as `--no-verify`. The gate reads `gh` after `{`, `nice`, or `timeout`, and it reads a `--body-file` path that holds a space. A push to `prod1` asks for approval.
- **Commit checks read every copy.** The bands and deploy checks read both the staged and the working copy, and an incident branch gets them too. `approved_runbooks` reads CRLF files. Staging a runbook passes, and running it asks for approval. A folded skill `description:` passes. The suppression gate matches any extension case and trusts a `@generated` marker in a new file only at a push. The `REVIEW.md` repair keeps one title, and the plan and review repairs keep an `Author:`, `From:`, or `Skills applied:` line as text.
- **Examples and the CLI match their docs.** The review workflows fetch the base with full history. The approval hook reads `apply;`, joined lines, `kubectl drain`, and `aws s3 rm`. Auto-accept runs on an open pull request for a reviewer that CODEOWNERS names, and it pushes with `SDLC_ACCEPT_TOKEN` when the repository sets it. The detector adds rule 4 and alerts only when the current point is out of band. The report counts change folders that started in the window. `doctor` exits 1 when the hook runtime is missing, `grant status` hides expired grants, `accept` refuses the hook placeholder names, and `bump` reads the git top.
- **The hooks keep user files.** An agent cannot write under `.husky/`. A repair does not rewrite a hand-written `CLAUDE.md`, `AGENTS.md`, or agent evals workflow to the template.
- **Artifact formats are checked at push.** A shell write no longer skips the format check of intent, spec, plan, and incident files. The installed rules drop the lines that a gate enforces.
- **The additions are listed.** The organization page names each control that the playbook does not describe, and each one waits for a decision.
- **Suppression gate.** An agent cannot add a lint or type suppression or skip a test, either in the editor or in a branch that it pushes.
- **Gate fixes.** The production gate reads a push target such as `prod-us-east` and the value of `-o` and `--repo`. Both engines allow the same push flags. The template gate reads `--body-file` from the same `gh` call. The suppression gate reads a `@generated` marker from the committed file. Section headings and the `- Check:` line follow CommonMark code fences. `verify.sh` refuses untracked files. `maintain-detect.sh` reads the YAML forms of the plugin's own `bands.yaml` and refuses a single-word wildcard. `doctor` needs `jq` under both engines.
- **Engine parity.** The TypeScript engine blocks the same pushes as the shell engine: a wrapped push, a git option before `push`, a variable or glob refspec, `push.default=matching`, and a configured push refspec. `git push --follow-tags` on the default branch is blocked. A redirect such as `2>&1` no longer reads as a second command or a refspec. A commit chained after a file write is blocked, and `-m"..."` reads as a message. Both engines accept the same scope in a commit header. A read-only production command with a redirect, `--kube-context`, `cd`, or a feature push passes. A GraphQL mutation counts only its top-level fields. The gates read `GH` and a camelCase MCP merge tool. The suppression gate applies an `Edit` to the file before it counts. The MCP gate reads `get_and_deploy` as a deploy and blocks input that is not JSON. The shell engine blocks a new `.claude/protected-paths`. The `Stop` hook reads the accepted plan as the other hooks do. The TypeScript engine blocks a commit whose message holds `$(...)` or a backtick outside single quotes. The shell engine reads `Status: accepted\n` in a `printf` as an acceptance line.
- **Workflow fixes.** `auto-accept-status.yml` reads the changed files from the checked-out commit, reads code owners from the owner columns only, and comments when it cannot read a team. The evals scorer runs the Check command from the trusted branch through `SDLC_CHECK_CMD`, and a scheduled run fails when `evals/check.sh` is missing. The confidence gate reads `# PASS` and `PASS!` as a pass. The managed settings example denies `.env` and `secrets/` files at any depth and no longer pre-approves `git diff`, `git log`, or `git fetch`.
- **Example and CLI fixes.** The evals workflow reads the cases and the baseline pass rate from the base branch, passes a fork pull request without a run, and removes its worktrees. `auto-accept-status.yml` reads the owners from the last CODEOWNERS rule that matches the intent file and pushes to `refs/heads/<slug>`. `agent-ci-workflow.yml` pins the plugin to the release tag, drafts only `spec.md`, caps turns and spend, and pushes from a separate step. `approval-ask-hook.sh` asks on every `terraform`, `kubectl`, `helm`, `aws`, and `prisma` command that is not read-only. `metrics-report.sh` skips blank lines in `evals/results.jsonl` and reads merged pull requests by merge date. `maintain-detect.sh` accepts the `bands.md` template and rejects a bad `sigma` or `routes` value. `sdlc-accept.sh` and `sdlc-grant.sh` refuse blank names, blank tickets, and a bad slug. `managed-mcp.json` uses `npx --no`. The `Stop` hook in `repo-settings.json` sees a renamed code file. The `friday-sdlc` CLI refuses a value flag without a value, a missing `--dir`, and a malformed version. `visual-diff.ts` checks the URL, the viewport, the HTTP status, and each PNG chunk, and writes a heatmap when the sizes differ. The package ships `types/`.
- **Audit fixes.** Both hook engines check every GraphQL mutation in a `gh api graphql` call, block an attached `-XDELETE` method, read `helm --post-renderer=<exe>` as a write, and read a hyphenated MCP tool name such as `get-deploy` as a production action. The shell engine reads a split, mixed-case `G'i't` as `git`. The shell hooks and `suppression.pl` treat `C:/` and `C:\` paths as absolute on Windows. `process/gate.sh` finds the default branch through `origin/HEAD`, `init.defaultBranch`, `main`, `master`, or `trunk`, blocks a send when origin is unreachable and no default branch is known, and blocks when the suppression check cannot run. The comment gate reads `<<` in Python and Ruby, `#` after code in Python, a quote inside a JavaScript regex, and a Rust lifetime without hiding the comment after them. The TypeScript engine resolves `@{push}`, adds `git rm` and `git mv` paths to the commit check, reads `sdlc.yml` block scalars and flow maps, and strips inline comments from `approved_runbooks`. `sdlc-agent.md` sends file edits through the Write and Edit tools. `references/pull-request.md` names `--body-file` and `verify.sh`. `visual-diff.ts` waits for `load` and skips collapsed elements. `prepare` builds the CLI when `husky` is absent. `approval-ask-hook.sh` reads `npx`, `pnpm exec`, `timeout`, wrapper flags, `sh -o <opt> -c`, boolean `helm` and `kubectl` flags, and `prisma db execute`. `review-check-tally.yml` publishes the review text in the Check Run. `canon_path` maps a `C:/` path to `/c/` for Git Bash. The shell engine reads `'G'it` as `git`. The comment gate reads a Rust lifetime, a JavaScript regex literal, and an unterminated Ruby heredoc without hiding the comment after them. The TypeScript engine reads git aliases from `cd` and `-C` directories, ignores an alias that shadows a built-in command, matches a production workflow by its `name:`, reads a runbook after interpreter flags, and scans the lines an edit adds for a credential. `prepare` runs `husky` through Node, so it also works in `cmd.exe`. `/sdlc:install`, `/sdlc:authorize`, and `/sdlc:release` say what to do when `${CLAUDE_PLUGIN_ROOT}` is not set. The verifier prompt gets the resolved `visual-diff.ts` path.
- **Medium and low audit fixes.** The acceptance-line guard ignores `2>/dev/null` on a read. `process/gate.sh` reads a quoted `--body-file` path with a space only from the `gh` call itself, matches artifact paths case-insensitively, and accepts a single-quoted `verify.sh`. `template-gaps.pl` reads an issue form field whose `id:` comes before `type:`. The session note skips a placeholder `Accepted by:` line and a fenced `- Check:` line, and the TypeScript engine names a missing `perl` or `bash`. `spec/*.py` counts as a test path. `check-plan-sync.sh` reuses the production-target reader and the runbook reader, so CRLF, tabs, flow maps, and block scalars cannot hide a removed target. Only a root `incidents/*.md` file gets the incident gate. Both engines read the plan file list the same way, and an uppercase branch keeps its `evidence/` folder. The verifier repair restores `disallowedTools` and `maxTurns`. The secrets check reads added lines that start with `+`. Git calls in the TypeScript engine never prompt. `SDLC_HOOK_SCOPE=repo` works without `jq`. The skill repair tracks fence characters and lengths. A CRLF `plan.md` keeps its acceptance line. The runbook check reads `runbook:` only in a running segment and skips `git -C <dir> diff`. `maintain-detect.sh` flags write-capable tools and fails on a bad pattern. `approval-ask-hook.sh` skips flags and `--` after `exec`, `dlx`, `x`, and `run`. `sdlc-accept.sh` writes one stamped line, refuses placeholders, and rolls back a failed commit. `sdlc-grant.sh revoke` removes only the named grant. `metrics-report.sh` reads review bodies and inline comments and validates its thresholds. Example workflows set `permissions: {}` and grant write access per job. `agent-ci-workflow.yml` pushes through `gh auth setup-git` and opens a draft PR with the template. `require-evals.sh` needs two graders per skill case, and `check.sh` checks every skill has a case. `friday-sdlc` skips `.DS_Store`, refuses a bad slug or a closed spec, and rejects control characters in a ticket. `visual-diff.ts` rejects unknown short flags and images over 50,000,000 pixels. Its clipped-text check skips `-webkit-line-clamp`, reads text that has an inline child, and looks inside open shadow roots. `skills/build/scripts/package.json` sets `"type": "module"`, so the script runs in a CommonJS repository. A self-audit of these fixes closed four regressions. The acceptance guard strips a `>&N` or `/dev/null` redirect only when a delimiter follows it. The runbook check reads `git -c` as a command that can run code, and it no longer hangs on `git -C` with no argument. The template gate reads the quoted body path from the `gh` call even when a file named like its first word exists. The TypeScript engine reads plan entries literally, as the shell does, so a folder or glob entry does not unfreeze a test. `visual-diff.ts` measures the text itself against the element box. `metrics-report.sh` reads inline comments from stdin and compares the 3sigma threshold as a decimal. `approval-ask-hook.sh` skips more value flags, including flags before `exec`. `maintain-detect.sh` checks the 2sigma tools before it logs, accepts test and lint commands, and refuses `git diff`, `git log`, and `git grep`. The template gate reads the body path of every `gh` call in a command and matches each call to its own path. `visual-diff.ts` refuses a short flag as the value of a flag. An independent audit of these fixes closed more gaps. The template gate swaps in a quoted body path for an underscore path only when the underscore file does not exist. The runbook check reads `=runbooks/` in a git option, and the TypeScript engine reads `--config-env` and `--exec-path` as commands that can run code. `approval-ask-hook.sh` reads `npm exec -c` and `--call` as a command string, keeps `pnpm -w` boolean, follows `yarn workspace <name>` and a direct `pnpm` or `yarn` tool call, and asks for every `prisma` subcommand except `generate`, `format`, `validate`, `studio`, `version`, `init`, `debug`, `migrate status`, `migrate diff`, and `db pull`. `maintain-detect.sh` accepts only an allow-list of 2sigma tools. `visual-diff.ts` checks a box only when its content overflows, skips inline boxes, and falls back to the scroll size for a scaled box. `friday-sdlc init` copies `skills/build/scripts/package.json` with the skill and writes no second copy. The session note of the TypeScript engine names a missing `jq` and ignores a Check line with no command. The review skill sends a policy finding tagged `Important` to the policy owner, as keep-pr-green does. CI installs Playwright 1.66.0 with Chromium and runs the `visual-diff.ts` DOM cases on every pull request. CI fails when it runs without `SDLC_PLAYWRIGHT_DIR`, and a local run says that it skipped the DOM cases. The template gate checks both the quoted and the underscore form of a body path with spaces. `approval-ask-hook.sh` reads a tool name with a version, such as `prisma@latest`, keeps `pnpm --prefix` and `bun -c` as value flags, and follows `yarn workspaces` and `pnpm recursive`. It checks every word after `npm`, `pnpm`, `yarn`, `bun`, `npx`, `bunx`, or `pnpx` as the start of a command, so a flag it does not know cannot hide a risky command. A command found after the first word is checked only when its next word is a real subcommand of that tool, such as `terraform apply` or `helm del`, so a package or workspace named like a tool does not ask. `visual-diff.ts` measures the text of a scaled box against its drawn box, keeps the padding box for a box that is only translated, and measures the ink of each line of text with `measureText`, including visible text in child elements and under `display: contents` and with `text-transform` and `font-variant-caps` applied, and measures per line only for text near the clipped edge, so a cut descender or tone mark counts. It scales the ink by the drawn line height, so `zoom` and `scale` count. A rotated or vertical box keeps the rectangle check. A security, privacy, auth, billing, data, or migration finding that is also on policy or an area of concern goes to the tech lead, and each skill fallback sends an `Important` policy finding to the policy owner. Skills and docs gain standalone fallbacks, a triage PR step, and the Comment gate row. Each fallback and `keep-pr-green.md` send a policy finding to the policy owner, even when the review tags it `Important`.
- **`visual-diff.ts` arguments.** `--help` prints the usage, `--` ends the flags, and an unknown flag stops the run.
- **Comment gate.** An agent cannot add a code comment unless ESLint requires it, either in the editor or in a branch that it pushes. A JSDoc block passes when the ESLint config turns on `jsdoc/require-jsdoc`.
- **Questions go through the UI.** The installed rule asks each decision through the question UI, one question at a time, with what it decides and what each option does.
- **Verification suite.** `plugins/sdlc/evals/` has one `claude plugin eval` case per command. `plugins/sdlc/evals/check.sh` tests every hook gate, the TypeScript engine, the CLI, the visual diff, and the examples. `check.sh` unsets `CLAUDECODE`, so the acceptance and grant examples run in their fixture repositories when an agent runs the suite. `agent-evals.yml` runs those cases against a live model with a cost ceiling. The `check.yml` and `agent-evals.yml` workflows install Claude Code 2.1.346 with `npm install -g @anthropic-ai/claude-code@2.1.346`.
  - The `agent-evals.yml` that `/sdlc:evals` writes to a product repo runs four cases at a time, caps the cost of each model call, fails on a missing API key, and fails only when the pass rate falls below the recorded rate. Its judge reads the diff of the repository. It also runs every Monday at 02:00 UTC.
  - `agent-evals.yml` and its template in `plugins/sdlc/hooks/templates/agent-evals.md` have no `paths:` filter, because a required check that a filter skips stays pending. A scope step runs the suite only when agent configuration changes.
- **Organization and CI examples.** `plugins/sdlc/examples/` has templates for managed settings, repository hooks, CI agent workflows, pull request approval status (`workflows/auto-accept-status.yml`), human acceptance (`scripts/sdlc-accept.sh`), short-lived scoped grants (`scripts/sdlc-grant.sh`), review-check tallies, maintain detection, and adoption metrics.
  - The managed settings example sets `useAutoModeDuringPlan` to `false` and `requiredMinimumVersion` to `2.1.328`. That version is the highest minimum that the Claude Code docs name for a field the plugin uses.
  - `plugins/sdlc/docs/organization.md` explains the `allowManagedHooksOnly` trade-off and the recurring Claude Security codebase scans.
- **Community and governance files.** The repository has [LICENSE](LICENSE), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md), [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md), `.github/CODEOWNERS`, `.github/dependabot.yml`, and `plugins/sdlc/.claude-plugin/icon.png`.
