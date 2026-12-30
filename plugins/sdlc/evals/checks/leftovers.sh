LO="$TMP/leftovers"
mkdir -p "$LO/bin"
LO=$(cd "$LO" && pwd -P)
R="$LO/repo"
git init -q -b main "$R"
mkdir -p "$R/intent"
touch "$R/intent/.keep"
lo_commit() { git -C "$1" add -A && git -C "$1" -c user.name=eval -c user.email=eval@example.com commit -q --allow-empty -m "chore(eval): $2"; }
lo_commit "$R" seed
for lo_name in merged ahead tree dirty busy; do
  git -C "$R" switch -q -c "$lo_name" main
  lo_commit "$R" "$lo_name"
done
git -C "$R" switch -q -c active main
lo_commit "$R" active
lo_sha() { git -C "$R" rev-parse "$1"; }
{
  for lo_name in merged ahead tree dirty busy active main; do echo "$lo_name $(lo_sha "$lo_name") 7"; done
} > "$LO/merged"
git -C "$R" switch -q ahead
lo_commit "$R" "more work"
GIT_COMMITTER_DATE='2026-01-01T00:00:00Z' git -C "$R" -c user.name=eval -c user.email=eval@example.com commit -q --amend --allow-empty --no-edit --date '2026-01-01T00:00:00Z'
git -C "$R" switch -q active
for lo_name in tree dirty busy; do git -C "$R" worktree add -q "$LO/wt-$lo_name" "$lo_name"; done
echo draft > "$LO/wt-dirty/draft.txt"
printf '#!/bin/sh\necho call >> "%s/calls"\n[ ! -f "%s/offline" ] || exit 1\ncat "%s/merged"\n' "$LO" "$LO" "$LO" > "$LO/bin/gh"
chmod +x "$LO/bin/gh"
lo_run() { jq -nc --arg d "$1" '{cwd:$d,source:"startup"}' | PATH="$LO/bin:$PATH" bash "$HOOKS/process/leftovers.sh" > "$LO/out"; }
lo_has() { git -C "$R" rev-parse -q --verify "refs/heads/$1" > /dev/null; }

touch "$LO/offline"
lo_run "$R" || fail "The cleanup failed with no network"
[ ! -s "$LO/out" ] && lo_has merged && [ -d "$LO/wt-tree" ] || fail "The cleanup removed something with no answer from GitHub"
rm "$LO/offline"

(cd "$LO/wt-busy" && exec sleep 60) &
lo_pid=$!
lo_run "$R" || fail "The cleanup failed"
kill "$lo_pid" && wait "$lo_pid" 2> /dev/null || true
lo_note=$(jq -r '.hookSpecificOutput | select(.hookEventName == "SessionStart") | .additionalContext' "$LO/out")
for lo_name in merged tree; do
  ! lo_has "$lo_name" || fail "The cleanup kept the merged branch $lo_name"
  printf '%s' "$lo_note" | grep -F "$lo_name (#7)" > /dev/null || fail "The cleanup does not name the removed branch $lo_name: $lo_note"
done
[ ! -d "$LO/wt-tree" ] || fail "The cleanup kept the worktree of a merged branch"
for lo_name in ahead dirty busy active main; do
  lo_has "$lo_name" || fail "The cleanup removed the branch $lo_name"
done
[ -f "$LO/wt-dirty/draft.txt" ] || fail "The cleanup removed an uncommitted file"
[ -d "$LO/wt-busy" ] || fail "The cleanup removed a worktree that a process uses"
for lo_text in "$LO/wt-dirty" "$LO/wt-busy" "sleep (pid $lo_pid" 'ahead'; do
  printf '%s' "$lo_note" | grep -F "$lo_text" > /dev/null || fail "The cleanup does not name what it kept: $lo_text: $lo_note"
done
! printf '%s' "$lo_note" | grep -F 'active' > /dev/null || fail "The cleanup names the branch in use"

git init -q -b main "$LO/plain"
lo_commit "$LO/plain" seed
git -C "$LO/plain" branch merged
: > "$LO/calls"
lo_run "$LO/plain"
[ ! -s "$LO/out" ] && [ ! -s "$LO/calls" ] || fail "The cleanup ran in a repository without the workflow"
git init -q -b main "$LO/tidy"
mkdir "$LO/tidy/intent" && touch "$LO/tidy/intent/.keep"
lo_commit "$LO/tidy" seed
lo_run "$LO/tidy"
[ ! -s "$LO/calls" ] || fail "The cleanup called GitHub with no other branch to check"
