---
paths:
  - "**/*.ts"
  - "**/*.tsx"
  - "**/*.js"
  - "**/*.jsx"
---

# Structured logging

Application code logs through the stack's logging library or the framework's logger instead of `console.*`. Write each record as structured fields with a message. A command-line tool writes its user-facing output to stdout and stderr, and that output is not a log.
