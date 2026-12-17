---
name: policy
description: Writes one skill from a policy owner's source and stops for that owner to sign it off.
argument-hint: "<policy-topic>"
disable-model-invocation: true
---

Write one skill from the policy owner's source.
The policy owner signs off the change.
This command writes that `SKILL.md`, and one `REVIEW.md` line when the policy must always hold.

Write every artifact in English.
Put one fact in each sentence.
Use the present tense.
Name the actor.
Before you ask a person, read `${CLAUDE_PLUGIN_ROOT}/references/ask.md` and follow it.
When `${CLAUDE_PLUGIN_ROOT}` is not set, ask one question at a time, wait for the answer, finish every check you can first, and never work around a gate.
When the source is in another language, write the steps in English.

Use one folder for one policy.
In a product repo the folder is `.claude/skills/<name>/`.
In a plugin the folder is `skills/<name>/`.
`<name>` is lowercase words joined by single hyphens.
`name` matches the folder.
The description names the job.
It names when to run the skill.
The body is one heading, then numbered steps from the source.
A last line may name a command the source already names.
The skill stays model-invoked, so the description is the trigger.
The hook rewrites `.claude/skills/<name>/SKILL.md` to the shape below, in English.
The hook checks `.claude/skills/` only, so a plugin skill gets no hook check.
Put facts that apply only to this repo in `CLAUDE.md` or `AGENTS.md`, whichever exists at the root.

```markdown
---
name: <name>
description: <what the skill does>. Use whenever <the task>.
owner: <policy owner>
---
# <name>

When you <the task>:

1. <step from the source>
```

1. Name one policy that teams enforce inconsistently today.
   Name the owner and the source.
   When the source is missing, stop and ask the owner for the source.
   Done when the policy, the owner, and the source are named, or you have stopped and asked.
2. Write `SKILL.md` from that source, in the shape above.
   Before you write it, run `git branch --show-current`.
   When that branch holds `intent/<slug>/` files, the change does not belong on it.
   Run `git switch <default-branch>` when the working tree is clean, and ask the engineer when it is not.
   Copy the source's steps in order.
   Done when `name` matches the folder, the description names the job and the trigger, and the steps are the source's steps.
3. Put the file at `.claude/skills/<name>/SKILL.md`.
   When the policy ships with a plugin, use `skills/<name>/` in that plugin.
   Done when the file is in one of those paths.
4. Ask the engineer to run the task in three wordings, each in a new session.
   Ask the engineer to confirm in the chat that the skill loads for each wording.
   Done when the engineer confirms the skill loads for each wording.
5. Ask the policy owner whether the policy must hold without exception.
   A skill is advisory, and `REVIEW.md` is a probabilistic review pass, so a policy that must always hold needs a deterministic hook or CI check behind it.
   When the answer is yes, add one line under Passes in `REVIEW.md` to catch violations during review, and name the deterministic hook or CI check in the pull request for the platform engineer to enforce.
   Done when the owner has answered, and a yes has its `REVIEW.md` line and its deterministic check named in the pull request.
6. Commit the change on a branch with the header `chore(policy): <subject>`, and open a pull request.
   Write the pull request body from `${CLAUDE_PLUGIN_ROOT}/references/pull-request.md`, and keep its headings in order. When `${CLAUDE_PLUGIN_ROOT}` is not set, use the headings Summary, Type, Breaking change, Issue, Test plan, Checklist, Artifacts, Proof, Risks, Review, and Next in order.
   Request review from the policy owner, and from the tech lead when `REVIEW.md` changed.
   Done when the pull request is open with those reviewers.
7. Read `${CLAUDE_PLUGIN_ROOT}/references/keep-pr-green.md` and follow it. When `${CLAUDE_PLUGIN_ROOT}` is not set, watch checks until green (stopping after three failed rounds), reply to every review thread, escalate security or high-severity findings to the tech lead, policy or area-of-concern findings to the policy owner even when tagged `Important` or high severity, a security, privacy, auth, billing, data, or migration finding that is also on policy or an area of concern to the tech lead, and scope changes to the product owner, and never merge or approve the pull request.
   Done when that file's last step is done, or you have stopped where it says to stop.
8. Stop.
   Put the pull request URL in the chat, and name the policy owner who signs off.
   The policy owner signs off by approving the pull request.
   That approval is the record of the sign-off.
   When `REVIEW.md` changed, the tech lead approves too.
   After the merge, each engineer's next session loads the new skill.
   Done when the pull request waits for the policy owner, and for the tech lead when `REVIEW.md` changed.

- **Role:** policy owner.
- **Artifact:** the `SKILL.md` path and whether the policy owner has signed off.
- **Waiting:** the policy owner, and the tech lead when `REVIEW.md` changed, until they approve the change.
