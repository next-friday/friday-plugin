#!/bin/sh
unset RW_DISPATCH RW_INPUT_FILE RW_FORMAT_ONLY
dw_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
if [ "${SDLC_HOOK_ENGINE:-}" = ts ]; then
  if command -v node > /dev/null 2>&1; then
    node "$dw_dir/dispatch/run.ts" write
    dw_rc=$?
    [ "$dw_rc" -eq 0 ] && exit 0
    [ "$dw_rc" -eq 2 ] && exit 2
    echo "SDLC_HOOK_ENGINE=ts failed (exit $dw_rc). Ensure node >= 22.18 is on PATH." >&2
    exit 2
  fi
  echo "SDLC_HOOK_ENGINE=ts requires node (>= 22.18) on PATH." >&2
  exit 2
fi
. "$dw_dir/lib/read-write.sh"

dw_in=$(mktemp)
trap 'rm -f "$dw_in"' EXIT
cat > "$dw_in"

if [ ! -s "$dw_in" ]; then
  read_write_block "The hook received no input from the editor." "Write the file again. When the same block repeats, show this message to the plugin maintainer."
fi

if ! command -v jq > /dev/null 2>&1; then
  if [ "${SDLC_HOOK_SCOPE:-repo}" = repo ]; then
    dw_file=$(perl -MJSON::PP -0777 -ne 'my $d = eval { decode_json($_) } or exit; my $t = $d->{tool_input} // {}; print $t->{file_path} // $t->{notebook_path} // ""' "$dw_in" 2> /dev/null | tr '\\' '/')
    dw_probe=$(dirname "${dw_file:-.}")
    while [ -n "$dw_probe" ] && [ ! -d "$dw_probe" ]; do dw_probe=$(dirname "$dw_probe"); done
    dw_top=$(git -C "${dw_probe:-.}" rev-parse --show-toplevel 2> /dev/null) || dw_top=
    if [ -z "$dw_top" ] || { [ ! -f "$dw_top/sdlc.yml" ] && [ ! -d "$dw_top/intent" ] && [ ! -d "$dw_top/incidents" ] && [ ! -f "$dw_top/.claude/protected-paths" ]; }; then
      for dw_chk in check-secrets.sh check-protected.sh; do
        sh "$dw_dir/write/$dw_chk" < "$dw_in" || exit $?
      done
      exit 0
    fi
  fi
  for dw_chk in check-secrets.sh check-protected.sh check-plan-first.sh check-test-edit.sh check-intent.sh check-spec.sh check-plan.sh check-project-guide.sh check-skill.sh check-verifier.sh check-review.sh check-agent-evals.sh check-bands.sh check-incident.sh; do
    sh "$dw_dir/write/$dw_chk" < "$dw_in" || exit $?
  done
  exit 0
fi

rw_meta=$(jq -r '
  [
    (if .tool_input.file_path != null then "file_path" elif .tool_input.notebook_path != null then "notebook_path" else "target_notebook" end),
    (if .tool_input.content != null then "content" elif .tool_input.new_source != null then "new_source" else "" end),
    (if (.tool_input.edits | type) == "array" then "yes" else "no" end),
    (.cwd // .tool_input.cwd // ""),
    (.tool_input.file_path // .tool_input.notebook_path // .tool_input.target_notebook // "")
  ] | join("\u001f")
' "$dw_in" 2> /dev/null) || {
  read_write_block "The hook received input that is not JSON." "Write the file again. When the same block repeats, show this message to the plugin maintainer."
}

rw_us=$(printf '\037')
IFS=$rw_us read -r path_key content_key multi_edit base_dir given_path << EOF
$rw_meta
EOF
[ -n "$given_path" ] || exit 0

path=$(printf '%s' "$given_path" | tr '\\' '/')
case "$path" in
  /*|[A-Za-z]:/*) ;;
  *) path="${base_dir:-${CLAUDE_PROJECT_DIR:-$PWD}}/$path" ;;
esac
path=$(canon_path "$path")
lbase=$(basename "$path" | tr 'A-Z' 'a-z')
lhome=$(basename "$(dirname "$(dirname "$path")")" | tr 'A-Z' 'a-z')

export RW_DISPATCH=1
export RW_INPUT_FILE="$dw_in"
export RW_PATH_KEY="$path_key"
export RW_CONTENT_KEY="$content_key"
export RW_MULTI_EDIT="$multi_edit"
export RW_BASE_DIR="$base_dir"
export RW_GIVEN_PATH="$given_path"
export RW_CANON_PATH="$path"
export RW_LBASE="$lbase"
export RW_LHOME="$lhome"

sh "$dw_dir/write/check-secrets.sh" < /dev/null || exit $?

lpath=$(printf '%s' "$path" | tr 'A-Z' 'a-z')

if [ "${SDLC_HOOK_SCOPE:-repo}" = repo ]; then
  dw_always=no
  case "/$lpath" in
    */.git|*/.git/*|*/.githooks|*/.githooks/*|*/.husky|*/.husky/*|*/hooks/hooks.json|*/.claude/settings.json|*/.claude/settings.local.json|*/.claude/hooks|*/.claude/hooks/*|*/.claude/protected-paths) dw_always=yes ;;
  esac
  if [ "$dw_always" = no ]; then
    dw_ed=$(existing_dir "$path" 2> /dev/null) || exit 0
    dw_top=$(git -C "$dw_ed" rev-parse --show-toplevel 2> /dev/null) || exit 0
    if [ ! -f "$dw_top/sdlc.yml" ] && [ ! -d "$dw_top/intent" ] && [ ! -d "$dw_top/incidents" ] && [ ! -f "$dw_top/.claude/protected-paths" ]; then
      exit 0
    fi
  fi
fi

sh "$dw_dir/write/check-protected.sh" < /dev/null || exit $?
sh "$dw_dir/write/check-test-edit.sh" < /dev/null || exit $?
sh "$dw_dir/write/check-plan-first.sh" < /dev/null || exit $?

case "$lbase" in
  intent.md) sh "$dw_dir/write/check-intent.sh" < /dev/null || exit $? ;;
  spec.md) sh "$dw_dir/write/check-spec.sh" < /dev/null || exit $? ;;
  plan.md) sh "$dw_dir/write/check-plan.sh" < /dev/null || exit $? ;;
  claude.md|agents.md) sh "$dw_dir/write/check-project-guide.sh" < /dev/null || exit $? ;;
  skill.md) sh "$dw_dir/write/check-skill.sh" < /dev/null || exit $? ;;
  verifier.md) sh "$dw_dir/write/check-verifier.sh" < /dev/null || exit $? ;;
  review.md) sh "$dw_dir/write/check-review.sh" < /dev/null || exit $? ;;
  agent-evals.yml) sh "$dw_dir/write/check-agent-evals.sh" < /dev/null || exit $? ;;
  bands.yaml) sh "$dw_dir/write/check-bands.sh" < /dev/null || exit $? ;;
esac

case "$lpath" in
  */incidents/*.md) sh "$dw_dir/write/check-incident.sh" < /dev/null || exit $? ;;
esac

exit 0
