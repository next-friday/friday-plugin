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
plan_source() {
  source_probe=$plan_slug
  while :; do
    for source_name in "$@"; do
      { [ -f "$plan_root/$source_probe/$source_name" ] || git -C "$plan_root" cat-file -e "HEAD:./$source_probe/$source_name" 2> /dev/null; } && return 0
    done
    case "$source_probe" in *-*) source_probe=${source_probe%-*} ;; *) return 1 ;; esac
  done
}
if ! plan_source spec.md plan.md; then
  if plan_source intent.md; then
    read_write_ask "intent/$plan_slug/ has no spec.md, so this plan skips the spec." "Allow it only for a fix that restores agreed behavior and leaves no design or policy decision open. When the layout, fields, wording, API, or data shape is not agreed yet, deny it and run /sdlc:spec."
  else
    read_write_ask "intent/$plan_slug/ has no intent.md, so this plan skips the intent and the spec." "Allow it only for a change that users do not see, such as a CI, dependency, config, or tooling change. For a feature, a change to what users see, or a bug that users see, deny it and run /sdlc:intent."
  fi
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
read_write_emit "$fixed_file"
