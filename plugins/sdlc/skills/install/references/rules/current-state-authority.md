# Current state authority

For implementation decisions, use this order:

1. Explicit current user requirements
2. The accepted intent, spec, and plan in `intent/<branch>/`
3. Project instructions on the affected path
4. Current working tree
5. Tests, contracts, schemas, and configuration
6. Runtime behavior and logs
7. Official upstream documentation
8. Git history as evidence of what changed and why

When a user requirement departs from the accepted plan, update `plan.md` in the same commit as the change.

Treat code that is absent from the working tree as deleted on purpose. Restore it only when the user names that historical implementation, then verify it against current requirements.

Identify the owning project before investigating. Apply the more specific convention inside its scope.

_Completion criterion_: The change matches current requirements, the accepted plan, and the working tree. Historical code appears only when the user named it.
