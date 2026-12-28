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
