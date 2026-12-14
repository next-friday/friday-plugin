#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='claude.md|agents.md'
read_write_begin
case "$lbase" in
  claude.md|agents.md) ;;
  *) exit 0 ;;
esac
repo_root "$path" || exit 0
[ "$top" = "$dir" ] || exit 0
[ ! -f "$path" ] || { grep -q '^## Commands' "$path" && grep -q '^## Things Claude gets wrong' "$path"; } || exit 0
read_write_finish rebuild-project-guide.awk
