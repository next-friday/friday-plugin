LE="$TMP/live-evals"
LE_REPO="$LE/repo"
mkdir -p "$LE/bin" "$LE_REPO/scripts"
cp "$ROOT/../../scripts/run-evals.sh" "$LE_REPO/scripts/"
for le_case in a b c d e f; do
  mkdir -p "$LE_REPO/plugins/sdlc/evals/$le_case"
  : > "$LE_REPO/plugins/sdlc/evals/$le_case/prompt.md"
done
cat > "$LE/bin/claude" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$LE_CALLS"
dir=
only=
while [ $# -gt 0 ]; do
  case "$1" in
    --output-dir) dir=$2; shift ;;
    --case) only=$2; shift ;;
  esac
  shift
done
if [ -n "$only" ]; then
  n=$(grep -c -e "--case $only\$" "$LE_CALLS")
  case " $LE_RETRY_FAIL " in *" $only:$n "*) exit 1 ;; esac
  exit 0
fi
mkdir -p "$dir"
for c in $LE_CASES; do
  score=1
  case " $LE_FAIL " in *" $c "*) score=0.5 ;; esac
  printf '{"name":"%s","aggregates":{"score":%s}}\n' "$c" "$score"
done | jq -s --argjson p "$LE_PARTIAL" '{partial: $p, cases: .}' > "$dir/aggregate-result.json"
exit "$LE_CODE"
STUB
chmod +x "$LE/bin/claude"
le_run() {
  : > "$LE/calls"
  PATH="$LE/bin:$PATH" LE_CALLS="$LE/calls" LE_CASES="${LE_CASES-a b c d e f}" LE_FAIL="$1" LE_RETRY_FAIL="$2" LE_CODE="$3" LE_PARTIAL="${LE_PARTIAL:-false}" sh "$LE_REPO/scripts/run-evals.sh" ${LE_ARGS---runs 1}
}
le_calls() {
  [ "$(wc -l < "$LE/calls" | tr -d ' ')" -eq "$1" ] || fail "$2"
}
expect 0 "A live eval run with no failed case failed" le_run "" "" 0
le_calls 1 "A live eval run with no failed case ran a case again"
expect 0 "A case that failed one time and passed two times failed the run" le_run "b" "" 1
le_calls 3 "A failed case did not run two more times"
expect 1 "A case that failed its second run passed" le_run "b" "b:1" 1
expect 1 "A case that failed its third run passed" le_run "b" "b:2" 1
expect 1 "One broken case passed next to a case that recovered" le_run "a b" "b:1" 1
expect 1 "Five failed cases passed" le_run "a b c d e" "" 1
le_calls 1 "Five failed cases ran again"
expect 1 "A failed run with no failed case passed" le_run "" "" 1
LE_CASES="a b c" expect 1 "A run that misses cases passed" le_run "b" "" 1
LE_PARTIAL=true expect 1 "A partial result passed" le_run "b" "" 1
expect 2 "A run that hit the cost ceiling passed" le_run "b" "" 2
LE_ARGS="--tag plan --runs 3" expect 1 "A failed run of three runs for each case passed" le_run "b" "" 1
le_calls 1 "A failed case of a three-run suite ran again"
