command -v claude > /dev/null 2>&1 || fail "Install Claude Code 2.1.328 or later. The band tests run with claude plugin test."
command claude plugin test "$ROOT" > "$TMP/band" 2>&1 || fail "$(cat "$TMP/band")"
grep -q '^ *[1-9][0-9]* pass$' "$TMP/band" || fail "claude plugin test ran no band test: $(cat "$TMP/band")"
