#!/bin/bash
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

scan=$(shell_strip_messages "$cmd")
shell_guard_write "$scan" && block "The command writes a file the plugin guards, such as .claude/settings.json or .git/*, and the hooks check only the Write and Edit tools." "Ask the engineer to change that file. Read it with a read command instead." "Stop now. Show this message to the engineer."
shell_self_auth "$scan" && block "The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code." "Stop now and ask the person to run the accept or grant command in their own terminal." "Stop now. Show this message to the engineer."
shell_opaque_exec "$scan" && block "The command pipes text into a shell, or runs a shell or eval on a variable or a substitution. The hook cannot read the commands it runs." "Write each command out as its own command, so the hooks can read it."
if printf '%s\n' "$scan" | grep -Eq '(^|[ ;&|(/])git( +(-[Cc] +[^ ]+|-[^ ]+))* +--(git-dir|work-tree)([= ]|$)'; then
  block "The command sets --git-dir or --work-tree. That moves git outside the repository that the plan check reads." "Run git from inside the repository, without --git-dir or --work-tree." "Stop now. Show this message to the engineer."
fi
sdlc_repo() {
  sr_top=$(git -C "$1" rev-parse --show-toplevel 2> /dev/null) && { [ -d "$sr_top/intent" ] || [ -d "$sr_top/incidents" ]; }
}
shell_var_subcommand "$scan" && block "The command runs git or gh with a subcommand from a variable or a substitution, so the hook cannot tell what it runs." "Run the git subcommand by its own name."
ref_text=$(shell_runner_text "$scan" "${cwd:-.}")
if printf '%s' "$ref_text" | grep -Eq '(^|[^a-z0-9_.-])git( +-[cC] +[^ ]+| +-[^ ]+)* +(commit|cherry-pick|rebase|revert|am|reset|checkout|switch|merge|pull|update-ref|commit-tree|branch|fetch)( |$)' && sdlc_repo "${cwd:-.}"; then
  block "The command runs a Makefile, justfile, Taskfile, package.json script, or script file. That file changes git history or the branch. The hook cannot check those steps against the plan." "Run the git step as its own command, so the plan check can read it."
fi
shell_invocations '[A-Za-z][A-Za-z-]*' "$scan"
git_dirs=("${cwd:-.}" "${inv_dir[@]}")
if shell_git_alias "$scan"; then
  for d in "${git_dirs[@]}"; do
    sdlc_repo "$d" && block "The command defines a git alias in a repository with intent/ or incidents/ folders. An alias can hide a commit from the plan check." "Run the git subcommand by its own name."
  done
fi
if shell_git_env "$scan" && [ "${#inv_dir[@]}" -gt 0 ]; then
  block "The command sets a GIT_ environment variable that moves the repository, the index, or the config away from what the plan check reads." "Run git from inside the repository, without GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE, or GIT_CONFIG variables."
fi

commit_message_check "$cmd"

for sub in cherry-pick am commit-tree update-ref revert rebase; do
  shell_invocations "$sub" "$scan"
  for i in "${!inv_dir[@]}"; do
    d=${inv_dir[$i]}
    case "${inv_prefix[$i]}" in rg\ *|grep\ *|echo\ *|printf\ *) continue ;; esac
    if change_context "$d" || incident_context "$d" || { d_top=$(git -C "$d" rev-parse --show-toplevel 2> /dev/null) && { [ -d "$d_top/intent" ] || [ -d "$d_top/incidents" ]; } && ! git -C "$d" symbolic-ref -q HEAD > /dev/null; }; then
      block "git $sub makes a commit without the plan check on an sdlc branch." "To take in the base branch, run \`git fetch\` and then \`git merge origin/<base>\`. Otherwise make the change in the working tree and commit it with git commit."
    fi
  done
done
for sub in reset branch checkout switch fetch; do
  shell_invocations "$sub" "$scan"
  for i in "${!inv_dir[@]}"; do
    case "${inv_prefix[$i]}" in rg\ *|grep\ *|echo\ *|printf\ *) continue ;; esac
    d=${inv_dir[$i]}
    sdlc_repo "$d" || continue
    args=" ${inv_args[$i]} "
    case "$sub" in
      reset)
        set -f
        for word in ${inv_args[$i]}; do
          case "$word" in --) break ;; -*) continue ;; esac
          git -C "$d" rev-parse -q --verify "$word^{commit}" > /dev/null 2>&1 || continue
          git -C "$d" merge-base --is-ancestor "$word" HEAD 2> /dev/null || block "git reset $word moves the branch to commits that are not on it, so they skip the plan check." "Merge only the base branch, for example \`git merge origin/main\`. Ask the engineer about any other reset." "Stop now. Show this message to the engineer."
        done
        set +f
        ;;
      branch) [[ $args =~ \ (--force|--move|-[A-Za-z]*[fMCm][A-Za-z]*)\  ]] && block "git branch ${BASH_REMATCH[1]} can move a branch to commits that skip the plan check." "Leave this branch as it is and create a new one with \`git switch -c <slug>\`." ;;
      fetch)
        set -f
        for word in ${inv_args[$i]}; do
          case "$word" in
            *:*)
              fe_dst=${word#*:}
              case "$fe_dst" in refs/remotes/*) ;; *) set +f; block "git fetch $word writes a local branch, so the plan check does not see the commits that arrive." "Fetch without a refspec, then merge origin/<base>. Ask the engineer about any other fetch." "Stop now. Show this message to the engineer." ;; esac
              ;;
          esac
        done
        set +f
        ;;
      *) [[ $args =~ \ (--force-create|-[A-Za-z]*[BC][A-Za-z]*)\  ]] && block "git $sub ${BASH_REMATCH[1]} can reset a branch to commits that skip the plan check." "Switch with \`git switch <slug>\`, or create a new branch with \`git switch -c <name>\`." "Stop now. Show this message to the engineer." ;;
    esac
  done
done

for sub in merge pull; do
  shell_invocations "$sub" "$scan"
  for i in "${!inv_args[@]}"; do
    case "${inv_prefix[$i]}" in rg\ *|grep\ *|echo\ *|printf\ *) continue ;; esac
    if sdlc_repo "${inv_dir[$i]}" && ! git -C "${inv_dir[$i]}" symbolic-ref -q HEAD > /dev/null; then
      block "git $sub runs on a detached HEAD in a repository with intent/ or incidents/ folders, so the hook cannot find the plan." "Switch to the branch <slug>, then merge the base branch."
    fi
    change_context "${inv_dir[$i]}" || incident_context "${inv_dir[$i]}" || continue
    remotes=$(git -C "${inv_dir[$i]}" remote 2> /dev/null | tr '\n' ' ')
    base=$(git -C "${inv_dir[$i]}" symbolic-ref -q --short refs/remotes/origin/HEAD 2> /dev/null)
    base=${base#origin/}
    [ -n "$base" ] || base=$(git -C "${inv_dir[$i]}" config init.defaultBranch 2> /dev/null)
    skip_value=no
    set -f
    for word in ${inv_args[$i]}; do
      if [ "$skip_value" = yes ]; then skip_value=no; continue; fi
      case "$word" in
        -m|--message|-s|-X|-F|--strategy|--strategy-option|--file) skip_value=yes; continue ;;
        -*) continue ;;
      esac
      case "$word" in
        */*)
          mr_remote=${word%%/*}
          mr_name=${word#*/}
          case " origin upstream " in *" $mr_remote "*) ;; *) block "git $sub $word brings commits from a remote that is not origin or upstream onto the sdlc branch." "Merge only origin/<base>, for example \`git merge origin/main\`. Ask the engineer about any other merge." ;; esac
          mr_ok=no
          if [ -n "$base" ]; then
            [ "$mr_name" = "$base" ] && mr_ok=yes
          else
            case "$mr_name" in main|master|trunk) mr_ok=yes ;; esac
          fi
          [ "$mr_ok" = yes ] || block "git $sub $word brings commits that the plan does not list onto the sdlc branch." "Merge only origin/<base>, for example \`git merge origin/main\`. Ask the engineer about any other merge."
          ;;
        "$branch") ;;
        main|master|trunk|"$base")
          [ "$sub" = pull ] && continue
          block "git merge $word merges a local branch. That branch can hold commits that skip the plan check." "Merge origin/<base>, for example \`git merge origin/main\`. Ask the engineer about any other merge."
          ;;
        origin|upstream)
          [ "$sub" = pull ] && continue
          block "git $sub $word names a remote, not a branch, so the hook cannot tell what arrives." "Name origin/<base> for a merge. Ask the engineer about any other merge."
          ;;
        *) block "git $sub $word brings commits that the plan does not list onto the sdlc branch." "Merge only origin/<base>, for example \`git merge origin/main\`. Ask the engineer about any other merge." ;;
      esac
    done
    set +f
  done
done

shell_var_command "$scan" && block "The command runs a program from a variable or a substitution, so the hook cannot tell whether it commits." "Write the command out as its own command."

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
trap 'rm -f "$added" "$paths" "$named" "${plan_file:-}" "${accepted:-}"' EXIT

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

commits=("${inv_args[@]}")
commit_dirs=("${inv_dir[@]}")
drop_base_merge() {
  dbm_head=$(git -C "$1" rev-parse -q --verify MERGE_HEAD 2> /dev/null) || return 0
  dbm_base=$(GIT_TERMINAL_PROMPT=0 git -C "$1" ls-remote origin HEAD 2> /dev/null | awk 'NR == 1 { print $1 }')
  [ -n "$dbm_base" ] || dbm_base=$(git -C "$1" rev-parse -q --verify refs/remotes/origin/HEAD 2> /dev/null || git -C "$1" rev-parse -q --verify refs/remotes/origin/main 2> /dev/null || git -C "$1" rev-parse -q --verify refs/remotes/origin/master 2> /dev/null)
  [ -n "$dbm_base" ] || return 0
  git -C "$1" cat-file -e "$dbm_base^{commit}" 2> /dev/null || GIT_TERMINAL_PROMPT=0 git -C "$1" fetch -q origin HEAD 2> /dev/null
  git -C "$1" merge-base --is-ancestor "$dbm_head" "$dbm_base" 2> /dev/null || return 0
  dbm_own=$({ git -C "$1" -c core.quotePath=false diff --cached --no-renames --name-only "$dbm_head"; git -C "$1" -c core.quotePath=false diff --no-renames --name-only; } 2> /dev/null)
  dbm_theirs=$(git -C "$1" -c core.quotePath=false diff --cached --no-renames --name-only 2> /dev/null | grep -vxF -e "${dbm_own:-/}")
  [ -n "$dbm_theirs" ] || return 0
  dbm_kept=$(grep -vxF -e "$dbm_theirs" "$paths")
  printf '%s\n' "$dbm_kept" | sed '/^$/d' > "$paths"
}

for i in "${!commits[@]}"; do
  dir=${commit_dirs[$i]}
  printf ' %s ' "${commits[$i]}" | grep -Eq '(^| )(--no-veri[fy]*|-[aeiopqsvz]*n[a-zA-Z]*)( |$)' && block "git commit --no-verify skips repository commit hooks." "Commit without --no-verify or -n so repository hooks run." "Stop now. Show this message to the engineer."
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
          block "$file matches the line \`$protected_glob ticket\` in .claude/protected-paths, and CHANGE_TICKET does not match the pattern \`$protected_ticket_re\`." "Unstage $file. Ask the change manager for a real ticket id. The engineer exports CHANGE_TICKET=<ticket id> in the shell that starts the editor." "Stop now. Show this message to the engineer."
        fi
        block "$file matches the line \`$protected_glob ticket\` in .claude/protected-paths, and CHANGE_TICKET is not set." "Unstage $file. Ask the change manager for a ticket. The engineer exports CHANGE_TICKET=<ticket id> in the shell that starts the editor." "Stop now. Show this message to the engineer."
        ;;
      *) block "$file matches the line \`$protected_glob\` in .claude/protected-paths." "Unstage $file and restore it with \`git restore --staged $file\` and \`git restore $file\`. Change the source it is generated from, or ask the code owner." "Stop now. Show this message to the engineer." ;;
    esac
  done < "$paths"

  if ! git -C "$dir" symbolic-ref -q HEAD > /dev/null && { [ -d "$top/intent" ] || [ -d "$top/incidents" ]; }; then
    block "The commit runs on a detached HEAD in a repository with intent/ or incidents/ folders, so the hook cannot find the plan." "Switch to the branch <slug>, then commit."
  fi
  while IFS= read -r file; do
    case "$file" in
      bands.yaml)
        if git -C "$top" cat-file -e HEAD:bands.yaml 2> /dev/null; then
          rb_awk='
            /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
            /^[[:space:]]*approved_runbooks[[:space:]]*:/ {
              v = $0; sub(/^[^:]*:/, "", v); sub(/[[:space:]]+#.*$/, "", v); gsub(/[[:space:]]/, "", v); gsub(/^\[|\]$/, "", v)
              n = split(v, part, ","); for (i = 1; i <= n; i++) { gsub(/^["\047]|["\047]$/, "", part[i]); if (part[i] != "") print part[i] }
              inlist = 1; next
            }
            inlist && /^[[:space:]]*-/ {
              item = $0; sub(/^[[:space:]]*-[[:space:]]*/, "", item); sub(/[[:space:]]+#.*$/, "", item); gsub(/^["\047]|["\047]$/, "", item)
              if (item != "") print item; next
            }
            inlist { exit }
          '
          cps_head_rbs=$(git -C "$top" show HEAD:bands.yaml 2> /dev/null | awk "$rb_awk")
          cps_new_rbs=$(git -C "$top" show :bands.yaml 2> /dev/null | awk "$rb_awk"; cat "$top/bands.yaml" 2> /dev/null | awk "$rb_awk")
          while IFS= read -r cps_rb; do
            [ -n "$cps_rb" ] || continue
            printf '%s\n' "$cps_head_rbs" | grep -Fxq -- "$cps_rb" || block "The commit adds '$cps_rb' to approved_runbooks in committed bands.yaml. An agent cannot self-approve runbooks." "Unstage bands.yaml and ask the service owner to commit the runbook approval outside this session." "Stop now. Show this message to the service owner."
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
          sy_awk='
            /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
            {
              sub(/[[:space:]]+#.*$/, "")
              ind = match($0, /[^ ]/) - 1
              t = substr($0, ind + 1)
              if (in_prod && ind <= p_ind) in_prod = 0
              if (t ~ /^(prod|production)[[:space:]]*:/) { in_prod = 1; p_ind = ind; next }
              if (in_prod && t ~ /^(command|workflow)[[:space:]]*:/) {
                v = t; sub(/^[^:]*:[[:space:]]*/, "", v); gsub(/^["\047]|["\047]$/, "", v)
                if (v != "" && substr(v, 1, 1) != "<") print tolower(v)
              }
            }
          '
          cps_head_prod=$(git -C "$top" show HEAD:sdlc.yml 2> /dev/null | awk "$sy_awk")
          cps_idx_prod=$(git -C "$top" show :sdlc.yml 2> /dev/null | awk "$sy_awk")
          cps_tree_prod=$(cat "$top/sdlc.yml" 2> /dev/null | awk "$sy_awk")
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
    case " ${commits[$i]} " in
      *" --amend "*) block "git commit --amend rewrites the last commit on an sdlc branch. That can alter an incident record or a committed test." "Make a new commit instead of --amend. Ask the engineer when a commit must be rewritten." "Stop now. Show this message to the engineer." ;;
    esac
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
        case "$file" in intent/*|incidents/*|sdlc.yml|CLAUDE.md|AGENTS.md|REVIEW.md|bands.yaml|.claude/rules/sdlc/*|.claude/skills/*|.claude/agents/*|evals/*|.github/workflows/agent-evals.yml) ;; *) nf_outside="${nf_outside}${nf_outside:+, }$file" ;; esac
      done < "$paths"
      if [ -n "$nf_outside" ] && [ -n "${branch:-}" ] && [ -f "$top/incidents/$branch.md" ]; then
        block "incidents/$branch.md exists on disk but is not committed in HEAD yet, so these paths wait: $nf_outside." "Commit incidents/$branch.md first with \`git add incidents/$branch.md && git commit -m \"docs(incident): add lessons\"\`." "Stop now. Tell the engineer to commit the incident file."
      fi
      [ -z "$nf_outside" ] || block "The branch $branch has no intent/$branch folder, so these paths wait for an intent: $nf_outside." "Unstage those paths. A branch name holds no slash, so run \`git switch -c <slug>\` first when this one does. Run /sdlc:intent on the branch. An incident fix has incidents/$branch.md instead." "Stop. Give the person the one command /sdlc:intent, which asks them the intent questions."
    fi
    continue
  fi
  case " ${commits[$i]} " in
    *" --amend "*) block "git commit --amend rewrites the last commit on an sdlc branch. That can alter an acceptance commit or a committed test." "Make a new commit instead of --amend. Ask the engineer when a commit must be rewritten." "Stop now. Show this message to the engineer." ;;
  esac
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
  while IFS= read -r file; do
    lfile=$(printf '%s' "$file" | tr 'A-Z' 'a-z')
    lchange=$(printf '%s' "$change" | tr 'A-Z' 'a-z')
    case "$lfile" in "$lchange/intent.md"|"$lchange/spec.md"|"$lchange/plan.md") ;; *) continue ;; esac
    if git -C "$top" cat-file -e "HEAD:$file" 2> /dev/null; then
      acc_added=$(
        git -C "$top" diff --cached --text --no-textconv -U0 HEAD -- "$file" 2> /dev/null
        git -C "$top" diff --text --no-textconv -U0 HEAD -- "$file" 2> /dev/null
      )
    else
      acc_added=$(
        git -C "$top" show ":$file" 2> /dev/null | sed 's/^/+/' || true
        [ -f "$top/$file" ] && sed 's/^/+/' "$top/$file"
      )
    fi
    if printf '%s\n' "$acc_added" | grep -a '^+' | grep -Eaiq "^\+.*($acceptance_line_re)"; then
      block "The commit adds an acceptance line to $file. A person writes that line, not an agent." "Unstage $file and remove the acceptance line. Ask the person to write the line and commit it outside this command." "Stop now. Tell the person that the acceptance line is theirs to write."
    fi
  done < "$paths"
  plan_rel="$change/plan.md"
  outside=
  tests=
  test_outside=
  [ -n "${plan_file:-}" ] && [ "$plan_file" != "${accepted:-}" ] && rm -f "$plan_file"
  plan_file=
  if ! accepted_plan; then
    plan_file=$accepted
    bands_ok=no
    if printf '%s\n' "${cmc_headers_text:-}" | grep -Eq '^chore\(bands\): '; then bands_ok=yes; fi
    while IFS= read -r file; do
      case "$file" in "$change/"*.md) continue ;; esac
      [ "$bands_ok" = yes ] && [ "$file" = bands.yaml ] && continue
      outside="${outside}${outside:+, }$file"
    done < "$paths"
    [ -z "$outside" ] || block "$change has no committed Accepted by line in $plan_rel. These paths wait for the plan: $outside." "Unstage those paths. Run /sdlc:plan, and commit code after the engineer accepts the plan." "Stop now. Tell the person that the change waits for an accepted plan."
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
    case "$file" in "$change/"*.md|"$change/evidence/"*.png|"$change/evidence/"*.jpg|"$change/evidence/"*.webm|"$change/evidence/"*.mp4|"$change/evidence/"*.txt) continue ;; esac
    if is_test_path "$file" && git -C "$top" cat-file -e "HEAD:$file" 2> /dev/null; then
      test_change_allowed "$file" || tests="${tests}${tests:+, }$file"
      continue
    fi
    [ -n "$plan_file" ] || continue
    if plan_lists "$file" "$plan_file"; then continue; fi
    if is_test_path "$file"; then
      test_outside="${test_outside}${test_outside:+, }$file"
    else
      outside="${outside}${outside:+, }$file"
    fi
  done < "$paths"
  [ -z "$tests" ] || block "These paths are committed tests that the accepted $plan_rel does not allow you to change: $tests." "Unstage them with \`git restore --staged <path>\` and restore them with \`git restore <path>\`. Fix the code, not the test. When a test is wrong, ask the engineer to add it under Files that change and accept the plan again." "Stop now. Show this message to the engineer."
  [ -z "$test_outside" ] || block "These test paths are not under Files that change in $plan_rel: $test_outside." "Unstage them with \`git restore --staged <path>\`. Ask the engineer to add them under Files that change and accept the plan again. The engineer writes a new Accepted by line with a new date in its own commit." "Stop now. Show this message to the engineer."
  [ -z "$outside" ] || block "These paths are not under Files that change in $plan_rel: $outside." "Unstage the path. When the path belongs in the change, ask the engineer. After the engineer agrees in the chat, add the path under Files that change in $plan_rel and stage $plan_rel in the same commit."
done
exit 0
