# plan.md

Path: `intent/<slug>/plan.md`.
The hook blocks the write when `spec.md` in the same folder is not on the default branch.
When the folder has no `spec.md`, the hook blocks the write when `intent.md` is not on the default branch.
The hook blocks the write when Files that change, Order of work, Risks, or Proof has no answer.
Name the files from the repo.
Under Risks, write what this change could break, which step is most risky, and which other options you chose not to take, with the engineer's corrections.
Under Proof, name the tests that prove the change.
A `Command:` line and a `Pass shows:` line are optional. `Pass shows:` states a result the agent can check without asking, for example `all tests in test_status.py pass`.
Use these lines in this order.

```markdown
# Plan: <name> (from intent.md and spec.md)

## Files that change

## Order of work

## Risks

## Proof

- Command: <one command>
- Pass shows: <a result the agent can check>
```
