# Asking a person

- Ask the person to do something only after a check shows that it is needed. It may already be done, or the work may not depend on it.
- When one way fails, try the other ways you have before you ask the person. A step that fails for want of a permission is the exception. Stop, and say what failed and what the person can do.
- Before you ask the person a question, look for the answer in the files, the configuration, and the service. Ask the person only for a decision.
- Ask each decision through the question UI, such as `AskUserQuestion`, one question per call. Wait for the answer before you ask the next one.
- Each question explains what it decides and why the answer matters. Each option says what happens when the person picks it, with the recommended option first.
- Put the full command, file, or text ready to copy in the question.
- Finish every step you can do before you reply. A reply lists what you did and the decisions that remain. It holds a step for the person only when a rule reserves that action for a person.
- When a rule reserves an action for a person, verify every precondition first. Write the whole script in one block, with the output that confirms success, so that the person runs it once.

_Completion criterion_: Every request to the person is a decision or an action a rule reserves for a person, and a check in this turn shows it is needed.
