#!/bin/sh
. "$(CDPATH= cd "$(dirname "$0")/.." && pwd)/lib/read-write.sh"
RW_ONLY_BASE='review.md'
read_write_begin
[ "$lbase" = review.md ] || exit 0
repo_root "$path" || exit 0
[ "$top" = "$dir" ] || exit 0
read_write_finish rebuild-review.awk
