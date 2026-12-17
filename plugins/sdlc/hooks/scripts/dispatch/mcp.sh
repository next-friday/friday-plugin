#!/bin/sh
md_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
if [ "${SDLC_HOOK_ENGINE:-}" = ts ]; then
  if command -v node > /dev/null 2>&1; then
    node "$md_dir/dispatch/run.ts" mcp
    md_rc=$?
    [ "$md_rc" -eq 0 ] && exit 0
    [ "$md_rc" -eq 2 ] && exit 2
    echo "SDLC_HOOK_ENGINE=ts failed (exit $md_rc). Ensure node >= 22.18 is on PATH." >&2
    exit 2
  fi
  echo "SDLC_HOOK_ENGINE=ts requires node (>= 22.18) on PATH." >&2
  exit 2
fi
. "$md_dir/lib/release-approval.sh"

input=$(cat)
md_verbs='release|deploy|promote|rollout|publish|ship|apply|upgrade|delete|destroy|drop|restart|scale|patch|sync|run|trigger|execute|migrate|invoke|terminate|rollback|runbook'
if command -v jq > /dev/null 2>&1 && [ -n "$(printf '%s' "$input" | tr -d '[:space:]')" ] && ! printf '%s' "$input" | jq -e . > /dev/null 2>&1; then
  {
    echo "The sdlc plugin hook blocked the MCP tool call: an MCP tool"
    echo "Problem: The hook received input that is not JSON, so it cannot check the MCP tool call."
    echo "Fix: Call the tool again. When the same block repeats, show this message to the plugin maintainer."
    echo "Retry: Make the fix yourself, then call the tool again one time."
  } >&2
  exit 2
fi
if command -v jq > /dev/null 2>&1 && printf '%s' "$input" | jq -e 'type == "object"' > /dev/null 2>&1; then
  tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2> /dev/null) || tool=
  case "$tool" in
    mcp__*__*) ;;
    *) exit 0 ;;
  esac
  action=$(printf '%s' "${tool##*__}" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g' | tr 'A-Z-' 'a-z_')
  printf '%s' "$action" | grep -Eq '^(list|get|describe|read|search|show|fetch|view)([^a-z]|$)' && ! printf '%s' "$action" | grep -Eq "_($md_verbs)(s|ed)?(_|$)" && exit 0
  hay=$(printf '%s' "$input" | jq -r '[.tool_name // "", (.tool_input // {} | tostring)] | join(" ")' 2> /dev/null)
  cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2> /dev/null)
else
  action=$(printf '%s' "$input" | tr '\r\n' '  ' | tr 'A-Z' 'a-z')
  hay=$action
  cwd=$(pwd)
fi
md_kind=
printf '%s' "$action" | grep -Eq 'release|deploy|promote|rollout|publish|ship|apply|upgrade|delete|destroy|drop|restart|scale|patch|sync|run|trigger|execute|migrate|invoke|terminate' && md_kind=release
printf '%s' "$action" | grep -Eq 'rollback|runbook' && md_kind=runbook
[ -n "$md_kind" ] || exit 0
printf '%s' "$hay" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g' | tr 'A-Z' 'a-z' | grep -Eq '(^|[^a-z0-9])(prod|production)[0-9]*([^a-z0-9]|$)' || exit 0
[ -n "$cwd" ] || cwd=$(pwd)

top=$(git -C "$cwd" rev-parse --show-toplevel 2> /dev/null)
if [ "${SDLC_HOOK_SCOPE:-all}" = repo ]; then
  [ -n "$top" ] || exit 0
  [ -f "$top/sdlc.yml" ] || [ -d "$top/intent" ] || [ -d "$top/incidents" ] || [ -f "$top/.claude/protected-paths" ] || exit 0
fi

if [ "$md_kind" = runbook ]; then
  if [ -n "$tool" ] && [ -n "$top" ] && git -C "$top" show HEAD:bands.yaml 2> /dev/null | awk -f "$md_dir/lib/approved-runbooks.awk" | grep -Fxq -- "$tool"; then
    exit 0
  fi
  {
    echo "The sdlc plugin hook blocked the MCP tool call: ${tool:-an MCP tool}"
    echo "Problem: The tool runs a production rollback or runbook, and committed HEAD:bands.yaml does not list ${tool:-it} under approved_runbooks."
    echo "Fix: Ask the service owner to add ${tool:-the tool name} under approved_runbooks in bands.yaml and commit it, or ask the incident commander or the release manager to run the rollback in their own terminal."
    echo "Retry: Stop now. Show this message to the service owner or the incident commander."
  } >&2
  exit 2
fi

head=$(git -C "$cwd" rev-parse HEAD 2> /dev/null | tr 'A-F' 'a-f')
approval=$(release_approval "$cwd")
fix="Wait for the release manager or the incident commander. That person restarts the editor from a shell that exports RELEASE_APPROVAL=<commit being released>, issues a release grant in their own terminal, or runs the action themselves. One approval covers one commit."
if [ -z "$approval" ]; then
  problem="The MCP tool $tool releases to production, and RELEASE_APPROVAL is not set in the editor's environment."
elif [ -z "$head" ]; then
  problem="The session does not run in a git repo, so the hook cannot match RELEASE_APPROVAL to a commit."
  fix="Start the session in the repo of the release, then call the tool again."
elif [ -n "$(git -C "$cwd" status --porcelain 2> /dev/null)" ]; then
  problem="The working tree has changes that commit $head does not hold, so the release can ship content the release manager did not approve."
  fix="Commit or stash the changes, then ask the release manager or the incident commander to approve the commit that ships."
else
  case "$approval" in
    *[!0-9a-f]*) ;;
    ???????*) case "$head" in "$approval"*) exit 0 ;; esac ;;
  esac
  problem="RELEASE_APPROVAL is $approval, which does not name the commit being released, $head."
fi
{
  echo "The sdlc plugin hook blocked the MCP tool call: $tool"
  echo "Problem: $problem"
  echo "Fix: $fix"
  echo "Retry: Stop and show this message to the release manager or the incident commander. Wait for their confirmation before you call this tool again."
} >&2
exit 2
