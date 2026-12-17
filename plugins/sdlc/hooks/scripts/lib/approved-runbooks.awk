{ sub(/\r$/, "") }
/^[[:space:]]*#/ { next }
/^[[:space:]]*$/ { next }
/^[[:space:]]*approved_runbooks[[:space:]]*:/ {
  v = $0
  sub(/^[^:]*:/, "", v)
  sub(/[[:space:]]+#.*$/, "", v)
  gsub(/[[:space:]]/, "", v)
  gsub(/^\[|\]$/, "", v)
  n = split(v, part, ",")
  for (i = 1; i <= n; i++) {
    gsub(/^["\047]|["\047]$/, "", part[i])
    if (part[i] != "") print part[i]
  }
  inlist = 1
  next
}
inlist && /^[[:space:]]*-/ {
  item = $0
  sub(/^[[:space:]]*-[[:space:]]*/, "", item)
  sub(/[[:space:]]+#.*$/, "", item)
  gsub(/^["\047]|["\047]$/, "", item)
  if (item != "") print item
  next
}
inlist { exit }
