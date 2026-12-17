function take_title(line) { return line ~ /^# Spec:/ }
BEGIN {
  nhead = 5
  required = 3
  head[1] = "Requirements"
  head[2] = "Design"
  head[3] = "How each constraint in the intent is met"
  head[4] = "Open questions from the intent"
  head[5] = "Areas of concern"
  title = "# Spec: untitled"
  from = "From: intent.md (unknown). Status: ready for product owner review."
  skills = "Skills applied: none."
  current = 0
}
END {
  if (tolower(from) !~ /status:[[:space:]]*(ready for product owner review|accepted|closed)( by .*)?\.?[[:space:]]*$/) from = "From: intent.md (unknown). Status: ready for product owner review."
  print title
  print from
  print skills
  print ""
  print_sections()
}
