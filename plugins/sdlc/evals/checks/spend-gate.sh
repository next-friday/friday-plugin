command -v node > /dev/null 2>&1 || { echo "The spend gate needs node."; exit 0; }
SG="$TMP/spend-gate"
mkdir -p "$SG"

sg_commit() {
  git -C "$1" add -A && git -C "$1" -c user.name=eval -c user.email=eval@example.com -c commit.gpgsign=false commit -qm "chore(eval): seed" --allow-empty
}
sg_repo() {
  mkdir -p "$1" && git -C "$1" init -q && echo 1 > "$1/a.ts" && sg_commit "$1"
}
sg_hook() {
  jq -nc --arg e "$1" --arg c "$2" --arg o "${3:-}" --argjson b "${4:-false}" --arg d "${SG_CWD:-$SG/repo}" '{hook_event_name:$e,cwd:$d,tool_name:"Bash",tool_input:{command:$c,run_in_background:$b},tool_response:{stdout:$o}}' | if [ "$1" = PreToolUse ]; then perl -e 'alarm 5; exec @ARGV' node "$HOOKS/process/spend.mjs"; else bash "$HOOKS/process/watch.sh"; fi
}
sg_expect() {
  sg_out=$(sg_hook PreToolUse "$2") || fail "The spend gate failed on: $2"
  sg_got=$(printf '%s' "$sg_out" | jq -r '.hookSpecificOutput.permissionDecision')
  [ "${sg_got:-pass}" = "$1" ] || fail "$3 (got ${sg_got:-pass}, wanted $1): $2"
}
sg_passed() {
  sg_hook PostToolUse "$1" "${2:-Tests 5 passed}" "${3:-false}" || fail "The spend gate did not record: $1"
}

sg_repo "$SG/repo"
sg_repo "$SG/other"
echo 'railway run -s core -- pnpm --filter core evaluate:assistant' > "$SG/repo/live.sh"
echo 'pnpm exec vitest run "$1"' > "$SG/repo/wrap.sh"

sg_expect ask 'curl -H "x: $GEMINI_API_KEY" https://example.com' "A call with a paid key passed"
sg_expect ask 'SOME_VENDOR_API_KEY=x node call.mjs' "A call with the key of an unlisted provider passed"
for sg_host in generativelanguage.googleapis.com api.openai.com api.anthropic.com; do
  sg_expect ask "curl https://$sg_host/v1/models" "A call to the paid host $sg_host passed"
done
for sg_tool in railway doppler op infisical; do
  sg_expect ask "$sg_tool run -- node call.mjs" "A command that takes keys from $sg_tool passed"
done
sg_expect pass 'grep -rn GEMINI_API_KEY src | head' "A search for a key name was stopped"
sg_expect ask 'bash live.sh' "A paid command inside a script passed"
sg_expect ask 'cd x && pnpm --filter core evaluate:assistant' "A paid package script passed"
sg_expect ask 'claude plugin eval ./plugins/sdlc' "A live eval run passed"
sg_expect ask 'npx -y pnpm -C apps/core run evaluate' "A paid script after two package managers passed"
sg_expect pass 'grep -rn evaluate src | head' "A search for a script name was stopped"
sg_expect pass 'pnpm exec eslint test/evals/a.ts' "A lint of an eval file was taken for a paid run"
sg_expect pass "cat > n.md <<'EOF'
pnpm evaluate GEMINI_API_KEY
EOF" "A document that names a paid command was stopped"
sg_passed "cat > n.md <<'EOF'
pnpm test
EOF"
sg_expect pass "cat > n.md <<'EOF'
pnpm test
EOF" "A document that names a check was taken for a check"
mkdir "$SG/repo/next.js"
sg_expect pass 'node next.js' "A folder with a script name stopped a command"
sg_expect pass "cd $SG && pnpm test" "A check outside a git repository was stopped"
sg_expect pass "npm $(perl -e 'print "-C=! " x 40') x" "Repeated flags were taken for a check"
for sg_word in 'a' 'a.' "<<A
" '<<A ' 'npm '; do
  perl -e 'print $ARGV[0] x (190000 / length $ARGV[0])' "$sg_word" > "$SG/repo/long.sh"
  sg_expect pass 'bash long.sh' "A long script stopped the gate"
done
rm "$SG/repo/long.sh"
printf 'let a = 1 << size\npnpm test\n' > "$SG/repo/shift.sh"
sg_passed 'bash shift.sh'
sg_expect deny 'bash shift.sh' "A shift operator hid a check"
printf 'let a = 1 << size\npnpm evaluate\n' > "$SG/repo/shift.sh"
sg_expect ask 'bash shift.sh' "A shift operator hid a paid command"
sg_passed "npx -y pnpm -C $SG/other run test"
sg_expect deny "npx -y pnpm -C $SG/other run test" "A check after two package managers ran again"
sg_expect pass 'git push origin HEAD' "A push was stopped by the spend gate"

sg_expect pass 'pnpm test' "The first run of a check was blocked"
sg_passed 'pnpm test'
sg_expect deny 'pnpm test' "A check that passed on the same code ran again"
sg_commit "$SG/repo"
sg_expect deny 'pnpm test' "A commit of the same files opened the check again"
sg_expect pass 'pnpm exec vitest run b' "Another check was blocked"
echo 2 > "$SG/repo/a.ts"
sg_expect pass 'pnpm test' "A check was blocked after a file changed"

sg_passed 'bash wrap.sh q' 'q: exit 1 Tests 2 failed'
sg_expect pass 'bash wrap.sh q' "A failed check was blocked"
sg_passed 'bash wrap.sh q' 'q: exit 0 Tests 2 passed, 0 failed'
sg_expect deny 'bash wrap.sh q' "A passed check in a script ran again"
sg_passed 'pnpm lint' '' true
sg_expect pass 'pnpm lint' "A start in the background counted as a pass"
sg_passed 'pnpm typecheck > /dev/null 2>&1; echo "rc=$?"' 'rc=3'
sg_expect pass 'pnpm typecheck > /dev/null 2>&1; echo "rc=$?"' "A check behind another step counted with no pass in the output"
sg_passed 'pnpm typecheck | tail -1' 'see the log'
sg_expect pass 'pnpm typecheck | tail -1' "A piped check counted with no pass in the output"
sg_passed 'pnpm typecheck | tail -1'
sg_expect pass 'pnpm typecheck | tail -1' "A piped check counted, and the pipe can cut a failure off"
sg_passed 'pnpm typecheck 2>&1 && echo ok' 'ok'
sg_expect deny 'pnpm typecheck 2>&1 && echo ok' "A check joined with && ran again"
sg_passed 'pnpm build' 'done'
sg_expect pass 'pnpm build' "A build was blocked"

sg_passed "cd $SG/other && pnpm test"
sg_expect deny "cd $SG/other && pnpm test" "A check in another folder ran again"
echo 2 > "$SG/other/a.ts"
sg_expect pass "cd $SG/other && pnpm test" "A check was blocked after a file in its folder changed"
sg_passed 'cd $X && pnpm test'
sg_expect pass 'cd $X && pnpm test' "A check in an unknown folder was blocked"

echo '.env' > "$SG/repo/.gitignore" && echo A=1 > "$SG/repo/.env"
sg_passed 'pnpm test'
sg_expect deny 'pnpm test' "A check with the same settings ran again"
echo A=22 > "$SG/repo/.env"
sg_expect pass 'pnpm test' "A check was blocked after an ignored .env file changed"

mkdir -p "$SG/repo/packages/a" "$SG/repo/packages/b"
ln -s "$SG/repo/packages/a" "$SG/link-a"
SG_CWD="$SG/repo/packages/a"
sg_passed 'pnpm test'
sg_expect deny 'pnpm test' "A check in the same package ran again"
SG_CWD="$SG/repo/packages/b"
sg_expect pass 'pnpm test' "A check that passed in one package blocked another package"
SG_CWD="$SG/link-a"
sg_expect deny 'pnpm test' "A symlink to the same package opened the check again"
SG_CWD=

mkdir -p "$SG/repo/packages/a"
for sg_command in 'pkill -f vitest' 'rm -rf node_modules/.cache/jest' 'pip install pytest' 'pnpm add -D jest' 'npx tsc --version' 'npx vitest --help' 'npx tsc -p tsconfig.build.json'; do
  sg_passed "$sg_command"
  sg_expect pass "$sg_command" "A command that runs no check was blocked"
done
for sg_command in './node_modules/.bin/vitest run' 'CI=1 npx jest' 'python3 -m pytest -q' 'pnpm --filter web exec vitest run' 'pnpm -C packages/a vitest run' 'pnpm -w vitest run' 'go test ./...' 'cargo test' 'npx playwright test' 'npx eslint src' 'npx -p typescript tsc --noEmit' 'npx vue-tsc --noEmit' 'uv run pytest' 'poetry run pytest' 'bunx vitest' 'bun x jest@29' 'yarn workspace web jest' 'time npx jest --ci' 'timeout 600 npx vitest run' 'bash -c "npx vitest run c"' '(npx jest d)' 'node --experimental-vm-modules node_modules/jest/bin/jest.js' 'NODE_OPTIONS="--trace-warnings --no-deprecation" npx jest n' 'env -u FOO npx jest u'; do
  sg_passed "$sg_command"
  sg_expect deny "$sg_command" "A check that passed on the same code ran again"
done
for sg_command in '( ! npx jest f )' 'export OUT=$(npx jest o)' '! npx jest f' 'docker compose run app pytest; pnpm test g' '(npx jest h); pnpm test' 'pnpm test i && ! npx eslint i'; do
  sg_passed "$sg_command"
  sg_expect pass "$sg_command" "A check with a hidden exit code counted as a pass"
done

sg_script() {
  printf '%b' "$2" > "$SG/repo/$1"
}
sg_script tc.sh 'npm run typecheck 2>&1 | tail -20\n'
sg_script semi.sh 'npm run lint; echo done\n'
sg_script lines.sh 'npm run lint\necho done\n'
sg_script or.sh 'set -e\nnpm run lint || true\n'
sg_script amp.sh 'set -e\nnpm run lint &\nwait\n'
sg_script and.sh 'set -e\nnpm run lint && echo ok\necho done\n'
sg_script relaxed.sh 'set -e\nset +e\nnpm run lint\necho done\n'
sg_script late.sh 'npm run lint\nset -e\necho done\n'
sg_script pipe.sh 'set -e\nnpm run lint | tail -5\n'
sg_script condition.sh 'set -e\nif npm run lint; then echo ok; fi\n'
sg_script group.sh 'set -e\n{\n  npm run lint\n} 2>&1 | tee out.log\n'
sg_script shebang.sh '#!/bin/sh -e\nnpm run lint\necho done\n'
sg_script outer.sh 'set -e\nbash semi.sh\n'
sg_script piped.sh 'bash wrap.sh x | tail -3\n'
sg_script indented.sh 'if [ -n "$CI" ]; then\n  set -e\nfi\nnpm run lint\necho done\n'
sg_script names.sh 'set -- -name x\nnpm run lint\necho done\n'
sg_script inner.sh 'set -e\necho "$(npm run lint)"\necho done\n'
for sg_name in tc semi lines or amp and relaxed late pipe condition group shebang outer piped indented names inner; do
  sg_passed "bash $sg_name.sh"
  sg_expect pass "bash $sg_name.sh" "A script that hides the exit code of a check recorded a pass"
done
sg_script strict.sh 'set -euo pipefail\nnpm run typecheck 2>&1 | tail -20\necho done\n'
sg_script stops.sh 'set -e\nnpm run lint\necho done\n'
sg_script errexit.sh 'set -o errexit\n# run jest and eslint\nnpx eslint \\\n  src\necho done\n'
sg_script last.sh 'echo start\nnpm run lint &&\n  echo ok\n'
sg_script nested.sh 'set -e\nbash stops.sh\necho done\n'
for sg_name in strict stops errexit last nested; do
  sg_passed "bash $sg_name.sh"
  sg_expect deny "bash $sg_name.sh" "A script that keeps the exit code of a check ran again"
done
sg_passed './shebang.sh'
sg_expect deny './shebang.sh' "A script with -e in its first line ran again"
printf 'import { test } from "vitest";\ntest("a", () => {});\n' > "$SG/repo/a.test.js"
sg_passed 'npx vitest run a.test.js'
sg_expect deny 'npx vitest run a.test.js' "A test file that names its runner opened the check again"

echo 'const key = process.env.OPENAI_API_KEY;' > "$SG/repo/llm.js"
echo 'key = os.environ["OPENAI_API_KEY"]' > "$SG/repo/app.py"
for sg_command in 'npx prettier --write llm.js' 'node --check llm.js' 'ruff check app.py' 'mv app.py service.py' 'pnpm exec eslint --fix llm.js 2>&1' 'python3 -m black app.py' 'cp llm.js copy.js && chmod +x copy.js' 'npx eslint llm.js 2>&1 | tail -20' 'ruff check --fix app.py && git add app.py && pytest'; do
  sg_expect pass "$sg_command" "A command that runs no file asked about money"
done
for sg_command in 'node llm.js' 'npx vitest run llm.js' 'sometool app.py' 'OPENAI_API_KEY=x npx prettier --write a.ts' 'cp llm.js run.js && node run.js' 'mv llm.js run.js; node run.js' 'rm -f $(node llm.js)' 'touch x & node llm.js' 'npx prettier --check llm.js && node llm.js' 'PROMPT="a black cat" python3 app.py' 'uv run --extra mypy app.py' 'node -r prettier llm.js' 'env -u rm node llm.js' 'npx eslint -c llm.js a.js' 'npx prettier --plugin=./llm.js a.js' 'node --check -r ./llm.js a.js' 'npx prettier llm.js | node' 'cp llm.js run.js && find . -name run.js -exec node {} \;'; do
  sg_expect ask "$sg_command" "A command that can run a file with a paid key passed"
done
echo 'curl -H "x: $OPENAI_API_KEY" https://example.com' > "$SG/repo/keyed.sh"
sg_expect pass 'cd . && npx prettier --write llm.js > /dev/null' "A format with a discarded output asked about money"
echo 'cp keyed.sh run.sh' > "$SG/repo/setup.sh"
for sg_command in 'shfmt keyed.sh | sh' 'shfmt keyed.sh > run.sh && sh run.sh' 'bash setup.sh && bash run.sh'; do
  sg_expect ask "$sg_command" "A command that passes on a file with a paid key to a shell passed"
done
