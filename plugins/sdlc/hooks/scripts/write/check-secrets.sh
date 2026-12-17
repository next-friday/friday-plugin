#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/secrets.sh"
body=$(mktemp)
result=$(mktemp)
added_diff=$(mktemp)
trap 'rm -f "$body" "$result" "$added_diff"' EXIT
read_write_raw_check() {
  printf '%s' "$input" | sed -e 's/\\"/"/g' -e "s/\\\\'/'/g" -e 's/\\n/\
/g' > "$body"
  secrets_scan "$body" || return 0
  read_write_block "The raw write input holds a credential: $found." "Remove the value. Read it from an environment variable or a secret store instead. When the problem says that perl did not run, stop and ask the person to install perl." "Make the fix, then write the file again one time. Never paste the value in the chat."
}
read_write_begin
printf '%s' "$input" | jq -r '[.tool_input.content, .tool_input.new_string, .tool_input.new_source, (.tool_input.edits[]?.new_string)] | map(select(type == "string")) | join("\n")' > "$body"
if [ -z "$content_key" ] && [ -f "$path" ]; then
  read_write_apply_edits "$result"
  case $? in
    0|3) ;;
    *) read_write_block "The hook could not apply this edit to scan the file it leaves." "Write the whole file with the Write tool instead." ;;
  esac
  diff -U0 "$path" "$result" 2> /dev/null | awk '/^@@/ { h = 1; next } h && /^\+/ { print substr($0, 2) }' > "$added_diff"
  if [ -s "$added_diff" ] && secrets_scan "$added_diff"; then
    read_write_block "The file this edit leaves holds a new credential: $found." "Remove the value. Read it from an environment variable or a secret store instead, for example \`process.env.DB_PASSWORD\`." "Make the fix, then write the file again one time. Never paste the value in the chat."
  fi
  secrets_scan "$path"
  before=$found_count
  if secrets_scan "$result" && [ "$found_count" -gt "$before" ]; then
    read_write_block "The file this edit leaves holds a new credential: $found." "Remove the value. Read it from an environment variable or a secret store instead, for example \`process.env.DB_PASSWORD\`." "Make the fix, then write the file again one time. Never paste the value in the chat."
  fi
fi
[ -s "$body" ] || exit 0
secrets_scan "$body" || exit 0
read_write_block "The content holds a credential: $found." "Remove the value. Read it from an environment variable or a secret store instead, for example \`process.env.DB_PASSWORD\`." "Make the fix, then write the file again one time. Never paste the value in the chat."
