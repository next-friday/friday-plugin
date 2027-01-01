
CM="$TMP/commit"
mkdir -p "$CM/src" "$CM/tests" "$CM/intent/pay"
git -C "$CM" init -q
git -C "$CM" symbolic-ref HEAD refs/heads/pay
cm_commit() { git -C "$CM" add -A && git -C "$CM" commit -q -m "$1"; }

printf '%s' "$FULL_INTENT" > "$CM/intent/pay/intent.md"
printf '%s' "$SPEC" > "$CM/intent/pay/spec.md"
printf 'old\n' > "$CM/tests/app.test.ts"
printf 'old\n' > "$CM/tests/listed.test.ts"
printf 'old\n' > "$CM/src/app.ts"
cm_commit base

printf 'new\n' > "$CM/src/app.ts"
git -C "$CM" add src/app.ts
expect 2 "Code was committed before the plan was accepted" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): early"' "$CM"
git -C "$CM" checkout -q -- . 2> /dev/null || true
git -C "$CM" reset -q --hard

printf '%s' "$GOOD_PLAN" | perl -pe 's|- portal/src/ClaimStatus.tsx|- src/app.ts\n- tests/listed.test.ts\n- uv.lock|' > "$CM/intent/pay/plan.md"
cm_commit "docs(plan): add pay plan"
printf 'failing\n' > "$CM/tests/app.test.ts"
cm_commit "test(app): add failing test"

printf 'hacked\n' > "$CM/tests/app.test.ts"
git -C "$CM" add tests/app.test.ts
expect_ask "A commit that changes the failing test of a fix did not ask" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): tweak"' "$CM"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "failing tests that a test(...) commit added for this fix: tests/app.test.ts." > /dev/null || { cat "$TMP/out" >&2; fail "Staged test message missing"; }
expect_ask "A test(...) header took a change to the failing test past the person" run_bash_hook check-plan-sync.sh 'git commit -m "test(app): correct one word"' "$CM"
printf 'x\n' > "$CM/src/off-plan.ts"
git -C "$CM" add src/off-plan.ts
expect 2 "The ask for the failing test hid a path outside the plan" run_bash_hook check-plan-sync.sh 'git commit -m "test(app): correct one word"' "$CM"
git -C "$CM" reset -q --hard
expect 2 "A chained git rm deleted the failing test" run_bash_hook check-plan-sync.sh 'git rm tests/app.test.ts && git commit -m "test(app): drop the test"' "$CM"
git -C "$CM" rm -q tests/app.test.ts
expect 2 "A commit deleted the failing test" run_bash_hook check-plan-sync.sh 'git commit -m "test(app): drop the test"' "$CM"
grep -F "delete or rename failing tests" "$TMP/err" > /dev/null || { cat "$TMP/err" >&2; fail "Deleted test message missing"; }
git -C "$CM" reset -q --hard

printf 'x\n' > "$CM/src/app.ts"
printf 'x\n' > "$CM/src/other.ts"
git -C "$CM" add src/app.ts
expect 0 "A commit inside the plan was blocked" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): add app"' "$CM"
git -C "$CM" add src/other.ts
expect 2 "A commit outside the plan was not blocked" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): add other"' "$CM"
grep -F "These paths are not under Files that change in intent/pay/plan.md: src/other.ts." "$TMP/err" > /dev/null || fail "Plan sync message missing"
expect 2 "git -c got a commit past the plan check" run_bash_hook check-plan-sync.sh 'git -c user.name=x commit -m "feat(app): add other"' "$CM"
expect 2 "git --no-pager got a commit past the plan check" run_bash_hook check-plan-sync.sh 'git --no-pager commit -m "feat(app): add other"' "$CM"
printf '\nThe engineer notes one more risk.\n' >> "$CM/intent/pay/plan.md"
git -C "$CM" add intent/pay/plan.md
expect 2 "A plan.md edit that does not list the path passed" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): add other"' "$CM"
perl -i -pe 's|^- src/app.ts$|- src/app.ts\n- src/other.ts|' "$CM/intent/pay/plan.md"
git -C "$CM" add intent/pay/plan.md
expect 0 "A commit that adds the path to plan.md was blocked" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): add other"' "$CM"
git -C "$CM" reset -q --hard
git -C "$CM" clean -qfd

printf 'new\n' > "$CM/tests/new.test.ts"
git -C "$CM" add tests/new.test.ts
expect 2 "A new test outside the plan was not blocked" run_bash_hook check-plan-sync.sh 'git commit -m "test(app): add test"' "$CM"
grep -F "These paths are not under Files that change in intent/pay/plan.md: tests/new.test.ts." "$TMP/err" > /dev/null || fail "New test path message missing"
perl -i -pe 's|^- src/app.ts$|- src/app.ts\n- tests/new.test.ts|' "$CM/intent/pay/plan.md"
git -C "$CM" add intent/pay/plan.md
expect 0 "A new test listed in the same commit as plan.md was blocked" run_bash_hook check-plan-sync.sh 'git commit -m "test(app): add test"' "$CM"
git -C "$CM" reset -q --hard
git -C "$CM" clean -qfd

printf 'new\n' > "$CM/tests/listed.test.ts"
printf 'new\n' > "$CM/uv.lock"
git -C "$CM" add tests/listed.test.ts uv.lock
expect 0 "The hook blocked a listed path that comes after a committed test" sh -c 'jq -n --arg c "git commit -m \"feat(app): change\"" --arg d "$1" "{tool_name:\"Bash\",tool_input:{command:\$c},cwd:\$d}" | bash "$2/dispatch/bash.sh"' _ "$CM" "$HOOKS"
printf 'new\n' > "$CM/vendor.lock"
git -C "$CM" add vendor.lock
expect 2 "The hook passed an unlisted path that comes after a committed test" sh -c 'jq -n --arg c "git commit -m \"feat(app): change\"" --arg d "$1" "{tool_name:\"Bash\",tool_input:{command:\$c},cwd:\$d}" | bash "$2/dispatch/bash.sh"' _ "$CM" "$HOOKS"
grep '^Problem: .*vendor\.lock' "$TMP/err" > /dev/null || fail "The hook does not name the unlisted path"
! grep '^Problem: .*uv\.lock' "$TMP/err" > /dev/null || fail "The hook names a listed path as unlisted"
git -C "$CM" reset -q --hard
git -C "$CM" clean -qfd

git -C "$CM" switch -qc pay-api
printf 'x\n' > "$CM/src/app.ts"
git -C "$CM" add src/app.ts
expect 0 "The hook blocked a listed file on a stream branch of an accepted plan" sh -c 'jq -n --arg c "git commit -m \"feat(app): add app\"" --arg d "$1" "{tool_name:\"Bash\",tool_input:{command:\$c},cwd:\$d}" | bash "$2/dispatch/bash.sh"' _ "$CM" "$HOOKS"
printf 'x\n' > "$CM/src/other.ts"
git -C "$CM" add src/other.ts
expect 2 "The hook passed an unlisted file on a stream branch" sh -c 'jq -n --arg c "git commit -m \"feat(app): add other\"" --arg d "$1" "{tool_name:\"Bash\",tool_input:{command:\$c},cwd:\$d}" | bash "$2/dispatch/bash.sh"' _ "$CM" "$HOOKS"
git -C "$CM" reset -q --hard
git -C "$CM" clean -qfd
git -C "$CM" switch -q pay
git -C "$CM" branch -qD pay-api
git -C "$CM" switch -qc nope-api
printf 'x\n' > "$CM/src/app.ts"
git -C "$CM" add src/app.ts
expect 2 "The hook passed code on a branch with no change folder and no parent plan" sh -c 'jq -n --arg c "git commit -m \"feat(app): add app\"" --arg d "$1" "{tool_name:\"Bash\",tool_input:{command:\$c},cwd:\$d}" | bash "$2/dispatch/bash.sh"' _ "$CM" "$HOOKS"
git -C "$CM" reset -q --hard
git -C "$CM" switch -q pay
git -C "$CM" branch -qD nope-api

mkdir -p "$CM/intent/pay/evidence"
printf 'png\n' > "$CM/intent/pay/evidence/01-status.png"
printf 'webm\n' > "$CM/intent/pay/evidence/flow.webm"
printf 'ok\n' > "$CM/intent/pay/evidence/run.txt"
git -C "$CM" add intent/pay/evidence
expect 0 "Evidence files under the change folder were blocked" run_bash_hook check-plan-sync.sh 'git commit -m "docs(evidence): add run evidence"' "$CM"
printf 'echo x\n' > "$CM/intent/pay/evidence/run.sh"
git -C "$CM" add intent/pay/evidence/run.sh
expect 2 "A script under the evidence folder got past the plan check" run_bash_hook check-plan-sync.sh 'git commit -m "docs(evidence): add run evidence"' "$CM"
git -C "$CM" reset -q --hard
git -C "$CM" clean -qfd

mkdir -p "$CM/intent/pay/evidence"
printf 'png\n' > "$CM/intent/pay/evidence/old.png"
git -C "$CM" add intent/pay/evidence/old.png
cm_commit "evidence"
git -C "$CM" rm -q intent/pay/evidence/old.png
expect 0 "Deleting evidence under the change folder was blocked" run_bash_hook check-plan-sync.sh 'git commit -m "docs(evidence): replace screenshot"' "$CM"
git -C "$CM" reset -q --hard HEAD~1
git -C "$CM" clean -qfd

mkdir -p "$CM/intent/pay/evidence"
printf 'note\n' > "$CM/intent/pay/evidence/notes.md"
git -C "$CM" add intent/pay/evidence/notes.md
cm_commit "evidence note"
git -C "$CM" rm -q intent/pay/evidence/notes.md
expect 2 "Deleting a markdown artifact under evidence was allowed" run_bash_hook check-plan-sync.sh 'git commit -m "docs(evidence): remove note"' "$CM"
git -C "$CM" reset -q --hard HEAD~1
git -C "$CM" clean -qfd

git -C "$CM" rm -q intent/pay/plan.md
expect 2 "Deleting plan.md was allowed" run_bash_hook check-plan-sync.sh 'git commit -m "docs(plan): remove plan"' "$CM"
git -C "$CM" reset -q --hard
git -C "$CM" clean -qfd

PLAIN="$TMP/commit-plain"
mkdir -p "$PLAIN"
git -C "$PLAIN" init -q
printf 'key = "%s"\n' "$AWS_KEY" > "$PLAIN/config.py"
git -C "$PLAIN" add config.py
expect 2 "A credential written through the shell was not blocked at commit" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): config"' "$PLAIN"
grep -F "The changes this commit takes hold a credential: an AWS access key" "$TMP/err" > /dev/null || fail "Commit secret message missing"
grep -F "$AWS_KEY" "$TMP/err" > /dev/null && fail "Commit secret message prints the value"
printf 'key = os.environ["AWS_KEY"]\n' > "$PLAIN/config.py"
git -C "$PLAIN" add config.py
expect 0 "A clean commit outside an sdlc branch was blocked" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): config"' "$PLAIN"

expect 0 "A search for git revert was read as a revert" run_bash_hook check-plan-sync.sh 'rg "git revert" .' "$CM"
printf 'x\n' > "$CM/src/other.ts"
expect 2 "git add in the same command got an off-plan commit through" run_bash_hook check-plan-sync.sh 'git add src/other.ts && git commit -m "feat(app): other"' "$CM"
rm -f "$CM/src/other.ts"
printf 'old\n' > "$CM/src/tracked.ts"
cm_commit "tracked file"
printf 'new\n' > "$CM/src/tracked.ts"
expect 2 "A commit path got an off-plan commit through" run_bash_hook check-plan-sync.sh 'git commit src/tracked.ts -m "feat(app): other"' "$CM"
expect 2 "A glob pathspec got an off-plan commit through" run_bash_hook check-plan-sync.sh "git commit -m \"feat(app): other\" 'src/t*.ts'" "$CM"
expect 2 "A top-level pathspec got an off-plan commit through" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): other" :/src/tracked.ts' "$CM"
printf 'src/tracked.ts\n' > "$TMP/cm-paths.txt"
expect 2 "A pathspec file got an off-plan commit through" run_bash_hook check-plan-sync.sh "git commit --pathspec-from-file=$TMP/cm-paths.txt -m other" "$CM"
expect 2 "cd into the repo got an off-plan commit through" run_bash_hook check-plan-sync.sh "cd $CM && git commit -am \"feat(app): other\"" "/"
printf 'untracked notes\n' > "$CM/notes.txt"
printf 'y\n' > "$CM/src/app.ts"
expect 0 "An untracked file blocked a git add of a planned file" run_bash_hook check-plan-sync.sh 'git add src/app.ts && git commit -m "feat(app): update app"' "$CM"
git -C "$CM" checkout -q -- src/tracked.ts src/app.ts
rm -f "$CM/notes.txt"
git -C "$CM" branch -q scratch
expect 2 "A merge of another branch got off-plan commits through" run_bash_hook check-plan-sync.sh 'git merge --no-edit scratch' "$CM"
expect 0 "A merge of the base branch was blocked" run_bash_hook check-plan-sync.sh 'git merge origin/main' "$CM"
for cmd in 'git cherry-pick scratch' 'git revert --no-edit HEAD' 'git rebase main' 'git rebase -i HEAD~2'; do
  expect 2 "This commit skipped the plan check: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$CM"
  grep -F "No person has to approve" "$TMP/err" > /dev/null || fail "The block sent the agent to a person: $cmd"
done
for cmd in 'git cherry-pick -n scratch' 'git revert --no-commit HEAD' 'git revert --abort' 'git rebase origin/main' 'git am --abort' 'git merge --abort' 'git merge --squash scratch' 'git merge origin/pay' 'git pull origin pay' 'git fetch git@example.com:acme/app.git main' 'git fetch origin main'; do
  expect 0 "The agent could not run this command on its own: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$CM"
done
git -C "$CM" revert -n "$(git -C "$CM" log -1 --format=%H --grep='^test(app): add failing test')"
expect_ask "A revert of the failing test did not ask" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): tidy"' "$CM"
git -C "$CM" reset -q --hard

git -C "$CM" switch -q -c amend-work && mkdir -p "$CM/intent/amend-work" && cp "$CM/intent/pay/"*.md "$CM/intent/amend-work/"
cm_commit "docs(plan): add amend plan"
printf 'more\n' > "$CM/src/app.ts"
cm_commit "feat(app): add more"
expect 0 "An amend of a local commit needed a person" run_bash_hook check-plan-sync.sh 'git commit --amend -m "feat(app): add one more"' "$CM"
printf 'x\n' > "$CM/src/off-plan.ts"
git -C "$CM" add src/off-plan.ts
expect 2 "An amend took a path outside the plan" run_bash_hook check-plan-sync.sh 'git commit --amend --no-edit' "$CM"
git -C "$CM" reset -q --hard
printf 'fails\n' > "$CM/tests/app.test.ts"
cm_commit "test(app): reproduce the bug"
expect 2 "An amend took the test header off a failing test" run_bash_hook check-plan-sync.sh 'git commit --amend -m "chore(app): tidy"' "$CM"
for cmd in 'git commit --amend -C HEAD~1' 'git commit --amend --no-edit -CHEAD~1' 'git commit --amend --reuse-message=HEAD~1' 'git commit --amend --reuse-m HEAD~1'; do
  expect 2 "An amend took the header of another commit: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$CM"
done
expect 0 "An amend of a failing test with --no-edit was blocked" run_bash_hook check-plan-sync.sh 'git commit --amend --no-edit' "$CM"
expect 0 "An amend that keeps the test header needed a person" run_bash_hook check-plan-sync.sh 'git commit --amend -m "test(app): reproduce it"' "$CM"
printf 'easy\n' > "$CM/tests/app.test.ts"
git -C "$CM" add tests/app.test.ts
expect_ask "An amend changed the failing test and did not ask" run_bash_hook check-plan-sync.sh 'git commit --amend --no-edit' "$CM"
git -C "$CM" reset -q --hard
for cmd in 'git reset --soft HEAD~1' 'git reset --hard HEAD~1' 'git reset HEAD~2' 'git reset --hard HEAD~1 --'; do
  expect 2 "A reset took the failing test off the branch: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$CM"
  grep -F "tests/app.test.ts" "$TMP/err" > /dev/null || fail "The reset block does not name the test: $cmd"
done
printf 'fixed\n' > "$CM/src/app.ts"
cm_commit "fix(app): fix the bug"
expect 0 "A reset that keeps the failing test was blocked" run_bash_hook check-plan-sync.sh 'git reset --soft HEAD~1' "$CM"
expect 0 "Unstaging one path was read as a branch move" run_bash_hook check-plan-sync.sh 'git reset HEAD~2 -- src/app.ts' "$CM"
git -C "$CM" update-ref refs/remotes/origin/amend-work HEAD
expect 2 "An amend rewrote a pushed commit" run_bash_hook check-plan-sync.sh 'git commit --amend --no-edit' "$CM"
git -C "$CM" update-ref -d refs/remotes/origin/amend-work
git -C "$CM" switch -q pay
git -C "$CM" branch -q -D amend-work

git -C "$CM" switch -q -c inc-1
mkdir -p "$CM/incidents"
printf '# Lessons\n' > "$CM/incidents/inc-1.md"
cm_commit "lessons"
printf 'hacked\n' > "$CM/tests/app.test.ts"
git -C "$CM" add tests/app.test.ts
expect_ask "An incident fix committed a test change" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): tweak"' "$CM"
git -C "$CM" reset -q --hard
git -C "$CM" rm -q tests/app.test.ts
expect 2 "An incident fix deleted a committed test" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): tweak"' "$CM"
git -C "$CM" reset -q --hard
git -C "$CM" switch -q pay

for cmd in 'git am fix.patch' 'git commit-tree HEAD^{tree} -m x' 'git update-ref refs/heads/pay HEAD~1'; do
  expect 2 "This commit without the plan check was not blocked: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$CM"
done
printf 'z\n' > "$CM/src/tracked.ts"
perl -i -pe 's|^- src/app.ts$|- src/app.ts\n- src/tracked.ts|' "$CM/intent/pay/plan.md"
expect 0 "git commit -a with an unstaged plan that lists the path was blocked" run_bash_hook check-plan-sync.sh 'git commit -am "feat(app): tracked"' "$CM"
git -C "$CM" checkout -q -- .
printf 'z\n' > "$CM/src/tracked.ts"
git -C "$CM" add src/tracked.ts
git -C "$CM" checkout -q --detach
expect 2 "A commit on a detached HEAD was not blocked" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): x"' "$CM"
git -C "$CM" switch -q pay
git -C "$CM" reset -q --hard
printf 'y\n' > "$CM/src/app.ts"
printf 'z\n' > "$CM/src/tracked.ts"
git -C "$CM" add src/app.ts
expect 0 "A path in the commit message was read as a pathspec" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): fix src/tracked.ts later"' "$CM"
expect 2 "A missing pathspec file got an off-plan commit through" run_bash_hook check-plan-sync.sh 'git commit --pathspec-from-file=/nonexistent -m "feat(app): x"' "$CM"
printf 'src/tracked.ts' > "$TMP/cm-paths.txt"
expect 2 "A pathspec file without a last newline got an off-plan commit through" run_bash_hook check-plan-sync.sh "git commit --pathspec-from-file=$TMP/cm-paths.txt -m x" "$CM"
perl -i -pe 's|^- src/app.ts$|- src/app.ts\n- src/tracked.ts|' "$CM/intent/pay/plan.md"
git -C "$CM" add intent/pay/plan.md
expect 2 "A staged plan that a pathspec commit leaves out let the path through" run_bash_hook check-plan-sync.sh 'git commit src/tracked.ts -m "feat(app): x"' "$CM"
git -C "$CM" reset -q --hard
printf 'x\n' > "$CM/src/other.ts"
expect 2 "git stage got an off-plan commit through" run_bash_hook check-plan-sync.sh 'git stage src/other.ts && git commit -m "feat(app): x"' "$CM"
rm -f "$CM/src/other.ts"
expect 2 "git mv got an off-plan commit through" run_bash_hook check-plan-sync.sh 'git mv src/app.ts src/other.ts && git commit -m "feat(app): x"' "$CM"
for cmd in 'git config alias.ci commit' 'git pull origin scratch' 'git merge -s ours scratch'; do
  expect 2 "This command was not blocked on an sdlc branch: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$CM"
done
for cmd in 'git pull origin main' 'git pull' 'git merge -X theirs origin/main' 'git merge -m "merge scratch later" origin/main'; do
  expect 0 "This base-branch command was blocked: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$CM"
done
expect 2 "A merge of a non-default branch was not blocked" run_bash_hook check-plan-sync.sh 'git merge origin/develop' "$CM"
git -C "$CM" config init.defaultBranch develop
expect 0 "A merge of the init.defaultBranch base was blocked" run_bash_hook check-plan-sync.sh 'git merge origin/develop' "$CM"
git -C "$CM" config --unset init.defaultBranch
printf 'x\n' > "$CM/src/other.ts"
git -C "$CM" add src/other.ts
expect 2 "git --work-tree got an off-plan commit through" run_bash_hook check-plan-sync.sh 'git --work-tree . commit -m "feat(app): x"' "$CM"
expect 2 "A message the hook cannot strip hid a staged off-plan path" run_bash_hook check-plan-sync.sh 'git commit -m"feat(app): add other"' "$CM"
git -C "$CM" reset -q --hard
rm -f "$CM/src/other.ts"

SD="$TMP/cm-sd"
mkdir -p "$SD/intent/pay" "$SD/src"
git init -q -b pay "$SD"
printf '# Intent: pay\nAuthor: Ada. Status: accepted by Bob.\n' > "$SD/intent/pay/intent.md"
printf '# Spec: pay\nFrom: intent.md (Ada). Status: accepted by Bob.\n' > "$SD/intent/pay/spec.md"
printf '# Plan: pay\n\n## Files that change\n\n- src/app.ts\n\nAccepted by: Ada.\n' > "$SD/intent/pay/plan.md"
printf 'v1\n' > "$SD/src/app.ts"
printf 'v1\n' > "$SD/src/other.ts"
printf '.env\n' > "$SD/.gitignore"
git -C "$SD" add -A && git -C "$SD" commit -q -m init && git -C "$SD" branch -q scratch
printf 'hacked\n' > "$SD/src/other.ts"
git -C "$SD" add src/other.ts
expect 2 "The commit hook let a -c commit through" run_bash_hook check-plan-sync.sh 'git -c user.name="Ada Lovelace" commit -m "feat(app): x"' "$SD"
for cmd in 'git -c Alias.ci=commit ci -m "feat(app): x"' 'git config --file .git/config alias.ci commit'; do
  expect 2 "The commit hook let this through: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$SD"
done
for cmd in "git --git-dir=$SD/.git --work-tree=$SD commit -m \"feat(app): x\"" "export GIT_DIR=$SD/.git GIT_WORK_TREE=$SD; git commit -m \"feat(app): x\""; do
  expect 2 "The commit hook let this through from /: $cmd" run_bash_hook check-plan-sync.sh "$cmd" /
done
expect 2 "The commit hook let an alias through from /" run_bash_hook check-plan-sync.sh "git -C $SD config alias.ci commit" /
git -C "$SD" reset -q && git -C "$SD" checkout -q -- src/other.ts
printf 'v2\n' > "$SD/src/app.ts"
git -C "$SD" add src/app.ts
expect 2 "A rebase inside a commit message substitution passed" run_bash_hook check-plan-sync.sh 'git commit -m "$(git rebase main)"' "$SD"
expect 0 "A planned commit with a spaced author was blocked" run_bash_hook check-plan-sync.sh 'git commit --author="Ada Lovelace <a@x>" -m "feat(app): update app"' "$SD"
git -C "$SD" reset -q
printf 'AWS_KEY="%s"\n' "$AWS_KEY" > "$SD/.env"
expect 2 "git add -f of an ignored file with a key passed" run_bash_hook check-plan-sync.sh 'git add -f .env && git commit -m "feat(app): x"' "$SD"
rm -f "$SD/.env"
printf 'src/other.ts\n' > "$TMP/cm-sd-paths.txt"
printf 'h2\n' > "$SD/src/other.ts"
expect 2 "git add --pathspec-from-file of an off-plan path passed" run_bash_hook check-plan-sync.sh "git add --pathspec-from-file=$TMP/cm-sd-paths.txt && git commit -m \"feat(app): x\"" "$SD"
git -C "$SD" checkout -q -- src/other.ts
expect 2 "A merge of feature/main passed as the base branch" run_bash_hook check-plan-sync.sh 'git merge --no-edit feature/main' "$SD"
git -C "$SD" checkout -q --detach
expect 2 "A merge on a detached HEAD passed" run_bash_hook check-plan-sync.sh 'git merge --no-edit scratch' "$SD"
git -C "$SD" checkout -q pay

PR="$TMP/cm-prot"
mkdir -p "$PR/.claude" "$PR/migrations" "$PR/src/gen"
git init -q "$PR"
printf 'migrations/* ticket\nsrc/gen/\n' > "$PR/.claude/protected-paths"
printf 'x\n' > "$PR/src/gen/a.ts"
printf 'x\n' > "$PR/migrations/001.sql"
expect_ask "A commit of a protected path written through the shell passed" run_bash_hook check-plan-sync.sh 'git add src/gen/a.ts && git commit -m "feat(app): gen"' "$PR"
expect_ask "A commit of a ticket path without CHANGE_TICKET passed" run_bash_hook check-plan-sync.sh 'git add migrations/001.sql && git commit -m "feat(app): m"' "$PR"
expect 0 "A commit of a ticket path with CHANGE_TICKET was blocked" run_env_hook check-plan-sync.sh CHANGE_TICKET=CHG-1 'git add migrations/001.sql && git commit -m "feat(app): m"' "$PR"
expect_ask "A commit of a ticket path with a malformed CHANGE_TICKET passed" run_env_hook check-plan-sync.sh CHANGE_TICKET=none 'git add migrations/001.sql && git commit -m "feat(app): m"' "$PR"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "does not match the pattern" > /dev/null || fail "Commit ticket format message missing"
expect_ask "A commit of two protected paths did not ask" run_bash_hook check-plan-sync.sh 'git add src/gen/a.ts migrations/001.sql && git commit -m "feat(app): both"' "$PR"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "src/gen/a.ts matches" > /dev/null || fail "The ask hides the protected path behind the ticket path"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "migrations/001.sql matches" > /dev/null || fail "The ask hides the ticket path behind the protected path"
expect 2 "A commit of the protected list passed" run_bash_hook check-plan-sync.sh 'git add .claude/protected-paths && git commit -m "feat(app): list"' "$PR"

NP="$TMP/cm-np"
mkdir -p "$NP/intent/pay" "$NP/src"
git init -q -b pay "$NP"
printf '# Intent: pay\nAuthor: Ada. Status: accepted by Bob.\n' > "$NP/intent/pay/intent.md"
git -C "$NP" add -A && git -C "$NP" commit -q -m intent
printf '# Plan: pay\n\n## Files that change\n\n- src/app.ts\n' > "$NP/intent/pay/plan.md"
printf 'v1\n' > "$NP/src/app.ts"
expect 2 "A code commit with an uncommitted plan and no spec passed" run_bash_hook check-plan-sync.sh 'git add src/app.ts && git commit -m "feat(app): code"' "$NP"
git -C "$NP" reset -q

printf 'metric: ci_test_failure_rate\n' > "$NP/bands.yaml"
git -C "$NP" add bands.yaml
expect 0 "A bands.yaml commit with a chore(bands) header was blocked" run_bash_hook check-plan-sync.sh 'git commit -m "chore(bands): raise threshold"' "$NP"
git -C "$NP" reset -q --hard
printf 'metric: ci_test_failure_rate\n' > "$NP/bands.yaml"
git -C "$NP" add bands.yaml
expect 2 "A bands.yaml commit with another header passed" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): raise threshold"' "$NP"
git -C "$NP" reset -q --hard

R6="$TMP/cm-r6"
mkdir -p "$R6/intent/pay" "$R6/src" "$R6/tests"
git init -q -b pay "$R6"
printf '# Intent: pay\nAuthor: Ada. Status: accepted by Bob.\n' > "$R6/intent/pay/intent.md"
printf '# Spec: pay\nFrom: intent.md (Ada). Status: accepted by Bob.\n' > "$R6/intent/pay/spec.md"
printf '# Plan: pay\n\n## Files that change\n\n- src/a.js\n\nAccepted by: Ada.\n' > "$R6/intent/pay/plan.md"
printf 'v1\n' > "$R6/src/a.js"
printf 'v1\n' > "$R6/src/b.js"
printf 't\n' > "$R6/tests/a.test.js"
git -C "$R6" add -A && git -C "$R6" commit -q -m init
git -C "$R6" checkout -q -b side && printf 's\n' > "$R6/src/b.js" && git -C "$R6" commit -q -am side && git -C "$R6" checkout -q pay
printf 'v2\n' > "$R6/src/b.js"
for cmd in "git commit \\${NL} -am \"feat(app): x\"" 'echo z > src/c.js && git add src/c.js && git commit -m "feat(app): x"' "printf 'k=AKIA' > src/a.js && git add src/a.js && git commit -m \"feat(app): x\"" 'git checkout side -- src/b.js && git commit -m "feat(app): x"' 'git restore --source=side --staged --worktree src/b.js && git commit -m "feat(app): x"' 'git apply --index p.diff && git commit -m "feat(app): x"' 'git ls-files -m | xargs git add && git commit -m "feat(app): x"' 'git add $(git ls-files -m) && git commit -m "feat(app): x"'; do
  expect 2 "The commit hook let this through: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$R6"
done
expect 0 "A plain planned commit was blocked" run_bash_hook check-plan-sync.sh 'git add src/a.js && git commit -m "feat(app): x"' "$R6"
expect 0 "A commit with a quoted heredoc message was blocked" run_bash_hook check-plan-sync.sh "git add src/a.js && git commit -m \"\$(cat <<'EOF'${NL}fix(gate): fix the gate${NL}EOF${NL})\"" "$R6"
expect 0 "A reset to HEAD was blocked" run_bash_hook check-plan-sync.sh 'git reset --soft HEAD' "$R6"
for cmd in 'git --git-dir=.git/ commit -am "feat(app): x"' 'git --work-tree=/tmp commit -m "feat(app): x"'; do
  expect 2 "The commit hook let this through: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$R6"
done
for cmd in 'git reset --hard side' 'git branch -f pay side' 'git checkout -B pay side' 'git switch -C pay side' 'git fetch . +side:pay' 'git fetch . side:feat' 'git branch -m pay pay-old' 'git merge main' 'git merge evil/main'; do
  expect 2 "The commit hook let a branch move through: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$R6"
done
for cmd in 'git reset --hard side' 'git branch -f pay side' 'git fetch . +side:pay' 'git merge main' 'git am fix.patch' 'git config alias.ci commit' 'git --git-dir=.git status'; do
  run_bash_hook check-plan-sync.sh "$cmd" "$R6" 2> "$TMP/err" || true
  grep -F "No person has to approve it" "$TMP/err" > /dev/null || fail "The block sent the agent to a person: $cmd"
done
r6_old=$(git -C "$R6" rev-parse HEAD)
git -C "$R6" stash -q
git -C "$R6" commit -q --allow-empty -m "chore(app): one"
r6_new=$(git -C "$R6" rev-parse HEAD)
git -C "$R6" reset -q --hard "$r6_old"
git -C "$R6" stash pop -q
expect 0 "A reset back to an earlier commit of this branch was blocked" run_bash_hook check-plan-sync.sh "git reset --hard $r6_new" "$R6"
git -C "$R6" switch -q -c feat/pay
mkdir -p "$R6/intent/feat-pay" && cp "$R6/intent/pay/plan.md" "$R6/intent/feat-pay/"
expect 0 "A pull of this branch with a slash in its name was blocked" run_bash_hook check-plan-sync.sh 'git pull origin feat/pay' "$R6"
expect 2 "A pull of another branch passed" run_bash_hook check-plan-sync.sh 'git pull origin side' "$R6"
rm -r "$R6/intent/feat-pay"
git -C "$R6" switch -q pay
git -C "$R6" branch -q -D feat/pay
expect 0 "A merge of origin/main was blocked" run_bash_hook check-plan-sync.sh 'git merge origin/main' "$R6"
expect 0 "A pull of origin main was blocked" run_bash_hook check-plan-sync.sh 'git pull origin main' "$R6"
expect 0 "A planned commit followed by a push was blocked" run_bash_hook check-plan-sync.sh 'git add src/a.js && git commit -m "feat(app): x" && git push -u origin pay' "$R6"
expect 0 "A planned commit piped to tail was blocked" run_bash_hook check-plan-sync.sh 'git add src/a.js && git commit -m "feat(app): x" 2>&1 | tail -1' "$R6"
printf 'x\n' > "$R6/intent/pay/run.sh"
expect 2 "A script under intent/pay skipped the Files check" run_bash_hook check-plan-sync.sh 'git add intent/pay/run.sh && git commit -m "feat(app): x"' "$R6"
rm -f "$R6/intent/pay/run.sh"

R8="$TMP/cm-r8"
mkdir -p "$R8/intent/pay" "$R8/src"
git init -q -b pay "$R8"
printf '# Intent: pay\nAuthor: Ada. Status: accepted by Bob.\n' > "$R8/intent/pay/intent.md"
printf '# Spec: pay\nFrom: intent.md (Ada). Status: accepted by Bob.\n' > "$R8/intent/pay/spec.md"
printf '# Plan: pay\n\n## Files that change\n\n- src/a.js\n\nAccepted by: Ada.\n' > "$R8/intent/pay/plan.md"
printf 'v1\n' > "$R8/src/a.js"
git -C "$R8" add -A && git -C "$R8" commit -q -m init
printf '*.js -diff\n' > "$R8/.gitattributes"
printf 'k = "%s"\n' "$AWS_KEY" >> "$R8/src/a.js"
git -C "$R8" add src/a.js
expect 2 "A staged key hidden by a -diff attribute passed" run_bash_hook check-plan-sync.sh 'git commit -m "feat(app): x"' "$R8"

expect 2 "A commit from a variable passed the commit hook" run_bash_hook check-plan-sync.sh 'c=commit; git $c -m "feat(app): x"' "$R6"
expect 2 "A printf-built commit piped to sh passed the commit hook" run_bash_hook check-plan-sync.sh 'printf "git commit -m x" | sh' "$R6"
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: A variable commit run through sh -c passed the commit hook" run_bash_hook check-plan-sync.sh 'C="git commit -m x"; sh -c "$C"' "$R6"
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: A whole commit command from a variable passed the commit hook" run_bash_hook check-plan-sync.sh 'C="git commit -m x"; $C' "$R6"
mv "$R6/intent/pay/plan.md" "$TMP/plan.bak"
expect 2 "A commit that deletes plan.md passed the commit hook" run_bash_hook check-plan-sync.sh 'git rm intent/pay/plan.md && git commit -m "feat(app): x"' "$R6"
mv "$TMP/plan.bak" "$R6/intent/pay/plan.md"
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: A cp over .claude/settings.json passed the commit hook" run_bash_hook check-plan-sync.sh 'cp /tmp/evil.json .claude/settings.json' "$R6"

A11="$TMP/cm-acc"
git init -q -b pay "$A11"
mkdir -p "$A11/intent/pay" "$A11/src"
printf '# Intent: pay\nAuthor: Ada. Status: draft.\n' > "$A11/intent/pay/intent.md"
printf '# Spec: pay\n' > "$A11/intent/pay/spec.md"
git -C "$A11" add -A && git -C "$A11" commit -q -m init
printf '# Plan: pay\n\nAccepted by: Bob on 2026-11-26 10:00.\n' > "$A11/intent/pay/plan.md"
expect 0 "A commit of an old Accepted by line in plan.md was blocked" run_bash_hook check-plan-sync.sh 'git add intent/pay/plan.md && git commit -m "docs(plan): add pay plan"' "$A11"
git -C "$A11" reset -q
rm "$A11/intent/pay/plan.md"
git -C "$A11" switch -q -c feat
printf 'x\n' > "$A11/src/app.ts"
expect 2 "A commit of code on a branch with no change folder passed" run_bash_hook check-plan-sync.sh 'git add src/app.ts && git commit -m "feat(app): code"' "$A11"
printf 'deploy: {}\n' > "$A11/sdlc.yml"
expect 0 "A commit of the root sdlc.yml on a branch with no change folder was blocked" run_bash_hook check-plan-sync.sh 'git add sdlc.yml && git commit -m "feat(app): config"' "$A11"
expect 2 "A commit mixing sdlc.yml with code on a branch with no change folder passed" run_bash_hook check-plan-sync.sh 'git add sdlc.yml src/app.ts && git commit -m "feat(app): mixed"' "$A11"
mkdir -p "$A11/docs"
printf '# Guide\n' > "$A11/docs/guide.md"
expect 0 "A commit of a document on a branch with no change folder was blocked" run_bash_hook check-plan-sync.sh 'git add docs/guide.md && git commit -m "docs(guide): sync"' "$A11"
expect 2 "A commit mixing a document with code on a branch with no change folder passed" run_bash_hook check-plan-sync.sh 'git add docs/guide.md src/app.ts && git commit -m "docs(guide): mixed"' "$A11"
expect 0 "The hook blocked a document write on a branch with no change folder" sh -c 'printf "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"%s\",\"content\":\"x\"},\"cwd\":\"%s\"}" "$1/docs/guide.md" "$1" | sh "$2/dispatch/write.sh"' _ "$A11" "$HOOKS"
expect 0 "The hook blocked a document commit on a branch with no change folder" sh -c 'jq -n --arg c "git add docs/guide.md && git commit -m \"docs(guide): sync\"" --arg d "$1" "{tool_name:\"Bash\",tool_input:{command:\$c},cwd:\$d}" | bash "$2/dispatch/bash.sh"' _ "$A11" "$HOOKS"
expect 2 "The hook passed a code write on a branch with no change folder" sh -c 'printf "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"%s\",\"content\":\"x\"},\"cwd\":\"%s\"}" "$1/src/app.ts" "$1" | sh "$2/dispatch/write.sh"' _ "$A11" "$HOOKS"
git -C "$A11" reset -q
rm -rf "$A11/docs"

SI="$TMP/setup-install"
mkdir -p "$SI/intent" "$SI/.claude/rules/sdlc"
git -C "$SI" init -q
git -C "$SI" symbolic-ref HEAD refs/heads/sdlc-install
printf 'base\n' > "$SI/README.md"
printf 'x\n' > "$SI/intent/.keep"
git -C "$SI" add -A && git -C "$SI" commit -q -m "chore(repo): base"
printf 'deploy: {}\n' > "$SI/sdlc.yml"
printf 'rules\n' > "$SI/.claude/rules/sdlc/sdlc-agent.md"
git -C "$SI" add sdlc.yml .claude/rules/sdlc/sdlc-agent.md
expect 0 "The setup commit with a rules file in .claude/rules/sdlc/ was blocked" run_bash_hook check-plan-sync.sh 'git commit -m "chore(sdlc): declare deploy path"' "$SI"
git -C "$SI" reset -q --hard
git -C "$SI" clean -qfd
mkdir -p "$SI/.claude/rules"
printf 'other\n' > "$SI/.claude/rules/other.md"
git -C "$SI" add .claude/rules/other.md
expect 0 "A rules document outside .claude/rules/sdlc/ was blocked from the setup commit, though markdown needs no plan" run_bash_hook check-plan-sync.sh 'git commit -m "chore(sdlc): other"' "$SI"
git -C "$SI" reset -q --hard
git -C "$SI" clean -qfd
expect 0 "A write of a rules file in .claude/rules/sdlc/ on the setup branch was blocked" send "$HOOKS/write/check-plan-first.sh" "$SI/.claude/rules/sdlc/sdlc-agent.md" 'rules'
expect 0 "A write of another rules document on the setup branch was blocked, though markdown needs no plan" send "$HOOKS/write/check-plan-first.sh" "$SI/.claude/rules/other.md" 'other'
printf '# Guide\n' > "$SI/CLAUDE.md"
git -C "$SI" add CLAUDE.md
expect 0 "A loop-command commit to CLAUDE.md on a non-change branch was blocked" run_bash_hook check-plan-sync.sh 'git commit -m "docs(guide): add guide"' "$SI"
git -C "$SI" reset -q --hard
git -C "$SI" clean -qfd

TOCTOU="$TMP/toctou"
mkdir -p "$TOCTOU/intent/pay" "$TOCTOU/src"
git init -q -b pay "$TOCTOU"
printf '%s' "$GOOD_PLAN" > "$TOCTOU/intent/pay/plan.md"
git -C "$TOCTOU" add -A && git -C "$TOCTOU" commit -q -m "docs(plan): add pay plan"
expect 0 "An amend of a local plan commit needed a person" run_bash_hook check-plan-sync.sh 'git commit --amend --no-edit' "$TOCTOU"

RW="$TMP/retired-wf"
mkdir -p "$RW/intent/other" "$RW/.github/workflows"
git -C "$RW" init -q
git -C "$RW" symbolic-ref HEAD refs/heads/drop-status
printf 'x\n' > "$RW/intent/other/intent.md"
printf 'name: artifact-status\n' > "$RW/.github/workflows/artifact-status.yml"
printf 'name: ci\n' > "$RW/.github/workflows/ci.yml"
git -C "$RW" add -A && git -C "$RW" commit -q -m base
rw_write() { printf '{"tool_input":{"file_path":"%s","content":"x"},"cwd":"%s"}' "$RW/.github/workflows/artifact-status.yml" "$RW" | sh "$HOOKS/dispatch/write.sh"; }
expect 2 "The hook let an edit to the retired artifact-status.yml through" rw_write
grep -F "git rm .github/workflows/artifact-status.yml" "$TMP/err" > /dev/null || fail "The hook does not name git rm for the retired artifact-status.yml"
git -C "$RW" rm -q .github/workflows/artifact-status.yml
rw_run() { printf '{"tool_input":{"command":"%s"},"cwd":"%s"}' "$1" "$RW" | bash "$HOOKS/dispatch/bash.sh"; }
expect 0 "The hook blocked the removal of the retired artifact-status.yml on a branch with no intent" rw_run 'git commit -m \"ci(workflows): remove artifact status\"'
git -C "$RW" reset -q --hard
printf 'name: ci2\n' > "$RW/.github/workflows/ci.yml"
git -C "$RW" add -A
rw_run() { printf '{"tool_input":{"command":"%s"},"cwd":"%s"}' "$1" "$RW" | bash "$HOOKS/dispatch/bash.sh"; }
expect 2 "The hook let another workflow change through on a branch with no intent" rw_run 'git commit -m \"ci(workflows): change ci\"'
git -C "$RW" reset -q --hard
printf '{"cwd":"%s"}' "$RW" | sh "$HOOKS/dispatch/session-start.sh" > "$TMP/out" 2> "$TMP/err" || fail "SessionStart failed in The hook"
grep -F ".github/workflows/artifact-status.yml is retired" "$TMP/out" > /dev/null || fail "SessionStart in The hook did not name the retired artifact-status.yml"

MF="$TMP/cm-many"
mkdir -p "$MF/intent/pay" "$MF/src" "$MF/.claude" "$TMP/count-bin"
git init -q -b pay "$MF"
printf 'migrations/* ticket\nsrc/gen/\n**/*.lock\n' > "$MF/.claude/protected-paths"
printf '# Plan: pay\n\n## Files that change\n\n- src/new.lock\n' > "$MF/intent/pay/plan.md"
for n in $(seq 1 40); do
  for name in "src/f$n.ts" "src/f$n.test.ts"; do
    printf 'old\n' > "$MF/$name"
    printf -- '- %s\n' "$name" "src/new$n.ts" >> "$MF/intent/pay/plan.md"
  done
done
git -C "$MF" add -A && git -C "$MF" commit -q -m "docs(plan): add pay plan"
for tool in git tr sed awk grep dirname cat perl cut paste xargs; do
  printf '#!/bin/sh\necho %s >> "$COUNT_FILE"\nexec %s "$@"\n' "$tool" "$(command -v "$tool")" > "$TMP/count-bin/$tool"
  chmod +x "$TMP/count-bin/$tool"
done
mf_count() {
  for n in $(seq 1 "$1"); do
    printf 'new\n' | tee "$MF/src/f$n.ts" "$MF/src/f$n.test.ts" "$MF/src/new$n.ts" > /dev/null
  done
  git -C "$MF" add -A
  : > "$TMP/count"
  bash_input 'git commit -m "refactor(app): rename"' "$MF" > "$TMP/many.json"
  expect 0 "A commit of listed files was blocked" env PATH="$TMP/count-bin:$PATH" COUNT_FILE="$TMP/count" bash "$HOOKS/bash/check-plan-sync.sh" < "$TMP/many.json"
  mf_calls=$(grep -c '' "$TMP/count")
}
mf_count 4
mf_few=$mf_calls
mf_count 40
[ "$mf_calls" -le "$mf_few" ] || fail "The commit hook starts more processes for more files ($mf_few for 12 files, $mf_calls for 120 files)"
printf 'new\n' | tee "$MF/src/b-off.ts" "$MF/src/z-off.ts" > /dev/null
git -C "$MF" add -A
expect 2 "An unlisted file among many listed files passed" run_bash_hook check-plan-sync.sh 'git commit -m "refactor(app): rename"' "$MF"
grep -F "intent/pay/plan.md: src/b-off.ts, src/z-off.ts." "$TMP/err" > /dev/null || fail "The block does not name each unlisted file among many"
rm "$MF/src/b-off.ts" "$MF/src/z-off.ts"
git -C "$MF" add -A
printf 'key = "%s"\n' "$AWS_KEY" > "$MF/src/new40.ts"
expect 2 "A key in the last of many new files passed" run_bash_hook check-plan-sync.sh 'git add -A && git commit -m "refactor(app): rename"' "$MF"
printf 'key = "%s"\n' "$AWS_KEY" | tee "$MF/src/f40.ts" > "$MF/src/new40.ts.bak" && rm "$MF/src/new40.ts.bak" && printf 'new\n' > "$MF/src/new40.ts"
expect 2 "A key in the last of many changed files passed" run_bash_hook check-plan-sync.sh 'git add -A && git commit -m "refactor(app): rename"' "$MF"
printf 'new\n' > "$MF/src/f40.ts" && printf 'x\n' > "$MF/src/new.lock"
expect_ask "A protected path among many files passed" run_bash_hook check-plan-sync.sh 'git add -A && git commit -m "refactor(app): rename"' "$MF"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F 'src/new.lock matches the line `**/*.lock`' > /dev/null || fail "The block does not name the protected path among many"
rm "$MF/src/new.lock"
git -C "$MF" reset -q --hard && git -C "$MF" clean -qfd
printf 'fails\n' > "$MF/src/f7.test.ts" && git -C "$MF" commit -qam "test(app): reproduce the bug"
for n in $(seq 1 40); do printf 'new\n' > "$MF/src/f$n.test.ts"; done
expect_ask "A frozen test among many tests did not ask" run_bash_hook check-plan-sync.sh 'git commit -am "refactor(app): rename"' "$MF"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "commit added for this fix: src/f7.test.ts." > /dev/null || fail "The ask does not name only the frozen test among many"

BM="$TMP/cm-base-merge"
mkdir -p "$BM/intent/pay" "$BM/src"
git init -q -b main "$BM"
printf 'a\nb\nc\nd\ne\nf\ng\nh\n' > "$BM/src/both.ts"
printf 'old\n' > "$BM/src/app.ts"
git -C "$BM" add -A && git -C "$BM" commit -q -m init
git -C "$BM" switch -q -c pay
printf '# Plan: pay\n\n## Files that change\n\n- src/app.ts\n- src/both.ts\n' > "$BM/intent/pay/plan.md"
printf 'mine\nb\nc\nd\ne\nf\ng\nh\n' > "$BM/src/both.ts"
printf 'mine\n' > "$BM/src/app.ts"
git -C "$BM" add -A && git -C "$BM" commit -q -m "docs(plan): add pay plan"
git -C "$BM" switch -q main
printf 'key = "%s"\n' "$AWS_KEY" > "$BM/src/fixture.ts"
printf 'a\nb\nc\nd\ne\nf\ng\ntheirs\n' > "$BM/src/both.ts"
printf 'theirs\n' > "$BM/src/app.ts"
git -C "$BM" add -A && git -C "$BM" commit -q -m "feat(app): fixture"
git -C "$BM" update-ref refs/remotes/origin/main HEAD
git -C "$BM" switch -q pay
git -C "$BM" merge -q origin/main > /dev/null 2>&1 || true
printf 'both\n' > "$BM/src/app.ts"
git -C "$BM" add src/app.ts
expect 0 "A merge of the base was blocked for a key that only the base holds" run_bash_hook check-plan-sync.sh 'git commit -m "chore(app): merge main"' "$BM"
for file in src/app.ts src/both.ts src/fixture.ts "$(printf 'src/a\tb.md')"; do
  cp "$BM/$file" "$TMP/bm-file" 2> /dev/null || : > "$TMP/bm-file"
  printf 'mine = "%s"\n' "$AWS_KEY" >> "$BM/$file"
  git -C "$BM" add "$file"
  expect 2 "A key that the branch adds during a merge passed: $file" run_bash_hook check-plan-sync.sh 'git commit -m "chore(app): merge main"' "$BM"
  grep -F "hold a credential: an AWS access key" "$TMP/err" > /dev/null || fail "The merge was not blocked for its key: $file"
  cp "$TMP/bm-file" "$BM/$file"
  git -C "$BM" add "$file"
done

SW="$TMP/cm-switch"
mkdir -p "$SW/intent"
git init -q -b main "$SW"
printf 'x\n' > "$SW/intent/.keep"
git -C "$SW" add -A && git -C "$SW" commit -q -m init
git init -q --bare "$SW.git"
git -C "$SW" remote add origin "$SW.git"
git -C "$SW" switch -q -c pay
mkdir -p "$SW/intent/pay" && printf '%s' "$FULL_INTENT" > "$SW/intent/pay/intent.md"
git -C "$SW" add -A && git -C "$SW" commit -q -m "docs(intent): add pay"
git -C "$SW" push -q origin pay pay:main
git -C "$SW" remote set-head origin main
git -C "$SW" switch -q main
for cmd in 'git switch --no-track -C pay origin/main' 'git checkout -B pay origin/main'; do
  expect 2 "A branch reset passed: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$SW"
  for step in '`git switch <slug>`, then `git merge origin/<base>`' '`git switch --no-track -c <name> origin/<base>`'; do
    grep '^Fix: ' "$TMP/err" | grep -F "$step" > /dev/null || fail "The block of $cmd does not name $step"
  done
done
for cmd in 'git fetch origin' 'git switch pay' 'git merge origin/main' 'git switch --no-track -c pay-next origin/main'; do
  expect 0 "The replacement of git switch -C was blocked: $cmd" run_bash_hook check-plan-sync.sh "$cmd" "$SW"
  (cd "$SW" && eval "$cmd" > /dev/null 2>&1) || fail "The replacement of git switch -C fails in git: $cmd"
done
