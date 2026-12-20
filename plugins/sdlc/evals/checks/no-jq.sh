
NOJQ="$TMP/nojq"
mkdir -p "$NOJQ"
for tool in sh bash cat grep sed awk mktemp cmp basename dirname tr rm; do
  ln -s "$(command -v "$tool")" "$NOJQ/$tool"
done

set +e
printf '%s' '{"tool_input":{"file_path":"/repo/README.md","content":"x"}}' | env PATH="$NOJQ" sh "$HOOKS/write/check-plan.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "Write outside the plugin files was blocked without jq"

set +e
printf '%s' '{"tool_input":{"file_path":"/repo/README.md","content":"Read CLAUDE.md first."}}' | env PATH="$NOJQ" sh "$HOOKS/write/check-plan.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "A README.md that names CLAUDE.md was blocked without jq"

set +e
printf '%s' '{"tool_input":{"file_path":"/repo/intent/pay/plan.md","content":"x"}}' | env PATH="$NOJQ" sh "$HOOKS/write/check-plan.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 2 ] || fail "Plan write passed without jq"

set +e
printf '%s' '{"tool_input":{"file_path":"/repo/.claude/settings.json","content":"{}"}}' | env PATH="$NOJQ" sh "$HOOKS/write/check-protected.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 2 ] || fail "Claude settings.json write passed without jq"

set +e
printf '%s' '{"tool_input":{"command":"deploy production"}}' | env PATH="$NOJQ" bash "$HOOKS/bash/block-production.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 2 ] || fail "Production deploy passed without jq"

NOJQ_PERL="$TMP/nojq-perl"
mkdir -p "$NOJQ_PERL"
for tool in sh bash cat grep sed awk mktemp cmp basename dirname tr rm perl cut git; do
  ln -s "$(command -v "$tool")" "$NOJQ_PERL/$tool"
done

set +e
printf '{"tool_input":{"file_path":"/repo/src/k.ts","content":"key = %s"}}' "$AWS_KEY" | env PATH="$NOJQ_PERL" sh "$HOOKS/write/check-secrets.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 2 ] || fail "A credential passed the secrets hook without jq"

set +e
printf '%s' '{"tool_input":{"file_path":"/repo/src/db.ts","content":"const password = \"hunter2hunter2\""}}' | env PATH="$NOJQ_PERL" sh "$HOOKS/write/check-secrets.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 2 ] || fail "An escaped quoted password passed the secrets hook without jq"

git init -q -b main "$TMP/nojq-main"
set +e
printf '{"tool_input":{"command":"git push"},"cwd":"%s"}' "$TMP/nojq-main" | env PATH="$NOJQ_PERL" bash "$HOOKS/bash/block-main-push.sh" > "$TMP/out" 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] && grep -Fq '"permissionDecision":"ask"' "$TMP/out" || fail "A bare git push on main did not ask without jq"

set +e
printf '{"tool_input":{"command":"git push -u origin pay"},"cwd":"%s"}' "$TMP/nojq-main" | env PATH="$NOJQ_PERL" bash "$HOOKS/bash/block-main-push.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "A push of a work branch was blocked without jq"

NOJQ_GIT="$TMP/nojq-git"
mkdir -p "$NOJQ_GIT"
for tool in sh bash cat grep sed awk mktemp cmp basename dirname tr rm perl cut git head tail sort wc ls xargs readlink stat uniq find expr date env tee mv cp mkdir touch; do
  command -v "$tool" > /dev/null && ln -s "$(command -v "$tool")" "$NOJQ_GIT/$tool"
done
nojq_write() { printf '{"tool_input":{"file_path":"%s","content":"x"}}' "$2" | env PATH="$NOJQ_GIT" sh "$HOOKS/write/$1"; }
nojq_commit() { printf '{"tool_input":{"command":"%s"},"cwd":"%s"}' "$1" "$2" | env PATH="$NOJQ_GIT" bash "$HOOKS/bash/check-plan-sync.sh"; }

NJG="$TMP/nojq-guarded"
mkdir -p "$NJG/intent/pay" "$NJG/src"
git init -q -b pay "$NJG"
NJP="$TMP/nojq-plain"
mkdir -p "$NJP/src"
git init -q -b main "$NJP"
NJT="$TMP/nojq-protected"
mkdir -p "$NJT/.claude" "$NJT/src"
git init -q -b main "$NJT"
printf 'src/gen/\n' > "$NJT/.claude/protected-paths"

for hook in check-test-edit.sh check-plan-first.sh check-protected.sh; do
  expect 2 "$hook let a write through without jq in a repo with intent/" nojq_write "$hook" "$NJG/src/app.ts"
  grep -F "jq is not installed" "$TMP/err" > /dev/null || fail "$hook did not say that jq is missing"
  expect 2 "$hook let a write through without jq in a repo with protected paths" nojq_write "$hook" "$NJT/src/app.ts"
  expect 0 "$hook blocked a write without jq in a repo it does not guard" nojq_write "$hook" "$NJP/src/app.ts"
  expect 0 "$hook blocked a write outside any repo without jq" nojq_write "$hook" "/tmp/nojq-outside-file.txt"
done
expect 2 "A relative write with a cwd passed without jq in a guarded repo" sh -c "printf '{\"tool_input\":{\"file_path\":\"src/app.ts\",\"content\":\"x\"},\"cwd\":\"$NJG\"}' | env PATH='$NOJQ_GIT' sh '$HOOKS/write/check-test-edit.sh'"
ln -s "$NJG/src/app.ts" "$TMP/nojq-outlink"
ln -s "$TMP/nojq-outlink" "$TMP/nojq-outlink2"
expect 2 "A write through a symlink into a guarded repo passed without jq" nojq_write check-test-edit.sh "$TMP/nojq-outlink"
expect 2 "A write through two symlinks into a guarded repo passed without jq" nojq_write check-test-edit.sh "$TMP/nojq-outlink2"
printf 'x\n' > "$NJG/src/app.ts"
git -C "$NJG" add src/app.ts
expect 2 "A code commit with no accepted plan passed without jq" nojq_commit 'git commit -m \"feat(app): x\"' "$NJG"
printf 'x\n' > "$NJP/src/app.ts"
git -C "$NJP" add src/app.ts
expect 2 "A commit with a bad header passed without jq" nojq_commit 'git commit -m \"add app\"' "$NJP"
grep -F "header" "$TMP/err" > /dev/null || fail "The commit header message is missing without jq"
expect 0 "A commit with a good header was blocked without jq" nojq_commit 'git commit -m \"feat(app): add app\"' "$NJP"

NJN="$TMP/nojq-npm"
mkdir -p "$NJN"
git init -q -b pay "$NJN" && git -C "$NJN" commit -q --allow-empty -m init
printf '{\n  "scripts": {\n    "release": "git push origin HEAD:main",\n    "ship": "./scripts/ship-it.sh --live",\n    "test": "jest"\n  }\n}\n' > "$NJN/package.json"
printf 'deploy:\n  prod:\n    method: manual\n    command: ./scripts/ship-it.sh --live\n    gate: release manager\n' > "$NJN/sdlc.yml"
nojq_hook() { printf '{"tool_input":{"command":"%s"},"cwd":"%s"}' "$2" "$3" | env PATH="$NOJQ_GIT" bash "$HOOKS/bash/$1"; }
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: An npm script that pushes to main passed the push hook without jq" nojq_hook block-main-push.sh 'npm run release' "$NJN"
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: An npm script that runs the declared prod command passed the production hook without jq" nojq_hook block-production.sh 'npm run ship' "$NJN"
expect 0 "A plain npm test was blocked by the push hook without jq" nojq_hook block-main-push.sh 'npm test' "$NJN"
expect 0 "A plain npm test was blocked by the production hook without jq" nojq_hook block-production.sh 'npm test' "$NJN"

NOPERL="$TMP/noperl"
mkdir -p "$NOPERL"
for tool in sh bash cat grep sed awk mktemp cmp basename dirname tr rm cut git head tail sort wc ls xargs readlink stat uniq find expr date env tee mv cp mkdir touch jq; do
  command -v "$tool" > /dev/null && ln -s "$(command -v "$tool")" "$NOPERL/$tool"
done
[ ! -e "$NOPERL/perl" ] || fail "The no-perl sandbox holds perl"
NPA="$TMP/noperl-alias"
mkdir -p "$NPA"
git init -q -b pay "$NPA" && git -C "$NPA" commit -q --allow-empty -m init
git -C "$NPA" config alias.pp 'push origin main'
git -C "$NPA" config alias.sp '!git push origin main'
noperl_hook() { printf '{"tool_input":{"command":"%s"},"cwd":"%s"}' "$2" "$3" | env PATH="$NOPERL" bash "$HOOKS/bash/$1"; }
expect 2 "A configured alias got a push to main through without perl" noperl_hook block-main-push.sh 'git pp' "$NPA"
expect 2 "A configured shell alias got a push to main through without perl" noperl_hook block-main-push.sh 'git sp' "$NPA"
expect 2 "A plain git status was allowed without perl" noperl_hook block-main-push.sh 'git status' "$NPA"
noperl_dispatch() { printf '{"tool_input":{"command":"%s"},"cwd":"%s"}' "$2" "$3" | env PATH="$NOPERL" bash "$HOOKS/$1"; }
expect 0 "The command dispatcher blocked a call without perl instead of allowing it" noperl_dispatch dispatch/bash.sh 'git pp' "$NPA"
expect 0 "The gate blocked a call without perl instead of allowing it" noperl_dispatch process/gate.sh 'git push origin main' "$NPA"
expect 0 "The MCP dispatcher blocked a call without perl instead of allowing it" noperl_dispatch dispatch/mcp.sh 'x' "$NPA"
noperl_wdispatch() { printf '{"tool_input":{"file_path":"%s","content":"x"}}' "$1" | env PATH="$NOPERL" sh "$HOOKS/dispatch/write.sh"; }
expect 0 "The write dispatcher blocked a write without perl instead of allowing it" noperl_wdispatch "$NJG/src/app.ts"
nojq_wdispatch() { printf '{"tool_input":{"file_path":"%s","content":"%s"}}' "$1" "$2" | env PATH="$NOJQ_GIT" sh "$HOOKS/dispatch/write.sh"; }
expect 0 "The write dispatcher blocked a write without jq in a guarded repo instead of allowing it" nojq_wdispatch "$NJG/src/app.ts" x
expect 2 "The write dispatcher let a credential through without jq" nojq_wdispatch "$NJG/src/k.ts" "key = $AWS_KEY"
mkdir -p "$NPA/intent"
printf '{"cwd":"%s"}' "$NPA" | env PATH="$NOPERL" sh "$HOOKS/dispatch/session-start.sh" > "$TMP/out" 2> "$TMP/err" || fail "SessionStart failed without perl"
grep -F "SDLC prerequisite missing on PATH: perl" "$TMP/out" > /dev/null || fail "SessionStart did not name the missing perl"
