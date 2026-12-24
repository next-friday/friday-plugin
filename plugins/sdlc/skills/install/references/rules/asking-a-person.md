# Asking a person

- Ask the person to do something only after a check shows that it is needed. It may already be done, or the work may not depend on it.
- When one way fails, try the other ways you have before you ask the person. A step that fails for want of a permission is the exception. Stop, and say what failed and what the person can do.
- Before you ask the person a question, look for the answer in the files, the configuration, and the service. Ask the person for a decision, or for a fact that only the person knows, such as who needs a feature.
- Ask each decision through the question UI, such as `AskUserQuestion`, one question per call. Wait for the answer before you ask the next one.
- Each question explains what it decides and why the answer matters. Each option says what happens when the person picks it, with the recommended option first.
- Put the full command, file, or text ready to copy in the question.
- Finish every step you can do before you reply. A reply holds a step for the person only when a rule reserves that action for a person.
- When a reply ends a turn of work, or answers what to do next, its first sentence says who acts now, in the active voice. When the person acts, write `You need to <one action, with the control to click>: <link>`. When the person does not act, write `You do not need to do anything now. <Who> <does what>. I will tell you when I need you.` That is then the whole reply. Do not list later steps, such as a merge that waits for a check.
- Write the whole reply in the language that the person writes, with words that are natural in that language. Use literal words, with no metaphor, idiom, or label before the sentence. Keep commands, paths, links, button labels, and each exact line that a command asks for as they are.
- When a test did not run, or a risk or a known bug is open, the first sentence asks the person to decide about it, and names it. It does not ask for an approval or a merge. Then give two or three options, state what happens after each one, and say which one you recommend and why.
- Say that another person acts only when that person already has the request. Otherwise request the review on the pull request yourself, or give the person the message to send. When you ask for an approval, say who merges. The product owner merges an intent or a spec, and the code owner merges code.
- Below the first sentence, report only a fact that changes what the person does or decides, such as a failure, a risk, a known bug, or a check that did not run. Report a result only when you saw it. The pull request body holds the rest. One reply holds one topic and asks for one action.
- When a rule reserves an action for a person, verify every precondition first, such as the folder, the branch, installed dependencies like `node_modules`, and each tool the script calls. Run every part that has no side effect, such as a read or a `--dry-run`, and fix what fails. Then write the whole script in one block, with the output that confirms success, so that the person runs it once.
- A block does not end the work. Prepare the person's step so that the person only decides: open the page at that step with a browser tool and name the one control the person clicks, or give the one tested script.
- When the person told you to finish without questions, pick the recommended option for a choice that can be undone, do it, and name the choice in the reply. A force push, a deletion, a merge, a production deploy, and a payment are not such choices.

_Completion criterion_: Every request to the person is a decision, a fact that only the person knows, or an action that a rule reserves for a person, and a check in this turn shows it is needed now.
