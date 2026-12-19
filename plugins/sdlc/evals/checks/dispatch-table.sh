DT="$TMP/dispatch"
mkdir -p "$DT"
git init -q -b main "$DT/r"
mkdir -p "$DT/r/src" "$DT/r/tests"
printf '# Plan\n' > "$DT/r/README.md"
echo 'export const a = 1' > "$DT/r/src/a.ts"
git -C "$DT/r" add -A && git -C "$DT/r" commit -qm 'chore(x): init'
git -C "$DT/r" update-ref refs/remotes/origin/main HEAD
git -C "$DT/r" switch -qc feat/x
mkdir -p "$DT/r/intent/feat-x"
printf '# Plan: feat-x\n\nAccepted by: p on 2026-01-01 10:00.\n\n## Files that change\n\n- `src/a.ts`: change it.\n\n## Order of work\n\n1. x\n\n## Proof\n\nx\n\n## Risks\n\nnone\n' > "$DT/r/intent/feat-x/plan.md"
git -C "$DT/r" add -A && git -C "$DT/r" commit -qm 'docs(plan): accept plan'
git init -q -b main "$DT/plain"
git -C "$DT/plain" commit -q --allow-empty -m init

dt_bash() { jq -nc --arg c "$1" --arg d "$2" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}' | SDLC_HOOK_ENGINE=$dt_engine bash "$HOOKS/dispatch/bash.sh"; }
dt_write() { jq -nc --arg f "$1" --arg c "$2" --arg d "$3" '{tool_name:"Write",tool_input:{file_path:$f,content:$c},cwd:$d}' | SDLC_HOOK_ENGINE=$dt_engine sh "$HOOKS/dispatch/write.sh"; }
dt_result() {
  set +e
  "$@" > "$TMP/out" 2> "$TMP/err"
  dt_rc=$?
  set -e
  if [ "$dt_rc" -eq 0 ] && grep -Fq '"permissionDecision":"ask"' "$TMP/out"; then echo ask; elif [ "$dt_rc" -eq 0 ]; then echo pass; else echo "exit $dt_rc"; fi
}

for dt_engine in sh ts; do
  [ "$dt_engine" = sh ] || command -v node > /dev/null 2>&1 || continue
  expect 2 "$dt_engine let the agent write an acceptance line" dt_bash "echo 'Accepted by: Ada' >> intent/feat-x/plan.md" "$DT/r"
  expect 2 "$dt_engine let the agent run the grant command" dt_bash 'npx github:next-friday/friday-plugin grant release abc123' "$DT/r"
  expect 2 "$dt_engine let a bad header through when a push follows it" dt_bash 'git commit -m "bad header" && git push origin main' "$DT/r"
  expect_ask "$dt_engine did not ask before a push to main" dt_bash 'git push origin main' "$DT/r"
  for dt_cmd in 'tar czf out.tgz --exclude=.git .' 'rsync -a --exclude .git . ../copy' 'npm install git+https://github.com/acme/lib.git' 'ls -la' 'git status'; do
    expect 0 "$dt_engine stopped a command that changes no git state: $dt_cmd" dt_bash "$dt_cmd" "$DT/r"
  done
  expect 0 "$dt_engine stopped an intent write on the folder that a slash branch maps to" dt_write "$DT/r/intent/feat-x/notes.md" 'Notes.' "$DT/r"
  expect 0 "$dt_engine stopped an it.todo line" dt_write "$DT/r/tests/a.test.ts" "it.todo('handles a refund')" "$DT/r"
  expect 0 "$dt_engine stopped an allow attribute" dt_write "$DT/r/src/lib.rs" '#[allow(dead_code)]' "$DT/r"
  expect 0 "$dt_engine stopped a Stripe test key" dt_write "$DT/r/src/pay.ts" "const key = \"sk_test_$(printf 'aB3%.0s' 1 2 3 4 5 6 7 8)\"" "$DT/r"
  expect 2 "$dt_engine let a dotenv secret on line 3 through" dt_write "$DT/r/.env.local" "$(printf 'A=1\nB=2\nDB_PASSWORD=hunter2hunter2\n')" "$DT/r"
  expect 2 "$dt_engine let a quoted runbook path through" dt_bash 'sh run"books"/evil.sh' "$DT/r"
  expect 2 "$dt_engine let a Stripe live key through" dt_write "$DT/r/src/pay.ts" "const key = \"sk_live_$(printf 'aB3%.0s' 1 2 3 4 5 6 7 8)\"" "$DT/r"
  (
    unset SDLC_HOOK_SCOPE
    expect 0 "$dt_engine checked a repository with no sdlc files when the scope is unset" dt_bash 'git push origin main' "$DT/plain"
  )
done

if command -v node > /dev/null 2>&1; then
  for dt_cmd in 'git rebase main' 'git cherry-pick main' 'git commit -am "chore(x): fix"' 'git merge main' 'git push origin feat/x' 'git reset --hard main'; do
    for dt_dir in "$DT/r" "$DT/plain"; do
      dt_sh=$(dt_engine=sh dt_result dt_bash "$dt_cmd" "$dt_dir")
      dt_ts=$(dt_engine=ts dt_result dt_bash "$dt_cmd" "$dt_dir")
      [ "$dt_sh" = "$dt_ts" ] || fail "The engines differ on $dt_cmd in $(basename "$dt_dir"): sh $dt_sh, ts $dt_ts"
    done
  done
fi
true
