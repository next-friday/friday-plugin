# Friday Plugins

Friday Plugins is the plugin marketplace from Next Friday.
It ships two plugins: `sdlc` as `sdlc@friday-plugins`, and `atelier` as `atelier@friday-plugins`.
The `sdlc` plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook), the [official PDF](https://assets.claude.com/5f640b0ae71b855ddd9989d43952da707f62866f.pdf), and the [Claude Academy course](https://academy.claude.com/courses/ai-native-sdlc-playbook) from Claude by Anthropic.
It covers six stages: Plan, Design, Build, Test, Deploy, and Maintain.
The `atelier` plugin turns photos or scene descriptions into oil paintings with locked prompts and four-gate visual checks.
The host is Claude Code.
This release is version 2.1.0.
The license is MIT.

## Plugins

- **sdlc.** Runs the AI-native software delivery skills and hooks under `sdlc@friday-plugins`. Read [plugins/sdlc/README.md](plugins/sdlc/README.md).
- **atelier.** Turns photos or scene descriptions into oil paintings with `/atelier:monet` under `atelier@friday-plugins`. Read [plugins/atelier/README.md](plugins/atelier/README.md).

## Start here

Pick your role:

- **Developers.** Follow [plugins/sdlc/docs/quickstart.md](plugins/sdlc/docs/quickstart.md) to open your first pull request with four commands (`/sdlc:intent`, `/sdlc:spec`, `/sdlc:plan`, `/sdlc:build`). Read [plugins/sdlc/docs/cheatsheet.md](plugins/sdlc/docs/cheatsheet.md) to pick a command or clear a hook block. Run `/sdlc:help` when you do not know the next command. Run `/sdlc:doubt` to red-team a plan before you code, or a diff before you merge.
- **Other editors and native Windows.** To install the skills for another editor, run `npx github:next-friday/friday-plugin init --ide cursor`. From a checkout, run `node bin/friday-sdlc.ts init --ide cursor --dir /path/to/your-app-repo`. The `--ide` value is `claude`, `cursor`, `windsurf`, `codex`, `copilot`, or `all`. `doctor` checks the setup of a repository. `update` moves a repository to the latest release, with its rules and its block in `CLAUDE.md`. `accept plan` records the acceptance of a `plan.md`. `grant` writes a short-lived ticket or release approval.
- **Tech leads and platform administrators.** Follow [plugins/sdlc/docs/install.md](plugins/sdlc/docs/install.md), run `/sdlc:install` to onboard a repository, and finish the organization controls in [plugins/sdlc/docs/organization.md](plugins/sdlc/docs/organization.md).
- **Full command reference.** Read [plugins/sdlc/README.md](plugins/sdlc/README.md) and [plugins/sdlc/docs/hooks.md](plugins/sdlc/docs/hooks.md).

To onboard a repository, run `/sdlc:install`. To start a new change, run `/sdlc:intent`.

## How human gates work

Each command ends at the human decision named for it.
A command can hold several decisions before it ends.
The originator corrects the intent draft.
The product owner merges the pull request of the intent to accept it, or closes the pull request.
Each policy owner decides on a concern in the spec.
The product owner merges the pull request of the spec to accept it, or closes the pull request.
The verifier subagent that `/sdlc:build` runs does not replace `/sdlc:review`.
`/sdlc:review` runs in a forked context with no history from the session that wrote the diff.

## Project governance

- [CONTRIBUTING.md](CONTRIBUTING.md) lists local checks, conventions, and pull request rules.
- [SECURITY.md](SECURITY.md) says how to report a vulnerability in private and what the hooks do not protect.
- [CHANGELOG.md](CHANGELOG.md) records the release history.
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) states community standards.
- [LICENSE](LICENSE) holds the MIT license.
