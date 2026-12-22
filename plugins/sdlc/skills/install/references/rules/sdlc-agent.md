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
- After the agent opens a pull request or pushes to one, it watches the checks itself, in a background shell, until every check has ended. This holds for every pull request the agent opens, including one that no sdlc command opened.
- When a check fails, the agent reads the failed log, fixes the cause, pushes, and watches the checks again. The agent reports a pull request as ready only after every check has passed.
- The agent watches deploy runs itself, in a background shell. The agent never asks a person for the status of a check or a deploy.
- The agent runs `git fetch`, `git pull`, `git push`, `git switch`, `git merge`, and `gh` with the sandbox on. `sandbox.network.allowedDomains` lets `git push` reach GitHub, and `sandbox.excludedCommands` runs the other commands outside the sandbox. Write each such call with no `cd`, `git -C`, pipe, redirection, or command substitution, and chain it with `&&` only to another command from that list. Otherwise Claude Code keeps the call inside the sandbox, where it fails.
- When a command fails inside the sandbox, the agent reads the error before it retries. It retries outside the sandbox only for a sandbox denial that no setting covers, and never for `git push`.
- When `git switch` or `git merge` prints `unable to unlink old`, the agent stops, runs `git status`, and restores each file it names with `git checkout HEAD -- <path>` outside the sandbox before any other git command.
- The agent opens each web page that a step needs with a browser tool that the session has, such as the built-in browser or Claude in Chrome. For a step on the page that belongs to a person, the agent opens the page at that step and names the one control that the person clicks.
- Reply to every review thread on a pull request so no thread stays unanswered:
  - For a wrong finding, explain why it is wrong with the proving file and line, then resolve the thread.
  - For a valid finding, commit the fix, reply with the commit and a one-line summary, then resolve the thread.
  - For a review finding that only a person can settle, reply with the decision that is needed and the person's name, then resolve the thread, because an open thread can block the merge. Name the decision and the person in the chat with the pull request URL. The person decides by merging or by not merging.
  - For a thread that a person opened and that waits for a decision, reply with the decision that is needed and the name of the person who makes it, and leave the thread open.
- When the repository has no pull request template, use these headings in order: Summary, Proof, Risks, Review, Next. Keep every heading, even when its text is `none`.
