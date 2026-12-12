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
      if (label == "Rollback") {
        rollback = item
        sub(/^[^:]*:[[:space:]]*/, "", rollback)
        sub(/ \(healthy output:.*$/, "", rollback)
      }
      if (section == 1) cmd[++ncmd] = label
      continue
    }
    if (section > 0 && refline !~ /^[[:space:]]*$/) body[section] = body[section] (body[section] == "" ? "" : "\n") refline
  }
  close(ref)
  fence = 0
  title = ref_title
  sub(/<repo>/, "Untitled", title)
  current = 0
}
END {
  for (i = 1; i <= ncmd; i++) {
    if (sec[1] ~ ("- " cmd[i] ":")) continue
    if (cmd[i] == "Rollback") add = add "- Rollback: <missing: " rollback ">\n"
    else add = add "- " cmd[i] ": <missing: write this command>\n"
  }
  sec[1] = add sec[1]
  if (sec[5] !~ /paste the output/) sec[5] = body[5] "\n" sec[5]
  print title
  print ""
  print_sections()
}
