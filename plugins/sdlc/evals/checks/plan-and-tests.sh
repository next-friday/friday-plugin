
PT="$TMP/plan-tests"
mkdir -p "$PT/src" "$PT/tests" "$PT/intent/pay"
git -C "$PT" init -q
git -C "$PT" symbolic-ref HEAD refs/heads/pay
pt_commit() { git -C "$PT" add -A && git -C "$PT" commit -q -m "$1"; }

printf '%s' "$FULL_INTENT" > "$PT/intent/pay/intent.md"
printf '%s' "$SPEC" > "$PT/intent/pay/spec.md"
printf 'old\n' > "$PT/tests/app.test.ts"
printf 'old\n' > "$PT/tests/listed.test.ts"
printf 'old\n' > "$PT/src/app.ts"
pt_commit base

expect 2 "Code was written before the plan was accepted" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'
grep -F "code waits for the plan" "$TMP/err" > /dev/null || fail "Plan-first message missing"
expect 2 "Code in a new folder was written before the plan was accepted" send "$HOOKS/write/check-plan-first.sh" "$PT/src/new/deep.ts" 'new'
expect 0 "A write under intent/pay/ was blocked before the plan was accepted" send "$HOOKS/write/check-plan-first.sh" "$PT/intent/pay/notes.md" 'x'

printf '%s' "$GOOD_PLAN" | perl -pe 's|- portal/src/ClaimStatus.tsx|- src/app.ts\n- tests/listed.test.ts|' > "$PT/intent/pay/plan.md"
expect 2 "An uncommitted plan opened the plan gate" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'
pt_commit "docs(plan): add pay plan"
expect 0 "Code was blocked after the plan was committed" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'

expect 0 "An edit to a committed test outside a fix was blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/app.test.ts" 'new'
printf 'failing\n' > "$PT/tests/listed.test.ts"
pt_commit "test(app): add failing test"
expect_ask "An edit to the failing test of a fix did not ask" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/listed.test.ts" 'new'
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "tests/listed.test.ts is the failing test" > /dev/null || fail "Test edit message missing"
expect 0 "A new test file was blocked" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/new.test.ts" 'new'
expect 0 "An edit to product code was blocked by the test hook" send "$HOOKS/write/check-test-edit.sh" "$PT/src/app.ts" 'new'
printf 'new\n' > "$PT/tests/listed.test.ts"
pt_commit "test(app): edit listed test"
expect_ask "A test committed after the acceptance was not frozen" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/listed.test.ts" 'again'

relative_write() { jq -n '{tool_input:{file_path:"tests/listed.test.ts", content:"new"}}' | (cd / && CLAUDE_PROJECT_DIR=$PT sh "$HOOKS/write/check-test-edit.sh"); }
expect_ask "A relative test path without cwd resolved outside the project" relative_write

if [ "$(git -C "$PT" config --bool core.ignorecase)" = true ]; then
  expect_ask "Upper case got an edit to a committed test through" send "$HOOKS/write/check-test-edit.sh" "$PT/TESTS/LISTED.TEST.TS" 'new'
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
pt_commit "test(app): add more failing tests"
expect_ask "An edit to a committed Cypress test did not ask" send "$HOOKS/write/check-test-edit.sh" "$PT/cypress/e2e/login.cy.ts" 'new'
expect_ask "An edit to a committed conftest.py did not ask" send "$HOOKS/write/check-test-edit.sh" "$PT/conftest.py" 'new'
expect 0 "An OpenAPI file under api/spec/ was treated as a test" send "$HOOKS/write/check-test-edit.sh" "$PT/api/spec/openapi.yaml" 'openapi: 3.1.0'
expect 0 "An OpenAPI spec file was treated as a test" send "$HOOKS/write/check-test-edit.sh" "$PT/api/openapi.spec.yaml" 'x'
expect_ask "An edit to a committed tests.py did not ask" send "$HOOKS/write/check-test-edit.sh" "$PT/tests.py" 'new'
expect_ask "An edit to a committed *_tests file did not ask" send "$HOOKS/write/check-test-edit.sh" "$PT/app_tests.py" 'new'
expect_ask "An edit to a committed file under specs/ did not ask" send "$HOOKS/write/check-test-edit.sh" "$PT/web/specs/pay.ts" 'new'
expect_ask "A committed test under Tests/ was edited" send "$HOOKS/write/check-test-edit.sh" "$PT/Tests/UnitHelper.cs" 'x'

for name in OrderIT.java PayTest.cs PayTests.kt PayTest.cpp; do
  printf 'old\n' > "$PT/src/$name"
done
printf 'old\n' > "$PT/src/Audit.java"
pt_commit "test(app): add named failing tests"
send_write() { printf '%s' "$2" | jq -Rs --arg p "$1" '{tool_input:{file_path:$p, content:.}}' | sh "$HOOKS/dispatch/write.sh"; }
for name in OrderIT.java PayTest.cs PayTests.kt PayTest.cpp; do
  expect_ask "An edit to a committed $name did not ask" send "$HOOKS/write/check-test-edit.sh" "$PT/src/$name" 'new'
  expect_ask "The hook let an edit to a committed $name through" send_write "$PT/src/$name" 'new'
done
expect 0 "Audit.java was treated as a test" send "$HOOKS/write/check-test-edit.sh" "$PT/src/Audit.java" 'new'
expect_ask "The hook let an edit to a committed conftest.py through" send_write "$PT/conftest.py" 'new'
expect 0 "The hook treated an OpenAPI spec file as a test" send_write "$PT/api/openapi.spec.yaml" 'x'

mkdir -p "$PT/tests/fixtures"
printf 'old\n' > "$PT/tests/fixtures/CLAUDE.md"
pt_commit "test(app): add a guide fixture"
expect_ask "The ask for a guide fixture was lost" send_write "$PT/tests/fixtures/CLAUDE.md" '# Guide'
jq -es 'length == 1' "$TMP/out" > /dev/null || fail "The write hook printed more than one JSON object, so Claude Code drops the ask"
mkdir -p "$PT/.claude" && printf 'tests/*\n' > "$PT/.claude/protected-paths"
expect_ask "A frozen test on a protected path did not ask" send_write "$PT/tests/listed.test.ts" 'new'
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -c "^Problem: " | grep -qx 2 || fail "The ask hides one of its two reasons"
printf '*.md\nbands.yaml\n' > "$PT/.claude/protected-paths"
for pt_file in CLAUDE.md REVIEW.md; do
  expect_ask "A protected $pt_file with its own check did not ask" send_write "$PT/$pt_file" '# x'
  [ "$(grep -c '' "$TMP/out")" -eq 1 ] || fail "The write dispatcher printed more than one JSON object for $pt_file"
  jq -e '.hookSpecificOutput.updatedInput.content | length > 10' "$TMP/out" > /dev/null || fail "The ask for a protected $pt_file dropped the repaired content"
done
rm -r "$PT/.claude"
expect 2 "The ask for a frozen test hid the secrets block" send_write "$PT/tests/listed.test.ts" "key = $AWS_KEY"

ln -s tests "$PT/tlink"
expect_ask "A directory symlink got an edit to a committed test through" send "$HOOKS/write/check-test-edit.sh" "$PT/tlink/listed.test.ts" 'new'
rm "$PT/tlink"

git -C "$PT" checkout -q --detach
expect 0 "A detached HEAD blocked an edit to a committed test" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/app.test.ts" 'new'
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
expect 2 "An uncommitted plan with no spec let code through" send "$HOOKS/write/check-plan-first.sh" "$PT/src/app.ts" 'new'
rm -r "$PT/intent/pay3"
git -C "$PT" switch -q pay2

git -C "$PT" switch -q -c inc-1
mkdir -p "$PT/incidents"
printf '# Lessons\n' > "$PT/incidents/inc-1.md"
pt_commit "lessons"
expect_ask "An incident fix edited a committed test" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/app.test.ts" 'new'
mkdir -p "$PT/intent/inc-1"
printf '%s' "$GOOD_PLAN" | perl -pe 's|- portal/src/ClaimStatus.tsx|- tests/app.test.ts|' > "$PT/intent/inc-1/plan.md"
pt_commit "inc-1 plan"
expect 0 "An incident branch with an accepted plan still froze a listed test" send "$HOOKS/write/check-test-edit.sh" "$PT/tests/app.test.ts" 'new'

INC="$TMP/inc-only"
mkdir -p "$INC/incidents" "$INC/tests"
git -C "$INC" init -q
printf 'old\n' > "$INC/tests/a.test.ts"
printf '# Lessons\n' > "$INC/incidents/x.md"
git -C "$INC" add -A && git -C "$INC" commit -q -m i
git -C "$INC" checkout -q --detach
expect 0 "A detached HEAD in a repo with incidents/ blocked a test edit" send "$HOOKS/write/check-test-edit.sh" "$INC/tests/a.test.ts" 'new'

A11="$TMP/acc-write"
git init -q -b pay "$A11"
mkdir -p "$A11/intent/pay" "$A11/src"
printf '# Intent: pay\nAuthor: Ada. Status: draft.\n' > "$A11/intent/pay/intent.md"
git -C "$A11" add -A && git -C "$A11" commit -q -m init
expect 0 "A write of an old Accepted by line in plan.md was blocked" send "$HOOKS/write/check-plan-first.sh" "$A11/intent/pay/plan.md" "$(printf '# Plan: pay\n\nAccepted by: Bob on 2026-11-26 10:00.\n')"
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
expect 0 "A branch with no change folder was blocked from writing a runbook document" send "$HOOKS/write/check-plan-first.sh" "$A11/docs/runbooks/rollback.md" '# Rollback'
expect 0 "A branch with no change folder was blocked from writing CONTRIBUTING.md" send "$HOOKS/write/check-plan-first.sh" "$A11/CONTRIBUTING.md" '# Contributing'
mkdir -p "$A11/incidents"
printf '# Lessons: INC-99\n' > "$A11/incidents/feat.md"
expect 0 "An uncommitted incidents/<branch>.md blocked the fix" send "$HOOKS/write/check-plan-first.sh" "$A11/src/app.ts" 'x'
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

PC="$TMP/plan-commit"
mkdir -p "$PC/intent/pc" "$PC/src"
git init -q -b pc "$PC"
printf 'x\n' > "$PC/README.md"
git -C "$PC" add -A && git -C "$PC" commit -q -m init
printf '# Plan: pc\n\n## Files that change\n\n- src/a.ts\n' > "$PC/intent/pc/plan.md"
expect 2 "The hook let code through with an uncommitted plan" sh -c 'printf x | jq -Rs --arg p "$1" "{tool_name:\"Write\",tool_input:{file_path:\$p, content:.}}" | sh "$2"' _ "$PC/src/a.ts" "$HOOKS/dispatch/write.sh"
git -C "$PC" add -A && git -C "$PC" commit -q -m "docs(plan): add pc plan"
expect 0 "The hook blocked code after the plan was committed with no Accepted by line" sh -c 'printf x | jq -Rs --arg p "$1" "{tool_name:\"Write\",tool_input:{file_path:\$p, content:.}}" | sh "$2"' _ "$PC/src/a.ts" "$HOOKS/dispatch/write.sh"

RB="$TMP/plan-rebase"
mkdir -p "$RB/intent" "$RB/src"
git init -q -b main "$RB"
printf 'x\n' > "$RB/intent/.keep"
printf 'old\n' > "$RB/src/app.ts"
printf 'old\n' > "$RB/src/other.ts"
git -C "$RB" add -A && git -C "$RB" commit -q -m init
git -C "$RB" switch -q -c feat/pay
mkdir -p "$RB/intent/feat-pay"
printf '# Plan: pay\n\n## Files that change\n\n- src/app.ts\n' > "$RB/intent/feat-pay/plan.md"
git -C "$RB" add -A && git -C "$RB" commit -q -m "docs(plan): add pay plan"
printf 'mine\n' > "$RB/src/app.ts" && git -C "$RB" commit -qam "feat(app): mine"
git -C "$RB" switch -q -c noplan main
printf 'mine\n' > "$RB/src/app.ts" && git -C "$RB" commit -qam "feat(app): mine"
git -C "$RB" switch -q main
printf 'theirs\n' > "$RB/src/app.ts" && git -C "$RB" commit -qam "feat(app): theirs"
rb_edit() { edit_input "$RB/$1" "$(head -n 1 "$RB/$1")" both | sh "$HOOKS/dispatch/write.sh"; }
for backend in --merge --apply; do
  git -C "$RB" switch -q feat/pay
  ! git -C "$RB" rebase "$backend" main > /dev/null 2>&1 || fail "The rebase case has no conflict"
  expect 0 "A conflicted rebase blocked an edit of a listed file ($backend)" rb_edit src/app.ts
  [ ! -s "$TMP/out" ] || fail "A listed file got a notice during a rebase ($backend)"
  expect 0 "A conflicted rebase blocked an edit of an unlisted file ($backend)" rb_edit src/other.ts
  jq -e '.hookSpecificOutput.additionalContext | contains("src/other.ts is not listed")' "$TMP/out" > /dev/null || fail "An unlisted file got no notice during a rebase ($backend)"
  expect 2 "A commit during a rebase passed ($backend)" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): both"' "$RB"
  grep '^Fix: .*git rebase --continue' "$TMP/err" > /dev/null || fail "The commit block during a rebase does not name git rebase --continue ($backend)"
  git -C "$RB" rebase --abort
done
git -C "$RB" switch -q noplan
git -C "$RB" rebase main > /dev/null 2>&1 || true
expect 2 "A rebase of a branch with no plan let code through" rb_edit src/app.ts
grep -F "The branch noplan has no intent/noplan/plan.md" "$TMP/err" > /dev/null || fail "The rebase block does not name the missing plan"
git -C "$RB" rebase --abort
git -C "$RB" switch -q feat/pay && git -C "$RB" checkout -q --detach
expect 2 "A detached HEAD with a plan let code through" rb_edit src/app.ts
git -C "$RB" rebase main > /dev/null 2>&1 || true
expect 2 "A rebase of a detached HEAD let code through" rb_edit src/app.ts
git -C "$RB" rebase --abort
git -C "$RB" switch -q feat/pay
expect 0 "An edit outside the plan was blocked" rb_edit src/other.ts
jq -e '.hookSpecificOutput | .hookEventName == "PreToolUse" and (.additionalContext | contains("Scope drift notice")) and (has("permissionDecision") | not)' "$TMP/out" > /dev/null || fail "The scope drift notice skips the permission prompt"
