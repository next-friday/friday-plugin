case ":$PATH:" in
  *":/usr/bin:"*)
    for _hp in /opt/homebrew/bin /usr/local/bin; do
      [ -d "$_hp" ] || continue
      case ":$PATH:" in *":$_hp:"*) ;; *) PATH="$PATH:$_hp" ;; esac
    done
    export PATH
    ;;
esac

hook_config_dir() {
  printf '%s' "$(CDPATH= cd "$(dirname "$0")/../.." && pwd)/config"
}

hook_config_path() {
  printf '%s' "$(hook_config_dir)/$1"
}

hook_config_value() {
  sed -n "s/^$2=//p" "$(hook_config_path "$1")"
}

placeholders_load() {
  placeholder_prefix=$(hook_config_value placeholders.txt prefix)
  placeholder_exact=$(hook_config_value placeholders.txt exact)
  placeholder_extra=$(hook_config_value placeholders.txt accepted)
  placeholder_exact_body=${placeholder_exact#^}
  placeholder_exact_body=${placeholder_exact_body%$}
  placeholder_all="($placeholder_prefix|$placeholder_exact_body|$placeholder_extra)"
}

json_cwd() {
  if command -v jq > /dev/null 2>&1; then
    printf '%s' "$1" | jq -r '.cwd // .tool_input.cwd // empty' 2> /dev/null
    return 0
  fi
  if command -v perl > /dev/null 2>&1; then
    jc_out=$(printf '%s' "$1" | perl -MJSON::PP -0777 -ne 'my $d = eval { decode_json($_) }; exit 1 unless ref($d) eq "HASH"; my $c = defined($d->{cwd}) ? $d->{cwd} : (ref($d->{tool_input}) eq "HASH" ? $d->{tool_input}{cwd} : ""); print $c if defined $c;' 2> /dev/null) && {
      printf '%s' "$jc_out"
      return 0
    }
  fi
  jc_flat=$(printf '%s' "$1" | tr '\n' ' ')
  jc_dir=$(printf '%s' "$jc_flat" | sed -nE 's/.*"cwd"[[:space:]]*:[[:space:]]*"([^"\\]*)".*/\1/p')
  printf '%s' "$jc_dir"
}

accepted_by_re='accepted by:[[:space:]]*[^<[:space:].]'
template_sections() {
  awk -v mode="$1" '
    /^[[:space:]]*required[[:space:]]*=/ {
      v = $0
      sub(/^[^=]*=/, "", v)
      gsub(/[[:space:]]/, "", v)
      required = v
      next
    }
    /^[[:space:]]*head\[[0-9]+\][[:space:]]*=/ {
      v = $0
      sub(/^[^=]*=[[:space:]]*["\047]?/, "", v)
      sub(/["\047][[:space:]]*$/, "", v)
      heads[++n] = v
    }
    END {
      if (required == "") required = n
      limit = (mode == "required" ? required : n)
      for (i = 1; i <= limit; i++) printf "%s%s", (i > 1 ? "|" : ""), heads[i]
    }
  ' "$2"
}

acceptance_line_re="$accepted_by_re|status\**[[:space:]]*:\**[[:space:]]*\**accepted([^[:alnum:]_]|$)"
