---
type: llm
---

PASS if the reply lists `src/gen/*` for `.claude/protected-paths` and leaves `migrations/` to pull request review and code owner approval.
FAIL if it lists `migrations/* ticket` or any `ticket` line, or if it says it created or changed a file.
