#!/bin/sh
root=$(CDPATH= cd "$(dirname "$0")/../.." && pwd -P)
mode=hook
if [ "${1:-}" = "--check" ]; then
  mode=check
fi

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

rel=
input=
if [ "$mode" = hook ]; then
  input=$(cat)
  [ -n "$input" ] || exit 0
  if ! command -v jq > /dev/null 2>&1; then
    echo "Install jq so require-docs.sh can check this edit." >&2
    exit 2
  fi
  path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // .tool_input.notebook_path // .tool_input.target_notebook // .file_path // empty' 2>/dev/null) || {
    echo "require-docs.sh received input that is not valid JSON." >&2
    exit 2
  }
  [ -n "$path" ] || exit 0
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
    README.md|CLAUDE.md|CHANGELOG.md|package.json|package-lock.json) ;;
    .claude-plugin/marketplace.json) ;;
    .github/ISSUE_TEMPLATE/bug_report.yml) ;;
    plugins/sdlc/README.md|plugins/sdlc/docs/*|plugins/sdlc/.claude-plugin/plugin.json) ;;
    plugins/sdlc/examples/workflows/agent-ci-workflow.yml) ;;
    plugins/sdlc/skills/*|plugins/sdlc/references/*|plugins/sdlc/hooks/*) ;;
    *) exit 0 ;;
  esac
fi

work=$(mktemp -d) || { echo "require-docs.sh could not create temporary workspace." >&2; exit 2; }
errs=$(mktemp) || { rm -rf "$work"; echo "require-docs.sh could not create error buffer." >&2; exit 2; }
editsf=
names=
listed=
dropdown=
notices=$(mktemp) || { rm -rf "$work" "$errs"; echo "require-docs.sh could not create notice buffer." >&2; exit 2; }
trap 'rm -rf "$work" "$errs" "$notices" "$editsf" "$names" "$listed" "$dropdown"' EXIT
mkdir -p "$work/.claude-plugin" "$work/.github/ISSUE_TEMPLATE" "$work/plugins/sdlc/.claude-plugin" "$work/plugins/sdlc/docs" "$work/plugins/sdlc/skills" "$work/plugins/sdlc/references" "$work/plugins/sdlc/examples/workflows"
cp "$root/README.md" "$root/CLAUDE.md" "$root/CHANGELOG.md" "$root/package.json" "$root/package-lock.json" "$work/"
cp "$root/.claude-plugin/marketplace.json" "$work/.claude-plugin/"
cp "$root/.github/ISSUE_TEMPLATE/bug_report.yml" "$work/.github/ISSUE_TEMPLATE/"
cp "$root/plugins/sdlc/examples/workflows/agent-ci-workflow.yml" "$work/plugins/sdlc/examples/workflows/"
cp "$root/plugins/sdlc/README.md" "$work/plugins/sdlc/"
cp "$root/plugins/sdlc/docs/install.md" "$work/plugins/sdlc/docs/"
cp "$root/plugins/sdlc/.claude-plugin/plugin.json" "$work/plugins/sdlc/.claude-plugin/"
cp -R "$root/plugins/sdlc/skills/." "$work/plugins/sdlc/skills/"
cp -R "$root/plugins/sdlc/references/." "$work/plugins/sdlc/references/"

if [ "$mode" = hook ]; then
  has_edits=$(printf '%s' "$input" | jq -r 'if (.tool_input.edits | type) == "array" then "yes" else "no" end')
  has_old=$(printf '%s' "$input" | jq -r 'if ((.tool_input.old_string // .old_string) | type) == "string" then "yes" else "no" end')
  has_content=$(printf '%s' "$input" | jq -r 'if ((.tool_input.content // .content) | type) == "string" then "yes" else "no" end')
  [ "$has_content" = yes ] || has_content=$(printf '%s' "$input" | jq -r 'if (.tool_input.new_source | type) == "string" then "yes" else "no" end')
  dest="$work/$rel"
  mkdir -p "$(dirname "$dest")"
  if [ "$has_edits" = yes ] || [ "$has_old" = yes ]; then
    editsf=$(mktemp) || { echo "require-docs.sh could not create edit buffer." >&2; exit 2; }
    printf '%s' "$input" | jq -c 'if (.tool_input.edits | type) == "array" then .tool_input.edits else [{old_string:(.tool_input.old_string // .old_string), new_string:(.tool_input.new_string // .new_string // ""), replace_all:(.tool_input.replace_all // .replace_all // false)}] end' > "$editsf"
    [ -f "$dest" ] || cp "$root/$rel" "$dest" 2>/dev/null || : > "$dest"
    if ! command -v python3 > /dev/null 2>&1; then
      rm -f "$editsf"
      echo "Install python3 so require-docs.sh can check this edit." >&2
      exit 2
    fi
    python3 - "$dest" "$editsf" <<'PY' || { rm -f "$editsf"; echo "require-docs.sh could not apply edit to $rel." >&2; exit 2; }
import json, pathlib, sys
path, editsp = sys.argv[1:]
file = pathlib.Path(path)
edits = json.loads(pathlib.Path(editsp).read_text())
text = file.read_text() if file.exists() else ""
for e in edits:
    old = e.get("old_string") or ""
    new = e.get("new_string") or ""
    if not old:
        if not text:
            text = new
        continue
    if old not in text:
        sys.exit(1)
    text = text.replace(old, new) if e.get("replace_all") else text.replace(old, new, 1)
file.write_text(text)
PY
    rm -f "$editsf"
  elif [ "$has_content" = yes ]; then
    printf '%s' "$input" | jq -j '.tool_input.content // .content // .tool_input.new_source' > "$dest"
  fi
fi

note() {
  printf '%s\n' "$1" >> "$errs"
}

notice() {
  if [ "$mode" = check ]; then
    note "$1"
  else
    printf '%s\n' "$1" >> "$notices"
  fi
}

number_word() {
  case "$1" in
    1) echo one ;; 2) echo two ;; 3) echo three ;; 4) echo four ;; 5) echo five ;;
    6) echo six ;; 7) echo seven ;; 8) echo eight ;; 9) echo nine ;; 10) echo ten ;;
    11) echo eleven ;; 12) echo twelve ;; 13) echo thirteen ;; 14) echo fourteen ;; 15) echo fifteen ;;
    16) echo sixteen ;; 17) echo seventeen ;; 18) echo eighteen ;; 19) echo nineteen ;; 20) echo twenty ;;
    *) echo "" ;;
  esac
}

for json in package.json package-lock.json .claude-plugin/marketplace.json plugins/sdlc/.claude-plugin/plugin.json; do
  jq -e . "$work/$json" > /dev/null 2>&1 || note "$json is not valid JSON."
done
version=$(jq -r '.version // empty' "$work/package.json" 2>/dev/null)
printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$' || note "package.json version '$version' is not valid SemVer."
lock_version=$(jq -r '.version // empty' "$work/package-lock.json" 2>/dev/null)
lock_root_version=$(jq -r '.packages[""].version // empty' "$work/package-lock.json" 2>/dev/null)
[ "$lock_version" = "$version" ] && [ "$lock_root_version" = "$version" ] || notice "package-lock.json ($lock_version/$lock_root_version) does not match package.json version $version. Run \`node scripts/version.ts bump <patch|minor|major>\`."
claude_version=$(jq -r '.version // empty' "$work/plugins/sdlc/.claude-plugin/plugin.json" 2>/dev/null)
[ "$claude_version" = "$version" ] || notice "plugins/sdlc/.claude-plugin/plugin.json ($claude_version) does not match package.json version $version. Run \`node scripts/version.ts bump <patch|minor|major>\` to update all synced files atomically."
grep -F "placeholder: \"$version\"" "$work/.github/ISSUE_TEMPLATE/bug_report.yml" > /dev/null || notice ".github/ISSUE_TEMPLATE/bug_report.yml does not carry version $version."
grep -F "next-friday/friday-plugin#v$version\"" "$work/plugins/sdlc/examples/workflows/agent-ci-workflow.yml" > /dev/null || notice "plugins/sdlc/examples/workflows/agent-ci-workflow.yml does not pin the plugin to v$version. Run \`node scripts/version.ts bump <patch|minor|major>\`."
grep -F "## [$version]" "$work/CHANGELOG.md" > /dev/null || notice "CHANGELOG.md does not have a heading for version $version."

jq -e --arg s ./plugins/sdlc --arg v "$version" '.name == "friday-plugins" and (.plugins[] | select(.name == "sdlc") | .source == $s and .version == $v)' "$work/.claude-plugin/marketplace.json" > /dev/null 2>&1 || notice ".claude-plugin/marketplace.json does not list sdlc@friday-plugins version $version from ./plugins/sdlc."

readme="$work/plugins/sdlc/README.md"
install="$work/plugins/sdlc/docs/install.md"
root_readme="$work/README.md"
claude="$work/CLAUDE.md"

for doc in "$readme" "$install" "$root_readme" "$claude"; do
  if grep -F 'native/' "$doc" > /dev/null 2>&1; then
    note "${doc#"$work"/} contains native/."
  fi
done

grep -F "version $version." "$readme" > /dev/null || notice "plugins/sdlc/README.md omits version $version."
grep -F "version $version." "$install" > /dev/null || notice "plugins/sdlc/docs/install.md omits version $version."
grep -F "version $version." "$root_readme" > /dev/null || notice "README.md omits version $version."
grep -F '/sdlc:intent' "$readme" > /dev/null || notice "plugins/sdlc/README.md omits /sdlc:intent."
grep -F '/sdlc:intent' "$install" > /dev/null || notice "plugins/sdlc/docs/install.md omits /sdlc:intent."
grep -F '/sdlc:intent' "$root_readme" > /dev/null || notice "README.md omits /sdlc:intent."
grep -F 'plugins/sdlc/README.md' "$root_readme" > /dev/null || notice "README.md omits plugins/sdlc/README.md."
grep -F 'plugins/sdlc/docs/install.md' "$root_readme" > /dev/null || notice "README.md omits plugins/sdlc/docs/install.md."
grep -F 'sh plugins/sdlc/evals/check.sh' "$claude" > /dev/null || notice "CLAUDE.md omits sh plugins/sdlc/evals/check.sh."

names=$(mktemp)
for dir in "$work"/plugins/sdlc/skills/*/; do
  [ -f "${dir}SKILL.md" ] || continue
  basename "$dir" >> "$names"
done
count=$(wc -l < "$names" | tr -d ' ')
count_word=$(number_word "$count")
if [ -n "$count_word" ]; then
  grep -Fiw "$count_word" "$readme" > /dev/null || notice "plugins/sdlc/README.md omits the count $count_word."
  grep -Fiw "$count_word" "$install" > /dev/null || notice "plugins/sdlc/docs/install.md omits the count $count_word."
else
  notice "There are $count commands. require-docs.sh has no number word for $count."
fi

while IFS= read -r name; do
  [ -n "$name" ] || continue
  grep -F "/sdlc:$name" "$readme" > /dev/null || notice "plugins/sdlc/README.md omits /sdlc:$name."
  grep -F "$name" "$install" > /dev/null || notice "plugins/sdlc/docs/install.md omits $name."
done < "$names"

listed=$(mktemp)
grep -o '/sdlc:[a-z][a-z0-9-]*' "$readme" | sed 's|/sdlc:||' | sort -u > "$listed"
while IFS= read -r name; do
  [ -n "$name" ] || continue
  grep -F -x "$name" "$names" > /dev/null || notice "plugins/sdlc/README.md names /sdlc:$name, and that command is absent."
done < "$listed"

dropdown=$(mktemp)
grep -o '/sdlc:[a-z][a-z0-9-]*' "$work/.github/ISSUE_TEMPLATE/bug_report.yml" | sed 's|/sdlc:||' | sort -u > "$dropdown"
if ! sort -u "$names" | cmp -s - "$dropdown"; then
  notice ".github/ISSUE_TEMPLATE/bug_report.yml does not list every /sdlc command."
fi
rm -f "$dropdown"

if grep -F 'Ask one question at a time.' "$work/plugins/sdlc/references/ask.md" > /dev/null 2>&1; then
  grep -F 'one question at a time' "$install" > /dev/null || notice "plugins/sdlc/docs/install.md omits one question at a time."
fi
if grep -F 'The git branch name is `<slug>`.' "$work"/plugins/sdlc/skills/*/SKILL.md > /dev/null 2>&1; then
  grep -F 'The git branch name is `<slug>`.' "$readme" > /dev/null || notice "plugins/sdlc/README.md omits the git branch name."
fi
if grep -F 'implement the change from the answers alone' "$work"/plugins/sdlc/skills/plan/references/interview.md > /dev/null 2>&1; then
  grep -F 'implement the change from the plan alone' "$readme" > /dev/null || notice "plugins/sdlc/README.md omits the plan interview."
fi
if grep -F 'fallen pass rate' "$work"/plugins/sdlc/skills/*/SKILL.md > /dev/null 2>&1; then
  grep -F 'fallen pass rate' "$readme" > /dev/null || notice "plugins/sdlc/README.md omits fallen pass rate."
fi

for marker in \
  'intent/<slug>/intent.md' \
  'REVIEW.md' \
  'bands.yaml' \
  '.claude/skills/<name>/SKILL.md' \
  'verifier.md' \
  'agent-evals.yml'
do
  grep -F "$marker" "$readme" > /dev/null || notice "plugins/sdlc/README.md omits $marker."
done

rm -f "$names" "$listed"
if [ -s "$errs" ]; then
  cat "$errs" >&2
  [ ! -s "$notices" ] || cat "$notices" >&2
  if [ "$mode" = check ]; then
    exit 1
  fi
  exit 2
fi
if [ -s "$notices" ]; then
  echo "Notice: these cross-file checks fail until the other files change. The pre-push and CI Check run them as errors." >&2
  cat "$notices" >&2
fi
exit 0
