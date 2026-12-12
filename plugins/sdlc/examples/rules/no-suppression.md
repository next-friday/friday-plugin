# No suppression

Fix what a linter, type checker, or scanner reports, including the replacement it suggests.

Record an accepted risk only in the central ignore or configuration file that the tool documents, with an owner and a reason. Examples: `.github/zizmor.yml` for zizmor, `osv-scanner.toml` for OSV-Scanner, `.gitleaksignore` for gitleaks, `.trivyignore` for Trivy, and `.hadolint.yaml` for hadolint. Create the file or key when the first accepted risk needs it. Keep suppressions out of the source lines.

When a finding looks wrong, stop and cite the tool's documentation to the user. Report a finding as fixed only when the tool passes, with any accepted risk in that central file.
