# The sdlc plugin

The sdlc plugin is an agent plugin for Claude Code.
It follows [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook), the [official PDF](https://assets.claude.com/5f640b0ae71b855ddd9989d43952da707f62866f.pdf), and the [Claude Academy course](https://academy.claude.com/courses/ai-native-sdlc-playbook) from Claude by Anthropic.
Next Friday publishes the plugin.
This release is version 1.0.34.
The license is MIT.

Install in one step on Claude Code 2.1.328 or later:

```text
/plugin install sdlc --marketplace next-friday/friday-plugin
```

## Start here

Choose the guide for your role:

- **Developers.** Start with [docs/quickstart.md](docs/quickstart.md) to ship your first feature using four commands (`/sdlc:intent`, `/sdlc:spec`, `/sdlc:plan`, `/sdlc:build`). Keep [docs/cheatsheet.md](docs/cheatsheet.md) open, or run `/sdlc:help` inside Claude Code when you are unsure what to run next.
- **Tech leads and platform administrators.** Read [docs/install.md](docs/install.md) for installation and repository setup, then run `/sdlc:install` to onboard a repository. Finish the controls in [docs/organization.md](docs/organization.md) before relying on hooks, and check [docs/hooks.md](docs/hooks.md) for the full hook specification.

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

### Feature flow

A feature moves through six commands:

1. `/sdlc:intent` records the problem. The product owner accepts it by merging its pull request, or closes the pull request.
2. `/sdlc:spec` records requirements and design. The product owner accepts it by merging its pull request, or closes the pull request.
3. `/sdlc:plan` records the paths and the proof command. The command interviews the engineer until an engineer without the chat can implement the change from the plan alone. The engineer accepts it.
4. `/sdlc:build` changes those paths. The command updates each document that the diff makes outdated, such as `CLAUDE.md`, a `README.md`, or a file under `docs/`. The command runs the proof. Before it opens the pull request, a verifier subagent in a fresh context reviews the diff, runs the app, and saves screenshots under `intent/<slug>/evidence/`. The fresh-context verifier subagent is not the review session. `/sdlc:review` runs in a forked fresh context with no history from the diff author's session. The pull request body shows that evidence under the Review heading. The command fixes failed checks and review comments until the pull request is green. It fixes every real finding, including a security finding, and the code owner's approval decides the rest. When the implementation departs from the plan, the command updates `plan.md` in the same commit.
5. `/sdlc:review` writes findings on the pull request in a fresh context, and runs the built-in read-only `security-reviewer` subagent when the diff touches auth, privacy, billing, data, migrations, secrets, or `## Always check` paths. The code owner approves the pull request.
6. `/sdlc:release` reads the merged pull request, its findings, and its checks. The command shows the diff and the check. The command deploys to development with `deploy.dev` in `sdlc.yml`, or with the `Deploy dev:` command in `CLAUDE.md` or `AGENTS.md`. The command shows the `Rollback:` command, and the release manager rehearses it in staging. The command stops before production. The release manager authorizes production by issuing a short-lived release grant for the commit being released, or by setting `RELEASE_APPROVAL` to that commit.

### Loop commands

Nine commands support the loop:

- `/sdlc:help` inspects the current branch and artifacts, names the exact next command or human acceptance step, and explains hook blocks. It writes no files.
- `/sdlc:doubt` red-teams an intent, spec, plan, or diff in a fresh read-only context to surface hidden assumptions, failure modes, security blind spots, and rollback gaps. It writes no files.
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
| `/sdlc:spec` | Product owner, with each policy owner on a concern. | Design |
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
On macOS, Linux, and WSL, the POSIX commit hook requires `perl`.
The hook blocks a header that breaks the convention, and it allows every commit without a check when `perl` is missing.
When `SDLC_HOOK_ENGINE=ts` is set, the TypeScript hook engine (`dispatch/hook-engine.ts`) runs the write, command, and MCP gates without `jq`.
The gate (`process/gate.sh`), the `Stop` hook (`process/stop.sh`), and the suppression gate (`process/suppression.pl`) have no TypeScript port, so they always run under `bash` and `perl`.
Every engine needs `bash` and `perl`, and native Windows needs Git Bash or WSL for them.
Teams can also run `npx github:next-friday/friday-plugin` for `init`, `doctor`, `accept`, and `grant`.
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
The command hooks are not a security boundary. [docs/hooks.md](docs/hooks.md) names the controls that hold.
The suppression gate blocks a write or a push that skips, focuses, or disables a test.
The production gate also covers an MCP tool that releases to production.
[docs/hooks.md](docs/hooks.md) lists each hook, what it blocks, and what it cannot stop.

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
In the default-branch ruleset, keep **Require a pull request before merging** and the required status checks, and set **Required approvals** to 0. The checks still gate every merge, and that person merges their own pull request.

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
