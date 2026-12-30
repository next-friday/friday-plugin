ET="$TMP/eval-template"
mkdir -p "$ET/bin" "$ET/repo/evals"
sed -n '/name: Run eval suite/,$p' "$ROOT/hooks/templates/agent-evals.md" | sed -n '/run: |/,/^```$/p' | sed '1d;/^```$/d;s/^          //' > "$ET/run.sh"
sed -n '/^```sh$/,/^```$/p' "$ROOT/skills/evals/SKILL.md" | sed '1d;$d' > "$ET/repo/evals/check.sh"
chmod +x "$ET/repo/evals/check.sh"
cat > "$ET/bin/claude" <<'STUB'
#!/bin/sh
case "$*" in
  *'--tools '*) case "$2" in *made-by-agent*) echo "$STUB_VERDICT" ;; *) echo FAIL ;; esac ;;
  *) : > made-by-agent; echo '{"result":"done"}' ;;
esac
STUB
chmod +x "$ET/bin/claude"
printf '%s\n' '- Check: `true`' > "$ET/repo/CLAUDE.md"
printf '{"prompt":"x","checks":["y"]}\n' > "$ET/repo/evals/a.json"
git -C "$ET/repo" init -q -b main
git -C "$ET/repo" add -A
git -C "$ET/repo" -c user.name=e -c user.email=e@example.com commit -q -m "chore(eval): seed"
et_run() {
  (cd "$ET/repo" && PATH="$ET/bin:$PATH" GITHUB_WORKSPACE="$ET/repo" ANTHROPIC_API_KEY="$1" STUB_VERDICT="$2" EVAL_JOBS=2 EVAL_BUDGET_USD=1 EVAL_TOLERANCE="$3" bash -e "$ET/run.sh")
}
expect 0 "The eval workflow failed a passing case, or the judge did not see the diff" et_run key PASS 0
for et_awk in mawk gawk original-awk; do
  command -v "$et_awk" > /dev/null 2>&1 || continue
  ln -s "$(command -v "$et_awk")" "$ET/bin/awk"
  expect 0 "The eval workflow failed a passing case under $et_awk" et_run key PASS 0
  rm "$ET/bin/awk"
done
expect 1 "The eval workflow passed without an API key" et_run "" PASS 0
expect 1 "The eval workflow passed when no case passed" et_run key FAIL 0
printf '{"passed":2,"total":2}\n' > "$ET/repo/evals/results.jsonl"
git -C "$ET/repo" add -A && git -C "$ET/repo" -c user.name=e -c user.email=e@example.com commit -q -m "chore(evals): record run"
expect 0 "The eval workflow failed a rate that holds" et_run key PASS 0
printf '{"prompt":"x","checks":["y"]}\n' > "$ET/repo/evals/b.json"
printf '{"passed":2,"total":2}\n{"passed":3,"total":2}\n' > "$ET/repo/evals/results.jsonl"
git -C "$ET/repo" add -A && git -C "$ET/repo" -c user.name=e -c user.email=e@example.com commit -q -m "chore(evals): record run"
expect 1 "The eval workflow passed a fallen rate" et_run key PASS 0
expect 0 "The eval workflow ignored EVAL_TOLERANCE" et_run key PASS 2
for ae_src in hooks/templates/agent-evals.md; do
  ae_yml=$(sed -n '/^```yaml$/,/^```$/p' "$ROOT/$ae_src" | sed '1d;$d')
  printf '%s\n' "$ae_yml" | grep -A2 '^concurrency:' | tr -d '\n' | grep -F '  group: agent-evals-${{ github.event.pull_request.number || github.ref }}  cancel-in-progress: true' > /dev/null || fail "$ae_src does not cancel the earlier suite of a pull request"
done
awk '/id: scope/ { s = 1 } s && r && /^      - / { exit } s && r { sub(/^          /, ""); print } s && /^        run: \|/ { r = 1 }' "$ROOT/hooks/templates/agent-evals.md" > "$ET/scope.sh"
git init -q -b main "$ET/scope"
git -C "$ET/scope" -c user.name=e -c user.email=e@example.com commit -q --allow-empty -m "chore(eval): seed"
et_scope() {
  mkdir -p "$(dirname "$ET/scope/$2")"
  printf '%s\n' "$2" >> "$ET/scope/$2"
  git -C "$ET/scope" add -A && git -C "$ET/scope" -c user.name=e -c user.email=e@example.com commit -q -m "chore(eval): change"
  : > "$ET/scope.out"
  (cd "$ET/scope" && EVENT="$1" GITHUB_OUTPUT="$ET/scope.out" bash -e "$ET/scope.sh" > /dev/null)
  cat "$ET/scope.out"
}
for et_case in evals/a.json evals/check.sh evals/results.jsonl src/app.js; do
  [ "$(et_scope pull_request "$et_case")" = run=false ] || fail "The eval workflow starts a paid suite for a pull request that changes only $et_case"
done
for et_case in CLAUDE.md AGENTS.md .claude/settings.json .github/workflows/agent-evals.yml; do
  [ "$(et_scope pull_request "$et_case")" = run=true ] || fail "The eval workflow skipped the suite for a change of $et_case"
done
[ "$(et_scope schedule src/app.js)" = run=true ] || fail "The eval workflow skipped the scheduled suite"
[ "$(sed -n '/^```yaml$/,/^```$/p' "$ROOT/hooks/templates/agent-evals.md")" = "$(sed -n '/^```yaml$/,/^```$/p' "$ROOT/skills/evals/SKILL.md")" ] || fail "The agent-evals workflow in /sdlc:evals differs from hooks/templates/agent-evals.md"
