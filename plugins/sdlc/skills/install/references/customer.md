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
| Approve `sdlc.yml` and `.claude/rules/sdlc/` in the pull request that `/sdlc:install` opens. The rules files tell every agent session in the repo how to act. | Code owner | Pull request | The pull request merges, and the rules files are on the default branch. |
| Approve the `.github/PULL_REQUEST_TEMPLATE.md` that `/sdlc:install setup` adds to its pull request. Every pull request by an agent or an engineer uses it. | Code owner | Target repository | The file exists, and each pull request body has its headings in that order. |
| Apply the content that `/sdlc:install` prints for `.claude/settings.json`. | Code owner or repo admin | Target repository | The file holds the repo linter and check hooks. |
| Apply the content that `/sdlc:install` prints for `.claude/protected-paths`. | Code owner | Target repository | The file lists each protected path. |
| Deploy the managed-settings JSON that `/sdlc:install` prints, with your organization's `friday-plugins` `<owner>/<repo>`, when the organization uses managed settings. | Platform or IT admin | MDM or admin console | `enabledPlugins` for `sdlc@friday-plugins` is active on developer machines, `allowManagedHooksOnly` is `false` unless repo hooks are also shipped in managed settings, `useAutoModeDuringPlan` is `false`, and `requiredMinimumVersion` is `2.1.328` or later. |
| Create a production environment with required reviewers, and point the deploy workflow at it. | Repo admin and release manager | GitHub, Settings, Environments | `/sdlc:install` reports the environment as present. |
| Create `CLAUDE.md` or `AGENTS.md` with the build, test, and rollback commands. | Code owner | Target repository root | `/sdlc:project-guide` reports the file as present. |
| Approve the `REVIEW.md` that `/sdlc:install setup` adds to its pull request, and the `bands.yaml` thresholds when the service uses bands. | Tech lead and service owner | Target repository root | Each file exists. |
| Keep a staging environment, and rehearse the rollback there before each production release. | Release manager | Release runbook | The runbook records the rollback command, its timestamp, and its output from staging before the production release. |

## Duties during each change

| Duty | Owner | Where |
| --- | --- | --- |
| Merge the pull request of `intent.md` to accept it, or close the pull request to reject it. | Product owner | GitHub pull request |
| Merge the pull request of `spec.md` to accept it, or close the pull request to reject it. | Product owner | GitHub pull request |
| Write `Accepted by: <name> on <date>.` in `plan.md`, and commit it with `docs(plan): accept plan` (or run `npx github:next-friday/friday-plugin accept plan`). | Engineer | Own terminal |
| Issue a ticket id for each protected path that has the `ticket` word. A repository without a change system has no such line. | Change manager | The change system |
| Export `CHANGE_TICKET=<ticket id>` in a shell and restart the editor, or run `npx github:next-friday/friday-plugin grant ticket <id>` for a short-lived branch-scoped grant. | Engineer | Own terminal |
| Approve and merge each pull request. | Code owner | GitHub |
| Export `RELEASE_APPROVAL=<exact SHA in the release summary from /sdlc:release>` in a shell and restart the editor, or run `npx github:next-friday/friday-plugin grant release <sha>` for a short-lived SHA-scoped grant. | Release manager or incident commander | Own terminal |
| Deploy to production through the environment and its reviewers. | Release manager | GitHub Actions or the platform |

## Actions the agent stops for

The hooks block these actions in an agent session.
The person in the message does the action in their own terminal.
The hooks do not check a command that you run in your own terminal.
Branch protection and the CI checks are the gate for those commands.

- Rebase, cherry-pick, revert, or `git am` on an sdlc branch.
- Force-push, or push a refspec that deletes a remote branch.
- Merge a branch other than the base branch on an sdlc branch.
- Approve a pull request, or merge a pull request.
- Write a line that accepts a plan or an intent.
- Change `.claude/settings.json`, `.claude/protected-paths`, or a hook.

## When a hook blocks you

A block message starts with `The sdlc plugin hook blocked this command` or `The sdlc plugin hook blocked the MCP tool call`, or names the file that it stopped.
The message ends with a `Fix:` line and a `Retry:` line.
Read the `Fix:` line first.
Do the step in the table. Then run the command again.

| What the message says | Who clears it | What to do |
| --- | --- | --- |
| `jq is not installed` | Engineer | Install `jq`, for example with `brew install jq`. Start the editor again from a shell where `jq` is on the PATH. |
| `HEAD is detached`, or `Files under intent/<slug>/ live on the branch` | Engineer | Run `git switch <slug>`, or `git switch -c <slug>` when the branch does not exist. Keep the folder and the branch name the same. |
| `has no intent/<branch> folder`, or `has no accepted plan` | Engineer, with the product owner | Run `/sdlc:intent` on the branch, then wait for the acceptance. Code waits until `plan.md` names an accepted plan. |
| `is not on the default branch` | Product owner | Merge the pull request of the named file. The agent then runs `git fetch origin` and starts the next file on a branch from the default branch. |
| `These paths are not under Files that change` | Engineer | Agree in the chat. Ask the agent to add the path under Files that change in `plan.md`, and to stage `plan.md` in the same commit. The agent does that edit only after the engineer agrees. |
| `changes or removes the Check command` | Repository owner | Unstage the file. Change the `- Check:` line and commit it in your own terminal. |
| `bands.yaml is not committed` | Service owner | Commit `bands.yaml` with `chore(bands): add bands`, then run the runbook again. |
| `adds an acceptance line`, or `writes an acceptance line` | The person in the message | Remove the acceptance line from the agent's change. The named person writes the line in their own terminal and commits it. |
| `matches the line ... ticket ... CHANGE_TICKET is not set` | Change manager, then engineer | The change manager issues a ticket id. The engineer exports `CHANGE_TICKET=<ticket id>` and restarts the editor, or runs `npx github:next-friday/friday-plugin grant ticket <id>`. |
| `CHANGE_TICKET does not match the pattern` | Change manager | Use the ticket id that the change system issued. The pattern is on the line in `.claude/protected-paths`. |
| `matches the line ... in .claude/protected-paths` without the ticket word | Code owner | The path stays protected. The agent changes the source it is generated from, or the code owner changes the protected path list. |
| `RELEASE_APPROVAL is not set`, or `RELEASE_APPROVAL is ... which does not name the commit` | Release manager or incident commander | Take the exact SHA from `/sdlc:release`, export `RELEASE_APPROVAL=<exact SHA>` and restart the editor, or run `npx github:next-friday/friday-plugin grant release <sha>`. One approval covers one commit. |
| `is a committed test`, or `These paths are committed tests` | Engineer | Fix the code, not the test. When the test itself is wrong, add it under `## Files that change` in `plan.md`, bump the `Accepted by:` timestamp, and commit only `plan.md` with `git commit -m "docs(plan): accept plan" -- intent/<slug>/plan.md` (or `npx github:next-friday/friday-plugin accept plan`). |
| `The commit has no -m message` | Engineer or agent | Add `-m "<type>(<scope>): <subject>"` to the commit. |
| `The header does not have the form`, `The type is not one of`, `The subject`, or `The scope` | Engineer or agent | Rewrite the header as `type(scope): subject`. Use a type from the list in `docs/hooks.md`. Keep the subject lower case, short, and without a full stop. |
| `The push targets the default branch`, or `The refspec ... force-pushes` | Engineer | Push a branch with `git push -u origin <slug>`, then open a pull request. The code owner merges it. |
| `The Check command` and `has not passed on the commit you are sending` | Agent, with the engineer | The agent commits the work, then runs `bash "<plugin>/hooks/scripts/process/verify.sh" && git push <arguments>`. When the check also fails without the change, the agent stops and tells the engineer. The engineer fixes it first or pushes from their own terminal. |
| `The command changes commits and sends them in one call` | Agent | Run the git commands first. Then run the push or the pull request command on its own. |
| `The hook cannot read the default branch of origin` | Agent | Run `git fetch origin`, then run the command again. |
| `has a template, and the hook found no body file`, or `The body does not follow the repository template` | Agent | Read the template, write the body to a new file with the Write tool, keep the headings of one template, fill each one, and pass the file as `--body-file <path>`. Write `none` under a section that does not apply. |
| `This branch adds a suppression or skips a test` | Agent, then engineer | The agent fixes the code that the tool reports, keeps every test running, and commits. When the suppression is right, the engineer pushes with `git push -u origin <branch>` in their own terminal. |
| `breaks its format` | Agent | Fix the committed intent, spec, plan, or incident file as the `Fix:` line says, and commit it. |
| `commits on GitHub, so the commit hooks and the Check command never run` | Agent | Commit in the local repository, run `bash "<plugin>/hooks/scripts/process/verify.sh"`, and use `git push`. |
| `blocked this stop one time` | Agent | Finish every step the agent can do in the turn, and commit the planned files. When a step belongs to a person, or a file stays uncommitted on purpose, name it in one line and stop. |
| `gh pr merge`, `gh pr review --approve`, or `The gh api call approves` | Code owner | The code owner merges or approves the pull request on GitHub. |
| `The command runs git or gh with a subcommand from a variable`, `pipes text into a shell`, or `defines a git alias` | Engineer | Run the command yourself as its own command, with the git subcommand written out. |
| `It adds a code comment` | Agent | Remove the comment. Keep it only when ESLint requires it, as `docs/hooks.md` lists. |
| `The hook could not` or `The hook received input` | Engineer | Run the command again one time. When the message repeats, show it to the code owner, and run `/sdlc:install` in `check` mode. |
| A credential in the content, such as `holds a credential` | Engineer | Remove the value. Read it from the secret store or an environment variable that the engineer sets in a shell. Never commit a secret. |
| `Order of work has no numbered step`, `Proof has no`, or `Skills applied` | Agent, with the engineer | The agent fills in the section from the chat, then writes the file again. |
| `is named as a runbook, and bands.yaml does not list it under approved_runbooks` or `listed in uncommitted bands.yaml` | Service owner | The service owner adds the vetted runbook name under `approved_runbooks` in `bands.yaml` and commits `bands.yaml` to `HEAD` (`chore(bands): approve <name>`), or runs the command directly. |

## When a message repeats

Run `/sdlc:install` in `check` mode.
The command names each missing duty and its owner.
Show the repeated message to the code owner.
Do not change a hook, a settings file, or a `.git` file to clear the block.
Do not use `--no-verify`, `git commit -n`, or an environment variable to bypass a hook in an sdlc repository.
`SDLC_HOOK_SCOPE=repo` limits the global workflow hooks to repositories that use sdlc, and managed settings can lock that variable to `all`.
