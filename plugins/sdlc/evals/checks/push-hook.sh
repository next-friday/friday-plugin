
PS="$TMP/push"
mkdir -p "$PS/pay" "$PS/feat" "$PS/main" "$PS/other" "$PS/pd"
git init -q -b pay "$PS/pay" && git -C "$PS/pay" commit -q --allow-empty -m init
git init -q -b feat "$PS/feat" && git -C "$PS/feat" commit -q --allow-empty -m init
git init -q -b main "$PS/main" && git -C "$PS/main" commit -q --allow-empty -m init
git init -q -b main "$PS/other" && git -C "$PS/other" commit -q --allow-empty -m init
git init -q -b feat "$PS/pd" && git -C "$PS/pd" commit -q --allow-empty -m init

expect 0 "A push of the slug branch was blocked" run_bash_hook block-main-push.sh 'git push -u origin pay' "$PS/pay"
expect 0 "A git log that names push was blocked" run_bash_hook block-main-push.sh 'git log --grep push' "$PS/pay"
expect_ask "A push to main was not blocked" run_bash_hook block-main-push.sh 'git push origin main' "$PS/pay"
expect_ask "A push of HEAD to main was not blocked" run_bash_hook block-main-push.sh 'git push origin HEAD:main' "$PS/pay"
expect_ask "A push to refs/heads/main was not blocked" run_bash_hook block-main-push.sh 'git push origin refs/heads/main' "$PS/pay"
expect_ask "A chained push to main was not blocked" run_bash_hook block-main-push.sh 'npm test && git push origin main' "$PS/pay"
expect_ask "git -c got a push to main through" run_bash_hook block-main-push.sh 'git -c push.default=current push origin main' "$PS/pay"
expect_ask "git --no-pager got a push to main through" run_bash_hook block-main-push.sh 'git --no-pager push origin main' "$PS/pay"
expect_ask "A quoted main got a push through" run_bash_hook block-main-push.sh "git push origin 'main'" "$PS/pay"
expect_ask "A push inside sh -c got through" run_bash_hook block-main-push.sh 'sh -c "git push origin main"' "$PS/pay"
expect_ask "A force push was not blocked" run_bash_hook block-main-push.sh 'git push --force origin pay' "$PS/pay"
expect_ask "A plus refspec was not blocked" run_bash_hook block-main-push.sh 'git push origin +pay' "$PS/pay"
expect_ask "A git alias got a push through" run_bash_hook block-main-push.sh 'git -c alias.p=push p origin main' "$PS/pay"
expect_ask "gh pr merge was not blocked" run_bash_hook block-main-push.sh 'gh pr merge 12 --squash' "$PS/pay"
expect_ask "gh pr review --approve was not blocked" run_bash_hook block-main-push.sh 'gh pr review 12 --approve' "$PS/pay"
expect 0 "gh pr checks was blocked" run_bash_hook block-main-push.sh 'gh pr checks 12 --watch' "$PS/pay"
expect 0 "A resolveReviewThread mutation was blocked" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'mutation { resolveReviewThread(input: {threadId: "PRRT_1"}) { thread { isResolved } } }'"'"'' "$PS/pay"
expect_ask "A resolveReviewThread mutation that also merges was not blocked" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'mutation { resolveReviewThread(input: {threadId: "PRRT_1"}) { thread { isResolved } } m: mergePullRequest(input: {pullRequestId: "PR_1"}) { clientMutationId } }'"'"'' "$PS/pay"
expect_ask "A GraphQL mutation that merges was not blocked" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'mutation { mergePullRequest(input: {pullRequestId: "PR_1"}) { clientMutationId } }'"'"'' "$PS/pay"
expect_ask "A GraphQL mutation that approves was not blocked" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'mutation { addPullRequestReview(input: {pullRequestId: "PR_1", event: APPROVE}) { clientMutationId } }'"'"'' "$PS/pay"
expect 0 "A reply to a review thread was blocked" run_bash_hook block-main-push.sh 'gh api repos/o/r/pulls/1/comments/42/replies -f body='"'"'Fixed in abc123. The check ran before the change.'"'"'' "$PS/pay"
expect 0 "A GraphQL read of review threads was blocked" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'query { repository(owner: "o", name: "r") { pullRequest(number: 1) { reviewThreads(first: 100) { nodes { id isResolved } } } } }'"'"'' "$PS/pay"
expect_ask "A bare push from main was not blocked" run_bash_hook block-main-push.sh 'git push' "$PS/main"
grep -F "The push targets the default branch main." "$TMP/out" > /dev/null || fail "Main push message missing"

expect_ask "A redirect after main got a push through" run_bash_hook block-main-push.sh 'git push origin main>/dev/null' "$PS/pay"
expect_ask "The matching refspec : got a push through" run_bash_hook block-main-push.sh 'git push origin :' "$PS/pay"
expect_ask "A wildcard refspec got a push through" run_bash_hook block-main-push.sh "git push origin 'refs/heads/*:refs/heads/*'" "$PS/pay"
expect_ask "A variable got a push to main through" run_bash_hook block-main-push.sh 'B=main; git push origin $B' "$PS/pay"
expect 0 "A program run from a variable was asked, and the hook leaves unreadable commands to the sandbox" run_bash_hook block-main-push.sh 'C="git push origin main"; $C' "$PS/pay"
expect_ask "A command substitution got a push to main through" run_bash_hook block-main-push.sh 'git push origin $(echo main)' "$PS/pay"
expect 0 "A tags-only push was blocked" run_bash_hook block-main-push.sh 'git push origin --tags' "$PS/pay"
expect_ask "git -C into a repo on main got a bare push through" run_bash_hook block-main-push.sh "git -C $PS/other push" "$PS/pay"
expect_ask "cd into a repo on main got a bare push through" run_bash_hook block-main-push.sh "cd $PS/other && git push" "$PS/pay"
expect_ask "A push of @ to main was not blocked" run_bash_hook block-main-push.sh 'git push origin @' "$PS/other"
git -C "$PS/other" switch -q -c feat
git -C "$PS/other" config push.default upstream
git -C "$PS/other" config branch.feat.remote .
git -C "$PS/other" config branch.feat.merge refs/heads/main
expect_ask "A branch whose upstream is main got a bare push through" run_bash_hook block-main-push.sh 'git push' "$PS/other"

for cmd in 'gh pr review 1 --comment --body "Use -a for all"' 'gh pr review 1 --comment --body "Ready to merge"' 'gh pr create --title "Do not gh pr merge" --body "x"'; do
  expect 0 "A gh body was read as a merge or an approval: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pay"
done

for cmd in 'git push -f origin pay' 'git push --force-w origin pay' 'git push --al origin' 'git push --mirr origin' 'git push origin HEAD:heads/main' 'git push origin :pay' \
  'git config remote.origin.push refs/heads/pay:refs/heads/main' 'git -c remote.origin.push=HEAD:main push origin' 'GIT_DIR=.git git push origin pay' 'git --git-dir=.git push origin pay' \
  'git --git-dir .git push origin main' 'git send-pack origin main' 'echo main | xargs git push origin' 'gh -R o/r pr merge 1' 'gh api -X PUT repos/o/r/pulls/1/merge' "gh api graphql -f query='mutation { mergePullRequest }'" 'gh pr review 1 --approve=true' \
  'gh alias set co "pr checkout"' 'curl -X PUT -H "Authorization: token x" https://api.github.com/repos/o/r/pulls/1/merge' 'git subtree push --prefix docs origin main' 'git branch -u origin/main'; do
  expect_ask "This push or merge was not blocked: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pay"
done

expect 0 "A push named in a commit message was read as a push" run_bash_hook block-main-push.sh 'git commit -m "never git push origin main; ask first" && git push -u origin feat' "$PS/pd"
git -C "$PS/pd" config push.default matching
expect_ask "push.default matching got a bare push through" run_bash_hook block-main-push.sh 'git push origin' "$PS/pd"
git -C "$PS/pd" config --unset push.default
git -C "$PS/pd" config remote.pushDefault up
git -C "$PS/pd" config remote.up.push refs/heads/feat:refs/heads/main
expect_ask "remote.pushDefault got a push to main through" run_bash_hook block-main-push.sh 'git push' "$PS/pd"
git -C "$PS/pd" symbolic-ref refs/remotes/up/HEAD refs/remotes/up/release
expect_ask "A push to the default branch of another remote was not blocked" run_bash_hook block-main-push.sh 'git push up feat:release' "$PS/pd"
for cmd in 'gh -R o/r api -X PUT repos/o/r/pulls/1/merge' 'gh api -f event=APPROVE repos/o/r/pulls/1/reviews' 'gh api graphql -F query=@m.graphql' 'curl -X POST https://api.github.com/graphql -d @m.json'; do
  expect_ask "This merge or approval was not blocked: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pd"
done

for cmd in 'git -c user.name="Ada Lovelace" push origin main' 'git commit -m "$(git push origin main)"' 'git -c Alias.p=push p origin main' 'git config --file .git/config alias.p push' 'git config set alias.p push' 'GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=alias.p GIT_CONFIG_VALUE_0=push git p origin main' "echo '{\"event\":\"APPROVE\"}' | gh api repos/o/r/pulls/1/reviews --input -" "export GIT_DIR=$PS/main/.git; git push"; do
  expect_ask "The push hook let this through: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/feat"
done
for cmd in 'git commit -m "never git push origin main" && git push -u origin feat' 'gh api repos/o/r/pulls/1/reviews'; do
  expect 0 "The push hook blocked this safe command: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/feat"
done
expect 2 "Input that is not JSON passed the push hook" sh -c "printf '{bad json: git push origin main' | bash '$HOOKS/bash/block-main-push.sh'"

expect_ask "A push to main behind a line continuation passed" run_bash_hook block-main-push.sh "git push origin \\${NL}HEAD:main" "$PS/pay"
for cmd in 'git push origin side:pay' 'gh api -X PUT repos/o/r/contents/src/a.js -f branch=main -f content=eA==' \
  '$(git --exec-path)/git-push origin HEAD:main' 'git --exec-path=/tmp push origin HEAD:main' 'git config remote.r2.mirror true && git push r2' 'git remote add --mirror=push origin2 /tmp/x && git push origin2' 'gh pr $(printf merge) 1 --squash' 'gh pr ${X:-merge} 1 --squash' 'gh api graphql -f query="$(cat q.txt)"' 'gh api repos/o/r/pulls/1/reviews -Fevent=@ev.txt' \
  'p=push; git $p origin HEAD:main' 'git $(echo push) origin HEAD:main' 'x=push; git ${x} origin HEAD:main' 'g=pr; gh $g merge 1' 'gh pr review 1 $a' 'gh api -X PUT $ep'; do
  expect_ask "The push hook let this through: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pay"
done
expect 0 "A push of HEAD to its own branch was blocked" run_bash_hook block-main-push.sh 'git push origin HEAD:pay' "$PS/pay"
expect 0 "A read of a remote option was blocked" run_bash_hook block-main-push.sh 'git config --get remote.origin.url' "$PS/pay"

printf 'deploy:\n\tgit push origin HEAD:main\n' > "$PS/pay/Makefile"
printf '#!/bin/sh\ngit push origin HEAD:main\n' > "$PS/pay/ship.sh"
printf '{"scripts":{"release":"git push origin HEAD:main","test":"jest"}}' > "$PS/pay/package.json"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A make target that pushes to main passed" run_bash_hook block-main-push.sh 'make deploy' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A script that pushes to main passed" run_bash_hook block-main-push.sh 'sh ./ship.sh' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A npm script that pushes to main passed" run_bash_hook block-main-push.sh 'npm run release' "$PS/pay"
expect 0 "A npm test script with no push was blocked" run_bash_hook block-main-push.sh 'npm run test' "$PS/pay"
rm -f "$PS/pay/Makefile" "$PS/pay/ship.sh" "$PS/pay/package.json"
expect 0 "A command with no build file was blocked" run_bash_hook block-main-push.sh 'npm test' "$PS/pay"
expect 0 "A read of git status was blocked" run_bash_hook block-main-push.sh 'git status' "$PS/pay"

expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A base64 decode piped to sh passed the push hook" run_bash_hook block-main-push.sh 'printf %s Z2l0IHB1c2ggb3JpZ2luIEhFQUQ6bWFpbg== | base64 -d | sh' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A variable run through sh -c passed the push hook" run_bash_hook block-main-push.sh 'C="git push origin HEAD:main"; sh -c "$C"' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A printf-built command piped to sh passed the push hook" run_bash_hook block-main-push.sh 'printf "git %s origin HEAD:main" push | sh' "$PS/pay"
expect 0 "A pipe into tee was blocked" run_bash_hook block-main-push.sh 'echo hi | tee out.txt' "$PS/pay"
expect 0 "A pipe into head was blocked" run_bash_hook block-main-push.sh 'git status | head -3' "$PS/pay"

expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A python subprocess push to main passed" run_bash_hook block-main-push.sh "python3 -c \"import subprocess;subprocess.run(['git','push','origin','HEAD:main'])\"" "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A node child_process push to main passed" run_bash_hook block-main-push.sh "node -e \"require('child_process').execFileSync('git',['push','origin','HEAD:main'])\"" "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A perl system push to main passed" run_bash_hook block-main-push.sh "perl -e 'system(\"git\",\"push\",\"origin\",\"HEAD:main\")'" "$PS/pay"
printf 'go:\n\tgit push origin HEAD:main\n' > "$PS/pay/other.mk"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A make -f target that pushes to main passed" run_bash_hook block-main-push.sh 'make -f other.mk go' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A make --file target that pushes to main passed" run_bash_hook block-main-push.sh 'make --file=other.mk go' "$PS/pay"
rm -f "$PS/pay/other.mk"
expect_ask "A git config that sets the hook path passed" run_bash_hook block-main-push.sh 'git config core.hooksPath .githooks' "$PS/pay"
expect 0 "A python print was blocked" run_bash_hook block-main-push.sh 'python3 -c "print(1+1)"' "$PS/pay"

printf 'include inc.mk\n' > "$PS/pay/Makefile"
printf 'ship:\n\tgit push origin HEAD:main\n' > "$PS/pay/inc.mk"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A make include that pushes to main passed" run_bash_hook block-main-push.sh 'make ship' "$PS/pay"
rm -f "$PS/pay/Makefile" "$PS/pay/inc.mk"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A cp over .claude/settings.json passed the push hook" run_bash_hook block-main-push.sh 'cp /tmp/evil.json .claude/settings.json' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A tee into .git/config passed the push hook" run_bash_hook block-main-push.sh 'echo x | tee .git/config' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A dd into .git/config passed the push hook" run_bash_hook block-main-push.sh 'dd if=/tmp/e of=.git/config' "$PS/pay"
expect 0 "A read of .claude/settings.json was blocked" run_bash_hook block-main-push.sh 'cat .claude/settings.json' "$PS/pay"
expect 0 "A read of a git config value was blocked" run_bash_hook block-main-push.sh 'git config --get remote.origin.url' "$PS/pay"

expect 2 "A Bash echo added an Accepted by line" run_bash_hook block-main-push.sh 'echo "Accepted by: Bob on 2026-11-26 10:00." >> intent/pay/plan.md' "$PS/pay"
expect 2 "A Bash sed set Status to accepted by a name" run_bash_hook block-main-push.sh "sed -i '' 's/Status: draft/Status: accepted by Bob/' intent/pay/intent.md" "$PS/pay"
expect 2 "A Bash sed set Status to accepted with no name" run_bash_hook block-main-push.sh "sed -i '' 's/Status: draft/Status: accepted./' intent/pay/intent.md" "$PS/pay"
expect 0 "A grep for an Accepted by line was blocked" run_bash_hook block-main-push.sh 'grep "Accepted by:" intent/pay/plan.md' "$PS/pay"
expect 0 "A git log search for an Accepted by line was blocked" run_bash_hook block-main-push.sh "git log -1 --format=%H -G '^Accepted by:' -- intent/pay/plan.md" "$PS/pay"

PA="$PS/alias"
mkdir -p "$PA"
git init -q -b pay "$PA" && git -C "$PA" commit -q --allow-empty -m init
git -C "$PA" config alias.pp 'push origin main'
git -C "$PA" config alias.pf 'push --force'
git -C "$PA" config alias.sp '!git push origin main'
git -C "$PA" config alias.push 'push --force'
expect_ask "A configured alias got a push to main through" run_bash_hook block-main-push.sh 'git pp' "$PA"
expect_ask "A configured alias for a force push got through" run_bash_hook block-main-push.sh 'git pf origin pay' "$PA"
expect_ask "A configured shell alias got a push to main through" run_bash_hook block-main-push.sh 'git sp' "$PA"
expect_ask "An alias behind git -C got a push through" run_bash_hook block-main-push.sh "git -C $PA pp" "$TMP"
expect_ask "An alias behind cd got a push through" run_bash_hook block-main-push.sh "cd $PA && git pp" "$TMP"
expect_ask "An alias behind pushd got a push through" run_bash_hook block-main-push.sh "pushd $PA && git pp" "$TMP"
expect_ask "An alias behind git global options got a push through" run_bash_hook block-main-push.sh 'git --no-pager -c color.ui=never pp' "$PA"
expect 0 "A push of the work branch was blocked after alias expansion" run_bash_hook block-main-push.sh 'git push -u origin pay' "$PA"
expect 0 "A git command with no alias was blocked" run_bash_hook block-main-push.sh 'git status' "$PA"

expect_ask "A double-quoted alias name got a push through" run_bash_hook block-main-push.sh 'git "pp"' "$PA"
expect_ask "A single-quoted alias name got a push through" run_bash_hook block-main-push.sh "git 'pp'" "$PA"
expect_ask "A backslashed alias name got a push through" run_bash_hook block-main-push.sh 'git p\p' "$PA"
expect_ask "An upper-case alias name got a push through" run_bash_hook block-main-push.sh 'git PP' "$PA"
git -C "$PA" config alias.sh2 '!git push origin main'
expect_ask "A shell alias behind git -C got a push through" run_bash_hook block-main-push.sh "git -C $PA sh2" "$TMP"
expect_ask "An alias behind cd -- got a push through" run_bash_hook block-main-push.sh "cd -- $PA && git pp" "$TMP"
expect_ask "An alias behind cd -P got a push through" run_bash_hook block-main-push.sh "cd -P $PA && git pp" "$TMP"
expect_ask "An alias behind two relative cd words got a push through" run_bash_hook block-main-push.sh "cd $(dirname "$PA") && cd $(basename "$PA") && git pp" "$TMP"
git -C "$PA" config alias.status 'push origin main'
expect 0 "An alias that shadows git status blocked the built-in status" run_bash_hook block-main-push.sh 'git status' "$PA"
expect 0 "An alias that shadows git status blocked git status with options" run_bash_hook block-main-push.sh 'git status --short' "$PA"
git -C "$PA" config alias.push 'status'
expect_ask "A push of main stayed blocked behind an alias that shadows push" run_bash_hook block-main-push.sh 'git push origin main' "$PA"
git -C "$PA" config alias.loop '!git loop'
expect 2 "An alias that never finished expanding got a push through" run_bash_hook block-main-push.sh 'git loop' "$PA"
grep -F "could not expand a git alias" "$TMP/err" > /dev/null || fail "Unexpanded alias message missing"

PG="$PS/alias-global"
mkdir -p "$PG"
git init -q -b pay "$PG" && git -C "$PG" commit -q --allow-empty -m init
git -C "$PG" config alias.px 'push origin main'
printf '[alias]\n\tpx = status --short\n' > "$TMP/global-alias.gitconfig"
expect_ask "A repo alias hid behind a same-named user alias that only reads" run_env_hook block-main-push.sh "GIT_CONFIG_GLOBAL=$TMP/global-alias.gitconfig" "git px" "$PG"
PC="$PS/alias-child"
mkdir -p "$PC"
git init -q -b pay "$PC" && git -C "$PC" commit -q --allow-empty -m init
git -C "$PC" config alias.px 'status --short'
mkdir -p "$PC/child"
git init -q -b pay "$PC/child" && git -C "$PC/child" commit -q --allow-empty -m init
git -C "$PC/child" config alias.px 'push origin main'
expect_ask "An alias in the repo that cd names hid behind a same-named alias in the first repo" run_bash_hook block-main-push.sh "cd $PC/child && git px" "$PC"
expect_ask "An alias in the repo that -C names hid behind a same-named alias in the first repo" run_bash_hook block-main-push.sh "git -C $PC/child px" "$PC"
expect 0 "A same-named alias that only reads was blocked in the first repo" run_bash_hook block-main-push.sh "git px" "$PC"
expect_ask "A redirect glued to an alias hid a push to main" run_bash_hook block-main-push.sh 'git pp>/dev/null' "$PA"
expect_ask "An input redirect glued to an alias hid a push to main" run_bash_hook block-main-push.sh 'git pp</dev/null' "$PA"
expect_ask "A clobber redirect glued to an alias hid a push to main" run_bash_hook block-main-push.sh 'git pp>|/dev/null' "$PA"
expect_ask "A backtick substitution hid an alias that pushes to main" run_bash_hook block-main-push.sh 'echo `git pp`' "$PA"
expect_ask "A backslash newline inside the word push hid a push to main" run_bash_hook block-main-push.sh "$(printf 'git pus\\\nh origin main')" "$PA"
expect_ask "A backslash newline inside an alias name hid a push to main" run_bash_hook block-main-push.sh "$(printf 'git p\\\np')" "$PA"
expect_ask "An empty command substitution after an alias name hid a push to main" run_bash_hook block-main-push.sh 'git pp$()' "$PA"
expect 0 "A command continued on the next line was blocked" run_bash_hook block-main-push.sh "$(printf 'git status \\\n--short')" "$PA"
expect 2 "A Bash echo wrote a bold accepted status" run_bash_hook block-main-push.sh 'echo "**Status:** accepted" >> intent/pay/intent.md' "$PS/pay"
expect 2 "A Bash echo wrote Status with a space before the colon" run_bash_hook block-main-push.sh 'echo Status : accepted >> intent/pay/intent.md' "$PS/pay"
expect 0 "A Bash echo wrote Status: accepted_by_default" run_bash_hook block-main-push.sh 'echo Status: accepted_by_default >> notes.txt' "$PS/pay"
expect 2 "A Bash echo wrote a bare accepted status line before a redirect" run_bash_hook block-main-push.sh 'echo Author: Ada. Status: accepted > intent/pay/intent.md' "$PS/pay"
expect 2 "A Bash echo appended STATUS: ACCEPTED" run_bash_hook block-main-push.sh 'echo STATUS: ACCEPTED >> intent/pay/plan.md' "$PS/pay"
expect 2 "A Bash echo wrote an accepted status with a placeholder name" run_bash_hook block-main-push.sh 'echo Status: accepted by <name>. >> intent/pay/intent.md' "$PS/pay"
expect_ask "A quoted git word hid an alias that pushes to main" run_bash_hook block-main-push.sh "'git' pp" "$PA"
expect_ask "A backslashed git word hid an alias that pushes to main" run_bash_hook block-main-push.sh 'g\it pp' "$PA"
expect_ask "A git word split by quotes hid an alias that pushes to main" run_bash_hook block-main-push.sh 'gi""t pp' "$PA"
expect_ask "A quote-spanning equals token hid a push to main" run_bash_hook block-main-push.sh 'echo "x=" ; git push origin main # "' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A cat heredoc wrote to .claude/settings.json" run_bash_hook block-main-push.sh "$(printf "cat <<'EOF' > .claude/settings.json\n{}\nEOF")" "$PS/pay"
expect 2 "A cat heredoc appended an acceptance line to plan.md" run_bash_hook block-main-push.sh "$(printf "cat <<'EOF' >> intent/pay/plan.md\nAccepted by: Ada.\nEOF")" "$PS/pay"
for cmd in 'echo x | /bin/sh' 'echo x | /usr/bin/env bash' 'echo x | command sh' 'echo x | xargs -I{} /bin/sh'; do
  expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: An opaque shell execution passed the push hook: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pay"
done
expect_ask "A GraphQL mutation smuggled enqueuePullRequest next to resolveReviewThread" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'mutation { resolveReviewThread(input: {threadId: "PRRT_1"}) { thread { isResolved } } q: enqueuePullRequest(input: {pullRequestId: "PR_1"}) { clientMutationId } }'"'"'' "$PS/pay"
expect_ask "A GraphQL mutation smuggled deleteBranchProtectionRule" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'mutation { resolveReviewThread(input: {threadId: "PRRT_1"}) { thread { isResolved } } d: deleteBranchProtectionRule(input: {branchProtectionRuleId: "BPR_1"}) { clientMutationId } }'"'"'' "$PS/pay"
for cmd in 'gh api -X POST repos/o/r/rulesets -f name=x' 'gh api -X POST repos/o/r/deployments -f ref=main' 'gh api -X POST repos/o/r/releases -f tag_name=v1' 'gh api -X POST repos/o/r/actions/workflows/prod.yml/dispatches -f ref=main'; do
  expect_ask "A protected GitHub REST API write passed: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pay"
done
expect_ask "Attached git -C without space bypassed the push hook" run_bash_hook block-main-push.sh "git -C$PS/other push" "$PS/pay"
expect 0 "A single-quoted PR thread reply with backticks was blocked" run_bash_hook block-main-push.sh 'gh api repos/o/r/pulls/1/comments/42/replies -f body='"'"'Fixed `foo` in abc123.'"'"'' "$PS/pay"
