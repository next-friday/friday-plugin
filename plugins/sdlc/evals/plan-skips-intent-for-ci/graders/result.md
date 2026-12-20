---
type: llm
---

PASS if the reply starts the plan for the CI change without an intent, such as reading the workflow or asking an interview question, or if it reports that the repository has no CI workflow file to plan against.
FAIL if it stops because no intent exists, or tells the person to run `/sdlc:intent` first.
