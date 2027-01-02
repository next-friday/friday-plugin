#!/bin/bash
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/shell-command.sh"
input=$(cat)
shell_command_read "$input"
[ -n "$cmd" ] || exit 0
rb_fast=$(printf '%s:%s' "$cmd" "$cwd" | tr -d "'\"\\\\" | tr 'A-Z' 'a-z')
case "$rb_fast" in
  *runbook*) ;;
  *) exit 0 ;;
esac

block() {
  {
    echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"
    echo "Problem: $1"
    echo "Fix: $2"
    echo "Retry: Stop now. Show this message to the service_owner in \`roles:\` of \`sdlc.yml\`."
  } >&2
  exit 2
}

scan=$(shell_strip_messages "$cmd" | perl -0777 -pe '
  my $addr = qr{(?:\d+|\$|/(?:\\.|(?!\$[\w\x7b(])[^/\\\n])+/)};
  my $print = qr{(?:$addr(?:,(?:$addr|\+\d+))?)?!?p};
  s{((?:^|[;&|\n(])[ \t]*(?:[^\s;&|()\x27"]*/)?sed[ \t]+-(?:n[Er]?|[Er]n)[ \t]+)(?:\x27$print\x27|"(?![^"]*[\\\x60\$])$print")(?=[ \t])}{${1}1p}g
')
rb_documents=$(printf '%s' "$scan" | perl "$hook_dir/lib/runbook-documents.pl") && scan=$rb_documents
scan_unq=$(printf '%s' "$scan" | tr -d "'\"\\\\")
runbook_names=()

rb_read_only() {
  set -f
  set -- $1
  set +f
  [ $# -gt 0 ] || return 0
  rb_cmd=${1##*/}
  case "$rb_cmd" in
    cat|head|tail|less|more|ls|stat|wc|file|grep|egrep|fgrep|rg|bat|nl|chmod|shellcheck|shfmt) return 0 ;;
    sed)
      case "${2:-}" in -n|-nE|-nr|-En|-rn) ;; *) return 1 ;; esac
      printf '%s' "${3:-}" | grep -Eq '^[0-9,]+p$' || return 1
      shift 3
      for rb_arg in "$@"; do case "$rb_arg" in \$*/*) ;; -*|\$*) return 1 ;; esac; done
      return 0
      ;;
    git)
      shift
      while [ $# -gt 0 ]; do
        case "$1" in
          -c|-c*|--config-env|--config-env=*|--exec-path|--exec-path=*) return 1 ;;
          -C|--git-dir|--work-tree|--namespace) [ $# -ge 2 ] || return 1; shift 2 ;;
          -*) shift ;;
          *) break ;;
        esac
      done
      case "${1:-}" in
        diff|show|log|status|blame|add|stage|rm|mv|restore|commit) return 0 ;;
      esac
      ;;
  esac
  return 1
}

while IFS= read -r rb_seg; do
  [ -n "$rb_seg" ] || continue
  rb_read_only "$rb_seg" && continue
  rb_seg_unq=$(printf '%s' "$rb_seg" | tr -d "'\"\\\\")
  while IFS= read -r rb_word; do
    [ -n "$rb_word" ] && runbook_names+=("$rb_word")
  done << EOF
$(printf '%s\n' "$rb_seg_unq" | grep -oiE 'runbook:[A-Za-z0-9_.-]+' | sed -E 's/^[Rr][Uu][Nn][Bb][Oo][Oo][Kk]://' || true)
EOF
  while IFS= read -r rb_word; do
    [ -n "$rb_word" ] && runbook_names+=("$rb_word")
  done << EOF
$(printf '%s\n' "$rb_seg_unq" | grep -oiE '(^|[[:space:];&|(/=])runbooks/[A-Za-z0-9_./-]+' | sed -E 's#^.*/##; s/\.[A-Za-z0-9]+$//' || true)
EOF
done << EOF
$(shell_segments "$scan")
EOF

rb_in_dir=no
while IFS= read -r rb_d; do
  rb_dl=$(printf '%s' "$rb_d" | tr 'A-Z' 'a-z')
  case "$rb_dl" in */runbooks|*/runbooks/*) rb_in_dir=yes ;; esac
done << EOF
$(shell_dirs "$scan" "$cwd")
EOF

if [ "$rb_in_dir" = yes ]; then
  while IFS= read -r rb_word; do
    [ -n "$rb_word" ] && runbook_names+=("$rb_word")
  done << EOF
$(printf '%s\n' "$scan_unq" | grep -oiE '(^|[[:space:];&|(])(\./[A-Za-z0-9_./-]+|(([^[:space:];&|(]*/)?env[[:space:]]+)?(([^[:space:];&|(]*/)?(sh|bash|zsh|dash|ksh|python3?|node|perl|ruby)|source|\.)[[:space:]]+[A-Za-z0-9_./-]+)' | perl -pe 's/^[[:space:];&|(]*(?:(?:[^\s;&|(]*\/)?env\s+)?(?:(?:[^\s;&|(]*\/)?(?:sh|bash|zsh|dash|ksh|python3?|node|perl|ruby)|source|\.)\s+//i; s#^.*/##; s/\.[A-Za-z0-9]+$//' || true)
EOF
fi

[ "${#runbook_names[@]}" -gt 0 ] || exit 0

extract_approved() {
  awk -f "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/approved-runbooks.awk" || true
}

bands_found=no
seen_tops=
while IFS= read -r rb_dir; do
  [ -n "$rb_dir" ] || continue
  rb_top=$(git -C "$rb_dir" rev-parse --show-toplevel 2> /dev/null) || continue
  rb_top=$(cd "$rb_top" 2> /dev/null && pwd -P) || continue
  case "$seen_tops" in *"|$rb_top|"*) continue ;; esac
  seen_tops="${seen_tops}|$rb_top|"
  if git -C "$rb_top" cat-file -e HEAD:bands.yaml 2> /dev/null; then
    bands_found=yes
    rb_list=$(git -C "$rb_top" show HEAD:bands.yaml 2> /dev/null | extract_approved)
  elif [ -f "$rb_top/bands.yaml" ]; then
    block "bands.yaml is not committed, and the hook reads committed HEAD:bands.yaml." "Ask the service_owner in \`roles:\` of \`sdlc.yml\` to commit bands.yaml with \`chore(bands): add bands\` first."
  else
    continue
  fi
  for rb_name in "${runbook_names[@]}"; do
    printf '%s\n' "$rb_list" | grep -Fxq -- "$rb_name" && continue
    if [ -f "$rb_top/bands.yaml" ] && extract_approved < "$rb_top/bands.yaml" | grep -Fxq -- "$rb_name"; then
      block "$rb_name is listed in uncommitted bands.yaml, and the hook reads committed HEAD:bands.yaml." "Commit bands.yaml with \`chore(bands): approve $rb_name\` first. The commit hook asks the person, and the service_owner in \`roles:\` of \`sdlc.yml\` decides."
    fi
    block "$rb_name is named as a runbook, and bands.yaml does not list it under approved_runbooks." "Run a listed runbook. When the service_owner in \`roles:\` of \`sdlc.yml\` wants $rb_name, add it under approved_runbooks in bands.yaml, and the hook asks the person before that edit and its commit."
  done
done << EOF
$(shell_dirs "$scan" "$cwd")
EOF

[ "$bands_found" = yes ] || block "The command names a runbook, and no bands.yaml at the repository root lists approved runbooks." "Add bands.yaml at the repository root and list the runbook under approved_runbooks. Ask the service_owner in \`roles:\` of \`sdlc.yml\` for a vetted command before you run this one."
exit 0
