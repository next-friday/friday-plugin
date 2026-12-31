# Pull request body

The command that opens the pull request writes the body.
When `CLAUDE_CODE_REMOTE` is `true`, the author reads `${CLAUDE_PLUGIN_ROOT}/references/cloud.md` first. Its commands replace the `gh` commands below.
A repository template wins: when the repository has a pull request template, keep that template's headings and order, and put the facts below under the closest heading. When that template has no `## Known bugs` heading, add the heading after the last one.
Use the shape below only when the repository has no pull request template.
Use these six headings in this order, and keep every heading even when its text is `none`.
The title is `type(scope): subject`. The type is one of the types in the commit header list in `docs/hooks.md`. When `${CLAUDE_PLUGIN_ROOT}` is not set, the type is one of `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, or `wip`.
When an issue asks for the change, the pull request that delivers the change closes it. The author writes `Closes #<number>` under the `Issue` heading of the template, or under Summary when the template has no such heading.
The author never writes `Part of #<number>` or `Refs #<number>` in its place, because GitHub leaves that issue open after the merge. Before the author leaves a part of the issue out, the author asks the engineer.
An intent, spec, or plan pull request does not deliver the change, so its author writes ``none. The code pull request for `#<number>` comes later.`` on its own line. The author leaves out the word `closes` there, because GitHub closes the issue on that word.
The author writes a plain `#<number>` only for the issue that the pull request closes. GitHub links each plain number, and a reader takes the linked issue as done. The author puts the number of every other issue in backticks, which GitHub does not link.
Write one fact in each sentence. Name the actor.
The author writes the body to a new file with the Write tool, and passes `gh pr create --body-file <path>`. The hook blocks `--body` and a heredoc when the repository has a template.
The author commits every file of the change before the push or the pull request. The author runs `git commit` in its own call, and never chains it with a push.
When the repository has a Check command, the hook blocks `git push` and `gh pr create` until `process/verify.sh` records a pass for the committed tree.
The author pushes with `bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/process/verify.sh" && git push origin HEAD`. The session note names the same path. When `${CLAUDE_PLUGIN_ROOT}` is not set, the author runs the Check command from `CLAUDE.md` or `AGENTS.md`, then `git push origin HEAD`.
The author opens the pull request with `bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/process/verify.sh"` in one call, then `gh pr create --body-file <path> --label <label>` in the next call.
The author picks the label from the title type: `feat` is `enhancement`, `fix` is `bug`, `docs` is `documentation`, and a `deps` scope is `dependencies`.
The author runs `gh label list` first, and passes only a label that the repository has. When none matches, the author leaves out `--label`.
When a gate blocks the push, the author reads the hook message and follows its `Fix:` line.

## Summary

State what changed and why.
Name the record ID from the intent or spec title, or write `none`.
Write the closing line of the issue, or write `none`.
Name each file of the change folder: `intent/<slug>/intent.md`, `spec.md`, and `plan.md`, or write `none`.
Write a `Docs:` line that names each document that the change updates. When it updates none, write `Docs: none` and the reason.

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

## Known bugs

List each bug that the author, the verifier, or a reviewer knows about and that this pull request does not fix.
Write `none` when no bug is known. Never leave this section empty.
For an open bug that the pull request causes or exposes, or that is on the same screen or in the same flow, write what fails and open the pull request as a draft. Write `Accepted by <name>` after the code owner accepts that bug.
For a bug elsewhere, name its issue number in backticks.

## Review

Name the verifier that checked the change, or write `not run`.
Name each skill that the change applies, or write `none`.

## Next

Name the person who decides next.
Name the command for the next step.

For a pull request from `/sdlc:authorize`, use the same headings.
Under Summary, state what the incident was, what the fix does, and name `incidents/<slug>.md` with the name of the person who authorized the action.
Under Risks, list each risk from `incidents/<slug>.md`.
