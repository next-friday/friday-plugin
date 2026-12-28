function strip(line) {
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
  return line
}
BEGIN {
  ref = ENVIRON["HOOK_DIR"] "/../templates/verifier.md"
  while ((getline refline < ref) > 0) {
    sub(/\r$/, "", refline)
    if (!fence) {
      if (refline ~ /^```markdown[[:space:]]*$/) fence = 1
      continue
    }
    if (refline ~ /^```[[:space:]]*$/) break
    if (refline == "---") {
      if (ref_front) ref_front = 0
      else if (!ref_seen && ref_nbody == 0) { ref_front = 1; ref_seen = 1 }
      continue
    }
    if (ref_front) {
      if (refline ~ /^[a-zA-Z0-9_-]+:/) {
        ref_key = refline
        sub(/:.*/, "", ref_key)
        ref_val = refline
        sub(/^[^:]+:[[:space:]]*/, "", ref_val)
        ref_key_val[ref_key] = ref_val
      } else if (refline ~ /^[[:space:]]/ && ref_key != "") {
        ref_key_val[ref_key] = ref_key_val[ref_key] " " strip(refline)
      }
      continue
    }
    ref_body[++ref_nbody] = refline
  }
  close(ref)
  fence = 0
  in_front = 0
  seen_front = 0
  key = ""
}
{
  raw = $0
  sub(/\r$/, "", raw)
  sub(/[[:space:]]+$/, "", raw)
  line = strip(raw)
  if (line == "") {
    if (in_front) next
    if (nbody == 0) next
    if (body[nbody] == "") next
    body[++nbody] = ""
    next
  }
  if (!seen_front && !in_front && nbody == 0 && line ~ /^[a-zA-Z0-9_-]+:/) {
    key = line
    sub(/:.*/, "", key)
    lkey = tolower(key)
    val = line
    sub(/^[^:]+:[[:space:]]*/, "", val)
    if (!seen_key[lkey]) {
      front_key[++nfront] = lkey
      front_orig[lkey] = key
      seen_key[lkey] = 1
    }
    front_val[lkey] = val
    key = lkey
    next
  }
  if (line == "---") {
    if (in_front) { in_front = 0; seen_front = 1; key = "" }
    else if (!seen_front && nbody == 0) in_front = 1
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
      lkey = tolower(key)
      val = line
      sub(/^[^:]+:[[:space:]]*/, "", val)
      if (!seen_key[lkey]) {
        front_key[++nfront] = lkey
        front_orig[lkey] = key
        seen_key[lkey] = 1
      }
      front_val[lkey] = val
      key = lkey
    } else if (key != "" && line ~ /^-([[:space:]]|$)/) {
      front_nest[key] = front_nest[key] "  " line "\n"
    } else if (key != "") {
      front_val[key] = front_val[key] " " line
    }
    next
  }
  body[++nbody] = raw
}
END {
  desc = front_val["description"]
  if (desc == "") desc = ref_key_val["description"]
  list = front_val["tools"]
  k = split(front_nest["tools"], nested, "\n")
  for (i = 1; i <= k; i++) {
    t = strip(nested[i])
    if (t ~ /^-/) { sub(/^-[[:space:]]*/, "", t); list = list "," t }
  }
  gsub(/[][]/, "", list)
  n = split(list, parts, /[[:space:]]*,[[:space:]]*/)
  tools = ""
  for (i = 1; i <= n; i++) {
    t = strip(parts[i])
    gsub(/^["']|["']$/, "", t)
    if (t == "" || tolower(t) ~ /^(edit|write|multiedit|notebookedit)([(]|$)/) continue
    tools = tools (tools == "" ? "" : ", ") t
  }
  if (tools == "") tools = ref_key_val["tools"]
  name = ref_key_val["name"]
  if (name == "") name = "verifier"
  print "---"
  print "name: " name
  print "description: " desc
  printf "%s", front_nest["description"]
  if (tools != "") print "tools: " tools
  for (i = 1; i <= nfront; i++) {
    key = front_key[i]
    if (key == "name" || key == "description" || key == "tools" || key == "") continue
    print front_orig[key] ": " front_val[key]
    printf "%s", front_nest[key]
  }
  if (!("disallowedtools" in front_orig) && ref_key_val["disallowedTools"] != "") print "disallowedTools: " ref_key_val["disallowedTools"]
  if (!("maxturns" in front_orig) && ref_key_val["maxTurns"] != "") print "maxTurns: " ref_key_val["maxTurns"]
  print "---"
  if (nbody == 0) {
    for (i = 1; i <= ref_nbody; i++) print ref_body[i]
  } else {
    for (i = 1; i <= nbody; i++) {
      if (body[i] == "Do not fix anything. Report only.") continue
      if (i == nbody && body[i] == "") continue
      print body[i]
    }
    print ref_body[ref_nbody]
  }
}
