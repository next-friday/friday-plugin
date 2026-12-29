<!-- sdlc-plugin:start. The update command replaces this block. Write your own text outside it. -->
## The sdlc plugin

This repository follows the `sdlc` plugin, version <version>.
The rules of the plugin are in `.claude/rules/sdlc/`. Claude Code loads them, and another agent reads them before it changes a file.
Write a rule of this repository in another file under `.claude/rules/`, because an update replaces the files in `.claude/rules/sdlc/`.
To update the plugin version, those rules, and this block together, a person runs `npx github:next-friday/friday-plugin update`.
<!-- sdlc-plugin:end -->
