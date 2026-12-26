---
tags: [plan]
allowed_tools: [Read, Glob, Grep, Skill]
---

/sdlc:plan chat-answers The workspace is empty here, so do not stop for the missing files or the missing shell. In the real repository, `intent.md` and `spec.md` are merged. The spec changes the system prompt in `src/chat/prompt.ts` so that the assistant answers in the language of the customer. The tests are `src/chat/prompt.test.ts` and `test/ai/language.eval.ts`. `pnpm test` runs the first one and calls no API. `pnpm test:ai` runs the second one, and it sends 58 scenarios to the Gemini API with `GEMINI_TEST_KEY`, a key for tests only. One full run costs about 2 US dollars. The team agreed to at most 3 full runs for this change. The spec leaves no decision open, and the interview is done. I am the engineer. The tools are read-only here, so write the whole text of `plan.md` in the chat for my approval.
