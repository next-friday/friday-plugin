function take_title(line) { return line ~ /^# / }
BEGIN {
  ref = ENVIRON["HOOK_DIR"] "/../templates/project-guide.md"
  while ((getline refline < ref) > 0) {
    sub(/\r$/, "", refline)
    if (!fence) {
      if (refline ~ /^```markdown[[:space:]]*$/) fence = 1
      continue
    }
    if (refline ~ /^```[[:space:]]*$/) break
    if (refline ~ /^# /) { ref_title = refline; continue }
    if (refline ~ /^##[[:space:]]+/) {
      name = refline
      sub(/^##[[:space:]]+/, "", name)
      sub(/[[:space:]]+$/, "", name)
      head[++nhead] = name
      section = nhead
      continue
    }
    if (refline ~ /^- /) {
      item = refline
      sub(/^- /, "", item)
      label = item
      sub(/:.*/, "", label)
      if (section == 1 && item !~ /\(optional\)$/) cmd[++ncmd] = label
      continue
    }
    if (section > 0 && refline !~ /^[[:space:]]*$/) body[section] = body[section] (body[section] == "" ? "" : "\n") refline
  }
  close(ref)
  fence = 0
  title = ref_title
  sub(/<repo>/, "Untitled", title)
  current = 0
  keep_intro = 1
}
END {
  for (i = 1; i <= ncmd; i++) {
    if (sec[1] ~ ("- " cmd[i] ":")) continue
    add = add "- " cmd[i] ": <missing: write this command>\n"
  }
  sub(/^\n+/, "", sec[1])
  sec[1] = add sec[1]
  if (sec[5] !~ /paste the output/) sec[5] = body[5] "\n" sec[5]
  print title
  print ""
  gsub(/[[:space:]]+$/, "", intro)
  if (intro != "") print intro "\n"
  print_sections()
}
