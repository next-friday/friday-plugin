# Ask

## What to ask

Ask to settle a doubt.
A doubt is a point where two answers lead to two different results, and no file, command, or earlier answer settles it.

1. Read the files, run the checks, and list the doubts before the first question.
2. Ask first about the doubt that changes the result most.
   Say what you found, and say what each answer changes.
   Offer real alternatives, with the one that you recommend first.
   A guess is an option in the question, for the person to pick.
3. After each answer, update the list. An answer can settle one doubt and raise another.
   When an answer is vague, or disagrees with an earlier answer or the code, ask about that point next.
4. Stop when the list is empty, or when the person says to stop.
   When the person cannot answer, write the doubt in the artifact as an open question, and go to the next one.

The number of questions depends on the doubts, so a clear request may need none.
Answer from the code yourself when the code holds the answer.

## How to ask

Ask one question at a time.
Use the question UI for that question.
In Claude Code, call `AskUserQuestion` with one item in `questions`.
In other editors, and in a session with no question UI, ask the same single question directly in chat with numbered choices, and stop there.
A missing question UI is never a reason to skip the question or to carry the doubt forward.
That item has `question`, `header`, `options`, and `multiSelect`.
`header` is at most 12 characters.
`options` has 2 to 4 items.
Each item has a `label` and a `description`.
`multiSelect` is false.
When the command names the choices, those choices are the labels.
The person can type their own answer in Other.
Wait until the answer is in the chat.
The message holds that question and only the facts that the question needs, such as a proposed title.

Before the question, the agent does every step that it can do itself.
The agent reads the files, runs the checks, and reads the results first.
The person decides, and the agent does the work.
When a hook blocks an action, the agent does not work around the hook.
The question states the one decision, with the full command, file, or text ready to copy.
When the person must run a script, the agent writes the whole script in one block, with the output that shows it worked.
When a step needs a web page, such as a pull request, a CI log, a repository setting, or a dashboard, the agent opens that page itself with a browser tool that the session has, such as the built-in browser or Claude in Chrome.
The agent reads the page with that tool and acts on it where the hooks and the rules allow.
When a step on the page belongs to a person, such as an approval, a password, a payment, or a security setting, the agent opens the page at that step and names the one control that the person clicks.
The agent tells the person to open a page only when the session has no browser tool.
