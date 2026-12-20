#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/plan-context.sh"
read_write_begin
repo_root "$path" || exit 0
trap 'rm -f "${accepted:-}"' EXIT
if ! git -C "$top" symbolic-ref -q HEAD > /dev/null && [ -d "$top/intent" ]; then
  rel=$(repo_relative "$path") || exit 0
  case "$rel" in intent/*.md) exit 0 ;; esac
  read_write_block "HEAD is detached in a repository with intent/ folders, so the hook cannot tell whether the plan is accepted." "Run \`git switch -c <slug>\` with a flat name, or switch to the branch of the change, then write the file."
fi
rel=$(repo_relative "$path") || exit 0
lrel=$(printf '%s' "$rel" | tr 'A-Z' 'a-z')
case "$lrel" in
  .github/workflows/artifact-status.yml|.github/workflows/auto-accept-status.yml)
    read_write_block "Version 1.0.16 retired $rel, because it fails the intent and spec pull requests whose merge accepts them." "Delete the file with \`git rm $rel\` and commit it. That commit needs no intent." "Stop editing the file. Delete it instead."
    ;;
  intent/*/evidence/*) ;;
  intent/*/*/*)
    flat_slug=$(printf '%s' "$rel" | sed -E 's#^intent/##; s#/[^/]+$##; s#/#-#g' | tr 'A-Z_' 'a-z-')
    read_write_block "Files under intent/ must live in one flat folder intent/<slug>/, not nested under $rel." "Write under \`intent/$flat_slug/\`. A branch such as feat/x maps to the folder intent/feat-x/." "Stop now. Show this message to the engineer."
    ;;
esac
case "$lbase" in
  intent.md|spec.md|plan.md)
    case "$lrel" in
      intent/*/intent.md|intent/*/spec.md|intent/*/plan.md)
        read_write_load
        trap 'rm -f "${accepted:-}" "$text_file" "$fixed_file" "$plain_a" "$plain_b"' EXIT
        acc_list=$(tr -d '\r' < "$text_file" | grep -Eai "$acceptance_line_re" || true)
        if [ -n "$acc_list" ]; then
          acc_old=$(mktemp)
          [ -f "$path" ] && tr -d '\r' < "$path" > "$acc_old"
          acc_added=$(printf '%s\n' "$acc_list" | grep -vxFf "$acc_old" || true)
          rm -f "$acc_old"
          [ -z "$acc_added" ] || read_write_block "The edit adds an acceptance line to $lbase. A person writes that line, not an agent." "Remove the acceptance line from this edit. Ask the person to write it and commit it outside this command." "Stop now. Tell the person that the acceptance line is theirs to write."
        fi
        ;;
    esac
    ;;
esac
if ! change_context "$dir"; then
  if { [ -d "$top/intent" ] || [ -d "$top/incidents" ]; } && ! incident_context "$dir"; then
    case "${branch:-}:$rel" in sdlc-install:.github/CODEOWNERS|sdlc-install:.github/PULL_REQUEST_TEMPLATE.md) exit 0 ;; esac
    case "$rel" in intent/*|incidents/*|sdlc.yml|CLAUDE.md|AGENTS.md|REVIEW.md|bands.yaml|.claude/rules/sdlc/*|.claude/skills/*|.claude/agents/*|evals/*|.github/workflows/agent-evals.yml) exit 0 ;; esac
    if [ -n "${branch:-}" ] && [ -f "$top/incidents/$branch.md" ]; then
      read_write_block "incidents/$branch.md exists on disk but is not committed in HEAD yet, so code waits for the incident commit." "Commit incidents/$branch.md first with \`git add incidents/$branch.md && git commit -m \"docs(incident): add lessons\"\`." "Stop now. Tell the engineer to commit the incident file."
    fi
    read_write_block "The branch $branch has no intent/$branch/plan.md, so code waits for an accepted plan." "Run /sdlc:plan on the branch. Run /sdlc:intent first only for a new product capability. An incident fix has incidents/$branch.md instead." "Stop. Give the person the command /sdlc:plan, or /sdlc:intent for a new product capability."
  fi
  exit 0
fi
rel=$(repo_relative "$path") || exit 0
lrel=$(printf '%s' "$rel" | tr 'A-Z' 'a-z')
case "$rel" in "$change/"*.md|bands.yaml) exit 0 ;; esac
if accepted_plan; then
  case "$lbase" in
    intent.md|spec.md|plan.md|claude.md|agents.md|skill.md|verifier.md|review.md|agent-evals.yml|bands.yaml) exit 0 ;;
  esac
  case "$lrel" in
    incidents/*.md|*/incidents/*.md|"$(printf '%s' "$change" | tr 'A-Z' 'a-z')"/evidence/*) exit 0 ;;
  esac
  pf_plan="$top/$change/plan.md"
  [ -f "$pf_plan" ] || pf_plan=$accepted
  if ! plan_lists "$rel" "$pf_plan" && ! plan_lists "$rel" "$accepted"; then
    jq -n --arg msg "Scope drift notice: $rel is not listed under ## Files that change in $change/plan.md. Confirm with the engineer and add $rel to $change/plan.md before committing, or keep edits within the listed files." '{hookSpecificOutput:{hookEventName:"PreToolUse", permissionDecision:"allow", additionalContext:$msg}}'
  fi
  exit 0
fi
read_write_block "$change has no accepted plan, so code waits for the plan. $change/plan.md has no committed Accepted by line." "Run /sdlc:plan. The engineer accepts the plan, and the engineer commits the Accepted by line." "Stop now. Tell the person that the change waits for an accepted plan."
