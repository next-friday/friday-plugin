# Interview

Interview the engineer until an engineer without the chat can implement the change from the plan alone.

1. Read the code that the change touches, its callers, and its tests. Draft the plan before the first question.
2. Answer these three questions yourself from the code, and show the answers with the draft:
   - What could this change break?
   - Which step is most risky?
   - Which other options did you choose not to take, and why?
   The engineer corrects these answers. You know the draft, so the engineer does not write them for you.
3. Ask the engineer about each decision that the spec and the code leave open, as `ask.md` says.
   Examples are which of two existing patterns to follow, how old data or an old caller keeps working, and which proof is enough.
   When the change creates new behavior, do not ask for a bug, a reproduction, or a root cause.
4. Update the draft after each answer, and look for a new open decision.

Done when no open decision can change the plan, the draft holds the three answers, and the plan names each file and step that a newcomer needs.
