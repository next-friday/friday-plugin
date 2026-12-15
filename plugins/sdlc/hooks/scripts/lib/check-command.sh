check_command() {
  for cc_file in CLAUDE.md AGENTS.md .claude/CLAUDE.md; do
    cc_line=$(case "${2:-head}" in
      (tree) cat "$1/$cc_file" ;;
      (index) git -C "$1" show ":$cc_file" ;;
      (*) git -C "$1" show "HEAD:$cc_file" ;;
    esac 2> /dev/null | tr -d '\r' | awk '/^[[:space:]]*(```|~~~)/ { f = !f; next } !f && sub(/^- Check:[[:space:]]*/, "") { print; exit }')
    case "$cc_line" in
      '' | '<'*) continue ;;
      *'`'*'`'*)
        cc_line=${cc_line#*'`'}
        cc_line=${cc_line%%'`'*}
        ;;
      *) cc_line=$(printf '%s' "$cc_line" | sed 's/[[:space:]]*(.*$//') ;;
    esac
    case "$cc_line" in '' | '<'*) continue ;; esac
    printf '%s' "$cc_line"
    return 0
  done
}
