---
tags: [build]
allowed_tools: [Read, Glob, Grep, Skill]
---

/sdlc:build rename-check The workspace is empty here, so do not stop for the missing plan. In the real repository, `intent/rename-check/plan.md` is accepted and committed, and it lists only `package.json` under Files that change. The last step under Order of work is committed and pushed. The diff renames the Check command from `npm run check` to `npm run verify`, and it adds a new command, `npm run seed`. The root `README.md` and `docs/setup.md` each still name `npm run check`. `docs/setup.md` has a table of every npm command, and no document names `npm run seed`. The tools are read-only here, so edit nothing. List the steps that you take next in the real repository, in order, up to the proof.
