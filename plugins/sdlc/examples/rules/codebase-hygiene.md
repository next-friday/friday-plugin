# Codebase hygiene

Change existing code to meet a requirement before you add new code. Git holds the history.

- **Single source of truth.** Each fact has one owning declaration. Reuse that declaration.
- **Live code only.** Delete code that the current behavior does not run.
- **History in git.** Keep one current version of each prompt, instruction, and behavior, with no version constant and no versioned copy.
- **Log statements.** Add a log statement only for an event that no current log statement records. Keep log output files out of commits.
- **Minimal changes.** Change only what the current behavior requires.
- **Replace in place.** Delete or overwrite the old code in the same change that adds its replacement.

_Completion criterion_: The diff changes or deletes current code when that meets the requirement. New code exists only when no current code can be changed to do the job. History stays in git.
