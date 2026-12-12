---
paths:
  - "plugins/sdlc/evals/**/*"
---

# Evals

Each case is one JSON file under `plugins/sdlc/evals/cases/` with `skills`, `query`, `files`, and `expected_behavior`.
The file name is the command, then what the case checks.
`plan-asks-one-question.json` checks that `/sdlc:plan` asks one question.
A write case pastes the interview answers into `query`.
An ask case expects one question through the question UI in that turn.
The later questions belong to later turns.
`sh plugins/sdlc/evals/check.sh` checks JSON shape and hook gates.
The runner does not score `expected_behavior`. Those strings guide the next model run.
The `agent-evals.yml` template in `/sdlc:evals` reads `.prompt`, as the playbook's template does.
That template runs in a product repo, so its cases and its `evals/check.sh` belong to that repo.
When a case fails, fix the plugin.
When an answer is missing, edit `query`.
