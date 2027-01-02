#!/bin/bash
cps_lib="$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib"
. "$cps_lib/sdlc-targets.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/plan-context.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/shell-command.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/commit-message.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/secrets.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/protected.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/check-command.sh"
input=$(cat)
shell_command_read "$input"
shell_prime_cache

block() {
  {
    echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"
    echo "Problem: $1"
    echo "Fix: $2"
    echo "Retry: ${3:-Make the fix, then commit again one time. When the same block repeats, stop and show this message to the engineer.}"
  } >&2
  exit 2
}
ask() {
  ask_items="${ask_items:-}$(printf '\nProblem: %s\nFix: %s' "$1" "$2")"
  shell_ask_reason="The sdlc plugin hook asks before this command: $(printf "%s" "$cmd" | sed -E "s#://[^/@ ]+@#://***@#g")$ask_items"
}

SELF="Run the replacement yourself. No person has to approve it. When no replacement fits, stop and name the command that you need, and the engineer runs it in their own terminal."

scan=$(shell_strip_messages "$cmd")
shell_self_auth "$scan" && block "The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code." "$(shell_self_auth_fix)" "Do the Fix yourself. When the person wants to skip later questions, that person runs the grant command."
if printf '%s\n' "$scan" | grep -Eq '(^|[ ;&|(/])git( +(-[Cc] +[^ ]+|-[^ ]+))* +--(git-dir|work-tree)([= ]|$)'; then
  block "The command sets --git-dir or --work-tree. That moves git outside the repository that the plan check reads." "Run \`git -C <folder> <command>\`, without --git-dir or --work-tree." "$SELF"
fi
sdlc_repo() {
  sr_top=$(git -C "$1" rev-parse --show-toplevel 2> /dev/null) && { [ -d "$sr_top/intent" ] || [ -d "$sr_top/incidents" ]; }
}
shell_var_subcommand "$scan" && block "The command runs git or gh with a subcommand or a folder from a variable or a substitution, so the hook cannot tell what it runs or where." "Write the subcommand and the folder out, for example \`git -C /path/to/repo push origin <slug>\`." "$SELF"
shell_invocations '[A-Za-z][A-Za-z-]*' "$scan"
git_dirs=("${cwd:-.}" "${inv_dir[@]}")
if shell_git_alias "$scan"; then
  for d in "${git_dirs[@]}"; do
    sdlc_repo "$d" && block "The command defines a git alias in a repository with intent/ or incidents/ folders. An alias can hide a commit from the plan check." "Write the git subcommand out by its own name." "$SELF"
  done
fi
if shell_git_env "$scan" && [ "${#inv_dir[@]}" -gt 0 ]; then
  block "The command sets a GIT_ environment variable that moves the repository, the index, or the config away from what the plan check reads." "Run \`git -C <folder> <command>\`, without GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE, or GIT_CONFIG variables." "$SELF"
fi

commit_message_check "$cmd"

base_name() {
  bn=$(git -C "$1" symbolic-ref -q --short refs/remotes/origin/HEAD 2> /dev/null)
  bn=${bn#origin/}
  [ -n "$bn" ] || bn=$(git -C "$1" config init.defaultBranch 2> /dev/null)
  printf '%s' "$bn"
}

rebase_on_base() {
  case "$2" in
    --continue|--abort|--skip) return 0 ;;
    origin/*|upstream/*) ;;
    *) return 1 ;;
  esac
  rb_base=$(base_name "$1")
  if [ -n "$rb_base" ]; then
    [ "${2#*/}" = "$rb_base" ]
  else
    case "${2#*/}" in main|master|trunk) return 0 ;; *) return 1 ;; esac
  fi
}

for sub in cherry-pick am commit-tree update-ref revert rebase; do
  shell_invocations "$sub" "$scan"
  for i in "${!inv_dir[@]}"; do
    d=${inv_dir[$i]}
    case "${inv_prefix[$i]}" in rg\ *|grep\ *|echo\ *|printf\ *) continue ;; esac
    [ "$sub" = rebase ] && rebase_on_base "$d" "$(printf '%s' "${inv_args[$i]}" | sed -E 's/^ +//; s/ +$//')" && continue
    if change_context "$d" || incident_context "$d" || { d_top=$(git -C "$d" rev-parse --show-toplevel 2> /dev/null) && { [ -d "$d_top/intent" ] || [ -d "$d_top/incidents" ]; } && ! git -C "$d" symbolic-ref -q HEAD > /dev/null; }; then
      case "$sub" in
        cherry-pick|revert)
          [[ " ${inv_args[$i]} " =~ \ (-n|--no-commit|--abort|--quit)\  ]] && continue
          block "git $sub makes a commit without the plan check on an sdlc branch." "Run \`git $sub -n <commit>\`, which changes the files and makes no commit. Then run \`git commit -m <message>\`, so the hook checks the files against the plan." "$SELF"
          ;;
        rebase)
          block "This rebase can bring in or drop commits without the plan check on an sdlc branch." "Run \`git fetch origin\`, then \`git rebase origin/<base>\` with no option. When the branch is already pushed, run \`git merge origin/<base>\` instead." "$SELF"
          ;;
        am)
          [[ " ${inv_args[$i]} " =~ \ (--abort|--quit)\  ]] && continue
          block "git am makes a commit without the plan check on an sdlc branch." "Run \`git apply --index <patch>\`, which changes the files and makes no commit. Then run \`git commit -m <message>\`, so the hook checks the files against the plan." "$SELF"
          ;;
        commit-tree)
          block "git commit-tree makes a commit without the plan check on an sdlc branch." "Run \`git add <paths>\`, then \`git commit -m <message>\`." "$SELF"
          ;;
        update-ref)
          block "git update-ref can move a branch to commits that the plan check did not read." "To undo your last commit, run \`git reset --soft HEAD~1\`. To start a branch, run \`git switch -c <name>\`." "$SELF"
          ;;
      esac
    fi
  done
done
own_branch() {
  git -C "$1" symbolic-ref -q --short HEAD 2> /dev/null
}

known_commit() {
  git -C "$1" merge-base --is-ancestor "$2" HEAD 2> /dev/null && return 0
  kc_own=$(own_branch "$1")
  [ -n "$kc_own" ] || return 1
  kc_sha=$(git -C "$1" rev-parse -q --verify "$2^{commit}" 2> /dev/null) || return 1
  kc_base=$(base_name "$1")
  for kc_ref in "origin/$kc_own" "upstream/$kc_own" "origin/$kc_base" "upstream/$kc_base"; do
    git -C "$1" merge-base --is-ancestor "$kc_sha" "refs/remotes/$kc_ref" 2> /dev/null && return 0
  done
  git -C "$1" reflog show --format=%H "refs/heads/$kc_own" -- 2> /dev/null | grep -Fxq "$kc_sha"
}

dropped_tests() {
  dt_incident=no
  if incident_context "$1"; then dt_incident=yes; else change_context "$1" || return 0; fi
  git -C "$top" -c core.quotePath=false log --format= --name-only -E --grep='^test(\(|:)' "$2..HEAD" 2> /dev/null | sort -u | while IFS= read -r dt_file; do
    [ -n "$dt_file" ] && is_test_path "$dt_file" || continue
    [ "$dt_incident" = yes ] || ! test_change_allowed "$dt_file" || continue
    git -C "$top" diff --quiet "$2" HEAD -- ":(top,literal)$dt_file" 2> /dev/null || printf '%s ' "$dt_file"
  done
}

for sub in reset branch checkout switch fetch; do
  shell_invocations "$sub" "$scan"
  for i in "${!inv_dir[@]}"; do
    case "${inv_prefix[$i]}" in rg\ *|grep\ *|echo\ *|printf\ *) continue ;; esac
    d=${inv_dir[$i]}
    sdlc_repo "$d" || continue
    args=" ${inv_args[$i]} "
    case "$sub" in
      reset)
        [[ $args == *" -- "*[!\ ]* ]] && continue
        set -f
        for word in ${inv_args[$i]}; do
          case "$word" in -*) continue ;; esac
          word_sha=$(git -C "$d" rev-parse -q --verify "$word^{commit}" 2> /dev/null) || continue
          known_commit "$d" "$word_sha" || block "git reset $word moves the branch to commits that were never on it, and the plan check did not read them." "To merge the base branch, run \`git merge origin/<base>\`. To copy the changes of another commit, run \`git cherry-pick -n <commit>\`, then \`git commit -m <message>\`." "$SELF"
          dropped=$(dropped_tests "$d" "$word_sha")
          [ -z "$dropped" ] || block "git reset $word removes the test commit of this fix from the branch, and the next commit can then change that test: $dropped" "Keep the test commit. Put the next change in a new commit on top of it. When the test itself is wrong, correct it in that new commit, and the hook asks the engineer." "Make the new commit yourself. No person has to approve it."
          break
        done
        set +f
        ;;
      branch) [[ $args =~ \ (--force|--move|-[A-Za-z]*[fMCm][A-Za-z]*)\  ]] && block "git branch ${BASH_REMATCH[1]} can move a branch to commits that the plan check did not read." "Leave this branch as it is and create a new one with \`git switch -c <slug>\`." "$SELF" ;;
      fetch)
        set -f
        fe_repo=
        for word in ${inv_args[$i]}; do
          case "$word" in -*) continue ;; esac
          [ -n "$fe_repo" ] || { fe_repo=$word; continue; }
          case "$word" in
            *://*) ;;
            *:*)
              fe_dst=${word#*:}
              case "$fe_dst" in refs/remotes/*) ;; *) block "git fetch $word writes a local branch with commits that the plan check did not read." "Run \`git fetch $fe_repo ${word%%:*}\`, and read the commits from \`FETCH_HEAD\` or \`origin/<branch>\`. To merge the base branch, run \`git merge origin/<base>\`." "$SELF" ;; esac
              ;;
          esac
        done
        set +f
        ;;
      *) [[ $args =~ \ (--force-create|-[A-Za-z]*[BC][A-Za-z]*)\  ]] && block "git $sub ${BASH_REMATCH[1]} can reset a branch to commits that the plan check did not read." "Run \`git switch <slug>\`, then \`git merge origin/<base>\`. When the branch does not exist, run \`git switch --no-track -c <name> origin/<base>\`." "$SELF" ;;
    esac
  done
done

for sub in merge pull; do
  shell_invocations "$sub" "$scan"
  for i in "${!inv_args[@]}"; do
    case "${inv_prefix[$i]}" in rg\ *|grep\ *|echo\ *|printf\ *) continue ;; esac
    d=${inv_dir[$i]}
    [[ " ${inv_args[$i]} " =~ \ (--abort|--quit)\  ]] && continue
    if sdlc_repo "$d" && [ -z "$(own_branch "$d")" ]; then
      block "git $sub runs on a detached HEAD in a repository with intent/ or incidents/ folders, so the hook cannot find the plan." "Run \`git switch <slug>\`, then \`git merge origin/<base>\`." "$SELF"
    fi
    change_context "$d" || incident_context "$d" || continue
    [[ " ${inv_args[$i]} " =~ \ --squash\  ]] && continue
    base=$(base_name "$d")
    own=$(own_branch "$d")
    mr_remote=
    skip_value=no
    set -f
    for word in ${inv_args[$i]}; do
      if [ "$skip_value" = yes ]; then skip_value=no; continue; fi
      case "$word" in
        -m|--message|-s|-X|-F|--strategy|--strategy-option|--file) skip_value=yes; continue ;;
        -*) continue ;;
      esac
      if [ "$sub" = pull ] && [ -z "$mr_remote" ]; then
        mr_remote=$word
        case "$word" in origin|upstream) continue ;; esac
        block "git pull $word brings commits from a remote that is not origin or upstream onto the sdlc branch." "Run \`git pull origin <base>\`." "$SELF"
      fi
      mr_name=$word
      if [ "$sub" = merge ]; then
        case "$word" in
          "$own") continue ;;
          origin/*|upstream/*) mr_name=${word#*/} ;;
          *) block "git merge $word brings commits that the plan check did not read onto the sdlc branch." "To merge the base branch, run \`git fetch origin\`, then \`git merge origin/<base>\`. To add the changes of another branch, run \`git merge --squash $word\`, then \`git commit -m <message>\`, so the hook checks the files against the plan." "$SELF" ;;
        esac
      fi
      [ "$mr_name" = "$own" ] && continue
      if [ -n "$base" ]; then
        [ "$mr_name" = "$base" ] && continue
      else
        case "$mr_name" in main|master|trunk) continue ;; esac
      fi
      block "git $sub $word brings commits that the plan does not list onto the sdlc branch." "To merge the base branch, run \`git fetch origin\`, then \`git merge origin/<base>\`. To add the changes of this branch, run \`git $sub --squash\` with the same arguments, then \`git commit -m <message>\`, so the hook checks the files against the plan." "$SELF"
    done
    set +f
  done
done

shell_invocations commit "$scan"
[ "${#inv_args[@]}" -gt 0 ] || exit 0
real_commit=no
for i in "${!inv_prefix[@]}"; do
  case "${inv_prefix[$i]}" in rg\ *|grep\ *|echo\ *|printf\ *) ;; *) real_commit=yes ;; esac
done
if [ "$real_commit" = yes ]; then
  alone_git=$(hook_config_value commit-safe-commands.txt git)
  alone_read=$(hook_config_value commit-safe-commands.txt read)
  live_sub=$(printf '%s' "$cmd" | perl -0777 -ne 'my @c = split //; my $q = ""; for (my $i = 0; $i < @c; $i++) { my $c = $c[$i]; if ($q eq "\x27") { $q = "" if $c eq "\x27"; next } if ($c eq "\\") { $i++; next } if ($c eq "\$" || $c eq "`") { print "yes"; last } if ($q eq "\"") { $q = "" if $c eq "\""; next } $q = $c if $c eq "\x27" || $c eq "\"" }')
  alone_args='( +[^\\$]*)?'
  [ -n "$live_sub" ] || alone_args='( +[^\\]*)?'
  alone_re="^ *(((cd|pushd)( +[^ ]+)*)|(git(${SHELL_GIT_GLOBALS})* +(${alone_git})${alone_args})|(${alone_read})( +[^ ]+)*|/dev/null|[0-9]+)? *$"
  while IFS= read -r seg; do
    [[ $seg =~ $alone_re ]] && continue
    block "The command commits and also runs \`$(shell_held_decode "$seg")\`. That extra step can change files after the hook reads them." "Run the other steps as their own command first. Then run \`git add <paths> && git commit -m <message>\` as a separate command, with each path written out."
  done <<EOF
$(shell_segments_held "$scan")
EOF
fi
added=$(mktemp)
in_head=$(mktemp)
head_tests=$(mktemp)
work=$(mktemp)
paths=$(mktemp)
named=$(mktemp)
accepted=
trap 'shell_ask_flush; rm -f "$added" "$in_head" "$head_tests" "$work" "$paths" "$named" "${plan_file:-}" "${accepted:-}"' EXIT

only_exclusions() {
  for oe_spec in "$@"; do
    case "$oe_spec" in ':!'*|':^'*|':/!'*|':/^'*|':('*exclude*')'*) ;; *) return 1 ;; esac
  done
}

add_paths() {
  set -f
  ap_specs=()
  ap_mode=
  ap_exclude=--exclude-standard
  for ap_word in $2; do
    case "$ap_word" in
      -A|--all|--no-ignore-removal) ap_mode=all ;;
      -u|--update) ap_mode=${ap_mode:-update} ;;
      -f|--force) ap_exclude= ;;
      --pathspec-from-file=*)
        ap_from=$(shell_resolve_dir "${ap_word#*=}" "$1")
        if [ -f "$ap_from" ]; then
          while IFS= read -r ap_line || [ -n "$ap_line" ]; do ap_specs+=("$ap_line"); done < "$ap_from"
        else
          ap_mode=all ap_exclude=
        fi
        ;;
      --pathspec-from-file) ap_mode=all ap_exclude= ;;
      --) ;;
      -*) case "$ap_word" in --*) ;; -*f*) ap_exclude= ;; esac ;;
      *) ap_specs+=("$ap_word") ;;
    esac
  done
  set +f
  [ "${#ap_specs[@]}" -gt 0 ] && only_exclusions "${ap_specs[@]}" && ap_specs+=(:/)
  if [ "$ap_mode" = all ] && [ "${#ap_specs[@]}" -eq 0 ]; then
    git -C "$1" -c core.quotePath=false ls-files --full-name -m -o -d $ap_exclude :/
  elif [ "$ap_mode" = update ] && [ "${#ap_specs[@]}" -eq 0 ]; then
    git -C "$1" -c core.quotePath=false ls-files --full-name -m -d :/
  elif [ "${#ap_specs[@]}" -gt 0 ]; then
    ap_out=$(git -C "$1" -c core.quotePath=false ls-files --full-name -m -o -d $ap_exclude -- "${ap_specs[@]}" 2> /dev/null)
    [ -n "$ap_out" ] && printf '%s\n' "$ap_out"
    ap_missing=no
    for ap_s in "${ap_specs[@]}"; do
      case "$ap_s" in *'*'*|*'?'*|*'['*|':/'*) continue ;; esac
      if [ ! -e "$1/$ap_s" ] && [ -z "$(git -C "$1" ls-files -- "$ap_s" 2> /dev/null)" ]; then
        ap_missing=yes
        break
      fi
    done
    [ "$ap_missing" = yes ] && git -C "$1" -c core.quotePath=false ls-files --full-name -m -o -d $ap_exclude :/
  fi
}

commit_paths() {
  set -f
  cp_specs=()
  cp_all=no
  cp_next_value=no
  for cp_word in $2; do
    if [ "$cp_next_value" = yes ]; then cp_next_value=no; continue; fi
    case "$cp_word" in
      -a|--all) cp_all=yes ;;
      --pathspec-from-file=*)
        cp_from=$(shell_resolve_dir "${cp_word#*=}" "$1")
        if [ -f "$cp_from" ]; then
          while IFS= read -r cp_line || [ -n "$cp_line" ]; do cp_specs+=("$cp_line"); done < "$cp_from"
        else
          cp_all=yes
        fi
        ;;
      --pathspec-from-file) cp_all=yes ;;
      --message|--author|--date|--fixup|--squash|--cleanup|--template) cp_next_value=yes ;;
      --*) ;;
      -*)
        case "$cp_word" in -*a*) cp_all=yes ;; esac
        case "$cp_word" in *[mFCct]) cp_next_value=yes ;; esac
        ;;
      *) cp_specs+=("$cp_word") ;;
    esac
  done
  set +f
  [ "${#cp_specs[@]}" -gt 0 ] && only_exclusions "${cp_specs[@]}" && cp_specs+=(:/)
  if [ "$cp_all" = yes ]; then
    git -C "$1" -c core.quotePath=false ls-files --full-name -m -d :/
  fi
  if [ "${#cp_specs[@]}" -gt 0 ]; then
    cp_out=$(git -C "$1" -c core.quotePath=false ls-files --full-name -m -d -- "${cp_specs[@]}" 2> /dev/null)
    [ -n "$cp_out" ] && printf '%s\n' "$cp_out"
    cp_missing=no
    for cp_s in "${cp_specs[@]}"; do
      case "$cp_s" in *'*'*|*'?'*|*'['*|':/'*) continue ;; esac
      if [ ! -e "$1/$cp_s" ] && [ -z "$(git -C "$1" ls-files -- "$cp_s" 2> /dev/null)" ]; then
        cp_missing=yes
        break
      fi
    done
    [ "$cp_missing" = yes ] && git -C "$1" -c core.quotePath=false ls-files --full-name -m -d :/
  fi
}

commit_only() {
  co_has=no
  co_next=no
  set -f
  for co_word in $1; do
    if [ "$co_next" = yes ]; then co_next=no; continue; fi
    case "$co_word" in
      -i|--include) set +f; return 1 ;;
      --message|--author|--date|--fixup|--squash|--cleanup|--template) co_next=yes ;;
      --pathspec-from-file=*) co_has=yes ;;
      --*) ;;
      -*)
        case "$co_word" in -*i*) set +f; return 1 ;; esac
        case "$co_word" in *[mFCct]) co_next=yes ;; esac
        ;;
      *) co_has=yes ;;
    esac
  done
  set +f
  [ "$co_has" = yes ]
}

default_ref() {
  for dr_ref in refs/remotes/origin/HEAD refs/remotes/origin/main refs/remotes/origin/master refs/heads/main refs/heads/master; do
    git -C "$1" rev-parse --verify -q "$dr_ref^{commit}" > /dev/null 2>&1 && { printf '%s' "$dr_ref"; return 0; }
  done
  return 1
}

in_repo() {
  [ -f "$top/$1" ] || git -C "$top" cat-file -e "HEAD:$1" 2> /dev/null
}

merged_source() {
  [ -z "$ms_ref" ] || git -C "$top" cat-file -e "$ms_ref:$2" 2> /dev/null || block "$2 is not on the default branch (${ms_ref#refs/}). A merge of its pull request by the product owner accepts ${2##*/}." "Unstage $1. Wait for the product owner to merge the pull request of ${2##*/}. Then run \`git fetch origin\` and commit this file on a branch from the default branch." "Stop now. Tell the person that this file waits for the product owner to merge the pull request of ${2##*/}."
}

small_fix_check() {
  sfc_risk=$(small_fix_risk "$top/$1")
  [ -z "$sfc_risk" ] || block "A small bug fix cannot change a path that needs an accepted spec.md: $sfc_risk." "$SMALL_FIX_STEP" "$SMALL_FIX_STOP"
}

small_fix_update() {
  { small_fix_plan < "$top/$1" || git -C "$top" show "HEAD:$1" | small_fix_plan; } || return 0
  sfu_ref=$(default_ref "$top") && git -C "$top" cat-file -e "$sfu_ref:${1%/*}/spec.md" 2> /dev/null && return 0
  small_fix_check "$1"
}

new_artifact_source() {
  nas_slug=${1#intent/}
  nas_slug=${nas_slug%/*}
  ms_ref=$(default_ref "$top") || ms_ref=
  if [ "${1##*/}" = spec.md ]; then
    in_repo "intent/$nas_slug/intent.md" || block "intent/$nas_slug/ has no intent.md. The order is intent.md, spec.md, then plan.md." "Run /sdlc:intent first. The product owner merges its pull request. Then run /sdlc:spec." "Stop now. Tell the person which command comes first. Do not skip a file because the change is small. A person decides whether the change is a small bug fix, not you."
    merged_source "$1" "intent/$nas_slug/intent.md"
    return 0
  fi
  if ! in_repo "intent/$nas_slug/spec.md" && small_fix_plan < "$top/$1"; then
    ! in_repo "intent/$nas_slug/intent.md" || merged_source "$1" "intent/$nas_slug/intent.md"
    small_fix_check "$1"
    ask "$1 is a small bug fix with no spec.md." "Allow it only when the fix restores behavior that the team already agreed, and it touches no migration, money, permission, personal data, or data deletion. Otherwise deny it. The agent then starts with /sdlc:intent."
    return 0
  fi
  nas_probe=$nas_slug
  while :; do
    [ "$nas_probe" != "$nas_slug" ] && in_repo "intent/$nas_probe/plan.md" && return 0
    if in_repo "intent/$nas_probe/spec.md"; then
      merged_source "$1" "intent/$nas_probe/spec.md"
      return 0
    fi
    case "$nas_probe" in *-*) nas_probe=${nas_probe%-*} ;; *) break ;; esac
  done
  in_repo "intent/$nas_slug/intent.md" || block "intent/$nas_slug/ has no intent.md and no spec.md. The order is intent.md, spec.md, then plan.md." "Run /sdlc:intent first, then /sdlc:spec. The product owner merges the pull request of each file. Then run /sdlc:plan." "Stop now. Tell the person which command comes first. Do not skip a file because the change is small. A person decides whether the change is a small bug fix, not you."
  merged_source "$1" "intent/$nas_slug/intent.md"
  block "intent/$nas_slug/ has no spec.md. The order is intent.md, spec.md, then plan.md." "Run /sdlc:spec first. The product owner merges the pull request of spec.md. Then run /sdlc:plan." "Stop now. Tell the person which command comes first. Do not skip a file because the change is small. A person decides whether the change is a small bug fix, not you."
}

untested_fix() {
  printf '%s\n' "${cmc_headers_text:-}" | grep -q '^fix(' || return 1
  uf_ref=$(default_ref "$top") || return 1
  git -C "$top" log --format=%s "$uf_ref..HEAD" 2> /dev/null | grep -Eq '^(fix|test)\(' && return 1
  grep -qivE '\.md$' "$paths" || return 1
  git -C "$top" -c core.quotePath=false diff --no-renames --name-only "$uf_ref...HEAD" 2> /dev/null | cat "$paths" - > "$work"
  [ -z "$(test_paths "$work")" ]
}

amend_check() {
  case " $1 " in *" --amend "*) ;; *) return 0 ;; esac
  [ -z "$(git -C "$top" for-each-ref --contains HEAD refs/remotes 2> /dev/null)" ] || block "The last commit is already on the remote, and git commit --amend rewrites it. The next push then needs force." "Make a new commit without --amend." "Make the new commit yourself. No person has to approve it."
  git -C "$top" log -1 --format=%s 2> /dev/null | grep -q '^test(' || return 0
  if [ -n "${cmc_headers_text:-}" ]; then
    printf '%s\n' "$cmc_headers_text" | grep -q '^test(' && return 0
  else
    [[ " $1 " =~ \ (-[A-Za-z]*[Cc]|--re[eu]) ]] || return 0
  fi
  block "The last commit adds a test with the header test(<scope>), and this amend changes that header. The test hook finds the failing test of a fix by that header." "Keep the header with \`git commit --amend --no-edit\`, or make a new commit without --amend."
}

commits=("${inv_args[@]}")
commit_dirs=("${inv_dir[@]}")
drop_base_merge() {
  dbm_theirs=
  dbm_head=$(git -C "$1" rev-parse -q --verify MERGE_HEAD 2> /dev/null) || return 0
  dbm_base=$(git -C "$1" rev-parse -q --verify refs/remotes/origin/HEAD 2> /dev/null || git -C "$1" rev-parse -q --verify refs/remotes/origin/main 2> /dev/null || git -C "$1" rev-parse -q --verify refs/remotes/origin/master 2> /dev/null)
  [ -n "$dbm_base" ] || return 0
  git -C "$1" merge-base --is-ancestor "$dbm_head" "$dbm_base" 2> /dev/null || return 0
  dbm_own=$({ git -C "$1" -c core.quotePath=false diff --cached --no-renames --name-only "$dbm_head"; git -C "$1" -c core.quotePath=false diff --no-renames --name-only; } 2> /dev/null)
  dbm_theirs=$(git -C "$1" -c core.quotePath=false diff --cached --no-renames --name-only 2> /dev/null | grep -vxF -e "${dbm_own:-/}")
  [ -n "$dbm_theirs" ] || return 0
  dbm_kept=$(grep -vxF -e "$dbm_theirs" "$paths")
  printf '%s\n' "$dbm_kept" | sed '/^$/d' > "$paths"
}

git_paths() {
  perl -ne 'BEGIN { %e = (a => "\a", b => "\b", t => "\t", n => "\n", v => "\013", f => "\f", r => "\r") } chomp; s{\\([0-7]{3}|.)}{length $1 == 3 ? chr oct $1 : $e{$1} // $1}ge if s/^"(.*)"$/$1/; print "$_\0"' "$1"
}

paths_diff() {
  [ -s "$2" ] || return 0
  git_paths "$2" | xargs -0 git --literal-pathspecs -C "$top" diff "$1" -U0 --no-renames --text --no-textconv -- 2> /dev/null
}

new_file_lines() {
  path_filter 0 "$in_head" < "$1" | while IFS= read -r nfl_file; do
    [ -f "$top/$nfl_file" ] && printf '%s\0' "$top/$nfl_file"
  done | LC_ALL=C xargs -0 sed 's/^/+/'
}

path_filter() {
  awk -v want="$1" 'list { seen[$0]; next } ($0 in seen) == want' list=1 "$2" list=0 -
}

code_paths() {
  while IFS= read -r file; do
    case "$file" in *.md|*.MD|"$change/evidence/"*.png|"$change/evidence/"*.jpg|"$change/evidence/"*.webm|"$change/evidence/"*.mp4|"$change/evidence/"*.txt) ;; *) printf '%s\n' "$file" ;; esac
  done < "$1"
}

KEEP_TEST="Restore them with \`git restore --staged <path>\` and \`git restore <path>\`. Fix the code, not the test. When the command also runs git rm or git mv on another path, run that command first, then commit on its own."

gone_paths() {
  shell_invocations '(mv|rm)' "$scan"
  while IFS= read -r gp_file; do
    [ -n "$gp_file" ] || continue
    [ "${#inv_args[@]}" -eq 0 ] && [ -e "$top/$gp_file" ] && git -C "$top" ls-files --cached --error-unmatch -- "$gp_file" > /dev/null 2>&1 || printf '%s\n' "$gp_file"
  done | join_paths
}

join_paths() {
  awk '{ printf "%s%s", (NR > 1 ? ", " : ""), $0 }'
}

for i in "${!commits[@]}"; do
  dir=${commit_dirs[$i]}
  printf ' %s ' "${commits[$i]}" | grep -Eq '(^| )(--no-veri[fy]*|-[aeiopqsvz]*n[a-zA-Z]*)( |$)' && block "git commit --no-verify skips repository commit hooks." "Commit without --no-verify or -n so repository hooks run."
  top=$(git -C "$dir" rev-parse --show-toplevel 2> /dev/null) || block "The commit runs in $dir, and the hook cannot find the repository root." "Run git commit from inside the repository."
  only=no
  commit_only "${commits[$i]}" && only=yes
  commit_paths "$dir" "${commits[$i]}" > "$named"
  {
    git -C "$dir" -c core.quotePath=false diff --cached --no-renames --name-only
    cat "$named"
    shell_invocations '(add|stage)' "$scan"
    for j in "${!inv_args[@]}"; do
      add_paths "${inv_dir[$j]}" "${inv_args[$j]}"
    done
    shell_invocations '(mv|rm)' "$scan"
    for j in "${!inv_args[@]}"; do
      set -f
      for word in ${inv_args[$j]}; do
        case "$word" in
          -*) ;;
          *)
            tracked=$(git -C "${inv_dir[$j]}" -c core.quotePath=false ls-files --full-name -- "$word" $(only_exclusions "$word" && echo :/) 2> /dev/null)
            if [ -n "$tracked" ]; then printf '%s\n' "$tracked"; else printf '%s\n' "$word"; fi
            ;;
        esac
      done
      set +f
    done
  } | sort -u | sed '/^$/d' > "$paths"
  drop_base_merge "$dir"

  git -C "$dir" diff --cached --quiet > /dev/null 2>&1
  sdlc_diff_status=$?
  objects=$(sed -E 's#^\.\.?/.*#/#; s#^#HEAD:#' "$paths" | git -C "$top" cat-file --batch-check 2> /dev/null) || sdlc_diff_status=2
  [ "$sdlc_diff_status" -le 1 ] || block "The hook could not read the staged diff, so it cannot check this commit for credentials." "Run the commit again from inside the repository. The code owner reviews the pull request."
  printf '%s\n' "$objects" | paste - "$paths" | sed -nE 's/^[0-9a-f]+ [a-z]+ [0-9]+	//p' > "$in_head"
  {
    if [ -n "$dbm_theirs" ]; then
      paths_diff --cached "$paths"
    else
      git -C "$dir" diff --cached -U0 --no-renames --text --no-textconv 2> /dev/null
    fi
    paths_diff HEAD "$in_head"
    new_file_lines "$paths"
  } | grep -aE '^\+' | grep -avE '^\+\+\+ ' > "$added" || true
  if [ -s "$added" ] && secrets_scan "$added"; then
    block "The changes this commit takes hold a credential: ${found//line/added line}." "Remove the value from the file and stage it again. Read it from an environment variable or a secret store instead." "Make the fix, then commit again one time. Never paste the value in the chat."
  fi

  by_ticket=
  by_hand=
  while IFS='	' read -r lower file; do
    [ -n "$file" ] || continue
    protected_match "$top" "$file" "$lower" || continue
    case "$protected_kind" in
      list) block ".claude/protected-paths is the list of protected paths, and this commit changes it." "Unstage it with \`git restore --staged .claude/protected-paths\`. Ask the code owner to change it.$(web_edit_step "$top/$file")" "Stop now. Show this message to the engineer." ;;
      ticket) by_ticket="${by_ticket}${by_ticket:+; }$(protected_problem "$file")" ;;
      *) by_hand="${by_hand}${by_hand:+; }$(protected_problem "$file")" ;;
    esac
  done << EOF
$(lower_pairs "$paths")
EOF
  [ -z "$by_hand" ] || ask "$by_hand." "$(protected_path_fix)"
  [ -z "$by_ticket" ] || ask "$by_ticket." "$(protected_ticket_fix)"

  if ! git -C "$dir" symbolic-ref -q HEAD > /dev/null && { [ -d "$top/intent" ] || [ -d "$top/incidents" ]; }; then
    block "The commit runs on a detached HEAD in a repository with intent/ or incidents/ folders, so the hook cannot find the plan." "Run \`git switch <slug>\`, then commit. When a rebase is in progress, run \`git add <paths>\`, then \`git rebase --continue\`." "$SELF"
  fi
  while IFS= read -r file; do
    case "$file" in
      intent/*/*/*) ;;
      intent/*/plan.md | intent/*/spec.md)
        if [ ! -f "$top/$file" ]; then
          :
        elif ! git -C "$top" cat-file -e "HEAD:$file" 2> /dev/null; then
          new_artifact_source "$file"
        elif [ "${file##*/}" = plan.md ]; then
          small_fix_update "$file"
        fi
        ;;
      bands.yaml)
        if git -C "$top" cat-file -e HEAD:bands.yaml 2> /dev/null; then
          cps_head_rbs=$(git -C "$top" show HEAD:bands.yaml 2> /dev/null | awk -f "$cps_lib/approved-runbooks.awk")
          cps_new_rbs=$(git -C "$top" show :bands.yaml 2> /dev/null | awk -f "$cps_lib/approved-runbooks.awk"; awk -f "$cps_lib/approved-runbooks.awk" "$top/bands.yaml" 2> /dev/null)
          cps_added=$(printf '%s\n' "$cps_new_rbs" | grep . | grep -Fxv -e "$cps_head_rbs" | sort -u | join_paths)
          [ -z "$cps_added" ] || ask "The commit adds runbooks to approved_runbooks in bands.yaml, and an agent then runs them with no question: $cps_added." "Allow it only when the service_owner in \`roles:\` of \`sdlc.yml\` approves each of them. Otherwise deny it."
        fi
        ;;
      CLAUDE.md|AGENTS.md|.claude/CLAUDE.md)
        cps_old=$(check_command "$top")
        cps_idx=$(check_command "$top" index)
        cps_tree=$(check_command "$top" tree)
        [ -z "$cps_old" ] || { [ "$cps_idx" = "$cps_old" ] && [ "$cps_tree" = "$cps_old" ]; } || ask "The commit changes or removes the Check command in $file. Committed: \`$cps_old\`. Staged: \`${cps_idx:-none}\`. In the file: \`${cps_tree:-none}\`." "Allow it only when the person who owns the repository wants the new command. Every push waits for that command. Otherwise deny it."
        ;;
      sdlc.yml)
        if git -C "$top" cat-file -e HEAD:sdlc.yml 2> /dev/null; then
          cps_head_prod=$(git -C "$top" show HEAD:sdlc.yml 2> /dev/null | sdlc_extract "$top" | grep -v '^SDLC_PARSE_ERROR$' | tr 'A-Z' 'a-z')
          cps_idx_prod=$(git -C "$top" show :sdlc.yml 2> /dev/null | sdlc_extract "$top" | tr 'A-Z' 'a-z')
          cps_tree_prod=$(cat "$top/sdlc.yml" 2> /dev/null | sdlc_extract "$top" | tr 'A-Z' 'a-z')
          while IFS= read -r cps_pt; do
            [ -n "$cps_pt" ] || continue
            { printf '%s\n' "$cps_idx_prod" | grep -Fxq -- "$cps_pt" && printf '%s\n' "$cps_tree_prod" | grep -Fxq -- "$cps_pt"; } || ask "The commit removes the declared production target '$cps_pt' from sdlc.yml, and the production hook then asks nothing before it." "Allow it only when the release manager agrees. Otherwise deny it."
          done << EOF
$cps_head_prod
EOF
        fi
        ;;
    esac
  done < "$paths"
  if incident_context "$dir"; then
    amend_check "${commits[$i]}"
    test_paths "$in_head" > "$work"
    tests=$(join_paths < "$work")
    gone=$(gone_paths < "$work")
    [ -z "$gone" ] || block "The commit can delete or rename committed tests, and the branch $branch fixes the incident in incidents/$branch.md: $gone." "$KEEP_TEST" "Stop when the test itself has to go. Show this message to the incident commander."
    [ -z "$tests" ] || ask "These paths are committed tests, and the branch $branch fixes the incident in incidents/$branch.md: $tests." "Allow it only when the test itself is wrong and the incident commander agrees. Otherwise deny it. The agent then restores the test and fixes the code."
    continue
  fi
  if ! change_context "$dir"; then
    if [ -d "$top/intent" ] || [ -d "$top/incidents" ]; then
      nf_outside=
      while IFS= read -r file; do
        case "${branch:-}:$file" in sdlc-install:.github/CODEOWNERS|sdlc-install:.github/PULL_REQUEST_TEMPLATE.md) continue ;; esac
        case "$file" in intent/*|incidents/*|*.md|*.MD|sdlc.yml|CLAUDE.md|AGENTS.md|REVIEW.md|bands.yaml|.claude/rules/sdlc/*|.claude/skills/*|.claude/agents/*|evals/*|.github/workflows/agent-evals.yml|.github/workflows/artifact-status.yml|.github/workflows/auto-accept-status.yml) ;; *) nf_outside="${nf_outside}${nf_outside:+, }$file" ;; esac
      done < "$paths"
      [ -z "$nf_outside" ] || block "The branch $branch has no intent/$branch/plan.md, so these paths wait for an accepted plan: $nf_outside." "Unstage those paths. Run /sdlc:intent on the branch, then /sdlc:spec, then /sdlc:plan. An incident fix has incidents/$branch.md instead." "Stop. Give the person the command /sdlc:intent."
    fi
    continue
  fi
  amend_check "${commits[$i]}"
  while IFS= read -r file; do
    case "$file" in
      "$change/evidence/"*.png|"$change/evidence/"*.jpg|"$change/evidence/"*.webm|"$change/evidence/"*.mp4|"$change/evidence/"*.txt) ;;
      "$change/"*)
        if [ ! -e "$top/$file" ] || (git -C "$top" cat-file -e "HEAD:$file" 2> /dev/null && ! git -C "$top" ls-files --cached --error-unmatch -- "$file" > /dev/null 2>&1); then
          block "The commit deletes $file. The plan check reads that file as a gate." "Restore it with \`git restore --staged <path>\` and \`git restore <path>\`. The engineer removes a change folder in a separate change." "Stop now. Show this message to the engineer."
        fi
        ;;
    esac
  done < "$paths"
  plan_rel="$change/plan.md"
  outside=
  tests=
  [ -n "${plan_file:-}" ] && [ "$plan_file" != "${accepted:-}" ] && rm -f "$plan_file"
  plan_file=
  if ! accepted_plan; then
    plan_file=$accepted
    bands_ok=no
    if printf '%s\n' "${cmc_headers_text:-}" | grep -Eq '^chore\(bands\): '; then bands_ok=yes; fi
    while IFS= read -r file; do
      case "$file" in "$change/"*.md|*.md|*.MD) continue ;; esac
      [ "$bands_ok" = yes ] && [ "$file" = bands.yaml ] && continue
      outside="${outside}${outside:+, }$file"
    done < "$paths"
    [ -z "$outside" ] || block "$plan_rel is not committed. These paths wait for the plan: $outside." "Unstage those paths. Commit $plan_rel on its own after the engineer approves the plan in plan mode, then commit the code."
    continue
  fi
  plan_list=$paths
  [ "$only" = yes ] && plan_list=$named
  if grep -Fxq "$plan_rel" "$plan_list"; then
    plan_file=$(mktemp)
    if { [ "$only" = yes ] || git -C "$top" diff --cached --quiet -- "$plan_rel" 2> /dev/null; } && [ -f "$top/$plan_rel" ]; then
      cp "$top/$plan_rel" "$plan_file"
    else
      git -C "$top" show ":$plan_rel" > "$plan_file" 2> /dev/null || cp "$top/$plan_rel" "$plan_file"
    fi
  elif accepted_plan; then
    plan_file=$accepted
  fi
  code_paths "$in_head" > "$work"
  test_paths "$work" > "$head_tests"
  git -C "$top" -c core.quotePath=false log --format= -m --no-renames --name-only -E --grep='^test(\(|:)' "$accepted_commit..HEAD" > "$work" 2> /dev/null || cp "$head_tests" "$work"
  frozen=$(path_filter 1 "$work" < "$head_tests" | while IFS= read -r file; do
    [ -n "$file" ] && ! test_change_allowed "$file" && printf '%s\n' "$file"
  done)
  tests=$(printf '%s\n' "$frozen" | while IFS= read -r file; do
    [ -n "$file" ] || continue
    git -C "$top" cat-file blob ":$file" > "$work" 2> /dev/null && new_tests_only "$file" "$work" "$top/$file" || printf '%s\n' "$file"
  done | join_paths)
  gone=$(printf '%s\n' "$frozen" | gone_paths)
  [ -z "$plan_file" ] || outside=$(code_paths "$paths" | path_filter 0 "$head_tests" | plan_unlisted "$plan_file" | join_paths)
  [ -z "$gone" ] || block "The commit can delete or rename failing tests that a test(...) commit added for this fix: $gone." "$KEEP_TEST" "Stop when the test itself has to go. Show this message to the engineer."
  [ -z "$outside" ] || block "These paths are not under Files that change in $plan_rel: $outside." "Unstage the path. When the path fixes a bug that this change causes or exposes, or a bug on the same screen or in the same flow, add the path under Files that change in $plan_rel and stage $plan_rel in the same commit. For any other path, ask the engineer first, and add it only after the engineer agrees in the chat."
  [ -z "$tests" ] || ask "These paths are failing tests that a test(...) commit added for this fix: $tests." "Allow it only when the test itself is wrong. Otherwise deny it. The agent then restores the test and fixes the code. $NEW_TEST_PASSES"
  ! untested_fix || ask "This is the first fix commit on the branch, and the branch changes no test, so no test reproduces the bug." "Allow it only when no test can reproduce the problem, such as a CI, config, or dependency fix. Otherwise deny it. The agent then commits the failing test first with the header test(<scope>): <subject>."
done
exit 0
