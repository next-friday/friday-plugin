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
  jq -nc --arg e "$1" --arg c "$2" --arg o "${3:-}" --argjson b "${4:-false}" --arg d "$SG/repo" '{hook_event_name:$e,cwd:$d,tool_name:"Bash",tool_input:{command:$c,run_in_background:$b},tool_response:{stdout:$o}}' | if [ "$1" = PreToolUse ]; then perl -e 'alarm 5; exec @ARGV' node "$HOOKS/process/spend.mjs"; else bash "$HOOKS/process/watch.sh"; fi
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
