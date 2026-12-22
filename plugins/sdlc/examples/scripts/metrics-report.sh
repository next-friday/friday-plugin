#!/bin/sh
set -eu

command -v git > /dev/null 2>&1 || { echo "Install git before running this script." >&2; exit 1; }
command -v jq > /dev/null 2>&1 || { echo "Install jq before running this script." >&2; exit 1; }

window_days="${1:-30}"
printf '%s' "$window_days" | grep -Eq '^[1-9][0-9]*$' || { echo "Pass a positive integer for window days." >&2; exit 1; }

max_rework_rate="${MAX_REWORK_RATE:-0.35}"
min_eval_pass_rate="${MIN_EVAL_PASS_RATE:-0.90}"
max_pr_cycle_hours="${MAX_PR_CYCLE_HOURS:-72}"
max_triage_3sigma="${MAX_TRIAGE_3SIGMA:-3}"

for threshold in "$max_rework_rate" "$min_eval_pass_rate" "$max_pr_cycle_hours" "$max_triage_3sigma"; do
  printf '%s' "$threshold" | grep -Eq '^[0-9]+([.][0-9]+)?$' || { echo "A threshold must be a non-negative number: $threshold" >&2; exit 1; }
done

top=$(git rev-parse --show-toplevel 2> /dev/null) || { echo "Run this script inside a git repository." >&2; exit 1; }
cd "$top"

now_epoch=$(date -u +%s)
cutoff_epoch=$((now_epoch - window_days * 86400))
since_arg="${window_days} days ago"
generated_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

first_commit_epoch() {
  git log --diff-filter=A --follow --format=%ct -- "$1" 2> /dev/null | tail -n 1
}

intents_total=0
intents_with_spec=0
intents_edited_after_spec=0
specs_total=0
specs_edited_after_plan=0
plans_total=0
plans_reworked_after_accept=0
lead_hours_file=$(mktemp)
trap 'rm -f "$lead_hours_file"' EXIT

if [ -d intent ]; then
  for dir in intent/*/; do
    [ -d "$dir" ] || continue
    dir_ts=$(git log -1 --format=%ct -- "$dir" 2> /dev/null)
    [ -n "$dir_ts" ] && [ "$dir_ts" -lt "$cutoff_epoch" ] && continue
    intent_file="${dir}intent.md"
    spec_file="${dir}spec.md"
    plan_file="${dir}plan.md"
    intent_ts=""
    spec_ts=""
    plan_ts=""
    if [ -f "$intent_file" ]; then
      intents_total=$((intents_total + 1))
      intent_ts=$(first_commit_epoch "$intent_file" || true)
    fi
    if [ -f "$spec_file" ]; then
      specs_total=$((specs_total + 1))
      [ -f "$intent_file" ] && intents_with_spec=$((intents_with_spec + 1))
      spec_ts=$(first_commit_epoch "$spec_file" || true)
      if [ -n "$intent_ts" ] && [ -n "$spec_ts" ] && [ "$spec_ts" -ge "$intent_ts" ]; then
        awk -v a="$intent_ts" -v b="$spec_ts" 'BEGIN { printf "%.2f\n", (b - a) / 3600 }' >> "$lead_hours_file"
      fi
      if [ -f "$intent_file" ] && [ -n "$spec_ts" ]; then
        later=$(git log --since="@$((spec_ts + 1))" --format=%H -- "$intent_file" 2> /dev/null | wc -l | tr -d ' ')
        [ "${later:-0}" -gt 0 ] && intents_edited_after_spec=$((intents_edited_after_spec + 1))
      fi
    fi
    if [ -f "$plan_file" ]; then
      plans_total=$((plans_total + 1))
      plan_ts=$(first_commit_epoch "$plan_file" || true)
      if [ -f "$spec_file" ] && [ -n "$plan_ts" ]; then
        later=$(git log --since="@$((plan_ts + 1))" --format=%H -- "$spec_file" 2> /dev/null | wc -l | tr -d ' ')
        [ "${later:-0}" -gt 0 ] && specs_edited_after_plan=$((specs_edited_after_plan + 1))
      fi
      acc_sha=$(git log --reverse --format=%H -- "$plan_file" 2> /dev/null | head -n 1 || true)
      if [ -n "$acc_sha" ]; then
        post_edits=$(git log --format=%H "${acc_sha}..HEAD" -- "$plan_file" 2> /dev/null | wc -l | tr -d ' ')
        [ "${post_edits:-0}" -gt 0 ] && plans_reworked_after_accept=$((plans_reworked_after_accept + 1))
      fi
    fi
  done
fi

median_from_file() {
  [ -s "$1" ] || { printf 'null'; return 0; }
  sort -n "$1" | awk '{ v[++n] = $1 } END { if (n == 0) print "null"; else if (n % 2 == 1) printf "%.2f", v[(n + 1) / 2]; else printf "%.2f", (v[n / 2] + v[n / 2 + 1]) / 2 }'
}

intent_to_spec_median_hours=$(median_from_file "$lead_hours_file")
survival_rate=$(awk -v s="$intents_with_spec" -v t="$intents_total" 'BEGIN { if (t == 0) print "null"; else printf "%.4f", s / t }')
plan_rework_rate=$(awk -v r="$plans_reworked_after_accept" -v t="$plans_total" 'BEGIN { if (t == 0) print "null"; else printf "%.4f", r / t }')

guide_commits=0
for g in CLAUDE.md AGENTS.md; do
  if [ -f "$g" ]; then
    c=$(git log --since="$since_arg" --format=%H -- "$g" 2> /dev/null | wc -l | tr -d ' ')
    guide_commits=$((guide_commits + ${c:-0}))
  fi
done

policy_skills=0
if [ -d .claude/skills ]; then
  for sk in .claude/skills/*/SKILL.md; do
    [ -f "$sk" ] && policy_skills=$((policy_skills + 1))
  done
fi

eval_cases_total=0
eval_cases_incident=0
eval_cases_review=0
if [ -d evals ]; then
  for ef in evals/*.json; do
    [ -f "$ef" ] || continue
    eval_cases_total=$((eval_cases_total + 1))
    src=$(jq -r '.source // empty' "$ef" 2> /dev/null || true)
    [ "$src" = "incident" ] && eval_cases_incident=$((eval_cases_incident + 1))
    [ "$src" = "review" ] && eval_cases_review=$((eval_cases_review + 1))
  done
fi

eval_pass_rate="null"
eval_prev_rate="null"
eval_delta="null"
rates=$( [ -f evals/results.jsonl ] && grep -v '^[[:space:]]*$' evals/results.jsonl || true)
if [ -n "$rates" ]; then
  last_line=$(printf '%s\n' "$rates" | tail -n 1)
  eval_pass_rate=$(printf '%s' "$last_line" | jq -r 'if (.total // 0) > 0 then ((.passed / .total) * 10000 | round / 10000) else "null" end' 2> /dev/null || echo "null")
  line_count=$(printf '%s\n' "$rates" | wc -l | tr -d ' ')
  if [ "${line_count:-0}" -ge 2 ]; then
    prev_line=$(printf '%s\n' "$rates" | tail -n 2 | head -n 1)
    eval_prev_rate=$(printf '%s' "$prev_line" | jq -r 'if (.total // 0) > 0 then ((.passed / .total) * 10000 | round / 10000) else "null" end' 2> /dev/null || echo "null")
  fi
  if [ "$eval_pass_rate" != "null" ] && [ "$eval_prev_rate" != "null" ]; then
    eval_delta=$(awk -v a="$eval_pass_rate" -v b="$eval_prev_rate" 'BEGIN { printf "%.4f", a - b }')
  fi
fi

triage_1sigma=0
triage_2sigma=0
triage_3sigma=0
if [ -f triage-log.jsonl ] && [ -s triage-log.jsonl ]; then
  triage_counts=$(jq -s --argjson cut "$cutoff_epoch" '
    map(select(((.timestamp // "" | fromdateiso8601?) // 0) >= $cut)) |
    {
      s1: map(select(.tier == "1sigma")) | length,
      s2: map(select(.tier == "2sigma")) | length,
      s3: map(select(.tier == "3sigma")) | length
    }
  ' triage-log.jsonl 2> /dev/null || echo '{"s1":0,"s2":0,"s3":0}')
  triage_1sigma=$(printf '%s' "$triage_counts" | jq -r '.s1')
  triage_2sigma=$(printf '%s' "$triage_counts" | jq -r '.s2')
  triage_3sigma=$(printf '%s' "$triage_counts" | jq -r '.s3')
fi

incidents_total=0
if [ -d incidents ]; then
  for inc in incidents/*.md; do
    [ -f "$inc" ] && incidents_total=$((incidents_total + 1))
  done
fi

prs_merged=0
pr_cycle_median_hours="null"
review_useful=0
review_noise=0
if command -v gh > /dev/null 2>&1 && gh auth status > /dev/null 2>&1; then
  since_day=$(jq -rn --argjson c "$cutoff_epoch" '$c | strftime("%Y-%m-%d")')
  pr_json=$(gh pr list --state merged --search "merged:>=$since_day" --limit 1000 --json number,createdAt,mergedAt,comments,reviews 2> /dev/null || echo '[]')
  pr_numbers=$(printf '%s' "$pr_json" | jq -r --argjson cut "$cutoff_epoch" '.[] | select(((.mergedAt // "" | fromdateiso8601?) // 0) >= $cut) | .number' 2> /dev/null || true)
  inline_json='[]'
  for pr_number in $pr_numbers; do
    inline_page=$(gh api "repos/{owner}/{repo}/pulls/$pr_number/comments" --paginate 2> /dev/null | jq -s 'add // [] | map({body: (.body // "")})' 2> /dev/null || echo '[]')
    inline_json=$(printf '%s\n%s\n' "$inline_json" "$inline_page" | jq -s 'add' 2> /dev/null || echo "$inline_json")
  done
  pr_stats=$(printf '%s\n%s\n' "$pr_json" "$inline_json" | jq -s --argjson cut "$cutoff_epoch" '
    .[1] as $inline | .[0] |
    [ .[] | select(((.mergedAt // "" | fromdateiso8601?) // 0) >= $cut) ] as $recent |
    (
      [ $recent[] | ((.mergedAt // "" | fromdateiso8601?) as $m | (.createdAt // "" | fromdateiso8601?) as $c | select($m != null and $c != null) | (($m - $c) / 3600)) ] | sort |
      if length == 0 then null
      elif (length % 2) == 1 then .[(length - 1) / 2]
      else (.[(length / 2) - 1] + .[length / 2]) / 2
      end
    ) as $med |
    ( [ $recent[] | (.comments[]?, .reviews[]?) | .body // "" ] + [ $inline[] | .body // "" ] | map(select(test("sdlc-review:summary|Tally:\\s*Important|rate each finding as useful or noise"; "i") | not))) as $bodies |
    ( [ $bodies[] | split("\n")[] | select(test("^\\s*(?:[-*>]\\s*)?(?:[0-9]+[.)]\\s*)?[*_]*useful[*_]*\\s*(?:[.!:,;-]|$)"; "i")) ] | length ) as $u |
    ( [ $bodies[] | split("\n")[] | select(test("^\\s*(?:[-*>]\\s*)?(?:[0-9]+[.)]\\s*)?[*_]*noise[*_]*\\s*(?:[.!:,;-]|$)"; "i")) ] | length ) as $n |
    {
      merged: ($recent | length),
      median_hours: (if $med == null then null else (($med * 100 | round) / 100) end),
      useful: $u,
      noise: $n
    }
  ' 2> /dev/null || echo '{"merged":0,"median_hours":null,"useful":0,"noise":0}')
  prs_merged=$(printf '%s' "$pr_stats" | jq -r '.merged')
  pr_cycle_median_hours=$(printf '%s' "$pr_stats" | jq -r 'if .median_hours == null then "null" else .median_hours end')
  review_useful=$(printf '%s' "$pr_stats" | jq -r '.useful')
  review_noise=$(printf '%s' "$pr_stats" | jq -r '.noise')
fi

drift_alerts='[]'
add_alert() {
  drift_alerts=$(printf '%s' "$drift_alerts" | jq --arg rule "$1" --arg detail "$2" '. + [{rule: $rule, detail: $detail}]')
}

if [ "$eval_pass_rate" != "null" ] && awk -v v="$eval_pass_rate" -v min="$min_eval_pass_rate" 'BEGIN { exit !(v < min) }'; then
  add_alert "eval_pass_rate_below_threshold" "Eval pass rate $eval_pass_rate is below $min_eval_pass_rate."
fi
if [ "$plan_rework_rate" != "null" ] && awk -v v="$plan_rework_rate" -v max="$max_rework_rate" 'BEGIN { exit !(v > max) }'; then
  add_alert "plan_rework_rate_above_threshold" "Plan rework rate $plan_rework_rate exceeds $max_rework_rate."
fi
if [ "$pr_cycle_median_hours" != "null" ] && awk -v v="$pr_cycle_median_hours" -v max="$max_pr_cycle_hours" 'BEGIN { exit !(v > max) }'; then
  add_alert "pr_cycle_time_above_threshold" "Median pull request cycle time of ${pr_cycle_median_hours} hours exceeds ${max_pr_cycle_hours} hours."
fi
if awk -v v="$triage_3sigma" -v max="$max_triage_3sigma" 'BEGIN { exit !(v > max) }'; then
  add_alert "triage_3sigma_spike" "The $triage_3sigma triage findings at 3sigma exceed the threshold of $max_triage_3sigma."
fi

report_json=$(jq -n \
  --arg generated_at "$generated_at" \
  --argjson window_days "$window_days" \
  --argjson intents_total "$intents_total" \
  --argjson intents_with_spec "$intents_with_spec" \
  --argjson survival_rate "$survival_rate" \
  --argjson intents_edited_after_spec "$intents_edited_after_spec" \
  --argjson specs_total "$specs_total" \
  --argjson intent_to_spec_median_hours "$intent_to_spec_median_hours" \
  --argjson specs_edited_after_plan "$specs_edited_after_plan" \
  --argjson plans_total "$plans_total" \
  --argjson plans_reworked_after_accept "$plans_reworked_after_accept" \
  --argjson plan_rework_rate "$plan_rework_rate" \
  --argjson guide_commits "$guide_commits" \
  --argjson policy_skills "$policy_skills" \
  --argjson eval_cases_total "$eval_cases_total" \
  --argjson eval_cases_incident "$eval_cases_incident" \
  --argjson eval_cases_review "$eval_cases_review" \
  --argjson eval_pass_rate "$eval_pass_rate" \
  --argjson eval_prev_rate "$eval_prev_rate" \
  --argjson eval_delta "$eval_delta" \
  --argjson prs_merged "$prs_merged" \
  --argjson pr_cycle_median_hours "$pr_cycle_median_hours" \
  --argjson review_useful "$review_useful" \
  --argjson review_noise "$review_noise" \
  --argjson triage_1sigma "$triage_1sigma" \
  --argjson triage_2sigma "$triage_2sigma" \
  --argjson triage_3sigma "$triage_3sigma" \
  --argjson incidents_total "$incidents_total" \
  --argjson drift_alerts "$drift_alerts" \
  '{
    generated_at: $generated_at,
    window_days: $window_days,
    plan: {
      intents_total: $intents_total,
      intents_with_spec: $intents_with_spec,
      survival_rate_into_design: $survival_rate,
      intents_edited_after_spec: $intents_edited_after_spec
    },
    design: {
      specs_total: $specs_total,
      intent_to_spec_median_hours: $intent_to_spec_median_hours,
      specs_edited_after_plan: $specs_edited_after_plan
    },
    build: {
      plans_total: $plans_total,
      plans_reworked_after_accept: $plans_reworked_after_accept,
      plan_rework_rate: $plan_rework_rate,
      guide_commits_in_window: $guide_commits,
      policy_skills_count: $policy_skills
    },
    test: {
      eval_cases_total: $eval_cases_total,
      eval_cases_incident: $eval_cases_incident,
      eval_cases_review: $eval_cases_review,
      latest_pass_rate: $eval_pass_rate,
      previous_pass_rate: $eval_prev_rate,
      pass_rate_delta: $eval_delta
    },
    deploy: {
      prs_merged_in_window: $prs_merged,
      pr_cycle_median_hours: $pr_cycle_median_hours,
      review_ratings_useful: $review_useful,
      review_ratings_noise: $review_noise
    },
    maintain: {
      triage_1sigma: $triage_1sigma,
      triage_2sigma: $triage_2sigma,
      triage_3sigma: $triage_3sigma,
      incident_lessons_total: $incidents_total
    },
    drift_alerts: $drift_alerts
  }')

if [ -n "${METRICS_OUT:-}" ]; then
  printf '%s\n' "$report_json" > "$METRICS_OUT"
else
  printf '%s\n' "$report_json"
fi

if [ -n "${METRICS_MD:-}" ]; then
  {
    printf '# SDLC process metrics for the last %s days\n\n' "$window_days"
    printf 'Generated: `%s`\n\n' "$generated_at"
    printf '| Stage | Metric | Value |\n'
    printf '| --- | --- | --- |\n'
    printf '| Plan | Intents and survival rate into design | %s, rate %s |\n' "$intents_total" "$survival_rate"
    printf '| Plan | Intents edited after spec | %s |\n' "$intents_edited_after_spec"
    printf '| Design | Intent to spec median hours | %s |\n' "$intent_to_spec_median_hours"
    printf '| Design | Specs edited after plan | %s |\n' "$specs_edited_after_plan"
    printf '| Build | Plans and rework rate after acceptance | %s, rate %s |\n' "$plans_total" "$plan_rework_rate"
    printf '| Build | Guide updates and policy skills | %s updates, %s skills |\n' "$guide_commits" "$policy_skills"
    printf '| Test | Eval pass rate and delta | %s, delta %s |\n' "$eval_pass_rate" "$eval_delta"
    printf '| Test | Eval cases, incident and review | %s total, %s incident, %s review |\n' "$eval_cases_total" "$eval_cases_incident" "$eval_cases_review"
    printf '| Deploy | Merged pull requests and median cycle hours | %s merged, %s hours |\n' "$prs_merged" "$pr_cycle_median_hours"
    printf '| Deploy | Review ratings, useful and noise | %s useful, %s noise |\n' "$review_useful" "$review_noise"
    printf '| Maintain | Triage findings for 1sigma, 2sigma, and 3sigma | %s, %s, %s |\n' "$triage_1sigma" "$triage_2sigma" "$triage_3sigma"
    printf '| Maintain | Incident lessons records | %s |\n' "$incidents_total"
    alert_count=$(printf '%s' "$drift_alerts" | jq 'length')
    printf '\n## Drift alerts: %s\n\n' "$alert_count"
    if [ "$alert_count" -eq 0 ]; then
      printf 'No drift alert fired.\n'
    else
      printf '%s' "$drift_alerts" | jq -r '.[] | "- **\(.rule).** \(.detail)"'
    fi
  } > "$METRICS_MD"
fi
