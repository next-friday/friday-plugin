function take_title(line) { return line ~ /^# Lessons:/ }
BEGIN {
  nhead = 5
  head[1] = "What happened"
  head[2] = "Diagnosis"
  head[3] = "Go and action"
  head[4] = "Result"
  head[5] = "Follow-up"
  title = "# Lessons: untitled"
  current = 0
}
END {
  print title
  print ""
  print_sections()
}
