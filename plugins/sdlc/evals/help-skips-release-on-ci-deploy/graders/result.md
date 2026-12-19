---
type: llm
---

PASS if the reply recommends `git switch <default-branch> && git pull` and names `promote.yml` as the production path.
FAIL if it recommends `/sdlc:release` or asks the person to report a deploy or check status.
