#!/bin/sh
set -eu

emit_ask() {
  if command -v jq > /dev/null 2>&1; then
    jq -n --arg reason "$1" '{
      hookSpecificOutput: {
        hookEventName: "PreToolUse",
        permissionDecision: "ask",
        permissionDecisionReason: $reason
      }
    }'
  else
    esc=$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"%s"}}\n' "$esc"
  fi
  exit 0
}

input=$(cat)
[ -n "$input" ] || emit_ask "The hook received empty input. Confirm this command before you continue."
command -v jq > /dev/null 2>&1 || emit_ask "jq is not installed, so this hook cannot inspect the command. Confirm this command before you continue."

printf '%s' "$input" | jq -e . > /dev/null 2>&1 || emit_ask "The hook received invalid JSON. Confirm this command before you continue."
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
[ -n "$cmd" ] || exit 0

norm=$(printf '%s' "$cmd" | sed -e ':a' -e '/\\$/{N;s/\\\n//;ba' -e '}' | tr -d "'\"\\\\")
printf '%s' "$norm" | grep -Eqi '(^|[[:space:];&|(])([^[:space:]]*/)?(terraform([[:space:]]+-[^[:space:]]+([[:space:]]+[^[:space:]]+)?)*[[:space:]]+(apply|destroy|import|state[[:space:]]+rm)|kubectl([[:space:]]+-[^[:space:]]+([[:space:]]+[^[:space:]]+)?)*[[:space:]]+(apply|delete|patch|replace|rollout|scale|drain|cordon|taint|edit)|helm([[:space:]]+-[^[:space:]]+([[:space:]]+[^[:space:]]+)?)*[[:space:]]+(upgrade|install|uninstall|rollback)|prisma[[:space:]]+migrate[[:space:]]+(deploy|reset)|aws([[:space:]]+--?[a-z-]+(=[^[:space:]]+|[[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+[a-z0-9-]+[[:space:]]+(delete-|terminate-|update-|put-|remove-|destroy-|modify-|stop-|reboot-)[a-z-]*|aws([[:space:]]+--?[a-z-]+(=[^[:space:]]+|[[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+s3[[:space:]]+(rm|rb|mv|sync))([^A-Za-z0-9_-]|$)' || exit 0

emit_ask "This command modifies or deletes live infrastructure or schema. Confirm with the designated approver before you continue."
