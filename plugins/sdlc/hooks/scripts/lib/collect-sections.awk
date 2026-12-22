function fence_line(line,    m, c, rest) {
  if (!match(line, /^ ? ? ?(```+|~~~+)/)) return 0
  m = substr(line, RSTART, RLENGTH)
  sub(/^ +/, "", m)
  c = substr(m, 1, 1)
  rest = substr(line, RSTART + RLENGTH)
  if (fmark == "") {
    if (c == "`" && index(rest, "`")) return 0
    fmark = m
    return 1
  }
  if (substr(fmark, 1, 1) == c && length(m) >= length(fmark) && rest ~ /^[ \t]*$/) {
    fmark = ""
    return 1
  }
  return 0
}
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
  if (fence_line(line)) fence = (fmark != "")
  else if (fence) {
    if (current == 0 && keep_intro) { intro = intro line "\n"; next }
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
  if (line ~ /^Author:/ && meta != "" && !got_meta && current == 0) { meta = line; got_meta = 1; next }
  if (line ~ /^From:/ && from != "" && !got_from && current == 0) { from = line; got_from = 1; next }
  if (line ~ /^Skills applied:/ && skills != "" && !got_skills && current == 0) { skills = line; got_skills = 1; next }
  if (line ~ /^Accepted by:/) { accepted = line; next }
  if (line ~ /^[[:space:]]*$/) {
    if (current > 0) sec[current] = sec[current] "\n"
    else if (intro != "") intro = intro "\n"
    next
  }
  if (current == 0 && keep_intro) { intro = intro line "\n"; next }
  if (current == 0) current = 1
  sec[current] = sec[current] line "\n"
}
