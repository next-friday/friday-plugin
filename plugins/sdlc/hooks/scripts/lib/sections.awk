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
function trim(s) {
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
  return s
}
function placeholder(line,    low) {
  low = tolower(trim(line))
  gsub(/^([-*+]|[0-9]+[.)])[[:space:]]+/, "", low)
  gsub(/[*_`]/, "", low)
  gsub(/^[[(]+|[])]+$/, "", low)
  low = trim(low)
  if (low ~ ph_prefix) return 1
  sub(/^[a-z][a-z0-9 \/-]{0,30}:[[:space:]]*/, "", low)
  gsub(/^[[(]+|[])]+$/, "", low)
  low = trim(low)
  sub(/[.:]+$/, "", low)
  if (low == "") return 1
  if (low ~ ph_exact) return 1
  if (low ~ ph_prefix) return 1
  if (low ~ /^<[^>]*>$/) return 1
  return 0
}
function filled(s,    lines, k, i) {
  k = split(s, lines, "\n")
  for (i = 1; i <= k; i++) if (!placeholder(lines[i])) return 1
  return 0
}
BEGIN { n = split(names, want, "|") }
{ sub(/\r$/, "") }
fence_line($0) { fence = (fmark != "") }
!fence && /^##[[:space:]]+/ {
  cur = $0
  sub(/^##[[:space:]]+/, "", cur)
  cur = trim(cur)
  heads[++nh] = cur
  next
}
cur != "" { body[tolower(cur)] = body[tolower(cur)] $0 "\n" }
END {
  out = ""
  if (mode == "missing") {
    for (i = 1; i <= n; i++) {
      if (!filled(body[tolower(want[i])])) out = out (out == "" ? "" : ", ") want[i]
    }
  } else {
    for (i = 1; i <= nh; i++) {
      ok = 0
      for (j = 1; j <= n; j++) if (tolower(heads[i]) == tolower(want[j])) ok = 1
      if (!ok) out = out (out == "" ? "" : ", ") "## " heads[i]
    }
  }
  print out
}
