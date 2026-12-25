#!/bin/sh
set -eu
cd "$(CDPATH= cd "$(dirname "$0")/.." && pwd)"
max_retries=4
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

run_eval() {
  dir=$1
  shift
  claude plugin eval ./plugins/sdlc --trust-plugin --no-publish --ablation none \
    --model claude-sonnet-5-5 --judge-model claude-haiku-5-5 --threshold 0.8 \
    --output-dir "$dir" "$@"
}

code=0
run_eval "$out/first" -j 4 --max-cost-usd 5 "$@" || code=$?
[ "$code" -ne 0 ] || exit 0
[ "$code" -eq 1 ] && [ "$*" = "--runs 1" ] || exit "$code"

result="$out/first/aggregate-result.json"
[ -f "$result" ] || { echo "The eval run wrote no result, so no case runs again." >&2; exit 1; }
[ "$(jq -r '.partial // false' "$result")" = false ] || { echo "The eval run is partial, so no case runs again." >&2; exit 1; }
expected=$(find plugins/sdlc/evals -mindepth 2 -maxdepth 2 -name prompt.md | wc -l | tr -d ' ')
total=$(jq -r '.cases | length' "$result")
[ "$total" -eq "$expected" ] || { echo "The eval run scored $total of $expected cases, so no case runs again." >&2; exit 1; }
failed=$(jq -r '.cases[] | select((.aggregates.score // 0) < 0.8) | .name' "$result")
[ -n "$failed" ] || { echo "The eval run failed with no failed case, so no case runs again." >&2; exit 1; }
count=$(printf '%s\n' "$failed" | wc -l | tr -d ' ')
[ "$count" -le "$max_retries" ] || { echo "$count cases failed, and at most $max_retries run again." >&2; exit 1; }

broken=
for name in $failed; do
  echo "$name failed. It runs again, and it needs to pass two times."
  if run_eval "$out/$name-2" --max-cost-usd 1 --runs 1 --case "$name" &&
    run_eval "$out/$name-3" --max-cost-usd 1 --runs 1 --case "$name"; then
    echo "::warning::$name failed one time and passed two times."
  else
    broken="$broken $name"
  fi
done
[ -z "$broken" ] || { echo "These cases failed at least two of three runs:$broken" >&2; exit 1; }
