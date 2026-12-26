# Cost of runs

These rules cover every command, test, review, subagent, and background run, and every service and provider.

- A call with an API key that costs money is a payment. Before the first call, the agent names the key, where the key comes from, what the run is for, the number of calls, and the highest cost, and waits for a yes.
- An accepted `plan.md` that states those facts is the yes. The yes covers that amount only. Before a run that goes over it, the agent asks again.
- When the agent does not know the cost, it says so and does not run.
- Access to a key is not permission to spend with it. A test uses its own key with its own limit. The agent never uses the key of a deployed environment for a test, unless the person says yes to that key.
- After each paid run, the agent checks the amount used and stops at the agreed limit. The runs of a subagent and of a background shell count toward the same limit. The agent reports the total at the end.
- Before the agent runs a thing again, something that the run checks has changed. A timeout or a runner error gets one rerun.
- After a fix, the agent runs the cases that failed and the cases that the fix affects. It runs the full set one time, at the end.
- When saved results can answer the question, the agent reads them and makes no new call.
- A workflow that the repository already runs on a pull request needs no new yes. The agent groups its commits into one push, because each push starts every workflow again.
