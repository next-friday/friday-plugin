
CMSG="$TMP/commit-msg"
mkdir -p "$CMSG/src"
git -C "$CMSG" init -q
printf 'x\n' > "$CMSG/src/app.ts"
cmsg_commit() { expect "$1" "$2" run_bash_hook check-plan-sync.sh "$3" "$CMSG"; }

S50=$(printf 'a%.0s' $(seq 50))
S51="${S50}a"

cmsg_commit 0 "A docs(intent) header was blocked" 'git commit -m "docs(intent): add pay intent"'
cmsg_commit 0 "A docs(spec) header was blocked" 'git commit -m "docs(spec): add pay spec"'
cmsg_commit 0 "A docs(plan) header was blocked" 'git commit -m "docs(plan): add pay plan"'
cmsg_commit 0 "A feat header with -am was blocked" 'git commit -am "feat(claim): show pay status"'
cmsg_commit 0 "A --message= header was blocked" 'git commit --message="fix(api): handle empty id"'
cmsg_commit 0 "A chore header was blocked" 'git commit -m "chore(deps): bump lint"'
cmsg_commit 0 "A wip header was blocked" 'git commit -m "wip(app): park the page"'
cmsg_commit 0 "A body after a second -m was blocked" 'git commit -m "docs(intent): add pay intent" -m "Body text."'
cmsg_commit 0 "A subject of exactly 50 characters was blocked" "git commit -m \"docs(plan): $S50\""
cmsg_commit 0 "A git -c before commit was blocked" 'git -c user.name=x commit -m "docs(intent): add pay intent"'
cmsg_commit 0 "A git --no-pager before commit was blocked" 'git --no-pager commit -m "docs(intent): add pay intent"'
cmsg_commit 0 "A commit after a planned add was blocked" 'git add src/app.ts && git commit -m "feat(app): add app"'
cmsg_commit 0 "A quoted heredoc header was blocked" "git commit -m \"\$(cat <<'EOF'${NL}docs(spec): add pay spec${NL}${NL}Body.${NL}EOF${NL})\""
cmsg_commit 0 "An amend that keeps the message was blocked" 'git commit --amend --no-edit'
cmsg_commit 0 "A commit that reuses a message with -C was blocked" 'git commit -C HEAD'
cmsg_commit 0 "A search for git commit was read as a commit" 'rg "git commit" .'
cmsg_commit 0 "A git log was read as a commit" 'git log --oneline'
cmsg_commit 0 "A commit-tree was read as a commit" 'git commit-tree HEAD^{tree} -m x'

cmsg_commit 2 "A header without a scope passed" 'git commit -m "fix: add pay"'
cmsg_commit 2 "An empty scope passed" 'git commit -m "docs(): add pay plan"'
cmsg_commit 2 "A type in capital letters passed" 'git commit -m "Docs(intent): add pay intent"'
cmsg_commit 2 "A scope in capital letters passed" 'git commit -m "docs(Intent): add pay intent"'
cmsg_commit 2 "A ! after the scope passed" 'git commit -m "feat(api)!: drop v1"'
cmsg_commit 2 "A subject that starts with a capital letter passed" 'git commit -m "docs(plan): Add pay plan"'
cmsg_commit 2 "A subject of 51 characters passed" "git commit -m \"docs(plan): $S51\""
cmsg_commit 2 "A subject with a full stop passed" 'git commit -m "docs(plan): add pay plan."'
cmsg_commit 2 "A type outside the list passed" 'git commit -m "release(app): cut 1.2"'
cmsg_commit 2 "A header without a type and scope passed" 'git commit -m "add pay plan"'
cmsg_commit 2 "An empty subject passed" 'git commit -m "docs(intent): "'
cmsg_commit 2 "An empty header passed" 'git commit -m ""'
cmsg_commit 2 "A header without a subject passed" 'git commit -m "docs(intent):"'
cmsg_commit 2 "A bare message passed" 'git commit -m x'
cmsg_commit 2 "A message from a variable passed" 'git commit -m "$MSG"'
cmsg_commit 2 "A heredoc with a bad header passed" "git commit -m \"\$(cat <<'EOF'${NL}Add pay spec${NL}EOF${NL})\""
cmsg_commit 2 "A second commit with a bad header passed" 'git add src/app.ts && git commit -m "docs(intent): add app" && git commit -m "bad"'

cmsg_commit 2 "A commit with no message passed" 'git commit'
cmsg_commit 2 "A commit from a -F file passed" 'git commit -F msg.txt'
cmsg_commit 0 "A -m with no space before a good message was blocked" 'git commit -m"docs(plan): add pay plan"'
cmsg_commit 2 "A -m with no space before a bad message passed" 'git commit -m"add pay plan"'
cmsg_commit 2 "git -C with a bad header passed" 'git -C src commit -m "add app"'

git -C "$CMSG" config alias.ci commit
git -C "$CMSG" config alias.save '!git commit'
cmsg_commit 2 "A configured alias for commit passed a bad header" 'git ci -m "add app"'
cmsg_commit 0 "A configured alias for commit was blocked on a good header" 'git ci -m "feat(app): add app"'
cmsg_commit 2 "A configured shell alias for commit passed a bad header" 'git save -m "add app"'
cmsg_commit 2 "An alias behind -C passed a bad header" "git -C $CMSG ci -m \"add app\""
expect 2 "An alias behind cd passed a bad header" run_bash_hook check-plan-sync.sh "cd $CMSG && git ci -m \"add app\"" "$TMP"
cmsg_commit 2 "A quoted alias name passed a bad header" 'git "ci" -m "add app"'
cmsg_commit 2 "A backslashed alias name passed a bad header" 'git c\i -m "add app"'
cmsg_commit 2 "An upper-case alias name passed a bad header" 'git CI -m "add app"'
expect 2 "A shell alias behind git -C passed a bad header" run_bash_hook check-plan-sync.sh "git -C $CMSG save -m \"add app\"" "$TMP"
expect 2 "An alias behind cd -- passed a bad header" run_bash_hook check-plan-sync.sh "cd -- $CMSG && git ci -m \"add app\"" "$TMP"
