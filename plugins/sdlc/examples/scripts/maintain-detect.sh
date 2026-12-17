#!/bin/sh
set -eu

bands_file="${1:-bands.yaml}"
[ -f "$bands_file" ] || exit 1
command -v jq > /dev/null 2>&1 || { echo "Install jq before running this script." >&2; exit 1; }

metric=$(sed -nE 's/^metric:[[:space:]]*//p' "$bands_file" | head -n 1 | tr -d '\r' | sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]+$//; s/^["'\'']|["'\'']$//g')
window=$(sed -nE 's/^window:[[:space:]]*//p' "$bands_file" | head -n 1 | tr -d '\r' | sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]+$//; s/^["'\'']|["'\'']$//g')
rules=$(sed -nE 's/^rules:[[:space:]]*//p' "$bands_file" | head -n 1 | tr -d '\r' | sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]+$//; s/^["'\'']|["'\'']$//g')
min_sigma=$(sed -nE 's/^sigma:[[:space:]]*//p' "$bands_file" | head -n 1 | tr -d '\r' | sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]+$//; s/^["'\'']|["'\'']$//g')
routes_3sigma=$(awk '
  /^[[:space:]]*#/ { next }
  /3sigma[[:space:]]*:/ {
    if (match($0, /routes[[:space:]]*:[[:space:]]*(\[[^]]*\]|"[^"]*"|\047[^\047]*\047|[^,}]+)/)) {
      s = substr($0, RSTART, RLENGTH)
      sub(/^routes[[:space:]]*:[[:space:]]*/, "", s)
      gsub(/^["\047]|["\047]$/, "", s)
      gsub(/[[:space:]]+$/, "", s)
      print s
      exit
    }
    in3 = 1
    match($0, /^[[:space:]]*/)
    ind3 = RLENGTH
    next
  }
  in3 {
    if ($0 ~ /^[[:space:]]*$/) next
    match($0, /^[[:space:]]*/)
    if (RLENGTH <= ind3) { in3 = 0; next }
    if ($0 ~ /^[[:space:]]*routes[[:space:]]*:/) {
      v = $0
      sub(/^[^:]*:[[:space:]]*/, "", v)
      sub(/[[:space:]]+#.*$/, "", v)
      gsub(/^["\047]|["\047]$/, "", v)
      gsub(/[[:space:]]+$/, "", v)
      print v
      exit
    }
  }
' "$bands_file" | tr -d '\r')
tools_2sigma=$(awk '
  /^[[:space:]]*#/ { next }
  /2sigma[[:space:]]*:/ {
    if (match($0, /tools[[:space:]]*:[[:space:]]*(\[[^]]*\]|"[^"]*"|\047[^\047]*\047|[^,}]+)/)) {
      s = substr($0, RSTART, RLENGTH)
      sub(/^tools[[:space:]]*:[[:space:]]*/, "", s)
      gsub(/^\[|\]$/, "", s)
      gsub(/^["\047]|["\047]$/, "", s)
      gsub(/[[:space:]]+$/, "", s)
      print s
      exit
    }
    in2 = 1
    match($0, /^[[:space:]]*/)
    ind2 = RLENGTH
    next
  }
  in2 {
    if ($0 ~ /^[[:space:]]*$/) next
    match($0, /^[[:space:]]*/)
    if (in_t && RLENGTH > ind_t && $0 ~ /^[[:space:]]*-/) {
      item = $0
      sub(/^[[:space:]]*-[[:space:]]*/, "", item)
      sub(/[[:space:]]+#.*$/, "", item)
      gsub(/^["\047]|["\047]$/, "", item)
      if (item != "") acc = acc (acc == "" ? "" : ",") item
      next
    }
    if (in_t && RLENGTH <= ind_t) { in_t = 0; if (acc != "") { print acc; exit } }
    if (RLENGTH <= ind2) { in2 = 0; if (acc != "") { print acc; exit }; next }
    if ($0 ~ /^[[:space:]]*tools[[:space:]]*:/) {
      v = $0
      sub(/^[^:]*:[[:space:]]*/, "", v)
      sub(/[[:space:]]+#.*$/, "", v)
      gsub(/^\[|\]$/, "", v)
      gsub(/^["\047]|["\047]$/, "", v)
      gsub(/[[:space:]]+$/, "", v)
      if (v != "") { print v; exit }
      in_t = 1
      ind_t = RLENGTH
    }
  }
  END { if (acc != "") print acc }
' "$bands_file" | tr -d '\r')
[ -n "$tools_2sigma" ] || tools_2sigma="Read,Grep,Glob,Write(intent/*),Edit(intent/*)"

printf '%s' "$metric" | grep -Eq '^[A-Za-z0-9_.-]+$' || { echo "The metric name in $bands_file is invalid." >&2; exit 1; }
[ -z "${min_sigma:-}" ] || printf '%s' "$min_sigma" | grep -Eq '^[1-3]$' || { echo "The sigma value in $bands_file is $min_sigma. Set it to 1, 2, or 3." >&2; exit 1; }
[ -z "${routes_3sigma:-}" ] || printf '%s' "$routes_3sigma" | grep -Eq '^\[?[A-Za-z0-9@#._/:-]+(,[[:space:]]*[A-Za-z0-9@#._/:-]+)*\]?$' || { echo "The 3sigma routes in $bands_file are not a list of single-word names, handles, and channels." >&2; exit 1; }
for num in "${CURRENT_VALUE:-}" "${MEAN:-}" "${STDDEV:-}"; do
  printf '%s' "$num" | grep -Eq '^-?(0|[1-9][0-9]*)(\.[0-9]+)?$' || { echo "Set numeric values for CURRENT_VALUE, MEAN, and STDDEV." >&2; exit 1; }
done

tier=$(awk -v cur="$CURRENT_VALUE" -v mean="$MEAN" -v sd="$STDDEV" -v rules="${rules:-western_electric}" -v min_s="${min_sigma:-1}" -v hist="${RECENT_Z_SCORES:-}" '
BEGIN {
  if (sd <= 0) { print "none"; exit }
  z = (cur - mean) / sd
  az = (z < 0) ? -z : z
  hit = 0
  if (az >= 3) hit = 3
  else if (az >= 2) hit = 2
  else if (az >= 1) hit = 1
  if (rules == "western_electric" && hist != "") {
    n = split(hist, vals, ",")
    p2 = (z >= 2 ? 1 : 0); m2 = (z <= -2 ? 1 : 0)
    p1 = (z >= 1 ? 1 : 0); m1 = (z <= -1 ? 1 : 0)
    for (i = 1; i <= n && i <= 2; i++) {
      v = vals[i] + 0
      if (v >= 2) p2++
      if (v <= -2) m2++
    }
    for (i = 1; i <= n && i <= 4; i++) {
      v = vals[i] + 0
      if (v >= 1) p1++
      if (v <= -1) m1++
    }
    if (((z >= 2 && p2 >= 2) || (z <= -2 && m2 >= 2)) && hit < 3) hit = 3
    else if (((z >= 1 && p1 >= 4) || (z <= -1 && m1 >= 4)) && hit < 2) hit = 2
    run = (z > 0 ? 1 : (z < 0 ? -1 : 0))
    same = (run != 0 ? 1 : 0)
    for (i = 1; i <= n && i <= 7 && same; i++) {
      v = vals[i] + 0
      if ((run > 0 && v > 0) || (run < 0 && v < 0)) same++
      else same = 0
    }
    if (same >= 8 && hit < 2) hit = 2
  }
  if (hit < min_s) { print "none"; exit }
  print hit "sigma"
}')

[ "$tier" = "none" ] && exit 0

if [ "$tier" != "1sigma" ]; then
  tools_list=$(printf '%s' "$tools_2sigma" | tr ',' '\n' | sed -E "s/^[[:space:]]+//; s/[[:space:]]+\$//; s/^[\"']//; s/[\"']\$//" | grep -v '^$' || true)
  [ -n "$tools_list" ] || { echo "The 2sigma tools in $bands_file are empty." >&2; exit 1; }
  tools_grep() {
    set +e
    tools_out=$(printf '%s\n' "$tools_list" | grep "$@")
    tools_rc=$?
    set -e
    [ "$tools_rc" -le 1 ] || { echo "The tool check in maintain-detect.sh failed with grep exit $tools_rc." >&2; exit 1; }
    printf '%s' "$tools_out"
  }
  shell_tools='^Bash\(((sh|bash|zsh|dash|ksh|fish|env|eval|exec|xargs|sudo|doas|curl|wget|nc|ncat|ssh|scp|python[0-9.]*|node|nodejs|deno|bun|perl[0-9.]*|ruby[0-9.]*|php[0-9.]*|awk|gawk|find|rm|rmdir|mv|cp|dd|chmod|chown|tee|truncate|ln|install)[ :])'
  safe_tools='^Bash\((git (status|blame|ls-files|rev-parse|shortlog|describe)|gh (run (view|list)|pr (view|list|diff|checks|status)|issue (view|list)|workflow (view|list))|npm (ls|view|outdated|test)|(npm|pnpm|yarn) run (test|lint)[A-Za-z0-9:_-]*|(pnpm|yarn) (test|lint)|make (test|lint|check)[A-Za-z0-9:_-]*)( [A-Za-z0-9._/-]+)*(:\*| \*)\)$'
  risky_tools='^Bash\((git|gh|sed|npm|npx|pnpm|yarn|make)[ :]'
  allowed_shape='^(Read|Grep|Glob|Write\(intent/\*\)|Edit\(intent/\*\)|Bash\([A-Za-z0-9._-]+( [A-Za-z0-9._/-]+)+(:\*| \*)\))$'
  bad_shape=$(tools_grep -Ev "$allowed_shape")
  bad_shell=$(tools_grep -E "$shell_tools")
  risky=$(tools_grep -E "$risky_tools")
  bad_risky=""
  if [ -n "$risky" ]; then
    set +e
    bad_risky=$(printf '%s\n' "$risky" | grep -Ev "$safe_tools")
    risky_rc=$?
    set -e
    [ "$risky_rc" -le 1 ] || { echo "The tool check in maintain-detect.sh failed with grep exit $risky_rc." >&2; exit 1; }
  fi
  bad_tools=$(printf '%s\n%s\n%s\n' "$bad_shape" "$bad_shell" "$bad_risky" | grep -v '^$' || true)
  [ -z "$bad_tools" ] || { printf 'The 2sigma tools in %s allow a tool outside the allowlist:\n%s\n' "$bands_file" "$bad_tools" >&2; exit 1; }
  tools_2sigma=$(printf '%s\n' "$tools_list" | paste -sd, -)
fi

ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
record_id="triage-$(date -u +%Y%m%d%H%M%S)"
jq -nc \
  --arg id "$record_id" \
  --arg ts "$ts" \
  --arg metric "$metric" \
  --arg window "${window:-30d}" \
  --arg rules "${rules:-western_electric}" \
  --arg tier "$tier" \
  --arg routes "${routes_3sigma:-}" \
  --argjson value "$CURRENT_VALUE" \
  --argjson mean "$MEAN" \
  --argjson stddev "$STDDEV" \
  '{id:$id,timestamp:$ts,metric:$metric,window:$window,rules:$rules,tier:$tier,routes:(if $tier == "3sigma" and $routes != "" then $routes else null end),value:$value,mean:$mean,stddev:$stddev}' >> triage-log.jsonl

[ "$tier" = "1sigma" ] && exit 0


if git rev-parse --show-toplevel > /dev/null 2>&1; then
  git switch -c "$record_id" > /dev/null 2>&1 || git switch "$record_id" > /dev/null 2>&1 || { echo "Could not switch to the branch $record_id. Stopping before the agent run." >&2; exit 1; }
fi

route_note=""
if [ "$tier" = "3sigma" ] && [ -n "${routes_3sigma:-}" ]; then
  route_note=" Route escalation to: $routes_3sigma."
fi

claude -p "Diagnose this $tier anomaly for metric $metric with record_id=$record_id, value=$CURRENT_VALUE, mean=$MEAN, and stddev=$STDDEV.${route_note} Draft intent/$record_id/intent.md only, then stop for human triage with /sdlc:triage." \
  --allowedTools "$tools_2sigma" \
  --max-turns "${MAINTAIN_MAX_TURNS:-20}" \
  --max-budget-usd "${MAINTAIN_BUDGET_USD:-2}" \
  --output-format json
