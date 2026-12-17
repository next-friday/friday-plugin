#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='agent-evals.yml'
read_write_begin
[ "$lbase" = agent-evals.yml ] || exit 0
workflows=$(basename "$(dirname "$path")" | tr "A-Z" "a-z")
github=$(basename "$(dirname "$(dirname "$path")")" | tr "A-Z" "a-z")
[ "$workflows" = workflows ] || exit 0
[ "$github" = .github ] || exit 0
read_write_load
fixed_file=$(mktemp)
reference="$(dirname "$hook_dir")/templates/agent-evals.md"
has_markers() {
  live=$(tr -d '\r' < "$1" | sed -E 's/(^|[[:space:]])#.*$//' | grep -v '^[[:space:]]*$' || true)
  printf '%s\n' "$live" | grep -Fq 'evals/*.json' &&
    printf '%s\n' "$live" | grep -Eq 'claude[[:space:]]+-p' &&
    printf '%s\n' "$live" | grep -Fq '.prompt' &&
    printf '%s\n' "$live" | grep -Eq 'CLAUDE\.md|AGENTS\.md' &&
    printf '%s\n' "$live" | grep -Fq '.claude/**' &&
    printf '%s\n' "$live" | grep -Eq '(^|[{,[:space:]])schedule[[:space:]]*:'
}
if has_markers "$text_file" || { [ -f "$path" ] && ! has_markers "$path"; }; then
  cp "$text_file" "$fixed_file"
else
  sed -n '/^```yaml$/,/^```$/p' "$reference" | sed '1d;$d' > "$fixed_file"
fi
read_write_emit "$fixed_file"
