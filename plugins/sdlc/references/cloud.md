# Cloud sessions

This file applies when `CLAUDE_CODE_REMOTE` is `true`.
A Claude Code cloud session sends every GitHub request through a proxy.
The proxy answers a GraphQL request with 403, also when `GH_TOKEN` holds a real token.
`gh pr`, `gh issue`, `gh label`, `gh repo view`, and `gh api graphql` use GraphQL, so they fail.
When a command file or a reference names one of them, the agent uses the row below in its place.
The session has built-in GitHub tools. When they are not in the tool list, the agent finds them with `ToolSearch` and the word `github`.
The agent never asks the person to sign in, to add a token, or to run the `gh` command for it.

`<owner>/<repo>` comes from the last two parts of `git remote get-url origin`. The agent writes both names in each call, so that the call does not depend on the form of the `origin` URL.

| The step names | The agent uses |
| --- | --- |
| `gh auth status` | Nothing. The proxy signs in, so the agent takes `gh` as signed in. |
| `gh repo view` | `gh api repos/<owner>/<repo>`. The default branch is `.default_branch`. |
| `gh pr list --head <slug>` | `gh api 'repos/<owner>/<repo>/pulls?head=<owner>:<slug>&state=all'` |
| `gh pr list --state merged` | `gh api 'repos/<owner>/<repo>/pulls?state=closed&per_page=100'`. A merged pull request has a `merged_at` value. |
| `gh pr view <pr>` | `gh api repos/<owner>/<repo>/pulls/<pr>`. `.merged` and `.merged_at` replace the state `MERGED`, `.merge_commit_sha` replaces `mergeCommit`, `.base.ref` replaces `baseRefName`, and `.head.sha` replaces `headRefOid`. `.mergeable` is `false` for a conflict, and `null` while GitHub still computes it. |
| `gh pr view <pr> --comments` | `gh api --paginate repos/<owner>/<repo>/issues/<pr>/comments` and `gh api --paginate repos/<owner>/<repo>/pulls/<pr>/reviews` |
| `gh pr diff <pr>` | `gh api -H 'Accept: application/vnd.github.diff' repos/<owner>/<repo>/pulls/<pr>` |
| `gh pr checks <pr>`, with or without `--watch` | `bash "<plugin-root>/hooks/scripts/process/watch-checks.sh"`, as the next section says. |
| `gh pr comment <pr>` | `gh api repos/<owner>/<repo>/issues/<pr>/comments -F body=@<path>` |
| `gh pr create` | The built-in tool that creates a pull request, with the text of the body file as `body`. A draft sets `draft` to `true`. The hook checks this tool like `gh pr create`, so the agent never creates a pull request with `gh api`. |
| `gh pr edit` and `gh pr ready` | The built-in tool that updates a pull request. A ready pull request sets `draft` to `false`. |
| `gh label list` and `--label` | `gh api --paginate repos/<owner>/<repo>/labels --jq '.[].name'`, then `gh api repos/<owner>/<repo>/issues/<pr>/labels -f 'labels[]=<label>'` after the pull request exists. |
| `gh issue list --search` | The built-in tool that searches issues |
| `gh issue create` | The built-in tool that creates an issue |
| The `reviewThreads` query | The built-in tool that reads the review comments of a pull request. It gives the thread ID, the resolved state, and each comment. |
| The `resolveReviewThread` mutation | The built-in tool that resolves a review thread. When the session has no such tool, the agent replies on the thread and names the open thread in the chat, with its link. |

`gh run list`, `gh run view <run-id> --log-failed`, `gh run rerun`, and every REST call of `gh api` work. The agent adds `-R <owner>/<repo>` to each `gh run` command. These calls need the repository attached to the session. When one answers 403 with `GitHub access to this repository is not enabled for this session`, the agent attaches the repository with the tool `add_repo` and `access` set to `push`, then runs the call again.

## Watch the checks

The machine of a cloud session pauses after a few minutes with no activity, and a background command pauses with it.
The agent runs `bash "<plugin-root>/hooks/scripts/process/watch-checks.sh"` in the foreground, with a Bash timeout of 600000. It never uses `run_in_background` for it. `<plugin-root>` is the full path of the folder that holds `references/`. The agent writes the path out, because `CLAUDE_PLUGIN_ROOT` has no value in a Bash call.
The script reads the checks of `HEAD` and prints one line for each check.

- Exit code 0: every check passed.
- Exit code 1: a check failed, or GitHub gave no answer. The lines that start with `fail` name the failed checks.
- Exit code 8: a check still runs after 9 minutes, or no check started. The agent runs the script again. When no check starts in two runs, the agent says so and goes on.

The turn stays open while the checks run, so the agent does not write the waiting line of `pull-request-checks.md`.

## Grants

A cloud session has no terminal for the person, and a grant from a computer stays on that computer.
So nobody can run `friday-sdlc grant` for this session.
The person sets the approval in the cloud environment, from a browser or a phone:

1. The agent commits and pushes its work, because a new session starts from the pushed branch.
2. The agent gives the person the one line to add, alone in a code block: `CHANGE_TICKET=<id>` or `RELEASE_APPROVAL=<commit>`, with the full commit SHA.
3. The person opens the environment settings at [claude.ai/code](https://claude.ai/code), and adds the line under **Environment variables**.
4. The person starts a new session on the same repository and branch. An open session can keep the old values.
5. The person removes the line after the work, because the value stays for each later session of that environment.

Every person who uses the environment can read the value.
The agent never sets these variables itself.

## Files that a person changes

The hooks stop an agent that changes the `- Check:` line, `.claude/protected-paths`, or `.claude/settings.json`.
The person edits the file on the GitHub website, on the branch of the pull request, and commits it there.
The agent gives the link `https://github.com/<owner>/<repo>/edit/<branch>/<path>` and the exact line, alone in a code block.
After that commit, the agent runs `git pull --ff-only`.

## Move to a new plugin release

The plugin of a cloud session comes from the claude.ai account and follows the latest release. The repository files still need the update:

1. The agent runs `npx github:next-friday/friday-plugin update` on a new branch, and commits and pushes the files that it changes.
   When the command fails with a 403 for `next-friday/friday-plugin`, the agent attaches that repository with the tool `add_repo`, then runs it again.
2. The agent opens the pull request.
3. The command prints the old and the new `ref`. The person changes that value in `.claude/settings.json`, as the section above says.
