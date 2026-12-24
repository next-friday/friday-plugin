sdlc_extract() {
  tr -d '\r' | awk -v top="$1" -v tag="${2:-}" '
    function clean(v,    nm) {
      sub(/^[[:space:]]+/, "", v)
      sub(/[[:space:]]+#.*$/, "", v)
      sub(/[[:space:]]+$/, "", v)
      if (match(v, /^&[^[:space:]]+[[:space:]]+/)) {
        nm = substr(v, 2, RLENGTH - 1)
        sub(/[[:space:]]+$/, "", nm)
        v = substr(v, RLENGTH + 1)
        gsub(/^["\047]|["\047]$/, "", v)
        anc[nm] = v
        return v
      }
      gsub(/^["\047]|["\047]$/, "", v)
      if (v ~ /^\*[^[:space:]]+$/) return anc[substr(v, 2)]
      return v
    }
    function emit(key, v,    n, part, wf, wfline, wfname) {
      v = clean(v)
      if (v == "" || v ~ /^</ || v ~ /^[>|][+-]?$/) return
      if (key == "workflow") {
        n = split(v, part, "/")
        if (n > 2 && part[1] == ".github" && part[2] == "workflows") {
          wf = top "/.github/workflows/" part[n]
          while ((getline wfline < wf) > 0) {
            sub(/\r$/, "", wfline)
            if (tolower(wfline) ~ /^[ \t]*name:[ \t]*/) {
              wfname = clean(substr(wfline, index(wfline, ":") + 1))
              if (wfname != "") print tag wfname
              break
            }
          }
          close(wf)
        }
        v = tag part[n]
      }
      print v
    }
    function flow(rest,    items, n, i, item, low) {
      sub(/[[:space:]]+#.*$/, "", rest)
      gsub(/^\{+|\}+[[:space:]]*$/, "", rest)
      n = split(rest, items, ",")
      for (i = 1; i <= n; i++) {
        item = items[i]
        sub(/^[[:space:]]+/, "", item)
        sub(/\}+[[:space:]]*$/, "", item)
        gsub(/["\047]/, "", item)
        low = tolower(item)
        if (low ~ /^command:/) emit("command", substr(item, index(item, ":") + 1))
        if (low ~ /^workflow:/) emit("workflow", substr(item, index(item, ":") + 1))
      }
    }
    /^[[:space:]]*$/ { next }
    {
      match($0, /[^[:space:]]/)
      ind = RSTART
      text = substr($0, ind)
      if (blockkey != "") {
        if (ind > bind) { held = held (held == "" ? "" : " ") text; next }
        emit(blockkey, held)
        blockkey = ""
        held = ""
      }
      if (text ~ /^#/) next
      if (match(text, /^[^:]+:[[:space:]]+&[^[:space:]]+[[:space:]]+/)) clean(substr(text, index(text, ":") + 1))
      low = tolower(text)
      if (inprod && ind <= pbase) inprod = 0
      if (low ~ /^deploy:/) {
        indeploy = 1
        dbase = ind
        cind = 0
        rest = substr(text, 8)
        sub(/^[[:space:]]+/, "", rest)
        sub(/^&[^[:space:]]+[[:space:]]+/, "", rest)
        if (rest ~ /^\{/) {
          indeploy = 0
          gsub(/["\047]/, "", rest)
          p = index(tolower(rest), "production:")
          plen = 11
          if (p == 0) { p = index(tolower(rest), "prod:"); plen = 5 }
          if (p > 0) {
            rest = substr(rest, p + plen)
            sub(/^[[:space:]]+/, "", rest)
            sub(/^&[^[:space:]]+[[:space:]]+/, "", rest)
            if (rest ~ /^\{/) flow(rest)
          }
        }
        next
      }
      if (indeploy && ind <= dbase) indeploy = 0
      if (indeploy && cind == 0) cind = ind
      if (!inprod && low ~ /^(prod|production):/ && ((indeploy && ind == cind) || ind == 1)) {
        rest = substr(text, index(text, ":") + 1)
        sub(/^[[:space:]]+/, "", rest)
        sub(/^&[^[:space:]]+[[:space:]]+/, "", rest)
        if (rest ~ /^\{/) { flow(rest); next }
        inprod = 1
        pbase = ind
        next
      }
      if (!inprod) next
      if (low ~ /^(command|workflow):/) {
        key = (low ~ /^command:/) ? "command" : "workflow"
        v = substr(text, index(text, ":") + 1)
        sub(/^[[:space:]]+/, "", v)
        if (v ~ /^[>|][+-]?([[:space:]]+#.*)?$/) { blockkey = key; bind = ind; held = ""; next }
        emit(key, v)
      }
    }
    END { if (blockkey != "") emit(blockkey, held) }
  ' || printf 'SDLC_PARSE_ERROR\n'
}
