#!/bin/bash
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
command -v perl > /dev/null 2>&1 && perl -e 'exit("a" =~ s/a/b/r eq "b" ? 0 : 1)' > /dev/null 2>&1 || exit 0
input=$(cat)
case "$(printf '%s' "$input" | tr -d '"'\''\\' | tr 'A-Z' 'a-z')" in
  *push* | *gh* | *git* | *mcp__*) ;;
  *) exit 0 ;;
esac
. "$root/lib/shell-command.sh"
. "$root/lib/check-command.sh"

block() {
  printf 'The sdlc plugin hook blocked this %s.\nProblem: %s\nFix: %s\nRetry: %s\n' "$1" "$2" "$3" "${4:-Fix the cause, then run the command again one time. When the same block repeats, stop and show this message to the person.}" >&2
  exit 2
}

ask() {
  shell_ask "$(printf 'The sdlc plugin hook asks before this %s.\nProblem: %s\nFix: %s' "$1" "$2" "$3")"
  exit 0
}

repo_top() {
  rt_top=$(git -C "$1" rev-parse --show-toplevel 2> /dev/null) || return 1
  [ "${SDLC_HOOK_SCOPE:-repo}" != repo ] || shell_is_sdlc_repo_dir "$rt_top" || return 1
  printf '%s' "$rt_top"
}

other_repo() {
  or_url=$(git -C "$1" remote get-url origin 2> /dev/null) || return 1
  or_url=${or_url%/}
  or_url=$(printf '%s' "${or_url%.git}" | tr 'A-Z' 'a-z')
  or_want=$(printf '%s' "${2%.git}" | tr 'A-Z' 'a-z')
  case "$or_url" in *[/:]"$or_want") return 1 ;; esac
  return 0
}

default_base() {
  git -C "$1" symbolic-ref -q --short refs/remotes/origin/HEAD 2> /dev/null && return 0
  for db_name in "$(git -C "$1" config init.defaultBranch 2> /dev/null)" main master trunk; do
    [ -n "$db_name" ] || continue
    git -C "$1" rev-parse -q --verify "refs/remotes/origin/$db_name^{commit}" > /dev/null 2>&1 && { printf 'origin/%s' "$db_name"; return 0; }
  done
  return 1
}

remote_commit() {
  rc_sha=$(git -C "$1" rev-parse -q --verify "refs/remotes/origin/${2#refs/heads/}^{commit}" 2> /dev/null) || return 1
  printf '%s' "$rc_sha"
}

send_base() {
  gb_base=$(remote_commit "$1" HEAD)
  gb_rc=$?
  if [ "$gb_rc" -eq 1 ] || [ "$gb_rc" -eq 3 ]; then
    if gb_base=$(default_base "$1"); then
      gb_rc=1
    elif [ "$gb_rc" -eq 1 ]; then
      gb_rc=4
    else
      gb_rc=2
    fi
  fi
}
gate_suppression() {
  [ "$gb_rc" -ne 2 ] || block "$2" "The hook cannot read the default branch of origin." "Run \`git fetch origin\`, then run the command again."
  [ "$gb_rc" -ne 4 ] || return 0
  gp_rev=${3:-HEAD}
  gp_found=$(perl "$root/process/suppression.pl" --diff "$gb_base" "$1" "$gp_rev" 2> /dev/null)
  gp_status=$?
  gp_branch=$gp_rev
  [ "$gp_rev" != HEAD ] || gp_branch=$(git -C "$1" symbolic-ref -q --short HEAD 2> /dev/null)
  if [ $gp_status -eq 1 ] && gp_sent=$(remote_commit "$1" "${gp_branch#refs/heads/}"); then
    gp_found=$(perl "$root/process/suppression.pl" --diff "$gp_sent" "$1" "$gp_rev" 2> /dev/null)
    gp_status=$?
  fi
  [ $gp_status -eq 0 ] || [ $gp_status -eq 1 ] || block "$2" "The suppression check could not run (exit $gp_status)." "Make sure perl and git work in this repository, run \`git fetch origin\`, then run the command again."
  [ $gp_status -ne 1 ] || block "$2" "This branch skips or disables a test: $gp_found" "Run the test again and fix the code until it passes, then commit. When the test itself is wrong, stop and show this message to the engineer."
}

verified_push() {
  for vp_run in "bash \"$root/process/verify.sh\"" "bash '$root/process/verify.sh'" "bash $root/process/verify.sh"; do
    vp_rest=${cmd#"$vp_run && git push"}
    [ "$vp_rest" != "$cmd" ] && [[ $vp_rest =~ ^(\ +[A-Za-z0-9_./:=-]+)*(\ +2\>\&1)?$ ]] && return 0
  done
  return 1
}

gate_check() {
  gc_check=$(check_command "$1")
  [ -n "$gc_check" ] || return 0
  gc_git=$(git -C "$1" rev-parse --absolute-git-dir)
  gc_rev=${3:-HEAD}
  gc_tree=$(git -C "$1" rev-parse "$gc_rev^{tree}" 2> /dev/null) || return 0
  grep -qx "$gc_tree" "$gc_git/sdlc-verified" 2> /dev/null && return 0
  gc_files=$(git -C "$1" diff --name-only "$gb_base...$gc_rev" 2> /dev/null)
  if [ -n "$gc_files" ] && ! printf '%s\n' "$gc_files" | grep -qvE '^(intent|incidents)/'; then
    return 0
  fi
  block "$2" "The Check command \`$gc_check\` has not passed on the commit you are sending." "Run \`bash \"$root/process/verify.sh\"\` first, on the branch that you send. It records a passing Check command for this commit. CI runs the Check command on the pull request too."
}

push_sources() {
  ps_remote=
  ps_any=no
  ps_skip=no
  ps_out=
  set -f
  for ps_word in $1; do
    if [ "$ps_skip" = yes ]; then
      ps_skip=no
      continue
    fi
    case "$ps_word" in
      -o | --push-option | --repo | --receive-pack | --exec) ps_skip=yes; continue ;;
      --dry-run | --delete) set +f; return 0 ;;
      --* | -o*) continue ;;
      -*[nd]*) set +f; return 0 ;;
      -* | *'>'* | *'<'*) continue ;;
    esac
    if [ -z "$ps_remote" ]; then
      ps_remote=$ps_word
      continue
    fi
    ps_any=yes
    case "$ps_word" in :?*) continue ;; esac
    ps_src=${ps_word#+}
    ps_src=${ps_src%%:*}
    ps_out="$ps_out ${ps_src:-HEAD}"
  done
  set +f
  [ "$ps_any" = yes ] || ps_out=HEAD
  printf '%s' "$ps_out"
}

sent_rev() {
  if sr_commit=$(git -C "$1" rev-parse -q --verify "$2^{commit}" 2> /dev/null) && [ "$sr_commit" != "$(git -C "$1" rev-parse -q --verify 'HEAD^{commit}' 2> /dev/null)" ]; then
    case "$(git -C "$1" rev-parse --symbolic-full-name "$2" 2> /dev/null)" in
      refs/tags/*) ;;
      *) [ -z "$(git -C "$1" rev-list -n 1 "$sr_commit" --not --remotes 2> /dev/null)" ] || { printf '%s' "$2"; return 0; } ;;
    esac
  fi
  printf 'HEAD'
}

templates() {
  case "$2" in
    pr) tp_re='^(\.github/|docs/)?pull_request_template(\.md|\.txt)?$|^(\.github/|docs/)?pull_request_template/[^/]+\.md$' ;;
    issue) tp_re='^(\.github/|docs/)?issue_template\.md$|^\.github/issue_template/[^/]+\.(md|yml|yaml)$' ;;
  esac
  git -C "$1" ls-tree -r --name-only HEAD 2> /dev/null | grep -iE "$tp_re" | grep -viE '/config\.ya?ml$'
}

gate_template() {
  gt_list=$(templates "$1" "$2")
  [ -n "$gt_list" ] || return 0
  gt_names=$(printf '%s' "$gt_list" | tr '\n' ' ')
  if [ -z "$3" ] || [ ! -f "$3" ]; then
    block "$4" "This repository has a template, and the hook found no body file to check against it: $gt_names" "Read the template, write the body to a new file with the Write tool, fill each section, and pass it as \`--body-file <path>\`. Write \`none\` under a section that does not apply."
  fi
  gt_tmp=$(mktemp)
  gt_report=
  while IFS= read -r gt_path; do
    git -C "$1" show "HEAD:$gt_path" > "$gt_tmp.${gt_path##*.}"
    gt_gaps=$(perl "$root/process/template-gaps.pl" "$gt_tmp.${gt_path##*.}" "$3")
    gt_rc=$?
    rm -f "$gt_tmp.${gt_path##*.}"
    case "$gt_rc" in
      0)
        rm -f "$gt_tmp"
        return 0
        ;;
      1) gt_report="$gt_report $gt_path: $gt_gaps." ;;
    esac
  done << LIST
$gt_list
LIST
  rm -f "$gt_tmp"
  [ -n "$gt_report" ] || return 0
  block "$4" "The body does not follow the repository template.$gt_report" "Keep the headings of one template, fill each one, and write \`none\` under a section that does not apply. An issue form field becomes a \`### <label>\` heading. Tick only the boxes that are true, and add one line of your own under a section that holds only boxes."
}

gate_evidence() {
  [ "$gb_rc" -ne 2 ] && [ "$gb_rc" -ne 4 ] || return 0
  ge_slug=$(git -C "$1" symbolic-ref -q --short HEAD 2> /dev/null | tr '/' '-')
  while ! git -C "$1" cat-file -e "HEAD:intent/$ge_slug/plan.md" 2> /dev/null; do
    case "$ge_slug" in *-*) ge_slug=${ge_slug%-*} ;; *) return 0 ;; esac
  done
  ge_paths=$(git -C "$1" diff --name-only "$gb_base...HEAD" 2> /dev/null | grep -vE '^(intent|incidents)/' | grep -ivE '\.md$') || return 0
  ge_files=$(git -C "$1" ls-tree --name-only HEAD "intent/$ge_slug/evidence/" 2> /dev/null)
  if [ -n "$ge_files" ]; then
    ge_screen=$(printf '%s\n' "$ge_paths" | grep -iE '\.(tsx|jsx|vue|svelte|astro|html|css|scss|sass|less)$' | grep -ivE '\.(test|spec|stories)\.|(^|/)__tests__/' | head -n 1)
    [ -n "$ge_screen" ] || return 0
    printf '%s\n' "$ge_files" | grep -qiE '\.(png|jpg|webm|mp4)$' && return 0
    ask "$2" "$ge_screen changes a screen, and intent/$ge_slug/evidence/ holds no screenshot, so nothing shows that anyone tested the screen in a browser." "Allow it only when the change alters nothing that a person sees. Otherwise deny it. The agent then opens the changed screen in a browser, clicks through the flow, and commits a screenshot of each state before the pull request."
  fi
  ask "$2" "intent/$ge_slug/evidence/ is empty, so nothing shows that a verifier ran this code." "Allow it only when the verifier ran and saved no file, or when the change has nothing to run. Otherwise deny it. The agent then runs the verifier and commits its evidence before the pull request."
}

mcp_gate() {
  mg_meta=$(printf '%s' "$input" | perl -MJSON::PP -0777 -ne '
    my $d = eval { decode_json($_) };
    exit 0 unless ref($d) eq "HASH";
    my $i = ref($d->{tool_input}) eq "HASH" ? $d->{tool_input} : {};
    binmode STDOUT, ":utf8";
    print join("\x1f", map { defined $_ ? $_ : "" } $d->{tool_name}, $d->{cwd}, $i->{owner}, $i->{repo}, $i->{method}, (defined $i->{body} ? 1 : 0));
  ')
  IFS=$(printf '\037') read -r mg_tool mg_cwd mg_owner mg_repo mg_method mg_has_body << META
$mg_meta
META
  case "$mg_tool" in mcp__*__*) ;; *) exit 0 ;; esac
  mg_action=$(printf '%s' "${mg_tool##*__}" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g; s/-/_/g' | tr 'A-Z' 'a-z')
  case "$mg_action" in
    create_pull_request | update_pull_request | issue_write | create_issue | update_issue | merge_pull_request | enable_pr_auto_merge | create_pull_request_review | submit_pending_pull_request_review | pull_request_review_write | create_and_submit_pull_request_review) ;;
    *) exit 0 ;;
  esac
  mg_top=$(repo_top "${mg_cwd:-$PWD}") || exit 0
  if [ -n "$mg_owner" ] && [ -n "$mg_repo" ] && other_repo "$mg_top" "$mg_owner/$mg_repo"; then
    exit 0
  fi
  mg_body=$(mktemp)
  printf '%s' "$input" | perl -MJSON::PP -0777 -ne 'binmode STDOUT, ":utf8"; my $d = decode_json($_); print $d->{tool_input}{body} // ""' > "$mg_body"
  trap 'shell_ask_flush; rm -f "$mg_body"' EXIT
  case "$mg_action" in
    merge_pull_request | enable_pr_auto_merge) ask "tool call" "$mg_tool merges a pull request. The code owner merges." "Leave the merge to the code owner and say that the pull request is ready." ;;
    create_pull_request_review | submit_pending_pull_request_review | pull_request_review_write | create_and_submit_pull_request_review)
      printf '%s' "$input" | grep -Eiq '"event"[[:space:]]*:[[:space:]]*"approve"' && ask "tool call" "$mg_tool approves a pull request. The code owner approves." "Leave the approval to the code owner. Post the review as a comment."
      ;;
    create_pull_request)
      gate_template "$mg_top" pr "$mg_body" "tool call"
      send_base "$mg_top"
      gate_suppression "$mg_top" "tool call"
      gate_check "$mg_top" "tool call"
      gate_evidence "$mg_top" "tool call"
      ;;
    update_pull_request) [ "$mg_has_body" != 1 ] || gate_template "$mg_top" pr "$mg_body" "tool call" ;;
    *)
      if [ "$mg_has_body" = 1 ] || [ "$mg_method" = create ] || [ "$mg_action" = create_issue ]; then
        gate_template "$mg_top" issue "$mg_body" "tool call"
      fi
      ;;
  esac
  exit 0
}

case "$input" in
  *'"tool_name"'*mcp__*)
    if printf '%s' "$input" | perl -MJSON::PP -0777 -ne 'my $d = eval { decode_json($_) }; exit(ref($d) eq "HASH" && ($d->{tool_name} // "") =~ /^mcp__/ ? 0 : 1)'; then
      mcp_gate
    fi
    ;;
esac

shell_command_read "$input"
[ -n "$cmd" ] || exit 0
shell_prime_cache
segments=$SDLC_BASH_SEGMENTS
gh_re='^ *((\{|\(|!|if|then|else|elif|do|while|until) +)*([A-Za-z_][A-Za-z0-9_]*=[^ ]* +)*(([^ ]*/)?(env|command|exec|time|nohup|sudo|nice|timeout|ionice|stdbuf|caffeinate|doas)( +-[^ ]+( +[^ -][^ ]*)?| +[0-9][0-9.]*[smhd]?| +[A-Za-z_][A-Za-z0-9_]*=[^ ]*)* +)*([^ ]*/)?gh( +[^ ]+)* +(pr|issue)( +-[^ ]+( +[^ -][^ ]*)?)* +(create|edit)( |$)'
moves='(^|[^A-Za-z0-9_.-])git( +[^ ]+)* +(commit|merge|rebase|cherry-pick|pull|am|revert|reset|checkout|switch)( |$)'
chained=no
printf '%s\n' "$segments" | grep -Eq "$moves" && chained=yes

common_dir() {
  git -C "$1" rev-parse --path-format=absolute --git-common-dir 2> /dev/null
}

plain_push_re=$'^[ \t]*(cd[ \t]+[^- \t\n;&|()<>$`\\][^ \t\n;&|()<>$`\\]*[ \t]*(&&|;|\n)[ \t]*)?git([ \t]+-C[ \t]+[^ \t\n;&|()<>$`\\]+)?[ \t]+push([ \t][^\n;&|()<>$`\\]*)?(2>&1[ \t]*)?([|][ \t]*(tail|head)[ \t]+[-n0-9 ]+)?[ \t\n]*$'
other_repo_push() {
  [[ $(printf '%s' "$cmd" | tr -d "\"'") =~ $plain_push_re ]] || return 1
  op_dir=$(common_dir "$1") || return 1
  [ "$op_dir" != "$(common_dir "$cwd")" ]
}

gate_send() {
  if ! gs_top=$(repo_top "$1"); then
    other_repo_push "$1" && return 0
    gs_top=$(repo_top "$cwd") || return 0
  fi
  if [ "$chained" = yes ] && [ -n "$(check_command "$gs_top")" ]; then
    block "command" "The command changes commits and sends them in one call, so the hook cannot tell what gets sent." "Run the git commands first, then run the push or the pull request command on its own."
  fi
  send_base "$gs_top"
  gs_rev=${2:-HEAD}
  gate_suppression "$gs_top" "command" "$gs_rev"
  { [ "$gs_rev" = HEAD ] && verified_push; } || gate_check "$gs_top" "command" "$gs_rev"
}

shell_invocations push "$SDLC_BASH_SCAN"
for i in "${!inv_dir[@]}"; do
  for gs_src in $(push_sources "${inv_args[$i]}"); do
    gate_send "${inv_dir[$i]}" "$(sent_rev "${inv_dir[$i]}" "$gs_src")"
  done
done

dir=$cwd
cd_re='^ *(cd|pushd)( +-[A-Za-z]+)* +([^ ]+) *$'
repo_re='(^| )(-R|--repo)[= ]+([^ ]+)'
kind_re='(pr|issue)( +-[^ ]+( +[^ -][^ ]*)?)* +(create|edit)( |$)'
while IFS= read -r seg; do
  if [[ $seg =~ $cd_re ]]; then
    dir=$(shell_resolve_dir "${BASH_REMATCH[3]}" "$dir")
    continue
  fi
  [[ $seg =~ $gh_re ]] || continue
  [[ ${BASH_REMATCH[0]} =~ $kind_re ]] || continue
  kind=${BASH_REMATCH[1]}
  action=${BASH_REMATCH[4]}
  top=$(repo_top "$dir") || continue
  if [[ $seg =~ $repo_re ]] && other_repo "$top" "${BASH_REMATCH[3]}"; then
    continue
  fi
  body=$(printf '%s' "$seg" | perl -0777 -ne 'while (/\bgh\b[^;&|\n]*?\b(?:pr|issue)\b[^;&|\n]*?\b(?:create|edit)\b([^;&|\n]*)/g) { my $t = $1; print(($t =~ /(?:^|\s)(?:--body-file|-F)(?:=|\s+)(?:"([^"]*)"|\x27([^\x27]*)\x27|([^\s;&|)]+))/ ? ($1 // $2 // $3) : ""), "\n") }' | head -n 1)
  body_alt=
  if [ -n "$body" ]; then
    while IFS= read -r gb_raw; do
      [ "$(printf "%s" "$gb_raw" | tr " " "_")" = "$body" ] && [ "$gb_raw" != "$body" ] && { body_alt=$gb_raw; break; }
      [ "${gb_raw%% *}" = "$body" ] && [[ $seg == *"$gb_raw"* ]] && { body=$gb_raw; break; }
    done << RAWBODY
$(printf '%s' "$input" | perl -MJSON::PP -0777 -ne 'my $d = eval { decode_json($_) } or exit; my $c = $d->{tool_input}{command} // ""; while ($c =~ /\bgh\b[^;&|\n]*?\b(?:pr|issue)\b[^;&|\n]*?\b(?:create|edit)\b((?:[^;&|\n"\x27]|"[^"]*"|\x27[^\x27]*\x27)*)/g) { my $s = $1; print "$1$2\n" while $s =~ /(?:--body-file|-F)(?:=|\s+)(?:"([^"]*)"|\x27([^\x27]*)\x27)/g }')
RAWBODY
  fi
  [ -z "$body" ] || body=$(shell_resolve_dir "$body" "$dir")
  [ -z "$body_alt" ] || body_alt=$(shell_resolve_dir "$body_alt" "$dir")
  if [ -n "$body_alt" ]; then
    [ ! -e "$body" ] || gate_template "$top" "$kind" "$body" "command"
    body=$body_alt
  fi
  has_body=no
  [[ " $seg " =~ \ (--body|--body-file|-b|-F)[=\ ] ]] && has_body=yes
  if [ "$action" = create ] || [ "$has_body" = yes ]; then
    gate_template "$top" "$kind" "$body" "command"
  fi
  if [ "$kind" = pr ] && [ "$action" = create ]; then
    gate_send "$dir"
    gate_evidence "$top" "command"
  fi
done << SEGMENTS
$segments
SEGMENTS
exit 0
