#!/bin/sh
set -e
unset CLAUDECODE CLAUDE_CODE_REMOTE
cd "$(CDPATH= cd "$(dirname "$0")/.." && pwd)"
ROOT=$(pwd)
EVALS="$ROOT/evals"
HOOKS="$ROOT/hooks/scripts"

. "$EVALS/checks/lib.sh"

for skill_dir in "$ROOT"/skills/*/; do
  [ -f "${skill_dir}SKILL.md" ] || continue
  skill=$(basename "$skill_dir")
  matched=0
  for case_dir in "$EVALS/$skill"-*/; do
    [ -f "${case_dir}prompt.md" ] && matched=1
  done
  [ "$matched" -eq 1 ] || fail "The skill $skill has no eval case folder named $skill-*"
done

count=0
for case_dir in "$EVALS"/*/; do
  case_name=$(basename "$case_dir")
  case "$case_name" in checks|results) continue ;; esac
  [ -f "${case_dir}prompt.md" ] || fail "The eval case $case_name has no prompt.md"
  owner=0
  for skill_dir in "$ROOT"/skills/*/; do
    [ -f "${skill_dir}SKILL.md" ] || continue
    case "$case_name" in "$(basename "$skill_dir")"-*) owner=1; owner_skill=$(basename "$skill_dir") ;; esac
  done
  [ "$owner" -eq 1 ] || fail "The eval case $case_name does not start with a skill name"
  sed -n 's/^tags: \[\(.*\)\]$/\1/p' "${case_dir}prompt.md" | tr ', ' '\n\n' | grep -qx -- "$owner_skill" || fail "The eval case $case_name has no tags: [$owner_skill] line, so agent-evals.yml cannot select it"
  graders=0
  for grader in "${case_dir}"graders/*.md; do
    [ -f "$grader" ] && graders=$((graders + 1))
  done
  [ "$graders" -ge 2 ] || fail "The eval case $case_name has $graders grader files, and it needs two"
  count=$((count + 1))
done
[ "$count" -ge 1 ] || fail "No eval case found"

letters=$(cd "$ROOT/../.." && git ls-files -z -co --exclude-standard | xargs -0 perl -CSD -ne 'print "$ARGV:$. " if -T $ARGV && /[^\x00-\x7F\x{3C3}]/ && /(?=[^\x00-\x7F\x{3C3}])\p{L}/; close ARGV if eof')
[ -z "$letters" ] || fail "A letter outside ASCII is at: $letters"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

. "$EVALS/checks/band.sh"
(. "$EVALS/checks/spend-gate.sh")

parts=""
part() {
  mkdir "$TMP/$1"
  (TMP="$TMP/$1"; eval "$2") > "$TMP/$1.log" 2>&1 &
  parts="$parts $!:$1"
}

for name in artifacts repairs secrets-and-protected plan-and-tests frozen-tests commit-hook commit-message push-hook production-hook no-jq structure examples update-command eval-template live-evals process-gates leftovers hardening dispatch-table; do
  part "$name" ". \"\$EVALS/checks/$name.sh\""
done
part generated '. "$EVALS/checks/generated.sh"; check_generated_references'

failed=""
for p in $parts; do
  wait "${p%%:*}" || failed="$failed ${p#*:}"
done
for name in $failed; do
  echo "The $name checks failed:" >&2
  cat "$TMP/$name.log" >&2
done
[ -z "$failed" ] || exit 1

echo "$count eval cases, each with two graders and each skill covered. Hook gates blocked an empty intent, an intent and a spec that are not on the default branch, and an empty spec. They blocked a plan with empty Risks, and a plan with an empty Proof. They blocked a branch whose name is not the slug. The plan-first and plan-sync gates blocked code before plan.md was committed, and code on a branch with no change folder. The plan-sync gate passed screenshot, video, and text evidence under the change folder, and blocked a script there. The secrets, plan-first, plan-sync, and bands gates blocked bad actions. The protected-path gate asked before a change to a listed path, and blocked a change to the list. The test-edit gate asked before a change to a frozen test and passed a whole new test in that file, and the commit gate blocked its deletion. The commit gate asked before a new Check command, a new approved runbook, and the removal of a production target. The push-and-merge and production gates asked the person, the Check, template, and suppression push gates blocked. The commit-header gate blocked headers without a type or scope, and a header with a capital letter, a full stop, or a ! after the scope. The spend gate asked before a paid command, also inside a script, and blocked a check that already passed on the same code. The ticket gate asked when CHANGE_TICKET is not a ticket id, and it held each line's own pattern. The plan gate blocked an Order of work with no numbered step. It asked a person before a small bug fix plan with no spec, and it blocked one that lists a migration or a money path. The production gate asked before the prod command and workflow that sdlc.yml declares, and it passed a prod word with no declared target. The MCP production gate asked before a prod release tool with no approval or a stale approval. It asked on a nested tool_name and an escaped production word. It asked before a prod rollback that committed bands.yaml does not approve. It passed status, approved rollback, and staging calls. The hooks expanded a git alias from the repository config before they checked the command. Without jq, the write hooks and the commit hook blocked a write and a bad commit in a guarded repository. They passed a write in an unguarded repository. They blocked the bypasses that the verifiers found, and they passed good actions. The REVIEW.md, verifier, CLAUDE.md, AGENTS.md, and agent-evals repairs rebuilt bad files. Shared references live in references/ with no duplicate copies, and every reference a skill names exists. Every hook has a Claude Code entry. The band tests passed. Examples and markdownlint passed. Docs match the commands."
