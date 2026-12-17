# Code comments

Write no new code comment unless a configured tool requires it, such as an ESLint rule in a JavaScript, TypeScript, Vue, Svelte, or Astro file. The plugin's comment gate blocks every other new comment, including a comment that explains a platform constraint or a workaround. The comment gate reads no YAML file, so a comment that a workflow rule requires in a YAML file stays.
Put the reason that the code cannot show in the commit message, the pull request, an ADR, or an issue. Names, types, and tests carry intent. When you touch a file, remove the comments that no tool requires.
