
commit_message_block() {
  {
    echo "The sdlc plugin hook blocked this commit."
    echo "Problem: $1"
    echo "Fix: ${2:-Write the header as type(scope): subject, for example docs(intent): add pay intent.}"
    echo "Retry: Commit again with the corrected header one time. When the same block repeats, stop and show this message to the engineer."
  } >&2
  exit 2
}

commit_message_header() {
  cmh_h=$1
  cmh_re='^([^()!:]*)\(([^()]*)\)(!?): (.*)$'
  [[ $cmh_h =~ $cmh_re ]] || commit_message_block "The header does not have the form type(scope): subject."
  cmh_type=${BASH_REMATCH[1]}
  cmh_scope=${BASH_REMATCH[2]}
  cmh_bang=${BASH_REMATCH[3]}
  cmh_subject=${BASH_REMATCH[4]}
  cmh_types_file="$(dirname "$hook_dir")/config/commit-types.txt"
  cmh_types=$(tr '\n' ' ' < "$cmh_types_file")
  case " $cmh_types " in
    *" $cmh_type "*) ;;
    *) commit_message_block "The type is not one of $(printf '%s' "$cmh_types" | sed -E 's/ +$//; s/ /, /g')." ;;
  esac
  [ -n "$cmh_scope" ] || commit_message_block "The scope is empty. The header needs a scope in parentheses, for example docs(intent)."
  cmh_lower=$(printf '%s' "$cmh_scope" | tr 'A-Z' 'a-z')
  [ "$cmh_scope" = "$cmh_lower" ] || commit_message_block "The scope holds a capital letter. Write the scope in lower case."
  [ -z "$cmh_bang" ] || commit_message_block "The header holds ! after the scope. Mark a breaking change with a BREAKING CHANGE: footer instead."
  case "$cmh_subject" in
    "" | " "*) commit_message_block "The subject is empty." ;;
  esac
  [ "${#cmh_subject}" -le 50 ] || commit_message_block "The subject is longer than 50 characters. Shorten it."
  [ "${#cmh_h}" -le 100 ] || commit_message_block "The header is longer than 100 characters. Shorten it."
  case "$cmh_subject" in
    [ABCDEFGHIJKLMNOPQRSTUVWXYZ]*) commit_message_block "The subject starts with a capital letter. Start the subject in lower case." ;;
  esac
  case "$cmh_subject" in
    *.) commit_message_block "The subject ends with a full stop. Remove the full stop." ;;
  esac
}

commit_message_check() {
  cmc_headers_text=
  command -v perl > /dev/null 2>&1 || commit_message_block "perl is not installed, so the hook cannot check the commit header." "Install perl and commit again. The platform engineer owns the developer setup."
  cmc_scan=$(shell_strip_messages "$1")
  shell_invocations commit "$cmc_scan"
  [ "${#inv_args[@]}" -gt 0 ] || return 0
  cmc_needed=0
  for cmc_i in "${!inv_args[@]}"; do
    case "${inv_prefix[$cmc_i]}" in rg\ *|grep\ *|echo\ *|printf\ *) continue ;; esac
    if printf ' %s ' "${inv_args[$cmc_i]}" | grep -Eq '(^| )(-F|--file|--fixup|--squash)( |=|$)'; then
      commit_message_block "The commit uses -F, --file, --fixup, or --squash, so the hook cannot check the inline header." "Give the message inline with -m, for example git commit -m \"docs(intent): add pay intent\"."
    fi
    case " ${inv_args[$cmc_i]} " in
      *" --no-edit "* | *" -C "* | *" --reuse-message"*) ;;
      *) cmc_needed=$((cmc_needed + 1)) ;;
    esac
  done
  cmc_prog='
my $msg = qr/(?:(?<=[\s;&|(])|^)(?:-[A-Za-z]*m|--message)(?:\s+|=|(?=["\x27]))(?:"\$\(\s*cat\s*<<-?\s*(?<q>["\x27]?)(?<tag>\w+)\k<q>\s*\n(.*?)\n\s*\k<tag>\s*\n?\s*\)"|"((?:[^"\\]|\\.)*)"|\x27([^\x27]*)\x27|([^\s"\x27;&|()]+))/s;
my $pending = 0;
while (/(\bgit\b(?:[^;&|\n]*?)\bcommit(?![-\w]))|([;&|\n])|$msg/g) {
  if (defined $1) { $pending = 1; next; }
  if (defined $2) { $pending = 0; next; }
  next unless $pending;
  $pending = 0;
  my $body = defined $5 ? $5 : defined $6 ? $6 : defined $7 ? $7 : $8;
  my $line = (grep { /\S/ } split /\n/, $body)[0];
  $line = "" unless defined $line;
  $line =~ s/^\s+|\s+$//g;
  print "H$line\n";
}
'
  cmc_msgs=$(printf '%s' "$1" | perl -0777 -ne "$cmc_prog" 2> /dev/null)
  cmc_headers=0
  while IFS= read -r cmc_line; do
    case "$cmc_line" in H*) ;; *) continue ;; esac
    cmc_headers=$((cmc_headers + 1))
    cmc_headers_text="${cmc_headers_text}${cmc_headers_text:+
}${cmc_line#H}"
    commit_message_header "${cmc_line#H}"
  done <<EOF
$cmc_msgs
EOF
  [ "$cmc_headers" -ge "$cmc_needed" ] || commit_message_block "The commit has no -m message, so the hook cannot read its header." "Give the message inline with -m, for example git commit -m \"docs(intent): add pay intent\". Do not use -F, an editor, or --fixup."
  return 0
}
