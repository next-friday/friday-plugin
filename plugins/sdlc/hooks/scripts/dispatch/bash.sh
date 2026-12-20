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
    echo "Retry: Stop and show this message to the engineer."
  } >&2
  exit 2
}

shell_accept_write "$cmd" && db_block "The command writes an acceptance line, such as Accepted by or Status: accepted by. A person writes that line, not an agent." "Remove the line. Ask the person to write it and commit it outside this command."
shell_self_auth "$SDLC_BASH_SCAN" && db_block "The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code." "Stop now and ask the person to run the accept or grant command in their own terminal."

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
  [ -n "$db_ask" ] || db_ask=$db_out
}

db_run bash/block-production.sh
db_run bash/block-main-push.sh
db_run bash/check-plan-sync.sh

db_rb=$(printf '%s:%s' "$cmd" "$cwd" | tr -d "'\"\\\\" | tr 'A-Z' 'a-z')
case "$db_rb" in
  *runbook*) db_run bash/check-runbook.sh ;;
esac

[ -z "$db_ask" ] || printf '%s\n' "$db_ask"
exit 0
