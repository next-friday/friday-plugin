# Contributing to Friday Plugins

Contributions follow the same rules and gates that this repository enforces on agent sessions.
By participating, you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Prerequisites

Install these tools locally before making changes:

- `node` (22.18 or newer, for native `.ts` execution and `npm run typecheck`)
- `sh` and `bash`
- `jq`
- `perl`
- `python3`
- `git`
- `gh` for pull request workflows
- Claude Code for interactive command testing

## Local development

Validate and test the plugin from the repository root:

```sh
sh plugins/sdlc/evals/check.sh
```

You can also install dev dependencies and run the typecheck, the build, and the same suite through npm:

```sh
npm ci
npm run check
```

`npm ci` installs a Husky `pre-push` hook. The hook runs `npm run check` one time for each committed tree.

Validate the plugin manifests and test commands in Claude Code:

```sh
claude plugin validate ./plugins/sdlc
claude plugin validate ./plugins/atelier
claude plugin validate .
claude --plugin-dir ./plugins/sdlc
claude --plugin-dir ./plugins/atelier
```

Export `ANTHROPIC_API_KEY`, then run a live behavioral eval suite against Claude:

```sh
claude plugin eval ./plugins/sdlc --ablation none --max-cost-usd 5
claude plugin eval ./plugins/atelier --ablation none --max-cost-usd 5
```

## Writing rules

Read [CLAUDE.md](CLAUDE.md) and the matching file under `.claude/rules/` before editing:

- Skills: [.claude/rules/skills.md](.claude/rules/skills.md)
- Hooks: [.claude/rules/hooks.md](.claude/rules/hooks.md)
- Evals: [.claude/rules/evals.md](.claude/rules/evals.md)
- Commit messages: [.claude/rules/commits.md](.claude/rules/commits.md)
- Pull requests: [.claude/rules/pull-requests.md](.claude/rules/pull-requests.md)

Follow these repository conventions:

- Write all skills, references, and documentation in the present tense, with one fact per sentence.
- Write no comments in `*.sh`, `*.awk`, or `*.ts` code files.
- Keep shared skill references in `plugins/sdlc/references/` and cite them with `${CLAUDE_PLUGIN_ROOT}/references/<file>.md`. Never duplicate shared references inside `plugins/sdlc/skills/*/references/`.
- Add or update an eval case under `plugins/sdlc/evals/` whenever you change a skill, shared reference, or hook.
- Keep all Markdown files passing the markdownlint rules in `plugins/sdlc/evals/checks/examples.sh`. Every code fence needs a language tag, lists and fences need surrounding blank lines, lines have no trailing spaces, and files end with one newline.

## Commit messages

Commits follow [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/) in the form `type(scope): subject`:

- Allowed types: `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, `wip`.
- Scope is required and lowercase.
- Subject is lowercase, present tense, 50 characters or fewer, with no trailing period and no `!` in the header.

## Pull requests

1. When a pull request changes a runtime plugin file, run `node scripts/version.ts bump patch`, `bump minor`, or `bump major`, then summarize the change in [CHANGELOG.md](CHANGELOG.md). CI (`check.yml`) blocks a runtime change without a higher version, because Claude Code caches a plugin by its version. A new feature takes `bump minor`, and a bug fix takes `bump patch`. CI also blocks a patch bump when a `feat` commit changes a runtime plugin file, or when the CHANGELOG entry of the new version has an `Added` section. CI cannot see a feature that you label `fix`.
2. Open your pull request using [.github/PULL_REQUEST_TEMPLATE.md](.github/PULL_REQUEST_TEMPLATE.md) and keep its headings in order.
3. Paste the output of the `pre-push` check in the pull request description.
4. Request a review from `@next-friday/maintainers`. The `protect-main` ruleset requires no approval while one maintainer makes up the organization. It requires resolved review threads and the `check` and `evals` checks on a branch that is up to date with `main`. Nobody pushes to `main` directly. A merge to `main` starts `.github/workflows/release.yml`, which tags `v<version>` and creates the GitHub Release.

These paths are the `sdlc` runtime plugin files:

- `plugins/sdlc/skills/`, `plugins/sdlc/agents/`, `plugins/sdlc/hooks/`, `plugins/sdlc/references/`, `plugins/sdlc/types/`, and `plugins/sdlc/examples/`
- `plugins/sdlc/package.json` and `plugins/sdlc/.claude-plugin/plugin.json`
- `bin/` and `types/`
- The root `package.json` and each root `tsconfig*.json`

The `atelier` plugin has its own SemVer in `plugins/atelier/.claude-plugin/plugin.json` and in `.claude-plugin/marketplace.json`.
When a pull request changes `plugins/atelier/skills/`, bump both files.

A `package.json` change that touches only `devDependencies` needs no bump.

The bump command writes the new version to every manifest and doc.
It also copies each action pin from `.github/workflows/` into the example workflows and the agent evals templates.
Dependabot keeps the pins in `.github/workflows/` current, so a Dependabot pull request changes no plugin file.
