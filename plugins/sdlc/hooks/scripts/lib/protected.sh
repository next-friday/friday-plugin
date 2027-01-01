
pm_loaded=
pm_ticket_passed=

protected_load() {
  pm_loaded=$1
  pm_ticket_passed=
  pm_fold=no
  [ "$(git -C "$1" config --bool core.ignorecase 2> /dev/null)" = true ] && pm_fold=yes
  pm_rules=
  [ -f "$1/.claude/protected-paths" ] || return 0
  while IFS= read -r pm_raw; do
    pm_line=$(printf '%s' "$pm_raw" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+#.*$//')
    case "$pm_line" in ''|'#'*) continue ;; esac
    set -f
    set -- $pm_line
    set +f
    pm_glob=${1:-}
    pm_rule=$(printf '%s' "${2:-}" | tr 'A-Z' 'a-z')
    pm_one=${3:-}
    [ -n "$pm_glob" ] || continue
    [ "$pm_fold" = yes ] && pm_glob=$(printf '%s' "$pm_glob" | LC_ALL=C tr 'A-Z' 'a-z')
    pm_glob=${pm_glob#./}
    pm_glob=${pm_glob#/}
    [ -n "$pm_glob" ] || continue
    case "$pm_glob" in */) pm_glob="${pm_glob}*" ;; esac
    pm_rules="$pm_rules$pm_glob ${pm_rule:--} $pm_one
"
  done << EOF
$(tr -d '\r' < "$1/.claude/protected-paths")
EOF
}

protected_match() {
  protected_kind=
  protected_glob=
  protected_ticket_state=
  protected_ticket_re=
  pm_top=$1
  pm_rel=$2
  pm_lower=${3:-$(printf '%s' "$pm_rel" | LC_ALL=C tr 'A-Z' 'a-z')}
  if [ "$pm_lower" = .claude/protected-paths ]; then
    protected_kind=list
    return 0
  fi
  [ "$pm_loaded" = "$pm_top" ] || protected_load "$pm_top"
  [ -n "$pm_rules" ] || return 1
  [ "$pm_fold" = yes ] && pm_rel=$pm_lower
  pm_ticket=
  pm_res=
  while read -r pm_glob pm_rule pm_one; do
    [ -n "$pm_glob" ] || continue
    case "$pm_glob" in
      \*\*/?*)
        pm_sub=${pm_glob#\*\*/}
        case "$pm_rel" in $pm_sub|$pm_glob) ;; *) continue ;; esac
        ;;
      */\*\*/?*)
        pm_head=${pm_glob%%/\*\*/*}
        pm_tail=${pm_glob#*/\*\*/}
        case "$pm_rel" in $pm_head/$pm_tail|$pm_head/*/$pm_tail|$pm_glob) ;; *) continue ;; esac
        ;;
      *)
        case "$pm_rel" in $pm_glob) ;; *) continue ;; esac
        ;;
    esac
    if [ "$pm_rule" = ticket ]; then
      pm_ticket=$pm_glob
      [ -n "$pm_one" ] || pm_one='[A-Za-z]{2,}[A-Za-z0-9]*-?[0-9]+'
      pm_res="$pm_res$pm_one
"
      continue
    fi
    protected_kind=block
    protected_glob=$pm_glob
    return 0
  done << EOF
$pm_rules
EOF
  [ -n "$pm_ticket" ] || return 1
  [ "$pm_res" != "$pm_ticket_passed" ] || return 1
  pm_id=$(printf '%s' "${CHANGE_TICKET:-}" | tr '\n\r\t' '   ' | sed -E 's/^ +//; s/ +$//')
  if [ -z "$pm_id" ] && command -v jq > /dev/null 2>&1; then
    pm_gitdir=$(git -C "$pm_top" rev-parse --git-common-dir 2> /dev/null || git -C "$pm_top" rev-parse --git-dir 2> /dev/null || true)
    case "$pm_gitdir" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) ;; ?*) pm_gitdir="$pm_top/$pm_gitdir" ;; esac
    if [ -n "$pm_gitdir" ] && [ -f "$pm_gitdir/sdlc-grant.json" ]; then
      pm_branch=$(git -C "$pm_top" symbolic-ref --short HEAD 2> /dev/null || true)
      pm_now=$(date +%s 2> /dev/null) || pm_now=
      if [ -n "$pm_now" ]; then
        pm_id=$(jq -r --arg br "$pm_branch" --argjson now "$pm_now" '
          .change_ticket // {} |
          select((.expires // 0) >= $now and ((.branch // "") == "" or .branch == $br)) |
          (.id // .value // empty)
        ' "$pm_gitdir/sdlc-grant.json" 2> /dev/null || true)
      fi
    fi
  fi
  protected_kind=ticket
  protected_glob=$pm_ticket
  if [ -z "$pm_id" ]; then
    protected_ticket_state=missing
    return 0
  fi
  protected_ticket_state=format
  while IFS= read -r pm_re; do
    [ -n "$pm_re" ] || continue
    printf '%s' "$pm_id" | grep -Eqx -- "$pm_re" 2> /dev/null && continue
    protected_ticket_re=$pm_re
    return 0
  done << EOF
$pm_res
EOF
  pm_ticket_passed=$pm_res
  protected_kind=
  protected_glob=
  protected_ticket_state=
  return 1
}

protected_problem() {
  case "$protected_kind:$protected_ticket_state" in
    ticket:format) printf '%s matches the line `%s ticket` in .claude/protected-paths, and CHANGE_TICKET does not match the pattern `%s`' "$1" "$protected_glob" "$protected_ticket_re" ;;
    ticket:*) printf '%s matches the line `%s ticket` in .claude/protected-paths, and CHANGE_TICKET is not set' "$1" "$protected_glob" ;;
    *) printf '%s matches the line `%s` in .claude/protected-paths' "$1" "$protected_glob" ;;
  esac
}

protected_ticket_fix() {
  printf '%s' "Allow it only when the change manager in \`roles:\` of \`sdlc.yml\` issued a ticket for this change. Otherwise deny it. A ticket id in CHANGE_TICKET, or from \`npx github:next-friday/friday-plugin grant ticket <id>\`, skips this question."
}

protected_path_fix() {
  printf '%s' "Allow it only when the code owner agrees to change this path by hand. Otherwise deny it. The agent then changes the source that the path is generated from."
}
