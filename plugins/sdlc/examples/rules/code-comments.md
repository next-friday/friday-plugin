# Code comments

Write no new code comment unless a configured tool requires it, such as an ESLint rule in a JavaScript, TypeScript, Vue, Svelte, or Astro file. The comment gate in `docs/hooks.md` blocks every other new comment, including a comment that explains a platform constraint or a workaround.
Put the reason that the code cannot show in the commit message, the pull request, an ADR, or an issue. Names, types, and tests carry intent. When you touch a file, remove the comments that no tool requires.
