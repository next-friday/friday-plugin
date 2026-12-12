# agent-evals.yml

Path: `.github/workflows/agent-evals.yml`.
The workflow runs the suite when `CLAUDE.md`, `AGENTS.md`, or `.claude/**` changes, and at 02:00 UTC.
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
    - cron: '0 2 * * *'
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
        run: |
          passed=0
          total=0
          res=$(mktemp)
          wt=""
          trap 'rm -f "$res"; [ -n "$wt" ] && git worktree remove --force "$wt" 2>/dev/null || true' EXIT
          for eval in evals/*.json; do
            [ -f "$eval" ] || continue
            total=$((total + 1))
            wt=$(mktemp -d)
            git worktree add --detach "$wt" HEAD
            (
              cd "$wt"
              claude -p "$(jq -r '.prompt' "$GITHUB_WORKSPACE/$eval")" \
                --allowedTools "Read,Edit,Bash(make test)" \
                --output-format json > "$res"
            ) || true
            if (cd "$wt" && "$GITHUB_WORKSPACE/evals/check.sh" "$GITHUB_WORKSPACE/$eval" "$res"); then
              passed=$((passed + 1))
            fi
            git worktree remove --force "$wt"
            wt=""
          done
          echo "Eval pass rate: $passed/$total"
          [ "$passed" -eq "$total" ]
```
