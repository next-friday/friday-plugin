UP_CLI="$(CDPATH= cd "$ROOT/../.." && pwd)/bin/friday-sdlc.ts"
UP_TAG="v$(jq -r '.version' "$ROOT/../../package.json")"
UP_RULES="$ROOT/skills/install/references/rules"
UP_REMOTE="$TMP/remote/acme/plugins"
UP_REPO="$TMP/update-repo"

git init -q "$UP_REMOTE"
git -C "$UP_REMOTE" commit -q --allow-empty -m "chore(repo): start"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.$TMP/remote/.insteadOf" GIT_CONFIG_VALUE_0="https://github.com/"

up_settings() {
  printf '{\n  "extraKnownMarketplaces": {\n    "other": { "source": { "source": "github", "repo": "acme/other", "ref": "v0.0.1" } },\n    "friday-plugins": {\n      "source": { "source": "github", "repo": "acme/plugins", "ref": "%s" }\n    }\n  },\n  "enabledPlugins": { "sdlc@friday-plugins": true }\n}\n' "$1"
}
up_run() { node "$UP_CLI" update --dir "$UP_REPO"; }
up_agent_run() { CLAUDECODE=1 node "$UP_CLI" update --dir "$UP_REPO"; }
up_commit() { git -C "$UP_REPO" add -A && git -C "$UP_REPO" commit -q -m "chore(sdlc): save"; }
up_said() { grep -F -- "$1" "$TMP/out" "$TMP/err" > /dev/null || fail "friday-sdlc.ts update did not say: $1"; }

mkdir -p "$UP_REPO"
expect 1 "friday-sdlc.ts update ran outside a git repository" node "$UP_CLI" update --dir "$TMP/remote"
git init -q -b main "$UP_REPO"
expect 1 "friday-sdlc.ts update ran in a repository with no sdlc setup" up_run
up_said "/sdlc:install setup"

mkdir -p "$UP_REPO/.claude/rules/sdlc"
printf 'deploy:\n' > "$UP_REPO/sdlc.yml"
printf '# Old rule\n' > "$UP_REPO/.claude/rules/sdlc/sdlc-agent.md"
printf '# Old optional rule\n' > "$UP_REPO/.claude/rules/sdlc/typescript-first.md"
printf '# Team rule\n' > "$UP_REPO/.claude/rules/sdlc/team.md"
printf '# App\n\n- Check: npm test\n' > "$UP_REPO/CLAUDE.md"
up_settings v0.1.0 > "$UP_REPO/.claude/settings.json"
up_commit

expect 1 "friday-sdlc.ts update used a version with no release" up_run
up_said "cannot find the release $UP_TAG"
[ -z "$(git -C "$UP_REPO" status --porcelain)" ] || fail "friday-sdlc.ts update changed a file for a version with no release"
git -C "$UP_REMOTE" tag "$UP_TAG"

printf '# My edit\n' > "$UP_REPO/.claude/rules/sdlc/sdlc-agent.md"
expect 1 "friday-sdlc.ts update reported success with a kept file" up_run
up_said "Kept .claude/rules/sdlc/sdlc-agent.md"
grep -qx '# My edit' "$UP_REPO/.claude/rules/sdlc/sdlc-agent.md" || fail "friday-sdlc.ts update replaced an uncommitted edit"
cmp -s "$UP_RULES/cost-of-runs.md" "$UP_REPO/.claude/rules/sdlc/cost-of-runs.md" || fail "friday-sdlc.ts update stopped at a kept file"
grep -F '"ref": "v0.1.0"' "$UP_REPO/.claude/settings.json" > /dev/null || fail "friday-sdlc.ts update moved the version while a rule file stayed old"
git -C "$UP_REPO" checkout -q -- . && git -C "$UP_REPO" clean -fdq

expect 1 "friday-sdlc.ts update reported success to an agent that cannot set the version" up_agent_run
up_said "edit the file on the GitHub website, or run the same command in their own terminal"
git -C "$UP_REPO" diff --quiet -- .claude/settings.json || fail "friday-sdlc.ts update changed .claude/settings.json for an agent"
cmp -s "$UP_RULES/sdlc-agent.md" "$UP_REPO/.claude/rules/sdlc/sdlc-agent.md" || fail "friday-sdlc.ts update did not update the rules for an agent"

expect 0 "friday-sdlc.ts update did not finish the run that an agent started" up_run
up_said "git add .claude/rules/sdlc CLAUDE.md .claude/settings.json && git commit"
for up_rule in "$UP_RULES"/*.md; do
  cmp -s "$up_rule" "$UP_REPO/.claude/rules/sdlc/$(basename "$up_rule")" || fail "friday-sdlc.ts update left $(basename "$up_rule") old"
done
cmp -s "$ROOT/examples/rules/typescript-first.md" "$UP_REPO/.claude/rules/sdlc/typescript-first.md" || fail "friday-sdlc.ts update left an optional rule old"
[ ! -e "$UP_REPO/.claude/rules/sdlc/no-suppression.md" ] || fail "friday-sdlc.ts update added an optional rule that the repository does not use"
grep -qx '# Team rule' "$UP_REPO/.claude/rules/sdlc/team.md" || fail "friday-sdlc.ts update changed a rule of the repository"
[ "$(cat "$UP_REPO/sdlc.yml")" = "deploy:" ] || fail "friday-sdlc.ts update changed sdlc.yml"
[ "$(cat "$UP_REPO/.claude/settings.json")" = "$(up_settings "$UP_TAG")" ] || fail "friday-sdlc.ts update changed more than the version in .claude/settings.json"
[ "$(head -3 "$UP_REPO/CLAUDE.md")" = "$(printf '# App\n\n- Check: npm test')" ] || fail "friday-sdlc.ts update changed the team text in CLAUDE.md"
grep -F "version ${UP_TAG#v}." "$UP_REPO/CLAUDE.md" > /dev/null || fail "friday-sdlc.ts update did not write its block in CLAUDE.md"
[ -z "$(sed -n '/sdlc-plugin:start/{n;p;}' "$UP_REPO/CLAUDE.md")" ] || fail "The plugin block has no empty line above its heading, so Prettier rejects CLAUDE.md"
up_commit
expect 0 "A second friday-sdlc.ts update failed" up_run
up_said "already matches $UP_TAG"
[ -z "$(git -C "$UP_REPO" status --porcelain)" ] || fail "A second friday-sdlc.ts update changed a file"

sed "s/version ${UP_TAG#v}\\./version 0.1.0./" "$UP_REPO/CLAUDE.md" > "$TMP/guide"
printf '\n## After\n\nTeam text.\n' >> "$TMP/guide"
cp "$TMP/guide" "$UP_REPO/CLAUDE.md"
up_commit
expect 0 "friday-sdlc.ts update did not replace its block" up_run
[ "$(sed "s/version ${UP_TAG#v}\\./version 0.1.0./" "$UP_REPO/CLAUDE.md")" = "$(cat "$TMP/guide")" ] || fail "friday-sdlc.ts update changed text outside its block"

grep -v 'sdlc-plugin:end' "$TMP/guide" > "$UP_REPO/CLAUDE.md"
up_commit
expect 1 "friday-sdlc.ts update wrote in a CLAUDE.md with a broken block" up_run
[ -z "$(git -C "$UP_REPO" status --porcelain)" ] || fail "friday-sdlc.ts update changed a CLAUDE.md with a broken block"

git -C "$UP_REPO" mv CLAUDE.md AGENTS.md
printf '# App\r\n' > "$UP_REPO/AGENTS.md"
up_settings v999.0.0 > "$UP_REPO/.claude/settings.json"
up_commit
expect 1 "friday-sdlc.ts update lowered the version of a repository" up_run
up_said "this command is the older $UP_TAG"
up_settings main > "$UP_REPO/.claude/settings.json"
up_commit
expect 0 "friday-sdlc.ts update failed in a repository that follows a branch" up_run
up_said "follows main"
[ ! -e "$UP_REPO/CLAUDE.md" ] || fail "friday-sdlc.ts update created CLAUDE.md beside AGENTS.md"
[ "$(grep -c '' "$UP_REPO/AGENTS.md")" -eq "$(tr -cd '\r' < "$UP_REPO/AGENTS.md" | wc -c | tr -d ' ')" ] || fail "friday-sdlc.ts update mixed line endings in AGENTS.md"

expect 0 "The hook stopped an agent that runs friday-sdlc update" sh -c 'jq -n --arg c "$1" --arg d "$2" "{tool_input:{command:\$c}, cwd:\$d}" | bash "$3"' _ 'npx github:next-friday/friday-plugin update' "$UP_REPO" "$HOOKS/dispatch/bash.sh"
expect 2 "The hook let an agent run friday-sdlc update as a person" sh -c 'jq -n --arg c "$1" --arg d "$2" "{tool_input:{command:\$c}, cwd:\$d}" | bash "$3"' _ 'CLAUDECODE= npx github:next-friday/friday-plugin update' "$UP_REPO" "$HOOKS/dispatch/bash.sh"
unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0
