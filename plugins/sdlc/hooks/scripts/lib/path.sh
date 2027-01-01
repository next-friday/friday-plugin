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

web_edit_step() {
  we_dir=$(existing_dir "$1") || return 0
  we_top=$(git -C "$we_dir" rev-parse --show-toplevel 2> /dev/null) && we_top=$(cd "$we_top" && pwd -P) || return 0
  we_rel="$(cd "$we_dir" && pwd -P)/$(existing_tail "$1")"
  we_rel=${we_rel#"$we_top"/}
  git -C "$we_top" cat-file -e "HEAD:$we_rel" 2> /dev/null || return 0
  we_branch=$(git -C "$we_top" symbolic-ref -q --short HEAD 2> /dev/null) || return 0
  we_repo=$(git -C "$we_top" remote get-url origin 2> /dev/null | sed -nE 's#^(git@github\.com:|ssh://git@github\.com/|https://([^@/]*@)?github\.com/)([^/]+/[^/]+)$#\3#p' | sed 's/\.git$//')
  [ -n "$we_repo" ] || return 0
  printf ' The person can make the change on the GitHub website, also from a phone: push the branch, and give this link with the exact line: https://github.com/%s/edit/%s/%s. After that commit, run `git pull --ff-only`.' "$we_repo" "$we_branch" "$we_rel"
}
