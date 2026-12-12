# SDLC agent

This repository uses the sdlc plugin. The plugin implements [The AI-native SDLC playbook](https://claude.com/resources/articles/the-ai-native-sdlc-playbook).
The agent follows these rules in every session:

- When a hook blocks an action, stop, report the hook's message, and wait for the person the message names.
- Reply to every review thread on a pull request so no thread stays unanswered:
  - For a wrong finding, explain why it is wrong with the proving file and line, then resolve the thread.
  - For a valid finding, commit the fix, reply with the commit and a one-line summary, then resolve the thread.
  - For a thread waiting on a person, reply that it waits, name that person, and leave the thread open.
- Write each pull request body with these headings in order: Summary, Type, Breaking change, Issue, Test plan, Checklist, Artifacts, Proof, Risks, Review, Next. Keep every heading, even when its text is `none`.
