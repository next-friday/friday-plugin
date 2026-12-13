# Pull request body

The command that opens the pull request writes the body.
A repository template wins: when the repository has a pull request template, keep that template's headings and order, and put the facts below under the closest heading.
Use the shape below only when the repository has no pull request template.
Use these headings in this order, and keep every heading even when its text is `none`.
The title is `type(scope): subject`. The type is one of the types in the commit header list in `docs/hooks.md`.
Write one fact in each sentence. Name the actor.

## Summary

State what changed and why.

## Type

Name the type and the lower-case scope from the commit header.

## Breaking change

State the breaking change, or write `none`.

## Issue

Name the record ID from the intent or spec title, or write `none`.

## Test plan

Name the command that proves the change and the result it shows.

## Checklist

List each check that the author completed, one per line, or write `none`.

## Artifacts

- Intent: `intent/<slug>/intent.md`, with the name of the person who accepted it, or `none`.
- Spec: `intent/<slug>/spec.md`, with the name of the person who accepted it, or `none`.
- Plan: `intent/<slug>/plan.md`, with the name of the person who accepted it, or `none`.
- Incident: `incidents/<slug>.md` for an incident fix, or `none`.
- Record: the record ID from the spec or intent title, or `none`.

## Proof

Name the command from the Proof section of `plan.md` for a change with a plan.
For an intent or spec pull request, take the proof from `spec.md`.
Give its exit code and its last line of output.
Write `not run` when the command has not run.

## Risks

List each risk from the Risks section of `plan.md` for a change with a plan.
For an intent or spec pull request, list each risk from `spec.md`.
Write `none` when the source names no risk.

## Review

Name the verifier that checked the change, or write `not run`.
Name each skill that the change applies, or write `none`.

## Next

Name the person who decides next.
Name the command for the next step.

For a pull request from `/sdlc:authorize`, use this incident variant with the same headings.

```markdown
## Summary

State what the incident was and what the fix does.

## Type

Name the type and the lower-case scope from the commit header.

## Breaking change

State the breaking change, or write `none`.

## Issue

Name the record ID from `incidents/<slug>.md`, or write `none`.

## Test plan

Name the command that proves the fix and the result it shows.

## Checklist

List each check that the author completed, one per line, or write `none`.

## Artifacts

- Intent: `none`.
- Spec: `none`.
- Plan: `none`.
- Incident: `incidents/<slug>.md`, with the name of the person who authorized the action.
- Record: the record ID from the incident file, or `none`.

## Proof

Name the command that proves the fix and its result.
Write `not run` when the command has not run.

## Risks

List each risk from `incidents/<slug>.md`.
Write `none` when that file names no risk.

## Review

Name the verifier that checked the change, or write `not run`.
Name each skill that the change applies, or write `none`.

## Next

Name the person who decides next.
Name the command for the next step.
```
