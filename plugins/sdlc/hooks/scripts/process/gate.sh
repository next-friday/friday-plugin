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
  gb_base=$(remote_commit "$1" HEAD) || gb_base=$(default_base "$1") || gb_base=
}

gate_suppression() {
  [ -n "$gb_base" ] || return 0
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

mcp_gate() {
  mg_meta=$(printf '%s' "$input" | perl -MJSON::PP -0777 -ne '
    my $d = eval { decode_json($_) };
    exit 0 unless ref($d) eq "HASH";
    my $i = ref($d->{tool_input}) eq "HASH" ? $d->{tool_input} : {};
    binmode STDOUT, ":utf8";
    print join("\x1f", map { defined $_ ? $_ : "" } $d->{tool_name}, $d->{cwd}, $i->{owner}, $i->{repo});
  ')
  IFS=$(printf '\037') read -r mg_tool mg_cwd mg_owner mg_repo << META
$mg_meta
META
  case "$mg_tool" in mcp__*__*) ;; *) exit 0 ;; esac
  mg_action=$(printf '%s' "${mg_tool##*__}" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g; s/-/_/g' | tr 'A-Z' 'a-z')
  case "$mg_action" in
    create_pull_request | merge_pull_request | enable_pr_auto_merge | create_pull_request_review | submit_pending_pull_request_review | pull_request_review_write | create_and_submit_pull_request_review) ;;
    *) exit 0 ;;
  esac
  mg_top=$(repo_top "${mg_cwd:-$PWD}") || exit 0
  if [ -n "$mg_owner" ] && [ -n "$mg_repo" ] && other_repo "$mg_top" "$mg_owner/$mg_repo"; then
    exit 0
  fi
  case "$mg_action" in
    merge_pull_request | enable_pr_auto_merge) ask "tool call" "$mg_tool merges a pull request. The code owner merges." "Leave the merge to the code owner and say that the pull request is ready." ;;
    create_pull_request_review | submit_pending_pull_request_review | pull_request_review_write | create_and_submit_pull_request_review)
      printf '%s' "$input" | grep -Eiq '"event"[[:space:]]*:[[:space:]]*"approve"' && ask "tool call" "$mg_tool approves a pull request. The code owner approves." "Leave the approval to the code owner. Post the review as a comment."
      ;;
    create_pull_request)
      send_base "$mg_top"
      gate_suppression "$mg_top" "tool call"
      gate_check "$mg_top" "tool call"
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
gh_re='^ *((\{|\(|!|if|then|else|elif|do|while|until) +)*([A-Za-z_][A-Za-z0-9_]*=[^ ]* +)*(([^ ]*/)?(env|command|exec|time|nohup|sudo|nice|timeout|ionice|stdbuf|caffeinate|doas)( +-[^ ]+( +[^ -][^ ]*)?| +[0-9][0-9.]*[smhd]?| +[A-Za-z_][A-Za-z0-9_]*=[^ ]*)* +)*([^ ]*/)?gh( +[^ ]+)* +pr( +-[^ ]+( +[^ -][^ ]*)?)* +create( |$)'
moves='(^|[^A-Za-z0-9_.-])git( +[^ ]+)* +(commit|merge|rebase|cherry-pick|pull|am|revert|reset|checkout|switch)( |$)'
chained=no
printf '%s\n' "$segments" | grep -Eq "$moves" && chained=yes

gate_send() {
  gs_top=$(repo_top "$1") || gs_top=$(repo_top "$cwd") || return 0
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
while IFS= read -r seg; do
  if [[ $seg =~ $cd_re ]]; then
    dir=$(shell_resolve_dir "${BASH_REMATCH[3]}" "$dir")
    continue
  fi
  [[ $seg =~ $gh_re ]] || continue
  top=$(repo_top "$dir") || continue
  if [[ $seg =~ $repo_re ]] && other_repo "$top" "${BASH_REMATCH[3]}"; then
    continue
  fi
  gate_send "$dir"
done << SEGMENTS
$segments
SEGMENTS
exit 0
