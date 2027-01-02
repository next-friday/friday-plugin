# Install the sdlc plugin

This page covers the install, the first session, and the setup of a repository.
The plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook), and [README.md](../README.md) lists its fifteen commands.
The install writes the plugin into the editor. The target repository stays unchanged until a command runs there.
The plugin does not finish the setup of your organization.
Before you rely on the hooks, read [organization.md](organization.md). That page lists what your organization must finish and who owns each item.

Next Friday publishes the plugin.
This release is version 2.7.2.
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

## Use the plugin in a cloud session

A [Claude Code cloud session](https://code.claude.com/docs/en/claude-code-on-the-web) runs on a machine of Anthropic, and it does not read the plugins of your computer.
It also [does not add the marketplaces that `.claude/settings.json` lists](https://code.claude.com/docs/en/cloud-environments#what-carries-over-from-your-setup), so a repository cannot turn the plugin on there.
Each person adds the plugin to their claude.ai account one time:

1. Open [claude.ai/customize/plugins](https://claude.ai/customize/plugins).
2. Select **Add**, then **Add marketplace**, and enter `next-friday/friday-plugin`.
3. Select `sdlc`, then **Add**.
4. Start a new cloud session at [claude.ai/code](https://claude.ai/code) or in the Code tab of the Claude mobile app. [Select the repository](https://code.claude.com/docs/en/web-quickstart#start-a-task) below the input box before you send the first message.
5. Run `/sdlc:help`.

On a Team or Enterprise plan, an Owner decides whether members can add a marketplace. The Owner can also add the plugin for every member.

The account copy differs from the copy that a repository turns on:

- It follows the latest release. The `ref` in `.claude/settings.json` does not pin it.
- It also loads in your terminal sessions as `sdlc@synced`, in every repository. A copy that the repository turns on wins over it. To keep it out of your terminal, add `"enabledPlugins": { "sdlc@synced": false }` to `~/.claude/settings.json`.

The cloud changes these parts of the plugin:

| Part | In a cloud session |
| --- | --- |
| The commands and the hooks | They run. The machine has `jq`, `bash`, `git`, `gh`, and Node.js. The session note names a missing tool. |
| `gh pr`, `gh issue`, and GraphQL | [The cloud blocks them](https://code.claude.com/docs/en/cloud-environments#github-proxy), also with your own token. The agent uses the REST API and the built-in GitHub tools, as [references/cloud.md](../references/cloud.md) says. |
| The watch of the pull request checks | The agent waits for the checks in the same turn, because the machine pauses when it is idle. |
| Review threads | The agent resolves a thread with a built-in GitHub tool. When the session has no such tool, it gives you the link of the thread. |
| `grant ticket` and `grant release` | You do not need them. The hook asks you in the chat. To skip the question, add `CHANGE_TICKET` or `RELEASE_APPROVAL` to the [environment variables](https://code.claude.com/docs/en/cloud-environments#set-environment-variables) of the cloud environment, and start a new session. Remove the variable after the work. |
| A file that only a person changes, such as `.claude/settings.json` or `.claude/protected-paths` | Edit the file on the GitHub website, on the branch of the pull request. |
| [The band](hooks.md#the-band) | It does not show in every session. Run `/sdlc:help`. |
| A session with more than one repository, and a thread in a Claude project | The hooks and the permission rules in `.claude/settings.json` of the repository do not apply. The hooks of the plugin still run. |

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

A plugin update on a computer does not change the files that `/sdlc:install` wrote in a repository.
The `update` command moves those files to the latest release.
An agent cannot change `.claude/settings.json`, so a person does that part.

### With a computer

1. Commit or undo your changes in the repository.
2. At the root of the repository, run the command:

   ```sh
   npx github:next-friday/friday-plugin update
   ```

3. Review the changes with `git status` and `git diff`.
4. Run the `git` line that the command prints. It creates a branch and commits the files. The commit hook blocks an agent that commits `.claude/settings.json` with no accepted plan.
5. Push the branch and open a pull request for the code owner. An agent can do this step.
6. After the merge, run `claude plugin update sdlc@friday-plugins` on each computer that has the plugin. Then restart Claude Code.

### Without a computer

1. In a cloud session on the repository, ask the agent to update the plugin. It runs the same command, pushes a branch, and opens a pull request.
2. The command prints the old and the new `ref`. Open `.claude/settings.json` on that branch on the GitHub website, change the `ref`, and commit it to the same branch.
3. The code owner merges the pull request. The plugin of a cloud session follows the latest release, so nothing else needs an update.

### What the command changes

The command changes only these files:

- `.claude/rules/sdlc/`: every core rule of the plugin, and each optional rule that the repository already has.
- `CLAUDE.md`, or `AGENTS.md` when `CLAUDE.md` is missing: the block between the `sdlc-plugin:start` and `sdlc-plugin:end` markers. The command adds the block when the file has none.
- `.claude/settings.json`: the `ref` of the `friday-plugins` marketplace, when it names a release such as `v2.0.0`.

The result differs in these cases:

- When one of these files has uncommitted changes, the command keeps that file and prints its name. The `ref` stays at the old release. Commit or undo the changes, then run the command again.
- When an agent runs the command, the `ref` stays at the old release. Run the same command in your own terminal to change it, or edit the file on the GitHub website.
- When you committed a change to a plugin rule, the command replaces that change. Write the rules of your repository in another file under `.claude/rules/`.

## Duties and blocked actions

Each duty before the first session, and each duty during a change, has one owner.
[skills/install/references/customer.md](../skills/install/references/customer.md) lists each duty with its owner, and it lists the block messages with the person who clears each one.
When a hook blocks you, read the `Fix:` line of the message, then find the message in that file.
The `Retry:` line says who acts next. When it gives the step to the agent, the agent makes the fix. Otherwise the person that the line names clears the block, and the agent waits.

## Protect paths

The code owner lists protected paths in `.claude/protected-paths` in the target repository.
Each line is one glob, such as `src/gen/*`.
The hook asks the person in the chat before an edit or a commit of such a path.
A line that ends in `ticket`, such as `migrations/* ticket`, passes with no question when `CHANGE_TICKET` holds a ticket id. Without one, the hook asks, and the person allows it only when the change manager issued a ticket.
The default id is two or more letters, optional letters and digits, an optional dash, and digits, as in `CHG-1042`.
A last word on the line, such as `migrations/* ticket CHG-[0-9]{4}`, replaces the default with a pattern that the id must match in full.
To skip the question for a longer piece of work, the engineer runs `npx github:next-friday/friday-plugin grant ticket <id>`, or sets `CHANGE_TICKET` in the shell that starts the editor or in the cloud environment.
The hook checks the format and does not check that the ticket exists.
`/sdlc:install` asks whether the organization has a change system, such as Jira or ServiceNow, that issues ticket ids.
When it does, `/sdlc:install` prints a `ticket` line for each migration or infra folder.
When it does not, `/sdlc:install` prints no line for those folders, and pull request review and code owner approval cover them.

## Authorize a production deploy

The hook asks in the chat before the deploy, and it names the commit.
The release manager, or the incident commander during an incident, answers that prompt.
To skip the question, that person runs `npx github:next-friday/friday-plugin grant release <commit being released>`, or sets `RELEASE_APPROVAL=<commit>` in the shell that starts Claude Code or in the cloud environment.
A grant is short-lived, and Claude Code needs no restart.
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
Those tools load the sdlc plugin only when that person added it to the claude.ai account, and a chat skips its hooks.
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
