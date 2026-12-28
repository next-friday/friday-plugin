#!/bin/bash
cps_lib="$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib"
. "$cps_lib/sdlc-targets.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/plan-context.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/shell-command.sh"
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
  shell_ask "$(printf "The sdlc plugin hook asks before this command: %s\nProblem: %s\nFix: %s" "$(printf "%s" "$cmd" | sed -E "s#://[^/@ ]+@#://***@#g")" "$1" "$2")"
}

scan=$(shell_strip_messages "$cmd")
shell_self_auth "$scan" && block "The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code." "Stop now and ask the person to run the accept or grant command in their own terminal. To read the grants, run \`grant status\` as the whole command." "Stop now. Show this message to the engineer."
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
    block "The command commits and also runs \`$seg\`. That extra step can change files after the hook reads them." "Run the other steps as their own command first. Then run \`git add <paths> && git commit -m <message>\` as a separate command, with each path written out."
  done <<EOF
$(shell_segments "$scan")
EOF
fi
added=$(mktemp)
paths=$(mktemp)
named=$(mktemp)
accepted=
trap 'shell_ask_flush; rm -f "$added" "$paths" "$named" "${plan_file:-}" "${accepted:-}"' EXIT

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

commits=("${inv_args[@]}")
commit_dirs=("${inv_dir[@]}")
drop_base_merge() {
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

for i in "${!commits[@]}"; do
  dir=${commit_dirs[$i]}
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
            tracked=$(git -C "${inv_dir[$j]}" -c core.quotePath=false ls-files --full-name -- "$word" 2> /dev/null)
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
  [ "$sdlc_diff_status" -le 1 ] || block "The hook could not read the staged diff, so it cannot check this commit for credentials." "Run the commit again from inside the repository. The code owner reviews the pull request."
  {
    git -C "$dir" diff --cached -U0 --no-renames --text --no-textconv 2> /dev/null
    while IFS= read -r file; do
      if git -C "$top" cat-file -e "HEAD:$file" 2> /dev/null; then
        git -C "$top" diff --text --no-textconv -U0 HEAD -- "$file" 2> /dev/null
      elif [ -f "$top/$file" ]; then
        sed 's/^/+/' "$top/$file"
      fi
    done < "$paths"
  } | grep -aE '^\+' | grep -avE '^\+\+\+ ' > "$added" || true
  if [ -s "$added" ] && secrets_scan "$added"; then
    block "The changes this commit takes hold a credential: ${found//line/added line}." "Remove the value from the file and stage it again. Read it from an environment variable or a secret store instead." "Make the fix, then commit again one time. Never paste the value in the chat."
  fi

  while IFS= read -r file; do
    protected_match "$top" "$file" || continue
    case "$protected_kind" in
      list) block ".claude/protected-paths is the list of protected paths, and this commit changes it." "Unstage it with \`git restore --staged .claude/protected-paths\`. Ask the code owner to change it." "Stop now. Show this message to the engineer." ;;
      ticket)
        if [ "$protected_ticket_state" = format ]; then
          block "$file matches the line \`$protected_glob ticket\` in .claude/protected-paths, and CHANGE_TICKET does not match the pattern \`$protected_ticket_re\`." "Unstage $file. The engineer runs \`npx github:next-friday/friday-plugin grant ticket <id>\` in their own terminal with the ticket from the change manager in \`roles:\` of \`sdlc.yml\`." "Stop now. Show this message to the engineer."
        fi
        block "$file matches the line \`$protected_glob ticket\` in .claude/protected-paths, and CHANGE_TICKET is not set." "Unstage $file. The engineer runs \`npx github:next-friday/friday-plugin grant ticket <id>\` in their own terminal with the ticket from the change manager in \`roles:\` of \`sdlc.yml\`." "Stop now. Show this message to the engineer."
        ;;
      *) block "$file matches the line \`$protected_glob\` in .claude/protected-paths." "Unstage $file and restore it with \`git restore --staged $file\` and \`git restore $file\`. Change the source it is generated from, or ask the code owner." "Stop now. Show this message to the engineer." ;;
    esac
  done < "$paths"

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
          while IFS= read -r cps_rb; do
            [ -n "$cps_rb" ] || continue
            printf '%s\n' "$cps_head_rbs" | grep -Fxq -- "$cps_rb" || block "The commit adds '$cps_rb' to approved_runbooks in committed bands.yaml. An agent cannot self-approve runbooks." "Unstage bands.yaml and ask the service_owner in \`roles:\` of \`sdlc.yml\` to commit the runbook approval outside this session." "Stop now. Show this message to the service_owner in \`roles:\` of \`sdlc.yml\`."
          done << EOF
$cps_new_rbs
EOF
        fi
        ;;
      CLAUDE.md|AGENTS.md|.claude/CLAUDE.md)
        cps_old=$(check_command "$top")
        [ -z "$cps_old" ] || { [ "$(check_command "$top" index)" = "$cps_old" ] && [ "$(check_command "$top" tree)" = "$cps_old" ]; } || block "The commit changes or removes the Check command in $file." "Unstage $file. The person who owns the repository changes the Check line and commits it in their own terminal."
        ;;
      sdlc.yml)
        if git -C "$top" cat-file -e HEAD:sdlc.yml 2> /dev/null; then
          cps_head_prod=$(git -C "$top" show HEAD:sdlc.yml 2> /dev/null | sdlc_extract "$top" | grep -v '^SDLC_PARSE_ERROR$' | tr 'A-Z' 'a-z')
          cps_idx_prod=$(git -C "$top" show :sdlc.yml 2> /dev/null | sdlc_extract "$top" | tr 'A-Z' 'a-z')
          cps_tree_prod=$(cat "$top/sdlc.yml" 2> /dev/null | sdlc_extract "$top" | tr 'A-Z' 'a-z')
          while IFS= read -r cps_pt; do
            [ -n "$cps_pt" ] || continue
            { printf '%s\n' "$cps_idx_prod" | grep -Fxq -- "$cps_pt" && printf '%s\n' "$cps_tree_prod" | grep -Fxq -- "$cps_pt"; } || block "The commit removes declared production target '$cps_pt' from committed sdlc.yml." "Unstage sdlc.yml and ask the code owner or release manager to change deploy.prod." "Stop now. Show this message to the release manager."
          done << EOF
$cps_head_prod
EOF
        fi
        ;;
    esac
  done < "$paths"
  if incident_context "$dir"; then
    tests=
    while IFS= read -r file; do
      is_test_path "$file" && git -C "$top" cat-file -e "HEAD:$file" 2> /dev/null && tests="${tests}${tests:+, }$file"
    done < "$paths"
    [ -z "$tests" ] || block "These paths are committed tests, and the branch $branch fixes the incident in incidents/$branch.md: $tests." "Restore them with \`git restore --staged <path>\` and \`git restore <path>\`. Fix the code, not the test." "Stop now. Show this message to the incident commander."
    continue
  fi
  if ! change_context "$dir"; then
    if [ -d "$top/intent" ] || [ -d "$top/incidents" ]; then
      nf_outside=
      while IFS= read -r file; do
        case "${branch:-}:$file" in sdlc-install:.github/CODEOWNERS|sdlc-install:.github/PULL_REQUEST_TEMPLATE.md) continue ;; esac
        case "$file" in intent/*|incidents/*|*.md|*.MD|sdlc.yml|CLAUDE.md|AGENTS.md|REVIEW.md|bands.yaml|.claude/rules/sdlc/*|.claude/skills/*|.claude/agents/*|evals/*|.github/workflows/agent-evals.yml|.github/workflows/artifact-status.yml|.github/workflows/auto-accept-status.yml) ;; *) nf_outside="${nf_outside}${nf_outside:+, }$file" ;; esac
      done < "$paths"
      [ -z "$nf_outside" ] || [ -n "$branch" ] || block "HEAD is detached, so these paths have no plan: $nf_outside." "Switch to the branch of the change, then commit."
      [ -z "$nf_outside" ] || block "The branch $branch has no intent/$branch/plan.md, so these paths wait for an accepted plan: $nf_outside." "Unstage those paths. Run /sdlc:intent on the branch, then /sdlc:spec, then /sdlc:plan. An incident fix has incidents/$branch.md instead." "Stop. Give the person the command /sdlc:intent."
    fi
    continue
  fi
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
    printf '%s' "$cmd" | perl -0777 -ne 'exit(/\bcommit\b(?:(?!\s(?:-[A-Za-z]*m|--message))[^;&|\n])*\s(?:-[A-Za-z]*m|--message)(?:\s+|=)?(?:"\$\(\s*cat\s*<<-?\s*["\x27]?\w+["\x27]?\s*\n\s*|["\x27])?chore\(bands\): /s ? 0 : 1)' && bands_ok=yes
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
  while IFS= read -r file; do
    case "$file" in *.md|*.MD|"$change/evidence/"*.png|"$change/evidence/"*.jpg|"$change/evidence/"*.webm|"$change/evidence/"*.mp4|"$change/evidence/"*.txt) continue ;; esac
    if is_test_path "$file" && git -C "$top" cat-file -e "HEAD:$file" 2> /dev/null; then
      test_change_allowed "$file" || tests="${tests}${tests:+, }$file"
      continue
    fi
    [ -n "$plan_file" ] || continue
    plan_lists "$file" "$plan_file" || outside="${outside}${outside:+, }$file"
  done < "$paths"
  [ -z "$tests" ] || block "These paths are failing tests that a test(...) commit added for this fix: $tests." "Unstage them with \`git restore --staged <path>\` and restore them with \`git restore <path>\`. Fix the code, not the test. When the test itself is wrong, stop and ask the engineer." "Stop now. Show this message to the engineer."
  [ -z "$outside" ] || block "These paths are not under Files that change in $plan_rel: $outside." "Unstage the path. When the path fixes a bug that this change causes or exposes, or a bug on the same screen or in the same flow, add the path under Files that change in $plan_rel and stage $plan_rel in the same commit. For any other path, ask the engineer first, and add it only after the engineer agrees in the chat."
done
exit 0
