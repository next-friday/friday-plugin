SKW="$TMP/skill-write"
mkdir -p "$SKW/.claude/skills/demo-skill" "$SKW/.claude/skills/sign-commits"
git -C "$SKW" init -q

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
expect 0 "A skill with nested metadata was blocked" send "$HOOKS/write/check-skill.sh" "$SKW/.claude/skills/demo-skill/SKILL.md" "$SKILL_BODY"
[ ! -s "$TMP/out" ] || fail "The skill hook changed a valid skill"
expect 0 "A skill with CRLF line ends was blocked" send "$HOOKS/write/check-skill.sh" "$SKW/.claude/skills/demo-skill/SKILL.md" "$(printf '%s' "$SKILL_BODY" | sed 's/$/\r/')"
expect 2 "A skill without a description was not blocked" send "$HOOKS/write/check-skill.sh" "$SKW/.claude/skills/sign-commits/SKILL.md" "$(printf -- '---\nname: sign-commits\n---\nAlways sign the commit.\n')"
expect 2 "A description line in the body passed as the description of the skill" send "$HOOKS/write/check-skill.sh" "$SKW/.claude/skills/sign-commits/SKILL.md" "$(printf -- '---\nname: sign-commits\n---\nAlways sign the commit.\n\ndescription: Use when the agent commits.\n')"
expect 2 "A description without a trigger was not blocked" send "$HOOKS/write/check-skill.sh" "$SKW/.claude/skills/sign-commits/SKILL.md" "$(printf -- '---\nname: sign-commits\ndescription: Signs commits.\n---\nAlways sign the commit.\n')"
expect 2 "A skill without a body was not blocked" send "$HOOKS/write/check-skill.sh" "$SKW/.claude/skills/sign-commits/SKILL.md" "$(printf -- '---\nname: sign-commits\ndescription: Signs commits. Use when the agent commits.\n---\n# Sign commits\n')"

for ae_src in "$ROOT/hooks/templates/agent-evals.md" "$ROOT/skills/evals/SKILL.md"; do
  ae_yml=$(sed -n '/^```yaml$/,/^```$/p' "$ae_src" | sed '1d;$d')
  printf '%s\n' "$ae_yml" | grep -Eq '^[[:space:]]+paths:' && fail "$ae_src filters pull requests by path, so a required eval check stays pending"
  printf '%s\n' "$ae_yml" | grep -Fq "if: steps.scope.outputs.run == 'true'" || fail "$ae_src runs the suite on every pull request instead of only on agent configuration changes"
done
