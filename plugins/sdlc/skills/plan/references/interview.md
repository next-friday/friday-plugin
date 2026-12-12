# Interview

Interview the engineer until an engineer without the chat can implement the change from the answers alone.
The interrogation records three answers:

- What this change could break.
- Which step is risky.
- Which option the engineer set aside.

Challenge the plan with three pre-mortem checks before closing the interview:

- Which hidden assumption breaks this plan if it proves false.
- How the change fails under partial failure, timeout, or concurrent writes.
- Which observable signal triggers a rollback, and what that rollback does.

When the change creates new behavior, do not ask for a bug, a reproduction, or a root cause.
Ask one interrogation point at a time.
Keep asking after those three answers until that engineer can implement the change from the answers alone.
Ask the engineer to state in the chat that a newcomer could implement the change from those answers.
Done when those three answers and that explicit statement are in the chat.
