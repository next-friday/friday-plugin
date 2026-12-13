# agent-evals.yml

Path: `.github/workflows/agent-evals.yml`.
The workflow runs the suite when `CLAUDE.md`, `AGENTS.md`, or `.claude/**` changes, and every Monday at 02:00 UTC.
The `pull_request` trigger fires on every pull request, so the required check always reports.
The scope step decides whether the suite runs.
Each case is `evals/*.json`.
`evals/check.sh` scores the result.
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
          run=true
          if [ "$EVENT" = pull_request ]; then
            run=false
            changed=$(git diff --name-only HEAD^1 HEAD)
            while IFS= read -r f; do
              case "$f" in AGENTS.md|CLAUDE.md|.claude/**) run=true ;; esac
            done <<EOF
          $changed
          EOF
          fi
          [ "$run" = true ] || echo "No agent configuration change. The eval check passes without a run."
          echo "run=$run" >> "$GITHUB_OUTPUT"
      - name: Install Claude Code
        if: steps.scope.outputs.run == 'true'
        run: |
          curl -fsSL https://claude.ai/install.sh | bash -s "${CLAUDE_CODE_VERSION:-stable}"
          echo "$HOME/.local/bin" >> "$GITHUB_PATH"
      - name: Run eval suite
        if: steps.scope.outputs.run == 'true'
        env:
          ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}
          EVAL_JOBS: 4
          EVAL_BUDGET_USD: 1
          EVAL_TOLERANCE: 1
        run: |
          [ -n "${ANTHROPIC_API_KEY:-}" ] || { echo "Set the ANTHROPIC_API_KEY repository secret." >&2; exit 1; }
          guide=CLAUDE.md
          [ -f "$guide" ] || guide=AGENTS.md
          check_cmd=$(sed -n 's/^- Check:[[:space:]]*//p' "$guide" | head -n 1 | tr -d '`' | sed 's/[[:space:]]*(.*$//')
          tools="Read,Edit,Write"
          [ -z "$check_cmd" ] || tools="$tools,Bash($check_cmd)"
          out=$(mktemp -d)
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
              if "$GITHUB_WORKSPACE/evals/check.sh" "$GITHUB_WORKSPACE/$eval" "$out/$total.json"; then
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
