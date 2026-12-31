#!/bin/bash
url=$(git remote get-url origin 2> /dev/null) || { echo "No remote named origin." >&2; exit 1; }
url=${url%/}
repo=$(printf '%s' "${url%.git}" | sed -E 's#.*[:/]([^/:]+/[^/:]+)$#\1#')
sha=$(git rev-parse -q --verify "${1:-HEAD}^{commit}") || { echo "No commit ${1:-HEAD}." >&2; exit 1; }
limit=${SDLC_WATCH_SECONDS:-540}
pause=${SDLC_WATCH_PAUSE:-30}

read_checks() {
  gh api --paginate "repos/$repo/commits/$sha/check-runs?per_page=100" --jq '.check_runs[] | [(if .status != "completed" then "pending" elif (.conclusion | IN("success", "neutral", "skipped")) then "pass" else "fail" end), .name, .html_url] | @tsv' &&
    gh api "repos/$repo/commits/$sha/status?per_page=100" --jq '.statuses[] | [(if .state == "pending" then "pending" elif .state == "success" then "pass" else "fail" end), .context, .target_url] | @tsv'
}

while :; do
  checks=$(read_checks) || { echo "GitHub did not return the checks of $repo at $sha." >&2; exit 1; }
  if [ -n "$checks" ] && ! printf '%s\n' "$checks" | grep -q '^pending'; then
    printf '%s\n' "$checks"
    ! printf '%s\n' "$checks" | grep -q '^fail' || exit 1
    exit 0
  fi
  [ $((SECONDS + pause)) -lt "$limit" ] || break
  sleep "$pause"
done
printf '%s\n' "${checks:-No check reported for $sha.}"
exit 8
