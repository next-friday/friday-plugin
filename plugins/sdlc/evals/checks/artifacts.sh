
ART="$TMP/artifacts"
mkdir -p "$ART/intent/pay"

EMPTY_INTENT='# Intent: pay
Author: Ada. Status: draft.

## Problem

## Proposed outcome

## Affected users and systems

## Constraints
'
expect 2 "Empty intent was not blocked" send "$HOOKS/write/check-intent.sh" "$ART/intent/pay/intent.md" "$EMPTY_INTENT"
grep -F "These sections have no answer: Problem, Proposed outcome." "$TMP/err" > /dev/null || fail "Empty intent message missing"
grep -F "Retry: Make the fix, then write the file again one time." "$TMP/err" > /dev/null || fail "Block message has no retry limit"
git init -q -b other "$TMP/cwd-repo"
(cd "$TMP/cwd-repo" && expect 2 "Empty intent outside the session repository was not blocked" send "$HOOKS/write/check-intent.sh" "$ART/intent/pay/intent.md" "$EMPTY_INTENT")
grep -F "These sections have no answer:" "$TMP/err" > /dev/null || fail "A write outside any repository took the branch rule from the session repository"

RENAMED_INTENT='# Intent: pay
Author: Ada. Status: draft.

## Problem
Ada cannot see the pay status.
## Outcome
Ada sees the pay status on one page.
## Affected users and systems
Ada and the pay service.
## Constraints
The page stays under one request.
'
expect 2 "Intent with a renamed heading was not blocked" send "$HOOKS/write/check-intent.sh" "$ART/intent/pay/intent.md" "$RENAMED_INTENT"
grep -F "headings outside the template: ## Outcome." "$TMP/err" > /dev/null || fail "Block message does not name the renamed heading"
grep -F "do not ask the originator again" "$TMP/err" > /dev/null || fail "Block message sends the agent back to the originator"

BAD_STATUS_INTENT=$(printf '%s' "$RENAMED_INTENT" | sed -e 's/Status: draft\./Status: approved./' -e 's/^## Outcome$/## Proposed outcome/')
expect 2 "Intent with an unknown status was not blocked" send "$HOOKS/write/check-intent.sh" "$ART/intent/pay/intent.md" "$BAD_STATUS_INTENT"
grep -F "The status line is not in the template format: Author: Ada. Status: approved." "$TMP/err" > /dev/null || fail "Status block message does not show the line"

DECIDED_INTENT=$(printf '%s' "$BAD_STATUS_INTENT" | sed 's/Status: approved\./Status: Accepted by Bob./')
set +e
send "$HOOKS/write/check-intent.sh" "$ART/intent/pay/intent.md" "$DECIDED_INTENT" > "$TMP/out" 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "Intent accepted by a named product owner was blocked"
if [ -s "$TMP/out" ]; then
  jq -r '.hookSpecificOutput.updatedInput.content' "$TMP/out" > "$TMP/after.md"
else
  printf '%s' "$DECIDED_INTENT" > "$TMP/after.md"
fi
grep -F -x "Author: Ada. Status: Accepted by Bob." "$TMP/after.md" > /dev/null || fail "Intent hook reset a product owner decision"

REPO="$ART/repo"
mkdir -p "$REPO/intent/pay"
git -C "$REPO" init -q
expect 2 "Intent on the wrong branch was not blocked" send "$HOOKS/write/check-intent.sh" "$REPO/intent/pay/intent.md" "$FULL_INTENT"
grep -F "live on the branch pay. The current branch is" "$TMP/err" > /dev/null || fail "Branch name message missing"
grep -F 'Run `git switch -c pay`.' "$TMP/err" > /dev/null || fail "Branch message does not give the command"
git -C "$REPO" checkout -q -b pay
expect 0 "Intent on the slug branch was blocked" send "$HOOKS/write/check-intent.sh" "$REPO/intent/pay/intent.md" "$FULL_INTENT"

expect 2 "A ./ path got an empty intent through" send "$HOOKS/write/check-intent.sh" "$REPO/intent/pay/./intent.md" "$(printf '# Intent: pay\nAuthor: Ada. Status: draft.\n\n## Problem\n## Proposed outcome\n## Affected users and systems\n## Constraints\n')"
expect 2 "TBD answers got an intent through" send "$HOOKS/write/check-intent.sh" "$REPO/intent/pay/intent.md" "$(printf '# Intent: pay\nAuthor: Ada. Status: draft.\n\n## Problem\nTBD.\n## Proposed outcome\n- TBD\n## Affected users and systems\nN/A\n## Constraints\n-\n')"
for answer in '[TBD]' '(TBD)' 'TBD later' 'TODO: ask' '- Owner: TBD' 'Pending.' 'N/A for now' 't.b.d.' '==='; do
  expect 2 "The answer $answer got an intent through" send "$HOOKS/write/check-intent.sh" "$REPO/intent/pay/intent.md" "$(printf '# Intent: pay\nAuthor: Ada. Status: draft.\n\n## Problem\n%s\n## Proposed outcome\nAda sees the pay status.\n## Affected users and systems\nAda.\n## Constraints\nOne request.\n' "$answer")"
done
expect 0 "An answer that starts with NA was read as a placeholder" send "$HOOKS/write/check-intent.sh" "$REPO/intent/pay/intent.md" "$(printf '# Intent: pay\nAuthor: Ada. Status: draft.\n\n## Problem\nNA region users cannot pay.\n## Proposed outcome\nAda sees the pay status.\n## Affected users and systems\nAda.\n## Constraints\nOne request.\n')"

mkdir -p "$ART/multi/intent/pay"
git -C "$ART/multi" init -q
git -C "$ART/multi" symbolic-ref HEAD refs/heads/pay
printf '%s' "$FULL_INTENT" > "$ART/multi/intent/pay/intent.md"
set +e
jq -n --arg p "$ART/multi/intent/pay/intent.md" '{tool_input:{file_path:$p, edits:[{old_string:"Ada cannot see the pay status.\n", new_string:""}, {old_string:"Ada sees the pay status on one page.\n", new_string:""}]}}' | sh "$HOOKS/write/check-intent.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 2 ] || fail "A MultiEdit that empties intent answers was not blocked"

printf '%s' "$FULL_INTENT" > "$ART/multi/intent/pay/intent.md"
set +e
jq -n --arg p "$ART/multi/intent/pay/intent.md" '{tool_input:{file_path:$p, old_string:"Ada", new_string:"Ada Ada", replace_all:true}}' | sh "$HOOKS/write/check-intent.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "A replace_all edit whose new text holds the old text did not finish (exit $code)"

perl -e 'print " " x 2000000' > "$ART/big.txt"
set +e
jq -n --arg p "$ART/multi/intent/pay/intent.md" --rawfile n "$ART/big.txt" '{tool_input:{file_path:$p, old_string:"Ada cannot see the pay status.", new_string:$n}}' | sh "$HOOKS/write/check-intent.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 2 ] || fail "A 2 MB edit that empties an intent answer was not blocked (exit $code)"

printf '%s' "$FULL_INTENT" > "$ART/intent/pay/intent.md"
expect 0 "Accepted intent blocked spec.md" send "$HOOKS/write/check-spec.sh" "$ART/intent/pay/spec.md" "$FULL_SPEC"
expect 2 "Spec with empty Requirements and Design was not blocked" send "$HOOKS/write/check-spec.sh" "$ART/intent/pay/spec.md" "$(printf '%s\n' '# Spec: pay' 'From: intent.md (Ada). Status: ready for product owner review.')"
grep -F "These sections have no answer: Requirements, Design." "$TMP/err" > /dev/null || fail "Spec sections message missing"
expect 0 "An intent outside git blocked spec.md" send "$HOOKS/write/check-spec.sh" "$ART/intent/pay/spec.md" "$FULL_SPEC"

expect 2 "A spec with a placeholder Skills applied line was not blocked" send "$HOOKS/write/check-spec.sh" "$ART/intent/pay/spec.md" "$(printf '%s' "$FULL_SPEC" | sed 's/^Skills applied: none\./Skills applied: <list>./')"
expect 2 "A spec with an empty Skills applied line was not blocked" send "$HOOKS/write/check-spec.sh" "$ART/intent/pay/spec.md" "$(printf '%s' "$FULL_SPEC" | sed 's/^Skills applied: none\./Skills applied:/')"
expect 0 "A spec with no status line was blocked" send "$HOOKS/write/check-spec.sh" "$ART/intent/pay/spec.md" "$(printf '%s' "$FULL_SPEC" | sed 's/ Status: ready for product owner review\.//')"
mkdir -p "$ART/intent/nointent"
expect 2 "A spec without intent.md was not blocked" send "$HOOKS/write/check-spec.sh" "$ART/intent/nointent/spec.md" "$FULL_SPEC"
expect 2 "A spec with Skills applied: TBD was not blocked" send "$HOOKS/write/check-spec.sh" "$ART/intent/pay/spec.md" "$(printf '%s' "$FULL_SPEC" | sed 's/^Skills applied: none\./Skills applied: TBD./')"
cp "$ART/intent/pay/intent.md" "$ART/intent-backup.md"
perl -i -pe 's/^(Author: [^.]*?)\. Status:/$1 Status:/' "$ART/intent/pay/intent.md"
expect 0 "An intent that check-intent.sh accepts did not unlock the spec" send "$HOOKS/write/check-spec.sh" "$ART/intent/pay/spec.md" "$FULL_SPEC"
cp "$ART/intent-backup.md" "$ART/intent/pay/intent.md"

MG="$ART/merge"
git init -q -b main "$MG"
git -C "$MG" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "chore(repo): init"
git -C "$MG" update-ref refs/remotes/origin/main HEAD
git -C "$MG" switch -q -c pay
mkdir -p "$MG/intent/pay"
printf '%s' "$FULL_INTENT" > "$MG/intent/pay/intent.md"
git -C "$MG" add -A && git -C "$MG" -c user.name=t -c user.email=t@t commit -q -m "docs(intent): add pay"
expect 2 "An intent off the default branch did not block spec.md" send "$HOOKS/write/check-spec.sh" "$MG/intent/pay/spec.md" "$FULL_SPEC"
grep -F "intent/pay/intent.md is not on the default branch (remotes/origin/main). A merge of its pull request by the product owner accepts intent.md." "$TMP/err" > /dev/null || fail "Spec merge block message missing"
expect 2 "A draft intent off the default branch did not block plan.md" send "$HOOKS/write/check-plan.sh" "$MG/intent/pay/plan.md" "$GOOD_PLAN"
grep -F "intent/pay/intent.md is not on the default branch" "$TMP/err" > /dev/null || fail "Plan intent merge block message missing"
git -C "$MG" update-ref refs/remotes/origin/main HEAD
expect 0 "A merged intent blocked spec.md" send "$HOOKS/write/check-spec.sh" "$MG/intent/pay/spec.md" "$FULL_SPEC"
printf '%s' "$FULL_SPEC" > "$MG/intent/pay/spec.md"
git -C "$MG" add -A && git -C "$MG" -c user.name=t -c user.email=t@t commit -q -m "docs(spec): add pay"
expect 2 "A spec off the default branch did not block plan.md" send "$HOOKS/write/check-plan.sh" "$MG/intent/pay/plan.md" "$GOOD_PLAN"
grep -F "intent/pay/spec.md is not on the default branch" "$TMP/err" > /dev/null || fail "Plan spec merge block message missing"
git -C "$MG" update-ref refs/remotes/origin/main HEAD
set +e
send "$HOOKS/write/check-plan.sh" "$MG/intent/pay/plan.md" "$GOOD_PLAN" > /dev/null 2>"$TMP/err"
set -e
grep -F "not on the default branch" "$TMP/err" > /dev/null && fail "A merged spec still blocked plan.md"

printf '%s' "$SPEC" > "$ART/intent/pay/spec.md"
BAD_PLAN='# Plan: pay (from intent.md and spec.md)

## Files that change

- portal/src/ClaimStatus.tsx

## Order of work

1. The engineer adds the page.

## Risks

## Proof

npm test covers the page.
'
expect 2 "Plan with empty Risks was not blocked" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$BAD_PLAN"
grep -F "These sections have no answer: Risks." "$TMP/err" > /dev/null || fail "Plan Risks message missing"

expect 0 "Plan with Risks and Proof was blocked" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$GOOD_PLAN"
for proof in '- Command: npm test' 'npm test covers the four claim states.'; do
  FREE_PLAN=$(printf '%s' "$GOOD_PLAN" | PROOF="$proof" awk '/^## Proof/ { print; print ""; print ENVIRON["PROOF"]; skip = 1; next } skip { next } { print }')
  expect 0 "A free-text Proof was blocked: $proof" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$FREE_PLAN"
done
NO_PROOF_PLAN=$(printf '%s' "$GOOD_PLAN" | awk '/^## Proof/ { print; skip = 1; next } skip { next } { print }')
expect 2 "A plan with an empty Proof was not blocked" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$NO_PROOF_PLAN"
grep -F "These sections have no answer: Proof." "$TMP/err" > /dev/null || fail "Plan Proof message missing"

FIDELITY_RISK='- Break: The page loads slowly when the status API returns a long list of claims for one user and the page renders every row at once.'
FIDELITY_PLAN='# Plan: pay (from intent.md and spec.md)

## Files that change

- portal/src/ClaimStatus.tsx (status view ✓) — the status page.

## Order of work

1. The engineer runs `npm test -- --grep "a; b" && make check; echo done`.

## Risks

'"$FIDELITY_RISK"'

## Proof

- Command: npm test
- Pass shows: all tests pass.
- Cost: `AI_TEST_KEY`, 58 calls in one run, at most 3 runs, at most 6 US dollars.
'
set +e
send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$FIDELITY_PLAN" > "$TMP/out" 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "Plan with non-ASCII text, a semicolon, or a long line was blocked"
if [ -s "$TMP/out" ]; then
  jq -r '.hookSpecificOutput.updatedInput.content' "$TMP/out" > "$TMP/after.md"
else
  printf '%s' "$FIDELITY_PLAN" > "$TMP/after.md"
fi
grep -F -x -- '- portal/src/ClaimStatus.tsx (status view ✓) — the status page.' "$TMP/after.md" > /dev/null || fail "Plan hook changed a file line"
grep -F -x -- '1. The engineer runs `npm test -- --grep "a; b" && make check; echo done`.' "$TMP/after.md" > /dev/null || fail "Plan hook changed a command"
grep -F -x -- '- Cost: `AI_TEST_KEY`, 58 calls in one run, at most 3 runs, at most 6 US dollars.' "$TMP/after.md" > /dev/null || fail "Plan hook changed the Cost line"
grep -F -x -- "$FIDELITY_RISK" "$TMP/after.md" > /dev/null || fail "Plan hook wrapped a long line"

expect 2 "A plan without Order of work was not blocked" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$(printf '%s' "$GOOD_PLAN" | awk '/^## Order of work/ { skip = 1; next } /^## / { skip = 0 } !skip')"
expect 2 "An Order of work with only bullets was not blocked" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$(printf '%s' "$GOOD_PLAN" | sed 's/^1\. /- /')"
grep -F "Order of work has no numbered step" "$TMP/err" > /dev/null || fail "Order of work message missing"
expect 2 "An Order of work with a bare number was not blocked" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$(printf '%s' "$GOOD_PLAN" | sed 's/^1\. .*/Do the work./')"
expect 0 "An Order of work with a 1) step was blocked" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$(printf '%s' "$GOOD_PLAN" | sed 's/^1\. /1) /')"
expect 0 "An Order of work with the number and the text on two lines was blocked" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$(printf '%s' "$GOOD_PLAN" | sed 's/^1\. \(.*\)/1.\
\1/')"
expect 2 "An Order of work with a lone number and no text was blocked as complete" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$(printf '%s' "$GOOD_PLAN" | sed 's/^1\. .*/1./')"
for proof in '- **Command**: npm test
- **Pass shows**: all tests pass.' '- command: npm test
- pass shows: all tests pass.'; do
  expect 0 "A Proof in another label style was blocked: $proof" send "$HOOKS/write/check-plan.sh" "$ART/intent/pay/plan.md" "$(printf '%s' "$GOOD_PLAN" | PROOF="$proof" awk '/^## Proof/ { print; print ""; print ENVIRON["PROOF"]; skip = 1; next } skip { next } { print }')"
done

expect 0 "Good bands.yaml was blocked" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$GOOD_BANDS"
expect 2 "bands.yaml with a 2sigma tier that proposes was not blocked" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s' "$GOOD_BANDS" | sed 's/action: diagnose/action: propose/')"
grep -F "the diagnose action on 2sigma" "$TMP/err" > /dev/null || fail "Bands action message missing"
expect 2 "bands.yaml without 3sigma was not blocked" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s' "$GOOD_BANDS" | grep -v 3sigma)"
expect 2 "A commented-out tier satisfied bands.yaml" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s' "$GOOD_BANDS" | sed 's/^  3sigma/  # 3sigma/')"
expect 0 "A multi-line bands.yaml was blocked" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf 'metric: ci_test_failure_rate\nbaseline: rolling_30d\nrules: western_electric\napproved_runbooks: [rollback-deploy]\ntiers:\n  1sigma:\n    action: log\n  2sigma:\n    action: diagnose\n    tools: Read\n  3sigma:\n    action: propose\n    routes: [pull_request]\n')"
expect 2 "A note that names a tier and an action did not satisfy bands.yaml" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf 'metric: ci_test_failure_rate\nbaseline: rolling_30d\nrules: western_electric\napproved_runbooks: [rollback-deploy]\ntiers:\n  notes: "see 1sigma: action: log"\n  2sigma:\n    action: diagnose\n    tools: Read\n  3sigma:\n    action: propose\n    routes: [pull_request]\n')"
grep -F "1sigma" "$TMP/err" > /dev/null || fail "Bands bypass message does not name the missing tier"
expect 2 "bands.yaml without a metric was accepted" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s' "$GOOD_BANDS" | grep -v '^metric:')"
expect 2 "bands.yaml with a 2sigma tier without tools was accepted" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s' "$GOOD_BANDS" | sed 's/, tools: "Read,Grep"//')"
expect 2 "bands.yaml with a 3sigma tier without routes was accepted" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s' "$GOOD_BANDS" | sed 's/, routes: \[pull_request\]//')"
expect 2 "A multi-line bands.yaml with a wrong action was not blocked" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf 'metric: ci_test_failure_rate\nbaseline: rolling_30d\nrules: western_electric\ntiers:\n  1sigma:\n    action: log\n  2sigma:\n    action: propose\n  3sigma:\n    action: propose\n')"
expect 0 "bands.yaml with a window and a sigma was blocked" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s\nwindow: 30d\nsigma: 2\n' "$GOOD_BANDS")"
expect 2 "bands.yaml with a bad sigma value was accepted" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s\nwindow: 30d\nsigma: high\n' "$GOOD_BANDS")"
grep -F "bands.yaml has invalid values for sigma." "$TMP/err" > /dev/null || fail "Bands sigma message missing"
expect 2 "bands.yaml with a bad window value was accepted" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s\nwindow: forever\nsigma: 2\n' "$GOOD_BANDS")"
expect 0 "bands.yaml with a similar rule set was blocked" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s' "$GOOD_BANDS" | sed 's/^rules: western_electric/rules: guesswork/')"

expect 2 "A bands.yaml with unscoped Write in 2sigma.tools was accepted" send "$HOOKS/write/check-bands.sh" "$REPO/bands.yaml" "$(printf '%s' "$GOOD_BANDS" | sed 's/tools: "Read,Grep"/tools: "Read,Write"/')"
printf '%s' "$GOOD_BANDS" > "$REPO/bands.yaml"
git -C "$REPO" add bands.yaml && git -C "$REPO" commit -q -m "chore(bands): add bands"
expect 0 "An approved runbook was blocked" run_bash_hook check-runbook.sh 'runbook:rollback-deploy' "$REPO"
expect 0 "An approved runbook path was blocked" run_bash_hook check-runbook.sh './runbooks/rollback-deploy.sh' "$REPO"
expect 2 "An unapproved runbook was not blocked" run_bash_hook check-runbook.sh 'runbook:restart-service' "$REPO"
grep -F "restart-service is named as a runbook" "$TMP/err" > /dev/null || fail "Runbook message missing"
expect 2 "An unapproved runbook path was not blocked" run_bash_hook check-runbook.sh 'bash runbooks/restart-service.sh' "$REPO"
expect 2 "A quoted runbook path bypassed check-runbook" run_bash_hook check-runbook.sh "bash 'runbooks/restart-service.sh'" "$REPO"
expect 2 "A nested runbook path bypassed check-runbook" run_bash_hook check-runbook.sh 'bash runbooks/sub/restart-service.sh' "$REPO"
mkdir -p "$REPO/runbooks"
expect 2 "cd runbooks && ./unapproved bypassed check-runbook" run_bash_hook check-runbook.sh 'cd runbooks && ./restart-service.sh' "$REPO"
expect 0 "A command that names no runbook was blocked" run_bash_hook check-runbook.sh 'echo runbook guide' "$REPO"
printf 'metric: ci_test_failure_rate\napproved_runbooks:\n  - rollback-deploy\n' > "$REPO/bands.yaml"
git -C "$REPO" add bands.yaml && git -C "$REPO" commit -q -m "chore(bands): use a block list"
expect 0 "A runbook on a block-style approved list was blocked" run_bash_hook check-runbook.sh 'runbook:rollback-deploy' "$REPO"
RBG="$TMP/rb-committed"
mkdir -p "$RBG"
git init -q -b main "$RBG"
printf '%s' "$GOOD_BANDS" > "$RBG/bands.yaml"
git -C "$RBG" add bands.yaml && git -C "$RBG" commit -q -m "chore(bands): add bands"
printf 'metric: ci_test_failure_rate\napproved_runbooks: [rollback-deploy, restart-service]\n' > "$RBG/bands.yaml"
expect 2 "An uncommitted bands.yaml edit self-approved a runbook" run_bash_hook check-runbook.sh 'runbook:restart-service' "$RBG"

mkdir -p "$ART/incidents"
VALID_INCIDENT=$(printf '# Lessons: INC-42\n\n## What happened\n\nThe pay service failed.\n\n## Diagnosis\n\nA bad deploy.\n\n## Go and action\n\nAda said go at 09:00. The action was a rollback.\n\n## Result\n\nThe metric is inside its band.\n\n## Follow-up\n\nAdd a check.\n')
set +e
send "$HOOKS/write/check-incident.sh" "$ART/incidents/inc-42.md" "$VALID_INCIDENT" > "$TMP/out" 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "A valid incident file was blocked"
[ ! -s "$TMP/out" ] || fail "A valid incident file was rewritten"
expect 2 "An incident file with a placeholder name was not blocked" send "$HOOKS/write/check-incident.sh" "$ART/incidents/inc-43.md" "$(printf '# Lessons: <record ID>\n\n## What happened\n\nNothing.\n')"
grep -F "has no name in its first line" "$TMP/err" > /dev/null || fail "Incident name message missing"

for sf_engine in bash ts; do
  SF="$TMP/small-$sf_engine"
  SFP="$SF/intent/fix-label"
  mkdir -p "$SFP" "$SF/src"
  git -C "$SF" init -q -b fix-label
  printf 'a\n' > "$SF/src/label.js"
  git -C "$SF" add -A && git -C "$SF" commit -qm 'chore(eval): seed'
  git -C "$SF" update-ref refs/remotes/origin/main HEAD
  sf_run() { jq -nc --arg c "$1" --arg d "$SF" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' | SDLC_HOOK_ENGINE=$sf_engine bash "$HOOKS/dispatch/bash.sh"; }
  sf_write() { jq -nc --arg p "$SFP/plan.md" --arg c "$(cat "$SFP/plan.md")" '{tool_name:"Write",tool_input:{file_path:$p,content:$c}}' | SDLC_HOOK_ENGINE=$sf_engine sh "$HOOKS/dispatch/write.sh"; }
  sf_plan() { printf '%s' "$GOOD_PLAN" | SF_TITLE="$1" SF_PATH="$2" perl -pe 's|^# Plan: .*|# Plan: $ENV{SF_TITLE}|; s|- portal/src/ClaimStatus.tsx|- $ENV{SF_PATH}|' > "$SFP/plan.md"; }
  SF_COMMIT='git add intent && git commit -m "docs(plan): add label fix"'

  sf_plan 'fix label' src/label.js
  expect 2 "$sf_engine: an agent skipped the spec with no small bug fix title" sf_write
  expect 2 "$sf_engine: an agent committed a plan with no spec and no small bug fix title" sf_run "$SF_COMMIT"
  for sf_path in db/migrations/001_label.js src/label.sql src/paymentStatus.js src/refund/label.js 'app/(auth)/label.js' src/userRoles.js src/privacy/label.js src/account/deleteUser.js '(db/label.sql)' '**db/label.sql**' db/label.sql:12 '[label](db/label.prisma)'; do
    sf_plan 'fix label (small bug fix)' "$sf_path"
    for sf_way in sf_write 'sf_run "$SF_COMMIT"'; do
      expect 2 "$sf_engine: a small bug fix changed $sf_path with no spec" eval "$sf_way"
      grep -F "needs an accepted spec.md: $sf_path" "$TMP/err" > /dev/null || fail "$sf_engine: the block does not name $sf_path"
    done
  done
  for sf_path in src/label.js src/authors.js docs/payments.md; do
    sf_plan 'fix label (small bug fix)' "$sf_path"
    expect 0 "$sf_engine: a write of a small bug fix plan for $sf_path was blocked" sf_write
    expect_ask "$sf_engine: a small bug fix plan for $sf_path was committed with no question" sf_run "$SF_COMMIT"
  done
  mkdir -p "$SF/intent/fix" && printf '# Intent\n' > "$SF/intent/fix/intent.md" && printf '# Spec\n' > "$SF/intent/fix/spec.md"
  git -C "$SF" add intent/fix && git -C "$SF" commit -qm 'docs(spec): add fix'
  git -C "$SF" update-ref refs/remotes/origin/main HEAD
  sf_plan 'fix label (small bug fix)' src/label.js
  expect_ask "$sf_engine: the spec of another change approved a small bug fix" sf_run "$SF_COMMIT"
  sf_plan 'fix label (small bug fix)' src/label.sql
  for sf_way in sf_write 'sf_run "$SF_COMMIT"'; do
    expect 2 "$sf_engine: the spec of another change let a small bug fix change a database file" eval "$sf_way"
  done
  printf '# Intent\n' > "$SFP/intent.md"
  sf_plan 'fix label (small bug fix)' src/label.js
  expect 2 "$sf_engine: a small bug fix passed an intent.md that nobody merged" sf_run "$SF_COMMIT"
  rm "$SFP/intent.md"

  sf_plan 'fix label (small bug fix)' src/label.js
  git -C "$SF" add intent && git -C "$SF" commit -qm 'docs(plan): add label fix'
  printf 'b\n' > "$SF/src/label.js"
  expect 0 "$sf_engine: the code of an approved small bug fix was blocked" sf_run 'git add src && git commit -m "refactor(ui): move label"'
  printf 'x\n' > "$SF/src/other.js"
  expect 2 "$sf_engine: a path outside the plan was committed" sf_run 'git add src/other.js && git commit -m "fix(ui): repair other"'
  grep -F 'on the same screen or in the same flow, add the path' "$TMP/err" > /dev/null || fail "$sf_engine: the block asks the engineer about a bug in the same flow"
  rm "$SF/src/other.js"
  sf_plan 'fix label' db/migrations/001_label.js
  for sf_way in sf_write 'sf_run "$SF_COMMIT"'; do
    expect 2 "$sf_engine: an approved small bug fix added a migration with no spec" eval "$sf_way"
  done
  mkdir -p "$TMP/keep-$sf_engine" && cp "$SFP/plan.md" "$TMP/keep-$sf_engine/plan.md"
  git -C "$SF" checkout -q -- intent
  printf '# Intent\n' > "$SFP/intent.md" && printf '# Spec\n' > "$SFP/spec.md"
  git -C "$SF" add intent && git -C "$SF" commit -qm 'docs(spec): add label'
  git -C "$SF" update-ref refs/remotes/origin/main HEAD
  cp "$TMP/keep-$sf_engine/plan.md" "$SFP/plan.md"
  for sf_way in sf_write 'sf_run "$SF_COMMIT"'; do
    expect 0 "$sf_engine: a small bug fix with an accepted spec.md stayed blocked" eval "$sf_way"
  done
done

for sk_engine in bash ts; do
  SK="$TMP/skip-$sk_engine"
  SKP="$SK/intent/node-22-ci"
  mkdir -p "$SKP" "$SK/src"
  git -C "$SK" init -q -b node-22-ci
  printf 'a\n' > "$SK/src/a.js"
  git -C "$SK" add -A && git -C "$SK" commit -qm 'chore(eval): seed'
  git -C "$SK" update-ref refs/remotes/origin/main HEAD
  sk_run() { jq -nc --arg c "$1" --arg d "$SK" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' | SDLC_HOOK_ENGINE=$sk_engine bash "$HOOKS/dispatch/bash.sh"; }
  sk_save() { git -C "$SK" add -A && git -C "$SK" commit -qm "$1" && git -C "$SK" update-ref refs/remotes/origin/main HEAD; }
  SK_PLAN='git add intent && git commit -m "docs(plan): add node"'

  printf '%s' "$GOOD_PLAN" | perl -pe 's|- portal/src/ClaimStatus.tsx|- src/a.js\n- src/a.test.js|' > "$SKP/plan.md"
  sk_write() { jq -nc --arg p "$SKP/plan.md" --arg c "$GOOD_PLAN" '{tool_name:"Write",tool_input:{file_path:$p,content:$c}}' | SDLC_HOOK_ENGINE=$sk_engine sh "$HOOKS/dispatch/write.sh"; }
  for sk_way in 'sk_run "$SK_PLAN"' sk_write; do
    expect 2 "$sk_engine: a plan with no intent.md passed" eval "$sk_way"
    grep -F 'has no intent.md and no spec.md' "$TMP/err" > /dev/null || fail "$sk_engine: the block does not name the intent"
  done
  mkdir -p "$SK/intent/node" && printf '%s' "$GOOD_PLAN" > "$SK/intent/node/plan.md"
  git -C "$SK" add intent/node && git -C "$SK" commit -qm 'docs(plan): add parent'
  expect 0 "$sk_engine: a stream plan was blocked" sk_run "$SK_PLAN"
  git -C "$SK" reset -q --hard refs/remotes/origin/main
  mkdir -p "$SKP"

  printf '# Intent\n' > "$SKP/intent.md"
  printf '%s' "$GOOD_PLAN" | perl -pe 's|- portal/src/ClaimStatus.tsx|- src/a.js\n- src/a.test.js|' > "$SKP/plan.md"
  expect 2 "$sk_engine: a plan with an intent.md that nobody merged was committed" sk_run "$SK_PLAN"
  git -C "$SK" add intent/node-22-ci/intent.md && git -C "$SK" commit -qm 'docs(intent): add node'
  git -C "$SK" update-ref refs/remotes/origin/main HEAD
  for sk_way in 'sk_run "$SK_PLAN"' sk_write; do
    expect 2 "$sk_engine: a plan with no spec.md passed" eval "$sk_way"
    grep -F 'has no spec.md. The order is' "$TMP/err" > /dev/null || fail "$sk_engine: the block does not name the spec"
  done
  printf '# Spec\n' > "$SKP/spec.md"
  git -C "$SK" add intent/node-22-ci/spec.md && git -C "$SK" commit -qm 'docs(spec): add node'
  git -C "$SK" update-ref refs/remotes/origin/main HEAD
  expect 0 "$sk_engine: a plan with an accepted spec.md was blocked" sk_run "$SK_PLAN"
  expect 0 "$sk_engine: a write of a plan with an accepted spec.md was blocked" sk_write
  mkdir -p "$SK/intent/other" && printf '# Spec\n' > "$SK/intent/other/spec.md"
  expect 2 "$sk_engine: a spec with no intent.md was committed" sk_run 'git add intent/other && git commit -m "docs(spec): add other"'
  rm -r "$SK/intent/other"
  sk_save 'docs(plan): add node'

  printf 'b\n' > "$SK/src/a.js"
  SK_FIX='git add src && git commit -m "fix(ci): repair node"'
  expect_ask "$sk_engine: a first fix with no test passed with no question" sk_run "$SK_FIX"
  expect 0 "$sk_engine: a feature commit was blocked" sk_run 'git add src && git commit -m "feat(ci): add node"'
  git -C "$SK" commit -qam 'fix(ci): repair node'
  printf 'c\n' > "$SK/src/a.js"
  expect 0 "$sk_engine: a second fix was blocked" sk_run "$SK_FIX"
  git -C "$SK" reset -q --hard refs/remotes/origin/main
  printf 't\n' > "$SK/src/a.test.js"
  git -C "$SK" add -A && git -C "$SK" commit -qm 'test(ci): add failing test'
  printf 'b\n' > "$SK/src/a.js"
  expect 0 "$sk_engine: a fix after its failing test was blocked" sk_run "$SK_FIX"
done
