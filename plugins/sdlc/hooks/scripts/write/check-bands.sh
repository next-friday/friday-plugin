#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='bands.yaml'
read_write_begin
[ "$lbase" = bands.yaml ] || exit 0
repo_root "$path" || exit 0
[ "$top" = "$dir" ] || exit 0
read_write_load
fixed_file=$(mktemp)
flat=$(mktemp)
trap 'rm -f "$flat" "$text_file" "$fixed_file" "$plain_a" "$plain_b"' EXIT
awk '
function key_of(s,    k) {
  k = s
  sub(/:.*/, "", k)
  gsub(/[[:space:]]/, "", k)
  gsub(/^["\047]|["\047]$/, "", k)
  return tolower(k)
}
function value_of(s,    v) {
  v = s
  sub(/^[^:]*:[[:space:]]*/, "", v)
  sub(/[[:space:]]+$/, "", v)
  gsub(/^["\047]|["\047]$/, "", v)
  return v
}
function flow(t, rest,    body, n, part, i, k, ch, q, cur, depth) {
  body = rest
  sub(/^[^\{]*\{/, "", body)
  gsub(/\}[[:space:]]*$/, "", body)
  n = 0
  q = ""
  depth = 0
  cur = ""
  for (i = 1; i <= length(body); i++) {
    ch = substr(body, i, 1)
    if (q != "") {
      if (ch == q) q = ""
      cur = cur ch
    } else if (ch == "\"" || ch == "\047") {
      q = ch
      cur = cur ch
    } else if (ch == "[" || ch == "{") {
      depth++
      cur = cur ch
    } else if (ch == "]" || ch == "}") {
      if (depth > 0) depth--
      cur = cur ch
    } else if (ch == "," && depth == 0) {
      part[++n] = cur
      cur = ""
    } else {
      cur = cur ch
    }
  }
  if (cur != "") part[++n] = cur
  for (i = 1; i <= n; i++) {
    k = key_of(part[i])
    if (t != "" && (k == "action" || k == "tools" || k == "routes")) print t ": " k ": " value_of(part[i])
  }
}
{
  sub(/\r$/, "")
  gsub(/\t/, "        ")
  sub(/(^|[[:space:]])#.*$/, "")
}
/^[[:space:]]*$/ { next }
{
  indent = match($0, /[^ ]/) - 1
  line = substr($0, indent + 1)
  if (in_tools == 1) {
    if (line ~ /^-[[:space:]]+/ && indent >= tools_indent) {
      item = line
      sub(/^-[[:space:]]+/, "", item)
      sub(/[[:space:]]+$/, "", item)
      gsub(/^["\047]|["\047]$/, "", item)
      print tier ": tools: " item
      next
    }
    if (indent <= tools_indent) in_tools = 0
  }
  key = key_of(line)
  rest = line
  sub(/^[^:]*:/, "", rest)
  if (tier != "" && indent <= tier_indent) { tier = ""; in_tools = 0 }
  if (key == "1sigma" || key == "2sigma" || key == "3sigma") {
    if (indent == 0) { tier = ""; in_tools = 0; next }
    tier = key
    tier_indent = indent
    in_tools = 0
    print "key=" key
    if (rest ~ /\{/) flow(tier, rest)
    next
  }
  if (indent == 0 && (key == "metric" || key == "baseline" || key == "rules" || key == "window" || key == "sigma" || key == "approved_runbooks")) {
    print "key=" key
    if (key == "rules" || key == "window" || key == "sigma") print key ": " value_of(line)
    next
  }
  if (tier != "" && indent > tier_indent && (key == "action" || key == "tools" || key == "routes")) {
    val = value_of(line)
    print tier ": " key ": " val
    if (key == "tools" && val == "") {
      in_tools = 1
      tools_indent = indent
    }
  }
}
' "$text_file" > "$flat"
if grep -Eq '^key=metric$' "$flat"; then
  missing=
  for key in baseline rules approved_runbooks 1sigma 2sigma 3sigma; do
    grep -Eq "^key=$key\$" "$flat" > /dev/null || missing="${missing:+$missing, }$key"
  done
  grep -Eq '^1sigma: action: log$' "$flat" > /dev/null || missing="${missing:+$missing, }the log action on 1sigma"
  grep -Eq '^2sigma: action: diagnose$' "$flat" > /dev/null || missing="${missing:+$missing, }the diagnose action on 2sigma"
  grep -Eq '^2sigma: tools:' "$flat" > /dev/null || missing="${missing:+$missing, }the tools key on 2sigma"
  grep -Eq '^3sigma: action: propose$' "$flat" > /dev/null || missing="${missing:+$missing, }the propose action on 3sigma"
  grep -Eq '^3sigma: routes:' "$flat" > /dev/null || missing="${missing:+$missing, }the routes key on 3sigma"
  bad_values=
  win_value=$(grep -E '^window: ' "$flat" | head -n 1 | sed 's/^window: //')
  sigma_value=$(grep -E '^sigma: ' "$flat" | head -n 1 | sed 's/^sigma: //')
  rules_value=$(grep -E '^rules: ' "$flat" | head -n 1 | sed 's/^rules: //')
  tools_value=$(grep -E '^2sigma: tools: ' "$flat" | sed 's/^2sigma: tools: //' | tr '\n' ',')
  [ -z "$win_value" ] || printf '%s' "$win_value" | grep -Eq '^[1-9][0-9]*[dhw]$' || bad_values="${bad_values:+$bad_values, }window"
  [ -z "$sigma_value" ] || printf '%s' "$sigma_value" | grep -Eq '^[123]$' || bad_values="${bad_values:+$bad_values, }sigma"
  [ -z "$rules_value" ] || printf '%s' "$rules_value" | grep -Eq '^(western_electric|three_sigma)$' || bad_values="${bad_values:+$bad_values, }rules"
  tools_scrubbed=$(printf '%s' "$tools_value" | sed -E 's/(Write|Edit)\(intent\/\*\)//g')
  if [ -n "$tools_value" ] && printf '%s' "$tools_scrubbed" | grep -Eiq '(^|[[[:space:],])(Write|Edit|MultiEdit|NotebookEdit)($|[][[:space:],(])|(^|[[[:space:],])Bash($|[][[:space:],]|\([[:space:]]*\*[[:space:]]*\))'; then
    bad_values="${bad_values:+$bad_values, }2sigma.tools"
  fi
  if [ -n "$missing" ]; then
    read_write_block "bands.yaml has no $missing." "Add each missing key. Keep the metric this file already names. The template is hooks/templates/bands.md in the sdlc plugin." "Stop now. Show this message to the service_owner in \`roles:\` of \`sdlc.yml\`."
  fi
  if [ -n "$bad_values" ]; then
    read_write_block "bands.yaml has invalid values for $bad_values." "Write window as a number followed by d, w, or h. Write sigma as 1, 2, or 3. Write rules as western_electric or three_sigma. Keep 2sigma.tools read-only or scoped to intent/*. The template is hooks/templates/bands.md in the sdlc plugin." "Stop now. Show this message to the service_owner in \`roles:\` of \`sdlc.yml\`."
  fi
  if git -C "$top" cat-file -e HEAD:bands.yaml 2> /dev/null; then
    extract_rb_list() {
      awk '
        /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
        /^[[:space:]]*approved_runbooks[[:space:]]*:/ {
          v = $0
          sub(/^[^:]*:/, "", v)
          sub(/[[:space:]]+#.*$/, "", v)
          gsub(/[[:space:]]/, "", v)
          gsub(/^\[|\]$/, "", v)
          n = split(v, part, ",")
          for (i = 1; i <= n; i++) {
            gsub(/^["\047]|["\047]$/, "", part[i])
            if (part[i] != "") print part[i]
          }
          inlist = 1
          next
        }
        inlist && /^[[:space:]]*-/ {
          item = $0
          sub(/^[[:space:]]*-[[:space:]]*/, "", item)
          sub(/[[:space:]]+#.*$/, "", item)
          gsub(/^["\047]|["\047]$/, "", item)
          if (item != "") print item
          next
        }
        inlist { exit }
      '
    }
    head_rbs=$(git -C "$top" show HEAD:bands.yaml 2> /dev/null | extract_rb_list)
    new_rbs=$(extract_rb_list < "$text_file")
    while IFS= read -r rb_cand; do
      [ -n "$rb_cand" ] || continue
      if ! printf '%s\n' "$head_rbs" | grep -Fxq -- "$rb_cand"; then
        read_write_block "bands.yaml adds '$rb_cand' to approved_runbooks in committed bands.yaml. An agent cannot self-approve runbooks." "Ask the service_owner in \`roles:\` of \`sdlc.yml\` to add '$rb_cand' to approved_runbooks in bands.yaml and commit it." "Stop now. Show this message to the service_owner in \`roles:\` of \`sdlc.yml\`."
      fi
    done << EOF
$new_rbs
EOF
  fi
  cp "$text_file" "$fixed_file"
else
  read_write_block "bands.yaml names no metric, so the hook cannot tell which tiers apply." "The service owner writes the metric, the baseline, the rule, and the three tiers. The template is hooks/templates/bands.md in the sdlc plugin. The agent does not choose the metric." "Stop now. Show this message to the service_owner in \`roles:\` of \`sdlc.yml\`."
fi
read_write_emit "$fixed_file"
