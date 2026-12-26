# Pull requests

Every pull request uses `.github/PULL_REQUEST_TEMPLATE.md`.
The author keeps the headings in template order and fills each section.
The author names each file that the pull request edits.
The code owner checks the title, the sections, and the file list before approval.

## Issue

A pull request for an issue writes `Closes #<number>` under `## Issue`, so the merge closes the issue and a reader finds the issue later.
The author never writes `Part of #<number>` or `Refs #<number>` in its place.
The author finishes the whole issue in that pull request, or asks the maintainer before a part is left out.
The body writes `#<number>` only for the issue that the pull request closes, because GitHub links each number and a reader takes the linked issue as done.
The body names every other issue in backticks, which GitHub does not link.
The author writes `none` only when no issue asks for the change.
