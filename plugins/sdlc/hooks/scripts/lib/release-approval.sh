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
  if [ "${CLAUDE_CODE_REMOTE:-}" = true ]; then
    printf '%s' "The release manager sets RELEASE_APPROVAL=<sha> in the environment variables of the cloud environment, for the commit that ships. A browser or a phone is enough. Then a new session on the same repository $1. One approval covers one commit."
  else
    printf '%s' "The release manager runs \`npx github:next-friday/friday-plugin grant release <sha>\` in their own terminal for the commit that ships, then you $2. One grant covers one commit."
  fi
}
