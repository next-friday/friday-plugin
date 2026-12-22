# Friday Plugins

Friday Plugins is the sdlc plugin from Next Friday.
It implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook), the [official PDF](https://assets.claude.com/5f640b0ae71b855ddd9989d43952da707f62866f.pdf), and the [Claude Academy course](https://academy.claude.com/courses/ai-native-sdlc-playbook) from Claude by Anthropic across six stages: Plan, Design, Build, Test, Deploy, and Maintain.
The host is Claude Code.
This release is version 1.0.28.
The license is MIT.

## Start here

Pick your role:

- **Developers.** Follow [plugins/sdlc/docs/quickstart.md](plugins/sdlc/docs/quickstart.md) to ship your first pull request with four commands (`/sdlc:intent`, `/sdlc:spec`, `/sdlc:plan`, `/sdlc:build`). Bookmark [plugins/sdlc/docs/cheatsheet.md](plugins/sdlc/docs/cheatsheet.md), run `/sdlc:help` when stuck, and run `/sdlc:doubt` to red-team a plan or diff before coding or merging.
- **Other editors and native Windows.** To install the skills for another editor, run `npx github:next-friday/friday-plugin init --ide cursor`. From a checkout, run `node bin/friday-sdlc.ts init --ide cursor --dir /path/to/your-app-repo`. The `--ide` value is `claude`, `cursor`, `windsurf`, `codex`, `copilot`, or `all`. `doctor` checks the setup. `accept` and `grant` run on macOS, Linux, and Windows PowerShell.
- **Tech leads and platform administrators.** Follow [plugins/sdlc/docs/install.md](plugins/sdlc/docs/install.md), run `/sdlc:install` to onboard a repository, and finish the organization controls in [plugins/sdlc/docs/organization.md](plugins/sdlc/docs/organization.md).
- **Full command reference.** Read [plugins/sdlc/README.md](plugins/sdlc/README.md) and [plugins/sdlc/docs/hooks.md](plugins/sdlc/docs/hooks.md).

## How human gates work

Each command ends at the human decision named for it.
A command can hold several decisions before it ends.
The originator corrects the intent draft.
The product owner merges the pull request of the intent to accept it, or closes the pull request.
Each policy owner decides on a concern in the spec.
The product owner merges the pull request of the spec to accept it, or closes the pull request.
A fresh-context verifier subagent is not the review session.
`/sdlc:review` runs in a forked fresh context with no history from the diff author's session.
The onboarding command for a repository is `/sdlc:install`.
The first command for a new change is `/sdlc:intent`.

## Project governance

- [CONTRIBUTING.md](CONTRIBUTING.md) lists local checks, conventions, and pull request rules.
- [SECURITY.md](SECURITY.md) states private vulnerability reporting and the security boundary.
- [CHANGELOG.md](CHANGELOG.md) records the release history.
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) states community standards.
- [LICENSE](LICENSE) holds the MIT license.
