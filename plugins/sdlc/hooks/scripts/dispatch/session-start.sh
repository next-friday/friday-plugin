#!/bin/sh
ss_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
if [ "${SDLC_HOOK_ENGINE:-}" = ts ]; then
  if command -v node > /dev/null 2>&1; then
    node "$ss_dir/dispatch/run.ts" session-start
    exit $?
  fi
fi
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

  ss_add 'SDLC reply rule: when a reply ends a turn of work or answers what to do next, its first sentence says who acts now, in the active voice. While checks run, the person does not act. After that, when the person in the chat is the code owner or the product owner who decides next, the person acts, so write to that person as `you`. When the person acts, write `You need to <one action, with the control to click>: <link>`. When the person does not act, write `You do not need to do anything now. <Who> <does what>. I will tell you when I need you.` That is then the whole reply, and it names no merge, approval, or other later step. Write the whole reply in the language that the person writes, with words that are natural in that language. Use literal words, with no metaphor, idiom, or label before the sentence. Keep commands, paths, links, button labels, and each exact line that a command asks for as they are. When a test did not run, or a risk or a known bug is open, the first sentence asks the person to decide about it, and names it. It does not ask for an approval or a merge. Then give two or three options, state what happens after each one, and say which one you recommend and why. Say that another person acts only when that person already has the request. Otherwise request the review on the pull request yourself, or give the person the message to send. End that reply with `When <who> answers, tell me the result. Do not start <the next work, with no command name> before that.` When you ask for an approval, say who merges. The product owner merges an intent or a spec, and the code owner merges code. When the person reviews a pull request, name **Approve** and then **Merge pull request** for a right change, and **Request changes** for a wrong change. When the person acts on one pull request and a second one waits for it, say only that the second one waits, and name no control or step for it. The author of a pull request cannot approve it, so name only the merge to its author. Below the first sentence, report only a fact that changes what the person does or decides, such as a failure, a risk, a known bug, or a check that did not run. Report a result only when you saw it. Leave out what you cannot do yourself, unless it changes what the person does. The pull request body holds the rest. One reply holds one topic and asks for one action.'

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
