function take_title(line) { return line ~ /^# / }
function has_definition(s,    n, part, i) {
  n = split(s, part, /\n/)
  for (i = 1; i <= n; i++) if (part[i] ~ /^[[:space:]]*Definition:/) return 1
  return 0
}
BEGIN {
  ref = ENVIRON["HOOK_DIR"] "/../templates/review.md"
  while ((getline refline < ref) > 0) {
    sub(/\r$/, "", refline)
    if (!fence) {
      if (refline ~ /^```markdown[[:space:]]*$/) fence = 1
      continue
    }
    if (refline ~ /^```[[:space:]]*$/) break
    if (refline ~ /^# /) { title = refline; continue }
    if (refline ~ /^##[[:space:]]+/) {
      name = refline
      sub(/^##[[:space:]]+/, "", name)
      sub(/[[:space:]]+$/, "", name)
      head[++nhead] = name
      section = nhead
      continue
    }
    if (section > 0 && refline !~ /^[[:space:]]*$/) body[section] = body[section] (body[section] == "" ? "" : "\n") refline
  }
  close(ref)
  fence = 0
  current = 0
}
END {
  if (sec[1] !~ /- Bugs:/) sec[1] = body[1] "\n" sec[1]
  if (!has_definition(sec[2] "")) sec[2] = body[2] "\n" sec[2]
  if (sec[3] !~ /[Aa]t most|five/) sec[3] = body[3] "\n" sec[3]
  if (sec[4] ~ /^[[:space:]]*$/) sec[4] = body[4]
  if (sec[5] ~ /^[[:space:]]*$/) sec[5] = body[5]
  print title
  print ""
  print_sections()
}
