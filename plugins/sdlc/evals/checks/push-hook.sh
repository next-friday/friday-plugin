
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
expect_ask "gh pr merge was not blocked" run_bash_hook block-main-push.sh 'gh pr merge 12 --squash' "$PS/pay"
expect_ask "gh pr review --approve was not blocked" run_bash_hook block-main-push.sh 'gh pr review 12 --approve' "$PS/pay"
expect 0 "gh pr checks was blocked" run_bash_hook block-main-push.sh 'gh pr checks 12 --watch' "$PS/pay"
expect 0 "A resolveReviewThread mutation was blocked" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'mutation { resolveReviewThread(input: {threadId: "PRRT_1"}) { thread { isResolved } } }'"'"'' "$PS/pay"
expect 0 "A reply to a review thread was blocked" run_bash_hook block-main-push.sh 'gh api repos/o/r/pulls/1/comments/42/replies -f body='"'"'Fixed in abc123. The check ran before the change.'"'"'' "$PS/pay"
expect 0 "A GraphQL read of review threads was blocked" run_bash_hook block-main-push.sh 'gh api graphql -f query='"'"'query { repository(owner: "o", name: "r") { pullRequest(number: 1) { reviewThreads(first: 100) { nodes { id isResolved } } } } }'"'"'' "$PS/pay"
expect_ask "A bare push from main was not blocked" run_bash_hook block-main-push.sh 'git push' "$PS/main"
grep -F "The push targets the default branch main." "$TMP/out" > /dev/null || fail "Main push message missing"

expect_ask "A redirect after main got a push through" run_bash_hook block-main-push.sh 'git push origin main>/dev/null' "$PS/pay"
expect_ask "The matching refspec : got a push through" run_bash_hook block-main-push.sh 'git push origin :' "$PS/pay"
expect 0 "A program run from a variable was asked, and the hook leaves unreadable commands to the sandbox" run_bash_hook block-main-push.sh 'C="git push origin main"; $C' "$PS/pay"
expect 0 "A tags-only push was blocked" run_bash_hook block-main-push.sh 'git push origin --tags' "$PS/pay"
expect_ask "git -C into a repo on main got a bare push through" run_bash_hook block-main-push.sh "git -C $PS/other push" "$PS/pay"
expect_ask "cd into a repo on main got a bare push through" run_bash_hook block-main-push.sh "cd $PS/other && git push" "$PS/pay"
expect 0 "A push with -u and a push option was asked" run_bash_hook block-main-push.sh 'git push -qu -oci.skip origin pay' "$PS/pay"
expect_ask "A push of @ to main was not blocked" run_bash_hook block-main-push.sh 'git push origin @' "$PS/other"
git -C "$PS/other" switch -q -c feat
git -C "$PS/other" config push.default upstream
git -C "$PS/other" config branch.feat.remote .
git -C "$PS/other" config branch.feat.merge refs/heads/main
expect_ask "A branch whose upstream is main got a bare push through" run_bash_hook block-main-push.sh 'git push' "$PS/other"

for cmd in 'gh pr review 1 --comment --body "Use -a for all"' 'gh pr review 1 --comment --body "Ready to merge"' 'gh pr create --title "Do not gh pr merge" --body "x"'; do
  expect 0 "A gh body was read as a merge or an approval: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pay"
done

for cmd in 'git push -uf origin pay' 'git push -qf origin pay' 'git push -qd origin pay' 'git push -f origin pay' 'git push --force-w origin pay' 'git push --al origin' 'git push --mirr origin' 'git push origin HEAD:heads/main' 'git push origin :pay' 'git --git-dir .git push origin main' 'gh -R o/r pr merge 1' 'gh api -X PUT repos/o/r/pulls/1/merge' 'gh pr review 1 --approve=true'; do
  expect_ask "This push or merge was not blocked: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pay"
done

expect 0 "A push named in a commit message was read as a push" run_bash_hook block-main-push.sh 'git commit -m "never git push origin main; ask first" && git push -u origin feat' "$PS/pd"
git -C "$PS/pd" config push.default matching
git -C "$PS/pd" config --unset push.default
git -C "$PS/pd" config remote.pushDefault up
git -C "$PS/pd" config remote.up.push refs/heads/feat:refs/heads/main
git -C "$PS/pd" symbolic-ref refs/remotes/up/HEAD refs/remotes/up/release
expect_ask "A push to the default branch of another remote was not blocked" run_bash_hook block-main-push.sh 'git push up feat:release' "$PS/pd"
for cmd in 'gh -R o/r api -X PUT repos/o/r/pulls/1/merge' 'gh api -f event=APPROVE repos/o/r/pulls/1/reviews'; do
  expect_ask "This merge or approval was not blocked: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pd"
done

for cmd in 'git -c user.name="Ada Lovelace" push origin main' 'git commit -m "$(git push origin main)"'; do
  expect_ask "The push hook let this through: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/feat"
done
for cmd in 'git commit -m "never git push origin main" && git push -u origin feat' 'gh api repos/o/r/pulls/1/reviews'; do
  expect 0 "The push hook blocked this safe command: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/feat"
done
expect 2 "Input that is not JSON passed the push hook" sh -c "printf '{bad json: git push origin main' | bash '$HOOKS/bash/block-main-push.sh'"

expect_ask "A push to main behind a line continuation passed" run_bash_hook block-main-push.sh "git push origin \\${NL}HEAD:main" "$PS/pay"
expect_ask "The push hook let a push to main through: git --exec-path" run_bash_hook block-main-push.sh 'git --exec-path=/tmp push origin HEAD:main' "$PS/pay"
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
expect 0 "A Bash echo wrote Status: accepted_by_default" run_bash_hook block-main-push.sh 'echo Status: accepted_by_default >> notes.txt' "$PS/pay"
expect_ask "A quoted git word hid an alias that pushes to main" run_bash_hook block-main-push.sh "'git' pp" "$PA"
expect_ask "A backslashed git word hid an alias that pushes to main" run_bash_hook block-main-push.sh 'g\it pp' "$PA"
expect_ask "A git word split by quotes hid an alias that pushes to main" run_bash_hook block-main-push.sh 'gi""t pp' "$PA"
expect_ask "A quote-spanning equals token hid a push to main" run_bash_hook block-main-push.sh 'echo "x=" ; git push origin main # "' "$PS/pay"
expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: A cat heredoc wrote to .claude/settings.json" run_bash_hook block-main-push.sh "$(printf "cat <<'EOF' > .claude/settings.json\n{}\nEOF")" "$PS/pay"
for cmd in 'echo x | /bin/sh' 'echo x | /usr/bin/env bash' 'echo x | command sh' 'echo x | xargs -I{} /bin/sh'; do
  expect 0 "The push hook asked on a command it cannot read, which the sandbox and rulesets own: An opaque shell execution passed the push hook: $cmd" run_bash_hook block-main-push.sh "$cmd" "$PS/pay"
done
expect_ask "Attached git -C without space bypassed the push hook" run_bash_hook block-main-push.sh "git -C$PS/other push" "$PS/pay"
expect 0 "A single-quoted PR thread reply with backticks was blocked" run_bash_hook block-main-push.sh 'gh api repos/o/r/pulls/1/comments/42/replies -f body='"'"'Fixed `foo` in abc123.'"'"'' "$PS/pay"
run_watch() { bash_input "$1" "$2" | bash "$HOOKS/process/watch.sh"; }
mkdir -p "$PS/plain" && git init -q "$PS/plain" && mkdir -p "$PS/pay/intent"
run_watch 'git push origin pay' "$PS/pay" | grep -Fq 'references/pull-request-checks.md' || fail "The post-push hook added no context after a push"
run_watch 'gh pr create --fill' "$PS/pay" | grep -Fq '"hookEventName":"PostToolUse"' || fail "The post-push hook added no context after gh pr create"
[ -z "$(run_watch 'git push --dry-run origin pay' "$PS/pay")" ] || fail "The post-push hook added context after a dry run"
[ -z "$(run_watch 'git push origin --tags' "$PS/pay")" ] || fail "The post-push hook added context after a tags-only push"
[ -z "$(run_watch 'git log --grep push' "$PS/pay")" ] || fail "The post-push hook added context after a git log"
[ -z "$(run_watch 'git push origin main' "$PS/plain")" ] || fail "The post-push hook added context outside an sdlc repository"
run_watch_tool() { jq -nc --arg t "$1" --arg d "$2" '{tool_name:$t,cwd:$d,tool_input:{title:"feat(x): y"}}' | bash "$HOOKS/process/watch.sh"; }
run_watch_tool mcp__github__create_pull_request "$PS/pay" | grep -Fq 'references/pull-request-checks.md' || fail "The post-push hook added no context after the create_pull_request tool"
[ -z "$(run_watch_tool mcp__github__list_pull_requests "$PS/pay")" ] || fail "The post-push hook added context after a tool that only reads"
[ -z "$(run_watch_tool mcp__github__create_pull_request "$PS/plain")" ] || fail "The post-push hook added context for the create_pull_request tool outside an sdlc repository"
! run_watch 'git push origin pay' "$PS/pay" | grep -Fq 'cloud.md' || fail "The post-push hook named cloud.md on a local machine"
(export CLAUDE_CODE_REMOTE=true; run_watch_tool mcp__github__create_pull_request "$PS/pay") | grep -F 'references/cloud.md' | grep -Fq 'in the foreground' || fail "The post-push hook names no foreground watch in a cloud session"
cloud_note() { jq -nc --arg d "$PS/pay" '{cwd:$d,source:"startup"}' | sh "$HOOKS/dispatch/session-start.sh"; }
(export CLAUDE_CODE_REMOTE=true; cloud_note) | jq -r '.hookSpecificOutput.additionalContext' > "$PS/cloud-note"
cloud_file=$(sed -n 's/.*read \(\/.*\/references\/cloud\.md\) and use its command.*/\1/p' "$PS/cloud-note")
[ -f "$cloud_file" ] || fail "The session note names no cloud.md that exists: $(cat "$PS/cloud-note")"
! cloud_note | grep -Fq 'cloud.md' || fail "The session note named cloud.md on a local machine"

WC="$PS/watch-checks"
mkdir -p "$WC/bin" && git init -q "$WC/repo" && git -C "$WC/repo" remote add origin http://local_proxy@127.0.0.1:41000/git/acme/pay
git -C "$WC/repo" -c user.name=eval -c user.email=eval@example.com commit -q --allow-empty -m 'chore(eval): seed'
cat > "$WC/bin/gh" <<'GH'
#!/bin/sh
printf '%s\n' "$*" >> "$WC/calls"
for last; do :; done
case "$*" in
  *repos/acme/pay/commits/*/check-runs*) jq -r "$last" "$WC/runs.json" ;;
  *repos/acme/pay/commits/*/status*) jq -r "$last" "$WC/status.json" ;;
  *) exit 1 ;;
esac
GH
chmod +x "$WC/bin/gh"
export WC
wc_expect() {
  jq -nc --arg s "$3" --arg c "$4" '{check_runs:(if $s == "" then [] else [{status:$s,conclusion:(if $c == "" then null else $c end),name:"check",html_url:"https://example.com/1"}] end)}' > "$WC/runs.json"
  jq -nc --arg s "$5" '{statuses:(if $s == "" then [] else [{state:$s,context:"deploy",target_url:null}] end)}' > "$WC/status.json"
  wc_rc=0
  (cd "$WC/repo" && PATH="$WC/bin:$PATH" SDLC_WATCH_SECONDS=0 bash "$HOOKS/process/watch-checks.sh") > "$WC/out" 2>&1 || wc_rc=$?
  [ "$wc_rc" -eq "$1" ] || fail "The check watch exited $wc_rc and not $1 for $2: $(cat "$WC/out")"
}
wc_expect 0 "a passed check and a passed status" completed success success
wc_expect 0 "a skipped check" completed skipped ''
wc_expect 1 "a failed check" completed failure success
grep -q '^fail.check' "$WC/out" || fail "The check watch does not name the failed check"
wc_expect 1 "a cancelled check" completed cancelled ''
wc_expect 1 "a failed status" completed success failure
wc_expect 8 "a check that still runs" in_progress '' success
wc_expect 8 "a status that still waits" completed success pending
wc_expect 8 "no check" '' '' ''
cat > "$WC/bin/gh" <<'GH'
#!/bin/sh
for last; do :; done
case "$*" in *repos/acme/pay/pulls/7*) ;; *) exit 1 ;; esac
turn=$(($(cat "$WC/turn") + 1))
echo "$turn" > "$WC/turn"
answer=$(sed -n "${turn}p" "$WC/pulls")
[ "$answer" != down ] || exit 1
printf '%s' "$answer" | jq -r "$last"
GH
wm_expect() {
  echo 0 > "$WC/turn"
  printf '%s\n' "$4" "$5" "$6" > "$WC/pulls"
  wm_rc=0
  (cd "$WC/repo" && PATH="$WC/bin:$PATH" SDLC_WATCH_PAUSE=0 bash "$HOOKS/process/watch-merge.sh" "$3") > "$WC/out" 2>&1 || wm_rc=$?
  [ "$wm_rc" -eq "$1" ] && grep -q "$2" "$WC/out" || fail "The merge watch exited $wm_rc and not $1 with $2: $(cat "$WC/out")"
}
wm_open='{"state":"open","merged":false}'
wm_expect 0 '^MERGED https://github.com/acme/pay/pull/7$' 7 "$wm_open" "$wm_open" '{"state":"closed","merged":true}'
wm_expect 0 '^CLOSED ' 7 "$wm_open" "$wm_open" '{"state":"closed","merged":false}'
wm_expect 0 '^MERGED ' 7 "$wm_open" down '{"state":"closed","merged":true}'
wm_expect 1 'did not return' 7 down "$wm_open" "$wm_open"
wm_expect 1 'Usage' main "$wm_open" "$wm_open" "$wm_open"
! grep -q graphql "$WC/calls" || fail "The check watch calls GraphQL, which a cloud session blocks"
expect 0 "The hook asked on a GraphQL read of mergeStateStatus" sh -c 'jq -n --arg c "$1" --arg d "$2" "{tool_input:{command:\$c}, cwd:\$d}" | bash "$3"' sh 'gh api graphql -f query='"'"'query { repository(owner: "o", name: "r") { pullRequest(number: 1) { state mergeable mergeStateStatus } } }'"'"'' "$PS/pay" "$HOOKS/dispatch/bash.sh"
for cmd in 'gh api -X PUT repos/o/r/pulls/1/merge' 'gh api repos/o/r/merges -f base=main -f head=pay'; do
  expect_ask "The hook let a merge through: $cmd" sh -c 'jq -n --arg c "$1" --arg d "$2" "{tool_input:{command:\$c}, cwd:\$d}" | bash "$3"' sh "$cmd" "$PS/pay" "$HOOKS/dispatch/bash.sh"
done
expect 0 "An inline review finding was asked" run_bash_hook block-main-push.sh 'gh api repos/o/r/pulls/1/comments --input /tmp/finding.json' "$PS/pay"
expect 0 "A summary comment edit was asked" run_bash_hook block-main-push.sh 'gh api -X PATCH repos/o/r/issues/comments/9 -F body=@/tmp/summary.md' "$PS/pay"
expect 0 "An addressed finding thread edit was asked" run_bash_hook block-main-push.sh 'gh api -X PATCH repos/o/r/pulls/comments/42 -F body=@/tmp/finding.md' "$PS/pay"
