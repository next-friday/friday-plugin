function take_title(line) { return line ~ /^# Plan:/ }
BEGIN {
  nhead = 4
  required = 4
  head[1] = "Files that change"
  head[2] = "Order of work"
  head[3] = "Risks"
  head[4] = "Proof"
  title = "# Plan: untitled (from intent.md and spec.md)"
  current = 0
}
END {
  print title
  print ""
  print_sections()
}
