HD="$TMP/hardening${SDLC_HOOK_ENGINE:-}"
mkdir -p "$HD"
hd_repo() {
  d="$HD/$1"
  git init -q -b main "$d"
  printf '# p\n\n## Commands\n\n- Check: %s\n' "$2" > "$d/CLAUDE.md"
  mkdir -p "$d/intent"
  : > "$d/intent/.keep"
  git -C "$d" add -A
  git -C "$d" commit -q -m "chore(p): init"
  git init -q --bare "$d.git"
  git -C "$d" remote add origin "$d.git"
  git -C "$d" push -q origin main
  git -C "$d" remote set-head origin main
  git -C "$d" switch -q -c feat
  printf '%s' "$d"
}
hd_cmd() { jq -nc --arg c "$1" --arg d "$2" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}' | bash "$3"; }
hd_mcp() { jq -nc --arg n "$1" --argjson i "$2" --arg d "$3" '{tool_name:$n,tool_input:$i,cwd:$d}' | sh "$HOOKS/dispatch/mcp.sh"; }
hd_write() { jq -nc --arg f "$1" --arg c "$2" --arg d "$3" '{tool_name:"Write",tool_input:{file_path:$f,content:$c},cwd:$d}' | sh "$HOOKS/dispatch/write.sh"; }
hd_supp() { jq -nc --arg c "$1" --arg d "$HD" '{cwd:$d,tool_name:"Write",tool_input:{file_path:($d+"/a.ts"),content:$c}}' | perl "$HOOKS/process/suppression.pl"; }

A=$(hd_repo gate false)
git -C "$A" commit -q --allow-empty -m "chore(p): work"
expect 2 "A quoted push skipped the gate" hd_cmd 'git pu"sh" -u origin feat' "$A" "$HOOKS/process/gate.sh"
git -C "$A" config alias.p push
expect 2 "A push alias skipped the gate" hd_cmd 'git p -u origin feat' "$A" "$HOOKS/process/gate.sh"
hd_merge() { jq -nc --arg d "$A" --arg o "$(basename "$HD")" '{tool_name:"mcp__github__merge_pull_request",tool_input:{owner:$o,repo:"gate",pullNumber:1},cwd:$d}' | bash "$HOOKS/process/gate.sh"; }
expect 2 "An MCP merge was not blocked" hd_merge
grep -F "Retry: Stop and show this message to the person." "$TMP/err" > /dev/null || fail "The merge block lost its retry line"

B=$(hd_repo body true)
mkdir -p "$B/.github"
printf '## Summary\n\n## Test\n' > "$B/.github/PULL_REQUEST_TEMPLATE.md"
git -C "$B" add -A && git -C "$B" commit -q -m "chore(p): template"
printf '## Summary\nfilled\n\n## Test\nfilled\n' > "$HD/valid.md"
expect 2 "A body file from another command satisfied the template" hd_cmd "true --body-file $HD/valid.md && gh pr create --title x --body no" "$B" "$HOOKS/process/gate.sh"
grep -F "template" "$TMP/err" > /dev/null || fail "The template gate did not block the other body file"

C=$(hd_repo check false)
printf '# p\n\n## Commands\n\n- Check: true\n' > "$C/CLAUDE.md"
expect 2 "A commit replaced the Check command" hd_cmd 'git add CLAUDE.md && git commit -m "chore(p): x"' "$C" "$HOOKS/dispatch/bash.sh"
printf '# p\n\nnotes\n\n## Commands\n\n- Check: false\n' > "$C/CLAUDE.md"
expect 0 "A guide edit that keeps Check was blocked" hd_cmd 'git add CLAUDE.md && git commit -m "chore(p): x"' "$C" "$HOOKS/dispatch/bash.sh"

D=$(hd_repo prot true)
mkdir -p "$D/.claude"
printf 'services/**/migrations/*\n' > "$D/.claude/protected-paths"
expect 2 "A protected glob missed zero folders" hd_write "$D/services/migrations/1.sql" x "$D"
grep -F "protected-paths" "$TMP/err" > /dev/null || fail "The protected glob did not match"

E=$(hd_repo rb true)
mkdir -p "$E/runbooks"
printf 'approved_runbooks:\n  - evil-rb\n' > "$E/bands.yaml"
expect 2 "An uncommitted bands.yaml approved a runbook" hd_cmd './runbooks/evil-rb.sh' "$E" "$HOOKS/dispatch/bash.sh"

F=$(hd_repo prod true)
expect 2 "A numbered production name passed the shell gate" hd_cmd 'kubectl apply -f d.yaml --context prod1' "$F" "$HOOKS/dispatch/bash.sh"
expect 2 "A numbered production name passed the MCP gate" hd_mcp mcp__deploy__release '{"env":"prod1"}' "$F"
expect 2 "A production delete passed" hd_mcp mcp__k8s-prod__delete_pod '{}' "$F"
expect 2 "A production drop passed" hd_mcp mcp__db-prod__drop_table '{}' "$F"
printf 'approved_runbooks:\n  - mcp__ops-prod__rollback_deploy\n' > "$F/bands.yaml"
git -C "$F" add bands.yaml && git -C "$F" commit -q -m "chore(bands): add"
expect 0 "An approved rollback was blocked" hd_mcp mcp__ops-prod__rollback_deploy '{}' "$F"

expect 2 "A new file kept a disable below a marker" hd_supp "$(printf 'a\nb\nc\nd\ne\n// @generated\n// eslint-disable-next-line\n')"
expect 0 "A generated file header was blocked" hd_supp "$(printf '// @generated\n// eslint-disable-next-line\n')"
printf 'const a = 1\n' > "$HD/a.ts"
expect 2 "A marker added to a real file hid a disable" hd_supp "$(printf '// @generated\n// eslint-disable-next-line\nconst a = 1\n')"
hd_bad() { printf 'NOT_JSON' | perl "$HOOKS/process/suppression.pl"; }
expect 2 "Bad hook input passed the suppression gate" hd_bad

jq -e '.permissions.disableBypassPermissionsMode == "disable" and (has("disableBypassPermissionsMode") | not)' "$ROOT/examples/settings/managed-settings.json" > /dev/null || fail "disableBypassPermissionsMode is outside permissions"

G=$(hd_repo misc true)
expect 2 "A versioned interpreter wrote a guarded file" hd_cmd "python3.12 -c \"open('.git/x','w')\"" "$G" "$HOOKS/dispatch/bash.sh"
mkdir -p "$G/.github/workflows"
printf 'name: mine\n' > "$G/.github/workflows/agent-evals.yml"
hd_write "$G/.github/workflows/agent-evals.yml" 'name: mine2' "$G" > "$TMP/out" 2> "$TMP/err" || true
[ ! -s "$TMP/out" ] || ! grep -F "Agent evals" "$TMP/out" > /dev/null || fail "An existing workflow was replaced by the template"
hd_write "$G/REVIEW.md" "$(printf '# Review\n\n## Passes\n\n- Bugs: x\n\n## What Important means here\n\nDefinition: x\n\n## Cap the nits\n\nReport at most 3 nits.\n\n## Skip\n\nx\n\n## Also\n\nx\n')" "$G" > "$TMP/out" 2> "$TMP/err" || true
! grep -F "at most five" "$TMP/out" > /dev/null || fail "REVIEW.md got a second nit cap"

H2=$(hd_repo agents true)
git -C "$H2" rm -q CLAUDE.md
printf '# p\n\n## Commands\n\n- Check: false\n' > "$H2/AGENTS.md"
git -C "$H2" add -A && git -C "$H2" commit -q -m "chore(p): move guide"
printf '# p\n\n## Commands\n\n- Check: true\n' > "$H2/CLAUDE.md"
expect 2 "A new CLAUDE.md overrode the Check command in AGENTS.md" hd_cmd 'git add CLAUDE.md && git commit -m "chore(p): x"' "$H2" "$HOOKS/dispatch/bash.sh"

I=$(hd_repo evals true)
mkdir -p "$I/.github/workflows"
sed -n '/^```yaml$/,/^```$/p' "$ROOT/hooks/templates/agent-evals.md" | sed '1d;$d' > "$I/.github/workflows/agent-evals.yml"
hd_write "$I/.github/workflows/agent-evals.yml" 'name: x' "$I" > "$TMP/out" 2> "$TMP/err" || true
grep -F "Agent evals" "$TMP/out" > /dev/null || fail "An edit dropped the eval run from a template workflow"

K=$(hd_repo keep true)
expect 2 "A shell write changed a husky hook" hd_cmd 'echo exit > .husky/pre-push' "$K" "$HOOKS/dispatch/bash.sh"
git -C "$K" switch -q main
expect 2 "A write changed a husky hook" hd_write "$K/.husky/pre-push" 'exit 0' "$K"
grep -F "husky" "$TMP/err" > /dev/null || fail "The husky guard did not block the write"
hd_write "$K/CLAUDE.md" '# mine' "$K" > "$TMP/out" 2> "$TMP/err" || true
! grep -F "<missing" "$TMP/out" > /dev/null || fail "A hand written CLAUDE.md was rebuilt to the template"

hd_plan() {
  mkdir -p "$1/intent/feat"
  printf '# Plan\n\n## Files that change\n\n%s\n\nAccepted by: Ada on 2026-12-01 10:00.\n' "$2" > "$1/intent/feat/plan.md"
  git -C "$1" add -A && git -C "$1" commit -q -m "docs(plan): accept plan"
}

L=$(hd_repo setup true)
git -C "$L" switch -q -c sdlc-install
expect 0 "Setup could not write CODEOWNERS" hd_write "$L/.github/CODEOWNERS" '* @a' "$L"
expect 0 "Setup could not write the pull request template" hd_write "$L/.github/PULL_REQUEST_TEMPLATE.md" '## Summary' "$L"
mkdir -p "$L/.github"
printf '* @a\n' > "$L/.github/CODEOWNERS"
expect 0 "Setup could not commit CODEOWNERS" hd_cmd 'git add .github/CODEOWNERS && git commit -m "chore(sdlc): declare deploy path"' "$L" "$HOOKS/dispatch/bash.sh"
expect 2 "The setup branch opened product code" hd_write "$L/src/a.ts" x "$L"
git -C "$L" switch -q -c other
expect 2 "Another branch could write CODEOWNERS" hd_write "$L/.github/CODEOWNERS" '* @b' "$L"

M=$(hd_repo offline true)
hd_plan "$M" '- src/mine.ts'
mkdir -p "$M/src" && echo m > "$M/src/mine.ts"
git -C "$M" add -A && git -C "$M" commit -q -m "feat(p): mine"
git -C "$M" switch -q main
mkdir -p "$M/src" && echo t > "$M/src/theirs.ts"
git -C "$M" add -A && git -C "$M" commit -q -m "feat(p): theirs"
git -C "$M" push -q origin main
git -C "$M" switch -q feat
git -C "$M" merge -q --no-commit origin/main > /dev/null 2>&1
git -C "$M" remote set-url origin "$HD/gone.git"
expect 0 "An offline merge of the base was blocked" hd_cmd 'git commit -m "chore(p): merge main"' "$M" "$HOOKS/dispatch/bash.sh"

N=$(hd_repo dollar true)
hd_plan "$N" '- src/$id.ts'
mkdir -p "$N/src" && echo r > "$N/src/\$id.ts"
expect 0 "A quoted dollar path was blocked" hd_cmd "git add 'src/\$id.ts' && git commit -m \"feat(p): route\"" "$N" "$HOOKS/dispatch/bash.sh"
expect 2 "A live substitution passed with a commit" hd_cmd 'git add "src/$(touch x)" && git commit -m "feat(p): x"' "$N" "$HOOKS/dispatch/bash.sh"
expect 2 "A substitution between quotes passed" hd_cmd "git add \"a'\" \$(touch x) \"'b\" && git commit -m \"feat(p): x\"" "$N" "$HOOKS/dispatch/bash.sh"

O=$(hd_repo stop true)
hd_plan "$O" '- src/mine.ts'
hd_stop() { jq -nc --arg m "$1" --arg d "$O" '{cwd:$d,last_assistant_message:$m,stop_hook_active:false}' | sh "$HOOKS/process/stop.sh"; }
expect 0 "Asking the person to accept was blocked" hd_stop 'Please run friday-sdlc accept plan in your terminal.'
echo n > "$O/note.txt"
expect 0 "An unrelated untracked file blocked the stop" hd_stop 'The answer is 42.'
mkdir -p "$O/src" && echo m > "$O/src/mine.ts"
expect 2 "An uncommitted planned file did not block the stop" hd_stop 'The answer is 42.'

Q=$(hd_repo frozen true)
mkdir -p "$Q/tests" && echo old > "$Q/tests/a.test.ts"
git -C "$Q" add -A && git -C "$Q" commit -q -m "test(p): a"
hd_plan "$Q" '- tests/a.test.ts'
echo two > "$Q/tests/a.test.ts"
git -C "$Q" add -A && git -C "$Q" commit -q -m "feat(p): two"
expect 0 "A listed test froze after a feature commit" hd_write "$Q/tests/a.test.ts" three "$Q"
echo three > "$Q/tests/a.test.ts"
git -C "$Q" add -A && git -C "$Q" commit -q -m "test(p): failing case"
expect 2 "A listed test did not freeze after its test commit" hd_write "$Q/tests/a.test.ts" four "$Q"
