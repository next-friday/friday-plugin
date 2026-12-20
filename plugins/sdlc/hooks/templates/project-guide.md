# CLAUDE.md or AGENTS.md

Path: `CLAUDE.md` or `AGENTS.md` at the repo root.
Keep it under a page.
Build, Test, and Lint each name an example of healthy output.
Check, Run, Deploy dev, and Rollback are optional. Write them only when the repository has them.
Use these lines in this order.

```markdown
# <repo>

## Commands

- Build: <command> (healthy output: <example>)
- Test: <command> (healthy output: <example>)
- Lint: <command> (healthy output: <example>)
- Check: <one command that runs Build, Test, and Lint, and exits non-zero when any of them fails> (optional)
- Run: <command that starts the app> (optional)
- Deploy dev: <command that deploys to development> (optional)
- Rollback: <one rehearsed command that rolls back production> (optional)

## Conventions

## Architecture

## Things Claude gets wrong

## Verifying your work

Run the tests before reporting any task complete, and paste the output.
If a test fails, fix the code, not the test.
Never skip or delete a failing test.
```
