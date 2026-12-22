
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

NOI="$TMP/no-intent"
mkdir -p "$NOI/intent/node-22-ci"
git -C "$NOI" init -q -b node-22-ci && git -C "$NOI" commit -q --allow-empty -m init
expect_ask "A plan with no intent.md or spec.md skipped the intent with no question to the person" send "$HOOKS/write/check-plan.sh" "$NOI/intent/node-22-ci/plan.md" "$GOOD_PLAN"
noi_ts() { printf '%s' "$GOOD_PLAN" | jq -Rs --arg p "$NOI/intent/node-22-ci/plan.md" '{tool_input:{file_path:$p, content:.}}' | SDLC_HOOK_ENGINE=ts sh "$HOOKS/dispatch/write.sh"; }
expect_ask "The ts engine let a plan with no intent.md or spec.md skip the intent" noi_ts
printf '%s' "$GOOD_PLAN" > "$NOI/intent/node-22-ci/plan.md"
expect 0 "A second write of a plan that the person allowed was asked again" send "$HOOKS/write/check-plan.sh" "$NOI/intent/node-22-ci/plan.md" "$GOOD_PLAN"
expect 0 "The ts engine asked again for a plan that the person allowed" noi_ts
rm "$NOI/intent/node-22-ci/plan.md"
NOI_EXTRA=$(printf '%s' "$GOOD_PLAN" | sed 's/^## Risks$/## risks/')
expect_ask "A plan that the hook rewrites skipped the question" send "$HOOKS/write/check-plan.sh" "$NOI/intent/node-22-ci/plan.md" "$NOI_EXTRA"
jq -e '.hookSpecificOutput.updatedInput.content | contains("## Risks")' "$TMP/out" > /dev/null || fail "The question about a missing intent dropped the rewritten plan"
mkdir -p "$NOI/intent/node" && printf '%s' "$GOOD_PLAN" > "$NOI/intent/node/plan.md"
expect 0 "A stream plan of a parent plan with no intent was asked" send "$HOOKS/write/check-plan.sh" "$NOI/intent/node-22-ci/plan.md" "$GOOD_PLAN"
expect 0 "The ts engine asked for a stream plan of a parent plan with no intent" noi_ts
rm -r "$NOI/intent/node"
printf '# Intent\n' > "$NOI/intent/node-22-ci/intent.md"
git -C "$NOI" add -A && git -C "$NOI" commit -qm 'docs(intent): add node'
git -C "$NOI" update-ref refs/remotes/origin/main HEAD
expect_ask "A plan with an accepted intent.md and no spec.md skipped the spec with no question to the person" send "$HOOKS/write/check-plan.sh" "$NOI/intent/node-22-ci/plan.md" "$GOOD_PLAN"
grep -F 'this plan skips the spec.' "$TMP/out" > /dev/null || fail "The question about a missing spec.md does not name the spec"
expect_ask "The ts engine let a plan with an accepted intent.md and no spec.md skip the spec" noi_ts
grep -F 'this plan skips the spec.' "$TMP/out" > /dev/null || fail "The ts question about a missing spec.md does not name the spec"
printf '# Spec\n' > "$NOI/intent/node-22-ci/spec.md"
git -C "$NOI" add -A && git -C "$NOI" commit -qm 'docs(spec): add node'
git -C "$NOI" update-ref refs/remotes/origin/main HEAD
expect 0 "A plan with an accepted spec.md was asked" send "$HOOKS/write/check-plan.sh" "$NOI/intent/node-22-ci/plan.md" "$GOOD_PLAN"
expect 0 "The ts engine asked for a plan with an accepted spec.md" noi_ts
