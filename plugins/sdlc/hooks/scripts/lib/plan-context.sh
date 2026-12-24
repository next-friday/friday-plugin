
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/config.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/path.sh"

change_context() {
  top=$(git -C "$1" rev-parse --show-toplevel 2> /dev/null) || return 1
  top=$(cd "$top" && pwd -P) || return 1
  branch=$(git -C "$top" symbolic-ref --short HEAD 2> /dev/null) || return 1
  branch=$(printf "%s" "$branch" | tr "/" "-")
  change="intent/$branch"
  [ -d "$top/$change" ] || git -C "$top" cat-file -e "HEAD:$change" 2> /dev/null && return 0
  cc_slug=$branch
  while case "$cc_slug" in *-*) true ;; *) false ;; esac; do
    cc_slug=${cc_slug%-*}
    if git -C "$top" cat-file -e "HEAD:intent/$cc_slug/plan.md" 2> /dev/null; then
      change="intent/$cc_slug"
      return 0
    fi
  done
  return 1
}

incident_context() {
  top=$(git -C "$1" rev-parse --show-toplevel 2> /dev/null) || return 1
  top=$(cd "$top" && pwd -P) || return 1
  branch=$(git -C "$top" symbolic-ref --short HEAD 2> /dev/null) || return 1
  branch=$(printf "%s" "$branch" | tr "/" "-")
  [ -d "$top/intent/$branch" ] && return 1
  [ -f "$top/incidents/$branch.md" ] || git -C "$top" cat-file -e "HEAD:incidents/$branch.md" 2> /dev/null
}

accepted_plan() {
  accepted_commit=$(git -C "$top" log -1 --format=%H -- "$change/plan.md" 2> /dev/null)
  [ -n "${accepted:-}" ] && rm -f "$accepted"
  accepted=
  [ -n "$accepted_commit" ] || return 1
  accepted=$(mktemp)
  git -C "$top" show "$accepted_commit:$change/plan.md" > "$accepted" 2> /dev/null && return 0
  rm -f "$accepted"
  accepted=
  return 1
}

plan_lists() {
  awk -v want="$1" '
    /^##[[:space:]]+/ { on = (tolower($0) ~ /^##[[:space:]]+files that change[[:space:]]*$/); next }
    on {
      line = $0
      while ((i = index(line, want)) > 0) {
        before = (i == 1) ? "" : substr(line, i - 1, 1)
        after = substr(line, i + length(want), 1)
        if (after == ".") after = substr(line, i + length(want) + 1, 1)
        if (before !~ /[A-Za-z0-9_.\/-]/ && after !~ /[A-Za-z0-9_\/-]/) found = 1
        line = substr(line, i + 1)
      }
    }
    END { exit found ? 0 : 1 }
  ' "$2"
}

small_fix_plan() {
  grep -Eiq '^# Plan:.*\(small bug fix\)[[:space:]]*$'
}

small_fix_risk() {
  awk '
    /^##[[:space:]]+/ { on = (tolower($0) ~ /^##[[:space:]]+files that change[[:space:]]*$/); next }
    on { gsub(/[[:space:]`"\047,;]+/, "\n"); print }
  ' "$1" | sed -E 's/[.:]+$//' | grep '[./]' | grep -viE '\.md$' | sort -u | while IFS= read -r sfr_path; do
    printf '%s' "$sfr_path" | sed -E 's/([a-z0-9])([A-Z])/\1-\2/g' | grep -Eiq -- "$(hook_config_value spec-required-paths.txt path)" && printf '%s ' "$sfr_path"
  done | sed 's/ $//'
}

SMALL_FIX_STEP="Take the path out of the plan. When the fix needs that path, run /sdlc:intent first, then /sdlc:spec. The product owner merges the pull request of each file. Then run /sdlc:plan."
SMALL_FIX_STOP="Stop now. Tell the person that this fix takes the full order. Do not rename or split a path to pass this check."

test_change_allowed() {
  tca_commit=$(accepted=; accepted_plan || exit 1; rm -f "$accepted"; printf '%s' "$accepted_commit") || return 0
  ! git -C "$top" log --format=%s "$tca_commit..HEAD" -- "$1" 2> /dev/null | grep -qE '^test(\(|:)'
}

is_test_path() {
  itp_name=${1##*/}
  itp_path="/$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
  itp_skip=no
  while IFS='=' read -r itp_kind itp_pattern; do
    [ -n "$itp_pattern" ] || continue
    case "$itp_kind" in
      exclude)
        case "$itp_name" in $itp_pattern) itp_skip=yes ;; esac
        ;;
      name)
        [ "$itp_skip" = yes ] || { case "$itp_name" in $itp_pattern) return 0 ;; esac; }
        ;;
      path)
        case "$itp_path" in $itp_pattern) return 0 ;; esac
        ;;
    esac
  done < "$(hook_config_path test-patterns.txt)"
  return 1
}

repo_relative() {
  rr_dir=$(existing_dir "$1") || return 1
  rr_tail=$(existing_tail "$1")
  rr_dir=$(cd "$rr_dir" 2> /dev/null && pwd -P) || return 1
  case "$rr_dir/" in "$top/"*) ;; *) return 1 ;; esac
  rr_rel="${rr_dir#"$top"}/$rr_tail"
  printf '%s' "${rr_rel#/}"
}

read_write_raw_check() {
  rwc_cwd=$(json_cwd "$input")
  rwc_path=
  if command -v perl > /dev/null 2>&1; then
    rwc_path=$(printf '%s' "$input" | perl -MJSON::PP -0777 -ne '
      my $d = eval { decode_json($_) };
      exit 1 unless ref($d) eq "HASH";
      my $ti = ref($d->{tool_input}) eq "HASH" ? $d->{tool_input} : {};
      my $p = $ti->{file_path} // $ti->{notebook_path} // $ti->{target_notebook} // "";
      print $p if defined $p;
    ' 2> /dev/null) || rwc_path=
  fi
  if [ -z "$rwc_path" ]; then
    rwc_path=$(printf '%s' "$input" | tr '\n' ' ' | sed -nE 's/.*"(file_path|notebook_path|target_notebook)"[[:space:]]*:[[:space:]]*"([^"\\]*)".*/\2/p')
  fi
  rwc_path=$(printf '%s' "$rwc_path" | tr '\\' '/')
  case "$rwc_path" in
    /*|[A-Za-z]:/*) ;;
    *) rwc_path="${rwc_cwd:-${CLAUDE_PROJECT_DIR:-$PWD}}/$rwc_path" ;;
  esac
  rwc_hops=0
  while [ -L "$rwc_path" ] && [ "$rwc_hops" -lt 10 ]; do
    rwc_link=$(readlink "$rwc_path") || break
    case "$rwc_link" in
      /*) rwc_path=$rwc_link ;;
      *) rwc_path="$(dirname "$rwc_path")/$rwc_link" ;;
    esac
    rwc_hops=$((rwc_hops + 1))
  done
  rwc_dir=$(existing_dir "$rwc_path") || return 0
  rwc_top=$(git -C "$rwc_dir" rev-parse --show-toplevel 2> /dev/null) || return 0
  [ -d "$rwc_top/intent" ] || [ -d "$rwc_top/incidents" ] || [ -f "$rwc_top/.claude/protected-paths" ] || return 0
  path=$rwc_path
  read_write_block "jq is not installed, so the hook cannot read this write, and this repository has intent/, incidents/, or protected paths that the hooks guard." "Install jq, for example with \`brew install jq\`. Then restart the editor from a shell where jq is on the PATH." "Stop now. Show this message to the engineer."
}
