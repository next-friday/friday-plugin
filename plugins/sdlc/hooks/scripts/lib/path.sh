walk_up_dir() {
  wd=$(dirname "$1")
  wd_tail=${1##*/}
  while [ ! -d "$wd" ]; do
    wd_tail="${wd##*/}/$wd_tail"
    wd_next=$(dirname "$wd")
    [ "$wd_next" = "$wd" ] && return 1
    wd=$wd_next
  done
  printf '%s\n%s\n' "$wd" "$wd_tail"
}

existing_dir() {
  ed_pair=$(walk_up_dir "$1") || return 1
  printf '%s\n' "$ed_pair" | sed -n '1p'
}

existing_tail() {
  ed_pair=$(walk_up_dir "$1") || return 1
  printf '%s\n' "$ed_pair" | sed -n '2p'
}

repo_root() {
  root_dir=$(existing_dir "$1") || return 1
  root_top=$(git -C "$root_dir" rev-parse --show-toplevel 2> /dev/null) || return 1
  root_top=$(cd "$root_top" && pwd -P) || return 1
  dir=$root_dir
  top=$root_top
}
