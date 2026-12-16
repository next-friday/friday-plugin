#!/bin/sh
set -e

if [ -n "${CLAUDECODE:-}" ]; then
  echo "Run sdlc-accept.sh in your own terminal, not inside Claude Code." >&2
  exit 2
fi

no_push=no
while [ "$#" -gt 0 ]; do
  case "$1" in
    --no-push) no_push=yes; shift ;;
    -*) echo "Unknown option: $1" >&2; exit 1 ;;
    *) break ;;
  esac
done

kind="${1:-}"
extra="${2:-}"
case "$kind" in
  intent|spec|plan) ;;
  *)
    echo "Usage: sdlc-accept.sh [--no-push] <intent|spec|plan> [extra-approver]" >&2
    exit 1
    ;;
esac

top=$(git rev-parse --show-toplevel 2> /dev/null || true)
[ -n "$top" ] || { echo "Run sdlc-accept.sh inside a git repository." >&2; exit 1; }
cd "$top"

slug=$(git symbolic-ref --short HEAD 2> /dev/null || true)
[ -n "$slug" ] || { echo "HEAD is detached. Run git switch <slug> first." >&2; exit 1; }
case "$slug" in
  main|master|trunk|-*|*-|*[!a-z0-9-]*) echo "Switch to a flat lowercase <slug> change branch instead of $slug." >&2; exit 1 ;;
esac

approver="${SDLC_APPROVER:-}"
if [ -z "$approver" ] && command -v gh > /dev/null 2>&1; then
  approver=$(gh api user --jq .login 2> /dev/null || true)
fi
if [ -z "$approver" ]; then
  approver=$(git config user.name 2> /dev/null || true)
fi
ph_prefix='(tbd|tba|tbc|t[.]b[.]d|todo|fixme|n/a)([^a-z]|$)'
ph_exact='^(tbd|tba|tbc|t[.]b[.]d|t[.]b[.]a|todo|fixme|n/a|na|unknown|untitled|placeholder|xxx|pending|later|to be (determined|decided|confirmed)|-+|=+|~+|#+|[?]+|…|[.]+)$'
ph_accepted='none|nobody|x+'
trim() { printf '%s' "$1" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'; }
approver=$(trim "$approver")
extra=$(trim "$extra")
[ -n "$approver" ] || { echo "Set git config user.name, sign in with gh auth login, or export SDLC_APPROVER." >&2; exit 1; }
nl='
'
single_line() {
  case "$1" in *"$nl"*) return 1 ;; esac
  ! printf '%s' "$1" | grep -q '[[:cntrl:]]' && printf '%s' "$1" | grep -q '[[:alnum:]]'
}
single_line "$approver" || { echo "Provide a real single-line name in SDLC_APPROVER." >&2; exit 1; }
is_placeholder() {
  printf '%s' "$1" | grep -Eiq "^$ph_prefix|$ph_exact|^($ph_accepted)\$|^<[^>]+>\$"
}
if is_placeholder "$approver"; then
  echo "Set a real name in SDLC_APPROVER or git config user.name." >&2
  exit 1
fi
if [ -n "$extra" ]; then
  if is_placeholder "$extra" || ! single_line "$extra"; then
    echo "Provide a real single-line name for the second approver." >&2
    exit 1
  fi
  names="$approver and $extra"
else
  names="$approver"
fi

if [ "$no_push" = no ] && git remote get-url origin > /dev/null 2>&1; then
  if git ls-remote --exit-code --heads origin "$slug" > /dev/null 2>&1; then
    git pull --ff-only origin -- "$slug"
  fi
fi

file="intent/$slug/$kind.md"
[ -f "$file" ] || { echo "Missing file: $file" >&2; exit 1; }

orig=$(mktemp)
trap 'rm -f "$orig"' EXIT
cp "$file" "$orig"

if [ "$kind" = intent ] || [ "$kind" = spec ]; then
  PREFIX="Author:"
  [ "$kind" = spec ] && PREFIX="From:"
  grep -Eq "^$PREFIX" "$file" || { echo "$file is missing its $PREFIX status line." >&2; exit 1; }
  if grep -Eqi "^$PREFIX.*Status:[[:space:]]*closed" "$file"; then
    echo "Cannot accept $file because its status is closed." >&2
    exit 1
  fi
  NAMES="$names" PREFIX="$PREFIX" perl -0777 -i -pe '
    my $p = quotemeta($ENV{PREFIX});
    my $n = $ENV{NAMES};
    s/^($p[^\n]*?)Status:\s*[^\n]+/$1Status: accepted by $n./m or die "Missing Status on $ENV{PREFIX} line\n";
  ' "$file"
  short_slug=$(printf '%s' "$slug" | tr 'A-Z' 'a-z' | sed -E 's/[^a-z0-9._-]/-/g' | cut -c1-30 | sed 's/-*$//')
  msg="docs($kind): accept $short_slug"
else
  NAMES="$names" perl -0777 -i -pe '
    use POSIX qw(strftime);
    use Time::Local qw(timegm);
    my $n = $ENV{NAMES};
    my $ts = strftime("%Y-%m-%d %H:%M", gmtime(time));
    if (/^Accepted by:[^\n]*\bon\s+(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2})\./m) {
      my $old = sprintf("%04d-%02d-%02d %02d:%02d", $1, $2, $3, $4, $5);
      if ($old ge $ts) {
        my $epoch = timegm(0, $5, $4, $3, $2 - 1, $1) + 60;
        $ts = strftime("%Y-%m-%d %H:%M", gmtime($epoch));
      }
      s/^Accepted by:[^\n]*/Accepted by: $n on $ts./m;
    } elsif (/^Accepted by:/m) {
      s/^Accepted by:[^\n]*/Accepted by: $n on $ts./m;
    } else {
      s/\s*\z/\n\nAccepted by: $n on $ts.\n/;
    }
  ' "$file"
  msg="docs(plan): accept plan"
fi

if ! { git add -- "$file" && git commit -m "$msg" -- "$file"; }; then
  cp "$orig" "$file"
  git reset -q HEAD -- "$file" > /dev/null 2>&1 || true
  echo "The commit failed. $file is restored to its earlier text." >&2
  exit 1
fi

if [ "$no_push" = no ] && git remote get-url origin > /dev/null 2>&1; then
  git push -u origin -- "$slug"
fi
