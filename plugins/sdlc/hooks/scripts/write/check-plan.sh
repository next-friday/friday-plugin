#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/plan-context.sh"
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
if [ -f "$plan_dir/spec.md" ] || [ "$has_committed_spec" = yes ]; then
  read_write_require_accepted "$plan_dir/spec.md" /sdlc:spec 'the product owner'
elif [ -f "$plan_dir/intent.md" ]; then
  read_write_require_accepted "$plan_dir/intent.md" /sdlc:intent 'the product owner'
else
  stream_slug=$(basename "$plan_dir")
  intent_root=$(dirname "$plan_dir")
  parent_probe=$stream_slug
  while case "$parent_probe" in *-*) true ;; *) false ;; esac; do
    parent_probe=${parent_probe%-*}
    if [ -f "$intent_root/$parent_probe/spec.md" ]; then
      read_write_require_accepted "$intent_root/$parent_probe/spec.md" /sdlc:spec 'the product owner'
      break
    elif [ -f "$intent_root/$parent_probe/intent.md" ]; then
      read_write_require_accepted "$intent_root/$parent_probe/intent.md" /sdlc:intent 'the product owner'
      break
    fi
  done
fi
plan_slug=$(basename "$plan_dir")
plan_root=$(dirname "$plan_dir")
plan_kept() {
  git -C "$plan_root" cat-file -e "HEAD:./$1" 2> /dev/null
}
read_write_load
if git -C "$plan_root" rev-parse --git-dir > /dev/null 2>&1; then
  source_probe=$plan_slug
  plan_source=no
  while :; do
    { [ -f "$plan_root/$source_probe/spec.md" ] || plan_kept "$source_probe/spec.md"; } && plan_source=yes
    [ "$source_probe" = "$plan_slug" ] || { [ ! -f "$plan_root/$source_probe/plan.md" ] && ! plan_kept "$source_probe/plan.md"; } || plan_source=yes
    case "$source_probe" in *-*) source_probe=${source_probe%-*} ;; *) break ;; esac
  done
  if [ ! -f "$plan_dir/spec.md" ] && ! plan_kept "$plan_slug/spec.md" && { small_fix_plan < "$text_file" || git -C "$plan_root" show "HEAD:./$plan_slug/plan.md" 2> /dev/null | small_fix_plan; }; then
    plan_risk=$(small_fix_risk "$text_file")
    [ -z "$plan_risk" ] || read_write_block "A small bug fix cannot change a path that needs an accepted spec.md: $plan_risk." "$SMALL_FIX_STEP" "$SMALL_FIX_STOP"
  elif [ "$plan_source" = no ] && ! plan_kept "$plan_slug/plan.md"; then
    { [ -f "$plan_dir/intent.md" ] || plan_kept "$plan_slug/intent.md"; } || read_write_block "intent/$plan_slug/ has no intent.md and no spec.md. The order is intent.md, spec.md, then plan.md." "Run /sdlc:intent first, then /sdlc:spec. The product owner merges the pull request of each file. Then run /sdlc:plan." "Stop now. Tell the person which command comes first. Do not skip a file because the change is small. A person decides whether the change is a small bug fix, not you."
    read_write_block "intent/$plan_slug/ has no spec.md. The order is intent.md, spec.md, then plan.md." "Run /sdlc:spec first. The product owner merges the pull request of spec.md. Then run /sdlc:plan." "Stop now. Tell the person which command comes first. Do not skip a file because the change is small. A person decides whether the change is a small bug fix, not you."
  fi
fi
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
read_write_emit "$fixed_file"
