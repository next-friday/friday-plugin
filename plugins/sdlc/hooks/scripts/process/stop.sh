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

st_later='จะ ?(ทำต่อ|commit|รัน|รายงาน|แก้ต่อ|ตรวจต่อ|ทดสอบต่อ)|กำลังรัน|ผ่านแล้ว(ผม)?จะ|I.{0,3}ll (now |then )?(commit|run|report|continue|check|verify)|I will (now |then )?(commit|run|report|continue|check|verify)|still running'
st_handoff='please (run|edit|add|create|update|execute)|you (can|need to|should|must|will need to|have to) (now )?(run|edit|add|create|update|execute)|run the following|คุณ(ต้อง|ช่วย)?(รัน|แก้|สร้างไฟล์|เพิ่มไฟล์)|กรุณา(รัน|แก้)|ช่วยรัน'
st_why=
st_reply=$(st_field last_assistant_message)
! printf '%s\n' "$st_reply" | grep -qiE "$st_later" || st_why="The reply leaves work for later."
! printf '%s\n' "$st_reply" | grep -vE '/sdlc:|friday-plugin accept' | grep -qiE "$st_handoff" || st_why="$st_why The reply gives the person a step to do."

st_dirty=
st_branch=$(git -C "$st_top" symbolic-ref -q --short HEAD 2> /dev/null)
if [ -n "$st_branch" ] && [ -n "$(git -C "$st_top" log -1 --format=%H -G '^Accepted by:' -- "intent/$st_branch/plan.md" 2> /dev/null)" ]; then
  st_dirty=$(git -C "$st_top" status --porcelain -- . ':(exclude)intent' ':(exclude)incidents' 2> /dev/null | head -n 10)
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
