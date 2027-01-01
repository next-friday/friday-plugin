PG="$TMP/process-gates"
mkdir -p "$PG"

pg_repo() {
  rm -rf "$PG/$1"
  mkdir -p "$PG/$1/.github"
  git -C "$PG/$1" init -q -b feature
  git -C "$PG/$1" remote add origin https://github.com/acme/$1.git
  echo seed > "$PG/$1/README.md"
}
pg_commit() {
  git -C "$1" add -A && git -C "$1" -c user.name=eval -c user.email=eval@example.com -c commit.gpgsign=false commit -qm "${2:-chore(eval): seed}"
  git -C "$1" rev-parse -q --verify refs/remotes/origin/main > /dev/null || git -C "$1" update-ref refs/remotes/origin/main HEAD
}
pg_bash() {
  jq -nc --arg c "$2" --arg d "$1" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' | bash "$HOOKS/process/gate.sh" > "$PG/out" 2> "$PG/err"
}
pg_mcp() {
  jq -nc --arg t "$2" --argjson i "$3" --arg d "$1" '{cwd:$d,tool_name:$t,tool_input:$i}' | bash "$HOOKS/process/gate.sh" > "$PG/out" 2> "$PG/err"
}
pg_expect() {
  pg_want=$1
  pg_msg=$2
  shift 2
  pg_rc=0
  : > "$PG/out"
  "$@" || pg_rc=$?
  if [ "$pg_want" = ask ]; then
    [ "$pg_rc" -eq 0 ] && grep -Fqs '"permissionDecision":"ask"' "$PG/out" || fail "$pg_msg (exit $pg_rc, wanted an ask): $(cat "$PG/err" 2> /dev/null)"
    return 0
  fi
  [ "$pg_rc" -eq "$pg_want" ] || fail "$pg_msg (exit $pg_rc, wanted $pg_want): $(cat "$PG/err" 2> /dev/null)"
  [ "$pg_want" -ne 0 ] || ! grep -Fqs '"permissionDecision":"ask"' "$PG/out" || fail "$pg_msg (asked, wanted a pass)"
}

pg_repo tpl
T="$PG/tpl"
printf '## Why\n\n<!-- the problem -->\n\n## Risk\n\n- [ ] low\n- [ ] high\n' > "$T/.github/PULL_REQUEST_TEMPLATE.md"
mkdir -p "$T/.github/ISSUE_TEMPLATE"
printf 'name: Bug\nbody:\n  - type: markdown\n    attributes:\n      value: hi\n  - type: textarea\n    attributes:\n      label: Steps to reproduce\n    validations:\n      required: true\n  - type: input\n    attributes:\n      label: Version\n' > "$T/.github/ISSUE_TEMPLATE/bug.yml"
printf 'blank_issues_enabled: false\n' > "$T/.github/ISSUE_TEMPLATE/config.yml"
pg_commit "$T"
printf '## Why\n\nA user cannot log in.\n\n## Risk\n\n- [x] low\n' > "$PG/good.md"
printf '## Why\n\nA user cannot log in.\n' > "$PG/missing.md"
printf '## Why\n\n<!-- the problem -->\n\n## Risk\n\n- [x] low\n' > "$PG/empty.md"
printf '## Why\n\nA user cannot log in.\n\n## Risk\n\n- [ ] low\n- [ ] high\n' > "$PG/unchanged.md"
printf '### Steps to reproduce\n\nOpen the page.\n' > "$PG/issue.md"

pg_expect 2 "A pull request with an inline body passed" pg_bash "$T" 'gh pr create --title t --body "Everything works"'
pg_expect 2 "A pull request with --fill passed" pg_bash "$T" 'gh pr create --fill'
pg_expect 2 "A pull request with --web passed" pg_bash "$T" 'gh pr create --web'
pg_expect 0 "A pull request that follows the template was blocked" pg_bash "$T" "gh pr create --title t --body-file $PG/good.md"
git -C "$T" update-ref -d refs/remotes/origin/main
git init -q --bare "$PG/empty-remote.git"
git -C "$T" remote set-url origin "$PG/empty-remote.git"
pg_expect 0 "A pull request to an empty origin was blocked" pg_bash "$T" "gh pr create --title t --body-file $PG/good.md"
git -C "$T" remote set-url origin https://github.com/acme/tpl.git
git -C "$T" update-ref refs/remotes/origin/main HEAD
pg_expect 2 "A pull request with a missing section passed" pg_bash "$T" "gh pr create --title t -F $PG/missing.md"
pg_expect 2 "A pull request with an empty section passed" pg_bash "$T" "gh pr create --title t --body-file \"$PG/empty.md\""
pg_expect 2 "A pull request with untouched template text passed" pg_bash "$T" "gh pr create --title t --body-file=$PG/unchanged.md"
pg_expect 2 "An edit that replaces the body with free text passed" pg_bash "$T" 'gh pr edit 1 --body "done"'
pg_expect 0 "An edit of the title was blocked" pg_bash "$T" 'gh pr edit 1 --title new'
pg_expect 0 "A pull request on another repository was blocked" pg_bash "$T" 'gh pr create -R other/thing --body x'
pg_expect 2 "A pull request that names this repository passed without the template" pg_bash "$T" 'gh pr create --repo acme/tpl --body x'
pg_expect 0 "A command that only quotes gh pr create was blocked" pg_bash "$T" 'git log --grep "gh pr create"'
pg_expect 0 "An issue that fills the required field was blocked" pg_bash "$T" "gh issue create --title t --body-file $PG/issue.md"
pg_expect 2 "An issue without the required field passed" pg_bash "$T" 'gh issue create --title t --body "it broke"'
pg_expect 0 "An MCP pull request that follows the template was blocked" pg_mcp "$T" mcp__github__create_pull_request "$(jq -nc --rawfile b "$PG/good.md" '{owner:"acme",repo:"tpl",body:$b}')"
pg_expect 2 "An MCP pull request with free text passed" pg_mcp "$T" mcp__github__create_pull_request '{"owner":"acme","repo":"tpl","body":"done"}'
pg_expect 2 "An MCP issue with free text passed" pg_mcp "$T" mcp__github__issue_write '{"method":"create","owner":"acme","repo":"tpl","title":"t"}'
pg_expect 0 "An MCP issue state change was blocked" pg_mcp "$T" mcp__github__issue_write '{"method":"update","owner":"acme","repo":"tpl","state":"closed"}'
pg_expect ask "An MCP merge was not asked" pg_mcp "$T" mcp__github__merge_pull_request '{"owner":"acme","repo":"tpl","pullNumber":1}'
pg_expect 0 "An unrelated MCP tool was blocked" pg_mcp "$T" mcp__slack__send_message '{"text":"gh pr create"}'

mkdir -p "$T/.github/PULL_REQUEST_TEMPLATE"
printf '## Summary of fix\n' > "$T/.github/PULL_REQUEST_TEMPLATE/fix.md"
pg_commit "$T"
pg_expect 0 "A pull request that follows one of two templates was blocked" pg_bash "$T" "gh pr create --body-file $PG/good.md"

pg_repo iss
I="$PG/iss"
printf '## Why\n\n<!-- the problem -->\n\n## Issue\n\n<!-- Closes #n, or none. -->\n' > "$I/.github/PULL_REQUEST_TEMPLATE.md"
pg_commit "$I"
pg_issue() { printf '## Why\n\nPart of #7.\n\n## Issue\n\n%s\n' "$1" > "$PG/iss.md"; pg_bash "$I" "gh pr create --title t --body-file $PG/iss.md"; }
for pg_line in 'Part of #66.' 'Refs #66' '#66' 'https://github.com/acme/iss/issues/66'; do
  pg_expect 2 "A pull request that names an issue and does not close it passed: $pg_line" pg_issue "$pg_line"
done
grep -Fq 'Closes #<number>' "$PG/err" || fail "The template gate does not name the closing line: $(cat "$PG/err")"
for pg_line in 'Closes #66' 'fixes: #66' 'Resolves acme/other#66' 'Closes https://github.com/acme/iss/issues/66' 'none' 'none. The code pull request for #66 comes later.'; do
  pg_expect 0 "A pull request with a right issue line was blocked: $pg_line" pg_issue "$pg_line"
done
pg_expect 2 "A pull request with only the issue comment passed" pg_issue '<!-- Closes #n, or none. -->'
printf '## Why\n\n<!-- The problem. When an issue exists, link it with `Closes #123`. -->\n' > "$I/.github/PULL_REQUEST_TEMPLATE.md"
pg_commit "$I"
pg_why() { printf '## Why\n\n%s\n' "$1" > "$PG/iss.md"; pg_bash "$I" "gh pr create --title t --body-file $PG/iss.md"; }
pg_expect 2 "A Why section that names an issue and does not close it passed" pg_why 'The app stops. Part of #66.'
for pg_line in 'The app stops after #45.' 'The app stops. Closes #66' "$(printf 'The intent for issue #66.\nnone. The code pull request for #66 comes later.')"; do
  pg_expect 0 "A Why section with a right issue line was blocked: $pg_line" pg_why "$pg_line"
done

pg_repo plain
pg_commit "$PG/plain"
pg_expect 0 "A repository with no template was blocked" pg_bash "$PG/plain" 'gh pr create --title t --body x'
pg_expect 0 "A push with no Check line was blocked" pg_bash "$PG/plain" 'git push -u origin feature'

pg_repo chk
C="$PG/chk"
printf -- '- Check: `test ! -f broken` from the root, then `other`.\n' > "$C/CLAUDE.md"
pg_commit "$C"
pg_expect 2 "A push before the Check passed was not blocked" pg_bash "$C" 'git push -u origin feature'
pg_expect 2 "A push through git -C before the Check passed was not blocked" pg_bash "$PG" "git -C $C push origin feature"
(cd "$C" && bash "$HOOKS/process/verify.sh" > /dev/null) || fail "verify.sh did not record a passing Check"
if (cd "$C" && bash "$HOOKS/process/verify.sh") | grep -q "Running the Check command"; then fail "verify.sh ran the Check again on an unchanged tree"; fi
pg_expect 0 "A push after the Check passed was blocked" pg_bash "$C" 'git push -u origin feature'
pg_verify_runs() { (cd "$C" && bash "$HOOKS/process/verify.sh") | grep -q "Running the Check command"; }
mkdir -p "$C/intent/x/evidence" "$C/skills/y" && echo out > "$C/intent/x/evidence/run.txt"
pg_commit "$C" "docs(evidence): add run evidence"
if pg_verify_runs; then fail "verify.sh ran the Check again after a commit that changes only intent/"; fi
pg_expect 0 "A push of an evidence commit after a passing Check was blocked" pg_bash "$C" 'git push -u origin feature'
echo skill > "$C/skills/y/SKILL.md"
pg_commit "$C" "feat(eval): add skill"
pg_expect 2 "A push of a new markdown file outside intent/ passed with no Check" pg_bash "$C" 'git push -u origin feature'
pg_verify_runs || fail "verify.sh did not run the Check after a markdown file outside intent/ changed"
echo more > "$C/intent/x/plan.md" && echo code > "$C/app.txt"
pg_commit "$C" "feat(eval): change both"
pg_verify_runs || fail "verify.sh did not run the Check after a commit that changes intent/ and code"
pg_expect 0 "A pull request after the Check passed was blocked" pg_bash "$C" 'gh pr create --title t --body x'
pg_expect 2 "A commit chained to a push passed" pg_bash "$C" 'git commit -am x && git push origin feature'
touch "$C/broken" && git -C "$C" add broken
if (cd "$C" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1); then fail "verify.sh recorded a pass on staged files"; fi
pg_commit "$C" "fix(eval): break"
if (cd "$C" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1); then fail "verify.sh recorded a failing Check"; fi
pg_expect 2 "A push of a commit that fails the Check passed" pg_bash "$C" 'git push origin feature'
pg_expect 0 "A branch deletion waited for the Check" pg_bash "$C" 'git push origin --delete old'
for cmd in 'git push origin feature --dry-run' 'git push origin feature -n' 'git push origin old --delete'; do
  pg_expect 0 "A push that sends nothing waited for the Check: $cmd" pg_bash "$C" "$cmd"
done
pg_expect 0 "A push that only deletes branches waited for the Check" pg_bash "$C" 'git push origin :old :older'
pg_expect 2 "A push that also deletes a branch skipped the Check" pg_bash "$C" 'git push origin feature :old'
pg_expect 2 "A matching push skipped the Check" pg_bash "$C" 'git push origin :'
printf -- '- Check: `true`\n' > "$C/CLAUDE.md"
pg_expect 2 "An uncommitted Check line replaced the committed one" pg_bash "$C" 'git push origin feature'
git -C "$C" checkout -q CLAUDE.md

pg_repo subm
C="$PG/subm"
printf -- '- Check: `true`\n' > "$C/CLAUDE.md"
printf '[submodule "lib"]\n\tpath = lib\n\turl = ../lib\n\tignore = all\n' > "$C/.gitmodules"
git -C "$C" add -A
git -C "$C" update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,lib
git -C "$C" -c user.name=eval -c user.email=eval@example.com -c commit.gpgsign=false commit -qm "chore(eval): seed"
pg_verify_runs || fail "verify.sh did not run the Check on a repository with a submodule"
git -C "$C" update-index --cacheinfo 160000,2222222222222222222222222222222222222222,lib
git -C "$C" -c user.name=eval -c user.email=eval@example.com -c commit.gpgsign=false commit -qm "chore(eval): move lib"
pg_verify_runs || fail "verify.sh kept a pass after a submodule with ignore = all moved"
pg_repo sends
C="$PG/sends"
printf -- '- Check: `true`\n' > "$C/CLAUDE.md"
pg_commit "$C"
git -C "$C" tag v1
git -C "$C" switch -qc side
printf "it.skip('x', () => {})\n" > "$C/a.test.ts"
pg_commit "$C" "fix(eval): hide"
git -C "$C" switch -qc unrun feature
echo code > "$C/app.txt"
pg_commit "$C" "feat(eval): add code"
git -C "$C" switch -q feature
pg_verify_runs || fail "verify.sh did not run the Check on a new repository"
for cmd in 'git push origin unrun' 'git push origin "unrun"' "git push origin 'unrun'" 'git push origin +unrun' 'git push origin unrun:unrun'; do
  pg_expect 2 "A push of a branch with no Check pass skipped the Check: $cmd" pg_bash "$C" "$cmd"
done
pg_expect 2 "A push of a branch with a skipped test passed" pg_bash "$C" 'git push origin side'
pg_expect 2 "A verified HEAD opened the push of another branch" pg_bash "$C" "bash \"$HOOKS/process/verify.sh\" && git push origin unrun"
for cmd in 'git push' 'git push origin' 'git push -u origin feature' 'git push origin HEAD:feature' 'git push origin v1' 'git push -o ci.skip origin feature'; do
  pg_expect 0 "A push of the verified HEAD or a tag was blocked: $cmd" pg_bash "$C" "$cmd"
done

C="$PG/chk"

send_bash() { jq -nc --arg c "$1" --arg d "$C" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' | bash "$HOOKS/dispatch/bash.sh" > /dev/null 2>&1; }
send_bash "bash \"$HOOKS/process/verify.sh\"" || fail "The Bash hooks block verify.sh"

pg_repo sup
U="$PG/sup"
printf "it.skip('old', () => {})\nconst old = 1\n" > "$U/legacy.test.ts"
pg_commit "$U"
git -C "$U" update-ref refs/remotes/origin/main HEAD
pg_write() {
  jq -nc --arg t "$1" --arg d "$U" --argjson i "$2" '{cwd:$d,tool_name:$t,tool_input:$i}' | perl "$HOOKS/process/suppression.pl" > "$PG/out" 2> "$PG/err"
}
pg_new() { pg_write Write "$(jq -nc --arg p "$U/$1" --arg c "$2" '{file_path:$p,content:$c}')"; }

pg_expect 0 "A new eslint-disable was blocked" pg_new a.ts '// eslint-disable-next-line'
pg_expect 0 "A new code comment was blocked" pg_new a.ts 'const a = 1 // set a'
pg_expect 2 "A new skipped test passed" pg_new a.test.ts "it.skip('x', () => {})"
pg_expect 2 "A new focused test passed" pg_new tests/a.ts "describe.only('x', () => {})"
pg_expect 2 "A new skipped Python test passed" pg_new test_a.py '@pytest.mark.skip'
pg_expect 2 "A new skipped Go test passed" pg_new a_test.go 't.Skip("later")'
pg_expect 2 "An edit that adds a skipped test passed" pg_write Edit "$(jq -nc --arg p "$U/legacy.test.ts" '{file_path:$p,old_string:"const old = 1",new_string:"it.skip(\"new\", () => {})\nconst old = 1"}')"
pg_expect 0 "An edit that keeps an old skipped test was blocked" pg_write Edit "$(jq -nc --arg p "$U/legacy.test.ts" '{file_path:$p,old_string:"const old = 1",new_string:"const old = 2"}')"
pg_expect 0 "A rewrite that keeps an old skipped test was blocked" pg_new legacy.test.ts "$(printf "it.skip('old', () => {})\nconst old = 3")"
pg_expect 0 "A document that names it.skip was blocked" pg_new notes.md "it.skip('x')"
pg_expect 0 "A generated test file was blocked" pg_new src/routeTree.gen.test.ts "it.skip('x', () => {})"
pg_expect 0 "A method named skip was blocked" pg_new a.ts 'query.skip(10)'

pg_expect 0 "A clean push was blocked" pg_bash "$U" 'git push origin feature'
printf "it.skip('a', () => {})\n" > "$U/a.test.ts"
pg_commit "$U" "fix(eval): hide"
pg_expect 2 "A push that sends a skipped test written outside the editor passed" pg_bash "$U" 'git push origin feature'
pg_expect 2 "An MCP pull request that sends a skipped test passed" pg_mcp "$U" mcp__github__create_pull_request '{"owner":"acme","repo":"sup","body":"x"}'

pg_engine() { jq -nc --arg c "$1" --arg d "$C" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' | bash "$HOOKS/dispatch/bash.sh" > "$PG/out" 2> "$PG/err"; }
for good in 'git -C "$HOME/x" status' 'git -C $d log -1' 'cat .claude/settings.json 2>/dev/null' 'cat .claude/settings.json 2>&1' 'ls .git/hooks > /dev/null' 'cat > "$b"' 'echo hi >> "${out}/x.log"'; do
  pg_expect 0 "The hook blocked a read-only command: $good" pg_engine "$good"
done
for held in 'git -C "$d" push origin main'; do
  pg_expect 2 "The hook let an unread git target through: $held" pg_engine "$held"
done
for shell_write in 'echo x > .claude/settings.json' 'echo x >> .git/config 2>/dev/null' 'cat a 2>/dev/null > .claude/settings.json' 'echo x >& .git/config' '$x > a' 'echo > $a; $b' '> "$log" $cmd' 'cat > $($x)'; do
  pg_expect 0 "The hook stopped a shell write that the sandbox owns: $shell_write" pg_engine "$shell_write"
done

printf 'Production is not deployed.\n' > "$PG/comment.md"
printf 'deploy --env production\n' > "$PG/ship.sh"
pg_file() { jq -nc --arg c "$1" --arg d "$C" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' | bash "$HOOKS/dispatch/bash.sh" > "$PG/out" 2> "$PG/err"; }
pg_expect 0 "a comment file was read as a script" pg_file "gh pr comment 1 --body-file $PG/comment.md"
pg_expect 0 "the hook read a script file to find a production command" pg_file "sh $PG/ship.sh"
for script in "$PG/ship.sh" ./ship.sh; do
  cp "$PG/ship.sh" "$C/ship.sh"
  pg_expect 0 "the hook read a script file after --body-file: $script" pg_file "$(printf 'gh pr comment 1 --body-file\n%s' "$script")"
done
rm "$C/ship.sh"
pg_expect 0 "the hook read a script file after a comment" pg_file "gh pr comment 1 --body-file $PG/comment.md && sh $PG/ship.sh"

pg_say() {
  jq -nc --arg c "$1" --arg d "$C" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' | bash "$HOOKS/dispatch/bash.sh" > "$PG/out" 2> "$PG/err"
}
for held in 'git push origin main' 'gh pr merge 1'; do
  pg_expect ask "The hook did not ask the person: $held" pg_say "$held"
done
for unread in 'eval "$x"' 'vercel deploy --prod'; do
  pg_expect 0 "The hook stopped a command it cannot read or that has no declared target: $unread" pg_say "$unread"
done

pg_merge() {
  M="$PG/merge-$1"
  git init -q --bare -b main "$M.git" && git init -q -b main "$M"
  git -C "$M" remote add origin "$M.git"
  mkdir -p "$M/intent/topic" "$M/src"
  printf '# Intent\nAuthor: a. Status: accepted by p.\n' > "$M/intent/topic/intent.md"
  echo 'export const a = 1' > "$M/src/a.js"
  git -C "$M" add -A && git -C "$M" commit -qm 'chore(x): init' && git -C "$M" push -q origin main
  git -C "$M" switch -qc topic
  printf '# Plan: topic\n\nAccepted by: p on 2026-01-01 10:00.\n\n## Files that change\n\n- `src/a.js`: change it.\n\n## Order of work\n\n1. x\n\n## Proof\n\nx\n\n## Risks\n\nnone\n' > "$M/intent/topic/plan.md"
  echo 'export const a = 2' > "$M/src/a.js"
  git -C "$M" add -A && git -C "$M" commit -qm 'docs(plan): accept plan'
  git -C "$M" switch -q main
  echo 'export const a = 3' > "$M/src/a.js"
  echo 'export const z = 1' > "$M/src/z.js"
  git -C "$M" add -A && git -C "$M" commit -qm 'feat(src): z'
  [ "$1" = local ] || git -C "$M" push -q origin main
  [ "$1" != local ] || git -C "$M" update-ref refs/remotes/origin/main main
  git -C "$M" switch -q topic
  git -C "$M" merge -q main > /dev/null 2>&1 || true
  echo 'export const a = 4' > "$M/src/a.js"
  [ "$1" != moved ] || { git clone -q "$M.git" "$M.two" && git -C "$M.two" commit -q --allow-empty -m 'chore(x): more' && git -C "$M.two" push -q origin main; }
  [ "$1" != extra ] || echo 'export const y = 1' > "$M/src/y.js"
  git -C "$M" add -A
  jq -nc --arg d "$M" '{cwd:$d,tool_name:"Bash",tool_input:{command:"git commit -m \"chore(git): merge main\""}}' | bash "$HOOKS/dispatch/bash.sh" > "$PG/out" 2> "$PG/err"
}
pg_expect 0 "The hook blocked a resolved merge of the base branch" pg_merge base
rm -rf "$PG"/merge-*
pg_expect 0 "The hook blocked a merge after the remote base moved" pg_merge moved
rm -rf "$PG"/merge-*
pg_expect 2 "The hook passed an unplanned file inside a merge" pg_merge extra
rm -rf "$PG"/merge-*

git init -q --bare -b main "$PG/pushed.git" && git init -q -b main "$PG/pushed"
git -C "$PG/pushed" remote add origin "$PG/pushed.git"
git -C "$PG/pushed" commit -q --allow-empty -m 'chore(x): init' && git -C "$PG/pushed" push -q origin main
git -C "$PG/pushed" switch -qc topic
printf "it.skip('c', () => {})\n" > "$PG/pushed/c.test.js"
git -C "$PG/pushed" add -A && git -C "$PG/pushed" commit -qm 'feat(src): c'
pg_push() { jq -nc --arg d "$PG/pushed" '{cwd:$d,tool_name:"Bash",tool_input:{command:"git push -u origin topic"}}' | bash "$HOOKS/process/gate.sh" > "$PG/out" 2> "$PG/err"; }
pg_expect 2 "a new skipped test was pushed" pg_push
git -C "$PG/pushed" push -q origin topic
git -C "$PG/pushed" commit -q --allow-empty -m 'chore(x): more'
pg_expect 0 "a skipped test the person pushed still blocks" pg_push

printf "it.skip('d', () => {})\n" > "$PG/pushed/d.test.js"
git -C "$PG/pushed" add -A && git -C "$PG/pushed" commit -qm 'feat(src): d'
pg_expect 2 "a second skipped test after a pushed one passed" pg_push
git -C "$PG/pushed" update-ref refs/remotes/origin/topic HEAD
git -C "$PG/pushed" update-ref refs/remotes/origin/main HEAD

git clone -q "$PG/pushed.git" "$PG/other"
git -C "$PG/other" commit -q --allow-empty -m 'chore(x): moved'
git -C "$PG/other" push -q origin main
git -C "$PG/pushed" switch -qc topic2 main
printf "it.skip('e', () => {})\n" > "$PG/pushed/e.test.js"
git -C "$PG/pushed" add -A && git -C "$PG/pushed" commit -qm 'feat(src): e'
git -C "$PG/pushed" update-ref refs/remotes/origin/main HEAD

V="$HOOKS/process/verify.sh"
git init -q --bare -b main "$PG/vp.git" && git init -q -b main "$PG/vp"
git -C "$PG/vp" remote add origin "$PG/vp.git"
mkdir -p "$PG/vp/intent"
printf -- '- Check: `test ! -f broken`\n' > "$PG/vp/CLAUDE.md"
git -C "$PG/vp" add -A && git -C "$PG/vp" commit -qm 'chore(x): init' && git -C "$PG/vp" push -q origin main
git -C "$PG/vp" switch -qc topic
echo x > "$PG/vp/x" && git -C "$PG/vp" add -A && git -C "$PG/vp" commit -qm 'feat(x): x'
pg_chain() {
  jq -nc --arg d "$PG/vp" --arg c "$1" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' > "$PG/in"
  bash "$HOOKS/dispatch/bash.sh" < "$PG/in" > "$PG/out" 2> "$PG/err" || return $?
  bash "$HOOKS/process/gate.sh" < "$PG/in" >> "$PG/out" 2> "$PG/err"
}
pg_expect 2 "The hook passed a push with no recorded check" pg_chain 'git push -u origin topic'
for tail in ' -u origin topic' ' -u origin topic 2>&1' ''; do
  pg_expect 0 "The hook blocked verify then push$tail" pg_chain "bash \"$V\" && git push$tail"
done
pg_expect 0 "The hook blocked verify then push without quotes" pg_chain "bash $V && git push origin topic"
for bad in "bash \"$V\"; git push" "bash \"$V\" || git push" "bash -n \"$V\" && git push" "bash \"$V\" | tail -1 && git push" \
  "bash ./verify.sh && git push" "true || bash \"$V\" && git push" "bash \"$V\" && echo ok && git push" \
  "bash \"$V\" && git push; git push origin other"; do
  pg_expect 2 "The hook passed: $bad" pg_chain "$bad"
done
for bad in "bash \"$V\" && git commit -am x && git push" "bash \"$V\" && git push
git commit -am x && git push"; do
  pg_expect 2 "The hook passed a bad header before a push: $bad" pg_chain "$bad"
done
pg_ss=$(jq -nc --arg d "$PG/vp" '{cwd:$d,source:"startup"}' | sh "$HOOKS/dispatch/session-start.sh")
printf '%s' "$pg_ss" | jq -e --arg v "$V" '.hookSpecificOutput.additionalContext | contains("verify.sh\" && git push")' > /dev/null || fail "The session start names no push command"
touch "$PG/vp/broken" && git -C "$PG/vp" add -A && git -C "$PG/vp" commit -qm 'feat(x): broken'
(cd "$PG/vp" && bash -c "bash \"$V\" && git push -u origin topic") > /dev/null 2>&1 && fail "a failing check still pushed"
git -C "$PG/vp.git" rev-parse -q --verify refs/heads/topic > /dev/null && fail "a failing check reached the remote"
true

RO="$PG/route"
git init -q -b main "$RO"
mkdir -p "$RO/intent/old" "$RO/src"
printf '# Intent\n' > "$RO/intent/old/intent.md"
git -C "$RO" add -A && git -C "$RO" commit -qm 'docs(intent): add old'
git -C "$RO" switch -qc new-idea
echo a > "$RO/src/a.js" && git -C "$RO" add src/a.js
route_note() { jq -nc --arg d "$RO" '{cwd:$d,source:"startup"}' | sh "$HOOKS/dispatch/session-start.sh" | jq -r '.hookSpecificOutput.additionalContext'; }
route_note | grep -F 'in the language that the person writes' > /dev/null || fail "The session start does not name the reply rule"
route_note | grep -F 'also in a reply that only says to wait' > /dev/null || fail "The session start holds another reply rule than the rules file"
mkdir -p "$RO/.claude/rules/sdlc" && cp "$ROOT/skills/install/references/rules/asking-a-person.md" "$RO/.claude/rules/sdlc/"
if route_note | grep -F 'in the language that the person writes' > /dev/null; then fail "The session start repeats a reply rule that the repository holds"; fi
rm -rf "$RO/.claude"
route_note | grep -F 'run /sdlc:intent <idea> to start a change, then /sdlc:spec, then /sdlc:plan' > /dev/null || fail "The session start does not offer /sdlc:intent first"
rt_write=$(jq -nc --arg p "$RO/src/b.js" '{tool_name:"Write",tool_input:{file_path:$p,content:"b"}}' | sh "$HOOKS/dispatch/write.sh" 2>&1 || true)
rt_commit=$(jq -nc --arg d "$RO" '{tool_input:{command:"git commit -m \"feat(x): add a\""},cwd:$d}' | bash "$HOOKS/dispatch/bash.sh" 2>&1 || true)
for rt_out in "$rt_write" "$rt_commit"; do
  printf '%s' "$rt_out" | grep -F 'Run /sdlc:intent on the branch, then /sdlc:spec, then /sdlc:plan.' > /dev/null || fail "The block on a branch with no plan does not name /sdlc:intent first: $rt_out"
  ! printf '%s' "$rt_out" | grep -F 'or /sdlc:plan' > /dev/null || fail "The block on a branch with no plan offers /sdlc:plan as a shortcut: $rt_out"
done
mkdir -p "$RO/intent/new-idea" && printf '# Intent\n' > "$RO/intent/new-idea/intent.md"
route_note | grep -F 'next after acceptance: /sdlc:spec, then /sdlc:plan' > /dev/null || fail "The session start does not offer /sdlc:spec after an intent"
rm -r "$RO/intent/new-idea"

ST="$PG/st"
git init -q -b main "$ST"
git -C "$ST" commit -q --allow-empty -m 'chore(x): init'
git -C "$ST" switch -qc topic
mkdir -p "$ST/intent/topic" "$ST/src"
printf '# Plan\n' > "$ST/intent/topic/plan.md"
echo a > "$ST/src/a"
git -C "$ST" add -A && git -C "$ST" commit -qm 'docs(plan): add plan'
pg_stop() {
  jq -nc --arg d "${3:-$ST}" --arg m "$1" --argjson a "${2:-false}" '{cwd:$d,last_assistant_message:$m,stop_hook_active:$a}' | sh "$HOOKS/process/stop.sh" > "$PG/out" 2> "$PG/err"
}
printf '# Plan\n\nAccepted by: p on 2026-01-01 10:00.\n' > "$ST/intent/topic/plan.md"
git -C "$ST" add -A && git -C "$ST" commit -qm 'docs(plan): accept plan'
pg_expect 0 "the stop gate blocked a finished turn" pg_stop 'Done.'
pg_expect 0 "the stop gate blocked a reply that waits for a person" pg_stop 'Waiting for the product owner to accept the spec.'
for wait in 'You can run npm test to see it.' 'Let me know when the CI checks finish.' 'Tell me once the deploy is green.'; do
  pg_expect 0 "the stop gate blocked a reply that waits for the person: $wait" pg_stop "$wait"
done
pg_expect 0 "the stop gate blocked a plugin command for the person" pg_stop 'You can now run /sdlc:plan.'
pg_expect 0 "the stop gate blocked an acceptance command" pg_stop 'Please run npx github:next-friday/friday-plugin accept plan.'
pg_expect 0 "the stop gate blocked the agent opening a pull request" pg_stop 'I opened the pull request and the checks pass.'
pg_expect 0 "the stop gate blocked a decision" pg_stop 'Do you want the retry limit to be 3 or 5?'
pg_expect 0 "the stop gate blocked twice in one turn" pg_stop "I'll run the tests now." true
pg_running() {
  jq -nc --arg d "$ST" --arg m "$1" --arg c "$2" --arg t "${3:-shell}" --argjson a "${4:-false}" '{cwd:$d,last_assistant_message:$m,stop_hook_active:$a,background_tasks:[{id:"task-9",type:$t,status:"running",description:"run it",command:$c}]}' | sh "$HOOKS/process/stop.sh" > "$PG/out" 2> "$PG/err"
}
pg_expect 2 "the stop gate passed a server that the reply does not name" pg_running 'Done.' 'cd web && PORT=3001 npm run dev > /tmp/log'
grep -F 'npm run dev' "$PG/err" > /dev/null || fail "the stop block does not name the command that still runs: $(cat "$PG/err")"
pg_expect 0 "the stop gate blocked twice for a running command" pg_running 'Done.' 'npm run dev' shell true
pg_expect 0 "the stop gate blocked a server that the reply names" pg_running 'The app still runs for you with `npm run dev`.' 'cd web && PORT=3001 npm run dev > /tmp/log'
pg_expect 0 "the stop gate blocked a command that the reply names by its id" pg_running 'task-9 still runs.' 'npm run dev'
for pg_wait in 'gh pr checks 7 --watch --interval 30' 'gh run watch 12' 'bash "/x/hooks/scripts/process/verify.sh"' 'bash "/x/hooks/scripts/process/watch-checks.sh"' 'bash "/x/hooks/scripts/process/watch-merge.sh" 7'; do
  pg_expect 0 "the stop gate blocked a watch that ends by itself: $pg_wait" pg_running 'You do not need to do anything now.' "$pg_wait"
done
pg_expect 0 "the stop gate blocked a subagent" pg_running 'Done.' '' subagent
echo draft > "$ST/intent/topic/notes.md"
pg_expect 0 "the stop gate blocked an artifact that waits for a person" pg_stop 'Done.'
echo b > "$ST/src/a"
pg_expect 2 "the stop gate passed uncommitted planned files" pg_stop 'Done.'
grep -q '^Retry: When a step belongs to a person' "$PG/err" || fail "the stop block names no exit"
git -C "$ST" checkout -q src/a
git -C "$ST" update-ref refs/remotes/origin/main main
printf '# Intent\n' > "$ST/intent/topic/intent.md"
pg_expect 2 "the stop gate passed a spec command before the intent merged" pg_stop 'The next step is the spec: /sdlc:spec topic'
grep -q 'before the pull request of intent/topic/intent.md merges' "$PG/err" || fail "the early-command block names no intent"
pg_expect 2 "the stop gate passed a bare plan command before the intent merged" pg_stop 'Next: /sdlc:plan'
pg_expect 0 "the stop gate blocked a next command named after the merge" pg_stop 'After the product owner merges the pull request, run /sdlc:spec topic.'
pg_expect 0 "the stop gate blocked a next command named after the merge in another language" pg_stop 'Cuando Nina fusione el pull request #9, ejecuta /sdlc:spec topic.'
pg_expect 0 "the stop gate blocked a next command named beside the pull request link" pg_stop 'Cuando Nina fusione https://github.com/acme/shop/pull/9, ejecuta /sdlc:spec topic.'
pg_expect 2 "the stop gate passed an early command before an unrelated number" pg_stop 'Next: /sdlc:spec topic (see #12)'
pg_expect 2 "the stop gate passed an early command in the sentence after a pull request number" pg_stop 'Pull request #9 is open. Next: /sdlc:spec topic'
git -C "$ST" add intent/topic/intent.md && git -C "$ST" commit -qm 'docs(intent): add topic'
git -C "$ST" update-ref refs/remotes/origin/main HEAD
pg_expect 0 "the stop gate blocked a spec command after the intent merged" pg_stop 'Next: /sdlc:spec topic'
printf '# Spec\n' > "$ST/intent/topic/spec.md"
pg_expect 2 "the stop gate passed a plan command before the spec merged" pg_stop 'Next: /sdlc:plan topic'
rm "$ST/intent/topic/spec.md"
git init -q "$PG/plain"
pg_expect 0 "the stop gate ran outside an sdlc repository" pg_stop "I'll run the tests now." false "$PG/plain"

pg_repo fmt
F="$PG/fmt"
git -C "$F" remote set-url origin "$PG/acme/fmt"
pg_commit "$F"
git -C "$F" update-ref refs/remotes/origin/main HEAD
mkdir -p "$F/intent/other"
printf '# Intent: pay\nAuthor: Ada. Status: draft.\n\n## Problem\n' > "$F/intent/other/intent.md"
pg_commit "$F" "docs(intent): add other"
printf '# Intent: pay\nAuthor: Ada. Status: draft.\n\n## Problem\nAda cannot see the pay status.\n## Proposed outcome\nAda sees the pay status.\n## Affected users and systems\nAda and the billing page.\n## Constraints\nThe page keeps its layout.\n## Open questions\nWhich page shows it first?\n' > "$F/intent/other/intent.md"
pg_commit "$F" "docs(intent): add other"
pg_expect 0 "A push with a valid intent of another branch was blocked" pg_bash "$F" 'git push origin feature'
mkdir -p "$F/incidents"
printf '# Lessons\n\ntext\n' > "$F/incidents/outage.md"
pg_commit "$F" "docs(incident): add lessons"
git -C "$F" update-ref refs/remotes/origin/main HEAD
echo x > "$F/README.md"
pg_commit "$F"
pg_expect 0 "A push was blocked by a file that the branch did not change" pg_bash "$F" 'git push origin feature'

pg_repo ev
E="$PG/ev"
pg_commit "$E"
mkdir -p "$E/intent/feature"
printf '# Plan\n' > "$E/intent/feature/plan.md"
pg_commit "$E" "docs(plan): add plan"
pg_expect 0 "A plan pull request waited for the verifier" pg_bash "$E" 'gh pr create --title t --body x'
echo x > "$E/a.js"
pg_commit "$E" "feat(eval): add a"
pg_expect ask "A code pull request with no verifier evidence passed" pg_bash "$E" 'gh pr create --title t --body x'
pg_expect ask "An MCP code pull request with no verifier evidence passed" pg_mcp "$E" mcp__github__create_pull_request '{"owner":"acme","repo":"ev","body":"x"}'
git -C "$E" update-ref refs/remotes/origin/feature HEAD
pg_expect ask "A code pull request with no verifier evidence passed after a push" pg_bash "$E" 'gh pr create --title t --body x'
mkdir -p "$E/intent/feature/evidence"
echo ok > "$E/intent/feature/evidence/run.txt"
pg_commit "$E" "docs(evidence): add run evidence"
pg_expect 0 "A code pull request with verifier evidence was asked" pg_bash "$E" 'gh pr create --title t --body x'
mkdir -p "$E/src"
echo x > "$E/src/Cart.test.tsx"
pg_commit "$E" "test(cart): add cart test"
pg_expect 0 "A test file alone was asked for a screenshot" pg_bash "$E" 'gh pr create --title t --body x'
echo x > "$E/src/Cart.tsx"
pg_commit "$E" "feat(cart): add cart"
pg_expect ask "A screen change with only run.txt passed" pg_bash "$E" 'gh pr create --title t --body x'
pg_expect ask "An MCP screen change with only run.txt passed" pg_mcp "$E" mcp__github__create_pull_request '{"owner":"acme","repo":"ev","body":"x"}'
echo png > "$E/intent/feature/evidence/01-cart.png"
pg_commit "$E" "docs(evidence): add cart screenshot"
pg_expect 0 "A screen change with a screenshot was asked" pg_bash "$E" 'gh pr create --title t --body x'

git init -q -b table "$PG/order"
mkdir -p "$PG/order/intent/table"
printf '# Intent\n' > "$PG/order/intent/table/intent.md"
pg_commit "$PG/order" 'docs(intent): add table'
pg_stop() { jq -nc --arg d "$PG/order" --arg m "$1" '{cwd:$d,last_assistant_message:$m,stop_hook_active:false}' | sh "$HOOKS/process/stop.sh" > "$PG/out" 2> "$PG/err"; }
pg_expect 2 "A reply that skips the spec passed" pg_stop 'The intent is merged. This is a small change, so run `/sdlc:plan table` next.'
pg_expect 2 "A reply that calls its own change a small bug fix passed" pg_stop 'This is a small bug fix, so run `/sdlc:plan table` next.'
pg_expect 0 "A reply that names a small bug fix that a person approved was blocked" pg_stop 'Small bug fix approved by Ada. Run `/sdlc:plan table` next.'
pg_expect 0 "A reply that names the spec first was blocked" pg_stop 'The intent is merged. Run `/sdlc:spec table` next, then `/sdlc:plan table`.'
printf '# Spec\n' > "$PG/order/intent/table/spec.md"
pg_commit "$PG/order" 'docs(spec): add table'
git -C "$PG/order" update-ref refs/remotes/origin/main HEAD
pg_expect 0 "A reply that names the plan after an accepted spec was blocked" pg_stop 'Run `/sdlc:plan table` next.'

pg_repo room
U="$PG/room"
mkdir -p "$U/src/androidTest" "$U/src/main"
printf 'import org.junit.Test;\nclass CartTest {\n  @Test\n  public void pays() {}\n}\n' > "$U/src/androidTest/CartTest.java"
printf 'import org.junit.Test;\r\nclass PayTest {\r\n  @Test\r\n  public void pays() {}\r\n}\r\n' > "$U/src/androidTest/PayTest.java"
printf 'import androidx.room.Ignore\n\ndata class Item(val id: Int)\n' > "$U/src/main/Item.kt"
pg_commit "$U"
pg_edit() { pg_write Edit "$(jq -nc --arg p "$U/$1" --arg o "$2" --arg n "$3" '{file_path:$p,old_string:$o,new_string:$n}')"; }
pg_room="$(printf 'import androidx.room.Ignore;\nclass User {\n  @Ignore\n  int cached;\n}')"
pg_expect 0 "A Room @Ignore was blocked on a write" pg_new src/main/User.java "$pg_room"
pg_expect 0 "A Room @Ignore was blocked on an edit" pg_edit src/main/Item.kt 'data class Item(val id: Int)' 'data class Item(val id: Int) { @Ignore var cached = 0 }'
printf '%s\n' "$pg_room" > "$U/src/main/User.java"
pg_commit "$U" "feat(eval): add entity"
pg_expect 0 "A Room @Ignore was blocked on a push" pg_bash "$U" 'git push origin feature'
for pg_fw in org.junit junit.framework kotlin.test org.testng io.kotest; do
  pg_expect 2 "A disabled test passed: $pg_fw" pg_new src/androidTest/NewTest.kt "$(printf 'import %s.Ignore\n@Ignore\nclass NewTest' "$pg_fw")"
done
pg_expect 2 "A @Disabled with no import passed" pg_new FooTest.java '@Disabled class FooTest {}'
pg_expect 2 "An edit that adds only @Ignore to a JUnit test passed" pg_edit src/androidTest/CartTest.java '  @Test' "$(printf '  @Ignore\n  @Test')"
pg_expect 2 "An edit of a CRLF JUnit test that adds @Ignore passed" pg_edit src/androidTest/PayTest.java "$(printf '{\n  @Test')" "$(printf '{\n  @Ignore\n  @Test')"
pg_expect 2 "A Room file that imports org.junit passed" pg_new src/main/Mixed.java "$(printf 'import org.junit.Test;\n%s' "$pg_room")"
printf 'import org.junit.Test;\nclass CartTest {\n  @Ignore\n  @Test\n  public void pays() {}\n}\n' > "$U/src/androidTest/CartTest.java"
pg_commit "$U" "fix(eval): hide"
pg_expect 2 "A push of a JUnit @Ignore in src/androidTest passed" pg_bash "$U" 'git push origin feature'
grep -Fq 'src/androidTest/CartTest.java (a disabled test)' "$PG/err" || fail "The push block does not name the JUnit test: $(cat "$PG/err")"

pg_repo batch
B="$PG/batch"
printf "it.skip('old', () => {})\nconst a = 1\nconst b = 2\nconst c = 3\n" > "$B/old.test.ts"
pg_commit "$B"
mkdir -p "$PG/bin" "$PG/broken"
pg_git=$(command -v git)
printf '#!/bin/sh\necho x >> "%s"\nexec "%s" "$@"\n' "$PG/calls" "$pg_git" > "$PG/bin/git"
printf '#!/bin/sh\ncase " $* " in *" cat-file --batch "*) exit 1 ;; esac\nexec "%s" "$@"\n' "$pg_git" > "$PG/broken/git"
chmod +x "$PG/bin/git" "$PG/broken/git"
pg_scan() { : > "$PG/calls"; PATH="$PG/bin:$PATH" perl "$HOOKS/process/suppression.pl" --diff refs/remotes/origin/main "$B" > "$PG/out" 2> "$PG/err"; }
pg_files() { for pg_n in $(seq "$1" "$2"); do echo "const n = $pg_n" > "$B/f$pg_n.test.ts"; echo '{}' > "$B/f$pg_n.json"; done; pg_commit "$B" "test(eval): add files"; }
pg_files 1 3
pg_expect 0 "A clean diff was flagged" pg_scan
pg_few=$(grep -c x "$PG/calls")
pg_files 4 40
pg_expect 0 "A clean diff of many files was flagged" pg_scan
pg_many=$(grep -c x "$PG/calls")
[ "$pg_few" -eq "$pg_many" ] || fail "The push check starts git for each changed file: $pg_few calls for 6 files, $pg_many calls for 80 files"
pg_name=$(printf 'caf\303\251 x.test.ts')
printf "it.skip('n', () => {})\n" > "$B/$pg_name"
git -C "$B" mv old.test.ts moved.test.ts
printf "it.skip('old', () => {})\nconst a = 1\nconst b = 2\nconst c = 4\n" > "$B/moved.test.ts"
pg_commit "$B" "fix(eval): hide"
pg_expect 1 "A skip in a path with a space and a non-ASCII letter passed" pg_scan
[ "$(cat "$PG/out")" = "$pg_name (a skipped or focused test)" ] || fail "The push check names the wrong files: $(cat "$PG/out")"
printf "it.skip('old', () => {})\nit.skip('more', () => {})\n" > "$B/moved.test.ts"
pg_commit "$B" "fix(eval): hide more"
pg_expect 1 "A second skip in a renamed file passed" pg_scan
grep -Fq 'moved.test.ts (' "$PG/out" || fail "The push check does not name the renamed file: $(cat "$PG/out")"
pg_broken() { PATH="$PG/broken:$PATH" pg_bash "$B" 'git push origin feature'; }
git -C "$B" reset -q --hard HEAD~2
(pg_expect 2 "A push passed when the blobs cannot be read" pg_broken)
grep -Fq 'could not run' "$PG/err" || fail "The block does not say that the check could not run: $(cat "$PG/err")"

pg_repo own
S="$PG/own"
printf -- '- Check: `true`\n' > "$S/CLAUDE.md"
mkdir -p "$S/intent"
touch "$S/intent/.keep"
pg_commit "$S"
echo code > "$S/app.txt"
pg_commit "$S" "feat(eval): add code"
pg_repo vendor
O="$PG/vendor"
pg_commit "$O"
git -C "$S" worktree add -q --detach "$PG/worktree"
git -C "$PG/worktree" rm -q -r intent
pg_scoped() { jq -nc --arg c "$1" --arg d "$S" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' | SDLC_HOOK_SCOPE=repo bash "$HOOKS/process/gate.sh" > "$PG/out" 2> "$PG/err"; }
pg_expect 2 "A push of the session repository with no Check pass passed" pg_scoped 'git push origin feature'
for cmd in "git -C $O push origin feature" 'git -C ../vendor push origin feature' "cd $O && git push origin feature" "cd \"$O\"; git push" "git -C $O push origin feature 2>&1 | tail -3"; do
  pg_expect 0 "A push from a plain repository was gated on the session repository: $cmd" pg_scoped "$cmd"
done
for cmd in 'git -C "$d" push origin feature' "git -C $PG/absent push origin feature" "git -C $S/.git push origin feature" \
  "(cd $O && ls); git push origin feature" "pushd $O && popd && git push origin feature" "false && cd $O; git push origin feature" \
  "cd $O && ls; cd \"\$back\"; git push origin feature" "git --git-dir=$S/.git --work-tree=$O push origin feature" \
  "GIT_DIR=$S/.git git -C $O push origin feature" "cd $O && { cd $S; git push origin feature; }" \
  "cd $O && if true; then cd $S; fi; git push origin feature" "cd $O && true & git push origin feature" \
  "cd $O && env -C $S git push origin feature" "cd $O; chdir $S; git push origin feature" "cd -x $O; git push origin feature" \
  "git -C $PG/worktree push origin feature"; do
  pg_expect 2 "A push that can send the session repository passed: $cmd" pg_scoped "$cmd"
done
