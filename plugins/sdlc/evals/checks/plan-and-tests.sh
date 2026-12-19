
PT="$TMP/plan-tests"
mkdir -p "$PT/src" "$PT/tests" "$PT/intent/pay"
git -C "$PT" init -q
git -C "$PT" symbolic-ref HEAD refs/heads/pay
pt_commit() { git -C "$PT" add -A && git -C "$PT" commit -q -m "$1"; }

printf '%s' "$FULL_INTENT" > "$PT/intent/pay/intent.md"
printf '%s' "$SPEC" > "$PT/intent/pay/spec.md"
printf '%s' "$GOOD_PLAN" | perl -pe 's|- portal/src/ClaimStatus.tsx|- src/app.ts\n- tests/listed.test.ts|' > "$PT/intent/pay/plan.md"
printf 'old\n' > "$PT/tests/app.test.ts"
printf 'old\n' > "$PT/tests/listed.test.ts"
printf 'old\n' > "$PT/src/app.ts"
pt_commit base

expect 2 "Code was written before the plan was accepted" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'
grep -F "code waits for the plan" "$TMP/err" > /dev/null || fail "Plan-first message missing"
expect 2 "Code in a new folder was written before the plan was accepted" send "$HOOKS/write/check-plan-first.sh" "$PT/src/new/deep.ts" 'new'
expect 0 "A write under intent/pay/ was blocked before the plan was accepted" send "$HOOKS/write/check-plan-first.sh" "$PT/intent/pay/notes.md" 'x'

printf '\nAccepted by: Ada.\n' >> "$PT/intent/pay/plan.md"
expect 2 "An uncommitted Accepted by line opened the plan gate" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'
pt_commit accept
expect 0 "Code was blocked after the plan was accepted" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'

expect 2 "An edit to a committed test outside the plan was not blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/app.test.ts" 'new'
grep -F "tests/app.test.ts is a committed test" "$TMP/err" > /dev/null || fail "Test edit message missing"
expect 0 "An edit to a test the accepted plan lists was blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/listed.test.ts" 'new'
expect 0 "A new test file was blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/new.test.ts" 'new'
expect 0 "An edit to product code was blocked by the test hook" send "$HOOKS/write/check-test-edit.sh" "$PT/src/app.ts" 'new'
printf 'new\n' > "$PT/tests/listed.test.ts"
pt_commit "test(app): edit listed test"
expect 2 "A test committed after the acceptance was not frozen" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/listed.test.ts" 'again'

set +e
printf '%s' 'new' | jq -Rs '{tool_input:{file_path:"tests/app.test.ts", content:.}}' | (cd / && CLAUDE_PROJECT_DIR=$PT sh "$HOOKS/write/check-test-edit.sh") > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 2 ] || fail "A relative test path without cwd resolved outside the project"

if [ "$(git -C "$PT" config --bool core.ignorecase)" = true ]; then
  expect 2 "Upper case got an edit to a committed test through" send "$HOOKS/write/check-test-edit.sh" "$PT/TESTS/APP.TEST.TS" 'new'
fi

mkdir -p "$PT/cypress/e2e" "$PT/api/spec" "$PT/web/specs" "$PT/Tests"
printf 'old\n' > "$PT/cypress/e2e/login.cy.ts"
printf 'old\n' > "$PT/conftest.py"
printf 'openapi: 3.0.0\n' > "$PT/api/spec/openapi.yaml"
printf 'openapi: 3.0.0\n' > "$PT/api/openapi.spec.yaml"
printf 'old\n' > "$PT/tests.py"
printf 'old\n' > "$PT/app_tests.py"
printf 'old\n' > "$PT/web/specs/pay.ts"
printf 'v1\n' > "$PT/Tests/UnitHelper.cs"
pt_commit "more tests"
expect 2 "An edit to a committed Cypress test was not blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/cypress/e2e/login.cy.ts" 'new'
expect 2 "An edit to a committed conftest.py was not blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/conftest.py" 'new'
expect 0 "An OpenAPI file under api/spec/ was treated as a test" send "$HOOKS/write/check-test-edit.sh" "$PT/api/spec/openapi.yaml" 'openapi: 3.1.0'
expect 0 "An OpenAPI spec file was treated as a test" send "$HOOKS/write/check-test-edit.sh" "$PT/api/openapi.spec.yaml" 'x'
expect 2 "An edit to a committed tests.py was not blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/tests.py" 'new'
expect 2 "An edit to a committed *_tests file was not blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/app_tests.py" 'new'
expect 2 "An edit to a committed file under specs/ was not blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/web/specs/pay.ts" 'new'
expect 2 "A committed test under Tests/ was edited" send "$HOOKS/write/check-test-edit.sh" "$PT/Tests/UnitHelper.cs" 'x'

for name in OrderIT.java PayTest.cs PayTests.kt PayTest.cpp; do
  printf 'old\n' > "$PT/src/$name"
done
printf 'old\n' > "$PT/src/Audit.java"
pt_commit "named tests"
send_ts() { printf '%s' "$2" | jq -Rs --arg p "$1" '{tool_input:{file_path:$p, content:.}}' | env SDLC_HOOK_ENGINE=ts node "$HOOKS/dispatch/run.ts" write; }
for name in OrderIT.java PayTest.cs PayTests.kt PayTest.cpp; do
  expect 2 "An edit to a committed $name was not blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/src/$name" 'new'
  expect 2 "The TypeScript engine let an edit to a committed $name through" send_ts "$PT/src/$name" 'new'
done
expect 0 "Audit.java was treated as a test" send "$HOOKS/write/check-test-edit.sh" "$PT/src/Audit.java" 'new'
expect 2 "The TypeScript engine let an edit to a committed conftest.py through" send_ts "$PT/conftest.py" 'new'
expect 0 "The TypeScript engine treated an OpenAPI spec file as a test" send_ts "$PT/api/openapi.spec.yaml" 'x'

ln -s tests "$PT/tlink"
expect 2 "A directory symlink got an edit to a committed test through" send "$HOOKS/write/check-test-edit.sh" "$PT/tlink/app.test.ts" 'new'
rm "$PT/tlink"

git -C "$PT" checkout -q --detach
expect 2 "A detached HEAD got an edit to a committed test through" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/app.test.ts" 'new'
expect 2 "A detached HEAD got code past the plan gate" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'
git -C "$PT" switch -q pay

git -C "$PT" switch -q -c pay2
mkdir -p "$PT/intent/pay2"
printf '%s' "$SPEC" > "$PT/intent/pay2/spec.md"
pt_commit "pay2 spec"
expect 2 "A script under intent/pay2/ got past the plan gate" send "$HOOKS/write/check-plan-first.sh" "$PT/intent/pay2/run.sh" 'x'
expect 0 "A note under intent/pay2/ was blocked before the plan" send "$HOOKS/write/check-plan-first.sh" "$PT/intent/pay2/notes.md" 'x'

git -C "$PT" switch -q -c pay3
mkdir -p "$PT/intent/pay3"
printf '# Plan: pay3\n' > "$PT/intent/pay3/plan.md"
expect 2 "A plan with no spec and no Accepted by line let code through" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'
rm -r "$PT/intent/pay3"
git -C "$PT" switch -q pay2

git -C "$PT" switch -q -c inc-1
mkdir -p "$PT/incidents"
printf '# Lessons\n' > "$PT/incidents/inc-1.md"
pt_commit "lessons"
expect 2 "An incident fix edited a committed test" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/app.test.ts" 'new'
mkdir -p "$PT/intent/inc-1"
printf '%s' "$GOOD_PLAN" | perl -pe 's|- portal/src/ClaimStatus.tsx|- tests/app.test.ts|' > "$PT/intent/inc-1/plan.md"
printf '\nAccepted by: Ada.\n' >> "$PT/intent/inc-1/plan.md"
pt_commit "inc-1 plan"
expect 0 "An incident branch with an accepted plan still froze a listed test" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/app.test.ts" 'new'

INC="$TMP/inc-only"
mkdir -p "$INC/incidents" "$INC/tests"
git -C "$INC" init -q
printf 'old\n' > "$INC/tests/a.test.ts"
printf '# Lessons\n' > "$INC/incidents/x.md"
git -C "$INC" add -A && git -C "$INC" commit -q -m i
git -C "$INC" checkout -q --detach
expect 2 "A detached HEAD in a repo with incidents/ got a test edit through" send "$HOOKS/write/check-test-edit.sh" "$INC/tests/a.test.ts" 'new'

PF="$TMP/pf-tbd"
mkdir -p "$PF/intent/pay" "$PF/src"
git init -q -b pay "$PF"
printf '# Spec: pay\n' > "$PF/intent/pay/spec.md"
printf '# Plan: pay\n\nAccepted by: TBD.\n' > "$PF/intent/pay/plan.md"
git -C "$PF" add -A && git -C "$PF" commit -q -m init
expect 2 "Accepted by: TBD opened the plan gate" send "$HOOKS/write/check-plan-first.sh" "$PF/src/app.ts" 'v2'
for placeholder in '<name> on 2026-11-27 03:00.' 'TBD on 2026-11-27 03:00.' '<product owner>' 'none on 2026-11-27.' 'TBD,' 'TBD;'; do
  printf '# Plan: pay\n\nAccepted by: %s\n' "$placeholder" > "$PF/intent/pay/plan.md"
  git -C "$PF" add -A && git -C "$PF" commit -q -m "placeholder $placeholder"
  expect 2 "Accepted by: $placeholder opened the plan gate" send "$HOOKS/write/check-plan-first.sh" "$PF/src/app.ts" 'v2'
done
printf '# Plan: pay\n\nAccepted by: Ada Lovelace on 2026-11-27 03:00.\n' > "$PF/intent/pay/plan.md"
git -C "$PF" add -A && git -C "$PF" commit -q -m "accept"
expect 0 "Accepted by a named person with a date kept the plan gate shut" send "$HOOKS/write/check-plan-first.sh" "$PF/src/app.ts" 'v2'

A11="$TMP/acc-write"
git init -q -b pay "$A11"
mkdir -p "$A11/intent/pay" "$A11/src"
printf '# Intent: pay\nAuthor: Ada. Status: draft.\n' > "$A11/intent/pay/intent.md"
git -C "$A11" add -A && git -C "$A11" commit -q -m init
ACCEPTED_PLAN=$(printf '# Plan: pay\n\nAccepted by: Bob on 2026-11-26 10:00.\n')
PLACEHOLDER_PLAN=$(printf '# Plan: pay\n\nAccepted by: <name> on <YYYY-MM-DD HH:MM>.\n')
expect 2 "A write added an Accepted by line to plan.md" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/plan.md" "$ACCEPTED_PLAN"
grep -F "A person writes that line" "$TMP/err" > /dev/null || fail "Acceptance write message missing"
expect 0 "A write with an Accepted by placeholder was blocked" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/plan.md" "$PLACEHOLDER_PLAN"
expect 2 "A write set Status to accepted by a name" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/intent.md" 'Author: Ada. Status: accepted by Bob.'
expect 2 "A write set Status to accepted with no name" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/intent.md" 'Author: Ada. Status: accepted.'
expect 2 "A write set Status to accepted with no name or full stop" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/spec.md" 'From: intent.md (Ada). Status: accepted'
expect 2 "A write set Status to accepted by a placeholder name" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/intent.md" 'Author: Ada. Status: accepted by <product owner>.'
expect 2 "A write set a bold Status to accepted" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/intent.md" 'Author: Ada. **Status:** accepted.'
expect 2 "A write set Status with a space before the colon to accepted" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/intent.md" 'Author: Ada. Status : accepted.'
expect 0 "A write with Status: accepted_by_default was blocked" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/intent.md" 'Author: Ada. Status: draft. Note: Status: accepted_by_default.'
expect 0 "A write kept Status draft was blocked" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/intent.md" 'Author: Ada. Status: draft.'
expect 2 "Code on a change with only an intent passed the plan gate" send "$HOOKS/write/check-plan-first.sh" "$A11/src/app.ts" 'x'
git -C "$A11" switch -q -c feat
expect 2 "A branch with no change folder got code past the plan gate" send "$HOOKS/write/check-plan-first.sh" "$A11/src/app.ts" 'x'
expect 0 "A branch with no change folder was blocked from writing intent" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/feat/intent.md" 'Author: Ada. Status: draft.'
expect 0 "A branch with no change folder was blocked from writing the root sdlc.yml" send "$HOOKS/write/check-plan-first.sh" "$A11/sdlc.yml" 'deploy: {}'
expect 2 "A branch with no change folder got a nested sdlc.yml past the plan gate" send "$HOOKS/write/check-plan-first.sh" "$A11/src/sdlc.yml" 'deploy: {}'
expect 0 "A branch with no change folder was blocked from writing CLAUDE.md" send "$HOOKS/write/check-plan-first.sh" "$A11/CLAUDE.md" '# repo'
expect 0 "A branch with no change folder was blocked from writing REVIEW.md" send "$HOOKS/write/check-plan-first.sh" "$A11/REVIEW.md" '# Review instructions'
expect 0 "A branch with no change folder was blocked from writing a policy skill" send "$HOOKS/write/check-plan-first.sh" "$A11/.claude/skills/sec/SKILL.md" 'x'
mkdir -p "$A11/incidents"
printf '# Lessons: INC-99\n' > "$A11/incidents/feat.md"
expect 2 "An uncommitted incidents/<branch>.md bypassed the plan gate" send "$HOOKS/write/check-plan-first.sh" "$A11/src/app.ts" 'x'
rm -rf "$A11/incidents"
git -C "$A11" switch -q pay
expect 0 "bands.yaml on a change branch before accepted plan was blocked" send "$HOOKS/write/check-plan-first.sh" "$A11/bands.yaml" 'metric: m'

STR="$TMP/steer-stream"
mkdir -p "$STR/intent/pay" "$STR/intent/pay-api"
git init -q -b pay-api "$STR"
printf '%s' "$SPEC" > "$STR/intent/pay/spec.md"
git -C "$STR" add -A && git -C "$STR" commit -q -m "docs(spec): add pay"
expect 2 "A stream worktree plan.md inherited a parent spec.md that is not merged" send "$HOOKS/write/check-plan.sh" "$STR/intent/pay-api/plan.md" "$GOOD_PLAN"
git -C "$STR" update-ref refs/remotes/origin/main HEAD
expect 0 "A stream worktree plan.md did not inherit parent merged spec.md" send "$HOOKS/write/check-plan.sh" "$STR/intent/pay-api/plan.md" "$GOOD_PLAN"
