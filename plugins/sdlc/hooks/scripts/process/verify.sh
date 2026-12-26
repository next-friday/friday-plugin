#!/bin/bash
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/config.sh"
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/check-command.sh"

top=$(git rev-parse --show-toplevel) || exit 1
check=$(check_command "$top")
if [ -z "$check" ]; then
  echo "No committed CLAUDE.md or AGENTS.md has a '- Check:' line, so no push waits for a check."
  exit 0
fi
dirty=$(git -C "$top" status --porcelain --untracked-files=all)
if [ -n "$dirty" ]; then
  {
    echo "Commit the files of this change. Stash the rest with git stash push --include-untracked -- <path>, run this again, then run git stash pop. These files are in the way:"
    echo "$dirty"
  } >&2
  exit 1
fi
record="$(git -C "$top" rev-parse --absolute-git-dir)/sdlc-verified"
tree=$(git -C "$top" rev-parse 'HEAD^{tree}') || exit 1
if grep -qx "$tree" "$record" 2> /dev/null; then
  echo "A pass is already recorded for this tree, so Check does not run again. Push now."
  exit 0
fi
for passed in $(tail -n 20 "$record" 2> /dev/null); do
  if git -C "$top" diff --quiet --no-ext-diff --ignore-submodules=none "$passed" "$tree" -- . ':(exclude)intent' ':(exclude)incidents' 2> /dev/null; then
    echo "$tree" >> "$record" || exit 1
    echo "Only files under intent/ or incidents/ changed after a recorded pass, so Check does not run again. Push now."
    exit 0
  fi
done
head=$(git -C "$top" rev-parse HEAD) || exit 1
echo "Running the Check command: $check"
if ! (cd "$top" && bash -c "$check"); then
  echo "The Check command failed, so no pass is recorded. Fix the code, commit, and run this again. When the check also fails without your change, stop and tell the person. That person decides to fix it first or to push from their own terminal." >&2
  exit 1
fi
if [ "$(git -C "$top" rev-parse HEAD)" != "$head" ] || ! git -C "$top" diff --quiet HEAD --; then
  echo "The Check command changed tracked files. Commit them and run this again." >&2
  exit 1
fi
git -C "$top" rev-parse 'HEAD^{tree}' >> "$record" || exit 1
echo "Recorded a pass for this commit. Push now."
