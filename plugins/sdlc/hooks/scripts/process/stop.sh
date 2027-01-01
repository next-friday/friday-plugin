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

st_why=
st_reply=$(st_field last_assistant_message)

st_base=$(git -C "$st_top" rev-parse -q --verify refs/remotes/origin/HEAD 2> /dev/null || git -C "$st_top" rev-parse -q --verify refs/remotes/origin/main 2> /dev/null)
st_branch=$(git -C "$st_top" branch --show-current 2> /dev/null)
if [ -n "$st_base" ]; then
  st_early=$(printf '%s\n' "$st_reply" | grep -vi 'merg' | sed -E 's@(#|/pull/)[0-9][^.]*@@g' | grep -oE '/sdlc:(spec|plan)( +[a-z0-9][a-z0-9-]*)?' | while read -r st_cmd st_slug; do
    st_slug=${st_slug:-$st_branch}
    [ -n "$st_slug" ] && [ -f "$st_top/intent/$st_slug/intent.md" ] || continue
    if ! git -C "$st_top" cat-file -e "$st_base:intent/$st_slug/intent.md" 2> /dev/null; then
      printf '%s ' "$st_cmd $st_slug names a next command before the pull request of intent/$st_slug/intent.md merges."
    elif [ "$st_cmd" = /sdlc:plan ] && [ -f "$st_top/intent/$st_slug/spec.md" ] && ! git -C "$st_top" cat-file -e "$st_base:intent/$st_slug/spec.md" 2> /dev/null; then
      printf '%s ' "$st_cmd $st_slug names a next command before the pull request of intent/$st_slug/spec.md merges."
    fi
  done)
  [ -z "$st_early" ] || st_why="$st_why The reply $st_early The product owner accepts a file by merging its pull request, so name the merge as the next step."
fi

if ! printf '%s' "$st_reply" | grep -qE '/sdlc:(intent|spec)|[Ss]mall bug fix approved by '; then
  st_order=$(printf '%s\n' "$st_reply" | grep -oE '/sdlc:plan( +[a-z0-9][a-z0-9-]*)?' | sort -u | while read -r st_cmd st_slug; do
    [ -n "$st_slug" ] && [ -d "$st_top/intent/$st_slug" ] || st_slug=$st_branch
    case "$st_slug" in ('' | main | master | trunk) continue ;; esac
    [ ! -f "$st_top/incidents/$st_slug.md" ] || continue
    st_probe=$st_slug
    while :; do
      for st_name in spec.md plan.md; do
        { [ -f "$st_top/intent/$st_probe/$st_name" ] || git -C "$st_top" cat-file -e "HEAD:intent/$st_probe/$st_name" 2> /dev/null; } && continue 3
      done
      case "$st_probe" in (*-*) st_probe=${st_probe%-*} ;; (*) break ;; esac
    done
    printf '%s' "$st_slug"
    break
  done)
  [ -z "$st_order" ] || st_why="$st_why The reply names /sdlc:plan, and intent/$st_order/ has no spec.md. The order is intent.md, spec.md, then plan.md, even for a small change. A person decides whether the change is a small bug fix, not you. Name /sdlc:intent, or /sdlc:spec after the intent merges, as the next command."
fi

st_dirty=
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/plan-context.sh"
if [ -n "$st_branch" ] && change_context "$st_top" && accepted_plan; then
  st_dirty=$(git -C "$top" -c core.quotePath=false status --porcelain --untracked-files=all -- . ':(exclude)intent' ':(exclude)incidents' 2> /dev/null |
    while IFS= read -r st_line; do
      case "$st_line" in ('?? '*) plan_lists "${st_line#?? }" "$accepted" || continue ;; esac
      printf '%s\n' "$st_line"
    done | head -n 10)
  rm -f "$accepted"
fi
[ -z "$st_dirty" ] || st_why="$st_why The accepted plan has uncommitted files: $(printf '%s' "$st_dirty" | tr '\n' ' ')"

st_running=$(printf '%s' "$st_in" | perl -MJSON::PP -0777 -ne '
  my $d = eval { decode_json($_) };
  exit 0 unless ref($d) eq "HASH" && ref($d->{background_tasks}) eq "ARRAY";
  my $reply = $d->{last_assistant_message} // "";
  my @named = $reply =~ /`([^`\n]{5,})`/g;
  my @left;
  for my $task (@{ $d->{background_tasks} }) {
    next unless ref($task) eq "HASH" && ($task->{type} // "") =~ /^(?:shell|monitor)$/;
    my $run = $task->{command} // $task->{description} // "";
    next if $run =~ m{\bgh (?:pr checks|run watch)\b|process/(?:verify|watch-checks|watch-merge)\.sh};
    next if length($task->{id} // "") && index($reply, $task->{id}) >= 0;
    next if grep { index($run, $_) >= 0 } @named;
    push @left, "`" . substr($run, 0, 200) . "`";
  }
  binmode STDOUT, ":utf8";
  print join ", ", @left;
')
[ -z "$st_running" ] || st_why="$st_why These commands still run in the background, and the reply does not name them: $st_running. Stop each one that nobody needs now. When one has to keep running, name its command between backticks and say why it still runs."

[ -n "$st_why" ] || exit 0
{
  echo "The sdlc plugin hook blocked this stop one time."
  echo "Problem: $st_why"
  echo "Fix: Finish every step you can do in this turn. Run the command, wait for it, verify the result, and commit the planned files. Run the commands and edit the files yourself."
  echo "Retry: When a step belongs to a person, or a file stays uncommitted on purpose, name it in one line and stop."
} >&2
exit 2
