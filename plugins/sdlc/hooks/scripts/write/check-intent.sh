#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='intent.md'
read_write_begin
[ "$lbase" = intent.md ] || exit 0
[ "$lhome" = intent ] || exit 0
placeholders_load
read_write_require_slug_branch
read_write_load
read_write_require_status 'Author:' 'draft|accepted|closed' 'Author: <originator>. Status: draft.'
fixed_file=$(mktemp)
awk -f "$hook_dir/lib/collect-sections.awk" -f "$hook_dir/repair/rebuild-intent.awk" "$text_file" > "$fixed_file" || read_write_rebuild_failed
sections_src="$hook_dir/repair/rebuild-intent.awk"
names=$(template_sections required "$sections_src")
all_names=$(template_sections all "$sections_src")
missing=$(awk -v mode=missing -v names="$names" -v ph_prefix="$placeholder_prefix" -v ph_exact="$placeholder_exact" -f "$hook_dir/lib/sections.awk" "$fixed_file")
if [ -n "$missing" ]; then
  extra=$(awk -v mode=extra -v names="$all_names" -v ph_prefix="$placeholder_prefix" -v ph_exact="$placeholder_exact" -f "$hook_dir/lib/sections.awk" "$text_file")
  read_write_block_sections "$missing" "$extra" "$(printf '%s' "$all_names" | sed 's/|/, /g')" 'the originator'
fi
read_write_emit "$fixed_file"
