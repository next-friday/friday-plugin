#!/bin/sh
root=$(CDPATH= cd "$(dirname "$0")/../.." && pwd -P)
input=$(cat)
[ -n "$input" ] || exit 0
if ! command -v jq > /dev/null 2>&1; then
  echo "Install jq so require-evals.sh can check this edit." >&2
  exit 2
fi
path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // .tool_input.notebook_path // .tool_input.target_notebook // .file_path // empty' 2>/dev/null) || {
  echo "require-evals.sh received input that is not valid JSON." >&2
  exit 2
}
[ -n "$path" ] || exit 0

norm_path() {
  printf '%s' "$1" | tr '\\' '/' | awk '
    BEGIN { FS = "/" }
    {
      abs = (substr($0, 1, 1) == "/")
      n = 0
      for (i = 1; i <= NF; i++) {
        if ($i == "" || $i == ".") continue
        if ($i == "..") {
          if (n > 0 && seg[n] != "..") n--
          else if (!abs) seg[++n] = ".."
          continue
        }
        seg[++n] = $i
      }
      out = abs ? "/" : ""
      for (i = 1; i <= n; i++) out = out (i > 1 ? "/" : "") seg[i]
      if (out == "") out = abs ? "/" : "."
      print out
    }
  '
}

base_cwd=$(printf '%s' "$input" | jq -r '.cwd // .tool_input.cwd // empty' 2>/dev/null)
case "$path" in
  /*) full=$(norm_path "$path") ;;
  *) full=$(norm_path "${base_cwd:-$root}/$path") ;;
esac

case "$full" in
  "$root"/*) rel=${full#"$root"/} ;;
  *) exit 0 ;;
esac
case "/$rel/" in
  */../*|*/./*) exit 0 ;;
esac

case "$rel" in
  plugins/sdlc/evals/*) exit 0 ;;
  plugins/sdlc/skills/*|plugins/sdlc/agents/*|plugins/sdlc/references/*|plugins/sdlc/hooks/*|bin/*) ;;
  *) exit 0 ;;
esac

cmds=$(mktemp)
stale=$(mktemp)
trap 'rm -f "$cmds" "$stale"' EXIT

add() {
  [ -n "$1" ] || return 0
  grep -F -x "$1" "$cmds" > /dev/null 2>&1 || printf '%s\n' "$1" >> "$cmds"
}

add_all() {
  for dir in "$root"/plugins/sdlc/skills/*/; do
    [ -d "$dir" ] || continue
    add "$(basename "$dir")"
  done
}

case "$rel" in
  plugins/sdlc/skills/*)
    rest=${rel#plugins/sdlc/skills/}
    add "${rest%%/*}"
    ;;
  plugins/sdlc/references/*|plugins/sdlc/agents/*|bin/*)
    add_all
    ;;
  plugins/sdlc/hooks/*)
    base=$(basename "$rel")
    name=${base%.*}
    case "$name" in
      check-intent|rebuild-intent) add intent ;;
      check-spec|rebuild-spec) add spec ;;
      check-plan|rebuild-plan) add plan ;;
      check-project-guide|rebuild-project-guide) add project-guide ;;
      check-skill|rebuild-skill) add policy ;;
      check-verifier|rebuild-verifier) add steer ;;
      check-review|rebuild-review) add review ;;
      check-agent-evals) add evals ;;
      check-bands|check-runbook) add triage ;;
      check-incident|rebuild-incident) add authorize ;;
      block-production) add release ;;
      check-test-edit|check-plan-sync|check-secrets|check-protected|block-main-push|plan-context|shell-command|protected|secrets|commit-message) add build ;;
      check-plan-first) add plan ;;
      *) add_all ;;
    esac
    ;;
esac

while IFS= read -r cmd; do
  [ -n "$cmd" ] || continue
  found=0
  for dir in "$root"/plugins/sdlc/evals/"$cmd"-*/; do
    [ -s "${dir}prompt.md" ] || continue
    graders=0
    for grader in "${dir}"graders/*.md; do
      [ -s "$grader" ] && graders=$((graders + 1))
    done
    [ "$graders" -ge 2 ] && found=1
  done
  if [ "$found" -eq 0 ]; then
    printf '%s\n' "an eval case plugins/sdlc/evals/$cmd-*/ with a prompt.md and at least two graders/*.md" >> "$stale"
  fi
done < "$cmds"

if [ -s "$stale" ]; then
  msg=
  while IFS= read -r line; do
    msg="${msg}${msg:+, }${line}"
  done < "$stale"
  echo "Add or update an eval before this edit: $msg. The expected behavior must match this edit. Then run sh plugins/sdlc/evals/check.sh." >&2
  exit 2
fi
exit 0
