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
pg_commit "$T"
git -C "$T" update-ref -d refs/remotes/origin/main
git init -q --bare "$PG/empty-remote.git"
git -C "$T" remote set-url origin "$PG/empty-remote.git"
pg_expect 0 "A pull request to an empty origin was blocked" pg_bash "$T" 'gh pr create --title t --body x'
git -C "$T" remote set-url origin https://github.com/acme/tpl.git
git -C "$T" update-ref refs/remotes/origin/main HEAD
printf -- '- Check: `false`\n' > "$T/CLAUDE.md"
pg_commit "$T"
pg_expect 2 "A pull request that names this repository passed with no Check" pg_bash "$T" 'gh pr create --repo acme/tpl --body x'
pg_expect 2 "An MCP pull request passed with no Check" pg_mcp "$T" mcp__github__create_pull_request '{"owner":"acme","repo":"tpl","body":"done"}'
pg_expect 0 "A pull request on another repository was blocked" pg_bash "$T" 'gh pr create -R other/thing --body x'
pg_expect 0 "A command that only quotes gh pr create was blocked" pg_bash "$T" 'git log --grep "gh pr create"'
pg_expect ask "An MCP merge was not asked" pg_mcp "$T" mcp__github__merge_pull_request '{"owner":"acme","repo":"tpl","pullNumber":1}'
pg_expect 0 "An unrelated MCP tool was blocked" pg_mcp "$T" mcp__slack__send_message '{"text":"gh pr create"}'

pg_repo plain
pg_commit "$PG/plain"
pg_expect 0 "A pull request with no Check line was blocked" pg_bash "$PG/plain" 'gh pr create --title t --body x'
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
  pg_expect ask "The hook did not ask before an unread git target: $held" pg_engine "$held"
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
  pg_expect 2 "The hook passed a commit between the check and the push: $bad" pg_chain "$bad"
done
pg_ss=$(jq -nc --arg d "$PG/vp" '{cwd:$d,source:"startup"}' | sh "$HOOKS/dispatch/session-start.sh")
printf '%s' "$pg_ss" | jq -e --arg v "$V" '.hookSpecificOutput.additionalContext | contains("verify.sh\" && git push")' > /dev/null || fail "session start names no push command"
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
route_note | grep -F 'in the language that the person writes' > /dev/null || fail "session start does not name the reply rule"
route_note | grep -F 'also in a reply that only says to wait' > /dev/null || fail "session start holds another reply rule than the rules file"
mkdir -p "$RO/.claude/rules/sdlc" && cp "$ROOT/skills/install/references/rules/asking-a-person.md" "$RO/.claude/rules/sdlc/"
if route_note | grep -F 'in the language that the person writes' > /dev/null; then fail "session start repeats a reply rule that the repository holds"; fi
rm -rf "$RO/.claude"
route_note | grep -F 'run /sdlc:intent <idea> to start a change, then /sdlc:spec, then /sdlc:plan' > /dev/null || fail "session start does not offer /sdlc:intent first"
rt_write=$(jq -nc --arg p "$RO/src/b.js" '{tool_name:"Write",tool_input:{file_path:$p,content:"b"}}' | sh "$HOOKS/dispatch/write.sh" 2>&1 || true)
rt_commit=$(jq -nc --arg d "$RO" '{tool_input:{command:"git commit -m \"feat(x): add a\""},cwd:$d}' | bash "$HOOKS/dispatch/bash.sh" 2>&1 || true)
for rt_out in "$rt_write" "$rt_commit"; do
  printf '%s' "$rt_out" | grep -F 'Run /sdlc:intent on the branch, then /sdlc:spec, then /sdlc:plan.' > /dev/null || fail "The hook block on a branch with no plan does not name /sdlc:intent first: $rt_out"
  ! printf '%s' "$rt_out" | grep -F 'or /sdlc:plan' > /dev/null || fail "The hook block on a branch with no plan offers /sdlc:plan as a shortcut: $rt_out"
done
mkdir -p "$RO/intent/new-idea" && printf '# Intent\n' > "$RO/intent/new-idea/intent.md"
route_note | grep -F 'next after acceptance: /sdlc:spec, then /sdlc:plan' > /dev/null || fail "session start does not offer /sdlc:spec after an intent"
rm -r "$RO/intent/new-idea"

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
