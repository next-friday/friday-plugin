#!/bin/sh
set -e

if [ -n "${CLAUDECODE:-}" ]; then
  echo "Run sdlc-grant.sh in your own terminal, not inside Claude Code." >&2
  exit 2
fi

command -v jq > /dev/null 2>&1 || { echo "Install jq before running sdlc-grant.sh." >&2; exit 1; }

top=$(git rev-parse --show-toplevel 2> /dev/null || true)
[ -n "$top" ] || { echo "Run sdlc-grant.sh inside a git repository." >&2; exit 1; }
gitdir=$(git -C "$top" rev-parse --git-common-dir 2> /dev/null || git -C "$top" rev-parse --git-dir 2> /dev/null)
case "$gitdir" in /*) ;; *) gitdir="$top/$gitdir" ;; esac
grant="$gitdir/sdlc-grant.json"

action="${1:-}"
value="${2:-}"
ttl="${3:-}"

case "$action" in
  revoke)
    case "$value" in
      "")
        rm -f "$grant"
        echo "Revoked local sdlc grants."
        ;;
      ticket|release)
        if [ -f "$grant" ]; then
          key=change_ticket
          [ "$value" = release ] && key=release_approval
          kept=$(jq --arg k "$key" 'if type == "object" then del(.[$k]) else {} end' "$grant" 2> /dev/null || echo '{}')
          if [ "$kept" = '{}' ]; then
            rm -f "$grant"
          else
            umask 077
            tmp_grant=$(mktemp "$gitdir/sdlc-grant.XXXXXX")
            printf '%s\n' "$kept" > "$tmp_grant"
            mv -f "$tmp_grant" "$grant"
          fi
        fi
        echo "Revoked the $value grant."
        ;;
      *)
        echo "Usage: sdlc-grant.sh revoke [ticket|release]" >&2
        exit 1
        ;;
    esac
    exit 0
    ;;
  status)
    if [ ! -f "$grant" ]; then
      echo "No active sdlc grants."
      exit 0
    fi
    jq -e 'type == "object"' "$grant" > /dev/null 2>&1 || { echo "No active sdlc grants."; exit 0; }
    live=$(jq --argjson now "$(date +%s)" 'with_entries(select((.value.expires // 0) > $now))' "$grant" 2> /dev/null || echo '{}')
    if [ "$live" = '{}' ]; then echo "No active sdlc grants."; else printf '%s\n' "$live"; fi
    exit 0
    ;;
  release)
    [ -n "$value" ] || value="HEAD"
    [ -n "$ttl" ] || ttl="15"
    ;;
  ticket)
    [ -n "$ttl" ] || ttl="30"
    ;;
  *)
    echo "Usage: sdlc-grant.sh <release [sha] [min]|ticket <id> [min]|status|revoke [ticket|release]>" >&2
    exit 1
    ;;
esac

value=$(printf '%s' "$value" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
[ -n "$value" ] || { echo "Missing value for $action." >&2; exit 1; }
case "$value" in -*) echo "Invalid value for $action: $value" >&2; exit 1 ;; esac
nl='
'
case "$value" in *"$nl"*) echo "Invalid value for $action: it spans several lines." >&2; exit 1 ;; esac
! printf '%s' "$value" | grep -q '[[:cntrl:]]' || { echo "Invalid value for $action: it holds a control character." >&2; exit 1; }
printf '%s' "$ttl" | grep -Eq '^[1-9][0-9]*$' && [ "$ttl" -le 1440 ] || { echo "TTL must be an integer between 1 and 1440 minutes." >&2; exit 1; }

now=$(date +%s)
expires=$((now + ttl * 60))
base='{}'
[ -f "$grant" ] && jq -e 'type == "object"' "$grant" > /dev/null 2>&1 && base=$(cat "$grant")

umask 077
tmp_grant=$(mktemp "$gitdir/sdlc-grant.XXXXXX")
trap 'rm -f "$tmp_grant"' EXIT

if [ "$action" = release ]; then
  sha=$(git -C "$top" rev-parse --verify "${value}^{commit}" 2> /dev/null || true)
  [ -n "$sha" ] || { echo "Commit not found: $value" >&2; exit 1; }
  printf '%s' "$base" | jq --arg sha "$sha" --argjson exp "$expires" '.release_approval = {sha: $sha, expires: $exp}' > "$tmp_grant"
  chmod 600 "$tmp_grant"
  mv -f "$tmp_grant" "$grant"
  echo "Granted release approval for $sha for ${ttl}m."
else
  branch=$(git -C "$top" symbolic-ref --short HEAD 2> /dev/null || true)
  [ -n "$branch" ] || { echo "HEAD is detached. Switch to a branch before granting a ticket." >&2; exit 1; }
  printf '%s' "$base" | jq --arg id "$value" --arg br "$branch" --argjson exp "$expires" '.change_ticket = {id: $id, branch: $br, expires: $exp}' > "$tmp_grant"
  chmod 600 "$tmp_grant"
  mv -f "$tmp_grant" "$grant"
  echo "Granted change ticket $value on branch $branch for ${ttl}m."
fi
