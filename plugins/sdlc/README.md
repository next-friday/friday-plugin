# The sdlc plugin

The sdlc plugin is an agent plugin for Claude Code.
It follows [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook), the [official PDF](https://assets.claude.com/5f640b0ae71b855ddd9989d43952da707f62866f.pdf), and the [Claude Academy course](https://academy.claude.com/courses/ai-native-sdlc-playbook) from Claude by Anthropic.
Next Friday publishes the plugin.
This release is version 2.7.1.
The license is MIT.

Install in one step on Claude Code 2.1.328 or later:

```text
/plugin install sdlc --marketplace next-friday/friday-plugin
```

## Start here

Choose the guide for your role:

- **Developers.** Start with [docs/quickstart.md](docs/quickstart.md) to build your first feature with four commands (`/sdlc:intent`, `/sdlc:spec`, `/sdlc:plan`, `/sdlc:build`). Keep [docs/cheatsheet.md](docs/cheatsheet.md) open, or run `/sdlc:help` inside Claude Code when you are unsure what to run next.
- **Tech leads and platform administrators.** Read [docs/install.md](docs/install.md) for installation and repository setup, then run `/sdlc:install` to onboard a repository. Finish the controls in [docs/organization.md](docs/organization.md) before relying on hooks, and read [docs/hooks.md](docs/hooks.md) for what each hook blocks.

The onboarding command for a repository is `/sdlc:install`.
The first command for a new change is `/sdlc:intent`.

## Human decisions

Each command ends at the human decision named for it.
The agent drafts the artifact or runs the step.
A command can hold several decisions before it ends.
`/sdlc:intent` ends when the product owner accepts or closes the intent.
The originator corrects the draft before the product owner decides.
`/sdlc:spec` ends when the product owner accepts or closes the spec.
Each policy owner decides on a concern in the spec.

## What an AI-native SDLC means here

The playbook names six stages: Plan, Design, Build, Test, Deploy, and Maintain.
Each stage ends in one artifact.
The next stage reads that artifact.
Plan and Design commit `intent.md` and `spec.md`.
Build commits `plan.md`, then the diff and its tests.
The pull request carries the review findings.

## Commands

The fifteen commands are the only `/sdlc:` names a person runs.
Only a person starts a command, except `/sdlc:intent` and `/sdlc:spec`. Claude can open those two when a task needs the file. Claude names every other command and does not run it.
[docs/settings.md](docs/settings.md) explains the setting that does this, the other settings in the plugin files, and the environment variables.

### Feature flow

A feature moves through six commands:

1. `/sdlc:intent` records the problem. The product owner accepts it by merging its pull request, or closes the pull request.
2. `/sdlc:spec` records requirements and design. The product owner accepts it by merging its pull request, or closes the pull request.
3. `/sdlc:plan` records the paths and the proof command. The command interviews the engineer until an engineer without the chat can implement the change from the plan alone. The engineer accepts it.
4. `/sdlc:build` changes those paths and each document that the diff makes outdated or incomplete, then runs the proof. A verifier subagent in a fresh context reviews the diff and those documents, runs the app, and saves its evidence under `intent/<slug>/evidence/`. The command then opens the pull request, and it fixes failed checks and real review findings until the pull request is green. When the implementation departs from the plan, the command updates `plan.md` in the same commit. The verifier does not replace `/sdlc:review`.
5. `/sdlc:review` writes findings on the pull request in a fresh context, and runs the built-in read-only `security-reviewer` subagent when the diff touches auth, privacy, billing, data, migrations, secrets, or `## Always check` paths. The code owner approves the pull request.
6. `/sdlc:release` reads the merged pull request, its findings, and its checks. It deploys to development with `deploy.dev` in `sdlc.yml`, or with the `Deploy dev:` command in `CLAUDE.md` or `AGENTS.md`. It shows the `Rollback:` command, and it rehearses that command in staging when staging exists and the command changed. The command then stops before production. The release manager authorizes production in the chat, when the hook asks before the deploy and names the commit. A short-lived release grant, or `RELEASE_APPROVAL`, for that commit skips the question.

### Loop commands

Nine commands support the loop:

- `/sdlc:help` inspects the current branch and artifacts, names the next command or human acceptance step, and explains hook blocks. It writes no files.
- `/sdlc:doubt` red-teams an intent, spec, plan, or diff in a fresh read-only context. It lists hidden assumptions, failure modes, security gaps, and rollback gaps. It writes no files.
- `/sdlc:install` checks a repo's setup. In `check` mode it reports only. In `setup` mode it writes `sdlc.yml` for the deploy path of each environment, through a pull request. It writes each missing `CODEOWNERS`, pull request template, `REVIEW.md`, and `bands.yaml` into that pull request, and their owners approve them. It names the owner or the command for each other missing item, and it prints the settings that the code owner applies. The code owner approves `sdlc.yml`.
- `/sdlc:project-guide` drafts the root `CLAUDE.md` or `AGENTS.md`. The code owner approves it.
- `/sdlc:policy` writes one skill from a policy owner's source. That owner signs it off.
- `/sdlc:steer` splits a large change into streams. The engineer reviews every stream.
- `/sdlc:evals` runs the eval suite when `CLAUDE.md`, `AGENTS.md`, a skill, or a hook changes. The owning team reviews a fallen pass rate.
- `/sdlc:triage` presents a metric, an alert, or a scan. The service owner or the on-call decides. Product-facing findings go to the product owner.
- `/sdlc:authorize` proposes one production action during an incident. The incident commander or the release manager says go in the channel.

### Command table

| Command | Person who decides | Stage |
| --- | --- | --- |
| `/sdlc:intent` | Product owner, after the originator corrects the draft | Plan |
| `/sdlc:spec` | Product owner, with each policy owner on a concern | Design |
| `/sdlc:plan` | Engineer. The tech lead in `roles:` also accepts a higher-risk change when that person is not the engineer. | Build |
| `/sdlc:build` | Engineer, after that person accepts the plan | Build |
| `/sdlc:project-guide` | Code owner | Build |
| `/sdlc:policy` | Policy owner, and the tech lead when `REVIEW.md` changes | Build |
| `/sdlc:steer` | Engineer who must review every stream | Build |
| `/sdlc:evals` | Team that owns the configuration change | Test |
| `/sdlc:review` | Code owner, on the protected branch | Deploy |
| `/sdlc:release` | Release manager, before production. The command stops at the production gate. | Deploy |
| `/sdlc:install` | Engineer who sets up the repo. The code owner approves `sdlc.yml`. | Build |
| `/sdlc:help` | None (read-only guide) | Any |
| `/sdlc:doubt` | Named owner of each blocking finding (read-only red-team) | Any |
| `/sdlc:triage` | Service owner or on-call. Product-facing findings go to the product owner. | Maintain |
| `/sdlc:authorize` | Incident commander or release manager, in the incident channel | Maintain |

## Where the files go

Intent, spec, and plan for one change are in `intent/<slug>/`.
`<slug>` is lowercase words joined by single hyphens.
The git branch name is `<slug>`.
The agent asks in the originator's language and writes `intent.md`, `spec.md`, `plan.md`, and other artifacts in English on that branch.
The agent commits each file, and each decision, on that branch.
Each commit header names its type and scope, for example `docs(intent): add pay intent`.
The commit hook blocks a header that breaks the convention.
The repo is the source of truth for these files, the incident records, the triage log, and the pull-request findings.
When a ticket or a record already exists, the intent title names its ID.
The playbook names `lessons/` for the post-incident record.
This plugin stores that record in `incidents/<slug>.md`.
The incident commander writes that file.

### Files the write hook guards

The write hook runs on these paths:

- `intent/<slug>/intent.md`, `spec.md`, and `plan.md`
- `incidents/<slug>.md`
- the root `CLAUDE.md` or `AGENTS.md`, the root `REVIEW.md`, and the root `bands.yaml`
- `.claude/skills/<name>/SKILL.md`, but not a plugin's `skills/` folder
- `.claude/agents/verifier.md` and a plugin `agents/verifier.md`
- `.github/workflows/agent-evals.yml`

The owners of these files approve or write them:

- The code owner approves `CLAUDE.md` or `AGENTS.md` in the pull request.
- The policy owner signs off a skill change.
- The engineer steering checks the verifier into git.
- The tech lead owns `REVIEW.md`.
- The incident commander owns `incidents/<slug>.md`.

[docs/hooks.md](docs/hooks.md) lists what the write hook does to each path and what it cannot check.

## The hooks

The hooks block a write or a command that skips a gate.
The suppression gate blocks a write or a push that skips, focuses, or disables a test.
The production gate also covers an MCP tool that releases to production.
The band above the prompt shows the stage of the branch and a button for the next step. It blocks nothing.
The command hooks are not a security boundary.
[docs/hooks.md](docs/hooks.md) lists what each hook blocks, what it cannot stop, and the controls that hold.

Every hook needs `bash` and `perl`. Native Windows needs Git Bash or WSL for them.
The hooks also need `jq`.
[docs/install.md](docs/install.md#requirements) lists what each missing tool changes.

A block message gives Problem, Fix, and Retry.
The agent makes the fix that Retry allows, then stops when a repeat block appears.

## One person, several roles

Product owner, engineer, code owner, and the other names in this file are roles, not people.
One person can fill more than one role.
`roles:` in `sdlc.yml` names the person in each role, and `/sdlc:install setup` writes it once.
The commands read that map and never ask for a name it holds.
When one person holds every role, the commands skip the questions that only pick a second approver.
The agent never writes a decision that the person did not state in the chat.
The merge of the pull request of an intent or a spec is the acceptance of the product owner.
GitHub does not let the author of a pull request approve it.
A one-person team needs a second reviewer, or this ruleset setting.
In the ruleset of the default branch, keep **Require a pull request before merging** and the required status checks, and set **Required approvals** to 0. The checks still gate every merge, and that person merges their own pull request.

## Controls outside the plugin

The plugin does not install the controls that the playbook names for an organization.
Your organization must finish them.
[docs/organization.md](docs/organization.md) lists each one with its owner and the place where it lives.
It starts with the thirteen items that decide whether the hooks hold.

## Check the plugin files

Install steps for Claude Code are in [docs/install.md](docs/install.md).
The skill eval files and the hook-gate runner are in [evals](evals).
Run `sh evals/check.sh` from this directory.
That script checks each eval case's `prompt.md` and graders, and the hook gates.
