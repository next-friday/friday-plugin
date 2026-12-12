# Commits

Use [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/) (`type(scope): subject`, matching `@next-friday/commitlint-config-friday`, enforced by the commit hook):

- **Types:** `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`, `wip`.
- **Format:** required lowercase scope; lowercase present-tense subject <= 50 chars; no trailing period; no `!` in header (use `BREAKING CHANGE:` footer).

| Artifact or action | Header |
| --- | --- |
| Intent / spec / plan | `docs(intent\|spec\|plan): add\|accept\|close <slug>` (`docs(plan): accept plan`) |
| Guide / incident / triage | `docs(guide): <subject>`, `docs(incident): add lessons`, `chore(triage): log <metric> finding` |
| Bands / policy / agents / sdlc | `chore(bands\|policy): <subject>`, `chore(agents): add <name> subagent`, `chore(sdlc): declare deploy path` |
| Evals | `chore(evals): record <date> run`, `chore(evals): add scorer and workflow`, `test(evals): add <n> cases`, `test(evals): add incident case <slug>`, `test(evals): add review case <slug>` |
| Bugfix TDD | `test(<scope>): <subject>` (failing test first), then `fix(<scope>): <subject>` |
