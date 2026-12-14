#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/plan-context.sh"
read_write_begin
repo_root "$path" || exit 0
rel=$(repo_relative "$path") || exit 0
is_test_path "$rel" || exit 0
git -C "$top" cat-file -e "HEAD:$rel" 2> /dev/null || exit 0
if ! git -C "$top" symbolic-ref -q HEAD > /dev/null && { [ -d "$top/intent" ] || [ -d "$top/incidents" ]; }; then
  read_write_block "$rel is a committed test, and HEAD is detached, so the hook cannot find the accepted plan." "Switch to the branch <slug>. Fix the code, not the test."
fi
if incident_context "$dir"; then
  read_write_block "$rel is a committed test, and the branch $branch fixes the incident in incidents/$branch.md." "Fix the code, not the test. When the test itself is wrong, stop and ask the incident commander." "Do not edit this test. Fix the code yourself. When the test itself is wrong, stop and ask the incident commander."
fi
change_context "$dir" || exit 0
accepted=
trap '[ -n "${accepted:-}" ] && rm -f "$accepted"' EXIT
test_change_allowed "$rel" && exit 0
read_write_block "$rel is a committed test. The accepted intent/$branch/plan.md does not list it, or a test(...) commit holds it since the engineer accepted the plan." "Fix the code, not the test. When the test itself is wrong, stop and ask the engineer. The engineer adds the test under Files that change and accepts the plan again." "Do not edit this test. Fix the code yourself. When the test itself is wrong, stop and ask the engineer."
