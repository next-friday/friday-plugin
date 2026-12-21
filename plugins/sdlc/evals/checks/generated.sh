#!/bin/sh

if ! command -v fail >/dev/null 2>&1; then
  fail() { printf '%s\n' "$1" >&2; exit 1; }
fi

check_generated_references() {
  for file in ask.md pull-request-checks.md pull-request.md; do
    canonical="$ROOT/references/$file"
    [ -f "$canonical" ] || fail "Missing shared reference: $canonical"
    for copy in "$ROOT"/skills/*/references/"$file"; do
      if [ -f "$copy" ]; then
        fail "Duplicate shared reference copy found: $copy. Use \${CLAUDE_PLUGIN_ROOT}/references/$file instead."
      fi
    done
  done
}
