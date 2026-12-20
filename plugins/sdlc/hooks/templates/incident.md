# incidents/<slug>.md

Path: `incidents/<slug>.md` at the repo root.
The incident commander writes this lessons file on the branch `<slug>`.
The first line names the incident record ID, or the incident name when no record system holds it.
The hook blocks a write whose first line has no name after `# Lessons: `.
The hook adds a heading the file leaves out.
Use these lines in this order.

```markdown
# Lessons: INC-123

## What happened

## Diagnosis

## Go and action

The lessons name the person who says go, the time of the go, and the action that runs.

## Result

## Follow-up
```
