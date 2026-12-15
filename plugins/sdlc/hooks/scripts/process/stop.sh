#!/bin/sh
command -v perl > /dev/null 2>&1 || exit 0
st_in=$(cat)
st_field() {
  printf '%s' "$st_in" | perl -MJSON::PP -0777 -e '
    my $d = eval { decode_json(<STDIN>) };
    exit 0 unless ref($d) eq "HASH" && defined $d->{$ARGV[0]};
    binmode STDOUT, ":utf8";
    print $d->{$ARGV[0]};
  ' "$1"
}

case "$(st_field stop_hook_active)" in 1 | true) exit 0 ;; esac
st_cwd=$(st_field cwd)
st_top=$(git -C "${st_cwd:-$PWD}" rev-parse --show-toplevel 2> /dev/null) || exit 0
[ -f "$st_top/sdlc.yml" ] || [ -d "$st_top/intent" ] || [ -d "$st_top/incidents" ] || [ -f "$st_top/.claude/protected-paths" ] || exit 0

st_later='(^|[^A-Za-z])I[^A-Za-z ]{1,3}ll (now |then |go ahead and )?(commit|run|report|continue|check|verify|push|fix|write|finish)|(^|[^A-Za-z])I (will|am going to) (now |then )?(commit|run|report|continue|check|verify|push|fix|write|finish)|(^|[^A-Za-z])I[^A-Za-z ]{1,3}m going to (commit|run|report|continue|check|verify|push|fix|write|finish)|still running|(^|[^A-Za-z])(I|we) still need to ((commit|run|report|continue|check|verify|push|fix|write|finish))'
st_handoff='please (run|edit|add|create|update|execute)|you (can|need to|should|must|will need to|have to) (now )?(run|edit|add|create|update|execute)|run the following'
st_why=
st_reply=$(st_field last_assistant_message)
! printf '%s\n' "$st_reply" | grep -qiE "$st_later" || st_why="The reply leaves work for later."
! printf '%s\n' "$st_reply" | grep -vE '/sdlc:|friday-(plugin|sdlc) (accept|grant)|sdlc-(accept|grant)\.sh' | grep -qiE "$st_handoff" || st_why="$st_why The reply gives the person a step to do."

st_dirty=
st_branch=$(git -C "$st_top" symbolic-ref -q --short HEAD 2> /dev/null)
if [ -n "$st_branch" ] && git -C "$st_top" show "HEAD:intent/$st_branch/plan.md" 2> /dev/null | grep -Eiq '^Accepted by:[[:space:]]*[^<[:space:]]'; then
  st_dirty=$(git -C "$st_top" -c core.quotePath=false status --porcelain --untracked-files=all -- . ':(exclude)intent' ':(exclude)incidents' 2> /dev/null |
    while IFS= read -r st_line; do
      case "$st_line" in ('?? '*) perl -e 'my $p = shift; while (<STDIN>) { exit 0 if /^\s*[-*]\s+`?\Q$p\E`?(\s|$)/ } exit 1' -- "${st_line#?? }" < "$st_top/intent/$st_branch/plan.md" || continue ;; esac
      printf '%s\n' "$st_line"
    done | head -n 10)
fi
[ -z "$st_dirty" ] || st_why="$st_why The accepted plan has uncommitted files: $(printf '%s' "$st_dirty" | tr '\n' ' ')"

[ -n "$st_why" ] || exit 0
{
  echo "The sdlc plugin hook blocked this stop one time."
  echo "Problem: $st_why"
  echo "Fix: Finish every step you can do in this turn. Run the command, wait for it, verify the result, and commit the planned files. Run the commands and edit the files yourself."
  echo "Retry: When a step belongs to a person, or a file stays uncommitted on purpose, name it in one line and stop."
} >&2
exit 2
