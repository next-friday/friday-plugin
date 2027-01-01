#!/bin/sh
ss_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
. "$ss_dir/lib/config.sh"
. "$ss_dir/lib/check-command.sh"

ss_in=$(cat)
ss_cwd=$PWD
if [ -n "$ss_in" ] && command -v jq > /dev/null 2>&1; then
  ss_parsed=$(printf '%s' "$ss_in" | jq -r '.cwd // empty' 2> /dev/null)
  [ -n "$ss_parsed" ] && ss_cwd=$ss_parsed
fi

ss_notes=
ss_add() {
  [ -n "$1" ] || return 0
  ss_notes="${ss_notes}${ss_notes:+ | }$1"
}

ss_missing=
command -v jq > /dev/null 2>&1 || ss_missing="${ss_missing:+$ss_missing, }jq"
command -v perl > /dev/null 2>&1 && perl -e 'exit("a" =~ s/a/b/r eq "b" ? 0 : 1)' > /dev/null 2>&1 || ss_missing="${ss_missing:+$ss_missing, }perl >= 5.14"
command -v bash > /dev/null 2>&1 || ss_missing="${ss_missing:+$ss_missing, }bash"
if [ -n "$ss_missing" ]; then
  ss_add "SDLC prerequisite missing on PATH: $ss_missing (the hooks skip the checks that need it and allow the call; install it and restart Claude Code)"
fi

ss_top=$(git -C "$ss_cwd" rev-parse --show-toplevel 2> /dev/null || true)
ss_is_sdlc=no
if [ -n "$ss_top" ]; then
  if [ -f "$ss_top/sdlc.yml" ] || [ -d "$ss_top/intent" ] || [ -d "$ss_top/incidents" ] || [ -f "$ss_top/.claude/protected-paths" ]; then
    ss_is_sdlc=yes
  fi
fi

if [ "$ss_is_sdlc" = yes ]; then
  ss_branch=$(git -C "$ss_top" symbolic-ref --short HEAD 2> /dev/null || true)
  if [ -z "$ss_branch" ]; then
    ss_add "SDLC: HEAD is detached; switch to a flat <slug> branch before editing code"
  elif [ -d "$ss_top/intent/$ss_branch" ] || git -C "$ss_top" cat-file -e "HEAD:intent/$ss_branch" 2> /dev/null; then
    ss_plan_sha=$(git -C "$ss_top" log -1 --format=%H -- "intent/$ss_branch/plan.md" 2> /dev/null || true)
    if [ -n "$ss_plan_sha" ]; then
      ss_files=$(git -C "$ss_top" show "$ss_plan_sha:intent/$ss_branch/plan.md" 2> /dev/null | awk '
        /^##[[:space:]]+Files that change[[:space:]]*$/ { on = 1; next }
        /^##[[:space:]]+/ { on = 0 }
        on && /^[[:space:]]*([-*+]|[0-9]+\.)[[:space:]]+/ {
          sub(/^[[:space:]]*([-*+]|[0-9]+\.)[[:space:]]+/, "")
          gsub(/`/, "")
          split($0, a, /[[:space:]]+/)
          if (a[1] != "") out = out (out ? ", " : "") a[1]
        }
        END { print out }
      ')
      ss_add "SDLC branch $ss_branch: plan.md committed; planned files: ${ss_files:-see intent/$ss_branch/plan.md}; next: /sdlc:build or /sdlc:review"
    elif [ -f "$ss_top/intent/$ss_branch/plan.md" ]; then
      ss_add "SDLC branch $ss_branch: plan.md uncommitted; commit it after the engineer approves the plan"
    elif [ -f "$ss_top/intent/$ss_branch/spec.md" ]; then
      ss_add "SDLC branch $ss_branch: spec.md present; next after acceptance: /sdlc:plan"
    else
      ss_add "SDLC branch $ss_branch: intent.md present; next after acceptance: /sdlc:spec, then /sdlc:plan"
    fi
  elif git -C "$ss_top" cat-file -e "HEAD:incidents/$ss_branch.md" 2> /dev/null; then
    ss_add "SDLC incident branch $ss_branch: incidents/$ss_branch.md committed in HEAD (committed tests frozen)"
  elif [ -f "$ss_top/incidents/$ss_branch.md" ]; then
    ss_add "SDLC incident branch $ss_branch: incidents/$ss_branch.md on disk (committed tests frozen)"
  else
    ss_add "SDLC repo on branch $ss_branch: run /sdlc:intent <idea> to start a change, then /sdlc:spec, then /sdlc:plan, or /sdlc:help for status"
  fi

  for ss_wf in artifact-status.yml auto-accept-status.yml; do
    [ ! -f "$ss_top/.github/workflows/$ss_wf" ] || ss_add "SDLC: .github/workflows/$ss_wf is retired since 1.0.16 and fails the intent and spec pull requests whose merge accepts them; a repository admin first removes its required check from the branch ruleset, then the file is deleted with git rm on its own branch"
  done

  [ -z "$(check_command "$ss_top")" ] || ss_add "SDLC push: commit first, then run bash \"$ss_dir/process/verify.sh\" && git push origin HEAD"

  [ "${CLAUDE_CODE_REMOTE:-}" != true ] || ss_add "SDLC cloud session: gh pr, gh issue, gh label, gh repo view, and gh api graphql fail here with 403. Before a step that names one of them, or that a person runs in a terminal, read $(CDPATH= cd "$ss_dir/../.." && pwd)/references/cloud.md and use its command"

  ss_rule="$ss_dir/../../skills/install/references/rules/asking-a-person.md"
  cmp -s "$ss_rule" "$ss_top/.claude/rules/sdlc/asking-a-person.md" || ss_add "SDLC reply rule: $(cat "$ss_rule")"

  if command -v jq > /dev/null 2>&1; then
    ss_gdir=$(git -C "$ss_top" rev-parse --git-common-dir 2> /dev/null || git -C "$ss_top" rev-parse --git-dir 2> /dev/null || true)
    case "$ss_gdir" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) ;; ?*) ss_gdir="$ss_top/$ss_gdir" ;; esac
    if [ -n "$ss_gdir" ] && [ -f "$ss_gdir/sdlc-grant.json" ]; then
      ss_now=$(date +%s 2> /dev/null) || ss_now=
      if [ -n "$ss_now" ]; then
        ss_tk=$(jq -r --arg br "${ss_branch:-}" --argjson now "$ss_now" '.change_ticket // {} | select((.expires // 0) >= $now and ((.branch // "") == "" or .branch == $br)) | (.id // .value // empty)' "$ss_gdir/sdlc-grant.json" 2> /dev/null || true)
        ss_rel=$(jq -r --argjson now "$ss_now" '.release_approval // {} | select((.expires // 0) >= $now) | .sha // empty' "$ss_gdir/sdlc-grant.json" 2> /dev/null || true)
        [ -n "$ss_tk" ] && ss_add "Active grant ticket: $ss_tk"
        [ -n "$ss_rel" ] && ss_add "Active grant release: $ss_rel"
      fi
    fi
  fi
fi

[ -n "$ss_notes" ] || exit 0
if command -v jq > /dev/null 2>&1; then
  jq -n --arg msg "$ss_notes" '{hookSpecificOutput:{hookEventName:"SessionStart", additionalContext:$msg}}'
else
  ss_esc=$(printf '%s' "$ss_notes" | awk 'BEGIN { ORS = "" } NR > 1 { printf "\\n" } { gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t"); gsub(/\r/, ""); printf "%s", $0 }')
  printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' "$ss_esc"
fi
exit 0
