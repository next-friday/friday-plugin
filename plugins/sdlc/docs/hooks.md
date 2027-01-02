# Hooks in the sdlc plugin

The hooks enforce the gates from [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook).
This page lists what each hook blocks, what it asks about, and what it cannot check.
Read [README.md](../README.md) first for the commands.

`hooks/hooks.json` registers these hooks:

| Event | It matches | Script | What it runs |
| --- | --- | --- | --- |
| `SessionStart` | `startup`, `resume`, `clear`, and `compact` | `dispatch/session-start.sh` | The session note |
| `SessionStart` | `startup`, `resume`, and `clear` | `process/leftovers.sh` | The cleanup, in the background |
| `PreToolUse` | `Write`, `Edit`, `MultiEdit`, and `NotebookEdit` | `dispatch/write.sh` | The write hooks |
| `PreToolUse` | `Bash` | `dispatch/bash.sh` | The command hooks |
| `PreToolUse` | `mcp__.*` | `dispatch/mcp.sh` | The MCP production hook |
| `PreToolUse` | `Bash` and `mcp__.*` | `process/gate.sh` | The process gate |
| `PreToolUse` | `Write`, `Edit`, `MultiEdit`, and `NotebookEdit` | `process/suppression.pl` | The suppression gate |
| `PreToolUse` | `Bash` | `process/spend.mjs` | The spend gate |
| `PostToolUse` | `Bash`, and an MCP tool named `create_pull_request` | `process/watch.sh` | The post-push hook, and the record of the spend gate |
| `Stop` | Every stop | `process/stop.sh` | The stop gate |

The `modules` key of `hooks/hooks.json` registers `band/register.tsx`, which draws [the band](#the-band). The band blocks nothing.

Each `PreToolUse` entry has a 15-second timeout and `onFailure: block`.
The session note names each missing prerequisite.
The note also adds the active branch, the stage, the accepted plan files, and the active grants to the context, so they are there again after `/clear` or a compaction.
The note also holds the reply rule from `rules/asking-a-person.md` of the install skill, unless the repository holds the same file in `.claude/rules/sdlc/`. The first sentence of a reply that ends a turn of work says who acts now, and the reply reports only what changes the person's decision.
The reply rule follows these sources:

- [W3C cognitive accessibility guidance](https://www.w3.org/TR/coga-usable/): use the active voice to state who has the action, use literal words, and use no metaphor without an explanation.
- [Apple Human Interface Guidelines, Writing](https://developer.apple.com/design/human-interface-guidelines/writing): put the most important information first.
- [GitHub pull request reviews](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/reviewing-changes-in-pull-requests/about-pull-request-reviews): a reviewer approves a change that is ready to merge, or requests changes. An author cannot approve their own pull request.
- [Linear Agent Interaction Guidelines](https://linear.app/developers/aig): an agent shows whether it waits for input, works, or is finished.
- [Slack agent design](https://docs.slack.dev/concepts/agent-design): keep a status brief, and offer two or three clear next steps after a failure.
- [Consequence-oriented approval, arXiv 2611.28454](https://arxiv.org/abs/2611.28454): in a study with 80 people, a request that states the consequence and keeps each claim checkable gave higher comprehension and faster decisions. The drop in unsafe approvals was not certain.
- [Misalignment in 20,574 coding agent sessions, arXiv 2605.29442](https://arxiv.org/abs/2605.29442): 22.58% of the problem episodes hold a wrong report about the agent's own work, so the agent reports a result only when it saw it.

## Where the hooks run

The workflow hooks run only in repositories with `sdlc.yml`, `intent/`, `incidents/`, or `.claude/protected-paths`.
Secret scanning and the `.git` and `.claude` write guards run in every repository.
Set `SDLC_HOOK_SCOPE=all` to run the workflow hooks in every repository.

## Required tools

The hooks run under `bash` and `perl`, and they need `jq`. The spend gate needs Node.js, and it does nothing without it.

When Perl 5.14 or newer is missing, each hook allows the call without a check, and the session note names the missing tool.
On native Windows without Git Bash, Claude Code runs hooks in PowerShell.
The `sh`, `bash`, and `perl` commands in `hooks.json` cannot start there, so the hooks with `onFailure: block` block every `Bash`, `mcp__.*`, and file-write call until Git Bash is on `PATH`.

## Block or ask

A hook that checks an artifact blocks with exit code 2.
The artifacts are `intent.md`, `spec.md`, `plan.md`, incident files, `bands.yaml`, protected paths, credentials, and commit headers.
A hook that reads a shell command for a push, a merge, a production deploy, or a history rewrite returns a Claude Code `permissionDecision` of `ask`.
A first `fix(...)` commit with no test, a code pull request with no verifier evidence, and the first commit of a small bug fix plan also get an `ask`.
Claude Code then shows the reason to the person, and the person decides.
In auto mode, an `ask` goes to the permission prompt.
In a headless `claude -p` run with no permission host, nobody can answer an `ask`, so the call does not run.
Branch rulesets, CI checks, and the production environment enforce those actions, not the hooks.
Each block names who acts next in its `Retry:` line.
A commit that resolves a merge of the base branch checks only the files that differ from the last fetched `origin` base.
The hooks that block or ask make no network call.
The suppression gate checks only what the last fetched `origin` branch does not hold.

## The write hooks on artifacts

A write hook runs when an agent writes one of the paths that [README.md](../README.md#files-the-write-hook-guards) lists.
It rewrites the template headings into their canonical order, except where a rule below says otherwise.
It keeps the text under each heading as the author writes it.
The templates are the `hooks/templates/*` files for those paths.
`/sdlc:intent`, `/sdlc:spec`, and `/sdlc:plan` follow `references/writing.md`, which holds the writing rules, such as English, the present tense, one fact in each sentence, and a named actor.
The intent, spec, and plan hooks block a write to `intent/<slug>/` files when the current branch is not named `<slug>`.

The repairs work as follows:

- The intent, spec, and plan hooks keep the words under each heading.
- The `CLAUDE.md` or `AGENTS.md`, `REVIEW.md`, skill, and verifier repairs add missing lines.
  The `CLAUDE.md` or `AGENTS.md` repair runs only on a new or an empty file. It leaves a file that already has text alone, so an edit changes only the lines that the author changes.
  The repair keeps the text between the title and the first heading in that place.
- When one of those files has none of its shape, the repair writes the whole template.
- The agent-evals repair writes the whole template when the workflow lacks one of its markers.
  The repair leaves an existing workflow alone when that workflow already lacks a marker.
- The skill repair removes `disable-model-invocation`, so a policy skill loads whenever the task matches it. The plugin's own commands keep that line. [settings.md](settings.md#who-can-start-a-command) explains both cases.
- The verifier repair removes the edit tools from a `tools:` list. A verifier with no `tools:` line inherits the session tools, such as a browser MCP tool, and `disallowedTools` keeps Edit and Write out.
  The repair reads a `tools:` list in flow style, and in block style with or without an indent.
- The intent, spec, and plan repairs read `Author:`, `From:`, and `Skills applied:` only above the first heading, so a later line with one of those words stays in its section.
- The skill repair turns a second `# ` title into a `## ` heading, and it keeps blank lines inside a code fence.

The bands hook repairs nothing, because the service owner writes `bands.yaml`.
It blocks a `bands.yaml` in each of these cases:

- The file names no metric.
- The file lacks `baseline`, `rules`, or a tier.
- `1sigma` lacks the `log` action.
- `2sigma` lacks the `diagnose` action or the `tools` key.
- `3sigma` lacks the `propose` action or the `routes` key.
- The `window` or `sigma` value is invalid.
- The `2sigma` `tools` value holds a `Write`, `Edit`, `MultiEdit`, or `NotebookEdit` entry other than `Write(intent/*)` and `Edit(intent/*)`.
- The `2sigma` `tools` value holds a bare `Bash` or `Bash(*)` entry.

It asks the person before a write that adds a runbook to `approved_runbooks` that committed `HEAD:bands.yaml` does not list, so an agent cannot approve its own runbook.

`examples/scripts/maintain-detect.sh` accepts a narrower allow-list, so it refuses some `tools` entries that this hook accepts, such as `Bash(npm test *)`.

## The write hooks on every write

Four more write hooks run on every write: the secrets hook, the protected-path hook, the plan-first hook, and the test hook.

### The secrets hook

The secrets hook blocks a write that holds a credential, such as an AWS key or a private key.
The commit hook runs the same scan on the lines each commit adds.

### The protected-path hook

The protected-path hook asks the person before a write to a path that `.claude/protected-paths` lists.
The commit hook applies the same list to each path a commit takes.

The hook blocks these paths with no line in that file:

- Every path inside the `.git/` folder.
- `.claude/settings.json`, `.claude/settings.local.json`, `.claude/protected-paths`, and `.claude/hooks/*`.
- `.githooks/*`, `.husky/*`, and `hooks/hooks.json`.

These files can switch the hooks off, so no prompt opens them.
The block gives the link of the file on the GitHub website when `origin` is a GitHub repository and `HEAD` holds the file. A person can use that link from a phone.

The hook reads the lines of `.claude/protected-paths` as follows:

- A line that ends in `ticket` allows the write with no question when `CHANGE_TICKET`, or an active ticket grant, holds a ticket id. Without one, the hook asks the person.
  The default id is two or more letters, optional letters and digits, an optional dash, and digits, as in `CHG-1042` or `INC0012345`.
  A last word on the line, such as `migrations/* ticket CHG-[0-9]{4}`, replaces the default with an extended regular expression that the id must match in full.
  The hook checks the format and does not check that the ticket exists.
- When two ticket lines match one path, the id must match the pattern of each line.
- When a plain line and a ticket line match one path, the hook asks also with a ticket.
- A glob cannot hold a space. Write `?` for a space in a path.
- The hook reads `src/gen/`, `/src/gen/*`, and `./src/gen/*` as `src/gen/*`.
- The hook does not expand `~` in a path. Claude Code sends absolute paths.

### The plan-first hook

The plan-first hook blocks a code write that has no accepted plan.
What the hook blocks depends on the branch:

- On a branch with an `intent/<slug>/` folder, the hook blocks a write to any file except markdown documents (`*.md`) and `bands.yaml`.
  The block starts when the folder has only `intent.md`, and it lasts until `plan.md` is committed.
  After the commit of `plan.md`, a `Write` or `Edit` to a code file that `## Files that change` does not list gets a scope-drift notice in `additionalContext`. The notice does not block. It comes at the edit, before commit time.
- On a branch with no `intent/<slug>/` folder, in a repository with an `intent/` or `incidents/` folder, the hook blocks a write to any path that this list does not name:
  - `intent/`, `incidents/`, and markdown documents (`*.md`).
  - `sdlc.yml`, `bands.yaml`, `evals/*`, and `.github/workflows/agent-evals.yml`.
  - `.claude/rules/sdlc/*`, `.claude/skills/*`, and `.claude/agents/*`.
  - `.github/CODEOWNERS` and `.github/PULL_REQUEST_TEMPLATE.md`, on the branch `sdlc-install` only.
- On an incident-fix branch, `incidents/<slug>.md` is on disk or in `HEAD`, and the write passes.
- During a rebase, the hook reads the branch that git rebases, so the rules of that branch apply.
- On any other detached `HEAD`, the hook cannot find the plan. In a repository with an `intent/` or `incidents/` folder, it blocks a code write. A write to a path in the list above passes.

On every branch, the hook blocks an edit to the retired `.github/workflows/artifact-status.yml` or `.github/workflows/auto-accept-status.yml`.
The block message names `git rm` for that file, to run after a repository admin removes its required check from the branch ruleset.

### The test hook

The test hook guards a committed test while a fix is in progress:

- On a branch with an `intent/<slug>/` folder, the hook asks the person before an edit to a committed test that a `test(...)` commit changes after the last commit of `plan.md`.
  The person allows it only when the test itself is wrong. Claude Code forwards a permission prompt to a session under [Remote Control](https://code.claude.com/docs/en/remote-control), and keeps it open until the person answers.
  A bug fix commits the failing test with that header, so the test freezes during the fix.
- On an incident-fix branch with `incidents/<slug>.md`, the hook asks the person before every edit to a committed test. The incident commander decides.
- During a rebase, the hook reads the branch that git rebases, so the test stays frozen.
- On any other detached `HEAD`, the edit passes, and the commit hook blocks the commit.

The hook reads a file as a test in these cases, and it reads the patterns from `hooks/config/test-patterns.txt`:

- The file name matches a test pattern, such as `*.test.*`, `*_test.*`, `test_*.py`, `*Test.java`, or `*IT.java`.
- The file is under a root `spec/` or `specs/` folder.
- The file is under a `test`, `tests`, `__tests__`, `testdata`, `e2e`, or `cypress` folder, in any letter case.
- The file is a Ruby, JavaScript, TypeScript, or Python file under a nested `*/spec/` or `*/specs/` folder, in any letter case.

An OpenAPI file named `*.spec.yaml`, `*.spec.yml`, or `*.spec.json` is not a test.

## The MCP production hook

The MCP production hook (`dispatch/mcp.sh`) runs before each MCP tool call.
The playbook names the gap that this hook closes: a gate on Bash does not cover a deploy tool that an MCP server exposes.

The hook acts only when both of these are true:

- The tool's own name, after the last `__`, holds one of these words: `release`, `deploy`, `promote`, `rollout`, `publish`, `ship`, `apply`, `upgrade`, `delete`, `destroy`, `drop`, `restart`, `scale`, `sync`, `migrate`, `terminate`, `rollback`, or `runbook`.
  The hook splits the name into words, so a name such as `prune` or `run_query` does not count.
- The tool name or a string value in the tool input holds the word `prod` or `production`, with or without a number, such as `mcp__deploy-prod__release` or `prod1`.

For such a call, the hook asks the person until `RELEASE_APPROVAL`, or an active release grant, names the commit at `HEAD` of the session folder.
It also asks when the working tree holds uncommitted changes, or when the session folder is not a git repository.
The release manager answers that prompt in the chat. The `Fix:` line names the commit, and the grant that skips the question.
The hook blocks a call whose input is not JSON.

A tool whose name starts with `list`, `get`, `describe`, `read`, `search`, `show`, `fetch`, or `view` passes the hook, unless a later word of its name is a release word, such as `get_and_deploy`.
A production tool whose own name holds `rollback` or `runbook` passes when committed `HEAD:bands.yaml` lists the full tool name, such as `mcp__deploy-prod__rollback`, under `approved_runbooks`. The hook asks about any other such tool.
The playbook treats rollback as a pre-approved runbook, and the service owner approves each one in `bands.yaml`.
A tool whose name and input never say `prod` or `production` passes the hook, so give each environment its own MCP server, as the playbook does.
The hook matches `RELEASE_APPROVAL` to `HEAD` of the session folder, not to the version that the tool input names.
The release manager confirms the version in the tool input before the agent calls the tool.

## The command hooks

Four hooks run before a shell command: the runbook hook, the production hook, the push hook, and the commit hook.

### The runbook hook

The runbook hook (`check-runbook.sh`) reads a command that invokes a `runbook:<name>` reference or a file under `runbooks/`.
It blocks the command when committed `HEAD:bands.yaml` does not list that runbook under `approved_runbooks`.
A command that only reads the file passes, such as `cat`, `grep`, `nl`, `sed -n '1,80p'`, or `sed -n '/^## Steps/,/^## /p'`.
A command that edits or formats a `.md` document under `runbooks/` passes. The edits are `sed -i`, `perl -pi -e` with one substitution, `cp` or `mv` to a document under `runbooks/`, `tee`, a redirect to the document, a tool with `--write` or `--fix` before the document, such as `prettier --write`, and a `python3` heredoc that starts no process, when no shell or interpreter runs after it.
Every other command that names the document still needs the runbook in `approved_runbooks`, such as `bash docs/runbooks/restore.md`, `make -f docs/runbooks/restore.md`, `python3 scripts/update.py docs/runbooks/restore.md`, or a `cp` of the document to another folder. A step that holds a shell, such as a pipe to `bash`, needs it too.
On a script under `runbooks/`, a `sed` with another script command or a later option, such as `w`, `e`, `-e`, or `-i`, still needs the runbook in `approved_runbooks`. A `sed` script that holds a shell variable needs it too.

### The production hook

The production hook (`block-production.sh`) acts only on the prod `command` or `workflow` that `sdlc.yml` declares.
It matches the declared `command` as whole words in a step that can run it.
A step that reads, checks, or stages the script passes, such as `git diff`, `git add`, `sed -n 1,20p`, `chmod`, or `bash -n`. `hooks/config/read-only-verbs.txt` lists those steps.
It matches the declared `workflow` only when the command also runs `gh workflow run` or calls the `/actions/workflows/<file>/dispatches` endpoint.
A command that reads, edits, stages, or lists the workflow file passes the hook.
A command that only says `prod` or `production`, such as `docker build -t app:prod .`, passes the hook.
The production environment and its required reviewers stop an undeclared deploy.
The hook asks the person before the declared deploy until `RELEASE_APPROVAL`, or an active release grant, names the commit being released.
The release manager answers that prompt in the chat. The `Fix:` line names the commit, and the grant that skips the question.
The hook also asks when the working tree holds uncommitted changes, when the command runs other steps with the deploy, or when it cannot read `sdlc.yml`.

### The push hook

The push hook (`block-main-push.sh`) asks the person before these actions:

- A push to the default branch, a force push, a mirror push, a push of every branch, and a delete. A short flag that holds `f` or `d`, such as `-uf`, counts.
- `gh pr merge`, an approving `gh pr review`, and a merge or an approval through `gh api`. A `gh api` read of the merge state passes.

The hook treats `main`, `master`, `trunk`, the branch that `refs/remotes/<remote>/HEAD` names, and the branch that `init.defaultBranch` names as the default.
The hook blocks a command that runs the accept or grant command.
`grant status` passes when it is the whole command, because it only reads the grants.
The hook does not read Makefiles, `package.json` scripts, script files, or text piped into a shell.
The branch ruleset blocks a push to the default branch, and CI runs the Check command on the pull request.

### The commit hook

The commit hook (`check-plan-sync.sh`) reads each command that commits, before the command runs.
The accepted plan is `plan.md` as of the last commit that changed it. The engineer's plan-mode approval comes before that commit.

It blocks a commit for its files in these cases:

- The commit takes a credential, or `.claude/protected-paths`.
- The branch has no `intent/<slug>/` folder and no `incidents/<slug>.md`, and the commit takes a path that the plan-first hook would block. A commit that changes or deletes a retired status workflow passes.
- The branch has an `intent/<slug>/` folder and no accepted `plan.md`, and the commit takes a file that is not a markdown document. A `bands.yaml` with a `chore(bands)` header passes.
- The branch has an accepted `plan.md`, and the commit takes a path outside Files that change.
  The commit passes when the staged `plan.md` lists that path. A new test file follows the same rule, so it needs no new acceptance.
  A markdown document (`*.md`) needs no listing, because the playbook plans code.
  A `.png`, `.jpg`, `.webm`, `.mp4`, or `.txt` file under `intent/<slug>/evidence/` needs no listing, because the verifier saves its evidence there.
- The commit deletes or renames a failing test that a `test(...)` commit added for the fix.
- On an incident-fix branch, the commit deletes or renames a committed test.
- The commit deletes a file under the change folder, such as `plan.md`.
- The commit is the first one of a `spec.md`, and `intent.md` is not on the default branch.
- The commit is the first one of a `plan.md`, and `spec.md` is not on the default branch. The block covers a file that a shell command wrote.
  The order is `intent.md`, `spec.md`, then `plan.md` for every change, including a small change or a CI change. A small bug fix is the one exception.
- The plan is a small bug fix, and it lists a path that needs an accepted `spec.md`. The write hook blocks the same plan.
  A stream of a planned change uses the `spec.md` or the `plan.md` of its parent.
  An incident fix has `incidents/<slug>.md` instead.

A small bug fix has the plan title `# Plan: <name> (small bug fix)` and no `spec.md`.
It takes one pull request with `plan.md`, the failing test, and the fix.
The first step of that plan states the wrong behavior, the agreed behavior, and the reason that the test fails. No hook checks that text.
The commit hook asks the person before the first commit of that plan, so the agent cannot approve the shortcut.
The hooks read the paths that need a `spec.md` from `hooks/config/spec-required-paths.txt`. The list covers migrations, money, permissions, personal data, and data deletion.
The hooks check those paths again on each later change to that plan, until its own `spec.md` is on the default branch.
The hooks read path names, not the code, so the person who answers the question checks what the fix touches.
This exception is a rule of Next Friday. The playbook does not state it.

It blocks a commit for its command in these cases:

- The commit is chained after another command, such as `npm test && git commit -am x`. The agent runs the two commands one after the other.
  A command that commits may hold only `cd`, `git add`, `git rm`, `git mv`, and git reads, because the hook reads the files before the command runs.
- The commit uses `--git-dir` or `--work-tree`, because the hook cannot read its files.
- The commit uses `--no-verify` or `-n`, because the commit hooks of the repository then do not run.
- On an sdlc branch, `git commit --amend` rewrites a commit that a remote branch holds, because the next push then needs force. The agent makes a new commit.
- On an sdlc branch, `git commit --amend` removes the `test(<scope>)` header from the last commit, because the test hook finds the failing test by that header.
- The message holds `$(...)` or a backtick outside single quotes, because the shell runs that text as code. A message in a quoted heredoc, as in `-m "$(cat <<'EOF'`, passes.

It blocks a commit whose header breaks the commit convention `type(scope): subject`:

- The type is one of `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, and `wip`.
  The hook defines that list, so a change to `.claude/rules/commits.md` does not change it.
- The scope is lower case.
- The header has 100 characters or fewer, and it holds no `!`.
- The subject has 50 characters or fewer, does not start with a capital letter, and has no full stop. A subject that starts with a digit passes.

The hook reads the first `-m` message of each commit, so it blocks a commit with `-F` or an editor.
A commit with `--no-edit`, `-C`, or `--reuse-message` and no `-m` or `-F` keeps the message of an earlier commit, and the hook does not read that message.
The hook reads a commit message as text, not as paths.

The commit hook asks the person before these actions:

- The first `fix(...)` commit with code on a branch that changes no test. The person allows it only when no test can reproduce the problem.
- The first commit of a small bug fix plan that has no `spec.md`.
- A commit that changes a failing test that a `test(...)` commit added for the fix. The person allows it only when the test itself is wrong.
  The test stays frozen after that commit, so the hook asks again before the next change.
- On an incident-fix branch, a commit that changes a committed test. The incident commander decides.
- A commit that changes or removes a filled `- Check:` line in `CLAUDE.md` or `AGENTS.md`. The prompt shows the old and the new command, and the person who owns the repository decides.
- A commit that adds a runbook to `approved_runbooks` in a committed `bands.yaml`. The service owner decides.
- A commit that removes a production `command` or `workflow` that the committed `sdlc.yml` declares. The release manager decides.
- A commit that takes a path that `.claude/protected-paths` lists, with no ticket id for a `ticket` line.

When a commit needs more than one answer, one prompt lists every reason.

The commit hook blocks the commands below, because they can bring in commits that the plan check did not read.
Each block names the command that the agent runs in its place, so the agent continues without a person.

| Blocked command | The agent runs |
| --- | --- |
| A git command with `--git-dir`, `--work-tree`, `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, or a `GIT_CONFIG` variable | `git -C <folder> <command>` |
| A git alias, or a subcommand or a folder from a variable | The subcommand and the folder written out |
| `git reset` to a commit that was never on the branch | `git merge origin/<base>`, or `git cherry-pick -n <commit>` and then `git commit` |
| `git reset` that removes the frozen test commit from the branch | A new commit on top of the test commit |
| `git branch -f` and `git branch -m` | `git switch -c <slug>` |
| `git checkout -B` and `git switch -C` | `git switch <slug>`, then `git merge origin/<base>`, or `git switch --no-track -c <name> origin/<base>` when the branch does not exist |
| `git fetch` with a refspec that writes a local branch | `git fetch origin <branch>` |
| `git cherry-pick` or `git revert` without `-n` | The same command with `-n`, then `git commit` |
| `git rebase` in any form other than `git rebase origin/<base>`, `--continue`, `--skip`, or `--abort` | `git rebase origin/<base>`, or `git merge origin/<base>` when the branch is already pushed |
| `git am` | `git apply --index <patch>`, then `git commit` |
| `git commit-tree` and `git update-ref` | `git commit`, `git reset --soft HEAD~1`, or `git switch -c <name>` |
| A merge or a pull of a branch other than the base or this branch | `git merge --squash <branch>`, then `git commit` |
| A merge, a pull, or a commit on a detached `HEAD` | `git switch <slug>` first |

A `git reset` to a commit that the branch held before passes, unless it removes the frozen test commit.

The hook also reads the paths from `git add -f` and `--pathspec-from-file`.
It reads a staged binary file as text, so a `-diff` attribute does not hide a credential.

## The base branch

The commit hook and the verifier find `<base>` in the same order:

1. `origin/HEAD`.
2. `init.defaultBranch`.
3. `main`, `master`, and `trunk`.

An organization with another default branch must set `origin/HEAD` or `init.defaultBranch`.

## What the hooks do not stop

The hooks match commands and file writes by pattern.
The Check guard reads the `- Check:` line only, so an edit to the script that the line runs passes.
The suppression gate trusts a `@generated` marker in the first five lines of a new file that a push sends, so a generator run through the shell can write one.
An offline merge trusts the local `origin` ref, which a `git update-ref` outside an sdlc repository rule can move.
A pattern cannot match a command that builds its words when it runs.
These forms pass the hooks:

- A program name that a glob builds, such as `/usr/bin/gi? push`, or a copy or symlink of `git` under another name.
- A guarded path that a glob, a variable, or a symlink builds, such as `.cla*/settings.json`.
- An alias in the user's own `~/.gitconfig` or `gh` config, and a `HOME` or `GH_CONFIG_DIR` that points at another config.
- A database or remote shell client that names a production host, such as `ssh` or `psql`.
- The first commit of `bands.yaml`, and a `deploy:` map that `sdlc.yml` writes in flow style.
- A skipped-test form that the gate does not list. The gate lists the common forms of each language.

The hooks stop a mistake by an agent that follows the workflow.
The hooks do not stop an agent that works to get past them.
Branch protection, code owner review, and the production environment on GitHub stop that agent.
The Claude Code docs say the same: a rule that matches command text is not a security boundary.

### The sandbox

The Claude Code sandbox is optional, and the plugin works without it.
[examples/settings/repo-settings.json](../examples/settings/repo-settings.json) does not turn it on.
An organization that needs it turns it on in managed settings, as [examples/settings/managed-settings.json](../examples/settings/managed-settings.json) shows.
The sandbox limits Bash commands only, so the write hooks still guard the file tools.

A repository that turns the sandbox on in `.claude/settings.json` sets these keys with `sandbox.enabled`:

- `sandbox.filesystem.denyWrite` lists `.claude/settings.json`, `.claude/settings.local.json`, `.git/hooks`, `.git/config`, `.git/sdlc-grant.json`, and `.husky`. The sandbox blocks a Bash write to those paths.
  The list leaves out `.git/sdlc-verified`, because `process/verify.sh` writes that file inside the sandbox. An agent can write that file with Bash, so the CI check is the gate for the Check command.
- `sandbox.network.allowedDomains` lists `github.com` and `api.github.com`, so `git push` runs inside the sandbox and Claude Code does not ask to run it outside.
- `sandbox.excludedCommands` lists `gh *`, `git fetch *`, `git pull *`, `git switch *`, and `git merge *`. Those commands, and the git hooks they start, run outside the sandbox and go through the permission rules.

`gh` is on that list because the macOS sandbox blocks the service that verifies TLS certificates, so `gh` fails inside it.
The git commands are on that list because Claude Code protects its `.claude` settings files from sandboxed writes.
A sandboxed `git switch` or `git merge` that must replace `.claude/settings.json` prints `unable to unlink old`, switches the branch anyway, and leaves the old file in the working tree.

When managed settings set `sandbox.allowUnsandboxedCommands` to false, Claude Code ignores the `excludedCommands` and `allowedDomains` entries of a repository.
The managed settings example lists the same commands and hosts for that case.

### Commands and writes

- An agent that writes a file through a script it runs can get past the write hooks.
  The commit hook still checks the plan, the frozen tests, the protected paths, and the secrets in that file, and the suppression gate checks that file at the push.
  The format checks for intent, spec, plan, and the other artifacts do not run on such a write.
- The shell hooks expand a git alias before they check the command.
  They read the aliases from the git config of the working folder and of each folder that the command names with `cd`, `pushd`, or `-C`.
  They match an alias name in any letter case, with or without quotes or backslashes, as the shell and git do.
  They skip an alias that has the name of a built-in git command, because git runs the built-in command.
  An alias that reaches a folder another way, such as `--git-dir` or a variable, can hide a push or a commit.
  An alias can have more than one definition, such as one in the user config and one in the repo config.
  The hooks expand the command once for each definition, up to four times. Because of that, a read-only alias can block a command that git would run without writing to the remote.
  The hooks block a command when an alias name is still a git subcommand after those passes.
  The hooks do not expand an alias name that reaches git through `xargs` or another program's input.
- The commit hook blocks a git subcommand that a shell variable supplies, as in `SUB=push; git $SUB`.
- A directory variable after `git -C` passes before a read command, as in `git -C "$dir" status`. The commit hook blocks a command that writes, as in `git -C "$dir" push`, and the agent writes the folder out.
- A command that the hooks cannot read passes, such as `C='git push origin main'; $C`, `eval "$x"`, or a pipe into a shell.
  The branch ruleset and the CI checks stop such a command from changing the default branch.
- The production hook reads the prod `command` and `workflow` in the `sdlc.yml` of the repo that holds each folder the command works in.
  Those folders are the working folder and each folder that a `cd`, `pushd`, or `-C` names.
  It reads plain values, quoted values, `>` and `|` block scalars, and one-line flow maps. It accepts keys in any letter case, tab indentation, and Windows line ends.
  It matches the declared command as whole words, with quotes and backslashes dropped, in lower case.
  It matches the file name or the display name of the declared workflow the same way, and only in a command that runs `gh workflow run` or calls the `/actions/workflows/<file>/dispatches` endpoint.
  A call to that endpoint with the numeric id of the workflow passes. The production environment and its required reviewers stop that deploy.
  A command that matches asks for the person when no release approval names the commit.
  A command that names prod or production and matches no declared target passes.
  The hook does not read a YAML list under `prod:` or under `command:`.
  It reads a `prod` or `production` key under `deploy:` or at the top, and a comment line between the keys.
  A tab mixed with spaces in the indentation can hide the prod key.
- A deploy passes the production hook until `sdlc.yml` declares it, such as `npx prisma migrate deploy`.
- An approved deploy can still run a program that its command names, such as a helm post-renderer.
- The hooks do not read Makefiles, package.json scripts, script files, or programs that an interpreter runs inline.
  They drop the body of a quoted heredoc that `python` or `node` reads, so a script that writes `git push origin main` into a document passes. They keep a body that names a way to start a process, such as `subprocess`, `system`, `exec`, or `child_process`, and a body whose output goes to a substitution, a pipe, or a file.
- The shell hooks do not guard a Bash write to `.claude/settings.json`, `.git/`, or a hook file.
  The write hooks guard the file tools only. Code owner review covers a committed change under `.claude/`. A repository that also needs a guard for Bash turns on [the sandbox](#the-sandbox).
- The push hook lets through every push that [The push hook](#the-push-hook) does not list.
- A `curl` call to a GitHub merge or review endpoint passes. The push hook reads only `gh api` calls.
- The shell hooks split a command at spaces, so a path that holds a space reads as two words.
- The shell hooks follow a `cd` inside `( )` as if it changed the directory of the whole command.
- On a symlinked folder, a symlink chain that resolves outside it can reach a protected path past the protected-path hook.

### Secrets and environment

- A secret value that holds a space, `#`, or `$` passes the secrets hook.
- A password value that holds only letters passes the secrets hook.
- A password, secret, API key, or token value passes the secrets hook unless it is a quoted literal, such as `password = "hunter2abc9"`, or a whole unquoted `.env` or YAML value, such as `DB_PASSWORD=hunter2abc9` or the list item `- DB_PASSWORD=hunter2abc9`.
- The secrets hook passes a lower-case URL that holds only short words, such as `https://example.com/oauth2/token`.
- Under a name that is not upper-case, the secrets hook passes a dotted code path that ends in a secret word, such as `form.password2`. In a list item, it also passes the name of a variable or of a secret, such as `- secretKey: AUTH0_CLIENT_SECRET`.
- The secrets hook passes each value of a name that ends in `region` or `tokenizer`.
- A Stripe test key, `sk_test_...`, passes the secrets hook.
- Claude Code before 2.1.295 lets the action through when a hook times out or crashes, because it ignores `onFailure: block`.
  The plugin sets a 15-second timeout on each of the five `PreToolUse` entries, so a normal check finishes first.
- Without `jq`, the commit hook still checks every commit.
- Without `jq`, the write dispatcher runs only the secrets hook, so it allows every write that holds no credential.
  [install.md](install.md#requirements) lists what each missing tool changes.

### Files and tests

- On a case-insensitive disk, a deleted test that comes back under another letter case passes the test hook.
- The plan hook reads a `## Proof` heading inside a code fence as the Proof section.
- The plan hook checks that Order of work holds a numbered step.
  It does not check that the steps are right or that they cover the files.
- The skill hook blocks a skill folder whose name is not lower-case words joined by hyphens.
- The bands hook checks the keys of `bands.yaml`. `approved_runbooks` is optional.
  It does not check that the service owner chose the thresholds or listed the right runbooks.
- The artifact repairs can move a heading before `## Commands`, or a list in another bullet style.
- The agent-evals hook checks that `.github/workflows/agent-evals.yml` contains the required non-comment markers (`evals/*.json`, `claude -p`, `.prompt`, `CLAUDE.md` or `AGENTS.md`, `.claude/**`, and `schedule:`).
  The hook rebuilds the workflow from `hooks/templates/agent-evals.md` only when a marker is missing.
  A workflow with every marker keeps its own changes.
  It does not check that the workflow runs the right tests in the target repository.
- A commit message of many thousands of words can run the commit hook past its 15-second timeout.

### Acceptance

- Plan mode records the engineer's approval before the agent commits `plan.md`.
  The hooks check that `plan.md` is committed, not who approved it.
- An incident fix has `incidents/<slug>.md` on disk or in `HEAD` and no `intent/<slug>/` folder, so it passes the plan gate without a plan.
- The agent can add a path to Files that change in `plan.md` and commit it with that path, without a new acceptance.
  The code owner sees that change in the pull request.
- A branch `<slug>-<stream>` with no `intent/<slug>-<stream>/` folder uses the change folder `intent/<slug>/` when `intent/<slug>/plan.md` is in `HEAD`, so a stream from `/sdlc:steer` builds from the accepted plan of `<slug>`.

### Gates outside the hooks

- The shipped hooks return `allow`, `ask`, or `block`. An `allow` can carry a template repair in `updatedInput`. A scope-drift notice in `additionalContext` carries no decision, so the normal permission rules decide the edit. For an approval gate that asks a named approver, add an `ask` hook from [examples/scripts/approval-ask-hook.sh](../examples/scripts/approval-ask-hook.sh).
- Engineers can turn off the plugin hooks in their own settings, unless managed settings ship them.
- The process gate reads only the local `refs/remotes/origin` refs and makes no network call, so a stale or forged local ref can hide a suppression from the push block. CI reads the real remote.
- The visual diff reads only 8-bit RGB and RGBA PNG files.
- `sdlc-accept.sh` and `sdlc-grant.sh` detect an agent only through the `CLAUDECODE` environment variable, so an agent that unsets it, or another agent tool that does not set it, can run them.
  The command hook blocks a command that clears `CLAUDECODE`.
- Each `PreToolUse` hook sets `onFailure: block`, so a hook that cannot start, crashes, or runs past its timeout blocks the tool call.
- The MCP production hook never approves a call. It asks, blocks, or lets the normal permission rules decide.
  Keep the production MCP `release` tool off the managed allowlist.
  Then a person still approves the call at the prompt, and a `dontAsk` run denies it, even when the hook fails.
- Branch protection and code owner review on the base branch are the gates that hold.
  The organization sets those gates up. [organization.md](organization.md) lists them.

## The process gate

The process gate (`process/gate.sh`) runs before each shell command and each MCP tool call.
It holds the template gate, the Check gate, and the push side of the suppression gate. The sections below describe each one.

The process gate blocks a command that changes commits and sends them in one call.
The agent runs the git commands first, then runs the push or the pull request command on its own.

The process gate asks the person before these actions:

- A pull request that holds code, when `intent/<slug>/evidence/` is empty in `HEAD`.
  The person allows it only when the verifier ran and saved no file, or when the change has nothing to run.
- A pull request that changes a screen file, when `intent/<slug>/evidence/` holds no `.png`, `.jpg`, `.webm`, or `.mp4` file in `HEAD`.
  A screen file ends in `.tsx`, `.jsx`, `.vue`, `.svelte`, `.astro`, `.html`, `.css`, `.scss`, `.sass`, or `.less`. A test file and a story file do not count.
  The person allows it only when the change alters nothing that a person sees.
- The MCP tools `merge_pull_request` and `enable_pr_auto_merge`, and a pull request review with the event `approve`.
  The gate reads the camelCase names, such as `mergePullRequest`, the same way.

## The template gate

The template gate runs when an agent opens or edits a pull request or an issue with `gh` or a GitHub MCP tool.
It reads the templates from the last commit.
A pull request body keeps each heading of one pull request template and writes text under it.
An issue body answers each required field of one issue form, or each heading of one Markdown issue template.
A section that is empty or still holds the template text blocks the call.
When the template text of a section holds a closing line such as `Closes #n`, a pull request that names an issue in that section without a closing keyword blocks the call. Under an `Issue` heading, each `#<number>` counts as an issue. Under another heading, only a form such as `Part of #<number>`, `Refs #<number>`, or `issue #<number>` counts. A line that starts with `none` passes.
With `gh`, the body comes from `--body-file`.
A repository with no template has no template gate.
The gate does not judge whether the text is true or useful.

## The stop gate

One `Stop` hook (`process/stop.sh`) keeps the agent from ending a turn with work it can finish.
It runs only in a repository with `sdlc.yml`, `intent/`, `incidents/`, or `.claude/protected-paths`.
It blocks a stop in these cases:

- The branch has an accepted plan, and a tracked file or a file that the plan lists under `## Files that change` is uncommitted outside `intent/` and `incidents/`.
- The reply names `/sdlc:spec` for a slug whose `intent.md` is not on the local `origin/HEAD` or `origin/main` ref. A line that names a merge passes.
- The reply names `/sdlc:plan` for a slug whose `intent.md` or `spec.md` is not on that ref. A line that names a merge passes.
- The reply names `/sdlc:plan` for a slug with no `spec.md`, and it names neither `/sdlc:intent` nor `/sdlc:spec`. A reply that says `Small bug fix approved by <name>` passes.
- A background command still runs, and the reply does not name it between backticks. The agent stops the command, or tells the person that it still runs. A check watch, such as `gh pr checks --watch` or `process/watch-checks.sh`, passes, because it ends by itself. The merge watch, `process/watch-merge.sh`, passes too.

It reads the reply only for those command names, `/sdlc:intent`, `/sdlc:spec`, and `/sdlc:plan`, and for the background commands.
It reads the accepted plan the same way as the other hooks.
It blocks one time in each turn, so it cannot hold a session.

## The cleanup

Claude Code stops a background command only when the session closes, and it never removes a branch or a worktree that the agent made with `git`.
One `SessionStart` hook (`process/leftovers.sh`) removes what a merged pull request leaves on the machine.
It runs in the background, so the session does not wait for it. It runs only in a repository that uses the workflow.

- It deletes a local branch when a merged pull request has the same name and the same last commit. `git fetch origin pull/<number>/head` brings the branch back.
- It removes the worktree of that branch first. `git` keeps a worktree that holds an uncommitted file or a lock. The ignored files of a removed worktree go with it.
- It keeps the branch in use, the default branch, the main worktree, and a worktree where a process runs.
- It lists what it keeps: such a worktree with its processes, a branch with commits that no merged pull request holds and no new commit for a week, and a process older than a day that no session owns.

The agent tells the person what was removed and what is left over. The agent stops or deletes a left over item only after the person says yes.
The hook needs `gh` and `jq`. With no answer from GitHub, it removes nothing. A cloud session blocks `gh pr list`, so the hook removes nothing there. That session starts from a fresh clone.

## The post-push hook

One `PostToolUse` hook (`process/watch.sh`) keeps the pull request checks running after every push.
It runs only in a repository with `sdlc.yml`, `intent/`, `incidents/`, or `.claude/protected-paths`.
It runs after a `git push`, a `gh pr create`, or the MCP tool `create_pull_request` that succeeds.
A dry run, a tags-only push, and a delete push pass with no context.
It adds context that tells the agent to follow `references/pull-request-checks.md` for the open pull request.
The agent then watches the checks, fixes a failed check, and answers every review thread without a prompt from the person.
The same context tells the agent to end the turn with one line while the checks run, which says that the person does not need to act, and to name no merge or other later step.
In a [cloud session](install.md#use-the-plugin-in-a-cloud-session), the context names `process/watch-checks.sh` in its place, and the agent waits for the checks in the same turn. That script reads the checks through the REST API, because the cloud blocks `gh pr checks`.
It never blocks a command.

When the checks pass and the pull request waits for a merge, the agent runs `process/watch-merge.sh <number>` in the background.
The script reads the state of the pull request every 60 seconds and ends when a person merges or closes it. The agent then goes on, so the person does not report the merge.
Auto-fix in Claude Code starts the agent for a failed check or a review comment. [Its documentation](https://code.claude.com/docs/en/claude-code-on-the-web) names no merge event.
The watch ends when the session closes. A cloud session does not use it, because its machine pauses.

## The band

The band is one row above the prompt box. It shows the stage of the current branch and one button for the next step.
It needs a Git repository with a `sdlc.yml` and a branch other than the default branch.

A green check marks a finished step. A yellow dot marks the current step, and a status follows its name.
The band reads the files under `intent/` and `incidents/`, the Git state, and the pull request of the branch.
The button does one of these actions:

- `Insert <command>` and `Ask Claude to <action>` put text in the prompt box. The person sends it. The button does not replace a draft.
- `View pull request` opens the pull request in the browser of the machine that runs Claude Code.
- `Check if merged` runs `git fetch origin` and reads the state again.

The band refreshes when a session starts, when a turn ends, and every 30 seconds.
A refresh runs `git`. When the branch changes a file, it also runs `gh pr list`, which is a network call.
When `gh` is missing or not signed in, and in a cloud session, the band shows `Pushed, not merged` for a pushed document.
The band reads only a remote named `origin`, and it does not read a pull request from a fork.

The place where you run Claude Code decides if the band shows:

| Where you run Claude Code | The band |
| --- | --- |
| The terminal | It shows. |
| The Code tab of the desktop app, in a local session | It shows. |
| The VS Code chat panel | It shows. |
| The mobile app or claude.ai, connected to your machine with Remote Control | It shows in the terminal on your machine, and not on the phone or in the browser. |
| A cloud session, on the mobile app or claude.ai | It does not show in every session. |
| `claude -p` | It does not show. |

A missing band on a phone is not an error, and a plugin update does not add it.
The hooks still run on your machine when you connect with Remote Control.
Run `/sdlc:help` where the band does not show. It names the stage of the branch and the next step.
Claude Code sets these places. [Where mods run](https://code.claude.com/docs/en/plugins/mods/overview#where-mods-run) has the full list.

A mod runs with the permissions of the person and has no sandbox. [The Claude Code mods guide](https://code.claude.com/docs/en/plugins/mods/overview) explains mods.
`disableAllHooks` in managed settings turns off the band together with the other hooks. The plugin has no setting for the band alone.

## The Check gate

The Check gate runs on `git push`, `gh pr create`, and the MCP tool `create_pull_request`.
The committed `CLAUDE.md` or `AGENTS.md` names one command on its `- Check:` line.
The gate blocks the send until that command passes on the commit being sent.
The agent runs `process/verify.sh`, which runs the command on a clean working tree and records the pass inside `.git`.
`verify.sh` does not run Check again for a tree that already has a recorded pass.
It also keeps the pass when only files under `intent/` or `incidents/` changed after it, such as the evidence of a verifier.
A change to another markdown file needs a new pass, because a Check command can test it.
A branch that changes only `intent/` or `incidents/` passes without a run.
A repository with no `- Check:` line has no Check gate.
A push from another repository that does not use the plugin has no Check gate, when the command is only `git -C <folder> push` or `cd <folder> && git push`. In any other form, the gate checks the repository of the session.
The gate cannot see an agent that sends commits through its own script, so keep a required CI check on the default branch.

## The spend gate

The spend gate runs on every `Bash` command in each repository that enables the plugin. It needs `node`, and it does nothing without it.
It asks the person before a command that can cost money:

- A command that takes keys from a deployed environment, such as `railway run`, `doppler run`, `op run`, or `infisical run`.
- A command that names a variable that ends in `_API_KEY`, for any provider.
- A command that names the host of a paid AI API: `generativelanguage.googleapis`, `api.openai.com`, or `api.anthropic.com`.
- A package script whose name holds `eval`, `evals`, or `evaluate`, `claude -p`, and `claude plugin eval`.

It blocks a test, a lint, a type check, or a check script that already passed on the same code.
The same code means the same command, the same folders, the same files in them, the same scripts, and the same ignored `.env` files.
A commit of the same files does not open the check again. A failed run, a run in the background, and a build never count.
A run never counts when the command hides the exit code of the check. A pipe, `;`, `&`, or `||` after the check hides it, and so does `!`, `if`, `while`, or `$(...)` around it.
In a script, a check before another line counts only after `set -e`, and a check before a pipe needs `pipefail` too.
The gate counts a test tool only when the command runs it, and it counts `tsc` only with `--noEmit`.
The gate records each pass in `.git/sdlc-passed-runs`.
It reads the scripts that a command names, up to two levels deep. It does not read a command inside a heredoc.
It does not ask about a file that the command only lints, formats, moves, or deletes.
The gate matches a key of any provider by its ending, and it knows only those three hosts.
It does not see a key with another name, another host, a paid call inside a program, a CI workflow, or a subagent's tokens.
Each repository names its other paid commands in `permissions.ask` in `.claude/settings.json`, and Claude Code asks the person before each one. `/sdlc:install` finds these commands and prints the lines.
Set a spend limit at the provider too.

## The suppression gate

The playbook asks the agent to never skip or delete a failing test.
The suppression gate blocks a write that skips, focuses, or disables a test.
It covers JavaScript, TypeScript, Python, Go, Rust, Java, and Kotlin files.
A skipped test that the file already holds does not block the write.
The gate also reads the diff of a branch at `git push` and `gh pr create`, so a skipped test written by a shell command does not pass.
Generated and vendored files are exempt.
A `@generated` marker exempts a file only when the first five lines of the existing file hold it.
At a push, the first five lines of a new file can hold it too.
The gate matches file extensions in any case.
The gate does not flag `it.todo(...)`.
`@Ignore` counts only in a file that names JUnit, `kotlin.test`, TestNG, or Kotest, because other libraries use the same name.
The gate does not check code comments, lint suppressions, or type suppressions.
