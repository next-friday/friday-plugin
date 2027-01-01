# Customer duties and blocked actions

The plugin does not finish the setup of your organization.
Each duty below has one owner.
The agent names the owner. The agent does not do the duty.

## Duties before the first session

| Duty | Owner | Where | Done when |
| --- | --- | --- | --- |
| Install `jq`, and start the editor from a shell where `jq` is on the PATH. On native Windows, install Git for Windows first. | Engineer | Developer machine | `jq --version` prints a version in that shell. |
| Install `perl` (5.14+) and `bash`. macOS, Linux, and Git for Windows ship them. Every engine needs them for the gate and the suppression gate. | Engineer | Developer machine | `perl -v` and `bash --version` print a version. |
| Install `gh`, and run `gh auth login`. | Engineer | Developer machine | `gh auth status` shows a signed-in account. |
| Set the default branch to `main`, `master`, or `trunk`, or set `init.defaultBranch` or `refs/remotes/<remote>/HEAD` to your default branch. | Platform engineer | Developer setup | `git config init.defaultBranch` or `git symbolic-ref refs/remotes/origin/HEAD` names your default branch. |
| Require a pull request, one approval, and a code owner review on the default branch. Block direct pushes and force pushes. Give the agent's account no bypass. | Repo admin | GitHub, Settings, Branches or Rulesets | `/sdlc:install` reports the rule as present. |
| Turn on **Automatically delete head branches**, so each merged intent or spec pull request frees the branch `<slug>` for the next file. | Repo admin | GitHub, Settings, General | `gh api repos/<owner>/<repo> --jq .delete_branch_on_merge` prints `true`. |
| Name a second reviewer, or set Required approvals to 0 in the default-branch ruleset and keep the pull request rule and the required checks, when one person is the only code owner. | Repo admin | GitHub, Settings, Rules | A pull request by the only code owner merges after the checks pass. |
| Approve the `.github/CODEOWNERS` file that `/sdlc:install setup` adds to its pull request for `intent/`, `incidents/`, `.claude/`, `sdlc.yml`, `bands.yaml`, `REVIEW.md`, `CLAUDE.md`, `AGENTS.md`, and `.github/workflows/`. | Code owner | Target repository | The file names an owner for each path. |
| Approve `sdlc.yml`, `.claude/rules/sdlc/`, and the plugin block in `CLAUDE.md` or `AGENTS.md` in the pull request that `/sdlc:install` opens. The rules files tell every agent session in the repo how to act. | Code owner | Pull request | The pull request merges, and the rules files are on the default branch. |
| Approve the `.github/PULL_REQUEST_TEMPLATE.md` that `/sdlc:install setup` adds to its pull request. Every pull request by an agent or an engineer uses it. | Code owner | Target repository | The file exists, and each pull request body has its headings in that order. |
| Apply the content that `/sdlc:install` prints for `.claude/settings.json`. | Code owner or repo admin | Target repository | The file holds the repo linter and check hooks, and a `permissions.ask` line for each command that costs money. |
| Apply the content that `/sdlc:install` prints for `.claude/protected-paths`. | Code owner | Target repository | The file lists each protected path. |
| Deploy the managed-settings JSON that `/sdlc:install` prints, with your organization's `friday-plugins` `<owner>/<repo>`, when the organization uses managed settings. | Platform or IT admin | MDM or admin console | `enabledPlugins` for `sdlc@friday-plugins` is active on developer machines, `allowManagedHooksOnly` is `false` unless repo hooks are also shipped in managed settings, `useAutoModeDuringPlan` is `false`, and `requiredMinimumVersion` is `2.1.328` or later. |
| Create a production environment with required reviewers, and point the deploy workflow at it. | Repo admin and release manager | GitHub, Settings, Environments | `/sdlc:install` reports the environment as present. |
| Create `CLAUDE.md` or `AGENTS.md` with the build, test, and rollback commands. | Code owner | Target repository root | `/sdlc:project-guide` reports the file as present. |
| Approve the `REVIEW.md` that `/sdlc:install setup` adds to its pull request, and the `bands.yaml` thresholds when the service uses bands. | Tech lead and service owner | Target repository root | Each file exists. |
| Optional: keep a staging environment. `/sdlc:release` rehearses the rollback there when the rollback command changed. | Release manager | Release runbook | The runbook records the rollback command, its timestamp, and its output from staging. |

## Duties during each change

| Duty | Owner | Where |
| --- | --- | --- |
| Move the repository to a new plugin release, as [Update a repository](../../../docs/install.md#update-a-repository) says. One pull request holds every file that changes. | Engineer | Own terminal, or a cloud session and the GitHub website |
| Merge the pull request of `intent.md` to accept it, or close the pull request to reject it. | Product owner | GitHub pull request |
| Merge the pull request of `spec.md` to accept it, or close the pull request to reject it. | Product owner | GitHub pull request |
| Approve the plan in plan mode. The agent commits `plan.md`. | Engineer | Claude Code |
| Issue a ticket id for each protected path that has the `ticket` word. A repository without a change system has no such line. | Change manager | The change system |
| Approve the prompt before a change to a `ticket` path. Optional: run `npx github:next-friday/friday-plugin grant ticket <id>`, or set `CHANGE_TICKET=<ticket id>`, to skip the question for a longer piece of work. | Engineer | Claude Code |
| Approve and merge each pull request. | Code owner | GitHub |
| Approve the prompt before the production deploy, after you compare its commit with the release summary from `/sdlc:release`. Optional: run `npx github:next-friday/friday-plugin grant release <sha>`, or set `RELEASE_APPROVAL=<sha>`, to skip the question. | Release manager or incident commander | Claude Code |
| Deploy to production through the environment and its reviewers. | Release manager | GitHub Actions or the platform |

## Actions the agent asks about

The hooks ask the person before these actions in an agent session.
Claude Code shows the reason in its permission prompt.
The person approves the prompt or declines it.
The hooks do not check a command that you run in your own terminal.
Branch protection and the CI checks are the gate for those commands.

- Force-push, push to the default branch, or push a refspec that deletes a remote branch.
- Approve a pull request, or merge a pull request.
- Run a production command that `sdlc.yml` declares, with no release approval for the commit.
- Commit the first `fix` on a branch that changes no test, or commit a small bug fix plan that has no `spec.md`.
- Change the failing test that a `test(...)` commit added for a fix, or a committed test on an incident branch.
- Change a path that `.claude/protected-paths` lists, with no ticket id for a `ticket` line.
- Commit a change to the `- Check:` line, a new runbook in `approved_runbooks`, or the removal of a production target from `sdlc.yml`.
- Open a code pull request with no verifier evidence, or a screen change with no screenshot.
- Run a command that can cost money.

## Actions the agent stops for

The hooks block these actions in an agent session.

- Push or open a pull request before the Check command passes, with a body that skips the template, or with a skipped test.
- Run the accept or grant command.
- Commit with a bad header, or commit files that the accepted plan does not list.
- Run a git command that brings in commits that the plan check did not read. The message names the command that the agent runs in its place.
- Run a `git reset` that removes the frozen test commit of a bug fix from the branch, or commit the deletion of that test.
- Write a credential, `.claude/protected-paths`, `.claude/settings.json`, or a hook file. The message gives the link to edit a committed file on the GitHub website.

## When a hook blocks you or asks

A block message starts with `The sdlc plugin hook blocked this command` or `The sdlc plugin hook blocked the MCP tool call`, or names the file that it stopped.
The message ends with a `Fix:` line and a `Retry:` line.
An ask starts with `The sdlc plugin hook asks before` and ends with a `Fix:` line.
Read the `Fix:` line first.
Do the step in the table, or approve the prompt when the action is right. Then run the command again.

| What the message says | Who clears it | What to do |
| --- | --- | --- |
| `jq is not installed` | Engineer | Install `jq`, for example with `brew install jq`. Start the editor again from a shell where `jq` is on the PATH. |
| `HEAD is detached`, or `Files under intent/<slug>/ live on the branch` | Engineer | Run `git switch <slug>`, or `git switch -c <slug>` when the branch does not exist. Keep the folder and the branch name the same. |
| `has no intent/<branch>/plan.md`, or `has no accepted plan` | Engineer | Run `/sdlc:intent` on the branch, then `/sdlc:spec`, then `/sdlc:plan`. |
| `has no intent.md`, or `has no spec.md` | Engineer | Run the command that the `Fix:` line names first. The product owner merges the pull request of each file before the next command. For a small bug fix, tell the agent so and run `/sdlc:plan`. |
| `is a small bug fix with no spec.md` | Engineer | Approve the prompt when the fix restores agreed behavior and touches no migration, money, permission, personal data, or data deletion. Otherwise deny it, and run `/sdlc:intent`. |
| `cannot change a path that needs an accepted spec.md` | Engineer | Run `/sdlc:intent`, then `/sdlc:spec`. The fix takes the full order. |
| `is not on the default branch` | Product owner | Merge the pull request of the named file. The agent then runs `git fetch origin` and starts the next file on a branch from the default branch. |
| `These paths are not under Files that change` | Engineer | Agree in the chat. Ask the agent to add the path under Files that change in `plan.md`, and to stage `plan.md` in the same commit. The agent does that edit only after the engineer agrees. A path that fixes a bug in the same screen or flow needs no agreement. |
| `changes or removes the Check command` | Repository owner | Compare the old and the new command in the prompt. Approve it when you want the new command. Otherwise decline it. |
| `bands.yaml is not committed` | Service owner | Commit `bands.yaml` with `chore(bands): add bands`, then run the runbook again. |
| `matches the line ... ticket ... CHANGE_TICKET is not set` | Engineer | Approve the prompt when the change manager issued a ticket for this change. Otherwise decline it. |
| `CHANGE_TICKET does not match the pattern` | Engineer | The pattern is on the line in `.claude/protected-paths`. Approve the prompt when the change manager issued a ticket for this change. Otherwise decline it. |
| `matches the line ... in .claude/protected-paths` without the ticket word | Code owner | Approve the prompt when this path needs a change by hand. Otherwise decline it, and the agent changes the source that the path is generated from. |
| `RELEASE_APPROVAL is not set`, or `RELEASE_APPROVAL is ... which does not name the commit` | Release manager or incident commander | Compare the commit in the prompt with the SHA from `/sdlc:release`. Approve the prompt to ship that commit. Otherwise decline it. |
| `is the failing test that a test(...) commit added`, or `These paths are failing tests` | Engineer | Approve the prompt only when the test itself is wrong. Otherwise decline it, and the agent fixes the code. |
| `delete or rename failing tests` | Agent, then engineer | The agent restores the test and fixes the code. When the test itself has to go, the engineer decides. |
| `is a committed test`, or `These paths are committed tests` | Incident commander | Approve the prompt only when the test itself is wrong. Otherwise decline it, and the agent fixes the code. |
| `adds runbooks to approved_runbooks` | Service owner | Approve the prompt when you vetted each runbook that it names. An agent then runs them with no question. |
| `removes the declared production target` | Release manager | Approve the prompt when that command no longer deploys to production. Otherwise decline it. |
| `The commit has no -m message` | Engineer or agent | Add `-m "<type>(<scope>): <subject>"` to the commit. |
| `The header does not have the form`, `The type is not one of`, `The subject`, or `The scope` | Engineer or agent | Rewrite the header as `type(scope): subject`. Use a type from the list in `docs/hooks.md`. Keep the subject lower case, short, and without a full stop. |
| `The push targets the default branch`, or `The refspec ... force-pushes` | Engineer | Decline the prompt. Push a branch with `git push origin <slug>`, then open a pull request. The code owner merges it. |
| `The Check command` and `has not passed on the commit you are sending` | Agent, with the engineer | The agent commits the work, then runs `bash "<plugin>/hooks/scripts/process/verify.sh" && git push <arguments>`. When the check also fails without the change, the agent stops and names the failing check for the engineer. |
| `The command changes commits and sends them in one call` | Agent | Run the git commands first. Then run the push or the pull request command on its own. |
| `The hook cannot read the default branch of origin` | Agent | Run `git fetch origin`, then run the command again. The hook reads only the local `refs/remotes/origin` refs. |
| `has a template, and the hook found no body file`, or `The body does not follow the repository template` | Agent | Read the template, write the body to a new file with the Write tool, keep the headings of one template, fill each one, and pass the file as `--body-file <path>`. Write `none` under a section that does not apply. |
| `This branch skips or disables a test` | Agent, then engineer | The agent fixes the code until the test passes, and commits. When the test itself is wrong, the engineer decides. |
| `blocked this stop one time` | Agent | Finish every step the agent can do in the turn, and commit the planned files. When a step belongs to a person, or a file stays uncommitted on purpose, name it in one line and stop. |
| `This is the first fix commit on the branch` | Engineer | Decline the prompt when a test can reproduce the problem. The agent then commits the failing test first. Approve it for a fix that no test can reproduce, such as a CI fix. |
| `is empty, so nothing shows that a verifier ran this code` | Engineer | Decline the prompt when the change has something to run. The agent then runs the verifier and commits its evidence. |
| `holds no screenshot, so nothing shows that anyone tested the screen` | Engineer | Decline the prompt when the change alters what a person sees. The agent then tests the screen in a browser and commits the screenshots. |
| `gh pr merge`, `gh pr review --approve`, or `The gh api call approves` | Code owner | The code owner approves the prompt, or merges or approves the pull request on GitHub. |
| `The command runs git or gh with a subcommand or a folder from a variable`, `defines a git alias`, `the plan check did not read`, or `brings commits` | Agent | Run the command that the `Fix:` line names. No person approves it. |
| `removes the test commit of this fix from the branch` | Agent, then engineer | The agent keeps the test commit and adds a new commit on top. When the test itself is wrong, the agent corrects it in that new commit, and the engineer approves the prompt. |
| `The hook could not` or `The hook received input` | Engineer | Run the command again one time. When the message repeats, show it to the code owner, and run `/sdlc:install` in `check` mode. |
| A credential in the content, such as `holds a credential` | Engineer | Remove the value. Read it from the secret store or an environment variable that the engineer sets in a shell. Never commit a secret. |
| `Order of work has no numbered step`, or `Skills applied` | Agent, with the engineer | The agent fills in the section from the chat, then writes the file again. |
| `is named as a runbook, and bands.yaml does not list it under approved_runbooks` or `listed in uncommitted bands.yaml` | Agent, then service owner | The agent adds the runbook under `approved_runbooks` in `bands.yaml` and commits it with `chore(bands): approve <name>`. The service owner approves the prompt. |

## When a message repeats

Run `/sdlc:install` in `check` mode.
The command names each missing duty and its owner.
Show the repeated message to the code owner.
Do not change a hook, a settings file, or a `.git` file to clear the block.
Do not use `--no-verify`, `git commit -n`, or an environment variable to bypass a hook in an sdlc repository.
`SDLC_HOOK_SCOPE=repo` limits the global workflow hooks to repositories that use sdlc, and managed settings can lock that variable to `all`.
