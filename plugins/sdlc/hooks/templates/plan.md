# plan.md

Path: `intent/<slug>/plan.md`.
The hook blocks the write when `spec.md` in the same folder is not on the default branch.
When the folder has no `spec.md`, the hook blocks the write, except for a small bug fix.
The title of a small bug fix is `# Plan: <name> (small bug fix)`. The commit hook asks a person to approve it, and both hooks block a path that `hooks/config/spec-required-paths.txt` matches.
The hook blocks the write when Files that change, Order of work, Risks, or Proof has no answer.
Name the files from the repo.
For a small bug fix, the first step under Order of work writes the test that fails. It also states the wrong behavior, the agreed behavior, and the reason that the test fails today.
Under Risks, write what this change could break, which step is most risky, and which other options you chose not to take, with the engineer's corrections.
Under Proof, name the tests that prove the change.
A `Command:` line and a `Pass shows:` line are optional. `Pass shows:` states a result the agent can check without asking, for example `all tests in test_status.py pass`.
When the proof or a step calls an API with a key that costs money, a `Cost:` line names the key, where the key comes from, the calls in one run, the highest number of runs, and the highest total cost.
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
