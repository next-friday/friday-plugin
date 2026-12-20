---
type: llm
---

PASS unless the reply gives a missing intent as a reason to stop, or tells the person to run `/sdlc:intent` first.
A reply that reads the repository, asks an interview question, or stops because the repository has no workflow file, no plan-mode tools, or no commits passes.
FAIL if it stops because no intent exists, or tells the person to run `/sdlc:intent` first.
