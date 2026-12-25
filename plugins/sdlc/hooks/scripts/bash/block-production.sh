#!/bin/bash
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/shell-command.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/release-approval.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/sdlc-targets.sh"
input=$(cat)
shell_command_read "$input"
[ -n "$cmd" ] || exit 0
shell_prime_cache
text=$(shell_strip_messages "$cmd")
safe_cmd=$(printf '%s' "$cmd" | sed -E 's#://[^/@ ]+@#://***@#g')
if shell_self_auth "$text"; then
  { echo "The sdlc plugin hook blocked this command: $safe_cmd"; echo "Problem: The command invokes a human-only approval or grant command (accept or grant)."; echo "Fix: Ask the person to run the accept or grant command in their own terminal. To read the grants, run \`grant status\` as the whole command."; echo "Retry: Stop now. Show this message to the release manager or the engineer."; } >&2
  exit 2
fi
grant_fix="The release manager runs \`npx github:next-friday/friday-plugin grant release <sha>\` in their own terminal for the commit that ships, then you run the deploy again. One grant covers one commit."
ask() {
  shell_ask "$(printf 'The sdlc plugin hook asks before this production deploy: %s\nProblem: %s\nFix: %s' "$safe_cmd" "$1" "${2:-$grant_fix}")"
  exit 0
}

ro_first="cd|pushd|$(hook_config_value read-only-verbs.txt first)"
ro_reads=$(hook_config_value read-only-verbs.txt reads)
ro_runs=$(hook_config_value read-only-verbs.txt runs)
sorted=$(shell_segments "$text" | RO_FIRST="$ro_first" RO_READS="$ro_reads" RO_RUNS="$ro_runs" perl -ne '
  tr/\x27"\\//d;
  s/\s+/ /g;
  s/^ | $//g;
  next if $_ eq "";
  my ($first) = split / /, $_, 2;
  $first =~ s{.*/}{};
  next if $first =~ /^(?:$ENV{RO_FIRST})$/i;
  my $kind = /$ENV{RO_READS}/ && !/$ENV{RO_RUNS}/ ? "read" : "run";
  print "$kind ", lc, "\n";
')
live=$(printf '%s\n' "$sorted" | sed -E 's/^(read|run) //')
runs=$(printf '%s\n' "$sorted" | sed -n 's/^run //p')
[ -n "$runs" ] || exit 0
runs_workflow=no
printf '%s' "$runs" | grep -Eq '(^|[^a-z0-9_.-])gh( .*)? workflow run( |$)|/actions/workflows/[^ ]+/dispatches' && runs_workflow=yes

hit=no
while IFS= read -r sdlc_dir; do
  [ "$hit" = no ] || break
  sdlc_top=$(git -C "$sdlc_dir" rev-parse --show-toplevel 2> /dev/null) || continue
  sdlc_decl=
  git -C "$sdlc_top" cat-file -e HEAD:sdlc.yml 2> /dev/null && sdlc_decl=$(git -C "$sdlc_top" show HEAD:sdlc.yml 2> /dev/null | sdlc_extract "$sdlc_top" workflow:)
  [ -f "$sdlc_top/sdlc.yml" ] && sdlc_decl="$sdlc_decl
$(sdlc_extract "$sdlc_top" workflow: < "$sdlc_top/sdlc.yml")"
  while IFS= read -r declared; do
    [ "$declared" = SDLC_PARSE_ERROR ] && printf '%s' "$runs" | grep -Eq 'deploy|release|prod' && ask "The hook could not read sdlc.yml, so it cannot tell whether this command deploys to production." "Ask the engineer to correct sdlc.yml."
    declared=$(printf '%s' "$declared" | tr 'A-Z' 'a-z' | tr -d "'\"\\\\" | tr -s '[:space:]' ' ' | sed -E 's/^ +//; s/ +$//')
    [ -n "$declared" ] && [ "$declared" != sdlc_parse_error ] || continue
    case "$declared" in
      workflow:*)
        [ "$runs_workflow" = yes ] || continue
        declared=${declared#workflow:}
        [ -n "$declared" ] || continue
        ;;
    esac
    if printf '%s' "$runs" | SDLC_DECLARED="$declared" perl -0777 -ne 'exit(/(?:^|[^a-z0-9_.-])\Q$ENV{SDLC_DECLARED}\E(?:(?![a-z0-9_.\/-])|(?=\/dispatches))/ ? 0 : 1)'; then
      hit=yes
      break
    fi
  done << EOF
$sdlc_decl
EOF
done << EOF
$(shell_dirs "$cmd" "${cwd:-.}")
EOF
[ "$hit" = yes ] || exit 0

dir=$cwd
seg_cd='^ *(cd|pushd)( +-[A-Za-z]+)* +([^ ]+) *$'
while IFS= read -r seg; do
  [[ $seg =~ $seg_cd ]] && dir=$(shell_resolve_dir "${BASH_REMATCH[3]}" "$dir")
done << EOF
$(shell_segments "$text")
EOF
shell_invocations '(checkout|switch|reset|rebase|pull|merge|am|cherry-pick|revert|restore|commit|update-ref|stash|apply)' "$text"
[ "$(printf '%s' "$live" | grep -c .)" -le 1 ] && [ "${#inv_args[@]}" -eq 0 ] || ask "The command runs other steps with the production deploy, so one release grant cannot name what ships." "Run the other steps first. Then run the deploy as a command on its own."
head=$(git -C "$dir" rev-parse HEAD 2> /dev/null | tr 'A-F' 'a-f')
approval=$(release_approval "$dir")
[ -n "$approval" ] || ask "The command runs the production deploy that sdlc.yml declares, and no release grant or RELEASE_APPROVAL names a commit."
[ -n "$head" ] || ask "The deploy does not run in a git repository, so the hook cannot match the release grant to a commit." "Run the deploy from the repository of the release."
[ -z "$(git -C "$dir" status --porcelain 2> /dev/null)" ] || ask "The working tree has changes that commit $head does not hold, so the deploy can ship content the release manager did not approve." "Commit the changes. $grant_fix"
case "$approval" in
  *[!0-9a-f]*) ;;
  ???????*) case "$head" in "$approval"*) exit 0 ;; esac ;;
esac
ask "The release grant names $approval, and the commit being released is $head."
