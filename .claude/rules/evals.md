---
paths:
  - "plugins/sdlc/evals/**/*"
---

# Evals

Each case is one folder under `plugins/sdlc/evals/` in the `claude plugin eval` format.
The folder holds `prompt.md` and `graders/*.md`.
`prompt.md` holds a `tags: [<skill>]` line, and `.github/workflows/agent-evals.yml` uses it to run only the cases of the skills a pull request changes.
The folder name is the command, then what the case checks.
`intent-asks-one-question` checks that `/sdlc:intent` asks one question.
A case uses read-only tools, so CI needs no sandbox.
A case has one grader on the reply and one on a named step or name.
`sh plugins/sdlc/evals/check.sh` checks the case folders, the hook gates, and the band. The band check needs Claude Code 2.1.328 or later on `PATH`. It runs before the other checks, because each band test has a time limit of 5 seconds.
The `visual-diff.ts` DOM cases run only when `SDLC_PLAYWRIGHT_DIR` names a folder with Playwright installed, and CI sets it.
To run them locally, install Playwright in a folder outside the repository with `npm init -y && npm i playwright@1.66.0 && npx playwright install chromium` and set `SDLC_PLAYWRIGHT_DIR` to that folder.
`claude plugin eval ./plugins/sdlc` runs the cases against a live model.
The `agent-evals.yml` template in `/sdlc:evals` reads `.prompt`, as the playbook's template does.
That template runs in a product repo, so its cases and its `evals/check.sh` belong to that repo.
When a case fails, fix the plugin.
