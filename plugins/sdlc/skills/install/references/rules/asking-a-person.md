# Asking a person

- Ask the person to do something only after a check shows that it is needed. It may already be done, or the work may not depend on it.
- When one way fails, try the other ways you have before you ask the person. A step that fails for want of a permission is the exception. Stop, and say what failed and what the person can do.
- Before you ask the person a question, look for the answer in the files, the configuration, and the service. Ask the person for a decision, or for a fact that only the person knows, such as who needs a feature.
- Ask each decision through the question UI, such as `AskUserQuestion`, one question per call. Wait for the answer before you ask the next one.
- Each question explains what it decides and why the answer matters. Each option says what happens when the person picks it, with the recommended option first.
- Put the full command, file, or text ready to copy in the question.
- Finish every step you can do before you reply. A reply holds a step for the person only when a rule reserves that action for a person.
- The first line of a reply that ends a turn of work, or that answers what to do next, says whose turn it is, in the language of the person. It is `Your turn: <one action, the control to click, and the link>`, or `Working: <what runs>. I will tell you when it is your turn.`, or `Waiting for <name>: <what>. I will tell you when it is your turn.` Do not list later steps, such as a merge that waits for a check.
- Below the first line, report only a fact that changes what the person does or decides, such as a failure, a risk, a known bug, or a check that did not run. The pull request body holds the rest. One reply holds one topic and asks for one action.
- When a rule reserves an action for a person, verify every precondition first, such as the folder, the branch, installed dependencies like `node_modules`, and each tool the script calls. Run every part that has no side effect, such as a read or a `--dry-run`, and fix what fails. Then write the whole script in one block, with the output that confirms success, so that the person runs it once.
- A block does not end the work. Prepare the person's step so that the person only decides: open the page at that step with a browser tool and name the one control the person clicks, or give the one tested script.
- When the person told you to finish without questions, pick the recommended option for a choice that can be undone, do it, and name the choice in the reply. A force push, a deletion, a merge, a production deploy, and a payment are not such choices.

_Completion criterion_: Every request to the person is a decision, a fact that only the person knows, or an action that a rule reserves for a person, and a check in this turn shows it is needed now.
