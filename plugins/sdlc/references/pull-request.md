# Pull request body

The command that opens the pull request writes the body.
A repository template wins: when the repository has a pull request template, keep that template's headings and order, and put the facts below under the closest heading.
Use the shape below only when the repository has no pull request template.
Use these five headings in this order, and keep every heading even when its text is `none`.
The title is `type(scope): subject`. The type is one of the types in the commit header list in `docs/hooks.md`. When `${CLAUDE_PLUGIN_ROOT}` is not set, the type is one of `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, or `wip`.
Write one fact in each sentence. Name the actor.
The author writes the body to a new file with the Write tool, and passes `gh pr create --body-file <path>`. The hook blocks `--body` and a heredoc when the repository has a template.
The author commits every file of the change before the push or the pull request. The author runs `git commit` in its own call, and never chains it with a push.
When the repository has a Check command, the hook blocks `git push` and `gh pr create` until `process/verify.sh` records a pass for the committed tree.
The author pushes with `bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/process/verify.sh" && git push origin HEAD`. The session note names the same path. When `${CLAUDE_PLUGIN_ROOT}` is not set, the author runs the Check command from `CLAUDE.md` or `AGENTS.md`, then `git push origin HEAD`.
The author opens the pull request with `bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/process/verify.sh"` in one call, then `gh pr create --body-file <path> --label <label>` in the next call.
The author picks the label from the title type: `feat` is `enhancement`, `fix` is `bug`, `docs` is `documentation`, and a `deps` scope is `dependencies`.
The author runs `gh label list` first, and passes only a label that the repository has. When none matches, the author leaves out `--label`.
The author runs `git push` inside the sandbox. `git push origin HEAD` writes nothing to `.git/config`, so the sandbox lets it through. When the push fails inside the sandbox, the author stops and shows the error to the engineer.
The author runs each `gh` command alone in its own call, with no `cd`, `&&`, pipe, redirection, or command substitution. `sandbox.excludedCommands` lists `gh *`, and Claude Code keeps a call with one of those shapes inside the sandbox, where `gh` fails TLS verification on macOS. `sdlc-agent.md` in `.claude/rules/sdlc/` holds the same sandbox rules for work outside an sdlc command.
When a gate blocks the push, the author reads the hook message and follows its `Fix:` line.

## Summary

State what changed and why.
Name the record ID from the intent or spec title, or write `none`.
Name each file of the change folder: `intent/<slug>/intent.md`, `spec.md`, and `plan.md`, or write `none`.

## Proof

Name the command from the Proof section of `plan.md` for a change with a plan.
For an intent or spec pull request, take the proof from `spec.md`.
Give its exit code and its last line of output.
Write `not run` when the command has not run.

## Risks

List each risk from the Risks section of `plan.md` for a change with a plan.
For an intent or spec pull request, list each risk from `spec.md`.
State a breaking change here.
Write `none` when the source names no risk.

## Review

Name the verifier that checked the change, or write `not run`.
Name each skill that the change applies, or write `none`.

## Next

Name the person who decides next.
Name the command for the next step.

For a pull request from `/sdlc:authorize`, use the same headings.
Under Summary, state what the incident was, what the fix does, and name `incidents/<slug>.md` with the name of the person who authorized the action.
Under Risks, list each risk from `incidents/<slug>.md`.
