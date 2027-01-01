# Controls outside the plugin

The plugin enforces part of [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook) with hooks, and it only documents the rest.
Your organization adopts the items one play at a time, as the playbook says. Rows 3, 7, and 13 are optional for a small team or a low-risk repository.
The plugin installs none of them.
The plugin does not check that you finished them, except where a row says that `/sdlc:install` reads the item.
Read [README.md](../README.md) first for the commands.

## Finish these first

The customer duties and the block recovery steps are in [skills/install/references/customer.md](../skills/install/references/customer.md).
These thirteen items decide whether the plugin's gates hold.
Each row names the person who owns the item and the place where it lives.
Do the rows you adopt in this order.

| # | Item | Owner | Where it lives | If it is missing |
| --- | --- | --- | --- | --- |
| 1 | Branch protection on the default branch: require a pull request, one approval, a code owner review, and the checks in row 4. Block direct pushes and force pushes. Give the agent's account no bypass. GitHub does not count the approval of the pull request author, so a one-person team needs a second reviewer, or a ruleset with **Required approvals** set to 0. | Repo admin | GitHub, Settings, Branches or Rulesets. `/sdlc:install` reads it. | The push and merge hooks are the only gate, and a person or a script skips them. |
| 2 | `.github/CODEOWNERS` that covers `intent/`, `incidents/`, `.claude/`, `sdlc.yml`, `bands.yaml`, `REVIEW.md`, `CLAUDE.md`, `AGENTS.md`, and `.github/workflows/`. | Code owner | The target repository. | Row 1 has no code owner to ask, so nobody reviews a change to a gate. |
| 3 | Managed settings that ship the plugin hooks and stop engineers from switching them off. | Platform engineer | MDM or the Claude admin console for Claude Code. | An engineer turns the hooks off in their own settings. |
| 4 | CI required checks: the full test suite, a secret scan, and a commit header check with the rules in [hooks.md](hooks.md#the-commit-hook). | Platform engineer and tech lead | `.github/workflows/`, and the required checks list in the branch rule of row 1. | The hooks see only the agent's session. A person's commit, or a file that a script writes, reaches the pull request unchecked. |
| 5 | A production gate: a GitHub environment named for production with required reviewers, and the deploy workflow it protects. | Repo admin and release manager | GitHub, Settings, Environments. `.github/workflows/promote.yml`, or the workflow that `sdlc.yml` names. `/sdlc:install` reads the reviewers. | The production hook matches commands, so a deploy it cannot read passes. |
| 6 | The `RELEASE_APPROVAL` routine: who exports the commit, in which shell, and where the approval is recorded. | Release manager | The team's release runbook. | Nobody can authorize a deploy through the hook, or the team shares one value. |
| 7 | The `CHANGE_TICKET` routine: who issues a ticket id, and a CI step that checks that the ticket exists. | Change manager | The change system, such as ServiceNow or Jira, and `.github/workflows/`. | The hook checks the format of the id, so any well-formed id passes. |
| 8 | `.claude/protected-paths`, one glob per line, with `ticket` on the lines that need a ticket. A `ticket` line needs the change system of row 7. Without one, migration and infra folders get no line and stay with pull request review and code owner approval. | Code owner | The target repository. | No path is protected. |
| 9 | `CLAUDE.md` or `AGENTS.md` at the root, with the Build, Test, and Lint commands and an example of each healthy output. Check, Run, Deploy dev, and Rollback are optional. | Code owner | The target repository root. `/sdlc:project-guide` writes it. | `/sdlc:release` stops when the `Rollback:` line names no command, and it skips a development deploy that the guide does not name. |
| 10 | `sdlc.yml` that names the deploy path of dev and prod. | Code owner approves | The target repository root. `/sdlc:install` writes it in `setup` mode. | The production hook reads only the prod command and workflow that `sdlc.yml` declares. |
| 11 | `jq`, `perl` (5.14+), `bash`, and the GitHub CLI `gh`, signed in with `gh auth login`, on each engineer machine and CI runner (plus `node` 22.18+ when using `visual-diff.ts` or the `friday-sdlc` CLI), and Git for Windows on native Windows. | Platform engineer | The developer setup and the CI image. [install.md](install.md) lists what each missing tool changes. | Without `jq`, the write hook checks only secrets. Without `perl`, the hooks allow every call without a check. |
| 12 | A default branch that the hooks know: `main`, `master`, `trunk`, or the branch that `git config init.defaultBranch` or `refs/remotes/<remote>/HEAD` names on each engineer machine. | Platform engineer | The developer setup. `git remote set-head origin -a` sets the second one. | The push hook lets a push to a default branch with another name through. |
| 13 | Optional: a staging environment where the agent rehearses the rollback command when it changes. | Release manager | The team's release runbook and the staging environment. | Nobody tests the rollback command before production needs it. |

Run `/sdlc:install` in `check` mode to see which repo-level rows the target repository has.
The command reads the files and the GitHub settings, and it names the owner of each missing item.
It changes nothing in `check` mode.

## The limit that no hook closes

An agent can run a script that writes a file, and the write hooks do not see that write.
The commit hook still checks the file when the agent commits it.
Branch protection and code owner review check it again on the pull request.
Rows 1, 2, and 4 are what hold in that case.
[hooks.md](hooks.md) lists every other limit of the hooks.

## Then finish these

Do these after the first thirteen.
Each row names the owner and the place where the item lives.

| Item | Owner | Where it lives |
| --- | --- | --- |
| A CI job that starts the next command when an artifact merges, such as a job that drafts `spec.md` when an intent merges. | Platform engineer | `.github/workflows/`. The job names its branch `<slug>`. |
| The managed Code Review service or `claude-code-action`, and a check run that publishes the proof output and the review severity tally as machine-readable JSON output. | Platform engineer and tech lead | `.github/workflows/`, the branch rule of row 1, and the repository's GitHub app settings. [examples/workflows/pr-review-action.yml](../examples/workflows/pr-review-action.yml) runs `@claude review`, and [examples/workflows/review-check-tally.yml](../examples/workflows/review-check-tally.yml) publishes the tally. |
| The eval merge check, the pass-rate threshold, and an API key with a budget for eval runs. The workflow has no `paths:` filter, so the required check reports on every pull request. | Eval owner | `.github/workflows/agent-evals.yml`, the required checks list, and the CI secrets store. |
| The metrics store, the detection script with its tests, and the schedule that starts `/sdlc:triage`. | Service owner | The service or operations repository, and the scheduler such as cron or a CI schedule. [examples/scripts/maintain-detect.sh](../examples/scripts/maintain-detect.sh) shows a starting script. |
| `bands.yaml` with thresholds that the service owner chose. | Service owner | The target repository root. |
| A confidence gate between headless stages. | Platform engineer | The CI job that runs the stages. [examples/workflows/agent-ci-workflow.yml](../examples/workflows/agent-ci-workflow.yml) shows a deterministic plus adversarial confidence gate step. |
| Recurring codebase scans with Claude Security on a schedule per project (weekly for active services). The triager dismisses each finding with a reason. A bounded fix goes through the pull request review gate, a wider issue becomes `intent.md`, and `/sdlc:evals` adds a case for the vulnerability class when the fix ships. Static analysis and dependency scanning stay in CI. | Security lead | Claude Security projects and schedules, and the tracker that receives its export. `/sdlc:triage` takes a scan finding as input. |
| Claude Tag in the incident channel, and a monitoring MCP tool for `/sdlc:authorize`. | Incident commander | The chat workspace and the MCP server settings. [examples/settings/managed-mcp.json](../examples/settings/managed-mcp.json) shows the server allowlist. |
| OpenTelemetry export of sessions, hook decisions, findings, and triage decisions, and the drift rule on each process metric. | Platform engineer | The `OTEL_*` variables in managed settings, and the observability stack. [examples/settings/otel-managed-settings.json](../examples/settings/otel-managed-settings.json) shows the export settings. |
| The managed deny rules, the optional sandbox, and the per-environment permission tiers. | Platform engineer | Managed settings. |
| The list of human approval gates. | Engineering leadership with change management and compliance | The team's change policy. |

### CI/CD outside the plugin

The platform engineer owns the pipeline that runs the agent.
The plugin does not create that pipeline.
The gates in this file hold before the pipeline writes, because the pipeline runs faster than a person watches it.

| Item | Owner | Where it lives | Evidence that it holds |
| --- | --- | --- | --- |
| Read-only agent steps come first. The platform engineer runs `claude -p` to triage a failed build, summarize a flaky test, or draft a changelog. | Platform engineer | `.github/workflows/` | The pipeline log shows a triage result with no page to a person. |
| Write steps run behind the existing gates. Every write arrives as a pull request through branch protection. | Platform engineer | `.github/workflows/` and the branch rule | No workflow pushes to the default branch, and the check run publishes the proof output and the review severity tally as machine-readable JSON output that the branch rule can gate on. |
| A production gate holds for everyone. The repo admin names required reviewers on the production environment, and the deploy workflow uses that environment. | Repo admin and release manager | GitHub Settings, Environments, and `.github/workflows/` | `/sdlc:install` reports the environment with `required_reviewers`, and the deploy workflow names that environment. |
| Agent jobs run in a sandbox. Containers run under a network policy with short-lived scoped tokens and no production credentials by default. | Platform engineer | CI runner configuration and managed settings | A job fails when the sandbox cannot start, and the token expires after the run. |
| Deploy, status, and rollback are MCP tools. Each tool is scoped per environment, so an allowlist limits what the agent can do. | Platform engineer | MCP server settings | The agent calls a named tool and holds no deploy script with standing credentials. |
| Each non-interactive run has one identity. The pipeline log separates what the agent did from what the engineer who started it did. | Platform engineer | CI configuration and the OpenTelemetry export | Each run names the agent identity and the engineer who triggered it. |

[examples/workflows/agent-ci-workflow.yml](../examples/workflows/agent-ci-workflow.yml) starts a spec draft when an intent pull request merges.
The platform engineer sets the marketplace owner, the secrets, and the branch rule before use.
The runner installs `jq`, `perl`, Claude Code, and the sdlc plugin.
The agent runs `/sdlc:spec` and commits only `spec.md`. The workflow pushes the branch `<slug>`. The workflow opens a draft pull request for the product owner. The confidence gate comments on that pull request when it escalates.

### Incident channel outside the plugin

The incident commander owns the channel where `/sdlc:authorize` waits for a go.
The plugin does not install that channel or the tools the command reads.
A go in the channel does not pass the production hook.

| Item | Owner | Where it lives | Evidence that it holds |
| --- | --- | --- | --- |
| Claude Tag joins the incident channel under its own identity. The channel history gives the agent its context. | Incident commander | The chat workspace | `@claude` in the channel gets a first response, and any member can add evidence there. |
| A monitoring MCP tool reads the metric and confirms the baseline in the thread. | Platform engineer | MCP server settings | `/sdlc:authorize` confirms the metric without asking a person to read it. |
| The team names who can say go. The incident commander or the release manager says go. A go from another person does not count. | Incident commander and release manager | The incident runbook | The lessons file names the person who said go and the time of the go. |
| The `RELEASE_APPROVAL` routine stays with the person who authorizes. That person exports the commit in a shell, sets it in the cloud environment, or runs the action in their own terminal. | Release manager | The team's release runbook | The production hook passes only when the approval names the commit being released. |
| The channel holds the request, the diagnosis, the go, and the fix. The lessons file is version controlled. | Incident commander | The incident channel and `incidents/<slug>.md` | The thread has all four items, and the git history has the `docs(incident): add lessons` commit. |

The playbook names `lessons/` for the post-incident record.
This plugin stores that record in `incidents/<slug>.md`.
The incident commander writes that file with `docs(incident): add lessons`.

The sections below hold the full list from the playbook.

## Process and ownership

- The team adopts one play at a time and follows the play dependency graph on page 9 of the playbook.
- The team runs each play's prompt by hand before adopting the command.
- An intent template skill that a lead signs off before teams write intents from it.
- Defined subagents, a current `CLAUDE.md` or `AGENTS.md`, and policy skills, committed before `/sdlc:review`.
  The plugin ships `verifier`, which has no edit tools and saves evidence, and `security-reviewer`, which is read-only.
  `/sdlc:steer` writes the overrides for one repository.
- Layers of agentic review on every pull request.
  The playbook reserves human review for regulated, critical, or higher-risk code once AI review layers and CI gates hold, so routine work does not wait on line-by-line human review.
  This plugin defaults to a code owner's approval on every pull request.
  An organization that switches to risk-based human review configures that rule in branch protection and `CODEOWNERS`.
- Team hooks in `.claude/settings.json`, and settings tailored to the data classification of each repo.
- A log of skill invocations, for the policy owner to see where a skill loads.
- Claude access through claude.ai or Cowork for people who are not engineers.
- A single product keeps `intent/` in its product repository, and a monorepo keeps one `intent/` directory.
  A dedicated intent repo is useful only across many repos.
  The hooks read `intent/` in the product repo, so a separate intent repo gets no hook checks.
  A technical team member sets up the home and decides who can write to it.
  The product owner watches that home for new drafts.
- A version-control connector that lets a product owner commit markdown from claude.ai or Cowork.
- Claude Design for a product owner's mockup of the intent, and its export to Claude Code to build.
- A write-back from the repo to Jira, Linear, or Notion that stores the commit SHA of each artifact.
- When Jira, ServiceNow, or another legacy system stays the source of truth, use an MCP connector.
  The connector reads the record and writes the artifact back in the same session.
- A CI job that starts the next command when an artifact merges.
  For example, a job drafts `spec.md` as a pull request when an intent merges.
- A check run on each pull request that publishes the proof output, the findings, and the review severity tally as machine-readable JSON output.
  The platform engineer and the tech lead own that check run, and it is in `.github/workflows/`.
- Branch protection that requires a code owner's approval and gives the agent no direct push to the default branch.
- The managed Code Review service or `claude-code-action` in CI, with `@claude` in the conversation of the pull request, and `@claude review` for a fresh review. [examples/workflows/pr-review-action.yml](../examples/workflows/pr-review-action.yml) shows a starting workflow. Pick that workflow or `review-check-tally.yml`, not both, because each one reviews every push.
  `pr-review-action.yml` and `/sdlc:review` post each finding as a review thread with 🔴 Important or 🟡 Nit.
  They keep one summary comment that links the open threads.
  The workflow stores the diff in parts of at most 100,000 bytes, and the review reads each part with `git show refs/review/<number>`.
  The workflow fails when the review did not read the full text of every part, and it names each missing part. It searches for that text in the log of `claude-code-action`, not in what the review says.
  The parts leave out the lockfiles in the root folder that `LOCKFILES` in the workflow names. The review does not see a change in them, so run a dependency scanner on each one, or remove its name from `LOCKFILES`.
  When a pull request changes only those lockfiles, the workflow starts no review and the job passes.
  A comment in a review thread does not start the workflow. GitHub counts a skipped job as a success, so a skipped run could replace a failed review.
  They answer the author's replies, and they resolve their own threads once a later push fixes them.
  Turn on "Require conversation resolution before merging" in the default branch rule, so a pull request merges only after every thread is resolved.
- Model calls through Bedrock, Vertex, or Foundry, where needed.
- A merge gate on the severity tally in the check run's JSON output. The platform engineer or the tech lead may require this gate in the branch rule of row 1.
- A monthly tune of `REVIEW.md` by the tech lead, who rates findings and caps nits.
- The list of human approval gates, owned by engineering leadership with change management and compliance.
- A hook that returns `ask` for a gate where a named person approves the action at the prompt. [examples/scripts/approval-ask-hook.sh](../examples/scripts/approval-ask-hook.sh) shows a starting script.

## Settings and access

- Managed settings, deployed through MDM or the admin console, that engineers cannot switch off: `strictKnownMarketplaces`, `disableSideloadFlags`, `allowManagedPermissionRulesOnly`, `allowManagedMcpServersOnly`, `disableBypassPermissionsMode`, `useAutoModeDuringPlan` set to `false`, and `requiredMinimumVersion` set to `2.1.328` or later.
  `useAutoModeDuringPlan: false` makes plan mode ask the engineer before each shell command outside the read-only set.
  An agent in `/sdlc:plan` then runs no shell write without that approval.
  Version 2.1.328 is the highest minimum version that the Claude Code docs name for a field the plugin uses.
  That field is `network.hosts` in the manifest.
  `onFailure` on hooks needs 2.1.295.
- `enabledPlugins` with `"sdlc@friday-plugins": true`, and an `extraKnownMarketplaces` entry for `friday-plugins`.
  `plugins/sdlc/examples/settings/managed-settings.json` shows the full file, with `your-org/friday-plugin` as a placeholder for the repository.
- `allowManagedHooksOnly`, which the playbook sets to `true` and the example sets to `false`.
  Under `false`, the hooks in the repository settings still run, such as those in `examples/settings/repo-settings.json`, `examples/scripts/approval-ask-hook.sh`, and the `.claude/settings.json` that `/sdlc:install` prints.
  Under `true`, Claude Code runs the hooks of a plugin that managed `enabledPlugins` turns on, and it stops every hook in user, project, and local settings.
  Before the platform engineer sets `true`, that person moves each repository hook into the `hooks` block of the managed file, or confirms that the repositories need none.
  Under either value, an engineer who sets `disableAllHooks` in their own settings turns off the repository hooks and keeps the hooks of a plugin that managed `enabledPlugins` turns on.
  Branch protection and CI checks are the controls that an engineer cannot turn off.
- Managed deny rules for `.env`, secrets, credential files, `WebFetch`, `curl`, and `wget`.
- An optional sandbox with a network allowlist, `failIfUnavailable`, and `allowUnsandboxedCommands` set to false.
  The `credentials` setting denies `~/.ssh`, `~/.aws/credentials`, and named secret environment variables.
- With the sandbox on, a project rule, `sandbox.filesystem.denyWrite`, on `.claude/settings.json`, `.claude/settings.local.json`, `.git/hooks`, `.git/config`, `.git/sdlc-grant.json`, and `.husky`. [hooks.md](hooks.md#the-sandbox) lists the keys. The sandbox limits Bash commands. The write hooks guard the file tools.
- Permission settings that pre-approve safe commands. The platform engineer owns the `permissions.allow` and `permissions.deny` keys in managed settings. `examples/settings/managed-settings.json` shows the keys.
- Auto mode as the default for routine work, once the controls have a track record.
  Auto mode uses Claude Code's permission classifier to allow routine tool calls and block high-risk actions, instead of `acceptEdits` or bypass-permissions mode.
  The platform engineer owns the policy and sets the permission limits in managed settings, so an engineer cannot widen them.
  The controls are a tuned `CLAUDE.md` or `AGENTS.md`, policy skills, hooks that block unsafe actions, and a test suite Claude can run.
  Routine work has a tight `spec.md`, a narrow scope, and code the tests already cover.
  The engineer prepares each control with `/sdlc:project-guide`, `/sdlc:policy`, the plugin hooks, and the `## Proof` command in `plan.md`.
  The agent still stops at the human decision named by each command, and the code owner still approves the pull request on the protected branch.
- A formatter and linter `PostToolUse` hook with the repository's own commands, and a `Stop` hook that runs the `Check:` command before the agent reports done. [examples/settings/repo-settings.json](../examples/settings/repo-settings.json) shows the `.claude/settings.json` template.
  Both hooks exit 2 when the command fails, because [Claude Code shows the output to the agent only on exit code 2](https://code.claude.com/docs/en/hooks#exit-code-2-behavior-per-event).
  The `Stop` hook sends the agent back one time in a turn, and then the agent may stop.
  Set its `timeout` above the time of the slowest check, because Claude Code lets the agent stop when the hook times out.
- The full test suite at the commit or the pull request, not in a write hook.
- A browser tool or a screenshot tool that lets the agent see a user interface it builds.
  The verifier saves its screenshots with Playwright or the repo's browser tool. Without one, the agent stops before the pull request and asks the engineer to install Playwright or to skip the browser test. Add Playwright with `npm install -D playwright && npx playwright install chromium`.
- CI agent jobs in containers under a network policy, with short-lived scoped tokens and no production credentials.
- Deploy, status, and rollback as MCP tools, scoped per environment.
- CI agent steps that start read-only, such as triaging a failed build, before steps that write behind the gates.
- The platform engineer sets permission tiers per environment. The agent deploys to development, staging requires team approval, and a person authorizes production.
- Permission deny rules that keep production access out of the agent's sessions during Maintain.
- An identity for the agent on each non-interactive run.
- An API key with a budget for eval runs.

## Evals, triage, and telemetry

- A merge check that enforces the eval pass-rate threshold, with the owning team's approval of the change.
- The eval owner runs the suite on each model swap.
- A metrics store, such as Prometheus or the CI system's API, that the detection script queries.
- The detection script, versioned and unit tested, and the schedule, webhook, or cron that starts `/sdlc:triage`.
  [examples/scripts/maintain-detect.sh](../examples/scripts/maintain-detect.sh) shows a script that reads `bands.yaml`, logs `1sigma`, and on `2sigma` and `3sigma` runs a read-only diagnosis that drafts `intent/<id>/intent.md` for `/sdlc:triage`.
  The script accepts `Read`, `Grep`, `Glob`, `Write(intent/*)`, `Edit(intent/*)`, and read-only `Bash` entries such as `gh run view *`, `gh pr view *`, and `git status *`.
  The script refuses any other 2sigma tool, including test and lint commands that run repository code, before it writes the triage record.
  Claude runs stateless, on a CI runner or as an Agent SDK service in a sandboxed container.
- A confidence gate between headless stages, using a deterministic check or an adversarial reviewer, that passes output on or escalates to a person.
- Claude Tag in the incident channel and on tickets over MCP, under its own identity.
  The channel holds the request, the diagnosis, the go, and the fix, so it is the audit trail.
- A monitoring MCP tool that lets `/sdlc:authorize` confirm the metric is back at baseline.
- The OpenTelemetry export that forwards each session transcript, with its verification evidence, to the organization's observability stack.
  The export attributes each session to the engineer who runs it.
- The same export of hook decisions, findings, and triage decisions, each with a timestamp.
- The leading and lagging measures in "How to measure it", reported to leadership as process metrics. The platform engineer owns the report.
- A drift rule on each process metric, such as pull request cycle time, eval pass rate, or plan rework rate, that writes a report for engineering leadership when the metric crosses its threshold. [examples/scripts/metrics-report.sh](../examples/scripts/metrics-report.sh) collects these measures from git history, pull request metadata, `evals/results.jsonl`, and `triage-log.jsonl`, and [examples/workflows/metrics-report.yml](../examples/workflows/metrics-report.yml) runs it on a weekly schedule.
- The documentation on page 54 of the playbook, in the order a platform team rolls it out:
  1. Organization setup.
  2. The settings reference, and server-managed settings.
  3. Permissions, and sandboxing.
  4. Hooks, skills, and plugins with private marketplaces.
  5. Managed MCP for the agent's available tools, and the enterprise deployment overview.
  6. The network configuration, and monitoring with OpenTelemetry.
  7. The analytics dashboard, the Compliance API, and the security model.

### How to measure it

The platform engineer reports each pair below to leadership as a process metric.
Each row names the play, the leading measure, the lagging measure, and the record the measure comes from.
[examples/scripts/metrics-report.sh](../examples/scripts/metrics-report.sh) and [examples/workflows/metrics-report.yml](../examples/workflows/metrics-report.yml) are a starting collector and a weekly workflow. The platform engineer sets the drift thresholds.

| Stage | Play | Leading | Lagging | Record |
| --- | --- | --- | --- | --- |
| Plan | `intent.md` | Time from the first conversation to a committed `intent.md` | Survival rate into Design, and edits after the first `spec.md` commit | git history in the intent home |
| Design | Requirements and design | Time from the `intent.md` commit to the `spec.md` commit | `spec.md` commits after the first `plan.md` commit | git history |
| Build | Plan mode | Share merged from the first pass, and time from plan acceptance to a merged pull request | Rework cycles, and diff against the accepted `plan.md` | pull request metadata |
| Build | `CLAUDE.md` | Repeat mistakes caught by `CLAUDE.md` changes | Time to the first merged pull request for a new member | `CLAUDE.md` git history, and pull request history |
| Build | Skills | Time from policy approval to the skill merge | Review findings that cite the policy | pull request history |
| Build | Parallel sessions | Concurrent sessions while review holds, and share of the day spent steering | Changes merged per engineer per week with the rework rate | OpenTelemetry export, and pull request history |
| Test | Feedback loop | First-pass CI success rate | Review time per pull request, and change failure rate | CI, pull request metadata, and incident tracker |
| Test | Continuous evals | Eval pass rate, and time from an incident to a permanent eval | Regressions in CI against regressions in production | `evals/results.jsonl`, and incident tracker |
| Deploy | AI in the pull request review loop | Time to the first review, and comments resolved without a human touching the branch | Defects and vulnerabilities before merge against escapes to production | pull request history, and incident tracker |
| Deploy | Hooks as approval gates | Time spent waiting on each gate | Gate violations reaching production | OpenTelemetry export, and incident tracker |
| Deploy | CI/CD | Pipeline failures triaged without paging a human | DORA measures | CI/CD logs |
| Maintain | Closing the loop | Time from a band breach to `intent.md` in the triage queue | Share of findings merged as fixes, and repeat incidents by class | Detection log, pull request history, and incident tracker |

## Approve the additions to the playbook

The playbook leaves the choice of gates to the organization.
In Stage 5, engineering leadership, change management, and compliance list the approval gates.
The platform engineer expresses each gate as a hook.
This table lists the controls that no text of the playbook describes.
The list comes from a text search of the playbook PDF, so it does not cover text inside images.
The gate owner records each decision in the `Decision` column.

| Addition | Problem it answers | Enforced by | Test | Decision |
| --- | --- | --- | --- | --- |
| Commit header convention | A history without a type and a scope | Commit hook | `commit-message.sh` | Pending |
| Branch name equals the change slug | A hook cannot find the plan of a change | Write and commit hooks | `artifacts.sh` | Pending |
| Accepted `intent.md` and `spec.md` before `plan.md`, except for a small bug fix that a person approves | Code starts before the product owner accepts what it does. The playbook marks both files as a help for plan mode, not as a requirement | Write and commit hooks | `artifacts.sh`, `plan-and-tests.sh` | Pending |
| Scope drift notice | An edit outside Files that change shows up late | Write hook, notice only | `examples.sh` | Pending |
| Pull request and issue template gate | An agent skips template sections | `process/gate.sh` | `process-gates.sh` | Pending |
| Check gate with a recorded pass | A push sends a commit that fails Check | `process/gate.sh`, `process/verify.sh` | `process-gates.sh` | Pending |
| No second Check run on a passed tree, or when only `intent/` or `incidents/` changed after the pass | The same files run through Check again | `process/verify.sh` | `process-gates.sh` | Pending |
| Suppression gate | An agent skips, focuses, or disables a test | `process/suppression.pl` | `process-gates.sh` | Pending |
| Check line guard | An agent weakens the Check command that gates a push | Commit hook | `hardening.sh` | Pending |
| Stop gate | A turn ends with planned files uncommitted, or names the next command before a merge | `process/stop.sh` | `process-gates.sh` | Pending |
| Cost of runs: a yes before a paid API key, and no repeated run without a change | An agent spends money without telling the person | `process/spend.mjs` asks before a paid command and blocks a check that already passed on the same code. The installed rule, the command text, and a `permissions.ask` line that the code owner applies add to it | `spend-gate.sh`, `build-stops-before-paid-run`, `plan-names-cost-of-paid-proof` | Pending |
| Cleanup: no forgotten background command, and no local branch or worktree of a merged pull request | A server or a worktree stays for days, and no engineer knows it | `process/stop.sh` sends the agent back one time, and `process/leftovers.sh` removes what is merged | `process-gates.sh`, `leftovers.sh` | Pending |
| An open finding thread holds the merge, `Nit` included | A repository that deploys on merge has no later gate, so a finding that nobody answers reaches production | `/sdlc:review`, `pr-review-action.yml`, and the branch rule "Require conversation resolution before merging" that the repo admin turns on | None | Pending |
| Shell before other tools | Tool manuals cost tokens | Installed rule, text only | None | Pending |
| Asking a person, evidence before claims, current state, automation-owned checks, constitution changes | Agent behavior that a script cannot judge | Installed rules, text only | None | Pending |
