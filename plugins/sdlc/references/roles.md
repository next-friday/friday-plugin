# Roles

Product owner, engineer, tech lead, policy owner, service owner, and release manager are roles, not people.
One person can hold every role.
`sdlc.yml` names the person in each role under `roles:`, as a GitHub handle such as `@ada`.

```yaml
roles:
  product_owner: '@ada'
  engineer: '@ada'
  tech_lead: '@ada'
  policy_owner: '@ada'
  service_owner: '@ada'
  release_manager: '@ada'
```

Read `roles:` before you name a person for a decision.
Never ask a person for a name that `roles:` already holds.
When `roles:` is missing, or a role in it is empty, and `.github/CODEOWNERS` names one owner, that owner holds the role.
When neither file names the person, ask once, and name `/sdlc:install setup`, which writes `roles:`.
When the role that owns a decision and the person in the chat are the same person, that person's answer in the chat covers both roles, and you do not ask again.
When every role names the same person, skip each question that only picks a second approver, such as whether a change needs a tech lead.
Request a pull request review only from a person who did not open the pull request, because GitHub refuses a review request to the author.
