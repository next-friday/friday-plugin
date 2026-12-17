# Hooks in the sdlc plugin

The hooks enforce the gates from [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook).
One `SessionStart` hook (`dispatch/session-start.sh` on `startup|resume|compact`) surfaces missing prerequisites and re-injects active branch, stage, accepted plan files, and active grants across context compactions.
`hooks.json` registers five `PreToolUse` entries, and each has a 15-second timeout and `onFailure: block`.
`dispatch/write.sh` matches `Write|Edit|MultiEdit|NotebookEdit`, and `dispatch/bash.sh` matches `Bash`.
Those two dispatchers route each tool event through all eighteen checks with no Node.js dependency.
`dispatch/mcp.sh` matches `mcp__.*` and runs the production gate on those tool calls.
When `SDLC_HOOK_ENGINE=ts` is set, those dispatchers delegate to `dispatch/run.ts` and `dispatch/hook-engine.ts` (requiring Node.js >= 22.18, with no `jq` required).
The TypeScript engine checks fewer file formats than the shell engine. It does not check the `Skills applied:` line, and it checks fewer `bands.yaml` keys, such as `sigma` and `window`. The shell engine is the default and the reference for those format checks.
The gate (`process/gate.sh`), the suppression gate (`process/suppression.pl`), and the `Stop` hook still run under `bash` and `perl`, so every engine needs them.
On native Windows without Git Bash, Claude Code runs hooks in PowerShell.
The `sh`, `bash`, and `perl` commands in `hooks.json` cannot start there, so the hooks with `onFailure: block` block every `Bash`, `mcp__.*`, and file-write call until Git Bash and `perl` are on `PATH`.
The suppression gate (`process/suppression.pl`) cannot start there either, so it blocks every `Write`, `Edit`, `MultiEdit`, and `NotebookEdit` call until `perl` is on `PATH`.
Set `SDLC_HOOK_SCOPE=repo` in user settings to limit workflow hooks to repositories with `sdlc.yml`, `intent/`, `incidents/`, or `.claude/protected-paths` while keeping secret scanning and `.git`/`.claude` write guards active everywhere.
The fourth `PreToolUse` entry (`process/gate.sh`) matches `Bash|mcp__.*` and runs the template gate. On a send it also runs the chained-send check, the suppression gate on the sent diff, the format gate, and the Check gate.
The fifth `PreToolUse` entry (`process/suppression.pl`) matches `Write|Edit|MultiEdit|NotebookEdit` and runs the suppression gate.
This page lists what each hook blocks and what it cannot check.
Read [README.md](../README.md) first for the commands.

Each block names who acts next in its `Retry:` line.
A block on the form of a command tells the agent to fix the command and run it again.
A commit that resolves a merge of the pushed base branch checks only the files that differ from that base.
When the remote does not answer, the hook uses the last fetched `origin` base.
The suppression gate checks only what `origin` does not yet hold on the branch, so one push by the person settles a suppression that is right.
The command `bash "<plugin>/hooks/scripts/process/verify.sh" && git push` passes the Check gate in one call, because the push runs only when the check passes.
A block on a merge, an approval, an acceptance line, a guarded file, or an unapproved production deploy tells the agent to stop for the person.

## The write hook

The write hook runs when an agent writes one of the paths that [README.md](../README.md#files-the-write-hook-guards) lists.
The write hook rewrites the template headings into their canonical order, except where a rule below says otherwise.
It keeps the text under each heading as the author writes it.
The templates are the `hooks/templates/*` files for those paths.
Each skill states the core writing rules: English, the present tense, one fact in each sentence, and a named actor.

The repairs work as follows:

- The intent, spec, and plan hooks keep the words under each heading.
- The `CLAUDE.md` or `AGENTS.md`, `REVIEW.md`, skill, and verifier repairs add missing lines.
  The `CLAUDE.md` or `AGENTS.md` repair leaves an existing file alone when that file lacks `## Commands` or `## Things Claude gets wrong`.
- When one of those files has none of its shape, the repair writes the whole template.
- The agent-evals repair writes the whole template when the workflow lacks one of its markers.
  The repair leaves an existing workflow alone when that workflow already lacks a marker.
- The skill repair removes `disable-model-invocation`, so a policy skill loads whenever the task matches it.
- The verifier repair removes the edit tools, so the verifier keeps tools such as Bash and Read but not Edit or Write.
  The repair reads a `tools:` list in flow style, and in block style with or without an indent.
- The intent, spec, and plan repairs read `Author:`, `From:`, and `Skills applied:` only above the first heading, so a later line with one of those words stays in its section.
- The skill repair turns a second `# ` title into a `## ` heading, and it keeps blank lines inside a code fence.

The bands hook blocks a `bands.yaml` that names no metric, so the service owner writes that file.
It also blocks a `bands.yaml` that lacks `baseline`, `rules`, `approved_runbooks`, a tier, the `log` action on `1sigma`, the `diagnose` action and the `tools` key on `2sigma`, or the `propose` action and the `routes` key on `3sigma`.
It blocks an invalid `window`, `sigma`, or `rules` value, and a `Write`, `Edit`, `MultiEdit`, or `NotebookEdit` entry in `2sigma` `tools` other than `Write(intent/*)` and `Edit(intent/*)`, and a bare `Bash` or `Bash(*)` entry there.
`examples/scripts/maintain-detect.sh` accepts a narrower allow-list, so it refuses some `tools` entries that this hook accepts, such as `Bash(npm test *)`.
It blocks a write that adds a runbook to `approved_runbooks` that committed `HEAD:bands.yaml` does not list, so an agent cannot approve its own runbook.

## The other write hooks

Four more write hooks run on every write.

- The secrets hook blocks a write that holds a credential, such as an AWS key or a private key.
  The commit hook runs the same scan on the lines each commit adds.
- The protected-path hook blocks a write to a path that `.claude/protected-paths` lists.
  - A line that ends in `ticket` allows the write when `CHANGE_TICKET` holds a ticket id.
    The default id is two or more letters, optional letters and digits, an optional dash, and digits, as in `CHG-1042` or `INC0012345`.
    A last word on the line, such as `migrations/* ticket CHG-[0-9]{4}`, replaces the default with an extended regular expression that the id must match in full.
    The hook checks the format and does not check that the ticket exists.
  - The commit hook applies the same list to each path a commit takes.
  - A glob cannot hold a space. Write `?` for a space in a path.
  - The hook reads `src/gen/`, `/src/gen/*`, and `./src/gen/*` as `src/gen/*`.
  - The hook also blocks every write inside the `.git/` folder.
  - The hook also blocks every write to `.claude/settings.json`, `.claude/settings.local.json`, `.claude/hooks/*`, `.githooks/*`, `.husky/*`, and `hooks/hooks.json`.
  - The hook does not expand `~` in a path.
    Claude Code sends absolute paths.
  - When two ticket lines match one path, the id must match the pattern of each line.
  - When a plain line and a ticket line match one path, the plain line blocks the write, and no ticket opens it.
- The plan-first hook blocks an agent write that adds an acceptance line to `intent.md`, `spec.md`, or `plan.md`.
  An acceptance line, such as `Accepted by:`, `Status: accepted by <name>`, or `Status: accepted.` with no name, counts.
  A placeholder such as `<name>` does not count.
  - On a branch with an `intent/<slug>/` folder, the hook blocks a write outside the markdown files in that folder and `bands.yaml`.
    The block lasts until a commit holds the `Accepted by:` line in `plan.md` with a name.
    After `plan.md` is accepted, editing a code file not listed under `## Files that change` emits a non-blocking `additionalContext` scope-drift notice immediately on `Write` or `Edit`, before commit time.
    A placeholder such as `<name>`, `TBD`, or `none` is not a name, also when a date follows it.
    The hook does this even when the folder has only `intent.md`.
  - On a branch with no `intent/<slug>/` folder, in a repo with `intent/` or `incidents/` folders, the hook blocks a write outside `intent/`, `incidents/`, and loop-command config files (`CLAUDE.md`, `AGENTS.md`, `REVIEW.md`, `bands.yaml`, `sdlc.yml`, `.claude/rules/sdlc/*`, `.claude/skills/*`, `.claude/agents/*`, `evals/*`, and `.github/workflows/agent-evals.yml`). On the branch `sdlc-install`, the hook also lets through `.github/CODEOWNERS` and `.github/PULL_REQUEST_TEMPLATE.md`.
    An incident fix has a committed `incidents/<slug>.md` in `HEAD`, and it passes.
- The intent, spec, and plan hooks block a write to `intent/<slug>/` files when the current branch is not named `<slug>`.
- The test hook reads a file as a test when its name matches a test pattern, such as `*.test.*`, `*_test.*`, `test_*.py`, `*Test.java`, or `*IT.java`. Both engines read the patterns from `hooks/config/test-patterns.txt`.
  It also reads every file under a root `spec/` or `specs/` folder, every file under `test`, `tests`, `__tests__`, `testdata`, `e2e`, or `cypress`, and Ruby, JavaScript, TypeScript, or Python files under nested `*/spec/` or `*/specs/` folders, in any letter case.
  An OpenAPI file named `*.spec.yaml`, `*.spec.yml`, or `*.spec.json` is not a test.
- On a branch with an `intent/<slug>/` folder, the test hook blocks an edit to a committed test.
  The edit passes when the accepted plan lists that test and no `test(...)` commit holds it since that acceptance.
  A bug fix commits the failing test with that header, so the test freezes during the fix.
- On an incident-fix branch with `incidents/<slug>.md`, the test hook blocks every edit to a committed test.
- On a detached HEAD, the hooks cannot find the plan.
  The plan-first hook blocks there in a repo with an `intent/` folder.
  The test and commit hooks block there in a repo with an `intent/` or `incidents/` folder.

## The MCP production hook

The MCP production hook (`dispatch/mcp.sh`) runs before each MCP tool call.
The playbook names this gap.
A gate on Bash does not cover a deploy tool that an MCP server exposes.
The hook acts on a tool whose own name, after the last `__`, holds `release`, `deploy`, `promote`, `rollout`, `publish`, `ship`, `apply`, `upgrade`, `delete`, `destroy`, `drop`, `restart`, `scale`, `patch`, `sync`, `run`, `trigger`, `execute`, `migrate`, `invoke`, or `terminate`.
The hook acts only when the tool name or the tool input holds the word `prod` or `production`, with or without a number, such as `mcp__deploy-prod__release` or `prod1`.
The hook blocks that call until `RELEASE_APPROVAL`, or an active release grant, names the commit at `HEAD` of the session folder.
The hook also blocks the call when the working tree holds uncommitted changes or the session folder is not a git repo.
A tool whose name starts with `list`, `get`, `describe`, `read`, `search`, `show`, `fetch`, or `view` passes the hook, unless a later word of its name is a release word, such as `get_and_deploy`.
The hook blocks a call whose input is not JSON.
A production tool whose own name holds `rollback` or `runbook` passes only when committed `HEAD:bands.yaml` lists the full tool name, such as `mcp__deploy-prod__rollback`, under `approved_runbooks`.
The playbook treats rollback as a pre-approved runbook, and the service owner approves each one in `bands.yaml`.
A tool whose name and input never say `prod` or `production` passes the hook, so give each environment its own MCP server, as the playbook does.
The hook does not read the prod `command` or `workflow` in `sdlc.yml`.
The hook matches `RELEASE_APPROVAL` to `HEAD` of the session folder, not to the version that the tool input names.
The release manager confirms the version in the tool input before the agent calls the tool.
Without `jq`, the hook reads the whole payload.
It then also blocks a production `status` or `rollback` call when any part of the payload holds a release word, such as `deploy`.

## The command hooks

Four hooks run before a shell command.

- The runbook hook (`check-runbook.sh`) blocks a command that invokes a `runbook:<name>` reference or a script under `runbooks/` when committed `HEAD:bands.yaml` does not list that runbook under `approved_runbooks`.
- The production hook blocks a production deploy until `RELEASE_APPROVAL` names the commit being released.
  The release manager or the incident commander sets `RELEASE_APPROVAL`.
  Deploy commands also stop when the working tree holds uncommitted changes.
  This hook acts only on a command that holds the word `prod` or `production`, or the prod command or workflow that `sdlc.yml` declares.
  When it cannot read `sdlc.yml`, it blocks the command.
  The engineer corrects `sdlc.yml`.
  The release manager confirms the target before the agent runs the command again.
  A read-only command passes, such as `kubectl get pods -n prod 2>/dev/null` or `helm --kube-context prod list`, and so does a push to a branch that is not production.
  A push to a remote whose name holds `prod` or `production`, such as `heroku-production`, counts as a deploy when the command names that remote.
  A bare `git push` that goes to such a remote through its upstream setting passes the hook.
  The hook blocks a deploy that names another folder with `-C` or `--cwd`.
  It blocks a command that runs more than one step that writes, such as `git stash pop && vercel deploy --prod`.
- The push hook allows only a plain `git push [-u] [-q] [-v] [-n] [--tags] <remote> [branches]` to a branch other than the default.
  A push with `--tags` sends tags and no branch, so it passes.
  The hook treats `main`, `master`, `trunk`, the branch that `refs/remotes/<remote>/HEAD` names, and the branch that `init.defaultBranch` names as the default.
  The three names are a fallback.
  An organization with another default branch must set `origin/HEAD` or `init.defaultBranch`.
  The push hook then treats that branch as the default for the remote it reads.
  Without either setting, a push to that branch passes the hook.
  It blocks these actions:
  - A force push, a delete, a wildcard or variable refspec, and push config changes.
  - `gh pr merge`, an approving `gh pr review`, and a merge through `gh api` or `curl`.
  - A refspec that sends one branch to another, such as `side:pay`.
  - A `gh api` write to a reviews, contents, branches, rulesets, deployments, releases, or workflow-dispatch endpoint, and any GraphQL mutation with a top-level field other than `resolveReviewThread`.
  - A git command that sets `GIT_DIR`, `GIT_WORK_TREE`, or a `GIT_CONFIG` variable.
  - `git remote add`, `git remote set-url`, `--mirror`, and a remote mirror setting.
  - A command that writes an acceptance line, such as `echo "Accepted by: Ada" >> plan.md`.
  - A path to a git transport binary, such as `$(git --exec-path)/git-push`.
  - A git or gh subcommand that a variable or a substitution supplies, such as `git $c`.
  - A Makefile, justfile, or Taskfile in the directory, when it holds a push or a pull request action.
  - A package.json script or a script file that the command names, when it holds a push or a pull request action.
  The hook reads `remote.pushDefault`.
  It blocks a push without a branch when `push.default` is `matching`.
  Agent work reaches the default branch through a pull request that the code owner merges.
- The commit hook blocks a commit that adds an acceptance line to `intent.md`, `spec.md`, or `plan.md`.
  It also blocks these commits:
  - A commit that changes or removes a filled `- Check:` line in `CLAUDE.md` or `AGENTS.md`. The person who owns the repository makes that commit.
  - In a repo with `intent/` or `incidents/` folders, a commit outside `intent/`, `incidents/`, and loop-config files (`CLAUDE.md`, `AGENTS.md`, `REVIEW.md`, `bands.yaml`, `sdlc.yml`, `.claude/skills/`, `.claude/agents/`, `.claude/rules/sdlc/`, `.github/workflows/agent-evals.yml`, `evals/`) on a branch with no `intent/<slug>/` folder and no committed `incidents/<slug>.md`. On the branch `sdlc-install`, a commit of `.github/CODEOWNERS` or `.github/PULL_REQUEST_TEMPLATE.md` passes.
  - A commit of any path outside that folder's markdown, on a branch with an `intent/<slug>/` folder and no accepted `plan.md`.
  - A commit with a path outside Files that change, on a branch with an accepted `plan.md`.
    The commit passes when the staged `plan.md` lists that path.
    A `.png`, `.jpg`, `.webm`, `.mp4`, or `.txt` file under `intent/<slug>/evidence/` needs no listing, because the verifier saves its evidence there.
  - A staged change to a committed test that the test hook would block.
  - A commit that deletes a file under the change folder, such as `plan.md`.
  - A commit chained after another command, such as `npm test && git commit -am x`.
    The agent runs the two commands one after the other.
  A command that commits may hold only `cd`, `git add`, `git rm`, `git mv`, and git reads, because the hook reads the files before the command runs.
  The hook reads a commit message as text, not as paths.
- The commit hook blocks a commit whose header breaks the commit convention.
  The header has the form `type(scope): subject`.
  The type is one of `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, and `wip`.
  The hook defines that list, so a change to `.claude/rules/commits.md` does not change it.
  The scope is lower case.
  The header has 100 characters or fewer.
  The subject has 50 characters or fewer, does not start with a capital letter, and has no full stop.
  A subject that starts with a digit passes.
  The header holds no `!`.
  The hook reads the first `-m` message of each commit, so the hook blocks a commit with `-F` or an editor.
  A commit with `--no-edit`, `-C`, or `--reuse-message` and no `-m` or `-F` keeps the message of an earlier commit, and the hook does not read that message.
  A message that holds `$(...)` or a backtick outside single quotes runs code, so the hook blocks the commit.
  In a repo with an `intent/` or `incidents/` folder, the hook also blocks these actions:
  - A `git reset` to a commit that is not on the branch, `git branch -f`, `git checkout -B`, and `git switch -C`.
  - A git alias.
  - A merge on a detached HEAD.
  On an sdlc branch, the hook also blocks these actions:
  - `git commit --amend`, `git rebase`, `git cherry-pick`, `git am`, and `git revert`.
  - A merge of any branch other than `origin/<base>` or this branch.
  - A pull of a branch other than the base or this branch.
  The commit hook reads `<base>` from `origin/HEAD` or `init.defaultBranch`, and it falls back to `main`, `master`, and `trunk`.
  An organization with another default branch must set `origin/HEAD` or `init.defaultBranch`.
  The commit hook also enforces these rules:
  - Block `git fetch` with a refspec that writes a local branch, and block `git branch -m`.
  - Block a git command that sets `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, or a `GIT_CONFIG` variable.
  - Block `--git-dir` and `--work-tree`.
  - Read `git add -f` and `--pathspec-from-file`.
  - Read a staged binary file as text, so a `-diff` attribute does not hide a credential.

The accepted plan is `plan.md` as of the commit that last changed its `Accepted by:` line.

## The verifier base branch

The verifier uses the same base-branch fallback chain as the hooks.
It reads `origin/HEAD` first.
It reads `init.defaultBranch` next.
It falls back to `main`, `master`, and `trunk`.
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
- A suppression form that the gate does not list. The gate lists the common forms of each language.

The hooks stop a mistake by an agent that follows the workflow.
The hooks do not stop an agent that works to get past them.
Branch protection, code owner review, and the production environment on GitHub stop that agent.
The Claude Code docs say the same: a rule that matches command text is not a security boundary.
The Claude Code sandbox with `sandbox.filesystem.denyWrite` on `.claude/settings.json`, `.claude/settings.local.json`, `.git/hooks`, `.git/config`, and `.husky` blocks a Bash write to those paths in any form. [examples/settings/repo-settings.json](../examples/settings/repo-settings.json) holds that list. The sandbox limits Bash commands only, so the write hooks still guard the file tools.

### Commands and writes

- An agent that writes a file through a script it runs can get past the write hooks.
  The commit hook still checks the plan, the frozen tests, the protected paths, and the secrets in that file, and the push gate checks its suppressions.
  The format checks for intent, spec, plan, and the other artifacts do not run on such a write.
- The shell hooks expand a git alias before they check the command.
  They read the aliases from the git config of the working folder and of each folder that the command names with `cd`, `pushd`, or `-C`.
  They match an alias name in any letter case, with or without quotes or backslashes, as the shell and git do.
  They skip an alias that has the name of a built-in git command, because git runs the built-in command.
  An alias that reaches a folder another way, such as `--git-dir` or a variable, can hide a push or a commit.
  An alias can have more than one definition, such as one in the user config and one in the repo config.
  The hooks expand the command once for each definition, up to four times. Because of that, a read-only alias can block a command that git would run without writing to the remote.
  The hooks block a command when an alias name is still a git subcommand after those passes.
  An alias name that reaches git through `xargs` or another program's input is not expanded.
- The push and commit hooks block a git subcommand that a shell variable supplies, as in `SUB=push; git $SUB`.
- A directory variable after `git -C` passes before a read command, as in `git -C "$dir" status`. It blocks before a command that writes, as in `git -C "$dir" push`.
  The push, commit, and production hooks also block a program that a shell variable or a substitution supplies in command position, as in `C='git push origin main'; $C`.
  The production hook blocks that form only when the command also names production.
  The engineer writes the deploy as its own command, with the words written out.
  The release manager confirms the command before the agent runs it again.
- The production hook reads the prod `command` and `workflow` in the `sdlc.yml` of the repo that holds each folder the command works in.
  Those folders are the working folder and each folder that a `cd`, `pushd`, or `-C` names.
  It reads plain values, quoted values, `>` and `|` block scalars, and one-line flow maps. It accepts keys in any letter case, tab indentation, and Windows line ends.
  It compares the text with quotes and backslashes dropped, in lower case, with each run of spaces as one space.
  A command whose text holds the prod command, or the file name of the prod workflow, needs `RELEASE_APPROVAL` even when it never says prod.
  A prod command that a shell variable splits, as in `s=./scripts/ship-it.sh; $s --live`, passes the hook only when the variable is in an argument. The hook blocks a variable in command position.
  A command substitution that expands to nothing other than an empty `$()`, such as `$(:)`, splits a word. When it is in an argument, it hides that word from command hooks. The hook blocks a substitution in command position.
  The hook does not read a YAML list under `prod:` or under `command:`.
  It reads a `prod` or `production` key under `deploy:` or at the top, and a comment line between the keys.
  A tab mixed with spaces in the indentation can hide the prod key.
- The hooks match the acceptance words with ASCII spaces, tabs, and `**` around `Status`.
  A Unicode space, such as a non-breaking space, between `Status:` and `accepted` passes.
  A command that starts a workflow by its display name, such as `gh workflow run Promote`, passes when it omits `prod`. It stops only when it matches the `name:` value in the workflow file that `sdlc.yml` declares.
  A deploy script passes the hook when its name and arguments never say prod or production, and `sdlc.yml` does not declare it.
- An approved deploy can still run a program that its command names, such as a helm post-renderer.
- The hooks treat `terraform plan` as read-only, although it can run external data sources.
- The hooks read a whole Makefile and follow its `include` lines.
  They read the Makefile of the working folder and of each folder that `make -C` or `make --directory` names.
  The hooks block every command that runs a file containing a push.
  They do not follow a justfile or Taskfile include.
- The hooks read one package.json script that a command names.
  They do not read a script that the script calls.
  Without `jq`, they read a script only when its whole entry appears on one line, as in `"release": "git push origin main",`.
- A Python or Node program file that runs git passes the hooks unless the command names the file and the file holds a push.
- The command hooks block an interpreter that runs a command inline, such as `python3 -c` with `subprocess`.
- The command hooks block a pipe into a shell, and a shell or `eval` on a variable or a substitution.
  The hooks cannot read the commands that run in those cases.
- The guard on `.claude/settings.json` and `.git/config` reads the write verbs in a Bash command.
  A write through a tool the guard does not name passes.
- The hooks block some safe commands.
  The hooks block a command that writes the words `Status: accepted` to any file, even when the file is not `intent.md`, `spec.md`, or `plan.md`.
  The production hook blocks a `sed` or `pytest` command that names production beside a word such as deploy or apply.
  The production hook acts when the command names prod or production, names the command or workflow declared in `sdlc.yml`, or names a deploy tool.
  The deploy tools are: `deploy`, `release`, `rollout`, `promote`, `publish`, `sync`, `apply`, `upgrade`, `kubectl`, `helm`, `terraform`, `pulumi`, `ansible`, `serverless`, `cdk`, `fly`, `vercel`, `netlify`, `heroku`, `gcloud`, `aws`, `az` followed by a space, `ship`, `compose`, `docker`, `argocd`, `wrangler`, `skaffold`, `kustomize`, `eksctl`, `nomad`, `railway`, `gh workflow run`, and `git push`.
  The hook compares those words in lower case.
  A deploy through a tool outside that list passes when the command never says prod and `sdlc.yml` does not declare the deploy.
  The hook cannot tell what an unfamiliar tool deploys.
- The push hook allows only the plain push shapes above.
  A push with another option waits for a person.
- The hooks also block a `curl` read of a merge or reviews endpoint and a `gh api` read of a merge endpoint.
- A `gh api` read of a reviews endpoint passes.
  The push hook blocks a `gh api` call that sends fields or input to a reviews endpoint.
- A person runs those commands, or the agent rewrites them without those words.
- The shell hooks split a command at spaces, so a path that holds a space reads as two words.
- The shell hooks follow a `cd` inside `( )` as if it changed the directory of the whole command.
- On a symlinked folder, a symlink chain that resolves outside it can reach a protected path past the protected-path hook.

### Secrets and environment

- A secret value that holds a space, `#`, or `$` passes the secrets hook.
- A password value that holds only letters passes the secrets hook.
- Without `perl`, the secrets hook cannot check any write, so it blocks every write, also a write that holds no credential.
- Claude Code before 2.1.295 lets the action through when a hook times out or crashes, because it ignores `onFailure: block`.
  The plugin sets a 15-second timeout on each of the five `PreToolUse` entries, so a normal check finishes first.
- Without Perl 5.14 or newer, the commit, push, production, and runbook command hooks fail closed and block every command.
- Without `jq`, the commit hook still checks every commit.
- Without `jq`, the protected-path, plan-first, and test hooks block every write in a repo that has `intent/`, `incidents/`, or `.claude/protected-paths`.
  They read the folder from `cwd`, and they follow a file symlink up to ten links.
  In any other repo, they block each write to a file the plugin gates and allow every other write.
  [install.md](install.md) lists each one.

### Files and tests

- On a case-insensitive disk, a deleted test that comes back under another letter case passes the test hook.
- The plan hook reads a `## Proof` heading inside a code fence as the Proof section.
- The plan hook checks that Order of work holds a numbered step.
  It does not check that the steps are right or that they cover the files.
- The skill hook blocks a skill folder whose name is not lower-case words joined by hyphens.
- The bands hook checks the keys of `bands.yaml`, including `approved_runbooks`.
  It does not check that the service owner chose the thresholds or listed the right runbooks.
- The artifact repairs can move a heading before `## Commands`, or a list in another bullet style.
- The agent-evals hook checks that `.github/workflows/agent-evals.yml` contains the required non-comment markers (`evals/*.json`, `claude -p`, `.prompt`, `CLAUDE.md` or `AGENTS.md`, `.claude/**`, and `schedule:`).
  The hook rebuilds the workflow from `hooks/templates/agent-evals.md` only when a marker is missing.
  A workflow with every marker keeps its own changes.
  It does not check that the workflow runs the right tests in the target repository.
- A commit message of many thousands of words can run the commit hook past its 15-second timeout.

### Acceptance

- The hooks block an agent that writes an acceptance line.
  They do not check who writes it when a person writes it outside the agent.
- A person who types an `Accepted by:` line in an editor, and commits it, passes the hooks with any name.
- An incident fix has a committed `incidents/<slug>.md` in `HEAD` and no `intent/<slug>/` folder, so it passes the plan gate without a plan. An uncommitted `incidents/<slug>.md` does not open the plan gate.
- The agent can add a path to Files that change in `plan.md` and commit it with that path, without a new acceptance.
  The code owner sees that change in the pull request.

### Gates outside the hooks

- The shipped hooks return `allow` (with optional `updatedInput` template repairs or `additionalContext` early scope-drift notices) or `block`. For an interactive approval gate that prompts a designated approver, add an `ask` hook from [examples/scripts/approval-ask-hook.sh](../examples/scripts/approval-ask-hook.sh).
- Engineers can turn off the plugin hooks in their own settings, unless managed settings ship them.
- The process gate calls `git ls-remote` and `git fetch` on `origin` inside a `PreToolUse` hook with a 15-second timeout, so a slow remote delays the command. An offline remote makes the gate use the last fetched `origin` base. A remote that answers but whose commit cannot be fetched blocks the command.
- `process/gate.sh`, `process/stop.sh`, and `process/suppression.pl` have no TypeScript port, so they always run under `bash` and `perl`.
- The visual diff reads only 8-bit RGB and RGBA PNG files.
- `sdlc-accept.sh` and `sdlc-grant.sh` detect an agent only through the `CLAUDECODE` environment variable, so an agent that unsets it, or a harness that does not set it, can run them.
  The command hook blocks a command that clears `CLAUDECODE`.
- The production hook acts only on a command that names `prod` or `production`, or on the deploy that `sdlc.yml` declares, so a deploy such as `npx prisma migrate deploy` passes until `sdlc.yml` declares it.
- Each `PreToolUse` hook sets `onFailure: block`, so a hook that cannot start, crashes, or runs past its timeout blocks the tool call.
  `onFailure` needs Claude Code 2.1.295 or later.
  The docs do not say what an older version does with it.
  The MCP production hook never grants a call, because it only blocks or passes.
  Keep the production MCP `release` tool off the managed allowlist.
  Then a person still approves the call at the prompt, and a `dontAsk` run denies it, even when the hook fails.
- Branch protection and code owner review on the base branch are the gates that hold.
  The organization sets those gates up. [organization.md](organization.md) lists them.

## The template gate

The template gate runs when an agent opens or edits a pull request or an issue with `gh` or a GitHub MCP tool.
It reads the templates from the last commit.
A pull request body keeps each heading of one pull request template and writes text under it.
An issue body answers each required field of one issue form, or each heading of one Markdown issue template.
A section that is empty or still holds the template text blocks the call.
With `gh`, the body comes from `--body-file`.
A repository with no template has no template gate.
The gate does not judge whether the text is true or useful.

## The format gate

The format gate runs on `git push`, `gh pr create`, and the pull request tool call.
It runs the write checks on each `intent.md`, `spec.md`, `plan.md`, and incident file that the branch adds or changes.
It reads the committed file, so it also checks a file that a shell command writes.
It checks the format only. The write hook keeps the branch and acceptance checks.
It blocks and does not apply the repairs of the write hook.
It needs `jq`.

## The stop gate

One `Stop` hook (`process/stop.sh`) keeps the agent from ending a turn with work it can finish.
It runs only in a repository with `sdlc.yml`, `intent/`, `incidents/`, or `.claude/protected-paths`.
It blocks a stop when the reply leaves work for later, such as `I'll run the tests`.
It blocks a stop when the reply hands the person a step, such as `Please run npm test`. A line with a `/sdlc:` command or an acceptance command passes, and so does a line that ends with a colon before that command.
It blocks a stop when the branch has an accepted plan and a tracked file, or a file that the plan lists under `## Files that change`, is uncommitted outside `intent/` and `incidents/`.
It reads the accepted plan the same way as the other hooks, so `Accepted by: TBD` is not an acceptance.
It blocks one time in each turn, so it cannot hold a session.
It reads the reply for English phrases only.

## The Check gate

The Check gate runs on `git push`, `gh pr create`, and the MCP tools that write commits on GitHub.
The committed `CLAUDE.md` or `AGENTS.md` names one command on its `- Check:` line.
The gate blocks the send until that command passes on the commit being sent.
The agent runs `process/verify.sh`, which runs the command on a clean working tree and records the pass inside `.git`.
`verify.sh` does not run Check again for a tree that already has a recorded pass.
A branch that changes only `intent/` or `incidents/` passes without a run.
A repository with no `- Check:` line has no Check gate.
The gate cannot see an agent that sends commits through its own script, so keep a required CI check on the default branch.
The gate also blocks `merge_pull_request` and `enable_pr_auto_merge`, and the camelCase names `mergePullRequest` and `enablePrAutoMerge`.

## The suppression gate

The suppression gate blocks a write that adds a lint or type suppression, or that skips or focuses a test.
It covers JavaScript, TypeScript, Python, Go, Rust, Java, Kotlin, Ruby, and shell files.
A suppression that the file already holds does not block the write.
The gate also reads the diff of a branch at `git push` and `gh pr create`, so a suppression written by a shell command does not pass.
Generated and vendored files are exempt.
A `@generated` marker exempts a file only when the first five lines of the existing file hold it.
At a push, the first five lines of a new file can hold it too.
The gate matches file extensions in any case.
A person who accepts a finding adds the suppression and sends the branch.
The gate does not read lint, compiler, or CI configuration, so a change that turns a rule off needs review.

### The comment gate

The suppression gate also blocks a write or a push that adds a code comment.
An agent reads a comment as an instruction, and a stale comment misleads the next agent.
A comment passes only when ESLint requires it, in a JavaScript, TypeScript, Vue, Svelte, or Astro file:

- A comment that matches `/falls?\s?through/i`, for `no-fallthrough`.
- A `// no default` comment, for `default-case`.
- A comment alone in an empty block, for `no-empty`.
- An ESLint directive and a `@ts-` directive. The suppression rules above still gate `eslint-disable`, `@ts-ignore`, `@ts-nocheck`, and `@ts-expect-error`.
- A `/** */` JSDoc block, when the ESLint config at the repository root names `jsdoc/require-jsdoc` or a `jsdoc` recommended config.
- A comment at the top of the file, when the ESLint config names a header rule, such as `header/header` or `notice/notice`.

No ESLint rule requires a comment in another language, so the gate blocks every new comment in Python, shell, Ruby, Perl, R, Go, Rust, Java, Kotlin, C, C++, C#, Swift, Scala, Dart, and PHP files.
A `#!` line and a Go `//go:` directive pass.
A comment that the file already holds passes.
The gate skips strings, Python docstrings, and shell heredocs, so a `#` or a `//` inside them passes.
The gate reads `eslint.config.*`, `.eslintrc*`, and `package.json` at the repository root as text. It does not run ESLint.
