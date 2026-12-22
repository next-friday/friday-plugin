
REP="$TMP/repairs"
mkdir -p "$REP/.claude/agents" "$REP/.claude/skills/demo-skill" "$REP/.claude/skills/sign-commits" "$REP/.github/workflows"
git -C "$REP" init -q

SKILL_BODY='---
name: demo-skill
description: Demo skill. Use when the task asks for the demo.
metadata:
  version: "1"
---
# Demo skill

Run this command:

```python
def f(x):
    return "status — ✓"
```
'
set +e
send "$HOOKS/write/check-skill.sh" "$REP/.claude/skills/demo-skill/SKILL.md" "$SKILL_BODY" > "$TMP/out" 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "Skill with nested metadata was blocked"
if [ -s "$TMP/out" ]; then
  jq -r '.hookSpecificOutput.updatedInput.content' "$TMP/out" > "$TMP/skill_after.md"
else
  printf '%s' "$SKILL_BODY" > "$TMP/skill_after.md"
fi
grep -F -x -- '  version: "1"' "$TMP/skill_after.md" > /dev/null || fail "Skill hook flattened nested metadata"
grep -F -x -- '    return "status — ✓"' "$TMP/skill_after.md" > /dev/null || fail "Skill hook changed code indentation"

BAD_SKILL=$(printf -- '---\nname: wrong-name\ndescription: Signs commits. Use when the agent commits.\ndisable-model-invocation: true\n---\nAlways sign the commit.\n')
rewrites "A skill kept a name that is not its folder" "name: sign-commits" send "$HOOKS/write/check-skill.sh" "$REP/.claude/skills/sign-commits/SKILL.md" "$BAD_SKILL"
rewrites "A skill without a title got none" "# Sign commits" send "$HOOKS/write/check-skill.sh" "$REP/.claude/skills/sign-commits/SKILL.md" "$BAD_SKILL"
jq -r '.hookSpecificOutput.updatedInput.content' "$TMP/out" | grep -F 'disable-model-invocation' > /dev/null && fail "A policy skill kept disable-model-invocation"
expect 2 "A skill without a description was not blocked" send "$HOOKS/write/check-skill.sh" "$REP/.claude/skills/sign-commits/SKILL.md" "$(printf -- '---\nname: sign-commits\n---\nAlways sign the commit.\n')"
expect 2 "A description without a trigger was not blocked" send "$HOOKS/write/check-skill.sh" "$REP/.claude/skills/sign-commits/SKILL.md" "$(printf -- '---\nname: sign-commits\ndescription: Signs commits.\n---\nAlways sign the commit.\n')"
expect 2 "A skill without a body was not blocked" send "$HOOKS/write/check-skill.sh" "$REP/.claude/skills/sign-commits/SKILL.md" "$(printf -- '---\nname: sign-commits\ndescription: Signs commits. Use when the agent commits.\n---\n# Sign commits\n')"

rewrites "REVIEW.md was not rebuilt to its template" "## Cap the nits" send "$HOOKS/write/check-review.sh" "$REP/REVIEW.md" '# Review instructions'
rewrites "A comment in a REVIEW.md code block was dropped" "# not a heading" send "$HOOKS/write/check-review.sh" "$REP/REVIEW.md" "$(printf '# Review instructions\n\n## Always check\n\n```sh\n# not a heading\n```\n')"
rewrites "A REVIEW.md with no Important definition got none" "Definition: Reserve Important for a finding" send "$HOOKS/write/check-review.sh" "$REP/REVIEW.md" '# Review instructions'

CUSTOM_REVIEW=$(printf '# Review instructions\n\n## Passes\n\n- Bugs: logic errors.\n\n## What Important means here\n\nDefinition: Important means the change breaks a customer contract.\n\n## Cap the nits\n\nReport at most five nits per review.\n\n## Do not report\n\nSkip generated files under src/gen/.\n')
set +e
send "$HOOKS/write/check-review.sh" "$REP/REVIEW.md" "$CUSTOM_REVIEW" > "$TMP/out" 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "A REVIEW.md with a custom Important definition was blocked"
if [ -s "$TMP/out" ]; then
  jq -r '.hookSpecificOutput.updatedInput.content' "$TMP/out" > "$TMP/review_after.md"
else
  printf '%s' "$CUSTOM_REVIEW" > "$TMP/review_after.md"
fi
grep -F "Definition: Important means the change breaks a customer contract." "$TMP/review_after.md" > /dev/null || fail "The repair overwrote a custom Important definition"
grep -F "Reserve Important for a finding that breaks behavior" "$TMP/review_after.md" > /dev/null && fail "The repair re-added the default Important definition"
grep -F "## Always check" "$TMP/review_after.md" > /dev/null || fail "The repair did not add Always check to REVIEW.md"
rewrites "REVIEW.md did not keep a custom Always check section" "Treat changes under payments/ as Important." send "$HOOKS/write/check-review.sh" "$REP/REVIEW.md" "$(printf '# Review instructions\n\n## Always check\n\nTreat changes under payments/ as Important.\n')"

mkdir -p "$REP/incidents"
rewrites "An incident file with missing headings was not rebuilt" "## Go and action" send "$HOOKS/write/check-incident.sh" "$REP/incidents/inc-9.md" "$(printf '# Lessons: INC-9\n\nThe pay service failed.\n')"

git init -q "$REP/rv"
set +e
jq -n --arg p "$REP/rv/REVIEW.md" '{tool_input:{file_path:$p, old_string:"", new_string:"# Review instructions\n"}}' | sh "$HOOKS/write/check-review.sh" > "$TMP/out" 2>"$TMP/err"
set -e
jq -e '.hookSpecificOutput.updatedInput.new_string | contains("## Cap the nits")' "$TMP/out" > /dev/null || fail "An edit that creates REVIEW.md got no repair"

rewrites "The verifier was not rebuilt to report only" "Do not fix anything. Report only." send "$HOOKS/write/check-verifier.sh" "$REP/.claude/agents/verifier.md" 'Fix every bug you find.'
rewrites "The verifier kept an edit tool" "tools: Bash, Read" send "$HOOKS/write/check-verifier.sh" "$REP/.claude/agents/verifier.md" "$(printf -- "---\nname: verifier\ntools: Bash, Read, Edit\n---\nRun the app.")"
rewrites "The verifier kept a lower-case edit tool" "tools: Bash, Read" send "$HOOKS/write/check-verifier.sh" "$REP/.claude/agents/verifier.md" "$(printf -- "---\nname: verifier\ntools: Bash, Read, edit, write\n---\nRun the app.")"
jq -r '.hookSpecificOutput.updatedInput.content' "$TMP/out" | grep -Fx 'tools: Bash, Read' > /dev/null || fail "The verifier kept a lower-case edit tool"
rewrites "The verifier kept an edit tool in a YAML list" "tools: Bash, Grep" send "$HOOKS/write/check-verifier.sh" "$REP/.claude/agents/verifier.md" "$(printf -- "---\nname: verifier\ntools:\n  - Bash\n  - Grep\n  - Edit\n---\nRun the app.")"
jq -r '.hookSpecificOutput.updatedInput.content' "$TMP/out" | grep -Fx 'tools: Bash, Grep' > /dev/null || fail "The verifier did not keep the YAML list without Edit"

rewrites "A comment in an AGENTS.md code block was dropped" "# install deps" send "$HOOKS/write/check-project-guide.sh" "$REP/AGENTS.md" "$(printf '# build\n\n## Commands\n\n- Build: make\n\n```sh\n# install deps\nmake\n```\n')"
rewrites "An extra AGENTS.md heading was dropped" "## Team notes" send "$HOOKS/write/check-project-guide.sh" "$REP/AGENTS.md" "$(printf '# build\n\n## Team notes\n\nAda owns deploys.\n')"
rewrites "AGENTS.md was not rebuilt to its headings" "## Things Claude gets wrong" send "$HOOKS/write/check-project-guide.sh" "$REP/AGENTS.md" '# build'
rewrites "AGENTS.md was not rebuilt with a Test command" "- Test:" send "$HOOKS/write/check-project-guide.sh" "$REP/AGENTS.md" '# build'
rewrites "CLAUDE.md was not rebuilt to its headings" "## Things Claude gets wrong" send "$HOOKS/write/check-project-guide.sh" "$REP/CLAUDE.md" '# build'
PG="$TMP/guide-edit"
mkdir -p "$PG"
git -C "$PG" init -q
printf 'deploy: {}\n' > "$PG/sdlc.yml"
pg_write() { jq -n --arg p "$PG/CLAUDE.md" --arg c "$1" --arg d "$PG" '{tool_name:"Write",tool_input:{file_path:$p,content:$c},cwd:$d}' | SDLC_HOOK_ENGINE=$engine sh "$HOOKS/dispatch/write.sh" > "$TMP/out" 2> "$TMP/err"; }
pg_edit() { jq -n --arg p "$PG/CLAUDE.md" --arg o "$1" --arg n "$2" --arg d "$PG" '{tool_name:"Edit",tool_input:{file_path:$p,old_string:$o,new_string:$n},cwd:$d}' | SDLC_HOOK_ENGINE=$engine sh "$HOOKS/dispatch/write.sh" > "$TMP/out" 2> "$TMP/err"; }
for engine in sh ts; do
  rm -f "$PG/CLAUDE.md"
  pg_write "$(printf '# build\n\nIntro line.\n\n```sh\nmake demo\n```\n\n## Commands\n\n- Test: make test\n')" || fail "$engine blocked a new CLAUDE.md"
  pg_intro=$(jq -r '.hookSpecificOutput.updatedInput.content // empty' "$TMP/out" | sed '/^## Commands/,$d')
  [ "$pg_intro" = "$(printf '# build\n\nIntro line.\n\n```sh\nmake demo\n```')" ] || fail "$engine moved the intro of a new CLAUDE.md"
  printf '\n' > "$PG/CLAUDE.md"
  pg_write '# build' || fail "$engine blocked a write to an empty CLAUDE.md"
  jq -r '.hookSpecificOutput.updatedInput.content // empty' "$TMP/out" | grep -Fx '## Things Claude gets wrong' > /dev/null || fail "$engine did not rebuild an empty CLAUDE.md"
  printf '# app\n\nIntro line.\n\n## Commands\n\n- Test: pnpm test\n\n## Architecture\n\nOld line.\n\n## Things Claude gets wrong\n\nStuff.\n' > "$PG/CLAUDE.md"
  pg_edit 'Old line.' 'New line.' || fail "$engine blocked an edit of an existing CLAUDE.md"
  [ -z "$(jq -r '.hookSpecificOutput.updatedInput // empty' "$TMP/out")" ] || fail "$engine rewrote an edit of an existing CLAUDE.md"
  pg_edit "$(printf '## Architecture\n\nOld line.\n\n')" '' || fail "$engine blocked an edit that removes a section of CLAUDE.md"
  [ -z "$(jq -r '.hookSpecificOutput.updatedInput // empty' "$TMP/out")" ] || fail "$engine put back a section that an edit removes from CLAUDE.md"
done
rewrites "AGENTS.md with Build only did not get Test" "- Test: <missing" send "$HOOKS/write/check-project-guide.sh" "$REP/AGENTS.md" "$(printf '# build\n\n## Commands\n\n- Build: make\n')"
! jq -r '.hookSpecificOutput.updatedInput.content // empty' "$TMP/out" | grep -E -- "- (Run|Deploy dev|Rollback): <missing" > /dev/null || fail "The guide repair inserted an optional command"

rewrites "agent-evals.yml without .claude/** was not rebuilt" ".claude/**" send "$HOOKS/write/check-agent-evals.sh" "$REP/.github/workflows/agent-evals.yml" "$(printf "on:\n  schedule:\n    - cron: '0 6 * * *'\n  pull_request:\n    paths: ['AGENTS.md']\njobs:\n  e:\n    steps:\n      - run: for e in evals/*.json; do claude -p \"\$(jq -r .prompt \$e)\"; done\n")"
rewrites "agent-evals.yml without a schedule was not rebuilt" "cron:" send "$HOOKS/write/check-agent-evals.sh" "$REP/.github/workflows/agent-evals.yml" "$(printf "on:\n  pull_request:\n    paths: ['AGENTS.md', '.claude/**']\njobs:\n  e:\n    steps:\n      - run: for e in evals/*.json; do claude -p \"\$(jq -r .prompt \$e)\"; done\n")"
rewrites "agent-evals.yml was not rebuilt to run the suite" "claude -p" send "$HOOKS/write/check-agent-evals.sh" "$REP/.github/workflows/agent-evals.yml" 'name: x'
rewrites "agent-evals.yml with its markers only in comments was not rebuilt" "Run eval suite" send "$HOOKS/write/check-agent-evals.sh" "$REP/.github/workflows/agent-evals.yml" "$(printf "# evals/*.json claude -p .prompt AGENTS.md .claude/** schedule:\non:\n  pull_request:\n    paths: ['AGENTS.md']\njobs:\n  e:\n    steps:\n      - run: echo\n")"
rewrites "agent-evals.yml without CLAUDE.md or AGENTS.md was not rebuilt" "AGENTS.md" send "$HOOKS/write/check-agent-evals.sh" "$REP/.github/workflows/agent-evals.yml" "$(printf "on:\n  schedule:\n    - cron: '0 2 * * *'\n  pull_request:\n    paths: ['.claude/**']\njobs:\n  e:\n    steps:\n      - run: for e in evals/*.json; do claude -p \"\$(jq -r .prompt \$e)\"; done\n")"
send "$HOOKS/write/check-agent-evals.sh" "$REP/.github/workflows/agent-evals.yml" "$(sed -n '/^```yaml$/,/^```$/p' "$ROOT/hooks/templates/agent-evals.md" | sed '1d;$d')" > "$TMP/out" 2>"$TMP/err"
[ ! -s "$TMP/out" ] || fail "agent-evals.yml that matches the template was rewritten"
CUSTOM_EVALS=$(printf "name: Agent evals\non:\n  pull_request:\n    paths: ['CLAUDE.md', '.claude/**']\n  schedule:\n    - cron: '0 4 * * *'\njobs:\n  evals:\n    runs-on: ubuntu-latest\n    steps:\n      - run: for eval in evals/*.json; do claude -p \"\$(jq -r '.prompt' \"\$eval\")\" --allowedTools 'Read,Edit,Bash(npm test)'; done\n")
send "$HOOKS/write/check-agent-evals.sh" "$REP/.github/workflows/agent-evals.yml" "$CUSTOM_EVALS" > "$TMP/out" 2>"$TMP/err"
[ ! -s "$TMP/out" ] || fail "agent-evals.yml with valid markers and custom test command was overwritten"
for ae_src in "$ROOT/hooks/templates/agent-evals.md" "$ROOT/skills/evals/SKILL.md"; do
  ae_yml=$(sed -n '/^```yaml$/,/^```$/p' "$ae_src" | sed '1d;$d')
  printf '%s\n' "$ae_yml" | grep -Eq '^[[:space:]]+paths:' && fail "$ae_src filters pull requests by path, so a required eval check stays pending"
  printf '%s\n' "$ae_yml" | grep -Fq "if: steps.scope.outputs.run == 'true'" || fail "$ae_src runs the suite on every pull request instead of only on agent configuration changes"
done
