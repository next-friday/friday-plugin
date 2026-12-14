#!/bin/sh
set -e
unset CLAUDECODE
cd "$(CDPATH= cd "$(dirname "$0")/.." && pwd)"
ROOT=$(pwd)
EVALS="$ROOT/evals"
HOOKS="$ROOT/hooks/scripts"

. "$EVALS/checks/lib.sh"

count=0
for case_dir in "$EVALS"/*/; do
  [ -f "$case_dir/prompt.md" ] || continue
  ls "$case_dir"graders/*.md > /dev/null 2>&1 || fail "$case_dir has no grader"
  count=$((count + 1))
done
[ "$count" -eq 15 ] || fail "Expected 15 eval cases, found $count"

letters=$(cd "$ROOT/../.." && git ls-files -z -co --exclude-standard | xargs -0 perl -CSD -ne 'print "$ARGV:$. " if -T $ARGV && /[^\x00-\x7F\x{3C3}]/ && /(?=[^\x00-\x7F\x{3C3}])\p{L}/; close ARGV if eof')
[ -z "$letters" ] || fail "Write the repository in English. A letter outside ASCII is at: $letters"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

. "$EVALS/checks/artifacts.sh"
. "$EVALS/checks/repairs.sh"
. "$EVALS/checks/secrets-and-protected.sh"
. "$EVALS/checks/plan-and-tests.sh"
. "$EVALS/checks/commit-hook.sh"
. "$EVALS/checks/commit-message.sh"
. "$EVALS/checks/push-hook.sh"
. "$EVALS/checks/production-hook.sh"
. "$EVALS/checks/no-jq.sh"
. "$EVALS/checks/generated.sh"
check_generated_references
. "$EVALS/checks/structure.sh"
. "$EVALS/checks/examples.sh"
. "$EVALS/checks/eval-template.sh"
. "$EVALS/checks/process-gates.sh"
. "$EVALS/checks/hardening.sh"
(export SDLC_HOOK_ENGINE=ts; . "$EVALS/checks/hardening.sh")

echo "15 eval cases, each with a grader. Hook gates blocked an empty intent, a draft intent, a draft spec, and an empty spec. They blocked a plan with empty Risks, and a plan without a checkable Proof. They blocked a branch whose name is not the slug. The plan-first and plan-sync gates blocked an acceptance line the agent wrote, and code on a branch with no change folder. The plan-sync gate passed screenshot, video, and text evidence under the change folder, and blocked a script there. The secrets, protected-path, plan-first, test-edit, plan-sync, push-and-merge, production, and bands gates blocked bad actions. The commit-header gate blocked headers without a type or scope, and a header with a capital letter, a full stop, or a ! after the scope. The ticket gate blocked a CHANGE_TICKET that is not a ticket id, and it held each line's own pattern. The plan gate blocked an Order of work with no numbered step. The production gate blocked the prod command and workflow that sdlc.yml declares, even with no prod word. The MCP production gate blocked a prod release tool with no approval or a stale approval. It blocked a nested tool_name and an escaped production word. It blocked a prod rollback that committed bands.yaml does not approve. It passed status, approved rollback, and staging calls. The hooks expanded a git alias from the repository config before they checked the command. Without jq, the write hooks and the commit hook blocked a write and a bad commit in a guarded repository. They passed a write in an unguarded repository. They blocked the bypasses that the verifiers found, and they passed good actions. The REVIEW.md, verifier, CLAUDE.md, AGENTS.md, and agent-evals repairs rebuilt bad files. Shared references live in references/ with no duplicate copies, and every reference a skill names exists. Every hook has a Claude Code entry. Examples and markdownlint passed. Docs match the commands."
