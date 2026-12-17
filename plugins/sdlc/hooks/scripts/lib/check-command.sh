check_command() {
  for cc_file in CLAUDE.md AGENTS.md .claude/CLAUDE.md; do
    cc_line=$(case "${2:-head}" in
      (tree) cat "$1/$cc_file" ;;
      (index) git -C "$1" show ":$cc_file" ;;
      (*) git -C "$1" show "HEAD:$cc_file" ;;
    esac 2> /dev/null | tr -d '\r' | awk '/^ ? ? ?(```|~~~)/ { m = $0; sub(/^ +/, "", m); c = substr(m, 1, 1); r = m; sub(/^(`+|~+)/, "", r); k = length(m) - length(r); if (f == "") { if (!(c == "`" && index(r, "`"))) { f = substr(m, 1, k); next } } else if (substr(f, 1, 1) == c && k >= length(f) && r ~ /^[ \t]*$/) { f = ""; next } } f == "" && sub(/^- Check:[[:space:]]*/, "") { print; exit }')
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
