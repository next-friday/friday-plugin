<!--
Title: type(scope): description
Spec: https://www.conventionalcommits.org/en/v1.0.0/
feat is a feature. fix is a bug fix.
A breaking change adds a BREAKING CHANGE footer.
-->

## Summary

<!-- State what changed. State why. One fact per sentence. -->

## Type

<!-- Mark the type that matches the title. -->

- [ ] feat
- [ ] fix
- [ ] docs
- [ ] refactor
- [ ] test
- [ ] build
- [ ] perf
- [ ] style
- [ ] revert
- [ ] ci
- [ ] chore

## Breaking change

- [ ] None.
- [ ] Yes. The commit footer names what breaks and what the caller does instead.

## Issue

<!-- Closes #n, or none. -->

## Test plan

- [ ] `npm run typecheck` and `npm run build:cli` from the repository root.
- [ ] `sh plugins/sdlc/evals/check.sh` from the repository root.
- [ ] `node scripts/version.ts verify-bump --base origin/main` from the repository root. When the change touches a runtime plugin file, `node scripts/version.ts bump <patch|minor|major>` ran, and `CHANGELOG.md` has an entry.

<!-- Paste the last line of that run. -->

## Checklist

- [ ] The title is `type(scope): description`.
- [ ] These headings stay in this order.
- [ ] A docs change names each file it edits.

## Artifacts

<!-- Name each artifact and the person who accepted it, or write none. -->

- Intent: `intent/<slug>/intent.md`, with the person who accepted it.
- Spec: `intent/<slug>/spec.md`, with the person who accepted it, or `none`.
- Plan: `intent/<slug>/plan.md`, with the person who accepted it, or `none`.
- Record: the record ID from the spec or intent title, or `none`.

## Proof

<!-- Name the command from Proof in plan.md, or from spec.md for an intent or spec change. Give its exit code and its last line of output. Write `not run` when the command has not run. -->

## Risks

<!-- List each risk from Risks in plan.md, or from spec.md for an intent or spec change. Write `none` when the source names no risk. -->

## Known bugs

<!-- List each known bug that this pull request does not fix, or write `none`. An open bug that this pull request causes or exposes, or that is on the same screen or in the same flow, keeps the pull request a draft until the code owner accepts that bug. -->

## Review

<!-- Name the verifier that checked the change, or write `not run`. Name each skill the change applies, or write `none`. Link each evidence file the verifier saved. -->

## Next

<!-- Name the person who decides next. Name the command for the next step. -->
