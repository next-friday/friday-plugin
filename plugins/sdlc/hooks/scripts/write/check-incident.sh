#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_EXT='.md'
read_write_begin
lpath=$(printf '%s' "$path" | tr 'A-Z' 'a-z')
case "$lpath" in
  */incidents/*.md) ;;
  *) exit 0 ;;
esac
if repo_root "$path"; then ci_rel=${path#"$top"/}; else ci_rel=incidents/${path##*/}; fi
case "$(printf '%s' "$ci_rel" | tr 'A-Z' 'a-z')" in
  incidents/*/*) exit 0 ;;
  incidents/*.md) ;;
  *) exit 0 ;;
esac
read_write_load
id_line=$(head -n 1 "$text_file" | tr -d '\r')
printf '%s' "$id_line" | grep -Eq '^# Lessons: #?[A-Za-z0-9_.-]*[0-9][A-Za-z0-9_.-]*([[:space:]]+.*|\.)?$' || read_write_block "The incident file has no incident ID in its first line, so the hook cannot tie these lessons to an incident." "Write the first line as \`# Lessons: <record ID>\`. The incident commander writes the real ID from the incident record." "Stop now. Show this message to the incident commander."
read_write_finish rebuild-incident.awk
