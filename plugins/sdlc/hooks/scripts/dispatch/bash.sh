#!/bin/bash
unset SDLC_BASH_DISPATCH SDLC_BASH_SCAN_SET SDLC_BASH_SEGMENTS_SET SDLC_BASH_CMD SDLC_BASH_CWD SDLC_BASH_SCAN SDLC_BASH_SEGMENTS
db_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
command -v perl > /dev/null 2>&1 && perl -e 'exit("a" =~ s/a/b/r eq "b" ? 0 : 1)' > /dev/null 2>&1 || exit 0
. "$db_dir/lib/shell-command.sh"

input=$(cat)

shell_command_read "$input"
[ -n "$cmd" ] || exit 0
shell_prime_cache

db_block() {
  {
    echo "The sdlc plugin hook blocked this command: $(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')"
    echo "Problem: $1"
    echo "Fix: $2"
    echo "Retry: Do the Fix yourself. When the person wants to skip later questions, that person runs the grant command."
  } >&2
  exit 2
}

shell_self_auth "$SDLC_BASH_SCAN" && db_block "The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code." "$(shell_self_auth_fix)"

db_low=$(printf '%s\n%s\n%s' "$SDLC_BASH_SCAN" "$cmd" "$cwd" | tr -d "'\"\\\\" | tr 'A-Z' 'a-z')
if ! printf '%s' "$db_low" | grep -Eq '(^|[^a-z0-9_])(git|gh)([^a-z0-9_]|$)|prod|runbook|deploy|release'; then
  db_declared=no
  while IFS= read -r db_d; do
    [ -n "$db_d" ] || continue
    db_top=$(git -C "$db_d" rev-parse --show-toplevel 2> /dev/null) || continue
    [ -f "$db_top/sdlc.yml" ] && { db_declared=yes; break; }
  done << EOF
$(shell_dirs "$SDLC_BASH_SCAN" "$cwd")
EOF
  [ "$db_declared" = yes ] || exit 0
fi

if [ "${SDLC_HOOK_SCOPE:-repo}" = repo ]; then
  db_guarded=no
  while IFS= read -r db_d; do
    [ -n "$db_d" ] || continue
    if shell_is_sdlc_repo_dir "$db_d"; then
      db_guarded=yes
      break
    fi
  done << EOF
$(shell_dirs "$SDLC_BASH_SCAN" "$cwd")
EOF
  [ "$db_guarded" = yes ] || exit 0
fi

export SDLC_BASH_DISPATCH=1
export SDLC_BASH_CMD
export SDLC_BASH_CWD
export SDLC_BASH_SCAN
export SDLC_BASH_SCAN_SET=1
export SDLC_BASH_SEGMENTS
export SDLC_BASH_SEGMENTS_SET=1

db_ask=
db_run() {
  db_out=$(bash "$db_dir/$1" < /dev/null)
  db_rc=$?
  [ "$db_rc" -eq 0 ] || exit "$db_rc"
  db_ask="$db_ask$db_out"
}

db_run bash/block-production.sh
db_run bash/block-main-push.sh
db_run bash/check-plan-sync.sh

db_rb=$(printf '%s:%s' "$cmd" "$cwd" | tr -d "'\"\\\\" | tr 'A-Z' 'a-z')
case "$db_rb" in
  *runbook*) db_run bash/check-runbook.sh ;;
esac

[ -z "$db_ask" ] || printf '%s' "$db_ask" | jq -sc '(map(.hookSpecificOutput.permissionDecisionReason) | join("\n\n")) as $all | .[0] | .hookSpecificOutput.permissionDecisionReason = $all'
exit 0
