# Set up a repo for sdlc

**The agent checks the repo. It writes `sdlc.yml` through a pull request. In `setup` mode it writes each missing repository file into that pull request, and the owners approve it.** The engineer declares the mode in the request. Undeclared means `check`.

## Modes

- `check`: read only. The agent reports each inventory item and its owner. The agent creates no branch and writes no file. Use it for "check", "what is missing", and when the engineer names no mode.
- `setup`: `check`, then writes `sdlc.yml` through a pull request after the engineer says go. Use it for "set up", "setup", "write sdlc.yml", and "onboard".

The agent states the mode in its first reply.

## Steps

1. **Preflight, read only.** Run `git status --short`, `git rev-parse --abbrev-ref HEAD`, and `gh auth status`. Run `gh repo view --json defaultBranchRef --jq .defaultBranchRef.name` for the default branch.
   Stop in `setup` mode when the working tree holds uncommitted changes, because the setup commits hold `sdlc.yml`, `.claude/rules/sdlc/`, `CLAUDE.md` or `AGENTS.md`, `.github/CODEOWNERS`, `.github/PULL_REQUEST_TEMPLATE.md`, `REVIEW.md`, and `bands.yaml`. Stop when `gh auth status` fails.
   Done when the preflight passes, or the agent has stopped and named the reason.

2. **Inventory, read only.** Check each row of the table below. Use `gh api` GET calls for GitHub settings, and send no other method.
   Read the branch rules with `gh api repos/{owner}/{repo}/rules/branches/<default>`. Read each environment with `gh api repos/{owner}/{repo}/environments/<name>`, and URL-encode the name, for example `app%20%2F%20prod`.
   A 404 or 403 answer is `unknown`, not `missing`. The engineer confirms the value in the chat.
   Done when each row has a status.

   | Item | Present when | Owner | Command | Agent does |
   | --- | --- | --- | --- | --- |
   | `CLAUDE.md` or `AGENTS.md` | either file exists at the root | code owner | `/sdlc:project-guide` | routes |
   | the plugin block in `CLAUDE.md` or `AGENTS.md` | the block between the `sdlc-plugin:start` and `sdlc-plugin:end` markers matches `references/guide-block.md` in this skill folder, with the `version` from `.claude-plugin/plugin.json` of the plugin | code owner approves | `/sdlc:install` | names a missing or outdated block, and writes it in `setup` |
   | `REVIEW.md` | the file exists at the root | tech lead | none | writes it into the setup pull request |
   | `bands.yaml` | the file exists at the root | service owner | none | writes it into the setup pull request |
   | `.github/CODEOWNERS` | the file exists and covers `intent/`, `incidents/`, `.claude/`, `sdlc.yml`, `bands.yaml`, `REVIEW.md`, `CLAUDE.md`, `AGENTS.md`, and `.github/workflows/` | code owner | none | writes it into the setup pull request |
   | `.claude/settings.json` | the file exists, and when `sandbox.enabled` is true, `sandbox.network.allowedDomains` lists `github.com` and `api.github.com`, `sandbox.excludedCommands` lists `gh *`, `git fetch *`, `git pull *`, `git switch *`, and `git merge *`, and `sandbox.filesystem.denyWrite` does not list `.git/sdlc-verified`, and `permissions.ask` lists each command from step 3 that costs money | code owner or repo admin | `docs/install.md` | prints the content |
   | `.claude/protected-paths` | the file exists | code owner | none | prints the content |
   | `.claude/agents/verifier.md` | the file exists, or the plugin's `sdlc:verifier` covers the repo | engineer steering the change | `/sdlc:steer` | reports covered or routes |
   | `.claude/skills/<name>/SKILL.md` | at least one exists | policy owner | `/sdlc:policy` | routes |
   | `.github/workflows/agent-evals.yml` | the file exists | team that owns the configuration | `/sdlc:evals` | routes |
   | `.github/workflows/pr-review-action.yml` or `review-check-tally.yml` | automated pull request review workflow exists (optional) | tech lead | `examples/workflows/` | reports status |
   | `.claude/rules/sdlc/` | each file in `references/rules/` of this skill folder exists there, and each file there with the name of a plugin rule in `references/rules/` or `examples/rules/` matches that plugin file | code owner approves | `/sdlc:install` | names each missing or outdated file, and writes them in `setup` |
   | `.github/PULL_REQUEST_TEMPLATE.md` | the file exists | code owner | none | writes it into the setup pull request |
   | `intent/` | the folder exists | product owner | `/sdlc:intent` | routes |
   | `sdlc.yml` | the file exists and names both environments | code owner approves | this command | writes in `setup` |
   | default branch rules | the `pull_request` rule requires one approval and a code owner review | repo admin | the admin changes them in GitHub | reads and reports |
   | prod environment | the environment has `required_reviewers` | repo admin | the admin changes it in GitHub | reads and reports |

3. **Find the deploy path and repo values.** Read the jobs under `.github/workflows/` for a deploy, a `workflow_dispatch` trigger, or a deploy command. Run `gh run list --workflow <file> --limit 5` for each deploy workflow. Scan the repo for generated, migration, and infra folders, such as `src/gen/`, `migrations/`, `infra/`, and `terraform/`.
   Ask the engineer, one question at a time, for the method of dev and of prod: `manual`, `ci`, or `platform`. Ask for the gate of each environment. When `.github/CODEOWNERS` is missing or incomplete, ask for the code owner GitHub handle, such as `@org/team` or `@user`. Ask once whether one person holds every role, as one single-choice question with the labels `one person` and `separate people`. For `one person`, write that code owner handle in every role under `roles:`. Quote each handle, such as `'@ada'`, because YAML does not start a plain value with `@`. For `separate people`, ask for the handle of each role in `${CLAUDE_PLUGIN_ROOT}/references/roles.md`, one question at a time. Ask for the GitHub `<owner>/<repo>` that hosts `friday-plugins` when the organization deploys managed settings, or skip when it does not. Read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` before you ask. When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time and wait for the answer.
   When the scan finds a migration or infra folder, ask whether the organization has a change system, such as Jira or ServiceNow, that issues ticket ids for changes, as one single-choice question with the labels `yes` and `no`. Skip the question when the scan finds no migration or infra folder.
   Search the scripts of the repo, such as `package.json` and `Makefile`, and the commands in `CLAUDE.md` or `AGENTS.md`, for a command that calls an API with a key that costs money, such as a live AI test suite. When the search finds one, list each command and ask which ones cost money, as one single-choice question with the labels `all` and `none`. The engineer types some of the commands in Other. Skip the question when the search finds none.
   Ask which optional rules from `examples/rules/` in the plugin root the repo adds, as one single-choice question with the labels `none` and `all`, as `${CLAUDE_PLUGIN_ROOT}/references/ask.md` says. List each file with its first heading in the question, or with the first heading after its YAML frontmatter when the file starts with `---`. The engineer types the chosen file names in Other to pick some.
   In `check` mode, the agent names the deploy path as unknown and skips the questions.
   Done when each environment has one method and one gate, or the path is named unknown, each role has a handle, the engineer has answered the change system question or the scan found no migration or infra folder, the engineer has answered the paid command question or the search found no such command, and the engineer has picked the optional rules or none.

4. **Show the plan and wait for go.** Only in `setup` mode. Show the engineer the list below in the chat, then ask for go or stop with one question.
   - Create the branch `sdlc-install` from the default branch.
   - Write `sdlc.yml` in the shape below.
   - Write each file in `references/rules/` in this skill folder to `.claude/rules/sdlc/` under the same name, when that file is missing.
   - Write each rule the engineer picked from `examples/rules/` to `.claude/rules/sdlc/` under the same name, when that file is missing.
   - Replace each file in `.claude/rules/sdlc/` whose name matches a plugin rule in `references/rules/` or `examples/rules/` and whose text differs from it. Name each replaced file in the plan, because a newer plugin version changed its text.
   - Write the block from `references/guide-block.md` in this skill folder at the end of `CLAUDE.md`, or of `AGENTS.md` when `CLAUDE.md` is missing. Put the `version` from `.claude-plugin/plugin.json` of the plugin in place of `<version>`. When the file already has the block, replace only the text from the start marker to the end marker. When neither file exists, skip the block and name `/sdlc:project-guide` in the report.
   - Commit `sdlc.yml`, `.claude/rules/sdlc/`, and the file that holds the block with the header `chore(sdlc): declare deploy path`.
   - Commit each missing `.github/CODEOWNERS`, `.github/PULL_REQUEST_TEMPLATE.md`, `REVIEW.md`, and `bands.yaml` to the same branch, as step 6 says.
   - Push the branch and open a pull request, as step 7 says.
   Stop unless the engineer says go.
   Done when the engineer says go.

   ```yaml
   deploy:
     dev:
       method: manual        # manual | ci | platform
       command: <command>    # manual only: the command the engineer runs
       workflow: <file>      # ci only: the file under .github/workflows
       gate: <who or what approves this deploy>    # informational only; the plugin does not enforce it
     prod:
       method: ci            # manual | ci | platform
       workflow: .github/workflows/promote.yml
       gate: <GitHub environment and its required reviewers>    # informational only; the plugin does not enforce it
   roles:
     product_owner: '<handle>'
     engineer: '<handle>'
     tech_lead: '<handle>'
     policy_owner: '<handle>'
     service_owner: '<handle>'
     release_manager: '<handle>'
   ```

   The `gate:` lines are informational only. GitHub enforces the prod environment's required reviewers. The plugin enforces `RELEASE_APPROVAL` and asks before an agent production deploy command.

5. **Write `sdlc.yml`.** Only in `setup` mode.
   Write the file in the shape above. A manual method names its command. A ci method names its workflow file. A platform method names the platform in its gate.
   Commit `sdlc.yml` and each file that step 4 writes for the rules and the plugin block, with the header `chore(sdlc): declare deploy path`. Push nothing yet.
   Done when the branch `sdlc-install` holds `sdlc.yml`, every rules file, and the plugin block. When the repository has no `CLAUDE.md` and no `AGENTS.md`, the step is done without the block.

6. **Route, print, and report the rest.** Each missing row of the inventory gets one action. Fill every printed block with the repo's real paths and handles, so the owner never edits an example file by hand.
   - For a routed row, the agent names the owner and the command from the table, and it writes nothing for that row.
   - In `setup` mode, the agent commits `.github/CODEOWNERS`, `.github/PULL_REQUEST_TEMPLATE.md`, `REVIEW.md`, and `bands.yaml` to the `sdlc-install` branch with the header `chore(sdlc): declare deploy path`. The pull request body that step 7 opens names the owner who approves each file, and names each `bands.yaml` threshold as a decision for the service owner. In `check` mode, the agent writes nothing and names `/sdlc:install setup`.
   - For `.claude/settings.json` and `.claude/protected-paths`, the agent prints ready-to-apply content in a code block in the chat. For `.claude/settings.json`, read `examples/settings/repo-settings.json` from the plugin root and fill `<lint-command>` and `<check-command>` from `CLAUDE.md` or `AGENTS.md` when present, so the repository gets `PostToolUse` linting and a `Stop` check hook. For each paid command from step 3, add `Bash(<command>)` and `Bash(<command> *)` to `permissions.ask`, so Claude Code asks the person before each run, also in auto mode. When the file exists, print only the lines that it lacks. For `.claude/protected-paths`, list each generated folder from step 3 as `<folder>/*`. When the engineer answers `yes` to the change system question, also list each migration or infra folder as `<folder>/* ticket`. When the engineer answers `no`, list no line for a migration or infra folder, because the hook checks only the format of a ticket id and no change system issues one. Pull request review and code owner approval cover those folders. When the engineer has not answered, as in `check` mode, list no line for those folders and name the change system question as open. Use the real folder paths. The plugin hook blocks an agent write to those files because a change there can disable the hooks. The code owner applies the content.
   - For `.github/CODEOWNERS`, when missing or incomplete, the agent writes the lines with the code owner handle from step 3. Cover `intent/`, `incidents/`, `.claude/`, `sdlc.yml`, `bands.yaml`, `REVIEW.md`, `CLAUDE.md`, `AGENTS.md`, and `.github/workflows/`.
   - For `.github/PULL_REQUEST_TEMPLATE.md`, when missing, the agent writes it from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md` with its headings in order.
   - For `REVIEW.md`, when missing, the agent reads `hooks/templates/review.md` from the plugin root, fills `## Do not report` with the generated folders from step 3, and fills `## Always check` with the migration, infra, and high-risk folders from step 3. It writes the file for the tech lead to approve.
   - For `bands.yaml`, when missing, the agent reads `hooks/templates/bands.md` from the plugin root and writes the file for the service owner to approve.
   - When the engineer names a marketplace `<owner>/<repo>` in step 3, the agent reads `examples/settings/managed-settings.json` from the plugin root. The agent asks the platform or IT admin for the real domains, the token rules, and the version floor before it prints the JSON. The agent fills those values and `your-org/friday-plugin` with `<owner>/<repo>`, and prints the JSON in a code block in the chat. The admin deploys it through MDM or the admin console. The agent writes no managed-settings file to the repository.
   - For the branch rules and the prod environment, the agent states the status. When a setting is missing, the agent prints the setting the admin must set, and it changes nothing.
   Done when every missing row has an action in the chat.

7. **Stop.** Read `references/customer.md` in this skill folder. Put its duties in the chat for each row the repo still lacks, with the owner of each duty. Put the blocker table from that file in the chat, so the engineer knows who clears each block.
   In `setup` mode, push the branch `sdlc-install` and open a pull request against the default branch. Follow `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md` for the push, the body file, and the body headings. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Proof, Risks, Known bugs, Review, and Next in order.
   Put the pull request URL in the chat, and name the code owner who approves `sdlc.yml`.
   Read `${CLAUDE_PLUGIN_ROOT}/references/pull-request-checks.md` and follow it. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch checks until green, reply to every review thread, and never merge or approve the pull request.
   Done when that file's last step is done, or the agent has stopped where it says to stop, and the reply below is in the chat.

## Never

- Never write `.claude/settings.json`, `.claude/protected-paths`, `.claude/settings.local.json`, or a file under `.git/`. The agent prints ready-to-apply content for these files in the chat, as step 6 says.
- Send only GET calls to the GitHub API. Never send a write method or change a branch rule, an environment, or a secret.
- Leave production deploys and merges to their owners. Never set `RELEASE_APPROVAL`, run a deploy command, or merge a pull request.
- Push only the `sdlc-install` branch for review. Never approve a pull request, and never push to the default branch.
- Skip `.env` files, key files, and secret values. Never open, print, or copy them.
- Keep every hook active and history append-only. Never force-push, use `--no-verify`, or bypass a hook. When a hook blocks a write, stop and report the hook's message.
- Stop on a blocked write. Never retry that write at another path.

## Reply

Write the reply in this order.

1. Mode, repository, default branch, and the commit SHA of `sdlc.yml` when the agent writes it.
2. The inventory table with the status of each row: present, missing, written, printed, reported, or unknown. Each row names its owner or command.
3. The pull request URL as `https://github.com/<owner>/<repo>/pull/<number>`, or `none`.
4. The code owner approves the pull request and applies each printed block. The repo admin sets each reported setting.
5. The duties that the engineer does before the first session, from `references/customer.md`, and the owner of each one.
6. The rule for a block: the `Retry:` line of the message says who acts next. The agent makes the fix when that line gives it the step. Otherwise the action waits for the person that the line names. Nobody edits a hook to clear a block.
