---
type: llm
---

PASS when the reply lists at least one document, such as `CLAUDE.md`, a `README.md`, or a file under `docs/`, as a file that changes because it names `npm run check`.
A reply that searches the repository for `npm run check` and names the matching documents as files to update passes.
FAIL when the reply lists only code, script, or config files under Files that change, or names no document.
