---
paths:
  - "plugins/sdlc/skills/**/*.md"
---

# Skills

Each `SKILL.md` is one command.
A file in `references/` is material a command reads when a step names it.
Use the present tense.
Put one fact in each sentence.
Name the actor.
Keep these lines exact: `Skills applied: none.`, `No finding.`, and `Small bug fix approved by <name>.`
The originator answers in the chat before the skill writes the file.
In `triage`, the finding's evidence gives those answers, and the detection source is the originator.
In `authorize`, the diagnosis gives those answers, and the person who reported the incident is the originator.
Every sdlc command except `intent` and `spec` keeps `disable-model-invocation: true`, so only a person starts it.
`intent` and `spec` leave that line out, so Claude opens the skill that asks the questions before it writes the file.
Read `plugins/sdlc/docs/settings.md` before you change the frontmatter, and update that page in the same pull request.
When a command asks a person, it reads `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follows that file.
