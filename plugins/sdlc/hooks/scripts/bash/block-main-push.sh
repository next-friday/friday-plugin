#!/bin/bash
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/shell-command.sh"
input=$(cat)
shell_command_read "$input"
[ -n "$cmd" ] || exit 0
shell_prime_cache
hard_block() {
  {
    echo "The sdlc plugin hook blocked this command: $(printf "%s" "$cmd" | sed -E "s#://[^/@ ]+@#://***@#g")"
    echo "Problem: $1"
    echo "Fix: $2"
    echo "Retry: Stop now. Show this message to the person."
  } >&2
  exit 2
}
block() {
  shell_ask "$(printf "The sdlc plugin hook asks before this command: %s\nProblem: %s\nFix: %s" "$(printf "%s" "$cmd" | sed -E "s#://[^/@ ]+@#://***@#g")" "$1" "${2:-Push with \`git push origin <slug>\`, and open a pull request. The code owner approves and merges it.}")"
}
scan=$(shell_strip_messages "$cmd")
shell_self_auth "$scan" && hard_block "The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code." "Stop now and ask the person to run the accept or grant command in their own terminal. To read the grants, run \`grant status\` as the whole command."
segments=$(shell_segments "$scan")
lower_segments=$(printf '%s\n' "$segments" | tr 'A-Z' 'a-z')
seg_has() { printf '%s\n' "$lower_segments" | grep -Eq "$1"; }

if seg_has '(^|[^a-z0-9_.-])gh( |$)'; then
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +pr( +-[^ ]+( +[^ -][^ ]*)?)* +merge( |$)' && block "gh pr merge merges a pull request. The code owner merges." ""
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +pr( +[^ ]+)* +review( +[^ ]+)* +(--approve[^ ]*|-[a-z]*a[a-z]*)( |$)' && block "gh pr review --approve approves a pull request. The code owner approves." "Leave the review to the code owner."
  printf '%s\n' "$lower_segments" | grep -E '(^|[^a-z0-9_.-])gh( +[^ ]+)* +api .*/merge' | sed -E 's/ (-x ?|--method[= ])get( |$)/ GET\2/g' | awk '/ (-[a-z]*x|--method|\$)/ || (/ (-[a-z]*f|--field|--raw-field|--input)/ && !/ GET( |$)/) { w = 1 } END { exit !w }' && block "The gh api call merges a pull request. The code owner merges." ""
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +api .*(reviews.*approve|approve.*reviews)' && block "The gh api call approves a pull request. The code owner approves." "Leave the review to the code owner."
fi
shell_runs_git push "$scan" || exit 0

repo_branches() {
  default=$(git -C "$1" symbolic-ref --short "refs/remotes/$2/HEAD" 2> /dev/null)
  default=${default#"$2"/}
  init_default=$(git -C "$1" config init.defaultBranch 2> /dev/null)
  current=$(git -C "$1" symbolic-ref --short HEAD 2> /dev/null)
}
is_default() {
  d=$(printf '%s' "$1" | tr 'A-Z' 'a-z')
  d=${d#refs/heads/}
  d=${d#heads/}
  case "$d" in
    main|master|trunk) return 0 ;;
  esac
  [ -n "$default" ] && [ "$d" = "$(printf '%s' "$default" | tr 'A-Z' 'a-z')" ] && return 0
  [ -n "$init_default" ] && [ "$d" = "$(printf '%s' "$init_default" | tr 'A-Z' 'a-z')" ]
}
check_dest() {
  case "$1" in HEAD|@|'') dest=$current ;; *) dest=$1 ;; esac
  [ -n "$dest" ] || block "The push runs on a detached HEAD, so the hook cannot tell which branch it reaches." "Switch to the branch <slug>, then push."
  is_default "$dest" && block "The push targets the default branch $dest."
  return 0
}

shell_invocations push "$scan"
set -f
for i in "${!inv_args[@]}"; do
  target=${inv_dir[$i]}
  remote=
  refspecs=()
  tags=no
  for word in ${inv_args[$i]}; do
    case "$word" in
      --tags) tags=yes; continue ;;
      --follow-tags) continue ;;
      --fo*|--mi*|--al*|--de*) block "The push flag $word force-pushes, mirrors, pushes every branch, or deletes." "Push new commits with \`git push origin <slug>\`." ;;
      --*|-o*) continue ;;
      -*[fd]*) block "The push flag $word force-pushes, mirrors, pushes every branch, or deletes." "Push new commits with \`git push origin <slug>\`." ;;
      -*) continue ;;
    esac
    if [ -z "$remote" ]; then
      remote=$word
      continue
    fi
    refspecs+=("$word")
  done
  current=$(git -C "$target" symbolic-ref --short HEAD 2> /dev/null)
  if [ -z "$remote" ]; then
    remote=$(git -C "$target" config "branch.$current.pushRemote" 2> /dev/null || git -C "$target" config remote.pushDefault 2> /dev/null || git -C "$target" config "branch.$current.remote" 2> /dev/null || echo origin)
  fi
  repo_branches "$target" "$remote"
  for spec in "${refspecs[@]}"; do
    case "$spec" in
      +*) block "The refspec $spec force-pushes." "Push new commits without force. Merge the base branch instead of a rebase." ;;
      :*) block "The refspec $spec deletes a remote branch." "Leave branch deletion to the engineer." ;;
    esac
    check_dest "${spec##*:}"
  done
  if [ "${#refspecs[@]}" -eq 0 ] && [ "$tags" = no ]; then
    check_dest "$current"
    push_to=$(git -C "$target" rev-parse --abbrev-ref '@{push}' 2> /dev/null)
    [ -n "$push_to" ] && check_dest "${push_to#*/}"
  fi
done
exit 0
