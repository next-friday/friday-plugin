#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='spec.md'
read_write_begin
[ "$lbase" = spec.md ] || exit 0
[ "$lhome" = intent ] || exit 0
placeholders_load
read_write_require_slug_branch
read_write_require_accepted "$(dirname "$path")/intent.md" /sdlc:intent 'the product owner'
read_write_load
read_write_require_status 'From:' 'ready for product owner review|accepted|closed' 'From: intent.md (<author>). Status: ready for product owner review.'
fixed_file=$(mktemp)
awk -f "$hook_dir/lib/collect-sections.awk" -f "$hook_dir/repair/rebuild-spec.awk" "$text_file" > "$fixed_file" || read_write_rebuild_failed
ph_body=${placeholder_exact#^}
ph_body=${ph_body%$}
awk -v ph="$ph_body" -v pre="$placeholder_prefix" '
/^Skills applied:/ { s = $0 }
END {
  if (s ~ /<[^>]+>/) exit 1
  if (s ~ /^Skills applied:[[:space:]]*\.?$/) exit 1
  val = tolower(s)
  sub(/^skills applied:[[:space:]]*/, "", val)
  sub(/\.?[[:space:]]*$/, "", val)
  if (val ~ ("^[[(]?(" ph ")[])]?$")) exit 1
  if (pre != "" && val ~ ("^[[(]?(" pre ")")) exit 1
}
' "$fixed_file" || read_write_block "The line \`Skills applied:\` is empty or holds a placeholder." "Write \`Skills applied: none.\` when no project skill applies. Otherwise write \`Skills applied: <skill name> (<commit>).\` for each skill."
sections_src="$hook_dir/repair/rebuild-spec.awk"
names=$(template_sections required "$sections_src")
all_names=$(template_sections all "$sections_src")
missing=$(awk -v mode=missing -v names="$names" -v ph_prefix="$placeholder_prefix" -v ph_exact="$placeholder_exact" -f "$hook_dir/lib/sections.awk" "$fixed_file")
if [ -n "$missing" ]; then
  extra=$(awk -v mode=extra -v names="$all_names" -v ph_prefix="$placeholder_prefix" -v ph_exact="$placeholder_exact" -f "$hook_dir/lib/sections.awk" "$text_file")
  read_write_block_sections "$missing" "$extra" "$(printf '%s' "$all_names" | sed 's/|/, /g')" 'the product owner'
fi
read_write_emit "$fixed_file"
