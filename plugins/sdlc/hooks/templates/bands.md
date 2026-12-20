# bands.yaml

Path: `bands.yaml` at the repo root.
The file names one metric, a baseline, a window, a sigma value, a rule set, and three tiers.
`1sigma` logs.
`2sigma` diagnoses with read-only tools on product code and writes scoped to `intent/*`.
`3sigma` proposes a pull request or a runbook.
The baseline is a stable rolling window, so one bad day does not move it.
The window is the span the metric uses, written as a number followed by `d`, `w`, or `h`.
The sigma value is the threshold, written as `1`, `2`, or `3`.
The rule set is `western_electric` or a similar rule set.
The Western Electric rules flag a run of points as well as one far point.
The service owner writes this file.
The hook blocks the write when the file names no metric, or lacks a key or a tier action.
The hook blocks a window, sigma, or rules value outside those forms.
The service owner lists each approved runbook under the optional `approved_runbooks`, so an agent runs only those runbooks.
A production MCP tool whose name holds `rollback` or `runbook` counts as a runbook, so the service owner lists its full tool name, such as `mcp__deploy-prod__rollback`.

```yaml
metric: ci_test_failure_rate
baseline: rolling_30d
window: 30d
sigma: 2
rules: western_electric
approved_runbooks: [rollback-deploy]
tiers:
  1sigma: { action: log }
  2sigma: { action: diagnose, tools: "Read,Grep,Bash(gh run view *),Write(intent/*),Edit(intent/*)" }
  3sigma: { action: propose, routes: [pull_request, runbook:rollback-deploy] }
```
