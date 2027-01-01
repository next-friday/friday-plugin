#!/bin/bash
input=$(cat)
command -v node > /dev/null 2>&1 && printf '%s' "$input" | node "$(CDPATH= cd "$(dirname "$0")" && pwd)/spend.mjs"
command -v perl > /dev/null 2>&1 && perl -e 'exit("a" =~ s/a/b/r eq "b" ? 0 : 1)' > /dev/null 2>&1 || exit 0
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/shell-command.sh"
shell_command_read "$input"
wt_tool=$(printf '%s' "$input" | perl -MJSON::PP -0777 -ne 'my $d = eval { decode_json($_) }; print $d->{tool_name} // "" if ref($d) eq "HASH"')
wt_pr=no
case "$wt_tool" in mcp__*__create_pull_request) wt_pr=yes ;; esac
[ -n "$cmd" ] || [ "$wt_pr" = yes ] || exit 0
shell_is_sdlc_repo_dir "$cwd" || exit 0
shell_prime_cache
segments=$(printf '%s\n' "$SDLC_BASH_SEGMENTS" | tr 'A-Z' 'a-z')
seg_has() { printf '%s\n' "$segments" | grep -Eq "$1"; }

seg_has '(^|[^a-z0-9_.-])gh( +[^ ]+)* +pr( +-[^ ]+( +[^ -][^ ]*)?)* +create( |$)' && wt_pr=yes
if [ "$wt_pr" = no ]; then
  printf '%s\n' "$segments" | grep -E "(^|[^a-z0-9_.-])git($SHELL_GIT_GLOBALS)* +push( |$)" | grep -Evq '( )(--dry-run|-n|--delete|-d|--tags)( |$)' || exit 0
fi

wt_root=${CLAUDE_PLUGIN_ROOT:-$(CDPATH= cd "$hook_dir/../.." && pwd)}
wt_watch="Start the check watch in the background, fix a failed check, and answer every review thread. Never ask the person for the check status. While the watch runs, end the turn with this line: You do not need to do anything now. <what runs>. I will tell you when I need you. Write it in the language that the person writes. Name no merge or other later step."
[ "${CLAUDE_CODE_REMOTE:-}" != true ] || wt_watch="This is a cloud session, so read $wt_root/references/cloud.md first and run bash \"$wt_root/hooks/scripts/process/watch-checks.sh\" in the foreground. Fix a failed check, and answer every review thread. Never ask the person for the check status."
wt_msg="The sdlc plugin hook saw a push or a new pull request. When the branch has an open pull request, read $wt_root/references/pull-request-checks.md and follow it now. $wt_watch"
printf '%s' "$wt_msg" | perl -MJSON::PP -0777 -ne 'print JSON::PP->new->canonical->encode({hookSpecificOutput => {hookEventName => "PostToolUse", additionalContext => $_}}), "\n"'
exit 0
