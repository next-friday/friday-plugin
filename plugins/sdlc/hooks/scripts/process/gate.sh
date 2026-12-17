#!/bin/bash
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
input=$(cat)
case "$(printf '%s' "$input" | tr -d '"'\''\\' | tr 'A-Z' 'a-z')" in
  *push* | *gh* | *git* | *mcp__*) ;;
  *) exit 0 ;;
esac
. "$root/lib/shell-command.sh"
. "$root/lib/check-command.sh"

block() {
  {
    echo "The sdlc plugin hook blocked this $1."
    echo "Problem: $2"
    echo "Fix: $3"
    echo "Retry: ${4:-Do the fix yourself, then run it again.}"
  } >&2
  exit 2
}

repo_top() {
  rt_top=$(git -C "$1" rev-parse --show-toplevel 2> /dev/null) || return 1
  [ "${SDLC_HOOK_SCOPE:-all}" != repo ] || shell_is_sdlc_repo_dir "$rt_top" || return 1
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
  rc_out=$(GIT_TERMINAL_PROMPT=0 git -C "$1" ls-remote origin "$2" 2> /dev/null) || return 3
  rc_sha=$(printf '%s\n' "$rc_out" | awk 'NR == 1 { print $1 }')
  [ -n "$rc_sha" ] || return 1
  git -C "$1" cat-file -e "$rc_sha^{commit}" 2> /dev/null || GIT_TERMINAL_PROMPT=0 git -C "$1" fetch -q origin "$2" 2> /dev/null
  git -C "$1" cat-file -e "$rc_sha^{commit}" 2> /dev/null || return 2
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
  gp_found=$(perl "$root/process/suppression.pl" --diff "$gb_base" "$1" 2> /dev/null)
  gp_status=$?
  gp_branch=$(git -C "$1" symbolic-ref -q --short HEAD 2> /dev/null)
  if [ $gp_status -eq 1 ] && gp_sent=$(remote_commit "$1" "refs/heads/$gp_branch"); then
    gp_found=$(perl "$root/process/suppression.pl" --diff "$gp_sent" "$1" 2> /dev/null)
    gp_status=$?
  fi
  [ $gp_status -eq 0 ] || [ $gp_status -eq 1 ] || block "$2" "The suppression check could not run (exit $gp_status)." "Make sure perl and git work in this repository, run \`git fetch origin\`, then run the command again."
  [ $gp_status -ne 1 ] || block "$2" "This branch adds a suppression or skips a test: $gp_found" "Fix the code that the tool reports, keep every test running, and commit." "When the suppression is right, stop and tell the person why. Give the person one command, \`git push -u origin $gp_branch\`. After that push, this gate passes."
}

gate_format() {
  while IFS= read -r gf_file; do
    case "$(printf '%s' "$gf_file" | tr 'A-Z' 'a-z')" in
      intent/*/intent.md) gf_check=check-intent.sh ;;
      intent/*/spec.md) gf_check=check-spec.sh ;;
      intent/*/plan.md) gf_check=check-plan.sh ;;
      incidents/*.md) gf_check=check-incident.sh ;;
      *) continue ;;
    esac
    command -v jq > /dev/null 2>&1 || block "$2" "jq is not installed, so the hook cannot check $gf_file." "Install jq, then run it again."
    gf_why=$(git -C "$1" show "HEAD:$gf_file" | jq -Rs --arg p "$1/$gf_file" '{tool_input:{file_path:$p,content:.}}' | RW_FORMAT_ONLY=1 sh "$root/write/$gf_check" 2>&1 > /dev/null) ||
      block "$2" "The committed $gf_file breaks its format. $(printf '%s\n' "$gf_why" | sed -n 's/^Problem: //p')" "$(printf '%s\n' "$gf_why" | sed -n 's/^Fix: //p') Then commit the file." "$(printf '%s\n' "$gf_why" | sed -n 's/^Retry: //p')"
  done < <(git -C "$1" -c core.quotePath=false diff --name-only --diff-filter=AMR "$gb_base...HEAD" 2> /dev/null)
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
  gc_tree=$(git -C "$1" rev-parse 'HEAD^{tree}' 2> /dev/null) || return 0
  grep -qx "$gc_tree" "$gc_git/sdlc-verified" 2> /dev/null && return 0
  gc_files=$(git -C "$1" diff --name-only "$gb_base...HEAD" 2> /dev/null)
  if [ -n "$gc_files" ] && ! printf '%s\n' "$gc_files" | grep -qvE '^(intent|incidents)/'; then
    return 0
  fi
  block "$2" "The Check command \`$gc_check\` has not passed on the commit you are sending." "Commit your work, then run \`bash \"$root/process/verify.sh\" && git push\` in this repository, with your push arguments after \`git push\`. It pushes only when the Check command passes. When the check also fails without your change, stop and tell the person. That person decides to fix it first or to push from their own terminal."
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
    create_pull_request | update_pull_request | issue_write | create_issue | update_issue | push_files | create_or_update_file | delete_file | merge_pull_request | enable_pr_auto_merge | create_pull_request_review | submit_pending_pull_request_review | pull_request_review_write | create_and_submit_pull_request_review) ;;
    *) exit 0 ;;
  esac
  mg_top=$(repo_top "${mg_cwd:-$PWD}") || exit 0
  if [ -n "$mg_owner" ] && [ -n "$mg_repo" ] && other_repo "$mg_top" "$mg_owner/$mg_repo"; then
    exit 0
  fi
  mg_body=$(mktemp)
  printf '%s' "$input" | perl -MJSON::PP -0777 -ne 'binmode STDOUT, ":utf8"; my $d = decode_json($_); print $d->{tool_input}{body} // ""' > "$mg_body"
  trap 'rm -f "$mg_body"' EXIT
  case "$mg_action" in
    merge_pull_request | enable_pr_auto_merge) block "tool call" "$mg_tool merges a pull request. The code owner merges." "Leave the merge to the code owner and say that the pull request is ready." "Stop and show this message to the person." ;;
    push_files | create_or_update_file | delete_file)
      block "tool call" "$mg_tool commits on GitHub, so the commit hooks and the Check command never run on that commit." "Commit in the local repository, run \`bash \"$root/process/verify.sh\"\`, and use \`git push\`."
      ;;
    create_pull_request_review | submit_pending_pull_request_review | pull_request_review_write | create_and_submit_pull_request_review)
      printf '%s' "$input" | grep -Eiq '"event"[[:space:]]*:[[:space:]]*"approve"' && block "tool call" "$mg_tool approves a pull request. The code owner approves." "Leave the approval to the code owner. Post the review as a comment." "Stop and show this message to the person."
      ;;
    create_pull_request)
      gate_template "$mg_top" pr "$mg_body" "tool call"
      send_base "$mg_top"
      gate_suppression "$mg_top" "tool call"
      gate_format "$mg_top" "tool call"
      gate_check "$mg_top" "tool call"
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

gate_send() {
  gs_top=$(repo_top "$1") || gs_top=$(repo_top "$cwd") || return 0
  if [ "$chained" = yes ] && [ -n "$(check_command "$gs_top")" ]; then
    block "command" "The command changes commits and sends them in one call, so the hook cannot tell what gets sent." "Run the git commands first, then run the push or the pull request command on its own."
  fi
  send_base "$gs_top"
  gate_suppression "$gs_top" "command"
  gate_format "$gs_top" "command"
  verified_push || gate_check "$gs_top" "command"
}

shell_invocations push "$SDLC_BASH_SCAN"
for i in "${!inv_dir[@]}"; do
  case " ${inv_args[$i]} " in
    *' --dry-run '* | *' -n '* | *' --delete '* | *' -d '* | *' :'*) continue ;;
  esac
  gate_send "${inv_dir[$i]}"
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
  fi
done << SEGMENTS
$segments
SEGMENTS
exit 0
