
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/config.sh"

hook_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
shell_alias_marker=$'\002'

shell_command_read() {
  if [ "${SDLC_BASH_DISPATCH:-}" = 1 ]; then
    cwd=$SDLC_BASH_CWD
    cmd=$SDLC_BASH_CMD
    return 0
  fi
  if ! command -v perl > /dev/null 2>&1 || ! perl -e 'exit("a" =~ s/a/b/r eq "b" ? 0 : 1)' > /dev/null 2>&1; then
    {
      echo "The sdlc plugin hook blocked this command."
      echo "Problem: Perl 5.14 or newer is not installed, so the hook cannot read the command safely."
      echo "Fix: Install perl and run the command again. The platform engineer owns the developer setup."
      echo "Retry: Run the command again one time. When the same block repeats, stop and show this message to the person."
    } >&2
    exit 2
  fi
  if command -v jq > /dev/null 2>&1; then
    sc_meta=$(printf '%s' "$1" | jq -r '[(.cwd // .tool_input.cwd // ""), (.tool_input.command // .command // "")] | join("\u001f")' 2> /dev/null) || {
      {
        echo "The sdlc plugin hook blocked this command."
        echo "Problem: The hook received input that is not JSON, so it cannot check the command."
        echo "Fix: Run the command again. When the same block repeats, show this message to the plugin maintainer."
        echo "Retry: Run the command again one time. When the same block repeats, stop and show this message to the person."
      } >&2
      exit 2
    }
    cwd=${sc_meta%%$'\037'*}
    cmd=${sc_meta#*$'\037'}
  else
    sc_meta=$(printf '%s' "$1" | perl -MJSON::PP -0777 -ne '
      my $d = eval { decode_json($_) };
      exit 1 unless ref($d) eq "HASH";
      my $ti = ref($d->{tool_input}) eq "HASH" ? $d->{tool_input} : {};
      my $c = defined($d->{cwd}) ? $d->{cwd} : (defined($ti->{cwd}) ? $ti->{cwd} : "");
      my $k = defined($ti->{command}) ? $ti->{command} : (defined($d->{command}) ? $d->{command} : "");
      print "$c\x1f$k";
    ' 2> /dev/null) && {
      cwd=${sc_meta%%$'\037'*}
      cmd=${sc_meta#*$'\037'}
    } || {
      cmd=$(printf '%s' "$1" | tr '\n' ' ' | sed -nE 's/.*"command"[[:space:]]*:[[:space:]]*"((\\.|[^"\\])*)".*/\1/p' | sed -e 's/\\"/"/g' -e 's/\\n/\
/g' -e 's/\\t/	/g' -e 's/\\\\/\\/g')
      [ -n "$cmd" ] || cmd=$1
      cwd=$(json_cwd "$1")
    }
  fi
  case "$cmd" in
    *\\*) cmd=$(printf '%s' "$cmd" | awk '{ if (sub(/\\\r?$/, "")) printf "%s", $0; else print }') ;;
  esac
  cmd=${cmd//\$()/}
  cmd=${cmd//\`\`/}
  cmd=${cmd//\'\'/}
  cmd=${cmd//\"\"/}
  cmd=$(printf '%s' "$cmd" | perl -pe 's{(^|[\s;&|(`{/])(["\x27]?)(git|gh)\2(?=[\s;&|)}]|$)}{$1\L$3}gi; s{(^|[\s;&|(`{/])(["\x27\\]*)g(["\x27\\]*)i(["\x27\\]*)t(["\x27\\]*)(?=[\s;&|)}]|$)}{my $q = $2.$3.$4.$5; (length($3.$4) || length $2) && ($q =~ tr/\x27//) % 2 == 0 && ($q =~ tr/"//) % 2 == 0 ? "$1git" : $&}gie; s{(^|[\s;&|(`{/])(["\x27\\]*)g(["\x27\\]*)h(["\x27\\]*)(?=[\s;&|)}]|$)}{my $q = $2.$3.$4; length($3) && ($q =~ tr/\x27//) % 2 == 0 && ($q =~ tr/"//) % 2 == 0 ? "$1gh" : $&}gie')
  [ -d "$cwd" ] || cwd=$(pwd)
  cmd=$(shell_expand_aliases "$cmd" "$cwd")
  case "$cmd" in
    *"$shell_alias_marker"*)
      cmd=${cmd//"$shell_alias_marker"/}
      {
      echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"
      echo "Problem: The hook could not expand a git alias before the pass limit, so it cannot read what the command runs."
      echo "Fix: Run the git command by its own name, or ask the engineer to simplify the alias."
      echo "Retry: Run the command again after the alias is fixed. When the same block repeats, stop and show this message to the engineer."
      } >&2
      exit 2
      ;;
  esac
}

shell_expand_aliases() {
  case "$1" in
    *[gG]*[iI]*[tT]*) ;;
    *) printf '%s' "$1"; return 0 ;;
  esac
  sea_in=$(printf '%s' "$1" | sed -E "s/(^|[^A-Za-z0-9_.-])[\"'\\\\]*g[\"'\\\\]*i[\"'\\\\]*t[\"'\\\\]*([[:space:]]|\$)/\1git\2/g")
  printf '%s' "$sea_in" | grep -Eq '(^|[^A-Za-z0-9_.-])git( |$)' || { printf '%s' "$1"; return 0; }
  sea_all=
  while IFS= read -r sea_d; do
    [ -n "$sea_d" ] || continue
    sea_one=$(git -C "$sea_d" config --get-regexp '^alias\.' 2> /dev/null) && sea_all="$sea_all
$sea_one"
  done << EOF
$(shell_dirs "$sea_in" "$2")
EOF
  [ -n "$(printf '%s' "$sea_all" | tr -d '[:space:]')" ] || { printf '%s' "$1"; return 0; }
  sea_first=
  sea_text=
  for sea_k in 0 1 2 3; do
    sea_vl=$(printf '%s\n' "$sea_all" | awk -v k="$sea_k" '
      NF == 0 { next }
      { line[++n] = $0 }
      END {
        for (i = n; i >= 1; i--) {
          name = line[i]; sub(/[[:space:]].*$/, "", name)
          val = line[i]; sub(/^[^[:space:]]+[[:space:]]+/, "", val)
          if ((name SUBSEP val) in seen) continue
          seen[name SUBSEP val] = 1
          pick[name, cnt[name]++] = line[i]
        }
        more = 0
        for (name in cnt) {
          last = cnt[name] - 1
          if (last > k) more = 1
          print pick[name, (k <= last ? k : last)]
        }
        exit more ? 0 : 1
      }')
    sea_more=$?
    sea_o=$(shell_expand_aliases_run "$sea_in" "$sea_vl")
    if [ "$sea_k" -eq 0 ]; then
      sea_first=$sea_o
      sea_text=$sea_o
    elif [ "$sea_o" != "$sea_first" ]; then
      sea_text="$sea_text
$sea_o"
    fi
    [ "$sea_more" -eq 0 ] || break
  done
  printf '%s' "$sea_text"
}

shell_expand_aliases_run() {
  sea_list=$2
  sea_git_builtins=$(git --list-cmds=builtins 2> /dev/null | tr '\n' ' ')
  [ -n "$sea_git_builtins" ] || sea_git_builtins='add am apply bisect blame branch checkout cherry-pick clean clone commit config diff fetch grep init log merge mv pull push rebase remote reset restore revert rm show stash status switch tag'
  sea_builtins=" $sea_git_builtins add am apply bisect blame branch checkout cherry-pick clean clone commit config diff fetch grep init log merge mv pull push rebase remote reset restore revert rm show stash status switch tag "
  sea_mark=$(printf '\001')
  sea_q="[\"'\\\\]*"
  sea_names=()
  sea_values=()
  sea_pats=()
  while IFS= read -r sea_line; do
    case "$sea_line" in alias.*) ;; *) continue ;; esac
    sea_name=${sea_line#alias.}
    sea_name=${sea_name%%[[:space:]]*}
    sea_value=${sea_line#alias."$sea_name"}
    sea_value=${sea_value#"${sea_value%%[![:space:]]*}"}
    [ -n "$sea_name" ] && [ -n "$sea_value" ] || continue
    sea_esc=
    sea_qname=$sea_q
    for ((sea_i = 0; sea_i < ${#sea_name}; sea_i++)); do
      sea_ch=${sea_name:sea_i:1}
      case "$sea_ch" in [A-Za-z0-9_-]) ;; *) sea_ch="\\$sea_ch" ;; esac
      sea_esc="${sea_esc}${sea_ch}"
      sea_qname="${sea_qname}${sea_ch}${sea_q}"
    done
    sea_self="^!?[[:space:]]*(git[[:space:]]+)?${sea_esc}([[:space:]]|\$)"
    [[ $sea_value =~ $sea_self ]] && continue
    sea_names+=("$sea_name")
    sea_values+=("$sea_value")
    sea_pats+=("(^|[^A-Za-z0-9_.-])git((${SHELL_GIT_GLOBALS})*)[[:space:]]+${sea_qname}([[:space:]]|[;&|)<>\`]|\$)")
  done << EOF
$sea_list
EOF
  sea_out=$1
  for sea_pass in 1 2 3 4 5; do
    sea_before=$sea_out
    for ((sea_k = 0; sea_k < ${#sea_names[@]}; sea_k++)); do
      sea_value=${sea_values[sea_k]}
      sea_pat=${sea_pats[sea_k]}
      sea_n=0
      while [ "$sea_n" -lt 20 ]; do
        shopt -s nocasematch
        [[ $sea_out =~ $sea_pat ]]
        sea_found=$?
        shopt -u nocasematch
        [ "$sea_found" -eq 0 ] || break
        sea_n=$((sea_n + 1))
        sea_hit=${BASH_REMATCH[0]}
        sea_pre=${BASH_REMATCH[1]}
        sea_glob=${BASH_REMATCH[2]}
        sea_tail=${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}
        sea_left=${sea_out%%"$sea_hit"*}
        sea_right=${sea_out#*"$sea_hit"}
        sea_rest=${sea_hit#"${sea_pre}git${sea_glob}"}
        sea_typed=${sea_rest%"$sea_tail"}
        sea_typed=${sea_typed//[\"\'\\ ]/}
        case "$sea_builtins" in
          *" $sea_typed "*)
            sea_out="${sea_left}${sea_pre}git${sea_mark}${sea_glob}${sea_rest}${sea_right}"
            continue
            ;;
        esac
        case "$sea_value" in
          '!'*)
            sea_new=${sea_value#!}
            sea_new=${sea_new#"${sea_new%%[![:space:]]*}"}
            sea_cd=
            sea_g=$sea_glob
            while [[ $sea_g =~ (^|[[:space:]])-C[[:space:]]*([^[:space:]]+) ]]; do
              sea_cd="${sea_cd}cd ${BASH_REMATCH[2]} && "
              sea_g=${sea_g#*"${BASH_REMATCH[0]}"}
            done
            sea_new="${sea_cd}${sea_new}"
            ;;
          *) sea_new="git${sea_glob} ${sea_value}" ;;
        esac
        sea_out="${sea_left}${sea_pre}${sea_new}${sea_tail}${sea_right}"
      done
    done
    [ "$sea_out" = "$sea_before" ] && break
  done
  sea_unresolved=no
  while IFS= read -r sea_line; do
    case "$sea_line" in alias.*) ;; *) continue ;; esac
    sea_name=${sea_line#alias.}
    sea_name=${sea_name%%[[:space:]]*}
    [ -n "$sea_name" ] || continue
    case "$sea_builtins" in *" $sea_name "*) continue ;; esac
    sea_qname=$sea_q
    for ((sea_i = 0; sea_i < ${#sea_name}; sea_i++)); do
      sea_ch=${sea_name:sea_i:1}
      case "$sea_ch" in [A-Za-z0-9_-]) ;; *) sea_ch="\\$sea_ch" ;; esac
      sea_qname="${sea_qname}${sea_ch}${sea_q}"
    done
    sea_rest_pat="(^|[^A-Za-z0-9_.-])git((${SHELL_GIT_GLOBALS})*)[[:space:]]+${sea_qname}([[:space:]]|[;&|)<>\`]|\$)"
    shopt -s nocasematch
    [[ $sea_out =~ $sea_rest_pat ]]
    sea_found=$?
    shopt -u nocasematch
    [ "$sea_found" -eq 0 ] && { sea_unresolved=yes; break; }
  done << EOF
$sea_all
EOF
  [ "$sea_unresolved" = yes ] && printf '%s' "$shell_alias_marker"
  printf '%s' "${sea_out//"$sea_mark"/}"
}

shell_dirs() {
  sd_run=$2
  printf '%s\n' "$sd_run"
  {
    if command -v perl > /dev/null 2>&1; then
      printf '%s\n' "$1" | perl -ne '
        while (m{(?:^|[\s;&|(])(?:cd|pushd)(?:\s+(?:-[A-Za-z]+|--))*\s+(?:"([^"]+)"|\x27([^\x27]+)\x27|([^\s;&|)]+))|(?:^|\s)-C\s*(?:"([^"]+)"|\x27([^\x27]+)\x27|([^\s;&|)]+))|(?:^|\s)--(?:directory|work-tree|git-dir)[= ](?:"([^"]+)"|\x27([^\x27]+)\x27|([^\s;&|)]+))}g) {
          if (defined $1 || defined $2 || defined $3) {
            my $p = defined $1 ? $1 : defined $2 ? $2 : $3;
            print "cd\t$p\n";
          } elsif (defined $4 || defined $5 || defined $6) {
            my $p = defined $4 ? $4 : defined $5 ? $5 : $6;
            print "C\t$p\n";
          } else {
            my $p = defined $7 ? $7 : defined $8 ? $8 : $9;
            $p =~ s{/\.git$}{};
            print "C\t$p\n";
          }
        }
      ' 2> /dev/null
    else
      printf '%s\n' "$1" | grep -oE '(^|[ ;&|(])(cd|pushd)( +(-[A-Za-z]+|--))* +[^ ;&|)]+|(^|[ ])-C *[^ ;&|)]+|(^|[ ])--(directory|work-tree|git-dir)=[^ ;&|)]+' | sed -E 's/^[ ;&|(]*(cd|pushd)( +(-[A-Za-z]+|--))* +/cd	/; s/^ *-C */C	/; s/^ *--(directory|work-tree|git-dir)=/C	/' | tr -d "\"'"
    fi
  } | {
    while IFS="$(printf '\t')" read -r sd_kind sd_word; do
      [ -n "$sd_word" ] || continue
      sd_res=$(shell_resolve_dir "$sd_word" "$sd_run")
      printf '%s\n' "$sd_res"
      [ "$sd_kind" = cd ] && sd_run=$sd_res
    done
    return 0
  }
}

shell_segments() {
  if [ "${SDLC_BASH_SEGMENTS_SET:-}" = 1 ] && [ "$1" = "${SDLC_BASH_SCAN:-}" ]; then
    printf '%s\n' "$SDLC_BASH_SEGMENTS"
    return 0
  fi
  printf '%s\n' "$1" | { perl -pe 's/((?:^|[\s;&|(])(?:--?[A-Za-z0-9_.-]+|[A-Za-z_][A-Za-z0-9_.-]*)=|(?:^|[\s;&|(])(?:-[Cc]|--(?:git-dir|work-tree|namespace|config-env|attr-source|exec-path|super-prefix))\s+)(["\x27])((?:\\.|(?!\2).)*)\2|("(?:\\.|[^"\\])*"|\x27[^\x27]*\x27)/my ($a,$b,$c,$d)=($1,$2,$3,$4); defined $a ? (($c =~ m{\$\(|\x60} || ($a =~ m{(?:^|[\s;&|(])-c\s+$} && $c !~ m{^[A-Za-z0-9_.-]+=})) ? "$a$b$c$b" : $a . ($c =~ s{[\s<>;&|()]}{_}gr)) : ($d !~ m{\s} && ($d =~ m{^\x27} || $d !~ m{\$\(|\x60}) ? ($d =~ s{[;&|()<>]}{_}gr) : $d)/ge' 2> /dev/null || cat; } | sed -E 's/(^|[[:space:]])[0-9]+([<>])/\1\2/g' | tr -d "'\"\\\\\r" | tr '\t' ' ' | tr ';&|()`<>' '\n\n\n\n\n\n\n\n'
}

SHELL_GIT_GLOBALS='( +-[Cc] +[^ ]+)|( +-C[^ ]+)|( +--(git-dir|work-tree|namespace|config-env|attr-source|exec-path|super-prefix) +[^ -][^ ]*)|( +--?[A-Za-z][^ ]*)'

shell_runs_git() {
  shell_segments "$2" | grep -Eq "(^|[^A-Za-z0-9_.-])git($SHELL_GIT_GLOBALS)* +$1( |$)"
}

shell_git_alias() {
  shell_segments "$1" | grep -Eiq '(^|[^A-Za-z0-9_.-])git( +[^ ]+)* +-c +alias\.|(^|[^A-Za-z0-9_])GIT_CONFIG_[A-Z0-9_]*=' && return 0
  shell_segments "$1" | grep -Ei '(^|[^A-Za-z0-9_.-])git( +[^ ]+)* +config( +[^ ]+)* +alias\.[^ ]*(( +-[^ ]+)* +[^ -]|=)' | grep -Eivq ' (--get[a-z-]*|--list|-l)( |=|$)'
}

shell_git_env() {
  printf '%s\n' "$1" | grep -Eq '(^|[^A-Za-z0-9_])GIT_(DIR|WORK_TREE|INDEX_FILE|NAMESPACE|CONFIG[A-Z0-9_]*|OBJECT_DIRECTORY|ALTERNATE_OBJECT_DIRECTORIES)='
}

shell_strip_messages() {
  if [ "${SDLC_BASH_SCAN_SET:-}" = 1 ] && [ "$1" = "${SDLC_BASH_CMD:-}" ]; then
    printf '%s' "$SDLC_BASH_SCAN"
    return 0
  fi
  printf '%s' "$1" | perl -0777 -pe 'my $full = $_; s/((?:-m|--message|-F|--body|-b|--title|-t|--notes)[= ]+"?)\$\(\s*cat\s*<<-?\s*(["\x27]?)(\w+)\2\s*\n((?:(?!\n[ \t]*\3[ \t]*(?:\n|\))).)*)\n[ \t]*\3[ \t]*\n?[ \t]*\)/my ($all, $flag, $q, $body) = ($&, $1, $2, $4); ($q eq "" && $body =~ m{\$\(|\x60}) ? $all : "${flag}MESSAGE"/sge; s/(^|\n)([^\n|(&;]*\bcat\b[^\n|&;]*)<<-?\s*(["\x27]?)(\w+)\3([^\n|&;]*)\n((?:(?!\n[ \t]*\4[ \t]*(?:\n|$)).)*)\n[ \t]*\4[ \t]*(\n|$)/my ($all, $lead, $head, $q, $redir, $body, $tail) = ($&, $1, $2, $3, $5, $6, $7); my $exec_after = ($redir =~ m{>>?} && $full =~ m{(?:^|[\n;&|])[ \t]*(?:(?:[^\s;&|]*\/)?(?:env|exec|command|nohup|nice|time|timeout|xargs|sudo|sh|bash|zsh|dash|ksh|node|python3?|perl|ruby|php|lua|chmod)|source|\.)\b}); (($q eq "" && $body =~ m{\$\(|\x60}) || $exec_after || $body =~ m{accepted\s+by\s*:|status\**\s*:\**\s*\**accepted}i) ? $all : "$lead$head$redir$tail"/sge; 1 while s/(\bgit\b[^;&|\n]*?\s(?:commit|tag|merge|stash|notes|revert)\b[^;&|\n]*?\s(?:-[A-Za-z]*m|--message)(?:\s+|=|(?=["\x27])))("(?:[^"\\\$\x60]|\\.|\$(?!\())*"|\x27[^\x27]*\x27)/$1MESSAGE/; 1 while s/(\bgh\b[^;&|\n]*?\s(?:pr|issue|release)\b[^;&|\n]*?\s(?:-b|--body|-t|--title|--notes)(?:\s+|=))("(?:[^"\\\$\x60]|\\.|\$(?!\())*"|\x27[^\x27]*\x27)/$1MESSAGE/; 1 while s/(\bgh\b[^;&|\n]*?\sapi\b[^;&|\n]*?\/comments\/[^;&|\n]*?\/replies\b[^;&|\n]*?\s(?:-f|--raw-field)\s+body=)\x27[^\x27]*\x27/$1MESSAGE/; $full =~ m{\bexec\b|\beval\b|(?:^|[^0-9&<>])>>?[ \t]*(?!&|/dev/null\b)[^\s]|\|[ \t]*(?:sudo[ \t]+)?(?:[^\s;&|]*/)?(?:ba|da|z|k|fi)?sh\b|\|[ \t]*(?:xargs|source|\.)(?:\s|$)} or s/((?:^|[;&|\n]|(?<!\$)\()[ \t]*(?:echo|printf)\b)(?:[ \t]+(?:"(?:[^"\\\$\x60]|\\.)*"|\x27[^\x27]*\x27|[^\s;&|<>"\x27\$\x60]+))+[ \t]*(?=\z|[;&|\n)<>]|[0-9]+>)/$1 MESSAGE/g; $full =~ m{--pre\b|\bexec\b|\beval\b|\|[ \t]*(?:sudo[ \t]+)?(?:[^\s;&|]*/)?(?:ba|da|z|k|fi)?sh\b|\|[ \t]*(?:xargs|source|\.)(?:\s|$)} or s/(\b(?:grep|egrep|fgrep|rg)\b[^;&|\n]*?\s)("(?:[^"\\\$\x60]|\\.)*"|\x27[^\x27]*\x27)/$1MESSAGE/g' 2> /dev/null || printf '%s' "$1"
}

shell_prime_cache() {
  if [ "${SDLC_BASH_SEGMENTS_SET:-}" = 1 ] && [ "${SDLC_BASH_CMD:-}" = "$cmd" ]; then
    return 0
  fi
  SDLC_BASH_CMD=$cmd
  SDLC_BASH_CWD=$cwd
  SDLC_BASH_SCAN=$(shell_strip_messages "$cmd")
  SDLC_BASH_SCAN_SET=1
  SDLC_BASH_SEGMENTS=$(shell_segments "$SDLC_BASH_SCAN")
  SDLC_BASH_SEGMENTS_SET=1
}

shell_is_sdlc_repo_dir() {
  srd_top=$(git -C "$1" rev-parse --show-toplevel 2> /dev/null) || return 1
  [ -f "$srd_top/sdlc.yml" ] || [ -d "$srd_top/intent" ] || [ -d "$srd_top/incidents" ] || [ -f "$srd_top/.claude/protected-paths" ]
}

shell_resolve_dir() {
  case "$1" in
    /*|[A-Za-z]:/*|[A-Za-z]:\\*) printf '%s' "$1" ;;
    '~'*) printf '%s' "$HOME${1#\~}" ;;
    *) printf '%s' "$2/$1" ;;
  esac
}

shell_invocations() {
  inv_dir=()
  inv_prefix=()
  inv_globals=()
  inv_args=()
  si_dir=$cwd
  si_re="^((.*[^A-Za-z0-9_.-])?)git((${SHELL_GIT_GLOBALS})*) +$1(( +(.*))?)$"
  si_cd='^ *(cd|pushd)( +-[A-Za-z]+)* +([^ ]+) *$'
  si_c='-C *([^ ]+)'
  si_wt='--work-tree[= ]+([^ ]+)'
  si_gd='--git-dir[= ]+([^ ]+)'
  while IFS= read -r si_seg; do
    if [[ $si_seg =~ $si_cd ]]; then
      si_dir=$(shell_resolve_dir "${BASH_REMATCH[3]}" "$si_dir")
      continue
    fi
    [[ $si_seg =~ $si_re ]] || continue
    si_prefix=${BASH_REMATCH[1]}
    si_globals=${BASH_REMATCH[3]}
    si_rest=${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}
    si_target=$si_dir
    si_g=$si_globals
    while [[ $si_g =~ $si_c ]]; do
      si_target=$(shell_resolve_dir "${BASH_REMATCH[1]}" "$si_target")
      si_g=${si_g#*"${BASH_REMATCH[0]}"}
    done
    if [[ $si_globals =~ $si_wt ]]; then
      si_target=$(shell_resolve_dir "${BASH_REMATCH[1]}" "$si_target")
    elif [[ $si_globals =~ $si_gd ]]; then
      si_target=$(shell_resolve_dir "${BASH_REMATCH[1]}" "$si_target")
      case "$si_target" in */.git) si_target=${si_target%/.git} ;; esac
    fi
    inv_dir+=("$si_target")
    inv_prefix+=("$si_prefix")
    inv_globals+=("$(printf '%s' "$si_globals" | sed -E 's/-C *[^ ]+//g')")
    inv_args+=("$si_rest")
  done <<EOF
$(shell_segments "$2")
EOF
}

shell_var_subcommand() {
  svs_q="\"'"
  printf '%s' "$1" |
    sed -E 's/([[:space:]]-C[[:space:]]+)("[^"@`(|]*"|\$\{?[A-Za-z_][A-Za-z0-9_]*\}?(\/[A-Za-z0-9_.\/-]*)?)([[:space:]]+(status|log|diff|show|rev-parse|ls-files|ls-tree|describe|blame|grep|cat-file|rev-list|merge-base|for-each-ref|shortlog)([[:space:]]|$))/\1DIR\4/g' |
    grep -Eq "(^|[^a-z0-9_.-])(git|gh)( +(-[Cc] +[^ ]+|--[^ ]+|-[^ -][^ ]*))* +([^ ;&|()-][^ ;&|()]*[\$\`]|[${svs_q}]?[\$\`])"
}

shell_var_command() {
  svc_cmd=$(printf '%s' "$1" | sed -E -e 's/\$\(/$SUBST (/g' -e 's/`/ $SUBST /g' -e 's/\)(["'"'"'[:space:]]*)\$SUBST/)\1ARG/g' -e 's/[<>]{1,2}\|?[[:space:]]*"?\$\{?[A-Za-z_][A-Za-z0-9_]*\}?[A-Za-z0-9_.\/-]*"?([[:space:];&|)]|$)/ \1/g')
  shell_segments "$svc_cmd" | grep -Eq '^[[:space:]]*(([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|([^[:space:]]*/)?(env|sudo|command|builtin|nice|nohup|time|exec|xargs|doas)([[:space:]]+-[^[:space:]]+)*)[[:space:]]+)*[^[:space:]=]*\$([A-Za-z_][A-Za-z0-9_]*|\{[^}]+\}|\()'
}

shell_runner_text() {
  srt_cmd=$1
  srt_dir=${2:-.}
  srt_padded=" $srt_cmd "
  case "$srt_cmd" in
    cd\ *)
      srt_first=$(printf '%s' "$srt_cmd" | sed -E 's/^cd +//; s/[ ;&|].*$//' | tr -d "\"'")
      srt_dir=$(shell_resolve_dir "$srt_first" "$srt_dir")
      ;;
  esac
  case "$srt_padded" in
    *" make "*)
      for srt_f in Makefile makefile GNUmakefile; do shell_makefile_text "$srt_dir/$srt_f" 0; done
      while IFS= read -r srt_mk; do
        [ -n "$srt_mk" ] || continue
        for srt_f in Makefile makefile GNUmakefile; do shell_makefile_text "$(shell_resolve_dir "$srt_mk" "$srt_dir")/$srt_f" 0; done
      done << EOF
$(printf '%s\n' "$srt_cmd" | grep -oE '(^|[ ])(-C +|--directory[= ])[^ ;&|)]+' | sed -E 's/^ *(-C +|--directory[= ])//' | tr -d "\"'")
EOF
      ;;
  esac
  case "$srt_padded" in *" just "*) [ -f "$srt_dir/justfile" ] && cat "$srt_dir/justfile" ;; esac
  case "$srt_padded" in *" task "*) [ -f "$srt_dir/Taskfile.yml" ] && cat "$srt_dir/Taskfile.yml" ;; esac
  case "$srt_padded" in
    *" npm "*|*" yarn "*|*" pnpm "*)
      if [ -f "$srt_dir/package.json" ]; then
        set -f
        for srt_w in $srt_cmd; do
          srt_w=$(printf '%s' "$srt_w" | tr -d "\"'")
          if command -v jq > /dev/null 2>&1; then
            jq -r --arg s "$srt_w" '.scripts[$s] // empty' "$srt_dir/package.json" 2> /dev/null
          else
            awk -v k="$srt_w" '
              { line = $0; sub(/^[[:space:]]*"/, "", line) }
              index(line, k "\"") == 1 {
                rest = substr(line, length(k) + 2)
                if (rest !~ /^[[:space:]]*:[[:space:]]*"/) next
                sub(/^[[:space:]]*:[[:space:]]*"/, "", rest)
                sub(/"[[:space:]]*,?[[:space:]]*$/, "", rest)
                gsub(/\\"/, "\"", rest)
                gsub(/\\\\/, "\\", rest)
                print rest
              }
            ' "$srt_dir/package.json"
          fi
        done
        set +f
      fi
      ;;
  esac
  srt_words=$(printf '%s' "$srt_cmd" | sed -E 's/--body-file[[:blank:]]+[^[:space:];&|()<>]+/--body-file/g' | awk 1 ORS=' ; ')
  set -f
  srt_prev=
  srt_interp=no
  srt_make=no
  for srt_word in $srt_words; do
    srt_w=$(printf '%s' "$srt_word" | tr -d "\"'")
    srt_is_script=no
    if [ "$srt_interp" = yes ]; then
      case "$srt_w" in -*) srt_prev=$srt_w; continue ;; *) srt_is_script=yes; srt_interp=no ;; esac
    fi
    case "${srt_w##*/}" in sh|bash|zsh|dash|ksh|node|bun|deno|tsx|python|python3|python3.[0-9]*|ruby|perl) srt_interp=yes ;; esac
    case "$srt_w" in *\;|*\&|*\||'{'|'(') srt_make=no ;; make|gmake|bmake|*/make) srt_make=yes ;; esac
    case "$srt_prev" in source|.|--pre) srt_is_script=yes ;; esac
    [ "$srt_make" = yes ] && case "$srt_prev" in -f|--file|--makefile) srt_is_script=yes ;; esac
    [ "$srt_make" = yes ] && case "$srt_w" in --file=*|--makefile=*) srt_w=${srt_w#*=}; srt_is_script=yes ;; esac
    case "$srt_prev" in ''|*\;|*\&|*\||*\(|\{|*=*|env|sudo|time|nohup|exec|command|nice|xargs|then|do|else|!) case "$srt_w" in ./*|../*|/*) srt_is_script=yes ;; esac ;; esac
    if [ "$srt_is_script" = yes ]; then
      case "$srt_w" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) srt_path=$srt_w ;; *) srt_path=$srt_dir/$srt_w ;; esac
      if [ -f "$srt_path" ] && [ "$(wc -c < "$srt_path" 2> /dev/null || echo 0)" -lt 500000 ]; then shell_makefile_text "$srt_path" 0; fi
    fi
    srt_prev=$srt_w
  done
  set +f
  return 0
}

shell_opaque_exec() {
  printf '%s' "$1" | grep -Eq '\|[[:space:]]*((([^[:space:]]*/)?(sudo|env|command|exec|nice|nohup|time)([[:space:]]+-[A-Za-z0-9=_-]+)*)[[:space:]]+)*([^[:space:]]*/)?(sh|bash|zsh|dash|ksh)([[:space:]]|$)' && return 0
  printf '%s' "$1" | grep -Eq '(^|[^a-z0-9_.-])([^[:space:]]*/)?(sh|bash|zsh|dash|ksh)( +-[a-zA-Z]+)* +-[a-zA-Z]*c +["'\'']?[$`]' && return 0
  printf '%s' "$1" | grep -Eq '(^|[^a-z0-9_.-])(([^[:space:]]*/)?(sh|bash|zsh|dash|ksh)|source|eval|xargs([[:space:]]+[^;&|]+)?[[:space:]]+([^[:space:]]*/)?(sh|bash|zsh|dash|ksh))( +[^ ]*)? +(<|<<|<\()' && return 0
  printf '%s' "$1" | grep -Eq '(^|[^a-z0-9_.-])(eval|source|\.)( +)["'\'']?[$`]' && return 0
  printf '%s' "$1" | grep -Eq '(^|[^a-z0-9_.-])xargs([[:space:]]+[^;&|]+)?[[:space:]]+([^[:space:]]*/)?(sh|bash|zsh|dash|ksh)([[:space:]]|$)' && return 0
  printf '%s' "$1" | grep -Eqi '(^|[^a-z0-9_.-])(python[0-9.]*|node|bun|deno|tsx|perl|ruby|php|lua|gawk|awk)( |$).*(subprocess|system *\(|exec|spawn|popen|child_process|execfile|shell_exec|backtick|os\.system|Popen|qx[^a-z0-9_]|readpipe *\(|open *\([^)]*-\||\|[[:space:]]*getline)' && return 0
  return 1
}

shell_makefile_text() {
  [ -f "$1" ] || return 0
  [ "${2:-0}" -lt 4 ] || return 0
  cat "$1"
  sed -n -E 's/^-?include[[:space:]]+//p' "$1" | tr ' \t' '\n\n' | while IFS= read -r smf_inc; do
    [ -n "$smf_inc" ] || continue
    case "$smf_inc" in
      /*) smf_path=$smf_inc ;;
      *) smf_path=$(dirname "$1")/$smf_inc ;;
    esac
    shell_makefile_text "$smf_path" $(( ${2:-0} + 1 ))
  done
}

shell_guard_write() {
  sgw_clean=$(printf '%s' "$1" | tr -d "'\"\\\\")
  if printf '%s' "$sgw_clean" | grep -Eq '(^|[ ;&|(])(git +([^ ]+ +)*(apply|am)|patch)( |$)'; then
    set -f
    for sgw_w in $sgw_clean; do
      case "$sgw_w" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) sgw_p=$sgw_w ;; *) sgw_p=${cwd:-.}/$sgw_w ;; esac
      [ -f "$sgw_p" ] || continue
      sgw_clean="$sgw_clean $(grep -E '^(diff --git|\+\+\+|---|rename to|copy to) ' "$sgw_p" 2> /dev/null | head -n 200 | tr '\n' ' ')"
    done
    set +f
  fi
  printf '%s' "$sgw_clean" | grep -Eiq '\.claude/(settings(\.local)?\.json|hooks(/|$)|protected-paths)|\.git(/|[[:space:];&|)]|$)|\.githooks|\.husky(/|[[:space:];&|)]|$)|hooks/hooks\.json|(\$\(|`) *git( +[^ ]+)* +rev-parse +(-[^ ]+ +)*--(git-dir|git-common-dir|absolute-git-dir|git-path)|(^|[ ;&|(])(cd|pushd)( +-[^ ]*)* +([^ ;&|]*/)?\.(claude|git|githooks|husky)([/ ;&|)]|$)|(^|[ ;&|(])env( +-[^ ]+)* +(-C *|--chdir[= ])([^ ;&|]*/)?\.(claude|git|githooks|husky)([/ ;&|)]|$)' || return 1
  printf '%s' "$sgw_clean" |
    sed -E -e 's/[0-9]*>&[0-9-]([[:space:];&|)]|$)/\1/g' -e 's/(&|[0-9]*)>{1,2}[[:space:]]*\/dev\/null([[:space:];&|)]|$)/\2/g' |
    grep -Eiq '>|(^|[ ;&|(])([^[:space:];&|(]*/)?(tee|cp|mv|dd|ln|install|truncate|touch|rm|chmod|patch|sponge|rsync|tar|ed|ex)( |$)|git +([^ ]+ +)*(apply|am)( |$)|([^[:space:];&|(]*/)?sed +([^;&|]* )?(-[a-zA-Z]*i|--in-place)|([^[:space:];&|(]*/)?perl +-[a-zA-Z]*i|([^[:space:];&|(]*/)?(python[0-9.]*|node|bun|deno|tsx|ruby|perl|awk) |([^[:space:];&|(]*/)?(curl|wget)( .*)? (-[oO]|--output|--output-document)([ =]|$)|git +config( +-[a-z-]+)* +[^ ]+ +[^ ]'
}

shell_accept_write() {
  saw_clean=$(printf '%s\n%s' "$(printf '%s' "$1" | tr -d "'\"\\\\")" "$(printf '%s' "$1" | tr -d "'\"" | tr '\\' ' ')")
  if ! printf '%s' "$saw_clean" | grep -Eiq "$acceptance_line_re"; then
    printf '%s' "$saw_clean" | grep -Eiq '(^|[^a-z])accepted([^a-z]|$)' && printf '%s' "$saw_clean" | grep -Eq '(^|[ /=])(intent|incidents)/' || return 1
  fi
  printf '%s' "$saw_clean" | sed -E 's#(&|[0-9]*)>>? */dev/null([[:space:];&|)]|$)#\2#g; s#[0-9]*>&[0-9-]([[:space:];&|)]|$)#\1#g' | grep -Eq '>|(^|[ ;&|(])([^[:space:];&|(]*/)?(tee|cp|mv|dd|ln|install|truncate|touch|rm|chmod|patch|sponge|rsync|ed|ex)( |$)|([^[:space:];&|(]*/)?sed +([^;&|]* )?(-[a-zA-Z]*i|--in-place)|([^[:space:];&|(]*/)?perl +-[a-zA-Z]*i|([^[:space:];&|(]*/)?(python[0-9.]*|node|bun|deno|tsx|ruby|perl|awk) '
}

shell_self_auth() {
  ssa_clean=$(printf '%s' "$1" | tr -d "'\"\\\\")
  printf '%s' "$ssa_clean" | grep -Eq '(^|[^A-Za-z0-9_])(unset([[:space:]]+-[a-z]+)*[[:space:]]+([^;&|]*[[:space:]])?CLAUDECODE|-u[[:space:]]*CLAUDECODE|--unset[= ]CLAUDECODE|CLAUDECODE=|env([[:space:]]+-[A-Za-z0-9]+)*[[:space:]]+(-[A-Za-z]*i|--ignore-environment)([[:space:]]|$))' && return 0
  printf '%s' "$ssa_clean" | grep -Eiq '(friday-sdlc|friday-plugin|sdlc-(accept|grant)\.sh)' || return 1
  while IFS= read -r ssa_seg; do
    ssa_trim=$(printf '%s' "$ssa_seg" | sed -E 's/^[[:space:]]+//')
    [ -n "$ssa_trim" ] || continue
    printf '%s' "$ssa_trim" | grep -Eiq '^(cat|head|tail|less|more|grep|rg|echo|printf|ls|stat|wc|file|git +(diff|show|log|status))( |$)' && continue
    printf '%s' "$ssa_trim" | grep -Eiq '(^|[^a-z0-9_.-])((friday-sdlc(\.(ts|js))?|friday-plugin)( +[^;&|]*)? +(accept|grant)|(sdlc-(accept|grant)\.sh))( |$)' && return 0
  done << EOF
$(shell_segments "$1")
EOF
  return 1
}
