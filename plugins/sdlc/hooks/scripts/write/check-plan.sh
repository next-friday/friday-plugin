#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='plan.md'
read_write_begin
[ "$lbase" = plan.md ] || exit 0
[ "$lhome" = intent ] || exit 0
placeholders_load
read_write_require_slug_branch
plan_dir=$(dirname "$path")
has_committed_spec=no
if cp_top=$(git -C "$plan_dir" rev-parse --show-toplevel 2> /dev/null); then
  cp_top=$(cd "$cp_top" 2> /dev/null && pwd -P) || cp_top=
  cp_pd=$(cd "$plan_dir" 2> /dev/null && pwd -P) || cp_pd=
  if [ -n "$cp_top" ] && [ -n "$cp_pd" ]; then
    case "$cp_pd/" in
      "$cp_top/"*)
        cp_srel="${cp_pd#"$cp_top"/}/spec.md"
        git -C "$cp_top" cat-file -e "HEAD:$cp_srel" 2> /dev/null && has_committed_spec=yes
        ;;
    esac
  fi
fi
if [ -n "${RW_FORMAT_ONLY:-}" ]; then
  :
elif [ -f "$plan_dir/spec.md" ] || [ "$has_committed_spec" = yes ]; then
  read_write_require_accepted "$plan_dir/spec.md" /sdlc:spec 'the product owner'
elif [ -f "$plan_dir/intent.md" ]; then
  read_write_require_accepted "$plan_dir/intent.md" /sdlc:intent 'the product owner'
else
  stream_slug=$(basename "$plan_dir")
  intent_root=$(dirname "$plan_dir")
  parent_found=no
  parent_probe=$stream_slug
  while case "$parent_probe" in *-*) true ;; *) false ;; esac; do
    parent_probe=${parent_probe%-*}
    if [ -f "$intent_root/$parent_probe/spec.md" ]; then
      read_write_require_accepted "$intent_root/$parent_probe/spec.md" /sdlc:spec 'the product owner'
      parent_found=yes
      break
    elif [ -f "$intent_root/$parent_probe/intent.md" ]; then
      read_write_require_accepted "$intent_root/$parent_probe/intent.md" /sdlc:intent 'the product owner'
      parent_found=yes
      break
    fi
  done
  [ "$parent_found" = yes ] || read_write_block "No accepted intent.md or spec.md exists next to plan.md, so the hook cannot check the source of this change." "Run /sdlc:intent or /sdlc:spec first. The product owner accepts that file before this command writes plan.md."
fi
read_write_load
fixed_file=$(mktemp)
awk -f "$hook_dir/lib/collect-sections.awk" -f "$hook_dir/repair/rebuild-plan.awk" "$text_file" > "$fixed_file" || read_write_rebuild_failed
sections_src="$hook_dir/repair/rebuild-plan.awk"
names=$(template_sections required "$sections_src")
all_names=$(template_sections all "$sections_src")
missing=$(awk -v mode=missing -v names="$names" -v ph_prefix="$placeholder_prefix" -v ph_exact="$placeholder_exact" -f "$hook_dir/lib/sections.awk" "$fixed_file")
if [ -n "$missing" ]; then
  extra=$(awk -v mode=extra -v names="$all_names" -v ph_prefix="$placeholder_prefix" -v ph_exact="$placeholder_exact" -f "$hook_dir/lib/sections.awk" "$text_file")
  read_write_block_sections "$missing" "$extra" "$(printf '%s' "$all_names" | sed 's/|/, /g')" 'the engineer'
fi
awk '
/^##[[:space:]]+/ { on = (tolower($0) ~ /^##[[:space:]]+order of work[[:space:]]*$/); pending = 0; next }
on && /^[[:space:]]*[0-9]+[.)][[:space:]]+[^[:space:]]/ { steps = 1; pending = 0; next }
on && /^[[:space:]]*[0-9]+[.)][[:space:]]*$/ { pending = 1; next }
on && pending && /[^[:space:]]/ { steps = 1; pending = 0 }
END { exit steps ? 0 : 1 }
' "$fixed_file" || read_write_block "Order of work has no numbered step." "Under Order of work, write the steps as a numbered list, \`1.\` then \`2.\`. Each step names one change, the files it touches, and the requirement it cites."
awk -v ph_prefix="$placeholder_prefix" -v ph_exact="$placeholder_exact" '
/^##[[:space:]]+/ { on = (tolower($0) ~ /^##[[:space:]]+proof[[:space:]]*$/); next }
function answer(line, key,    v) {
  v = line
  sub(".*" key ":[[:space:]]*", "", v)
  sub(/[[:space:]]+$/, "", v)
  v = tolower(v)
  gsub(/[*_`]/, "", v)
  gsub(/^[[(]+|[])]+$/, "", v)
  sub(/[.:]+$/, "", v)
  return v != "" && v !~ /^<[^>]*>$/ && v !~ ph_prefix && v !~ ph_exact
}
{ low = tolower($0); gsub(/[*_`]/, "", low) }
on && low ~ /command:/ && answer(low, "command") { cmd = 1 }
on && low ~ /pass shows:/ && answer(low, "pass shows") { pass = 1 }
END { exit (cmd && pass) ? 0 : 1 }
' "$fixed_file" || read_write_block "Proof has no \`Command:\` line or no \`Pass shows:\` line." "Under Proof, write \`- Command: <one command>\` and \`- Pass shows: <a result the agent can check without asking>\`. Take both from the chat. When the chat has none, ask the engineer that one question."
read_write_emit "$fixed_file"
