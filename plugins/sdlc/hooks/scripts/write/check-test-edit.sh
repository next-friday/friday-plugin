#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/plan-context.sh"
read_write_begin
repo_root "$path" || exit 0
rel=$(repo_relative "$path") || exit 0
is_test_path "$rel" || exit 0
git -C "$top" cat-file -e "HEAD:$rel" 2> /dev/null || exit 0
if incident_context "$dir"; then
  read_write_ask "$rel is a committed test, and the branch $branch fixes the incident in incidents/$branch.md." "Allow it only when the test itself is wrong and the incident commander agrees. Otherwise deny it. The agent then fixes the code, not the test."
fi
change_context "$dir" || exit 0
test_change_allowed "$rel" && exit 0
after=$(mktemp)
trap 'rm -f "$after"' EXIT
if [ -n "$content_key" ]; then
  printf '%s' "$input" | jq -r --arg k "$content_key" '.tool_input[$k]' > "$after"
else
  read_write_apply_edits "$after"
fi && new_tests_only "$rel" "$after" && exit 0
read_write_ask "$rel is the failing test that a test(...) commit added for this fix." "Allow it only when the test itself is wrong. Otherwise deny it. The agent then fixes the code, not the test. $NEW_TEST_PASSES"
