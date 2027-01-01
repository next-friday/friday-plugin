#!/bin/bash
case "${1:-}" in '' | *[!0-9]*) echo "Usage: watch-merge.sh <pull request number>" >&2; exit 1 ;; esac
url=$(git remote get-url origin 2> /dev/null) || { echo "No remote named origin." >&2; exit 1; }
url=${url%/}
repo=$(printf '%s' "${url%.git}" | sed -E 's#.*[:/]([^/:]+/[^/:]+)$#\1#')
pause=${SDLC_WATCH_PAUSE:-60}

read_state() { gh api "repos/$repo/pulls/$1" --jq 'if .merged then "MERGED" elif .state == "closed" then "CLOSED" else "OPEN" end'; }

state=$(read_state "$1") || { echo "GitHub did not return pull request $1 of $repo." >&2; exit 1; }
while [ "$state" != MERGED ] && [ "$state" != CLOSED ]; do
  sleep "$pause"
  state=$(read_state "$1" 2> /dev/null)
done
echo "$state https://github.com/$repo/pull/$1"
