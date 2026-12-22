---
tags: [plan]
allowed_tools: [Read, Glob, Grep, Skill]
---

/sdlc:plan claim-status The workspace is empty here, so do not stop for the missing files or the missing shell. In the real repository, `intent.md` and `spec.md` are merged. The spec adds `GET /claims/{id}/status` in `api/routes/status.py` behind the existing auth. The endpoint reads the claims-core API, which allows 50 requests per second, and caches each status for 60 seconds with the existing `api/cache/redis.py`. When claims-core returns 429, the endpoint returns the last cached status. `web/StatusPanel.tsx` shows the result. The tests are `tests/test_status.py` and `web/StatusPanel.test.tsx`, and `make test` runs both. The spec leaves no decision open. I am the engineer. Continue from the interview.
