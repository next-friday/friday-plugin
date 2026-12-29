# Install the sdlc plugin

This page covers the install, the first session, and the setup of a repository.
The plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook), and [README.md](../README.md) lists its fifteen commands.
The install writes the plugin into the editor. The target repository stays unchanged until a command runs there.
The plugin does not finish the setup of your organization.
Before you rely on the hooks, read [organization.md](organization.md). That page lists what your organization must finish and who owns each item.

Next Friday publishes the plugin.
This release is version 2.1.0.
The license is MIT.

## Requirements

1. Install `jq`, `perl` (5.14 or newer), `bash`, `git`, and `gh`.
2. On native Windows, install Git for Windows. Without it, Claude Code runs hooks in PowerShell, and the hooks then block every shell command, MCP call, and file write.
3. If you use the `friday-sdlc` CLI (`npx github:next-friday/friday-plugin`) or `visual-diff.ts`, install Node.js 22.18 or newer. Of the hooks, only the spend gate needs Node.js.
4. Run `gh auth login`.
5. Start the editor from a shell where these tools are on `PATH`.

The `SessionStart` hook names each missing tool. A missing tool changes the hooks as follows:

- Without `jq`, the write hook runs only the secrets check. The command hooks still apply every check, because they read the command with `perl`.
- Without Perl 5.14 or newer, every hook allows the call without a check.

## Install in Claude Code

On Claude Code 2.1.328 or later, install in one step:

```text
/plugin install sdlc --marketplace next-friday/friday-plugin
```

On an earlier version, add the marketplace first:

```text
/plugin marketplace add next-friday/friday-plugin
/plugin install sdlc@friday-plugins
```

To install the plugin for one repository only, add `--scope project` to the install command.
`.claude-plugin/marketplace.json` at the root of this repository names the marketplace `friday-plugins`.

The workflow hooks run only in a repository with `sdlc.yml`, `intent/`, `incidents/`, or `.claude/protected-paths`.
Secret scanning and the `.git` and `.claude` write guards run in every repository.
To run the workflow hooks in every repository, export `SDLC_HOOK_SCOPE=all` in your shell or add `"env": { "SDLC_HOOK_SCOPE": "all" }` to `~/.claude/settings.json`.
An organization can lock that value in managed settings.

To load the plugin from a checkout for one session, run these commands from the repository root:

```sh
claude plugin validate ./plugins/sdlc
claude --plugin-dir ./plugins/sdlc
```

The first command checks the plugin manifest. The second one starts a session with the plugin.

## First session

Confirm that the editor lists the fifteen commands: `intent`, `spec`, `plan`, `build`, `project-guide`, `policy`, `steer`, `evals`, `review`, `release`, `triage`, `authorize`, `install`, `help`, `doubt`.
Then run `/sdlc:intent` in a scratch repository.

The agent asks what an analyst asks: the problem, what success looks like, who is affected, what stays out of scope, and which limits apply.
It asks only about a point that is still in doubt, one question at a time.
The agent writes `intent/<slug>/intent.md` on the branch `<slug>` with `Status: draft`, and it opens a pull request.
The product owner merges that pull request in GitHub to accept the intent, or closes it to reject the intent. That person needs no local git command.
When one person is both the originator and the product owner, [README.md](../README.md#one-person-several-roles) states the GitHub approval rule and the ruleset setting that person needs.

## Install skills only in other editors

The TypeScript CLI (`bin/friday-sdlc.ts`) writes the skills and starter files for an editor that supports the Agent Skills standard, such as Cursor, Windsurf, Codex, or GitHub Copilot:

```sh
npx github:next-friday/friday-plugin init --ide cursor --workflows
npx github:next-friday/friday-plugin doctor
```

From a checkout on macOS, Linux, or Windows PowerShell, run the CLI with `node`:

```sh
node bin/friday-sdlc.ts init --ide cursor --workflows --dir /path/to/your-app-repo
node bin/friday-sdlc.ts doctor --dir /path/to/your-app-repo
```

`doctor` fails while `.github/workflows/artifact-status.yml` or `.github/workflows/auto-accept-status.yml` exists.
Version 1.0.16 removed both, because they fail the intent and spec pull requests whose merge accepts them.
Delete them in a pull request. The hooks let that commit through on a branch with no intent.

The `--ide` value is `claude`, `cursor`, `windsurf`, `codex`, `copilot`, `all`, or a comma-separated list of those names.
The same CLI writes short-lived grants with `grant ticket` and `grant release`.

You can also install individual skills from `plugins/sdlc/skills/` with `npx skills`:

```sh
npx skills add next-friday/friday-plugin
npx skills add next-friday/friday-plugin --skill intent
```

Each skill includes inline fallbacks for asking questions, pull request headings, and pull request hygiene when `${CLAUDE_PLUGIN_ROOT}` is not set.
Installing skills alone loads the workflow instructions without any of the hooks.
Teams using other editors rely on GitHub branch protection, `CODEOWNERS`, and CI workflows in `examples/workflows/` to enforce the gates.

## Onboard a repository

The team adds these files to the target repository before its first change.
The plugin does not create them when it installs.
Each file has one owner, and that owner writes or approves it.
`/sdlc:install` checks which of these files the repository has, and it names the owner or the command for each missing file.
In `setup` mode it opens a pull request for the code owner.
That pull request holds `sdlc.yml` with the deploy path of each environment, and the rules in `.claude/rules/sdlc/` that every agent session follows. It also holds the optional rules from `examples/rules/` that the engineer picks.
The command replaces a rule file in `.claude/rules/sdlc/` whose text differs from the plugin's copy of the same name.
The command writes a short block in `CLAUDE.md` or `AGENTS.md` that names the plugin version and the rules folder.
The command writes each missing `.github/CODEOWNERS`, `.github/PULL_REQUEST_TEMPLATE.md`, `REVIEW.md`, and `bands.yaml` into that pull request, and the owners approve them.
The command prints the content of `.claude/settings.json` and `.claude/protected-paths` in the chat.
That content has a `permissions.ask` line for each command that costs money, such as a live AI test suite. Claude Code then asks the person before each run.
The line [does not match a command inside `sh -c` or another script](https://code.claude.com/docs/en/permissions), and `claude -p` denies the command, because nobody can answer. The [spend gate](hooks.md#the-spend-gate) also reads the script that a command names. Set a spend limit at the provider too.
The plugin hook blocks an agent write to those files.
The code owner applies that content.
The repo admin sets the branch rule and the prod environment reviewers in GitHub. The command reads them and never changes them.

- The code owner approves `CLAUDE.md` or `AGENTS.md` at the root. `/sdlc:project-guide` edits the file that exists, or asks the code owner which one to create.
- The tech lead owns `REVIEW.md` at the root. The write hook adds the template when the file lacks its shape.
- The service owner writes `bands.yaml` at the root. The hook blocks a file that names no metric.
- The team that owns the configuration change owns `.github/workflows/agent-evals.yml`. `/sdlc:evals` writes it.
- The code owner lists the protected paths in `.claude/protected-paths`, one glob per line.
- The engineer steering the change checks `.claude/agents/verifier.md` into git. `/sdlc:steer` writes it.
- The policy owner signs off `.claude/skills/<name>/SKILL.md`. `/sdlc:policy` writes it.
- The product owner accepts each intent under `intent/`. `/sdlc:intent` writes each `intent/<slug>/` folder, and an incident fix adds `incidents/<slug>.md`.

`CLAUDE.md` or `AGENTS.md` names the Build, Test, and Lint commands, each with an example of its healthy output. Check, Run, Deploy dev, and Rollback are optional.

The organization must finish these gates outside the plugin, because the plugin does not enforce them.
[organization.md](organization.md) lists each item with its owner and the place where it lives.
The gates are:

- Branch protection on the default branch, with code owner approval and no direct push by the agent.
- Managed settings, if the organization must stop engineers from turning off the plugin hooks.
- The team's own hooks in `.claude/settings.json`, when the team needs them.

## Update a repository

An update of the plugin on a computer does not change the files that `/sdlc:install` wrote in a repository.
To move a repository to the latest release, the engineer runs one command at its root, in their own terminal:

```sh
npx github:next-friday/friday-plugin update
```

The command changes these files together:

- `.claude/rules/sdlc/`: each rule of the plugin. The command adds a new core rule. It updates an optional rule only when the repository already has it.
- `CLAUDE.md`, or `AGENTS.md` when `CLAUDE.md` is missing: only the block between the `sdlc-plugin:start` and `sdlc-plugin:end` markers. The command adds the block when the file has none.
- `.claude/settings.json`: only the `ref` of the `friday-plugins` marketplace, when it names a release such as `v2.0.0`.

The command keeps a file with changes that you did not commit, and it prints the name of that file.
The `ref` then stays at the old release, so the repository does not name a new release while it holds old rules.
Commit or undo your changes, then run the command again.
The command replaces a change to a plugin rule that you committed. Write the rules of your repository in another file under `.claude/rules/`.

An agent can run the command, but the command then leaves `.claude/settings.json` as it is, because an agent does not edit that file.
The engineer runs the same command once more to change the `ref`.

The command creates no branch and no commit. Review the changes with `git diff`.
The command prints one `git` line that creates the branch and commits the files. The engineer runs that line in their own terminal, because the commit hook stops an agent that commits `.claude/settings.json` with no accepted plan.
An agent can then push the branch and open the pull request for the code owner.
After the merge, run `claude plugin update sdlc@friday-plugins` on each computer that already has the plugin, and restart Claude Code.

## Duties and blocked actions

Each duty before the first session, and each duty during a change, has one owner.
[skills/install/references/customer.md](../skills/install/references/customer.md) lists each duty with its owner, and it lists the block messages with the person who clears each one.
When a hook blocks you, read the `Fix:` line of the message, then find the message in that file.
The `Retry:` line says who acts next. When it gives the step to the agent, the agent makes the fix. Otherwise the person that the line names clears the block, and the agent waits.

## Protect paths

The code owner lists protected paths in `.claude/protected-paths` in the target repository.
Each line is one glob, such as `src/gen/*`.
A line that ends in `ticket`, such as `migrations/* ticket`, passes when `CHANGE_TICKET` holds a ticket id.
The default id is two or more letters, optional letters and digits, an optional dash, and digits, as in `CHG-1042`.
A last word on the line, such as `migrations/* ticket CHG-[0-9]{4}`, replaces the default with a pattern that the id must match in full.
The engineer runs `npx github:next-friday/friday-plugin grant ticket <id>` in their own terminal, or exports `CHANGE_TICKET` in the shell that starts the editor.
The hook checks the format and does not check that the ticket exists.
`/sdlc:install` asks whether the organization has a change system, such as Jira or ServiceNow, that issues ticket ids.
When it does, `/sdlc:install` prints a `ticket` line for each migration or infra folder.
When it does not, `/sdlc:install` prints no line for those folders, and pull request review and code owner approval cover them.

## Authorize a production deploy

The release manager, or the incident commander during an incident, runs `npx github:next-friday/friday-plugin grant release <commit being released>` in their own terminal.
The grant is short-lived, and Claude Code needs no restart.
Exporting `RELEASE_APPROVAL=<commit>` in the shell that starts Claude Code also works.
One approval covers one commit.
The incident channel and the monitoring tool belong to the organization.
[organization.md](organization.md#incident-channel-outside-the-plugin) lists them, their owners, and the evidence that each one holds.

## Use four commands only

A team can use four commands only: `/sdlc:intent`, `/sdlc:spec`, `/sdlc:plan`, and `/sdlc:build`.
The plan-first, commit, push, and test hooks still apply to those four commands.
The team skips the other commands, and the code owner reviews each pull request on GitHub.
Branch protection requires that approval, and the organization sets it up.
A CI job that writes a spec names its branch `<slug>`, because the hooks read the slug from the branch name.
The team's own deploy workflow deploys the change, and the plugin does not gate a run of that workflow by GitHub Actions.
The production hook gates an agent command that runs the prod command or workflow that `sdlc.yml` declares.
The pipeline that runs the agent is an organization control, not a plugin file.
[organization.md](organization.md#cicd-outside-the-plugin) lists the pipeline items, their owners, and the evidence that each one holds.

## Enable Auto mode for routine work

The platform engineer enables Claude Code Auto mode after the controls have a track record.
In Auto mode, a permission classifier reviews each tool call before it runs.
The classifier allows routine actions and blocks high-risk actions, and the safety checks still run.
Auto mode differs from `acceptEdits` and from bypass-permissions mode. `acceptEdits` approves file edits only, and bypass-permissions mode disables permission checks.
Auto mode is the default for routine work, not for every change.
Routine work has a tight `spec.md`, a narrow scope, and code the tests already cover.

The engineer prepares four controls before the team turns on Auto mode:

- `/sdlc:project-guide` writes the root `CLAUDE.md` or `AGENTS.md` with a Check command and healthy output.
- `/sdlc:policy` writes the policy skills that the task triggers.
- The platform engineer ships the plugin hooks through managed settings, so an engineer cannot switch them off.
- The engineer keeps a test suite that the agent runs with the command under `## Proof` in `plan.md`.

In Claude Code, the engineer starts the session in Auto mode.
The agent still stops at the human decision named by each command.
The plugin hooks still block a write or a command that skips a gate.
The code owner still approves the pull request on the protected branch.
The release manager still authorizes production.

[organization.md](organization.md#settings-and-access) names the owner of each control.
`examples/settings/managed-settings.json` shows the managed keys.

## Draft in claude.ai or Cowork

An originator or a product owner drafts and commits markdown in claude.ai or Cowork through a version-control connector.
Those tools do not load the sdlc plugin.
The fifteen commands require Claude Code.
When a person who decides has no editor, that person states the decision in chat.
An engineer then runs the command for that decision in Claude Code.

## Check the plugin files

From the `plugins/sdlc` directory, run:

```sh
sh evals/check.sh
```

The script checks the eval case folders and hook gates in this checkout.
A passing run prints the eval file count and the gates that blocked bad files.
