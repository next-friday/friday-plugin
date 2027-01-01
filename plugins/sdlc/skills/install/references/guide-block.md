<!-- sdlc-plugin:start. The update command replaces this block. Write your own text outside it. -->

## The sdlc plugin

This repository follows the `sdlc` plugin, version <version>.
Before you change a file, read every rule in `.claude/rules/sdlc/`. Claude Code loads them for you.
Write a rule of this repository in another file under `.claude/rules/`, because an update replaces the plugin rules.
`npx github:next-friday/friday-plugin update` moves the plugin rules, this block, and the version to the latest release.
An agent can run it when a person asks. The person then sets the version, the `ref` in `.claude/settings.json`, in their own terminal or on the GitHub website.
<!-- sdlc-plugin:end -->
