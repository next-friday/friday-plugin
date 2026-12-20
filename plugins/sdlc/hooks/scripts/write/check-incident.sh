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
printf '%s' "$id_line" | grep -Eq '^# Lessons: [^<[:space:]]' || read_write_block "The incident file has no name in its first line." "Write the first line as \`# Lessons: <record ID or incident name>\`." "Stop now. Show this message to the incident commander."
read_write_finish rebuild-incident.awk
