
fail() { echo "$1" >&2; exit 1; }
NL='
'

send() {
  script=$1
  file=$2
  body=$3
  printf '%s' "$body" | jq -Rs --arg p "$file" '{tool_input:{file_path:$p, content:.}}' | sh "$script"
}

expect() {
  want=$1
  label=$2
  shift 2
  set +e
  "$@" > "$TMP/out" 2>"$TMP/err"
  got=$?
  set -e
  [ "$got" -eq "$want" ] || fail "$label (exit $got, expected $want)"
  [ "$want" -ne 0 ] || ! grep -Fq '"permissionDecision":"ask"' "$TMP/out" || fail "$label (asked, expected a pass)"
}

expect_ask() {
  label=$1
  shift
  set +e
  "$@" > "$TMP/out" 2>"$TMP/err"
  got=$?
  set -e
  [ "$got" -eq 0 ] || fail "$label (exit $got, expected an ask)"
  grep -Fq '"permissionDecision":"ask"' "$TMP/out" || fail "$label (passed, expected an ask)"
}

bash_input() {
  jq -n --arg c "$1" --arg d "$2" '{tool_input:{command:$c}, cwd:$d}'
}

run_bash_hook() {
  bash_input "$2" "$3" | bash "$HOOKS/bash/$1"
}

run_env_hook() {
  bash_input "$3" "$4" | env "$2" bash "$HOOKS/bash/$1"
}

edit_input() {
  jq -n --arg p "$1" --arg o "$2" --arg n "$3" '{tool_input:{file_path:$p, old_string:$o, new_string:$n}}'
}

run_edit_hook() {
  edit_input "$2" "$3" "$4" | sh "$HOOKS/write/$1"
}

notebook_edit() {
  jq -n --arg p "$2" --arg s "$3" '{tool_input:{notebook_path:$p, new_source:$s}}' | sh "$HOOKS/write/$1"
}

rewrites() {
  label=$1
  want=$2
  shift 2
  set +e
  "$@" > "$TMP/out" 2>"$TMP/err"
  got=$?
  set -e
  [ "$got" -eq 0 ] || fail "$label (exit $got)"
  jq -r '.hookSpecificOutput.updatedInput.content // empty' "$TMP/out" | grep -F -- "$want" > /dev/null || fail "$label"
}

export SDLC_HOOK_SCOPE=all
export GIT_AUTHOR_NAME=check GIT_AUTHOR_EMAIL=check@example.com GIT_COMMITTER_NAME=check GIT_COMMITTER_EMAIL=check@example.com

AWS_KEY="AKIA$(printf 'Q%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16)"

FULL_INTENT='# Intent: pay
Author: Ada. Status: accepted by Bob.

## Problem
Ada cannot see the pay status.
## Proposed outcome
Ada sees the pay status on one page.
## Affected users and systems
Ada and the pay service.
## Constraints
The page stays under one request.
## Open questions
'

FULL_SPEC='# Spec: pay
From: intent.md (Ada). Status: ready for product owner review.
Skills applied: none.

## Requirements
Ada sees the pay status on one page.
## Design
The page is portal/src/ClaimStatus.tsx.
## How each constraint in the intent is met
The page makes one request.
## Open questions from the intent
## Areas of concern
'

SPEC='# Spec: pay
From: intent.md (Ada). Status: accepted by Bob.
Skills applied: none.

## Design

The page is portal/src/ClaimStatus.tsx.
The proof command is npm test.
'

GOOD_PLAN='# Plan: pay (from intent.md and spec.md)

## Files that change

- portal/src/ClaimStatus.tsx

## Order of work

1. The engineer adds the page. This step cites R1.

## Risks

- Break: The page loads slowly.
- Risky step: The API call.
- Set aside: A new API.

## Proof

- Command: npm test
- Pass shows: all tests pass.
'

GOOD_BANDS='metric: ci_test_failure_rate
baseline: rolling_30d
rules: western_electric
approved_runbooks: [rollback-deploy]
tiers:
  1sigma: { action: log }
  2sigma: { action: diagnose, tools: "Read,Grep" }
  3sigma: { action: propose, routes: [pull_request] }
'
