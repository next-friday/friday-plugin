# Platform and library first

Meet a need with the first option that covers it:

1. Nothing. Skip a need that no current requirement asks for, and say so in the pull request.
2. Code that already exists in this repository. Reuse it.
3. The language's standard library.
4. A built-in feature of the framework or platform.
5. A dependency that the repository already installs. Add no new dependency for what a few lines do.
6. A maintained library or an official template.
7. Custom code. State in the pull request why the earlier options fall short.

Write no interface with one implementation, no factory for one product, and no setting for a value that never changes.
Fix a bug in the shared function that every caller uses, not in the one caller that the report names.
