# agent-evals.yml

Path: `.github/workflows/agent-evals.yml`.
The workflow runs the suite when `CLAUDE.md`, `AGENTS.md`, `.claude/**`, or `.github/workflows/agent-evals.yml` changes, and every Monday at 02:00 UTC.
The `pull_request` trigger fires on every pull request, so the required check always reports.
The scope step decides whether the suite runs.
Each case is `evals/*.json`.
`evals/check.sh` scores the result.
On a pull request, the workflow reads the Check command for `--allowedTools`, the `evals/check.sh` copy, the cases in `evals/*.json`, and the last rate in `evals/results.jsonl` from the base branch.
A pull request from a fork gets no `ANTHROPIC_API_KEY`, so the workflow passes it without a run, and a maintainer runs the evals.
The job skips a Dependabot pull request, and GitHub counts a skipped required check as passed.
When the workflow lacks the required triggers or eval loop markers, the hook rewrites it with this file.

```yaml
name: Agent evals
on:
  pull_request:
  schedule:
    - cron: '0 2 * * 1'
permissions:
  contents: read
concurrency:
  group: agent-evals-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: true
jobs:
  evals:
    if: github.event.pull_request.user.login != 'dependabot[bot]'
    runs-on: ubuntu-latest
    timeout-minutes: 45
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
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
              case "$f" in AGENTS.md|CLAUDE.md|.claude/**|.github/workflows/agent-evals.yml) run=true ;; esac
            done <<EOF
          $changed
          EOF
          fi
          [ "$run" = true ] || echo "No agent configuration change. The eval check passes without a run."
          echo "run=$run" >> "$GITHUB_OUTPUT"
      - uses: actions/setup-node@8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce # v7.2.0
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
          FORK: ${{ github.event_name == 'pull_request' && github.event.pull_request.head.repo.full_name != github.repository }}
          EVAL_JOBS: 4
          EVAL_BUDGET_USD: 1
          EVAL_TOLERANCE: 1
        run: |
          set -euo pipefail
          if [ -z "${ANTHROPIC_API_KEY:-}" ]; then
            [ "$FORK" != true ] || { echo "A pull request from a fork gets no ANTHROPIC_API_KEY, so a maintainer runs the evals."; exit 0; }
            echo "Set the ANTHROPIC_API_KEY repository secret." >&2
            exit 1
          fi
          trusted=HEAD
          [ "${EVENT:-}" != pull_request ] || trusted=HEAD^1
          check_cmd=
          for guide in CLAUDE.md AGENTS.md; do
            line=$(git show "$trusted:$guide" 2> /dev/null | tr -d '\r' | awk '/^ ? ? ?(```|~~~)/ { f = !f; next } !f && sub(/^- Check:[ \t]*/, "") { print; exit }' || true)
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
          case "$check_cmd" in
            '') ;;
            *[,\)]*) echo "The Check command holds a comma or a parenthesis, so the agent run gets no Bash tool for it: $check_cmd" ;;
            *) tools="$tools,Bash($check_cmd)" ;;
          esac
          export SDLC_CHECK_CMD="$check_cmd"
          out=$(mktemp -d)
          trap 'for w in "$out"/wt-*; do [ -d "$w" ] && git worktree remove --force "$w"; done; rm -rf "$out"' EXIT
          if ! git show "$trusted:evals/check.sh" > "$out/check.sh" 2> /dev/null; then
            echo "evals/check.sh is not on the trusted branch yet. The suite starts after it merges."
            [ "${EVENT:-}" = pull_request ] || exit 1
            exit 0
          fi
          chmod +x "$out/check.sh"
          total=0
          cases=$(git ls-tree --name-only "$trusted" evals/ || true)
          while IFS= read -r eval <&3; do
            case "$eval" in evals/*/*) continue ;; evals/*.json) ;; *) continue ;; esac
            total=$((total + 1))
            git show "$trusted:$eval" > "$out/case-$total.json"
            git worktree add --detach "$out/wt-$total" HEAD
            (
              cd "$out/wt-$total"
              prompt=$(jq -er '.prompt' "$out/case-$total.json") || { echo "FAIL $eval: the case has no prompt"; exit 0; }
              claude -p "$prompt" \
                --allowedTools "$tools" \
                --max-budget-usd "$EVAL_BUDGET_USD" \
                --output-format json > "$out/$total.json" || true
              if "$out/check.sh" "$out/case-$total.json" "$out/$total.json"; then
                : > "$out/$total.pass"
                echo "PASS $eval"
              else
                echo "FAIL $eval"
              fi
            ) &
            if [ $((total % EVAL_JOBS)) -eq 0 ]; then wait; fi
          done 3<<EOF
          $cases
          EOF
          wait
          passed=$(find "$out" -maxdepth 1 -name '*.pass' | wc -l | tr -d ' ')
          echo "Eval pass rate: $passed/$total"
          [ "$passed" -gt 0 ] || { echo "No case passed. Check the API key, the Check command, and evals/check.sh." >&2; exit 1; }
          baseline=$(git show "$trusted:evals/results.jsonl" 2> /dev/null | grep -v '^[[:space:]]*$' | tail -n 1 || true)
          if [ -z "$baseline" ]; then
            echo "evals/results.jsonl on the trusted branch has no recorded rate. Record one with /sdlc:evals."
            exit 0
          fi
          printf '%s\n' "$baseline" \
            | jq -e --argjson p "$passed" --argjson t "$total" --argjson n "$EVAL_TOLERANCE" '($p + $n) / $t >= .passed / .total' > /dev/null \
            || { echo "The pass rate fell below the recorded rate." >&2; exit 1; }
```
