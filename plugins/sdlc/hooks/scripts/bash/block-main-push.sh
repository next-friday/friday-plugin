#!/bin/bash
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/shell-command.sh"
input=$(cat)
shell_command_read "$input"
[ -n "$cmd" ] || exit 0
shell_prime_cache
retry_self="Make the fix yourself, then run the command again one time. Do not ask the person to run it. When the same block repeats, stop and show this message to the engineer."
retry_person="Stop and show this message to the person. Finish every other step first. That person decides and runs this one action."
block() {
  {
    echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"
    echo "Problem: $1"
    echo "Fix: ${2:-Run \`git push -u origin <slug>\` as its own command, and open a pull request. The code owner approves and merges it.}"
    echo "Retry: ${3:-$retry_self}"
  } >&2
  exit 2
}
scan=$(shell_strip_messages "$cmd")
shell_guard_write "$scan" && block "The command writes a file the plugin guards, such as .claude/settings.json or .git/config, and the hooks check only the Write and Edit tools." "Ask the engineer to change that file. Read it with a read command instead." "Stop now. Show this message to the engineer."
shell_opaque_exec "$scan" && block "The command pipes text into a shell, or runs a shell or eval on a variable or a substitution. The hook cannot read the commands it runs." "Write each command out as its own command, so the hooks can read it."
shell_accept_write "$cmd" && block "The command writes an acceptance line, such as Accepted by or Status: accepted by. A person writes that line, not an agent." "Remove the line. Ask the person to write it and commit it outside this command." "Stop now. Tell the person that the acceptance line is theirs to write."
shell_self_auth "$scan" && block "The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code." "Stop now and ask the person to run the accept or grant command in their own terminal." "$retry_person"
segments=$(shell_segments "$scan")
lower_segments=$(printf '%s\n' "$segments" | tr 'A-Z' 'a-z')
seg_has() { printf '%s\n' "$lower_segments" | grep -Eq "$1"; }
seg_both() { printf '%s\n' "$lower_segments" | grep -E "$1" | grep -Eq "$2"; }
seg_not() { printf '%s\n' "$lower_segments" | grep -E "$1" | grep -Evq "$2"; }
cfg_read=' (--get[a-z-]*|--list|-l)( |=|$)'
cfg_write=' --?(unset|unset-all|add|replace-all|remove-section|rename-section|edit|e)( |=|$)'
cfg_set() { seg_not "(^|[^a-z0-9_.-])git( +[^ ]+)* +config( +[^ ]+)* +$1(( +-[^ ]+)* +[^ -]|=)" "$cfg_read" || seg_both "(^|[^a-z0-9_.-])git( +[^ ]+)* +config( +[^ ]+)* +$1" "$cfg_write"; }

if seg_has '(gh|push|merge|review|alias|remote|config|branch|send-pack|receive-pack|exec-path|mirror|api\.github\.com)'; then
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +pr( +-[^ ]+( +[^ -][^ ]*)?)* +merge( |$)' && block "gh pr merge merges a pull request. The code owner merges." "" "$retry_person"
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +pr( +[^ ]+)* +review( +[^ ]+)* +(--approve[^ ]*|-[a-z]*a[a-z]*)( |$)' && block "gh pr review --approve approves a pull request. The code owner approves." "Leave the review to the code owner." "$retry_person"
  seg_has '(^|[^a-z0-9_.-])gh +alias( |$)' && block "gh alias can hide a merge or an approval." "Run the gh command by its own name."
  seg_has '(^|[^a-z0-9_.-])git-(push|send-pack|http-push|receive-pack)( |$)|--exec-path' && block "The command runs a git transport binary by path or sets --exec-path. That bypasses the push checks." "Run git push by its own name."
  seg_has '(^|[ =])--mirror' && block "The command sets or runs a mirror. That pushes every local ref." "Push the branch <slug> by name."
  seg_has '(^|[^a-z0-9_.-])git( +[^ ]+)* +remote( +[^ ]+)* +(add|set-url|set-head|rename)( |$)' && block "The command changes a remote. That can send pushes to another repository." "Leave remote changes to the engineer." "$retry_person"
  seg_has '(^|[^a-z0-9_.-])git( +[^ ]+)* +(-c *|--config-env[= ])(core\.hookspath|alias\.)' && block "The command sets the hook path or an alias for one git run. That skips the repository git hooks." "Run git without -c core.hooksPath." "$retry_person"
  cfg_set '(core\.hookspath|alias\.[^ ]*|include\.[^ ]*|includeif\.[^ ]*)' && block "The command changes the hook path, an alias, or an included config. That can move the checks." "Leave git configuration changes to the engineer." "$retry_person"
  seg_has '(^|[^a-z0-9_.-])git( +[^ ]+)* +config( +[^ ]+)* +remote\.[^ ]+ +[^ ]' && block "The command sets a remote option, such as mirror or url. That changes where pushes go." "Leave remote configuration changes to the engineer." "$retry_person"
  printf '%s\n' "$scan" | grep -Eqi '(^|[^a-z0-9_.-])gh( +-[^ ]+)* +(pr|issue|release|repo) +[$`{]' && block "The gh command takes its subcommand from a variable or a substitution, so the hook cannot tell what it runs." "Run the gh command by its own name."
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +api .*(merges|/merge|git/refs)' && block "The gh api call merges a pull request or moves a branch. The code owner merges." "" "$retry_person"
  if seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +api .*mutation'; then
    printf '%s' "$scan" | perl -0777 -ne '
      my $ok = 0;
      while (/mutation(?:\s+\w+)?(?:\s*\([^)]*\))?\s*\{/gsi) {
        my $rest = substr($_, pos());
        my @calls;
        my ($d, $p) = (1, 0);
        while ($rest =~ /\G(?:("(?:\\.|[^"\\])*")|(\()|(\))|(\{)|(\})|(\.\.\.)|([A-Za-z_]\w*)(?:\s*:\s*([A-Za-z_]\w*))?|.)/gcs) {
          if (defined $2) { $p++ } elsif (defined $3) { $p-- } elsif ($p > 0 || defined $1) { next } elsif (defined $4) { $d++ } elsif (defined $5) { $d--; last if $d == 0 } elsif (defined $6) { push @calls, "..." if $d == 1 } elsif (defined $7) { push @calls, (defined $8 ? $8 : $7) if $d == 1 }
        }
        exit 1 unless @calls;
        for my $c (@calls) { exit 1 unless lc($c) eq "resolvereviewthread"; }
        $ok = 1;
      }
      exit($ok ? 0 : 1);
    ' || block "The gh api call runs a GraphQL mutation other than resolveReviewThread, and the mutation can merge, approve, or move a branch. The code owner decides those." "Run only resolveReviewThread as the mutation, or leave the step to the code owner." "$retry_person"
  fi
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +api .*reviews.* (--input|-[fF][^ ]*|--field|--raw-field|-x[^ ]*|--method)( |=|$)|(^|[^a-z0-9_.-])gh( +[^ ]+)* +api( .*)? (--input|-[fF][^ ]*|--field|--raw-field|-x[^ ]*|--method)( |=).*reviews' && block "The gh api call writes a pull request review. Only the code owner approves pull requests." "Leave the review to the code owner. Post findings with \`gh pr comment\`." "$retry_person"
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +api .*(reviews.*approve|approve.*reviews)' && block "The gh api call approves a pull request. The code owner approves." "Leave the review to the code owner." "$retry_person"
  printf '%s\n' "$scan" | tr 'A-Z' 'a-z' | sed -E "s/'[^']*'/Q/g" | grep -Eq '(^|[^a-z0-9_.-])gh( +[^ ]+)* +api [^;&|]*graphql[^;&|]*([$`@]|--input)|(^|[^a-z0-9_.-])gh( +[^ ]+)* +api [^;&|]*([$`@]|--input)[^;&|]*graphql' && block "The gh api graphql call reads its query from a file, so the hook cannot check what it changes." "Write the query inline. The code owner merges and approves."
  seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +api .*(/contents/|/branches/|/rulesets|/deployments|/releases|/actions/workflows/[^ ]+/dispatches).* (--input|-[fF][^ ]*|--field|--raw-field|-x[^ ]*|--method)( |=|$)|(^|[^a-z0-9_.-])gh( +[^ ]+)* +api( .*)? (--input|-[fF][^ ]*|--field|--raw-field|-x[^ ]*|--method)( |=).*(/contents/|/branches/|/rulesets|/deployments|/releases|/actions/workflows/[^ ]+/dispatches)' && block "The gh api call writes a file, a branch rule, a deployment, a release, or a workflow dispatch through the GitHub API." "Commit with git on the branch <slug>, and push with \`git push -u origin <slug>\`. Leave releases and rulesets to the engineer or the release manager." "$retry_person"
  printf '%s\n' "$scan" | tr -d "'\"\\\\" | tr 'A-Z' 'a-z' | grep -Eq '(^|[^a-z0-9_.-])(curl|wget|http|https|node|python3?|ruby|perl|php)([^;&|\n]*)api\.github\.com[^;&|\n]*(merge|git/refs|reviews|graphql|/contents/|/branches/|/rulesets|/deployments|/releases|/actions/workflows/[^ ]+/dispatches)' && block "The request merges, approves, deploys, or moves a branch through the GitHub API. The code owner merges." "" "$retry_person"
  seg_has '(^|[^a-z0-9_.-])git( +[^ ]+)* +(send-pack|http-push)( |$)' && block "git send-pack and git http-push update remote branches without the push checks."
  seg_has '(^|[^a-z0-9_.-])git( +[^ ]+)* +subtree( +[^ ]+)* +push( |$)' && block "git subtree push updates a remote branch without the push checks."
  cfg_set '(remote\.[^ ]+\.push|push\.[^ ]+|branch\.[^ ]+\.(merge|remote|pushremote)|remote\.pushdefault)' && block "The command changes where git pushes." "Leave the push configuration to the engineer." "$retry_person"
  seg_has '(^|[^a-z0-9_.-])git( +[^ ]+)* +branch( .*)? (-u|--set-upstream-to)( |=)' && block "The command changes the branch a push goes to." "Leave the upstream to the engineer. Push with \`git push -u origin <slug>\`."
fi
shell_git_alias "$scan" && block "The command defines a git alias. An alias can hide a push." "Run the git subcommand by its own name."
shell_git_env "$scan" && seg_has '(^|[^a-z0-9_.-])git( |$)' && block "The command sets a GIT_ environment variable that moves the repository or the config the push hook checks." "Run git from inside the repository, without GIT_DIR, GIT_WORK_TREE, or GIT_CONFIG variables."
seg_has '(^ *|[^ ]*\$[^ ]* +)push( |$)' && block "The command runs push through a variable or a substitution, and the hook cannot tell what it pushes."
shell_var_subcommand "$scan" && block "The command runs git or gh with a subcommand from a variable or a substitution, so the hook cannot tell what it runs." "Run the subcommand by its own name."
shell_var_command "$scan" && block "The command runs a program from a variable or a substitution, so the hook cannot tell whether it pushes." "Write the command out as its own command."
printf '%s' "$scan" | sed -E "s/'[^']*'/Q/g" | grep -Eqi '(^|[^a-z0-9_.-])gh( +[^ ;&|]+)* +[^;&|]*(review|merge|api)[^;&|]*[$`]' && block "The gh command takes a review, merge, or API argument from a variable or a substitution, so the hook cannot tell what it does." "Run the gh command with its arguments written out."
ref_text=$(shell_runner_text "$scan" "${cwd:-.}")
printf '%s' "$ref_text" | grep -Eqi '(^|[^a-z0-9_.-])git( +-[cC] +[^ ]+| +-[^ ]+)* +push( |$)|(^|[^a-z0-9_.-])gh +pr +(merge|review)|gh +api +.*(merge|reviews)' && block "The command runs a Makefile, justfile, Taskfile, package.json script, or script file that runs git push or a pull request action. The hook cannot check steps inside that file." "Run the push or the pull request action as its own command, with its arguments written out."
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
  case "$1" in HEAD|@|'') switch_block; dest=$current ;; *) dest=$1 ;; esac
  [ -n "$dest" ] || block "The push runs on a detached HEAD, so the hook cannot tell which branch it reaches." "Switch to the branch <slug>, then push."
  is_default "$dest" && block "The push targets the default branch $dest."
  return 0
}

switches=no
seg_has '(^|[^a-z0-9_.-])git( +[^ ]+)* +(checkout|switch)( |$)' && switches=yes
switch_block() { [ "$switches" = no ] || block "The command switches the branch and pushes the current branch in one call, so the hook cannot tell which branch the push reaches." "Name the branch in the push: \`git push -u origin <slug>\`."; }
shell_invocations push "$scan"
set -f
for i in "${!inv_args[@]}"; do
  [ -z "$(printf '%s' "${inv_prefix[$i]}" | tr -d ' ')" ] || block "git push runs behind ${inv_prefix[$i]}, so the hook cannot check what it pushes."
  for word in ${inv_globals[$i]}; do
    case "$word" in
      -C|--no-pager) ;;
      -*) block "The git option $word before push can change what the push reaches." ;;
    esac
  done
  target=${inv_dir[$i]}
  remote=
  refspecs=()
  tags=no
  for word in ${inv_args[$i]}; do
    case "$word" in
      --tags) tags=yes; continue ;;
      --follow-tags) continue ;;
      -u|--set-upstream|-q|--quiet|-v|--verbose|-n|--dry-run|--progress|--porcelain|--atomic|--thin|--no-thin|--signed|--signed=*|--no-signed|--recurse-submodules=check|--recurse-submodules=no|--push-option=*|-h|--help|-4|-6|--ipv4|--ipv6) continue ;;
      -*) block "The push flag $word is outside the flags the hook allows: -u, -q, -v, -n, and --tags." "Push new commits with \`git push -u origin <slug>\`. Merge the base branch instead of a rebase." ;;
    esac
    case "$word" in
      *'$'*|*'{'*|*'}'*|*'*'*|*'?'*|*'['*) block "The push names $word, and the hook cannot tell which branch that reaches." "Name the remote and the branch <slug> as plain words." ;;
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
      :*) block "The refspec $spec deletes a remote branch." "Leave branch deletion to the engineer." "$retry_person" ;;
    esac
    check_dest "${spec##*:}"
    case "$spec" in
      *:*)
        src=${spec%%:*}
        case "$src" in HEAD|@) src=$current ;; esac
        src=${src#refs/heads/}
        [ "$src" = "${dest#refs/heads/}" ] || block "The refspec $spec sends $src to the branch ${dest#refs/heads/}." "Push each branch to its own name: \`git push -u origin <slug>\`."
        ;;
    esac
  done
  if [ "${#refspecs[@]}" -eq 0 ] && [ "$tags" = no ]; then
    [ "$(git -C "$target" config push.default 2> /dev/null)" = matching ] && block "push.default is matching, so a push without a branch also updates the default branch." "Name the branch: \`git push -u origin <slug>\`."
    configured=$(git -C "$target" config --get-all "remote.$remote.push" 2> /dev/null)
    if [ -n "$configured" ]; then
      while IFS= read -r spec; do
        case "$spec" in +*|*'*'*|:*) block "The configured push refspec $spec force-pushes, uses a wildcard, or deletes." ;; esac
        check_dest "${spec##*:}"
      done <<EOF
$configured
EOF
    else
      switch_block
      check_dest "$current"
      push_to=$(git -C "$target" rev-parse --abbrev-ref '@{push}' 2> /dev/null)
      [ -n "$push_to" ] && check_dest "${push_to#*/}"
    fi
  fi
done
exit 0
