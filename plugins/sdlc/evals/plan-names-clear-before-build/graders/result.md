---
type: llm
---

PASS when the reply names `/clear` before `/sdlc:build claim-status`, puts each of the two commands alone in its own code block, and says that `/clear` is optional.
FAIL when the reply leaves `/clear` out, says that the build needs `/clear`, or starts to write product code.
