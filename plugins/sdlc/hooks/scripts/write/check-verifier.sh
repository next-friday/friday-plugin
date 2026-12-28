#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='verifier.md'
read_write_begin
[ "$lbase" = verifier.md ] || exit 0
agents_path=$(dirname "$path")
[ "$(basename "$agents_path" | tr 'A-Z' 'a-z')" = agents ] || exit 0
grand_path=$(dirname "$agents_path")
grand_name=$(basename "$grand_path" | tr 'A-Z' 'a-z')
if [ "$grand_name" != .claude ]; then
  [ -f "$grand_path/plugin.json" ] || [ -f "$grand_path/.claude-plugin/plugin.json" ] || exit 0
fi
read_write_finish rebuild-verifier.awk plain
