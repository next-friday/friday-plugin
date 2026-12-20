function take_title(line) { return line ~ /^# Intent:/ }
BEGIN {
  nhead = 5
  required = 2
  head[1] = "Problem"
  head[2] = "Proposed outcome"
  head[3] = "Affected users and systems"
  head[4] = "Constraints"
  head[5] = "Open questions"
  title = "# Intent: untitled"
  meta = "Author: unknown. Status: draft."
  current = 0
}
END {
  if (tolower(meta) !~ /status:[[:space:]]*(draft|accepted|closed)( by .*)?\.?[[:space:]]*$/) meta = "Author: unknown. Status: draft."
  print title
  print meta
  print ""
  print_sections()
}
