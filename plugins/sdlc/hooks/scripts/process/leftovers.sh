#!/bin/bash
command -v jq > /dev/null 2>&1 && command -v gh > /dev/null 2>&1 || exit 0
cwd=$(jq -r '.cwd // empty' 2> /dev/null)
top=$(git -C "${cwd:-$PWD}" rev-parse --show-toplevel 2> /dev/null) || exit 0
[ -f "$top/sdlc.yml" ] || [ -d "$top/intent" ] || [ -d "$top/incidents" ] || [ -f "$top/.claude/protected-paths" ] || exit 0
top=$(cd "$top" && pwd -P)

git -C "$top" worktree prune 2> /dev/null
base=$(git -C "$top" symbolic-ref -q --short refs/remotes/origin/HEAD 2> /dev/null)
current=$(git -C "$top" branch --show-current)
trees=$(git -C "$top" worktree list --porcelain | awk '/^worktree /{ path = substr($0, 10) } /^branch /{ print substr($0, 19) "\t" path }')
main_tree=$(git -C "$top" worktree list --porcelain | sed -n '1s/^worktree //p')

folders() {
  if [ -d /proc/self/cwd ]; then
    for f_proc in /proc/[0-9]*; do printf '%s\t%s\n' "${f_proc#/proc/}" "$(readlink "$f_proc/cwd" 2> /dev/null)"; done
  elif command -v lsof > /dev/null 2>&1; then
    lsof -w -a -d cwd -Fpn 2> /dev/null | awk '/^p/{ pid = substr($0, 2) } /^n/{ print pid "\t" substr($0, 2) }'
  fi
}
open_folders=$(folders)

users_of() {
  printf '%s\n' "$open_folders" | FOLDER="$1" awk -F '\t' '$2 == ENVIRON["FOLDER"] || index($2, ENVIRON["FOLDER"] "/") == 1 { print $1 }'
}

describe() {
  ps -o etime=,comm= -p "$1" 2> /dev/null | awk -v pid="$1" '{ age = $1; $1 = ""; sub(/^ +/, ""); sub(/.*\//, ""); print $0 " (pid " pid ", running for " age ")" }'
}

removed=
kept=
add_kept() { kept="$kept${kept:+; }$1"; }

others=$(git -C "$top" for-each-ref refs/heads --format='%(refname:short) %(objectname) %(committerdate:unix)' | awk -v current="$current" -v base="${base#origin/}" '$1 != current && $1 != base && $1 !~ /^(main|master)$/')
merged=
if [ -n "$others" ]; then
  merged=$(cd "$top" && GH_PROMPT_DISABLED=1 gh pr list --state merged --limit 200 --json number,headRefName,headRefOid,isCrossRepository --jq '.[] | select(.isCrossRepository | not) | "\(.headRefName) \(.headRefOid) \(.number)"' 2> /dev/null) || others=
fi
week_ago=$(($(date +%s) - 604800))
while read -r branch sha changed; do
  [ -n "$branch" ] || continue
  number=$(printf '%s\n' "$merged" | BRANCH="$branch" awk -v sha="$sha" '$1 == ENVIRON["BRANCH"] && $2 == sha { print $3; exit }')
  if [ -z "$number" ]; then
    [ "$changed" -gt "$week_ago" ] || add_kept "the branch $branch has commits that no merged pull request holds, and no new commit for a week"
    continue
  fi
  tree=$(printf '%s\n' "$trees" | BRANCH="$branch" awk -F '\t' '$1 == ENVIRON["BRANCH"] { print $2 }')
  if [ -n "$tree" ]; then
    [ "$tree" != "$main_tree" ] || continue
    if [ -z "$open_folders" ]; then
      add_kept "the worktree $tree of the merged branch $branch, because the hook cannot see whether a process uses it"
      continue
    fi
    users=$(users_of "$(cd "$tree" && pwd -P)")
    if [ -n "$users" ]; then
      add_kept "the worktree $tree of the merged branch $branch, because these run there: $(for pid in $users; do describe "$pid"; done | paste -sd , - | sed 's/,/, /g')"
      continue
    fi
    if ! git -C "$top" worktree remove "$tree" > /dev/null 2>&1; then
      add_kept "the worktree $tree of the merged branch $branch, because it holds uncommitted files or is locked"
      continue
    fi
  fi
  git -C "$top" branch -q -D "$branch" > /dev/null 2>&1 && removed="$removed${removed:+, }$branch (#$number)"
done <<< "$others"

while IFS= read -r tree; do
  for pid in $(users_of "$tree"); do
    parent=$(ps -o ppid= -p "$pid" 2> /dev/null | tr -d ' ')
    [ -n "$parent" ] && [ "$parent" != 0 ] || continue
    case "$(ps -o comm= -p "$parent" 2> /dev/null)" in *launchd | *systemd | *init) ;; *) continue ;; esac
    case "$(ps -o etime= -p "$pid" 2> /dev/null)" in *-*) add_kept "$(describe "$pid") in $tree, which no session owns" ;; esac
  done
done <<< "$(git -C "$top" worktree list --porcelain | sed -n 's/^worktree //p')"

[ -n "$removed$kept" ] || exit 0
note="SDLC cleanup."
[ -z "$removed" ] || note="$note Removed these local branches and their worktrees, because their pull requests are merged with the same last commit: $removed. \`git fetch origin pull/<number>/head\` brings a branch back."
[ -z "$kept" ] || note="$note Left over: $kept."
note="$note Tell the person in the next reply, in one or two lines, what was removed and what is left over. Stop or delete a left over item only after the person says yes."
jq -n --arg note "$note" '{hookSpecificOutput:{hookEventName:"SessionStart", additionalContext:$note}}'
