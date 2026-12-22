
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/config.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/path.sh"

read_write_block() {
  {
    echo "The sdlc plugin hook blocked the write to ${path:-this file}."
    echo "Problem: $1"
    echo "Fix: $2"
    echo "Retry: ${3:-Make the fix, then write the file again one time. When the same block repeats, stop and show this message to the person.}"
  } >&2
  exit 2
}

read_write_begin() {
  hook_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
  export HOOK_DIR="$hook_dir"
  if [ "${RW_DISPATCH:-}" = 1 ] && [ -n "${RW_INPUT_FILE:-}" ] && [ -r "$RW_INPUT_FILE" ]; then
    input=$(cat "$RW_INPUT_FILE")
    path_key=$RW_PATH_KEY
    content_key=$RW_CONTENT_KEY
    multi_edit=$RW_MULTI_EDIT
    base_dir=$RW_BASE_DIR
    given_path=$RW_GIVEN_PATH
    path=$RW_CANON_PATH
    lbase=$RW_LBASE
    lhome=$RW_LHOME
    if [ -n "${RW_ONLY_BASE:-}" ]; then
      case "|$RW_ONLY_BASE|" in
        *"|$lbase|"*) ;;
        *) exit 0 ;;
      esac
    fi
    if [ -n "${RW_ONLY_EXT:-}" ]; then
      rw_raw_lpath=$(printf '%s' "$path" | tr 'A-Z' 'a-z')
      case "$rw_raw_lpath" in
        *"$RW_ONLY_EXT") ;;
        *) exit 0 ;;
      esac
    fi
    return 0
  fi
  input=$(cat)
  if [ -z "$input" ]; then
    read_write_block "The hook received no input from the editor." "Write the file again. When the same block repeats, show this message to the plugin maintainer."
  fi
  if ! command -v jq > /dev/null; then
    command -v read_write_raw_check > /dev/null && read_write_raw_check
    nj_paths=
    if command -v perl > /dev/null 2>&1; then
      nj_paths=$(printf '%s' "$input" | perl -MJSON::PP -0777 -ne '
        my $d = eval { decode_json($_) };
        exit 1 unless ref($d) eq "HASH";
        my $ti = ref($d->{tool_input}) eq "HASH" ? $d->{tool_input} : {};
        my $p = $ti->{file_path} // $ti->{notebook_path} // $ti->{target_notebook} // "";
        print $p if defined $p;
      ' 2> /dev/null | tr '\\' '/') || nj_paths=
    fi
    [ -n "$nj_paths" ] || nj_paths=$(printf '%s' "$input" | grep -oE '"(file_path|notebook_path|target_notebook)"[[:space:]]*:[[:space:]]*"[^"]*"')
    printf '%s' "${nj_paths:-$input}" | grep -Eiq '(/intent/|/incidents/|intent\.md|spec\.md|plan\.md|AGENTS\.md|CLAUDE\.md|REVIEW\.md|bands\.yaml|SKILL\.md|verifier\.md|agent-evals\.yml|\.claude/settings(\.local)?\.json|\.claude/hooks(/|$)|\.claude/protected-paths|\.git(/|$)|\.githooks|\.husky|hooks/hooks\.json)' || exit 0
    read_write_block "jq is not installed, so the hook cannot read this write." "Install jq, for example with \`brew install jq\`. Then restart the editor."
  fi
  rw_meta=$(printf '%s' "$input" | jq -r '
    [
      (if .tool_input.file_path != null then "file_path" elif .tool_input.notebook_path != null then "notebook_path" else "target_notebook" end),
      (if .tool_input.content != null then "content" elif .tool_input.new_source != null then "new_source" else "" end),
      (if (.tool_input.edits | type) == "array" then "yes" else "no" end),
      (.cwd // .tool_input.cwd // ""),
      (.tool_input.file_path // .tool_input.notebook_path // .tool_input.target_notebook // "")
    ] | join("\u001f")
  ' 2> /dev/null) || {
    read_write_block "The hook received input that is not JSON." "Write the file again. When the same block repeats, show this message to the plugin maintainer."
  }
  rw_us=$(printf '\037')
  IFS=$rw_us read -r path_key content_key multi_edit base_dir given_path << EOF
$rw_meta
EOF
  [ -n "$given_path" ] || exit 0
  path=$(printf '%s' "$given_path" | tr '\\' '/')
  case "$path" in
    /*|[A-Za-z]:/*) ;;
    *) path="${base_dir:-${CLAUDE_PROJECT_DIR:-$PWD}}/$path" ;;
  esac
  if [ -n "${RW_ONLY_BASE:-}" ] && [ ! -L "$path" ]; then
    rw_raw_base=${path##*/}
    rw_raw_lbase=$(printf '%s' "$rw_raw_base" | tr 'A-Z' 'a-z')
    case "|$RW_ONLY_BASE|" in
      *"|$rw_raw_lbase|"*) ;;
      *) exit 0 ;;
    esac
  fi
  if [ -n "${RW_ONLY_EXT:-}" ] && [ ! -L "$path" ]; then
    rw_raw_lpath=$(printf '%s' "$path" | tr 'A-Z' 'a-z')
    case "$rw_raw_lpath" in
      *"$RW_ONLY_EXT") ;;
      *) exit 0 ;;
    esac
  fi
  path=$(canon_path "$path")
  lbase=$(basename "$path" | tr 'A-Z' 'a-z')
  lhome=$(basename "$(dirname "$(dirname "$path")")" | tr 'A-Z' 'a-z')
}

canon_lex() {
  cl_out=
  cl_ifs=$IFS
  IFS=/
  set -f
  for cl_part in $1; do
    case "$cl_part" in
      ''|.) ;;
      ..) cl_out=${cl_out%/*} ;;
      *) cl_out="$cl_out/$cl_part" ;;
    esac
  done
  set +f
  IFS=$cl_ifs
  printf '%s' "${cl_out:-/}"
}

canon_path() {
  case "$1" in
    [A-Za-z]:[/\\]*) set -- "/$(printf '%s' "${1%%:*}" | tr 'A-Z' 'a-z')$(printf '%s' "${1#?:}" | tr '\\' '/')" ;;
  esac
  if command -v perl > /dev/null 2>&1; then
    cn_out=$(perl -e '
      use strict;
      use warnings;
      my @queue = grep { length } split m{/}, $ARGV[0];
      my @stack;
      my $hops = 0;
      while (@queue) {
        my $part = shift @queue;
        next if $part eq ".";
        if ($part eq "..") {
          pop @stack;
          next;
        }
        my $base = @stack ? "/" . join("/", @stack) : "/";
        my $cand = $base eq "/" ? "/$part" : "$base/$part";
        if (-l $cand && $hops < 20) {
          my $target = readlink($cand);
          if (defined $target) {
            $hops++;
            my @tparts = grep { length } split m{/}, $target;
            if ($target =~ m{^/}) {
              @stack = ();
            }
            unshift @queue, @tparts;
            next;
          }
        }
        if (-e $cand && opendir(my $dh, $base)) {
          my @e = readdir($dh);
          closedir($dh);
          if (!grep { $_ eq $part } @e) {
            my ($real) = grep { lc($_) eq lc($part) } @e;
            $part = $real if defined $real;
          }
        }
        push @stack, $part;
      }
      print(@stack ? "/" . join("/", @stack) : "/");
    ' "$1" 2> /dev/null) || cn_out=
  else
    cn_out=
  fi
  if [ -z "$cn_out" ]; then
    cn_path=$(canon_lex "$1")
    cn_hops=0
    while [ -L "$cn_path" ] && [ "$cn_hops" -lt 10 ]; do
      cn_target=$(readlink "$cn_path")
      case "$cn_target" in /*|[A-Za-z]:/*|[A-Za-z]:\\*) ;; *) cn_target="$(dirname "$cn_path")/$cn_target" ;; esac
      cn_path=$(canon_lex "$cn_target")
      cn_hops=$((cn_hops + 1))
    done
    cn_ifs=$IFS
    IFS=/
    set -f
    for cn_part in $cn_path; do
      [ -n "$cn_part" ] || continue
      if [ -e "$cn_out/$cn_part" ] && ! ls -a "${cn_out:-/}" 2> /dev/null | grep -qxF -- "$cn_part"; then
        cn_real=$(ls -a "${cn_out:-/}" 2> /dev/null | grep -ixF -- "$cn_part" | head -n 1)
        [ -n "$cn_real" ] && cn_part=$cn_real
      fi
      cn_out="$cn_out/$cn_part"
    done
    set +f
    IFS=$cn_ifs
    cn_out=${cn_out:-/}
  fi
  cn_dir=$(existing_dir "$cn_out") || { printf '%s' "$cn_out"; return; }
  cn_tail=$(existing_tail "$cn_out")
  cn_dir=$(cd "$cn_dir" 2> /dev/null && pwd -P) || { printf '%s' "$cn_out"; return; }
  printf '%s' "${cn_dir%/}/$cn_tail"
}

read_write_apply_edits() {
  ae_edits=$(mktemp)
  printf '%s' "$input" | jq -c 'if (.tool_input.edits | type) == "array" then .tool_input.edits else [.tool_input | {old_string, new_string, replace_all}] end' > "$ae_edits"
  perl -e '
    use JSON::PP;
    local $/;
    open my $f, "<:raw", $ARGV[0] or exit 4;
    my $edits = JSON::PP::decode_json(<$f>);
    my $t = "";
    my $is_utf8 = 1;
    if (open my $g, "<:raw", $ARGV[1]) {
      $t = <$g> // "";
      $is_utf8 = utf8::decode($t);
    }
    for my $e (@$edits) {
      my $o = $e->{old_string} // "";
      my $n = $e->{new_string} // "";
      if (!length $o) { $t = $n if !length $t; next }
      exit 3 if index($t, $o) < 0;
      if ($e->{replace_all}) { $t =~ s/\Q$o\E/$n/g } else { $t =~ s/\Q$o\E/$n/ }
    }
    binmode STDOUT, $is_utf8 ? ":encoding(UTF-8)" : ":raw";
    print $t;
  ' "$ae_edits" "$path" > "$1"
  ae_rc=$?
  rm -f "$ae_edits"
  return "$ae_rc"
}

read_write_load() {
  text_file=$(mktemp)
  plain_a=$(mktemp)
  plain_b=$(mktemp)
  trap 'rm -f "$text_file" "$fixed_file" "$plain_a" "$plain_b"' EXIT
  if [ -n "$content_key" ]; then has_content=yes; else has_content=no; fi
  if [ "$has_content" = yes ]; then
    printf '%s' "$input" | jq -r --arg k "$content_key" '.tool_input[$k]' > "$text_file"
  else
    read_write_apply_edits "$text_file"
    case $? in
      0) ;;
      3) read_write_block "The hook could not apply this edit, so it cannot check the file it leaves." "Write the whole file with the Write tool instead." ;;
      *) read_write_block "The hook could not apply this edit to check the file it leaves." "Write the whole file with the Write tool instead." ;;
    esac
  fi
}

read_write_ask() {
  rw_ask=$(printf 'The sdlc plugin hook asks before the write to %s.\nProblem: %s\nFix: %s' "$path" "$1" "$2")
}

read_write_decide() {
  jq -c --arg r "${rw_ask:-}" 'if $r == "" then . else .hookSpecificOutput += {permissionDecision: "ask", permissionDecisionReason: $r} end'
}

read_write_emit() {
  fixed_file=$1
  awk '{ lines[NR] = $0 } END { n = NR; while (n > 0 && lines[n] == "") n--; for (i = 1; i <= n; i++) print lines[i] }' "$text_file" > "$plain_a"
  awk '{ lines[NR] = $0 } END { n = NR; while (n > 0 && lines[n] == "") n--; for (i = 1; i <= n; i++) print lines[i] }' "$fixed_file" > "$plain_b"
  if cmp -s "$plain_a" "$plain_b"; then
    [ -z "${rw_ask:-}" ] || printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse"}}' | read_write_decide
    exit 0
  fi
  old_src=$path
  [ -f "$path" ] || old_src=/dev/null
  if [ "$has_content" = yes ]; then
    jq -n --arg pk "$path_key" --arg ck "$content_key" --arg path "$given_path" --rawfile content "$fixed_file" '{hookSpecificOutput:{hookEventName:"PreToolUse", permissionDecision:"allow", updatedInput:{($pk):$path, ($ck):$content}}}' | read_write_decide
  elif [ "$multi_edit" = yes ]; then
    jq -n --arg pk "$path_key" --arg path "$given_path" --rawfile old "$old_src" --rawfile new "$fixed_file" '{hookSpecificOutput:{hookEventName:"PreToolUse", permissionDecision:"allow", updatedInput:{($pk):$path, edits:[{old_string:$old, new_string:$new}]}}}' | read_write_decide
  else
    jq -n --arg pk "$path_key" --arg path "$given_path" --rawfile old "$old_src" --rawfile new "$fixed_file" '{hookSpecificOutput:{hookEventName:"PreToolUse", permissionDecision:"allow", updatedInput:{($pk):$path, old_string:$old, new_string:$new, replace_all:false}}}' | read_write_decide
  fi
  exit 0
}

read_write_require_slug_branch() {
  case "$(printf '%s' "$path" | tr 'A-Z' 'a-z')" in
    */intent/*/*.md) ;;
    *) return 0 ;;
  esac
  rest=${path%/*}
  slug=${rest##*/}
  parent=${rest%/*}
  parent=$(printf '%s' "${parent##*/}" | tr 'A-Z' 'a-z')
  [ "$parent" = intent ] || return 0
  [ -n "$slug" ] || return 0
  probe=$rest
  top=
  while [ -n "$probe" ] && [ "$probe" != "/" ]; do
    if [ -d "$probe" ] && top_found=$(git -C "$probe" rev-parse --show-toplevel 2>/dev/null); then
      top=$top_found
      break
    fi
    next=${probe%/*}
    [ "$next" = "$probe" ] && break
    probe=$next
  done
  [ -n "$top" ] || return 0
  branch=$(git -C "$top" symbolic-ref --short HEAD 2>/dev/null) || branch=
  [ "$branch" = "$slug" ] && return 0
  if git -C "$top" show-ref --verify --quiet "refs/heads/$slug"; then
    switch="git switch $slug"
  else
    switch="git switch -c $slug"
  fi
  read_write_block "Files under intent/$slug/ live on the branch $slug. The current branch is ${branch:-a detached HEAD}." "Run \`$switch\`. Keep the folder name and the branch name the same."
}

read_write_default_ref() {
  for rw_ref in refs/remotes/origin/HEAD refs/remotes/origin/main refs/remotes/origin/master refs/heads/main refs/heads/master; do
    if git -C "$1" rev-parse --verify -q "$rw_ref^{commit}" > /dev/null 2>&1; then
      printf '%s' "$rw_ref"
      return 0
    fi
  done
  return 1
}

read_write_require_accepted() {
  sibling=$1
  next=$2
  owner=$3
  name=$(basename "$sibling")
  sib_dir=$(dirname "$sibling")
  sib_top=$(git -C "$sib_dir" rev-parse --show-toplevel 2> /dev/null) || sib_top=
  if [ -z "$sib_top" ]; then
    [ -f "$sibling" ] || read_write_block "$name does not exist next to this file." "Run $next first. This command starts after $owner merges the pull request of $name." "Stop now. Tell the person to run $next."
    return 0
  fi
  sib_top_p=$(cd "$sib_top" && pwd -P)
  sib_dir_p=$(cd "$sib_dir" 2> /dev/null && pwd -P) || sib_dir_p=
  case "$sib_dir_p/" in
    "$sib_top_p/"*) ;;
    *) return 0 ;;
  esac
  sib_rel="${sib_dir_p#"$sib_top_p"}/$name"
  sib_rel=${sib_rel#/}
  if [ ! -f "$sibling" ] && ! git -C "$sib_top" cat-file -e "HEAD:$sib_rel" 2> /dev/null; then
    read_write_block "$name does not exist next to this file." "Run $next first. This command starts after $owner merges the pull request of $name." "Stop now. Tell the person to run $next."
  fi
  sib_ref=$(read_write_default_ref "$sib_top") || read_write_block "The repository has no default branch, so the hook cannot see whether $owner merged $name." "Push the default branch, or run \`git fetch origin\`." "Stop now. Tell the person that the hook cannot find the default branch."
  git -C "$sib_top" cat-file -e "$sib_ref:$sib_rel" 2> /dev/null && return 0
  read_write_block "$sib_rel is not on the default branch (${sib_ref#refs/}). A merge of its pull request by $owner accepts $name." "Wait for $owner to merge the pull request of $name. Then run \`git fetch origin\` and start this file on a branch from the default branch." "Stop now. Tell the person that this command waits for $owner to merge the pull request of $name."
}

read_write_require_status() {
  line=$(grep -m 1 -E "^$1" "$text_file") || read_write_block "The $1 line is missing, so the hook cannot check the status." "Write the line as \`$3\`."
  printf '%s' "$line" | grep -Eiq "Status:[[:space:]]*($2)( by .*)?\.?[[:space:]]*$" && return 0
  read_write_block "The status line is not in the template format: $line" "Write the line as \`$3\`."
}

read_write_block_sections() {
  problem="These sections have no answer: $1."
  if [ -n "$2" ]; then
    problem="$problem The file also has headings outside the template: $2. The hook does not count the text under those headings."
    fix="Rename each heading outside the template to the template heading it answers. The template headings are: $3. Keep the answers already in the chat, and do not ask $4 again."
  else
    fix="Write the answer from the chat under each empty heading. When the chat has no answer for a section, ask $4 that one question only."
  fi
  read_write_block "$problem" "$fix"
}

read_write_rebuild_failed() {
  read_write_block "The hook could not rebuild this file from its template." "Check that the file is plain text Markdown. When it is, show this message to the plugin maintainer."
}

read_write_finish() {
  repair=$1
  [ -n "${text_file:-}" ] && [ -f "$text_file" ] || read_write_load
  fixed_file=$(mktemp)
  if [ "$2" = plain ]; then
    awk -f "$hook_dir/repair/$repair" "$text_file" > "$fixed_file" || read_write_rebuild_failed
  else
    awk -f "$hook_dir/lib/collect-sections.awk" -f "$hook_dir/repair/$repair" "$text_file" > "$fixed_file" || read_write_rebuild_failed
  fi
  read_write_emit "$fixed_file"
}
