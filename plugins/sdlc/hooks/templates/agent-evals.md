# agent-evals.yml

Path: `.github/workflows/agent-evals.yml`.
The workflow runs the suite when `CLAUDE.md`, `AGENTS.md`, `.claude/**`, `evals/`, or `.github/workflows/agent-evals.yml` changes, and every Monday at 02:00 UTC.
The `pull_request` trigger fires on every pull request, so the required check always reports.
The scope step decides whether the suite runs.
Each case is `evals/*.json`.
`evals/check.sh` scores the result.
On a pull request, the workflow reads the Check command for `--allowedTools` from the base branch and runs the `evals/check.sh` copy from the base branch.
When the workflow lacks the required triggers or eval loop markers, the hook rewrites it with this file.

```yaml
name: Agent evals
on:
  pull_request:
  schedule:
    - cron: '0 2 * * 1'
permissions:
  contents: read
jobs:
  evals:
    runs-on: ubuntu-latest
    timeout-minutes: 45
    steps:
      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4
        with:
          persist-credentials: false
          fetch-depth: 2
      - name: Check for agent configuration changes
        id: scope
        env:
          EVENT: ${{ github.event_name }}
        run: |
          set -euo pipefail
          run=true
          if [ "$EVENT" = pull_request ]; then
            run=false
            changed=$(git diff --name-only HEAD^1 HEAD)
            while IFS= read -r f; do
              case "$f" in AGENTS.md|CLAUDE.md|.claude/**|evals/*|.github/workflows/agent-evals.yml) run=true ;; esac
            done <<EOF
          $changed
          EOF
          fi
          [ "$run" = true ] || echo "No agent configuration change. The eval check passes without a run."
          echo "run=$run" >> "$GITHUB_OUTPUT"
      - uses: actions/setup-node@49933ea5288caeca8642d1e84afbd3f7d6820020 # v4
        if: steps.scope.outputs.run == 'true'
        with:
          node-version: '22'
      - name: Install Claude Code
        if: steps.scope.outputs.run == 'true'
        run: npm install -g @anthropic-ai/claude-code@2.1.346
      - name: Run eval suite
        if: steps.scope.outputs.run == 'true'
        env:
          ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}
          EVENT: ${{ github.event_name }}
          EVAL_JOBS: 4
          EVAL_BUDGET_USD: 1
          EVAL_TOLERANCE: 1
        run: |
          set -euo pipefail
          [ -n "${ANTHROPIC_API_KEY:-}" ] || { echo "Set the ANTHROPIC_API_KEY repository secret." >&2; exit 1; }
          trusted=HEAD
          [ "${EVENT:-}" != pull_request ] || trusted=HEAD^1
          check_cmd=
          for guide in CLAUDE.md AGENTS.md; do
            line=$(git show "$trusted:$guide" 2> /dev/null | tr -d '\r' | sed -n 's/^- Check:[[:space:]]*//p' | head -n 1 || true)
            case "$line" in
              '' | '<'*) continue ;;
              *'`'*'`'*)
                line=${line#*'`'}
                line=${line%%'`'*}
                ;;
              *) line=$(printf '%s' "$line" | sed 's/[[:space:]]*(.*$//') ;;
            esac
            case "$line" in '' | '<'*) continue ;; esac
            check_cmd=$line
            break
          done
          tools="Read,Edit,Write"
          [ -z "$check_cmd" ] || tools="$tools,Bash($check_cmd)"
          out=$(mktemp -d)
          if ! git show "$trusted:evals/check.sh" > "$out/check.sh" 2> /dev/null; then
            echo "evals/check.sh is not on the trusted branch yet. The suite starts after it merges."
            exit 0
          fi
          chmod +x "$out/check.sh"
          total=0
          for eval in evals/*.json; do
            [ -f "$eval" ] || continue
            total=$((total + 1))
            git worktree add --detach "$out/wt-$total" HEAD
            (
              cd "$out/wt-$total"
              claude -p "$(jq -r '.prompt' "$GITHUB_WORKSPACE/$eval")" \
                --allowedTools "$tools" \
                --max-budget-usd "$EVAL_BUDGET_USD" \
                --output-format json > "$out/$total.json" || true
              if "$out/check.sh" "$GITHUB_WORKSPACE/$eval" "$out/$total.json"; then
                : > "$out/$total.pass"
                echo "PASS $eval"
              else
                echo "FAIL $eval"
              fi
            ) &
            if [ $((total % EVAL_JOBS)) -eq 0 ]; then wait; fi
          done
          wait
          passed=$(find "$out" -maxdepth 1 -name '*.pass' | wc -l | tr -d ' ')
          echo "Eval pass rate: $passed/$total"
          [ "$passed" -gt 0 ] || { echo "No case passed. Check the API key, the Check command, and evals/check.sh." >&2; exit 1; }
          if [ ! -s evals/results.jsonl ]; then
            echo "evals/results.jsonl has no recorded rate. Record one with /sdlc:evals."
            exit 0
          fi
          tail -n 1 evals/results.jsonl \
            | jq -e --argjson p "$passed" --argjson t "$total" --argjson n "$EVAL_TOLERANCE" '($p + $n) / $t >= .passed / .total' > /dev/null \
            || { echo "The pass rate fell below the recorded rate." >&2; exit 1; }
```
