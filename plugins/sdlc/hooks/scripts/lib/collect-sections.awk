function lower(s) { return tolower(s) }
function prose(line) {
  sub(/\r$/, "", line)
  return line
}
function canon(name,    i) {
  for (i = 1; i <= nhead; i++) if (lower(name) == lower(head[i])) return i
  return 0
}
function print_sections(    i, body) {
  for (i = 1; i <= nhead; i++) {
    body = sec[i]
    while (body ~ /^\n/) sub(/^\n/, "", body)
    gsub(/[[:space:]]+$/, "", body)
    print "## " head[i]
    print ""
    if (body != "") print body
    print ""
  }
  if (accepted != "") print accepted
}
{
  line = prose($0)
  if (line ~ /^[[:space:]]*(```|~~~)/) fence = !fence
  else if (fence) {
    if (current == 0) current = 1
    sec[current] = sec[current] line "\n"
    next
  }
  if (!fence && line ~ /^##[[:space:]]+/) {
    name = line
    sub(/^##[[:space:]]+/, "", name)
    sub(/[[:space:]]+$/, "", name)
    id = canon(name)
    if (id > 0) { current = id; next }
    if (current == 0) current = nhead
    sec[current] = sec[current] line "\n"
    next
  }
  if (!fence && line ~ /^#[^#]/) {
    if (!seen_title) {
      seen_title = 1
      if (take_title(line)) title = line
      else { current = 1; sec[current] = sec[current] line "\n" }
      next
    }
    if (current == 0) current = 1
    sec[current] = sec[current] line "\n"
    next
  }
  if (line ~ /^Author:/ && meta != "") { meta = line; next }
  if (line ~ /^From:/ && from != "") { from = line; next }
  if (line ~ /^Skills applied:/ && skills != "") { skills = line; next }
  if (line ~ /^Accepted by:/) { accepted = line; next }
  if (line ~ /^[[:space:]]*$/) {
    if (current > 0) sec[current] = sec[current] "\n"
    next
  }
  if (current == 0) current = 1
  sec[current] = sec[current] line "\n"
}
