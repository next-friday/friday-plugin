# Ask

Ask one question at a time.
Use the question UI for that question.
In Claude Code, call `AskUserQuestion` with one item in `questions`.
In other editors, ask the same single question directly in chat with numbered choices.
That item has `question`, `header`, `options`, and `multiSelect`.
`header` is at most 12 characters.
`options` has 2 to 4 items.
Each item has a `label` and a `description`.
`multiSelect` is false.
When the command names the choices, those choices are the labels.
The person can type their own answer in Other.
Wait until the answer is in the chat.
The message holds that question and nothing else.

Before the question, the agent does every step that it can do itself.
The agent reads the files, runs the checks, and reads the results first.
The person decides, and the agent does the work.
When a hook blocks an action, the agent does not work around the hook.
The question states the one decision, with the full command, file, or text ready to copy.
When the person must run a script, the agent writes the whole script in one block, with the output that shows it worked.
