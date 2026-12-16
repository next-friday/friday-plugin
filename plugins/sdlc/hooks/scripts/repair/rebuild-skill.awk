function strip(line) {
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
  return line
}
function title_from(name,    n, i, word, out) {
  n = split(name, word, /-/)
  out = ""
  for (i = 1; i <= n; i++) {
    if (i == 1) word[i] = toupper(substr(word[i], 1, 1)) substr(word[i], 2)
    out = (out == "" ? word[i] : out " " word[i])
  }
  return "# " out
}
BEGIN { skill = ENVIRON["SKILL_NAME"]; in_front = 0; seen_front = 0; key = "" }
{
  raw = $0
  sub(/\r$/, "", raw)
  sub(/[[:space:]]+$/, "", raw)
  line = strip(raw)
  if (line == "") {
    if (in_front) next
    if (title == "" && nbody == 0) next
    if (!fence && nbody > 0 && body[nbody] == "") next
    body[++nbody] = ""
    next
  }
  if (line == "---") {
    if (in_front) { in_front = 0; seen_front = 1; key = "" }
    else if (!seen_front && title == "" && nbody == 0) in_front = 1
    else body[++nbody] = raw
    next
  }
  if (in_front) {
    if (raw ~ /^[[:space:]]/ && key != "") {
      front_nest[key] = front_nest[key] raw "\n"
      next
    }
    if (line ~ /^[a-zA-Z0-9_-]+:/) {
      key = line
      sub(/:.*/, "", key)
      val = line
      sub(/^[^:]+:[[:space:]]*/, "", val)
      if (key == "disable-model-invocation") { key = ""; next }
      front_key[++nfront] = key
      front_val[key] = val
    } else if (key != "" && line ~ /^-([[:space:]]|$)/) {
      front_nest[key] = front_nest[key] "  " line "\n"
    } else if (key != "") {
      front_val[key] = front_val[key] " " line
    }
    next
  }
  if (match(line, /^ ? ? ?(```+|~~~+)/)) {
    fm = substr(line, RSTART, RLENGTH)
    sub(/^ +/, "", fm)
    rest = substr(line, RSTART + RLENGTH)
    if (fence == "") { if (!(substr(fm, 1, 1) == "`" && index(rest, "`"))) fence = fm }
    else if (substr(fence, 1, 1) == substr(fm, 1, 1) && length(fm) >= length(fence) && rest ~ /^[ \t]*$/) fence = ""
  }
  else if (fence == "" && line ~ /^# / && title == "") { title = line; next }
  else if (fence == "" && line ~ /^# /) { body[++nbody] = "#" line; next }
  body[++nbody] = raw
}
END {
  if (skill == "") skill = "untitled"
  name = skill
  desc = front_val["description"]
  if (desc == "") desc = "Apply this policy. Use whenever the task matches this skill."
  if (title == "") title = title_from(skill)
  print "---"
  print "name: " name
  print "description: " desc
  printf "%s", front_nest["description"]
  for (i = 1; i <= nfront; i++) {
    key = front_key[i]
    if (key == "name" || key == "description" || key == "") continue
    print key ": " front_val[key]
    printf "%s", front_nest[key]
  }
  print "---"
  print title
  for (i = 1; i <= nbody; i++) print body[i]
}
