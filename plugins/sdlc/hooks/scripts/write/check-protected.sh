#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/plan-context.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/protected.sh"
read_write_begin
lpath=$(printf '%s' "$path" | tr 'A-Z' 'a-z')
case "/$lpath" in
  */.git|*/.git/*) read_write_block "$path is inside the git folder, and an agent does not edit git's config or hooks." "Change git settings with git commands so the hooks can check them. Ask the engineer for any other change." "Stop now. Show this message to the engineer." ;;
  */.githooks|*/.githooks/*) read_write_block "$path holds repository git hooks, and a change there can weaken or switch off hook gates." "Ask the engineer to change repository git hooks." "Stop now. Show this message to the engineer." ;;
  */.husky|*/.husky/*) read_write_block "$path holds husky git hooks, and a change there can weaken or switch off hook gates." "Ask the engineer to change husky hooks." "Stop now. Show this message to the engineer." ;;
  */hooks/hooks.json) read_write_block "$path registers plugin hooks, and a change there can weaken or switch off hook gates." "Ask the engineer to change hook registrations." "Stop now. Show this message to the engineer." ;;
  */.claude/settings.json|*/.claude/settings.local.json) read_write_block "$path holds the hook settings, and a change there can switch these hooks off." "Ask the engineer to change the hook settings." "Stop now. Show this message to the engineer." ;;
  */.claude/hooks|*/.claude/hooks/*) read_write_block "$path holds repository hook scripts, and a change there can weaken or switch off hook gates." "Ask the engineer to change repository hooks." "Stop now. Show this message to the engineer." ;;
esac
dir=$(existing_dir "$path") || exit 0
top=$(git -C "$dir" rev-parse --show-toplevel 2> /dev/null) || exit 0
top=$(cd "$top" && pwd -P) || exit 0
rel=$(repo_relative "$path") || rel=${path#"$top"/}
protected_match "$top" "$rel" || exit 0
case "$protected_kind" in
  list) read_write_block ".claude/protected-paths is the list of protected paths." "Ask the code owner to edit this file. The agent does not edit it." "Stop now. Show this message to the engineer." ;;
  ticket)
    if [ "$protected_ticket_state" = format ]; then
      read_write_block "$rel matches the line \`$protected_glob ticket\` in .claude/protected-paths. An edit to this path needs a change ticket, and CHANGE_TICKET does not match the pattern \`$protected_ticket_re\`." "The engineer runs \`npx github:next-friday/friday-plugin grant ticket <id>\` in their own terminal with the ticket from the change manager in \`roles:\` of \`sdlc.yml\`." "Stop now. Do not edit this path until the engineer confirms the ticket."
    fi
    read_write_block "$rel matches the line \`$protected_glob ticket\` in .claude/protected-paths. An edit to this path needs a change ticket, and CHANGE_TICKET is not set." "The engineer runs \`npx github:next-friday/friday-plugin grant ticket <id>\` in their own terminal with the ticket from the change manager in \`roles:\` of \`sdlc.yml\`." "Stop now. Do not edit this path until the engineer confirms the ticket."
    ;;
  *) read_write_block "$rel matches the line \`$protected_glob\` in .claude/protected-paths." "Change the source it is generated from, or ask the code owner. Leave this path unchanged." "Stop now. Show this message to the engineer." ;;
esac
