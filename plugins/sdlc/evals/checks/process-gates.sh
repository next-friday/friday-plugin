PG="$TMP/process-gates"
mkdir -p "$PG"

pg_repo() {
  rm -rf "$PG/$1"
  mkdir -p "$PG/$1/.github"
  git -C "$PG/$1" init -q -b feature
  git -C "$PG/$1" remote add origin https://github.com/acme/$1.git
  echo seed > "$PG/$1/README.md"
}
pg_commit() { git -C "$1" add -A && git -C "$1" -c user.name=eval -c user.email=eval@example.com -c commit.gpgsign=false commit -qm "${2:-chore(eval): seed}"; }
pg_bash() {
  jq -nc --arg c "$2" --arg d "$1" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' | bash "$HOOKS/process/gate.sh" > /dev/null 2> "$PG/err"
}
pg_mcp() {
  jq -nc --arg t "$2" --argjson i "$3" --arg d "$1" '{cwd:$d,tool_name:$t,tool_input:$i}' | bash "$HOOKS/process/gate.sh" > /dev/null 2> "$PG/err"
}
pg_expect() {
  pg_want=$1
  pg_msg=$2
  shift 2
  pg_rc=0
  "$@" || pg_rc=$?
  [ "$pg_rc" -eq "$pg_want" ] || fail "$pg_msg (exit $pg_rc, wanted $pg_want): $(cat "$PG/err" 2> /dev/null)"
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
pg_expect 2 "An MCP merge passed" pg_mcp "$T" mcp__github__merge_pull_request '{"owner":"acme","repo":"tpl","pullNumber":1}'
pg_expect 0 "An unrelated MCP tool was blocked" pg_mcp "$T" mcp__slack__send_message '{"text":"gh pr create"}'

mkdir -p "$T/.github/PULL_REQUEST_TEMPLATE"
printf '## Summary of fix\n' > "$T/.github/PULL_REQUEST_TEMPLATE/fix.md"
pg_commit "$T"
pg_expect 0 "A pull request that follows one of two templates was blocked" pg_bash "$T" "gh pr create --body-file $PG/good.md"

pg_repo plain
pg_commit "$PG/plain"
pg_expect 0 "A repository with no template was blocked" pg_bash "$PG/plain" 'gh pr create --title t --body x'
pg_expect 0 "A push with no Check line was blocked" pg_bash "$PG/plain" 'git push -u origin feature'
pg_expect 0 "An MCP push with no Check line was blocked" pg_mcp "$PG/plain" mcp__github__push_files '{"owner":"acme","repo":"plain"}'

pg_repo chk
C="$PG/chk"
printf -- '- Check: `test ! -f broken` from the root, then `other`.\n' > "$C/CLAUDE.md"
pg_commit "$C"
pg_expect 2 "A push before the Check passed was not blocked" pg_bash "$C" 'git push -u origin feature'
pg_expect 2 "A push through git -C before the Check passed was not blocked" pg_bash "$PG" "git -C $C push origin feature"
(cd "$C" && bash "$HOOKS/process/verify.sh" > /dev/null) || fail "verify.sh did not record a passing Check"
pg_expect 0 "A push after the Check passed was blocked" pg_bash "$C" 'git push -u origin feature'
pg_expect 0 "A pull request after the Check passed was blocked" pg_bash "$C" 'gh pr create --title t --body x'
pg_expect 2 "A commit chained to a push passed" pg_bash "$C" 'git commit -am x && git push origin feature'
touch "$C/broken"
if (cd "$C" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1); then fail "verify.sh recorded a pass on uncommitted files"; fi
pg_commit "$C" "fix(eval): break"
if (cd "$C" && bash "$HOOKS/process/verify.sh" > /dev/null 2>&1); then fail "verify.sh recorded a failing Check"; fi
pg_expect 2 "A push of a commit that fails the Check passed" pg_bash "$C" 'git push origin feature'
pg_expect 0 "A branch deletion waited for the Check" pg_bash "$C" 'git push origin --delete old'
pg_expect 2 "An MCP push skipped the Check" pg_mcp "$C" mcp__github__push_files '{"owner":"acme","repo":"chk"}'
printf -- '- Check: `true`\n' > "$C/CLAUDE.md"
pg_expect 2 "An uncommitted Check line replaced the committed one" pg_bash "$C" 'git push origin feature'
git -C "$C" checkout -q CLAUDE.md

rc=0
send_bash() { jq -nc --arg c "$1" --arg d "$C" '{cwd:$d,tool_name:"Bash",tool_input:{command:$c}}' | bash "$HOOKS/dispatch/bash.sh" > /dev/null 2>&1; }
send_bash 'echo abc >> .git/sdlc-verified' || rc=$?
[ "$rc" -eq 2 ] || fail "An agent can write the Check record through Bash"
send_bash "bash \"$HOOKS/process/verify.sh\"" || fail "The Bash hooks block verify.sh"
