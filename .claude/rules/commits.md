# Commits

Use [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/) (`type(scope): subject`, matching `@next-friday/commitlint-config-friday`, enforced by the commit hook):

- **Types:** `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, `wip`.
- **Format:** The scope is required and lowercase. The subject is lowercase, in the present tense, and 50 characters or fewer, with no trailing period. The header has no `!`. A breaking change uses a `BREAKING CHANGE:` footer.

## Feature or fix

Decide this before you write the header and before you run `node scripts/version.ts bump`.
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) defines a bug fix as an internal change that fixes incorrect behavior.
A change that gives the plugin something it did not do before is a feature, also when a complaint or a bug report starts it.
A new command, skill, subagent, hook block, hook question, screen, or key that a repository sets in `sdlc.yml` is a feature.
A change that makes an existing hook match the right commands is a fix. A file under `plugins/sdlc/hooks/config/` is internal.
A feature takes `feat`, an `Added` entry in `CHANGELOG.md`, and `bump minor`.
When one pull request holds a feature and a fix, the title takes `feat` and the version takes `bump minor`.

| Artifact or action | Header |
| --- | --- |
| Intent / spec / plan | `docs(intent\|spec\|plan): add\|close <slug>` |
| Guide / incident / triage | `docs(guide): <subject>`, `docs(incident): add lessons`, `chore(triage): log <metric> finding` |
| Bands / policy / agents / sdlc | `chore(bands\|policy): <subject>`, `chore(agents): add <name> subagent`, `chore(sdlc): declare deploy path` |
| Evals | `chore(evals): record <date> run`, `chore(evals): add scorer and workflow`, `test(evals): add <n> cases`, `test(evals): add incident case <slug>`, `test(evals): add review case <slug>` |
| Bugfix TDD | `test(<scope>): <subject>` (failing test first), then `fix(<scope>): <subject>` |
