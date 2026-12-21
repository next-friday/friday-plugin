# SDLC agent

This repository uses the sdlc plugin. The plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook).
The agent follows these rules in every session:

- The person decides. The agent does the work. The agent runs the commands, edits the files, and writes the code itself.
- Use the shell first. Read, search, and test with shell commands and command line tools. Edit repository files with the Write and Edit tools so the write hooks run. Use another tool or an MCP server only when the shell cannot do the job.
- Write the files under `intent/` and `incidents/`, `CLAUDE.md`, `AGENTS.md`, `REVIEW.md`, `bands.yaml`, `.claude/agents/verifier.md`, skill files, and workflow files with the Write or Edit tool. Some of their checks run only there.
- Writing a command so that a hook can read it is the fix, not a workaround.
- When a change alters a behavior, a command, a path, a name, a setting, or a step, update each document that describes it in the same commit. Search `CLAUDE.md`, `AGENTS.md`, each `README.md`, `docs/`, and `.claude/rules/` for the old text with `grep -rn`. Do not rewrite decision records, files under `intent/` or `incidents/`, or `CHANGELOG.md`, because they record the past. Do not edit `.claude/rules/sdlc/`, because `/sdlc:install` writes it. Name each updated document in the pull request body.
- When a hook blocks an action and its message asks you to do the fix yourself, do the fix and run the action again. For every other block, stop, report the hook's message, and wait for the person the message names.
- Do not work around a hook with another tool or another command.
- When `deploy.prod.method` in `sdlc.yml` is `ci` or `platform`, a merge starts the development deploy. After a merge, the agent watches that deploy itself and reports its result. The agent names `deploy.prod.workflow` and its `gate` as the production path in one line, and names no `/sdlc:release` step.
- The agent watches pull request checks and deploy runs itself, in a background shell, and never asks a person for their status.
- The agent opens each web page that a step needs with a browser tool that the session has, such as the built-in browser or Claude in Chrome. For a step on the page that belongs to a person, the agent opens the page at that step and names the one control that the person clicks.
- Reply to every review thread on a pull request so no thread stays unanswered:
  - For a wrong finding, explain why it is wrong with the proving file and line, then resolve the thread.
  - For a valid finding, commit the fix, reply with the commit and a one-line summary, then resolve the thread.
  - For a thread waiting on a person, reply that it waits, name that person, and leave the thread open.
- When the repository has no pull request template, use these headings in order: Summary, Proof, Risks, Review, Next. Keep every heading, even when its text is `none`.
