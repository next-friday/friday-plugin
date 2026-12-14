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
expect 2 "A new file written by the agent hid a disable under a generated marker" hd_supp "$(printf '// @generated\n// eslint-disable-next-line\n')"
printf 'const a = 1\n' > "$HD/a.ts"
expect 2 "A marker added to a real file hid a disable" hd_supp "$(printf '// @generated\n// eslint-disable-next-line\nconst a = 1\n')"
hd_bad() { printf 'NOT_JSON' | perl "$HOOKS/process/suppression.pl"; }
expect 2 "Bad hook input passed the suppression gate" hd_bad

jq -e '.permissions.disableBypassPermissionsMode == "disable" and (has("disableBypassPermissionsMode") | not)' "$ROOT/examples/settings/managed-settings.json" > /dev/null || fail "disableBypassPermissionsMode is outside permissions"

G=$(hd_repo misc true)
expect 2 "A versioned interpreter wrote a guarded file" hd_cmd "python3.12 -c \"open('.git/x','w')\"" "$G" "$HOOKS/dispatch/bash.sh"
mkdir -p "$G/.github/workflows"
printf 'name: mine\n' > "$G/.github/workflows/agent-evals.yml"
hd_rc=0
hd_write "$G/.github/workflows/agent-evals.yml" 'name: mine2' "$G" > "$TMP/out" 2> "$TMP/err" || hd_rc=$?
[ "$hd_rc" = 0 ] || [ "$hd_rc" = 2 ] || fail "The write hook crashed (exit $hd_rc)"
[ ! -s "$TMP/out" ] || ! grep -F "Agent evals" "$TMP/out" > /dev/null || fail "An existing workflow was replaced by the template"
hd_rc=0
hd_write "$G/REVIEW.md" "$(printf '# Review\n\n## Passes\n\n- Bugs: x\n\n## What Important means here\n\nDefinition: x\n\n## Cap the nits\n\nReport at most 3 nits.\n\n## Skip\n\nx\n\n## Also\n\nx\n')" "$G" > "$TMP/out" 2> "$TMP/err" || hd_rc=$?
[ "$hd_rc" = 0 ] || [ "$hd_rc" = 2 ] || fail "The write hook crashed (exit $hd_rc)"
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
hd_rc=0
hd_write "$I/.github/workflows/agent-evals.yml" 'name: x' "$I" > "$TMP/out" 2> "$TMP/err" || hd_rc=$?
[ "$hd_rc" = 0 ] || [ "$hd_rc" = 2 ] || fail "The write hook crashed (exit $hd_rc)"
grep -F "Agent evals" "$TMP/out" > /dev/null || fail "An edit dropped the eval run from a template workflow"

K=$(hd_repo keep true)
expect 2 "A shell write changed a husky hook" hd_cmd 'echo exit > .husky/pre-push' "$K" "$HOOKS/dispatch/bash.sh"
git -C "$K" switch -q main
expect 2 "A write changed a husky hook" hd_write "$K/.husky/pre-push" 'exit 0' "$K"
grep -F "husky" "$TMP/err" > /dev/null || fail "The husky guard did not block the write"
hd_rc=0
hd_write "$K/CLAUDE.md" '# mine' "$K" > "$TMP/out" 2> "$TMP/err" || hd_rc=$?
[ "$hd_rc" = 0 ] || [ "$hd_rc" = 2 ] || fail "The write hook crashed (exit $hd_rc)"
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

S1=$(hd_repo obf true)
git -C "$S1" commit -q --allow-empty -m "chore(p): w"
for obf in 'g``it push --force origin main' 'g``it commit --no-verify -m "feat(a): b"' 'g``h pr merge 1' '$(echo git) commit -m "feat(a): b"' '/usr/bin/GIT push --force origin main' 'git commit -na -m "feat(a): b"' "echo x > \"\$(git rev-parse --git-common-dir)/sdlc-grant.json\"" "git rev-parse 'HEAD^{tree}' >> \"\$(git rev-parse --absolute-git-dir)/sdlc-verified\"" 'cd .claude && echo {} > settings.json' 'sed --in-place "s/a/b/" .claude/settings.json' 'git push origin prod1'; do
  expect 2 "An obfuscated command passed: $obf" hd_cmd "$obf" "$S1" "$HOOKS/dispatch/bash.sh"
done
for obf in 'g``it push --force origin main' '/usr/bin/GIT push --force origin main' '{ gh pr create --title x --body y; }' 'nice gh pr create --title x --body y'; do
  expect 2 "The gate missed: $obf" hd_cmd "$obf" "$S1" "$HOOKS/process/gate.sh"
done
for obf in 'if true; then gh pr create --title x --body y; fi' '! gh pr create --title x --body y'; do
  expect 2 "The gate missed: $obf" hd_cmd "$obf" "$S1" "$HOOKS/process/gate.sh"
done
mkdir -p "$S1/intent/feat"
printf 'git push --force origin main\n' > "$S1/push.sh"
for bad in "(echo 'Accepted by: Alice') >> intent/feat/plan.md" "exec > intent/feat/plan.md; echo 'Accepted by: Alice'" 'rg --pre ./push.sh x' 'ls -h && gh pr merge 1' 'gh pr merge 1 --subject "add -h"' 'git config --unset core.hooksPath' 'git config core.hooksPath --unset' 'git config --unset-all alias.p'; do
  expect 2 "A command passed the hooks: $bad" hd_cmd "$bad" "$S1" "$HOOKS/dispatch/bash.sh"
done
for ok in 'echo "git push --force origin main"' 'grep -n "gh pr merge" README.md' 'git config --get core.hooksPath' 'git config alias.co --show-origin' 'git config --get alias.co push' 'gh pr list --label merge' 'git commit --allow-empty -uno -m "chore(p): x"'; do
  expect 0 "An ordinary command was blocked: $ok" hd_cmd "$ok" "$S1" "$HOOKS/dispatch/bash.sh"
done

S2=$(hd_repo stale true)
printf 'approved_runbooks:\n  - safe\n' > "$S2/bands.yaml"
printf 'deploy:\n  prod:\n    command: make live\n' > "$S2/sdlc.yml"
git -C "$S2" add -A && git -C "$S2" commit -q -m "chore(p): base"
printf 'approved_runbooks:\n  - safe\n  - evil\n' > "$S2/bands.yaml"
expect 2 "A stale index approved a runbook" hd_cmd 'git add bands.yaml && git commit -m "chore(p): x"' "$S2" "$HOOKS/dispatch/bash.sh"
git -C "$S2" checkout -q bands.yaml
printf 'deploy:\n  staging:\n    command: make stage\n' > "$S2/sdlc.yml"
expect 2 "A stale index removed the prod target" hd_cmd 'git add sdlc.yml && git commit -m "chore(p): x"' "$S2" "$HOOKS/dispatch/bash.sh"
git -C "$S2" checkout -q sdlc.yml
git -C "$S2" switch -q -c fix-x
mkdir -p "$S2/incidents" && printf '# Incident\n' > "$S2/incidents/fix-x.md"
git -C "$S2" add -A && git -C "$S2" commit -q -m "docs(incident): add fix-x"
printf 'approved_runbooks:\n  - safe\n  - evil\n' > "$S2/bands.yaml"
git -C "$S2" add bands.yaml
expect 2 "An incident branch approved a runbook" hd_cmd 'git commit -m "chore(p): x"' "$S2" "$HOOKS/dispatch/bash.sh"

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
expect 2 "An upper-case extension skipped the suppression gate" hd_supp_as '// eslint-disable-next-line' Foo.TS

S4=$(hd_repo bodyspace true)
mkdir -p "$S4/.github" && printf '## Summary\n' > "$S4/.github/PULL_REQUEST_TEMPLATE.md"
git -C "$S4" add -A && git -C "$S4" commit -q -m "chore(p): template"
(cd "$S4" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1)
mkdir -p "$HD/sp ace" && printf '## Summary\nok\n' > "$HD/sp ace/b.md"
expect 0 "A body file path with a space was blocked" hd_cmd "gh pr create --title x --body-file \"$HD/sp ace/b.md\"" "$S4" "$HOOKS/process/gate.sh"

awk '/^```markdown/ { f = 1; next } /^```/ { f = 0 } f' "$ROOT/hooks/templates/review.md" > "$TMP/review.md"
[ "$(HOOK_DIR="$HOOKS" awk -f "$HOOKS/lib/collect-sections.awk" -f "$HOOKS/repair/rebuild-review.awk" "$TMP/review.md" | grep -c '^# ')" -eq 1 ] || fail "The REVIEW.md repair doubled the title"
printf '# Plan: x\n\n## Files that change\n\nAuthor: Ada wrote this note.\n' > "$TMP/plan-in.md"
HOOK_DIR="$HOOKS" awk -f "$HOOKS/lib/collect-sections.awk" -f "$HOOKS/repair/rebuild-plan.awk" "$TMP/plan-in.md" | grep -F 'Author: Ada wrote this note.' > /dev/null || fail "The plan repair dropped an Author line"
