
SP="$TMP/sec-prot"
mkdir -p "$SP/app"
DASH=-----
SK=sk

expect 2 "A write with an AWS key was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/config.ts" "const key = \"$AWS_KEY\""
grep -F "an AWS access key on line 1" "$TMP/err" > /dev/null || fail "Secret block message does not name the kind and line"
grep -F "$AWS_KEY" "$TMP/err" > /dev/null && fail "Secret block message prints the value"
expect 0 "A documented example key was blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/config.ts" 'const key = "AKIAIOSFODNN7''EXAMPLE"'
expect 2 "A write with a private key was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/id" "$DASH""BEGIN OPENSSH PRIVATE KEY$DASH"
expect 2 "A password value was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/db.ts" 'const password = "hunter2hunter2"'
expect 2 "A password in a URL was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/.env" 'DATABASE_URL=postgres://app:s3cretpass@db/app'
expect 2 "EXAMPLE on the same line got a key through" send "$HOOKS/write/check-secrets.sh" "$SP/app/config.ts" "const key = \"$AWS_KEY\" // EXAMPLE"
expect 0 "A password read from the environment was blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/db.ts" 'const password = process.env.DB_PASSWORD'

expect 2 "A PGP private key block was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/key.asc" "$DASH""BEGIN PGP PRIVATE KEY BLOCK$DASH"
expect 2 "An AWS secret access key was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/.env" "aws_secret_access_key = \"$(printf 'Zx9Qw8Er7T%.0s' 1 2 3 4)\""
expect 0 "A CSS class with sk- was blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/a.css" '.task-list-item-checkbox-container-wrapper-element-a {}'

printf 'token=ghp_%sZ\n' "$(printf 'a1%.0s' 1 2 3 4 5 6 7 8 9 10 11)" > "$SP/app/split.env"
expect 2 "Two edits that join a token got it through" run_edit_hook check-secrets.sh "$SP/app/split.env" 'Z' "Z$(printf 'b2%.0s' 1 2 3 4 5 6 7)"
printf 'old = "%s"\nx=1\n' "$AWS_KEY" > "$SP/app/old.env"
expect 0 "An edit beside a credential already in the file was blocked" run_edit_hook check-secrets.sh "$SP/app/old.env" 'x=1' 'x=2'

STRIPE_KEY="sk_live_$(printf 'a1%.0s' 1 2 3 4 5 6 7 8 9 10 11 12)"
expect 2 "A Stripe live key was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/pay.ts" "const stripe = \"$STRIPE_KEY\""
expect 2 "An unquoted .env password was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/.env" 'DB_PASSWORD=hunter2hunter2'
expect 2 "A YAML password was not blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/db.yaml" 'password: hunter2hunter2'
expect 0 "A password label was blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/form.ts" 'const label = { password: "Password" }'
expect 0 "A secret name was blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/github.ts" 'token: { secretName: "GITHUB_TOKEN" }'
expect 2 "A notebook cell got a key through" notebook_edit check-secrets.sh "$SP/app/a.ipynb" "key = \"$AWS_KEY\""

for line in "const k = \"$SK-ant-api03-$(printf 'aB3%.0s' 1 2 3 4 5 6 7 8 9 10 11)\"" "const k = \"$SK-proj-abc-$(printf 'd4e%.0s' 1 2 3 4 5 6 7 8 9)\"" 'headers: { Authorization: "Bearer abcDEF1234567890xyzQRS" }' 'const p = process.env.DB_PASSWORD || "hunter2hunter2x9"' 'db_pass = "Zq8xLm2Pw9Rt"' 'x-api-key: Ab12Cd34Ef56Gh78'; do
  expect 2 "This credential was not blocked: $line" send "$HOOKS/write/check-secrets.sh" "$SP/app/creds.ts" "$line"
done
for line in 'secret_arn = "arn:aws:secretsmanager:us-east-1:123:secret:db"' 'password: "test_password_123"' 'const tokenType = "bearer_token_v2"' '.sk-button-primary-container-wrapper-12345678 {}'; do
  expect 0 "This value that holds no secret was blocked: $line" send "$HOOKS/write/check-secrets.sh" "$SP/app/creds.ts" "$line"
done
printf 'k = "%s\n%s"\n' "${AWS_KEY%????????}" "${AWS_KEY#????????????}" > "$SP/app/split.ts"
expect 2 "An edit that joins a split key was not blocked" run_edit_hook check-secrets.sh "$SP/app/split.ts" "$NL" ''
expect 2 "A typed password literal passed" send "$HOOKS/write/check-secrets.sh" "$SP/app/a.ts" 'const password: string = "hunter2hunter2"'
expect 0 "A typed password read from the environment was blocked" send "$HOOKS/write/check-secrets.sh" "$SP/app/a.ts" 'const password: string = process.env.DB_PASSWORD'

PW="hunter2""abc9"
RAND="q7Lm2Zx9""Kp4Rt8Vw3Ny6Bd1"
DOT="form.""password2"
URL="https://login.example.com/oauth2/token"
REG="us-east-""1"
for line in "      - DB_PASSWORD=$PW" "  - password: $PW" "  - \"DB_PASSWORD=$PW\"" "      - 'API_TOKEN=$PW'"; do
  expect 2 "A secret in a YAML list item was not blocked: $line" send "$HOOKS/write/check-secrets.sh" "$SP/app/compose.yaml" "$line"
done

for line in '  token: oauth2Client.credentials.access_token' 'password=form.password2' 'tokenEndpoint: https://example.com/oauth2/token' 'tokenizer: Qwen2.5-7B-Instruct' "const TOKEN_ENDPOINT = \"$URL\";" "secretsRegion = \"$REG\"" \
  'token_endpoint: https://auth.example.com:8443/realms/main/protocol/openid-connect/token' 'apiKey: env2.OPENAI_API_KEY' \
  '  - secretKey: AUTH0_CLIENT_SECRET' '  - secretRef: app-secrets-v2' '  - secretKey: db-password-v2' '- token: npm-automation-2fa' '- password: at-least-8-characters'; do
  expect 0 "This line that holds no secret was blocked: $line" send "$HOOKS/write/check-secrets.sh" "$SP/app/config.ts" "$line"
done
for line in "  token: $PW" "password=$PW" "tokenizerToken: $PW" "secretsRegionKey = \"$PW\"" "const TOKEN = \"$PW\"" "tokenEndpoint: $PW" "const TOKEN_ENDPOINT = \"$PW\";" "password: ${PW%abc9}.abc9" \
  "password = \"$DOT\"" "DB_PASSWORD=$DOT" "export DB_PASSWORD=$DOT" "  - API_TOKEN=$DOT" "DB_PASSWORD: $DOT" \
  "token: MTA4NzY1.GaBcDe.$RAND" "password=$RAND.$RAND" "token: aB3x9.Kq7mZ2p" \
  "tokenEndpoint: https://bot:$PW@example.com/oauth2/token" "tokenEndpoint: https://$PW@example.com/oauth2/token" \
  "tokenEndpoint: https://example.com/cb?access_token=$PW" "const TOKEN_ENDPOINT = \"https://example.com/cb?key=$PW\";" \
  "db_password=Welcome1"".prod" "password=Passw0rd"".corp" "  password: kJq8s"".Qpmzx" "password: ${PW%abc9}.abc" \
  "SLACK_TOKEN=https://example.com/hooks/AbCdEfGh7""jKlMnOp" "token: https://example.com/hooks/abcdefgh7""jklmnop" \
  "  - password: 550e8400-e29b-41d4-a716-""446655440000" "  - DB_PASSWORD=app-secrets-""v2" \
  "token: https://example.com/hooks/$RAND" "token: https://example.com/oauth2/$PW" "secret = process.env.HOOK || \"https://example.com/hooks/$RAND\""; do
  expect 2 "This credential was not blocked: $line" send "$HOOKS/write/check-secrets.sh" "$SP/app/creds.yaml" "$line"
done

long_line() {
  perl -e 'print $ARGV[0] x (102400 / length $ARGV[0]), "\n"' "$1" | jq -Rs --arg p "$SP/app/blob.ts" '{tool_input:{file_path:$p, content:.}}' > "$SP/long.json"
}
within_15s() {
  perl -e '$p = fork; if (!$p) { setpgrp; exec @ARGV; exit 127 } $SIG{ALRM} = sub { kill "KILL", -$p; exit 124 }; alarm 15; waitpid $p, 0; exit($? ? ($? >> 8 || 1) : 0)' "$@"
}
for unit in 0123456789abcdef token eyJ; do
  long_line "$unit"
  expect 0 "A 100 KB line of $unit did not pass in time" within_15s sh "$HOOKS/write/check-secrets.sh" < "$SP/long.json"
done

PROT="$SP/repo"
mkdir -p "$PROT/.claude" "$PROT/src/gen" "$PROT/migrations"
git -C "$PROT" init -q
printf '%s\n' '# Generated code' 'src/gen/*' 'migrations/* ticket' > "$PROT/.claude/protected-paths"
git -C "$PROT" add -A && git -C "$PROT" commit -q -m init

expect_ask "An edit to a generated path did not ask" send "$HOOKS/write/check-protected.sh" "$PROT/src/gen/api.ts" 'x'
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F 'matches the line `src/gen/*`' > /dev/null || fail "Protected path message does not name the line"
expect_ask "A migration edit without a ticket did not ask" send "$HOOKS/write/check-protected.sh" "$PROT/migrations/001.sql" 'x'
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "CHANGE_TICKET is not set" > /dev/null || fail "Ticket message missing"
set +e
printf '%s' 'x' | jq -Rs --arg p "$PROT/migrations/001.sql" '{tool_input:{file_path:$p, content:.}}' | CHANGE_TICKET=CHG-1 sh "$HOOKS/write/check-protected.sh" > /dev/null 2>"$TMP/err"
code=$?
set -e
[ "$code" -eq 0 ] || fail "A migration edit with a ticket was blocked"
expect_ask "A blank CHANGE_TICKET passed the ticket rule" sh -c "jq -n --arg p '$PROT/migrations/001.sql' '{tool_input:{file_path:\$p, content:\"x\"}}' | CHANGE_TICKET=' ' sh '$HOOKS/write/check-protected.sh'"
tk_edit() {
  jq -n --arg p "$PROT/migrations/001.sql" '{tool_input:{file_path:$p, content:"x"}}' | CHANGE_TICKET="$1" sh "$HOOKS/write/check-protected.sh"
}
for ticket in none x 1 yes 'CHG-1; rm -rf' 'CHG 1' 'TBD' 'todo'; do
  expect_ask "A CHANGE_TICKET of '$ticket' passed the ticket rule" tk_edit "$ticket"
  jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F "does not match the pattern" > /dev/null || fail "Ticket format message missing for '$ticket'"
done
for ticket in CHG-1042 INC0012345 JIRA-77 '  CHG-7  '; do
  expect 0 "A CHANGE_TICKET of '$ticket' was blocked" tk_edit "$ticket"
done
PROT2="$SP/repo2"
mkdir -p "$PROT2/.claude" "$PROT2/migrations"
git -C "$PROT2" init -q
printf '%s\n' 'migrations/* ticket CHG-[0-9]{4}' 'db/* ticket INC-[0-9]+' > "$PROT2/.claude/protected-paths"
tk2_edit() {
  jq -n --arg p "$PROT2/$2" '{tool_input:{file_path:$p, content:"x"}}' | CHANGE_TICKET="$1" sh "$HOOKS/write/check-protected.sh"
}
expect_ask "A ticket outside the line's own pattern passed" tk2_edit CHG-12 migrations/001.sql
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F 'CHG-[0-9]{4}' > /dev/null || fail "Custom ticket pattern missing from the message"
jq -r '.hookSpecificOutput.permissionDecisionReason' "$TMP/out" | grep -F 'grant ticket <id>' > /dev/null || fail "The ticket ask names no grant command"
tk2_cloud() { (export CLAUDE_CODE_REMOTE=true; tk2_edit "$@"); }
for ticket in '' CHG-12; do
  expect_ask "A cloud session edited a ticket path with the ticket '$ticket'" tk2_cloud "$ticket" migrations/001.sql
  ! grep -F 'own terminal' "$TMP/out" > /dev/null || fail "The ticket ask sent the person to a terminal"
done
expect_ask "A ticket that the default pattern accepts passed a custom pattern" tk2_edit INC-1234 migrations/001.sql
expect 0 "A ticket that matches the custom pattern was blocked" tk2_edit CHG-1234 migrations/001.sql
expect 0 "A ticket that matches the second line's pattern was blocked" tk2_edit INC-9 db/x.sql
expect 2 "An edit to the protected list was not blocked" send "$HOOKS/write/check-protected.sh" "$PROT/.claude/protected-paths" 'x'
expect 0 "An edit outside the protected list was blocked" send "$HOOKS/write/check-protected.sh" "$PROT/src/app.ts" 'x'
expect 2 "An edit to .claude/settings.json was not blocked" send "$HOOKS/write/check-protected.sh" "$PROT/.claude/settings.json" 'x'

expect_ask "A .. path got an edit to a generated path through" send "$HOOKS/write/check-protected.sh" "$PROT/nope/../src/gen/api.ts" 'x'
ln -s .claude/protected-paths "$PROT/pp"
expect 2 "A symlink got an edit to the protected list through" send "$HOOKS/write/check-protected.sh" "$PROT/pp" 'x'
rm "$PROT/pp"
if [ "$(git -C "$PROT" config --bool core.ignorecase)" = true ]; then
  expect_ask "Upper case got an edit to a generated path through" send "$HOOKS/write/check-protected.sh" "$PROT/SRC/GEN/api.ts" 'x'
fi
expect_ask "A notebook edit got into a generated path" notebook_edit check-protected.sh "$PROT/src/gen/a.ipynb" 'x = 1'

printf 'src/gen/*' > "$PROT/.claude/protected-paths"
expect_ask "A last protected line without a newline was skipped" send "$HOOKS/write/check-protected.sh" "$PROT/src/gen/api.ts" 'x'
printf 'src/gen/*\r\n' > "$PROT/.claude/protected-paths"
expect_ask "A CRLF protected list was skipped" send "$HOOKS/write/check-protected.sh" "$PROT/src/gen/api.ts" 'x'
for list in 'migrations/* ticket\nmigrations/*' 'src/gen/' '/src/gen/*' './src/gen/*'; do
  printf "$list\n" > "$PROT/.claude/protected-paths"
  target=$PROT/src/gen/api.ts
  case "$list" in migrations*) target=$PROT/migrations/001.sql ;; esac
  expect_ask "This protected list let the write through: $list" env CHANGE_TICKET=CHG-1 sh -c 'jq -n --arg p "$1" "{tool_input:{file_path:\$p, content:\"x\"}}" | sh "$2"' _ "$target" "$HOOKS/write/check-protected.sh"
done
git -C "$PROT" checkout -q -- .claude/protected-paths
git -C "$PROT" remote add origin git@github.com:acme/app.git
expect 2 "An edit to the protected list passed in a GitHub repository" send "$HOOKS/write/check-protected.sh" "$PROT/.claude/protected-paths" 'x'
grep -F "https://github.com/acme/app/edit/$(git -C "$PROT" symbolic-ref --short HEAD)/.claude/protected-paths" "$TMP/err" > /dev/null || fail "The block names no page to edit the file from a phone"
git -C "$PROT" remote remove origin
expect 2 "An edit to .git/config passed" send "$HOOKS/write/check-protected.sh" "$PROT/.git/config" '[remote "r2"]'
expect 2 "A protected settings write passed" send "$HOOKS/write/check-protected.sh" "$PROT/.claude/settings.json" '{}'
expect 2 "A write to .claude/hooks/ passed" send "$HOOKS/write/check-protected.sh" "$PROT/.claude/hooks/custom.sh" '#!/bin/sh'
