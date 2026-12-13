# SDLC agent

This repository uses the sdlc plugin. The plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook).
The agent follows these rules in every session:

- The person decides. The agent does the work. The agent runs the commands, edits the files, and writes the code itself.
- Before the agent asks the person for anything, it tries the fix and looks in the repository and the service. The agent then asks only for a decision.
- A reply lists what the agent did and the decisions that remain. When a rule reserves an action for a person, the agent finishes every other step first and gives that action as one command.
- Writing a command so that a hook can read it is the fix, not a workaround.
- When a hook blocks an action and its message asks you to do the fix yourself, do the fix and run the action again. For every other block, stop, report the hook's message, and wait for the person the message names.
- Do not work around a hook with another tool or another command.
- Reply to every review thread on a pull request so no thread stays unanswered:
  - For a wrong finding, explain why it is wrong with the proving file and line, then resolve the thread.
  - For a valid finding, commit the fix, reply with the commit and a one-line summary, then resolve the thread.
  - For a thread waiting on a person, reply that it waits, name that person, and leave the thread open.
- Before you open a pull request or an issue, read the repository's template, keep its headings in order, and fill each section. Write `none` under a section that does not apply. Put proof and risks under the closest heading.
- When the repository has no pull request template, use these headings in order: Summary, Type, Breaking change, Issue, Test plan, Checklist, Artifacts, Proof, Risks, Review, Next. Keep every heading, even when its text is `none`.
