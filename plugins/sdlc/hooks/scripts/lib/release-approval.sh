release_approval() {
  ra=$(printf '%s' "${RELEASE_APPROVAL:-}" | tr 'A-F' 'a-f')
  if [ -z "$ra" ] && command -v jq > /dev/null 2>&1; then
    ra_gitdir=$(git -C "$1" rev-parse --git-common-dir 2> /dev/null || git -C "$1" rev-parse --git-dir 2> /dev/null || true)
    case "$ra_gitdir" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) ;; ?*) ra_gitdir="$1/$ra_gitdir" ;; esac
    if [ -n "$ra_gitdir" ] && [ -f "$ra_gitdir/sdlc-grant.json" ]; then
      ra_now=$(date +%s 2> /dev/null) || ra_now=
      if [ -n "$ra_now" ]; then
        ra=$(jq -r --argjson now "$ra_now" '
          .release_approval // {} |
          select((.expires // 0) >= $now) |
          .sha // empty
        ' "$ra_gitdir/sdlc-grant.json" 2> /dev/null | tr 'A-F' 'a-f')
      fi
    fi
  fi
  printf '%s' "$ra"
}

release_approval_fix() {
  printf '%s' "Allow it only when the release manager, or the incident commander during an incident, approves ${1:-this commit} for production. Otherwise deny it. A RELEASE_APPROVAL that names the commit, or \`npx github:next-friday/friday-plugin grant release <sha>\`, skips this question."
}
