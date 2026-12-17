---
name: install
description: Checks a repository's sdlc setup, writes sdlc.yml in setup mode, and routes remaining gaps to their owners.
argument-hint: "[check|setup]"
disable-model-invocation: true
---

Check this repo's sdlc setup, and follow `references/playbook.md` in this skill folder.
The playbook names the modes, the steps, and the actions the agent never takes.
The code owner approves `sdlc.yml` in pull-request review.
The reply lists what the customer must do, and who does each duty, from `references/customer.md`.
The reply also says which person clears each hook block, so an engineer does not stop on a block.
Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.
When `${CLAUDE_PLUGIN_ROOT}` is not set, the plugin-root folders `examples/` and `hooks/templates/` are absent. Skip the optional-rules question. For each file that needs one of those folders, report the file as missing and tell the engineer to install the `sdlc@friday-plugins` plugin and run `/sdlc:install setup` again.

Write every artifact in English.
Put one fact in each sentence.
Use the present tense.
Name the actor.

- **Role:** engineer who sets up the repo, then the code owner.
- **Artifact:** `sdlc.yml`, the inventory of the repo, and the pull request.
- **Waiting:** the code owner, until they approve the pull request.
