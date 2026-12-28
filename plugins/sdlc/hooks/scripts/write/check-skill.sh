#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='skill.md'
read_write_begin
[ "$lbase" = skill.md ] || exit 0
skill_name=$(basename "$(dirname "$path")")
skills_dir=$(basename "$(dirname "$(dirname "$path")")" | tr "A-Z" "a-z")
claude_dir=$(basename "$(dirname "$(dirname "$(dirname "$path")")")" | tr "A-Z" "a-z")
[ "$skills_dir" = skills ] || exit 0
[ "$claude_dir" = .claude ] || exit 0
printf '%s' "$skill_name" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$' || read_write_block "The skill folder name $skill_name is not lower-case words joined by single hyphens, so the hook cannot check the skill." "Rename the folder to lower-case words joined by single hyphens. The policy owner signs off the skill."
SKILL_NAME=$skill_name
export SKILL_NAME
read_write_load
fixed_file=$(mktemp)
awk -f "$hook_dir/repair/rebuild-skill.awk" "$text_file" > "$fixed_file" || read_write_rebuild_failed
description=$(awk 'f && /^[[:space:]]+[^[:space:]]/ { sub(/^[[:space:]]+/, ""); printf "%s ", $0; next } f { exit } /^description:/ { v = $0; sub(/^description:[[:space:]]*/, "", v); if (v !~ /^[>|][-+0-9]*$/) printf "%s ", v; f = 1; next }' "$fixed_file" | sed 's/[[:space:]]*$//')
case "$description" in
  "Apply this policy. Use whenever the task matches this skill.")
    read_write_block "The skill has no description, so Claude cannot tell when to load it." "Write \`description:\` in the frontmatter. Say what the skill does, then \`Use when <the task that triggers it>.\` Take the trigger from the source of the policy_owner in \`roles:\` of \`sdlc.yml\`." ;;
esac
printf '%s' "$description" | grep -iq 'when' || read_write_block "The description does not say when the skill triggers: $description" "Add \`Use when <the task that triggers it>.\` to the description. Take the trigger from the source of the policy_owner in \`roles:\` of \`sdlc.yml\`."
body=$(awk 'f >= 2 && !/^# / && NF { print; exit } /^---$/ { f++ }' "$fixed_file")
[ -n "$body" ] || read_write_block "The skill has no body, so it does not say what to do." "Write the steps from the source of the policy_owner in \`roles:\` of \`sdlc.yml\` under the title."
read_write_emit "$fixed_file"
