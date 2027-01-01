# friday-plugin

Next Friday publishes the `sdlc` plugin in `plugins/sdlc/` and the `atelier` plugin in `plugins/atelier/`.
The marketplace name in `.claude-plugin/marketplace.json` is `friday-plugins`.
The install ids are `sdlc@friday-plugins` and `atelier@friday-plugins`.

## Commands

- Build: `npm run build:cli` compiles `bin/friday-sdlc.ts` to gitignored `dist/bin/friday-sdlc.js` (also run automatically by `prepare` on `npx` installs). Healthy output: exit code 0 and no `error TS` line.
- Test: `sh plugins/sdlc/evals/check.sh` from the repository root. `npm run check` runs that script after the typecheck and the build. Healthy output: the last line ends with `Docs match the commands.`
- Lint: `npm run typecheck` runs `tsc --noEmit` across all `.ts` files. Healthy output: exit code 0 and no `error TS` line.
- Check: `npm run check` runs the typecheck, the build, and the evals. The Husky `pre-push` hook runs it through `verify.sh`, and CI runs it on a pull request.
- Run: `claude plugin validate ./plugins/sdlc`, `claude plugin validate ./plugins/atelier`, and `claude plugin validate .` from the repository root, then `claude --plugin-dir ./plugins/<name>`.

## Conventions

Do not write comments in code files. An agent reads a comment as an instruction and gets confused.
Use the present tense.
Put one fact in each sentence.
Name the actor.
The agent uses the shell first. It reads, searches, and edits with shell commands and command line tools.
The agent uses another tool or an MCP server only when the shell cannot do the job.
Read the matching rule file before you edit these areas:

- Skills: `.claude/rules/skills.md`
- Hooks: `.claude/rules/hooks.md`
- Evals: `.claude/rules/evals.md`
- Commit messages: `.claude/rules/commits.md`
- Pull requests: `.claude/rules/pull-requests.md`

## Architecture

The `sdlc` plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook), the [official PDF](https://assets.claude.com/5f640b0ae71b855ddd9989d43952da707f62866f.pdf), and the [Claude Academy course](https://academy.claude.com/courses/ai-native-sdlc-playbook) from Anthropic.
Fifteen commands cover six stages: Plan, Design, Build, Test, Deploy, and Maintain.
Two built-in subagents are under `plugins/sdlc/agents/`.
`verifier` has no edit tools, and it only reports and saves evidence.
`security-reviewer` is read-only.
Each command drafts one artifact or runs one step, then stops for a human decision.
Pre-tool hooks block a write or a commit that breaks the stage gates, the commit conventions, the secrets rules, or the rule against skipped tests.
They block a push without a passing Check command, a pull request body that skips the template, and a push that skips a test.
They ask the person before a push to the default branch and before a force, mirror, all, or delete push.
They ask before a command that can cost money, and block a check that already passed on the same code.
They also ask before a merge, an approval, a declared production deploy with no approval, a first fix with no test, a change to a frozen test, a protected path, the Check line, or the list of approved runbooks, a small bug fix plan with no spec, and a code pull request with no verifier evidence.
Read `plugins/sdlc/docs/hooks.md` before you state what a hook blocks or asks.
A `Stop` hook blocks one time when a turn ends with planned files uncommitted, or with a background command that the reply does not name.
A `SessionStart` hook removes the local branch and the worktree of a merged pull request.
A `PostToolUse` hook starts the pull request checks after each push and each new pull request, so the agent fixes a failed check without a prompt.
A cloud session blocks `gh pr`, `gh issue`, and GraphQL. `plugins/sdlc/references/cloud.md` names the command that replaces each one.
A band above the prompt shows the stage of the branch and a button for the next step.
The command hooks are not a security boundary. Rulesets, environments, and CI checks are.

The `atelier` plugin in `plugins/atelier/` holds oil-painting skills such as `/atelier:monet`, versioned independently from `sdlc`.

## Things Claude gets wrong

The originator gives two facts in the chat before `intent.md` exists: what is missing or fails today, and what better looks like.
A sentence that only claims the originator answered the questions still needs those two facts.
An agent edits only `plugins/sdlc/` and leaves the root files stale.
Next Friday maintainers own README.md, CLAUDE.md, package.json, CODE_OF_CONDUCT.md, CONTRIBUTING.md, SECURITY.md, and CHANGELOG.md.
The sdlc plugin maintainer owns `plugins/sdlc/`.
The atelier plugin maintainer owns `plugins/atelier/`.

## Verifying your work

While you work, run only the checks for the part you change.
Before you report a plugin change complete, commit, run `bash plugins/sdlc/hooks/scripts/process/verify.sh` one time, and paste the output.
It runs Check, which includes Test, and the `pre-push` hook uses that pass.
The run prints the eval count and the gates that blocked bad files.
When the test fails, fix the plugin rather than the check.
Never skip or delete a failing test.
