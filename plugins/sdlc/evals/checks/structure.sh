
for doc in "$ROOT"/skills/*/SKILL.md "$ROOT"/skills/*/references/*.md "$ROOT"/references/*.md; do
  [ -f "$doc" ] || continue
  for ref in $(grep -o '\${CLAUDE_PLUGIN_ROOT}/\(references\|docs\)/[a-z-]*\.md' "$doc" | sed 's|\${CLAUDE_PLUGIN_ROOT}/||' | sort -u); do
    [ -f "$ROOT/$ref" ] || fail "$doc names \${CLAUDE_PLUGIN_ROOT}/$ref, which is missing from the plugin root"
  done
  for ref in $(grep -o '\${CLAUDE_PLUGIN_ROOT}/examples/scripts/[a-z-]*\.sh' "$doc" | sed 's|\${CLAUDE_PLUGIN_ROOT}/||' | sort -u); do
    [ -f "$ROOT/$ref" ] || fail "$doc names \${CLAUDE_PLUGIN_ROOT}/$ref, which is missing from the plugin root"
  done
  for ref in $(grep -o '\${CLAUDE_PLUGIN_ROOT}/skills/[a-z-]*/\(references/[a-z-]*\.md\|scripts/[a-z-]*\.ts\)' "$doc" | sed 's|\${CLAUDE_PLUGIN_ROOT}/||' | sort -u); do
    [ -f "$ROOT/$ref" ] || fail "$doc names \${CLAUDE_PLUGIN_ROOT}/$ref, which is missing from the plugin root"
  done
  for ref in $(grep -o 'hooks/templates/[a-z-]*\.md' "$doc" | sort -u); do
    [ -f "$ROOT/$ref" ] || fail "$doc names $ref, which is missing from the plugin root"
  done
done
for skill in "$ROOT"/skills/*/SKILL.md; do
  dir=$(dirname "$skill")
  for doc in "$skill" "$dir"/references/*.md; do
    [ -f "$doc" ] || continue
    for ref in $(sed -e 's|\${CLAUDE_PLUGIN_ROOT}/references/[a-z-]*\.md||g' -e 's|\${CLAUDE_PLUGIN_ROOT}/skills/[a-z-]*/references/[a-z-]*\.md||g' -e 's|hooks/templates/[a-z-]*\.md||g' "$doc" | grep -o 'references/[a-z-]*\.md' | sort -u); do
      [ -f "$dir/$ref" ] || fail "$doc names $ref, which is missing from that skill folder"
    done
  done
  if grep -F '${CLAUDE_PLUGIN_ROOT}/references/pull-request-checks.md' "$skill" > /dev/null; then
    [ -f "$ROOT/references/ask.md" ] || fail "$skill runs pull-request-checks.md, which asks a person, but references/ask.md is missing"
  fi
  sk_name=$(basename "$dir")
  grep -Eq "^name:[[:space:]]*$sk_name[[:space:]]*$" "$skill" || fail "$skill frontmatter name does not match folder $sk_name"
  case "$sk_name" in
    intent|spec) ! grep -q '^disable-model-invocation:' "$skill" || fail "$skill sets disable-model-invocation, so Claude writes the file without the questions of the skill" ;;
    *) grep -Eq '^disable-model-invocation:[[:space:]]*true[[:space:]]*$' "$skill" || fail "$skill is missing disable-model-invocation: true" ;;
  esac
done
monitor=$(grep -rn 'mcp__ccd_pr__set_monitor' "$ROOT/references" "$ROOT/skills" "$ROOT/agents" "$ROOT/hooks" | grep -v 'Only when the person asked for Auto-fix in the chat' || true)
[ -z "$monitor" ] || fail "A line turns on Auto-fix without the person's request: $monitor"
for ag in "$ROOT"/agents/*.md; do
  [ -f "$ag" ] || continue
  ag_name=$(basename "$ag" .md)
  grep -Eq "^name:[[:space:]]*$ag_name[[:space:]]*$" "$ag" || fail "$ag frontmatter name does not match file $ag_name"
done
[ -x "$HOOKS/process/stop.sh" ] || fail "$HOOKS/process/stop.sh is missing or not executable."
jq -e '[.hooks.Stop[].hooks[].command | contains("hooks/scripts/process/stop.sh")] == [true]' "$ROOT/hooks/hooks.json" > /dev/null || fail "hooks.json does not register process/stop.sh as the one Stop hook."
[ -x "$HOOKS/process/leftovers.sh" ] || fail "$HOOKS/process/leftovers.sh is missing or not executable."
jq -e '[.hooks.SessionStart[].hooks[] | select(.command | contains("hooks/scripts/process/leftovers.sh")) | .async] == [true]' "$ROOT/hooks/hooks.json" > /dev/null || fail "hooks.json does not run process/leftovers.sh one time in the background at the session start."
[ -x "$HOOKS/process/watch.sh" ] || fail "$HOOKS/process/watch.sh is missing or not executable."
jq -e '[.hooks.PostToolUse[] | select(.matcher == "Bash|mcp__.*__create_pull_request") | .hooks[].command | contains("hooks/scripts/process/watch.sh")] == [true]' "$ROOT/hooks/hooks.json" > /dev/null || fail "hooks.json does not register process/watch.sh as the one PostToolUse hook on Bash and create_pull_request."
jq -e '[.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[].command | select(contains("hooks/scripts/process/spend.mjs"))] | length == 1' "$ROOT/hooks/hooks.json" > /dev/null || fail "hooks.json does not register process/spend.mjs as a PreToolUse Bash hook."
for pr in gate.sh:bash suppression.pl:perl; do
  pr_cmd=$(jq -r '.hooks.PreToolUse[].hooks[].command' "$ROOT/hooks/hooks.json" | grep -c "\(^\|; \)${pr#*:} \"\${CLAUDE_PLUGIN_ROOT}/hooks/scripts/process/${pr%%:*}\"$" || true)
  [ "$pr_cmd" -eq 1 ] || fail "hooks.json runs process/${pr%%:*} with ${pr#*:} $pr_cmd times. It needs one PreToolUse entry."
done
for pr in gate.sh verify.sh; do
  [ -f "$HOOKS/process/$pr" ] && bash -n "$HOOKS/process/$pr" || fail "$HOOKS/process/$pr is missing or fails bash -n."
done
for pr in suppression.pl template-gaps.pl; do
  [ -f "$HOOKS/process/$pr" ] && perl -c "$HOOKS/process/$pr" > /dev/null 2>&1 || fail "$HOOKS/process/$pr is missing or fails perl -c."
done
grep -F 'process/template-gaps.pl' "$HOOKS/process/gate.sh" > /dev/null || fail "process/gate.sh no longer runs process/template-gaps.pl."
grep -F 'process/verify.sh' "$HOOKS/process/gate.sh" > /dev/null || fail "process/gate.sh no longer names process/verify.sh."
jq -e '.modules == ["./band/register.tsx"]' "$ROOT/hooks/hooks.json" > /dev/null || fail "hooks.json does not register band/register.tsx as the one module."
[ -x "$HOOKS/dispatch/session-start.sh" ] || fail "$HOOKS/dispatch/session-start.sh is missing or not executable."
ssn=$(jq -r '.. | .command? // empty' "$ROOT/hooks/hooks.json" | grep -c 'hooks/scripts/dispatch/session-start.sh"' || true)
[ "$ssn" -eq 1 ] || fail "hooks.json registers dispatch/session-start.sh $ssn times. SessionStart needs one Claude Code entry."
jq -e '[.hooks.SessionStart[] | select(.hooks[].command | contains("hooks/scripts/dispatch/session-start.sh")) | .matcher | split("|") | sort] == [["clear", "compact", "resume", "startup"]]' "$ROOT/hooks/hooks.json" > /dev/null || fail "hooks.json does not run dispatch/session-start.sh on startup, resume, clear, and compact, so the session note is lost."
mn=$(jq -r '.. | .command? // empty' "$ROOT/hooks/hooks.json" | grep -c 'hooks/scripts/dispatch/mcp.sh"' || true)
[ "$mn" -eq 1 ] || fail "hooks.json registers dispatch/mcp.sh $mn times. The MCP production gate needs one Claude Code entry."
jq -e '.hooks.PreToolUse[] | select(.matcher == "mcp__.*")' "$ROOT/hooks/hooks.json" > /dev/null || fail "hooks.json does not match mcp__ tools for the MCP production gate."
jq -e '[.hooks.PreToolUse[].hooks[] | .onFailure == "block"] | all' "$ROOT/hooks/hooks.json" > /dev/null || fail "A PreToolUse hook in hooks.json does not set onFailure to block, so a failed hook lets the tool call through."
jq -e '.requiredMinimumVersion == "2.1.328" and .allowManagedHooksOnly == false and .useAutoModeDuringPlan == false' "$ROOT/examples/settings/managed-settings.json" > /dev/null || fail "examples/settings/managed-settings.json lost the version floor, allowManagedHooksOnly, or useAutoModeDuringPlan."
jq -e 'has("sandbox") | not' "$ROOT/examples/settings/repo-settings.json" > /dev/null || fail "examples/settings/repo-settings.json turns the sandbox on, and the plugin leaves it optional."
[ -x "$HOOKS/dispatch/mcp.sh" ] || fail "$HOOKS/dispatch/mcp.sh is missing or not executable."
for kind in write bash; do
  disp="$HOOKS/dispatch/$kind.sh"
  [ -x "$disp" ] || fail "$disp is missing or not executable."
  dn=$(jq -r '.. | .command? // empty' "$ROOT/hooks/hooks.json" | grep -c "hooks/scripts/dispatch/$kind.sh\"" || true)
  [ "$dn" -eq 1 ] || fail "hooks.json registers dispatch/$kind.sh $dn times. Each dispatcher needs one Claude Code entry."
  for script in "$HOOKS/$kind"/*.sh; do
    [ -f "$script" ] || continue
    name=$(basename "$script")
    [ -x "$script" ] || fail "$script is not executable."
    n=$(grep -c "$kind/$name" "$disp" || true)
    [ "$n" -ge 1 ] || fail "dispatch/$kind.sh does not dispatch $kind/$name."
  done
done

manifest="$ROOT/.claude-plugin/plugin.json"
[ -f "$manifest" ] || fail "$manifest is missing."
jq -e '.name == "sdlc"' "$manifest" > /dev/null || fail "$manifest does not name the plugin sdlc."
jq -e '.name == "friday-plugins" and (.plugins[] | select(.name == "sdlc") | .source == "./plugins/sdlc")' "$ROOT/../../.claude-plugin/marketplace.json" > /dev/null || fail ".claude-plugin/marketplace.json does not list the sdlc plugin."

sh "$(CDPATH= cd "$ROOT/../.." && pwd)/.claude/hooks/require-docs.sh" --check
for ordered in "$ROOT/references/ask.md" "$ROOT/skills/install/references/rules/sdlc-agent.md"; do
  grep -Fq 'orders a named setting change in the chat' "$ordered" || fail "$(basename "$ordered") does not say that the agent makes a setting change that the person ordered."
done
for rule in "$ROOT"/skills/install/references/rules/*.md "$ROOT"/examples/rules/*.md; do
  rn=$(basename "$rule")
  grep -q "^# " "$rule" || fail "$rn has no level-one heading."
  grep -v '\${{' "$rule" | grep -q ';' && fail "$rn has a semicolon. Write one fact per sentence."
  for other in "$ROOT"/skills/install/references/rules/*.md "$ROOT"/examples/rules/*.md; do
    on=$(basename "$other")
    [ "$on" = "$rn" ] && continue
    grep -qF "\`$on\`" "$rule" && fail "$rn names $on. A rule names no other rule file, because a repository can hold any subset."
  done
done
true
