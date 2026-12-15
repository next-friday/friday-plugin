#!/bin/bash
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/shell-command.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/release-approval.sh"
input=$(cat)
shell_command_read "$input"
[ -n "$cmd" ] || exit 0
text=$(shell_strip_messages "$cmd")
if shell_guard_write "$text"; then
  { echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"; echo "Problem: The command writes a file the plugin guards, such as .claude/settings.json or .git/*."; echo "Fix: Ask the engineer to change that file."; echo "Retry: Do not run this command again."; } >&2
  exit 2
fi
if shell_self_auth "$text"; then
  { echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"; echo "Problem: The command invokes a human-only approval or grant command (accept or grant)."; echo "Fix: Ask the person to run the accept or grant command in their own terminal."; echo "Retry: Stop and show this message to the release manager or the engineer."; } >&2
  exit 2
fi
if shell_opaque_exec "$text"; then
  { echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"; echo "Problem: The command pipes text into a shell, or runs a shell or eval on a variable or a substitution. The hook cannot tell whether it deploys to production."; echo "Fix: Write each command out as its own command, so the hook can read it."; echo "Retry: Make the fix yourself, then run the command again one time. The rewritten command passes the same production gate. When the same block repeats, stop and show this message to the release manager or the incident commander."; } >&2
  exit 2
fi
lower=$(printf '%s' "$text" | tr -d "'\"\\\\" | tr 'A-Z' 'a-z')
ref_lower=$(shell_runner_text "$cmd" "${cwd:-.}" | tr -d "'\"\\\\" | tr 'A-Z' 'a-z')
sdlc_hay=$(printf '%s\n%s' "$lower" "$ref_lower" | tr -s '[:space:]' ' ')
sdlc_extract() {
  tr -d '\r' | awk -v top="$1" '
    function clean(v,    nm) {
      sub(/^[[:space:]]+/, "", v)
      sub(/[[:space:]]+#.*$/, "", v)
      sub(/[[:space:]]+$/, "", v)
      if (match(v, /^&[^[:space:]]+[[:space:]]+/)) {
        nm = substr(v, 2, RLENGTH - 1)
        sub(/[[:space:]]+$/, "", nm)
        v = substr(v, RLENGTH + 1)
        gsub(/^["\047]|["\047]$/, "", v)
        anc[nm] = v
        return v
      }
      gsub(/^["\047]|["\047]$/, "", v)
      if (v ~ /^\*[^[:space:]]+$/) return anc[substr(v, 2)]
      return v
    }
    function emit(key, v,    n, part, wf, wfline, wfname) {
      v = clean(v)
      if (v == "" || v ~ /^</ || v ~ /^[>|][+-]?$/) return
      if (key == "workflow") {
        n = split(v, part, "/")
        if (n > 2 && part[1] == ".github" && part[2] == "workflows") {
          wf = top "/.github/workflows/" part[n]
          while ((getline wfline < wf) > 0) {
            sub(/\r$/, "", wfline)
            if (tolower(wfline) ~ /^[ \t]*name:[ \t]*/) {
              wfname = clean(substr(wfline, index(wfline, ":") + 1))
              if (wfname != "") print wfname
              break
            }
          }
          close(wf)
        }
        v = part[n]
      }
      print v
    }
    function flow(rest,    items, n, i, item, low) {
      sub(/[[:space:]]+#.*$/, "", rest)
      gsub(/^\{+|\}+[[:space:]]*$/, "", rest)
      n = split(rest, items, ",")
      for (i = 1; i <= n; i++) {
        item = items[i]
        sub(/^[[:space:]]+/, "", item)
        sub(/\}+[[:space:]]*$/, "", item)
        gsub(/["\047]/, "", item)
        low = tolower(item)
        if (low ~ /^command:/) emit("command", substr(item, index(item, ":") + 1))
        if (low ~ /^workflow:/) emit("workflow", substr(item, index(item, ":") + 1))
      }
    }
    /^[[:space:]]*$/ { next }
    {
      match($0, /[^[:space:]]/)
      ind = RSTART
      text = substr($0, ind)
      if (blockkey != "") {
        if (ind > bind) { held = held (held == "" ? "" : " ") text; next }
        emit(blockkey, held)
        blockkey = ""
        held = ""
      }
      if (text ~ /^#/) next
      if (match(text, /^[^:]+:[[:space:]]+&[^[:space:]]+[[:space:]]+/)) clean(substr(text, index(text, ":") + 1))
      low = tolower(text)
      if (inprod && ind <= pbase) inprod = 0
      if (low ~ /^deploy:/) {
        indeploy = 1
        dbase = ind
        cind = 0
        rest = substr(text, 8)
        sub(/^[[:space:]]+/, "", rest)
        sub(/^&[^[:space:]]+[[:space:]]+/, "", rest)
        if (rest ~ /^\{/) {
          indeploy = 0
          gsub(/["\047]/, "", rest)
          p = index(tolower(rest), "production:")
          plen = 11
          if (p == 0) { p = index(tolower(rest), "prod:"); plen = 5 }
          if (p > 0) {
            rest = substr(rest, p + plen)
            sub(/^[[:space:]]+/, "", rest)
            sub(/^&[^[:space:]]+[[:space:]]+/, "", rest)
            if (rest ~ /^\{/) flow(rest)
          }
        }
        next
      }
      if (indeploy && ind <= dbase) indeploy = 0
      if (indeploy && cind == 0) cind = ind
      if (!inprod && low ~ /^(prod|production):/ && ((indeploy && ind == cind) || ind == 1)) {
        rest = substr(text, index(text, ":") + 1)
        sub(/^[[:space:]]+/, "", rest)
        sub(/^&[^[:space:]]+[[:space:]]+/, "", rest)
        if (rest ~ /^\{/) { flow(rest); next }
        inprod = 1
        pbase = ind
        next
      }
      if (!inprod) next
      if (low ~ /^(command|workflow):/) {
        key = (low ~ /^command:/) ? "command" : "workflow"
        v = substr(text, index(text, ":") + 1)
        sub(/^[[:space:]]+/, "", v)
        if (v ~ /^[>|][+-]?([[:space:]]+#.*)?$/) { blockkey = key; bind = ind; held = ""; next }
        emit(key, v)
      }
    }
    END { if (blockkey != "") emit(blockkey, held) }
  ' || printf 'SDLC_PARSE_ERROR\n'
}
sdlc_hit=no
while IFS= read -r sdlc_dir; do
  [ "$sdlc_hit" = no ] || break
  sdlc_top=$(git -C "$sdlc_dir" rev-parse --show-toplevel 2> /dev/null) || continue
  sdlc_decl=
  if git -C "$sdlc_top" cat-file -e HEAD:sdlc.yml 2> /dev/null; then
    sdlc_decl=$(git -C "$sdlc_top" show HEAD:sdlc.yml 2> /dev/null | sdlc_extract "$sdlc_top")
  fi
  if [ -f "$sdlc_top/sdlc.yml" ]; then
    sdlc_wt=$(sdlc_extract "$sdlc_top" < "$sdlc_top/sdlc.yml")
    sdlc_decl="${sdlc_decl}${sdlc_decl:+
}${sdlc_wt}"
  fi
  [ -n "$sdlc_decl" ] || continue
  while IFS= read -r declared; do
    if [ "$declared" = SDLC_PARSE_ERROR ]; then
      { echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"; echo "Problem: The hook could not read sdlc.yml, so it cannot check the production declaration."; echo "Fix: Ask the engineer to correct sdlc.yml. The release manager confirms the target."; echo "Retry: Stop and show this message to the release manager. Wait for their confirmation before you run this command again."; } >&2
      exit 2
    fi
    declared=$(printf '%s' "$declared" | tr 'A-Z' 'a-z' | tr -d "'\"\\\\" | tr -s '[:space:]' ' ' | sed -E 's/^ +//; s/ +$//')
    [ -n "$declared" ] || continue
    if printf '%s' "$sdlc_hay" | grep -Fq -- "$declared"; then
      sdlc_hit=yes
      break
    fi
  done << EOF
$sdlc_decl
EOF
done << EOF
$(shell_dirs "$cmd" "${cwd:-.}")
EOF
[ "$sdlc_hit" = yes ] && lower="$lower production deploy"
push_trim() {
  perl -ne 'chomp; if (/(^|[^a-z0-9_.-])git( +[^ ]+)* +push( |$)/) { my ($h, $t) = /^(.*?\bpush)\b(.*)$/; my @w = split " ", $t; my @k; my $r = 0; for (my $i = 0; $i < @w; $i++) { my $x = $w[$i]; if ($x =~ /^(-o|--push-option|--receive-pack|--exec)$/) { push @k, $x, $w[$i + 1] // ""; $i++; next } if ($x =~ /^--repo=(.*)$/) { push @k, $1; $r = 1; next } if ($x eq "--repo") { push @k, $w[$i + 1] // ""; $i++; $r = 1; next } if ($x =~ /^-/) { push @k, $x; next } if (!$r) { push @k, $x; $r = 1; next } push @k, $x if $x =~ /:/ || $x =~ m{^(prod|production)[0-9]*([-_/]|$)|[-_/](prod|production)[0-9]*$} } print "$h @k\n" } else { print "$_\n" }'
}
prod_lower=$(shell_segments "$lower" | push_trim)
printf '%s\n%s' "$prod_lower" "$ref_lower" | grep -Eq '(^|[^a-z0-9])(production|prod)[0-9]*([^a-z0-9]|$)' || exit 0
if shell_var_subcommand "$text"; then
  { echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"; echo "Problem: The command runs git or gh with a subcommand from a variable or a substitution. It names production. The hook cannot tell what it deploys."; echo "Fix: Run the deploy as a command on its own, with its subcommand written out."; echo "Retry: Make the fix yourself, then run the command again one time. The rewritten command passes the same production gate. When the same block repeats, stop and show this message to the release manager or the incident commander."; } >&2
  exit 2
fi
if shell_var_command "$text"; then
  { echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"; echo "Problem: The command runs a program from a variable or a substitution. It names production. The hook cannot tell what it deploys."; echo "Fix: Write the deploy command out as its own command. The release manager or the incident commander confirms the target."; echo "Retry: Make the fix yourself, then run the command again one time. The rewritten command passes the same production gate. When the same block repeats, stop and show this message to the release manager or the incident commander."; } >&2
  exit 2
fi
printf '%s\n%s' "$lower" "$ref_lower" | grep -Eq 'deploy|release|rollout|promote|publish|sync|apply|upgrade|kubectl|helm|terraform|pulumi|ansible|serverless|cdk|fly|vercel|netlify|heroku|gcloud|aws|az |ship|compose|docker|argocd|wrangler|skaffold|kustomize|eksctl|nomad|railway|gh( +[^ ]+)* +workflow +run|git( +[^ ]+)* +push( |$)' || exit 0

ro_verbs() {
  printf '%s' "$ro_args" | grep -Eq "$2" && return 1
  ro_sub=
  ro_sub2=
  ro_skip=no
  set -f
  for ro_tok in $ro_args; do
    if [ "$ro_skip" = yes ]; then ro_skip=no; continue; fi
    case "$ro_tok" in
      -n|--namespace|-f|--filename|-c|--container|--context|--kube-context|--kubeconfig|--cluster|--user|-o|--output|-l|--selector|-H|--host|-chdir|--chdir)
        ro_skip=yes
        continue
        ;;
      -*) continue ;;
    esac
    if [ -z "$ro_sub" ]; then
      ro_sub=$ro_tok
    elif [ "$ro_sub" = config ] && [ -z "$ro_sub2" ]; then
      ro_sub2=$ro_tok
      break
    else
      break
    fi
  done
  set +f
  if [ "$ro_sub" = config ] && [ -n "$ro_sub2" ]; then
    printf ' %s ' "$ro_sub2" | grep -Eq "$1"
    return
  fi
  [ -n "$ro_sub" ] && printf ' %s ' "$ro_sub" | grep -Eq "$1"
}

read_only() {
  ro_clean=$(printf '%s' "$1" | tr -d "'\"\\\\")
  set -f
  set -- $ro_clean
  set +f
  [ $# -gt 0 ] || return 0
  ro_cfg=read-only-verbs.txt
  ro_first=${1##*/}
  ro_args=" ${*:2} "
  printf '%s\n' "$ro_first" | grep -Eqx "cd|pushd|$(hook_config_value "$ro_cfg" first)" && return 0
  case "$ro_first" in
    rg) case "$ro_args" in *" $(hook_config_value "$ro_cfg" rg_flag)"*) return 1 ;; esac; return 0 ;;
    bat) case "$ro_args" in *" $(hook_config_value "$ro_cfg" bat_flag)"*) return 1 ;; esac; return 0 ;;
    kubectl) ro_verbs "$(hook_config_value "$ro_cfg" kubectl_read)" "$(hook_config_value "$ro_cfg" kubectl_write)"; return ;;
    helm) ro_verbs "$(hook_config_value "$ro_cfg" helm_read)" "$(hook_config_value "$ro_cfg" helm_write)"; return ;;
    docker) ro_verbs "$(hook_config_value "$ro_cfg" docker_read)" "$(hook_config_value "$ro_cfg" docker_write)"; return ;;
    terraform) ro_verbs "$(hook_config_value "$ro_cfg" terraform_read)" "$(hook_config_value "$ro_cfg" terraform_write)"; return ;;
    git)
      shell_git_alias "$1 $ro_args" && return 1
      case "$ro_args" in *' -c '*|*' --open-files-in-pager'*|*' -O'*|*' --ext-diff'*|*' --exec'*) return 1 ;; esac
      ro_sub=$(printf '%s' "$*" | sed -nE 's/^[^ ]*git(( +-C *[^ ]+)|( +--?[A-Za-z][^ ]*))* +([a-z-]+).*/\4/p')
      printf '%s\n' "$ro_sub" | grep -Eqx "$(hook_config_value "$ro_cfg" git_read)" && return 0
      if [ "$ro_sub" = branch ]; then
        case "$ro_args" in *' -'[!-]*[dDfFmMcCu]*|*' --delete'*|*' --force'*|*' --move'*|*' --copy'*|*' --set-upstream-to'*|*' --edit-description'*|*' --unset-upstream'*) return 1 ;; esac
        case "$ro_args" in *' --list '*|*' -l '*|*' --show-current '*|*' -a '*|*' -r '*) return 0 ;; esac
      fi
      if [ "$ro_sub" = push ]; then
        [ "$sdlc_hit" = yes ] && return 1
        ro_remote=
        set -f
        for ro_word in $(printf '%s' "${ro_args#* push }" | tr 'A-Z' 'a-z'); do
          case "$ro_word" in
            --repo=*)
              printf '%s' "${ro_word#--repo=}" | grep -Eq '(^|[^a-z0-9])(prod|production)[0-9]*([^a-z0-9]|$)' && { set +f; return 1; }
              continue
              ;;
            -*) continue ;;
          esac
          if [ -z "$ro_remote" ]; then
            ro_remote=$ro_word
            printf '%s' "$ro_word" | grep -Eq '(^|[^a-z0-9])(prod|production)[0-9]*([^a-z0-9]|$)' && { set +f; return 1; }
            continue
          fi
          printf '%s' "${ro_word##*:}" | grep -Eq '(^|/)(prod|production)[0-9]*([^a-z0-9]|$)|-(prod|production)[0-9]*$' && { set +f; return 1; }
        done
        set +f
        return 0
      fi
      ;;
  esac
  return 1
}
writes=0
bad_form=no
seen_non_cd=no
printf '%s' "$text" | grep -Eq '(^|[ =])(-C|--cwd|--prefix|--chdir|-chdir|--directory|--root)([ =]|$)|(^|[ ])-C[^[:space:]]+' && bad_form=yes
chain=$(printf '%s' "$text" | sed -E 's/&&|\|\||;|\|/\
/g')
while IFS= read -r part; do
  part=$(printf '%s' "$part" | sed -E 's/^ +//; s/ +$//')
  [ -n "$part" ] || continue
  if printf '%s' "$part" | grep -Eq '^(cd|pushd)( |$)'; then
    [ "$seen_non_cd" = yes ] && bad_form=yes
    continue
  fi
  seen_non_cd=yes
  nodev=$(printf '%s' "$part" | sed -E 's/[0-9]*>(&[0-9]|\/dev\/null)//g')
  if printf '%s' "$nodev" | grep -Eq '[<>`]|[$][(]'; then writes=$((writes + 1)); continue; fi
  read_only "$part" || writes=$((writes + 1))
done <<EOF
$chain
EOF

ro_text=$(printf '%s' "$text" | sed -E 's/(&|[0-9]*)>(&[0-9]|[[:space:]]*\/dev\/null)//g')
case "$ro_text" in
  *[\(\)\`\$\<\>]*|*"
"*) ;;
  *)
    chain=$(printf '%s' "$ro_text" | sed -E 's/&&|\|\||;|\|/\
/g')
    case "$chain" in
      *'&'*) ;;
      *)
        all_read_only=yes
        while IFS= read -r part; do
          read_only "$part" || { all_read_only=no; break; }
        done <<EOF
$chain
EOF
        [ "$all_read_only" = yes ] && exit 0
        ;;
    esac
    ;;
esac

shell_invocations '(checkout|switch|reset|rebase|pull|merge|am|cherry-pick|revert|restore|commit|update-ref)' "$text"
moves_head=${#inv_args[@]}
shell_git_alias "$text" && moves_head=$((moves_head + 1))
shell_git_env "$text" && moves_head=$((moves_head + 1))
dir=$cwd
seg_cd='^ *(cd|pushd)( +-[A-Za-z]+)* +([^ ]+) *$'
while IFS= read -r seg; do
  [[ $seg =~ $seg_cd ]] && dir=$(shell_resolve_dir "${BASH_REMATCH[3]}" "$dir")
done <<EOF
$(shell_segments "$text")
EOF
head=$(git -C "$dir" rev-parse HEAD 2> /dev/null)
approval=$(release_approval "$dir")
retry="Stop and show this message to the release manager or the incident commander. Wait for their confirmation before you run this command again."
fix="Wait for the release manager or the incident commander. That person restarts the editor from a shell that exports RELEASE_APPROVAL=<commit being released>, or runs the action in their own terminal. One approval covers one commit."
if [ "$bad_form" = yes ] || [ "$writes" -gt 1 ]; then
  problem="The command changes another folder or runs more than one step that writes, so RELEASE_APPROVAL cannot name what ships."
  fix="Run the deploy as a command on its own, from the repo of the release, after the other steps finish in their own commands."
  retry="Make the fix yourself, then run the command again one time. The rewritten command passes the same production gate. When the same block repeats, stop and show this message to the release manager or the incident commander."
elif [ -z "$approval" ]; then
  problem="Production deploys need a release authorization, and RELEASE_APPROVAL is not set in the editor's environment."
elif [ -z "$head" ]; then
  problem="The deploy does not run in a git repo, so the hook cannot match RELEASE_APPROVAL to a commit."
  fix="Run the deploy from the repo of the release, as a command on its own."
  retry="Make the fix yourself, then run the command again one time. The rewritten command passes the same production gate. When the same block repeats, stop and show this message to the release manager or the incident commander."
elif [ -n "$(git -C "$dir" status --porcelain 2> /dev/null)" ]; then
  problem="The working tree has changes that commit $head does not hold, so the deploy can ship content the release manager did not approve."
  fix="Commit or stash the changes, then ask the release manager or the incident commander to approve the commit that ships."
elif [ "$moves_head" -gt 0 ]; then
  problem="The command moves HEAD before the deploy, so RELEASE_APPROVAL no longer names the commit that ships."
  fix="Run the deploy as a command on its own, on the commit the release manager or the incident commander approved."
  retry="Make the fix yourself, then run the command again one time. The rewritten command passes the same production gate. When the same block repeats, stop and show this message to the release manager or the incident commander."
else
  case "$approval" in
    *[!0-9a-f]*) ;;
    ???????*) case "$head" in "$approval"*) exit 0 ;; esac ;;
  esac
  problem="RELEASE_APPROVAL is $approval, which does not name the commit being released, $head."
fi
{
  echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"
  echo "Problem: $problem"
  echo "Fix: $fix"
  echo "Retry: $retry"
} >&2
exit 2
