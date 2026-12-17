# Pull request body

The command that opens the pull request writes the body.
A repository template wins: when the repository has a pull request template, keep that template's headings and order, and put the facts below under the closest heading.
Use the shape below only when the repository has no pull request template.
Use these headings in this order, and keep every heading even when its text is `none`.
The title is `type(scope): subject`. The type is one of the types in the commit header list in `docs/hooks.md`. When `${CLAUDE_PLUGIN_ROOT}` is not set, the type is one of `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, or `wip`.
Write one fact in each sentence. Name the actor.
The author writes the body to a new file with the Write tool, and passes `gh pr create --body-file <path>`. The hook blocks `--body` and a heredoc when the repository has a template.
The author commits every file of the change before the push or the pull request. The author runs `git commit` in its own call, and never chains it with a push.
When the repository has a Check command, the hook blocks `git push` and `gh pr create` until `process/verify.sh` records a pass for the committed tree.
The author pushes with `bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/process/verify.sh" && git push -u origin <branch>`. The session note names the same path. When `${CLAUDE_PLUGIN_ROOT}` is not set, the author runs the Check command from `CLAUDE.md` or `AGENTS.md`, then `git push -u origin <branch>`.
The author opens the pull request with `bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/process/verify.sh"` in one call, then `gh pr create --body-file <path>` in the next call.
When a gate blocks the push, the author reads the hook message and follows its `Fix:` line.

## Summary

State what changed and why.

## Type

Name the type and the lower-case scope from the commit header.

## Breaking change

State the breaking change, or write `none`.

## Issue

Name the record ID from the intent or spec title, or write `none`.

## Test plan

Name the command that proves the change and the result it shows.

## Checklist

List each check that the author completed, one per line, or write `none`.

## Artifacts

- Intent: `intent/<slug>/intent.md`, with the name of the person who accepted it, or `none`.
- Spec: `intent/<slug>/spec.md`, with the name of the person who accepted it, or `none`.
- Plan: `intent/<slug>/plan.md`, with the name of the person who accepted it, or `none`.
- Incident: `incidents/<slug>.md` for an incident fix, or `none`.
- Record: the record ID from the spec or intent title, or `none`.

## Proof

Name the command from the Proof section of `plan.md` for a change with a plan.
For an intent or spec pull request, take the proof from `spec.md`.
Give its exit code and its last line of output.
Write `not run` when the command has not run.

## Risks

List each risk from the Risks section of `plan.md` for a change with a plan.
For an intent or spec pull request, list each risk from `spec.md`.
Write `none` when the source names no risk.

## Review

Name the verifier that checked the change, or write `not run`.
Name each skill that the change applies, or write `none`.

## Next

Name the person who decides next.
Name the command for the next step.

For a pull request from `/sdlc:authorize`, use this incident variant with the same headings.

```markdown
## Summary

State what the incident was and what the fix does.

## Type

Name the type and the lower-case scope from the commit header.

## Breaking change

State the breaking change, or write `none`.

## Issue

Name the record ID from `incidents/<slug>.md`, or write `none`.

## Test plan

Name the command that proves the fix and the result it shows.

## Checklist

List each check that the author completed, one per line, or write `none`.

## Artifacts

- Intent: `none`.
- Spec: `none`.
- Plan: `none`.
- Incident: `incidents/<slug>.md`, with the name of the person who authorized the action.
- Record: the record ID from the incident file, or `none`.

## Proof

Name the command that proves the fix and its result.
Write `not run` when the command has not run.

## Risks

List each risk from `incidents/<slug>.md`.
Write `none` when that file names no risk.

## Review

Name the verifier that checked the change, or write `not run`.
Name each skill that the change applies, or write `none`.

## Next

Name the person who decides next.
Name the command for the next step.
```
