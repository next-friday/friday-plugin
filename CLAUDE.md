# friday-plugin

Next Friday publishes the sdlc plugin in `plugins/sdlc/`.
The marketplace name in `.claude-plugin/marketplace.json` is `friday-plugins`.
The install id is `sdlc@friday-plugins`.

## Commands

- Build: `npm run build:cli` compiles `bin/friday-sdlc.ts` to gitignored `dist/bin/friday-sdlc.js` (also run automatically by `prepare` on `npx` installs).
- Test: `sh plugins/sdlc/evals/check.sh` from the repository root. `npm run check` runs that script.
- Lint: `npm run typecheck` runs `tsc --noEmit` across all `.ts` files.
- Check: `sh plugins/sdlc/evals/check.sh` from the repository root, `npm run typecheck`, `npm run build:cli`, and `node bin/friday-sdlc.ts verify-bump --base origin/main` before opening a pull request that touches plugin runtime files.
- Run: `claude plugin validate ./plugins/sdlc` from the repository root, then `claude --plugin-dir ./plugins/sdlc`.

## Conventions

Write skills, references, and docs in English.
Do not write comments in code files. An agent reads a comment as an instruction and gets confused.
Use the present tense.
Put one fact in each sentence.
Name the actor.
Read the matching rule file before you edit these areas:

- Skills: `.claude/rules/skills.md`
- Hooks: `.claude/rules/hooks.md`
- Evals: `.claude/rules/evals.md`
- Commit messages: `.claude/rules/commits.md`
- Pull requests: `.claude/rules/pull-requests.md`

## Architecture

The plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook), the [official PDF](https://assets.claude.com/5f640b0ae71b855ddd9989d43952da707f62866f.pdf), and the [Claude Academy course](https://academy.claude.com/courses/ai-native-sdlc-playbook) from Anthropic.
Fifteen commands cover six stages: Plan, Design, Build, Test, Deploy, and Maintain.
Two built-in subagents (`verifier`, edit-tool-restricted to report and save evidence only, and read-only `security-reviewer`) live under `plugins/sdlc/agents/`.
Scripts are split by role between TypeScript (`.ts` for cross-platform CLI `bin/friday-sdlc.ts`, visual diff `skills/build/scripts/visual-diff.ts`, and hook launcher/engine `dispatch/run.ts` + `dispatch/hook-engine.ts`), POSIX `sh` (`dispatch/write.sh`, `dispatch/mcp.sh`, `dispatch/session-start.sh`, the fourteen write gates, evals, and CI examples), and Bash (`dispatch/bash.sh` and the four bash command gates).
Each command drafts one artifact or runs one step, then stops for a human decision.
Pre-tool hooks enforce the stage gates, commit conventions, protected paths, early scope-drift notices, repository templates, a passing Check command before a push, no new lint or test suppressions, and production approvals.

## Things Claude gets wrong

The originator pastes four answers in the chat before `intent.md` exists.
A sentence that only claims the originator answered the questions still needs those four answers.
An agent edits only `plugins/sdlc/` and leaves the root files stale.
Next Friday maintainers own README.md, CLAUDE.md, package.json, CODE_OF_CONDUCT.md, CONTRIBUTING.md, SECURITY.md, and CHANGELOG.md.
The sdlc plugin maintainer owns `plugins/sdlc/`.

## Verifying your work

Run Test before you report a plugin change complete, and paste the output.
The run prints the eval count and the gates that blocked bad files.
When the test fails, fix the plugin rather than the check.
