# Settings in the sdlc plugin

This page explains the settings in the plugin's skill files, its subagent files, and its environment variables.
Each entry says what the setting is, what it does, and why the plugin uses it.
Read [README.md](../README.md) first for the commands.

## Who can start a command

Every `SKILL.md` in `plugins/sdlc/skills/` has this line, except `intent` and `spec`:

```yaml
disable-model-invocation: true
```

**What it is.** It is a Claude Code setting in the frontmatter, the block between the two `---` lines at the top of `SKILL.md`. The default is `false`.

**What it does.** A person can type the command. Claude cannot start it on its own.

| | With the line | Without the line |
| --- | --- | --- |
| A person types `/sdlc:release` | The command runs | The command runs |
| Claude decides that the task matches | The command does not run | The command can run |
| The skill's description is in Claude's context | No | Yes |
| A subagent preloads the skill | No | Yes, when the subagent names it |

**Why the plugin uses it.** A person decides when each step starts.
`/sdlc:build` opens a pull request, `/sdlc:release` deploys to development, and `/sdlc:evals` spends API budget.
Claude names the next command, and the person runs it.

**Why `intent` and `spec` do not have it.** The hooks require `intent.md` and `spec.md` before a plan.
With the line, Claude cannot open the skill that asks the questions, so it writes the file from its own guesses.
Without the line, Claude can open the skill when a task needs one of those files. Claude does not open it every time, so a person can still type the command.
The `description` of each of the two skills ends with a `Use before you write` sentence that names that file.
Each command still stops, and the product owner merges the pull request of the file.

**What happens when you remove it.** Claude can start that command when a task looks like a match.
For a command other than `intent` and `spec`, `plugins/sdlc/evals/checks/structure.sh` then fails with `is missing disable-model-invocation: true`.

**Where the line does not belong.** A policy skill in the `.claude/skills/` folder of a product repository works the other way.
Claude loads a policy skill when the task matches it, so nobody has to remember the policy.
The write hook removes the line from that file. [hooks.md](hooks.md) describes the repair.

Do not confuse this line with `user-invocable: false`.
That setting hides a skill from the person and leaves it available to Claude.

## Other skill settings

| Setting | Where the plugin uses it | What it does | Why the plugin uses it |
| --- | --- | --- | --- |
| `argument-hint` | Every command | It shows the expected argument in autocomplete, such as `[<slug>]`. It does not check the argument. | The person sees what to type after the command. |
| `context: fork` | `/sdlc:doubt` and `/sdlc:review` | It runs the command in a subagent that does not see the chat. | The session that wrote a change does not judge that change. |
| `background: false` | `/sdlc:doubt` and `/sdlc:review` | It makes the session wait for the subagent's result. The default is `true`. | The findings arrive in the turn that started the command. |
| `allowed-tools` | `/sdlc:doubt`, `/sdlc:help`, and `/sdlc:review` | It lets the command use the listed tools without a permission question. It does not block the other tools. | The command reads files and git history without a question for each call. |

## Subagent settings

The plugin has two subagents in `plugins/sdlc/agents/`: `verifier` and `security-reviewer`.

| Setting | Where the plugin uses it | What it does | Why the plugin uses it |
| --- | --- | --- | --- |
| `disallowedTools` | Both subagents | It removes the listed tools. Both files list `Write`, `Edit`, `MultiEdit`, and `NotebookEdit`. | A subagent that checks a change does not edit that change with those tools. |
| `tools` | `security-reviewer` | It lists the tools that the subagent has. A subagent with no `tools` line inherits the tools of the session. | The security review needs only read and search tools and read-only git commands. |
| `maxTurns` | `verifier` (25) and `security-reviewer` (20) | It stops the subagent after that number of turns. Claude Code marks the result as partial. | A subagent that makes no progress stops. |

## Environment variables

| Variable | Who sets it | What it does | Default |
| --- | --- | --- | --- |
| `SDLC_HOOK_SCOPE` | Engineer | `all` runs the workflow hooks in every repository. See [hooks.md](hooks.md#where-the-hooks-run). | The hooks run only in a repository that uses the workflow |
| `CHANGE_TICKET` | Engineer | It holds the ticket id that lets a write to a `ticket` path pass with no question. See [install.md](install.md). | Not set |
| `RELEASE_APPROVAL` | Release manager | It holds the commit that the release manager authorizes for production, so the hook asks no question. See [install.md](install.md). | Not set |
| `SDLC_APPROVER` | The person who accepts a plan | It holds the name that the `accept plan` command of the `friday-sdlc` CLI writes in `plan.md`. | `git config user.name` |

The agent never sets `CHANGE_TICKET` or `RELEASE_APPROVAL`.

## Eval workflow variables

`/sdlc:evals` writes `.github/workflows/agent-evals.yml` in a product repository.
That workflow sets these variables in its `Run eval suite` step:

| Variable | Value in the template | What it does | When to change it |
| --- | --- | --- | --- |
| `EVAL_JOBS` | `4` | It sets how many cases run at the same time. | Lower it when the API returns rate limit errors. |
| `EVAL_BUDGET_USD` | `1` | It caps the cost of each model call in US dollars. It does not cap the whole run. | Raise it when a case stops before it finishes. |
| `EVAL_TOLERANCE` | `1` | It sets how many more cases can fail before the pass rate counts as fallen. | Set it to `0` when every lost case must fail the workflow. |

One run costs at most the number of cases times two times `EVAL_BUDGET_USD`, plus what the Check command calls.
The factor of two covers the case and its judge.

## Sources

Claude Code defines the skill settings and the subagent settings:

- [Skills](https://code.claude.com/docs/en/skills#frontmatter-reference)
- [Subagents](https://code.claude.com/docs/en/sub-agents)
