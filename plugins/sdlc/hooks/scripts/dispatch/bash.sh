#!/bin/bash
unset SDLC_BASH_DISPATCH SDLC_BASH_SCAN_SET SDLC_BASH_SEGMENTS_SET SDLC_BASH_CMD SDLC_BASH_CWD SDLC_BASH_SCAN SDLC_BASH_SEGMENTS
db_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
if [ "${SDLC_HOOK_ENGINE:-}" = ts ]; then
  if command -v node > /dev/null 2>&1; then
    node "$db_dir/dispatch/run.ts" bash
    db_rc=$?
    [ "$db_rc" -eq 0 ] && exit 0
    [ "$db_rc" -eq 2 ] && exit 2
    echo "SDLC_HOOK_ENGINE=ts failed (exit $db_rc). Ensure node >= 22.18 is on PATH." >&2
    exit 2
  fi
  echo "SDLC_HOOK_ENGINE=ts requires node (>= 22.18) on PATH." >&2
  exit 2
fi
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
    echo "Retry: Stop and show this message to the engineer."
  } >&2
  exit 2
}

shell_guard_write "$SDLC_BASH_SCAN" && db_block "The command writes a file the plugin guards, such as .claude/settings.json or .git/*." "Ask the engineer to change that file. Read it with a read command instead."
shell_accept_write "$SDLC_BASH_SCAN" && db_block "The command writes an acceptance line, such as Accepted by or Status: accepted by. A person writes that line, not an agent." "Remove the line. Ask the person to write it and commit it outside this command."
shell_self_auth "$SDLC_BASH_SCAN" && db_block "The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code." "Stop now and ask the person to run the accept or grant command in their own terminal."

if [ "${SDLC_HOOK_SCOPE:-all}" = repo ]; then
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

bash "$db_dir/bash/block-production.sh" < /dev/null || exit $?
bash "$db_dir/bash/block-main-push.sh" < /dev/null || exit $?
bash "$db_dir/bash/check-plan-sync.sh" < /dev/null || exit $?

db_rb=$(printf '%s:%s' "$cmd" "$cwd" | tr -d "'\"\\\\" | tr 'A-Z' 'a-z')
case "$db_rb" in
  *runbook*) bash "$db_dir/bash/check-runbook.sh" < /dev/null || exit $? ;;
esac

exit 0
