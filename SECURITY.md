# Security policy

## Supported versions

Next Friday supports the current major release of each plugin in this marketplace, `sdlc` and `atelier`.

| Version | Supported |
| ------- | --------- |
| 1.x     | Yes       |
| < 1.0.0 | No        |

## Reporting a vulnerability

Do not open a public GitHub issue for a security vulnerability or a hook bypass.
Report vulnerabilities privately through GitHub Private Vulnerability Reporting on this repository, or email `anuchit.boonsom@gmail.com`.

Include these details in your report:

- The affected command, hook script, or file path.
- Minimal reproduction steps or the exact payload that bypasses a gate.
- The impact and whether the issue affects local hooks, CI workflows, or managed settings.

Next Friday maintainers acknowledge reports within 3 business days and coordinate a fix before public disclosure.

## Security boundary

The sdlc plugin hooks run locally inside Claude Code. The `PreToolUse` hooks block a tool call or ask about it, and the `Stop` hook can hold the end of a turn one time. The band above the prompt runs `git` and `gh` with the permissions of the person, and it reads the pull request of the branch from GitHub.
Hooks reduce accidental skips and block known bypass shapes inside an agent session. They block a credential in a write or a commit, and an edit to a protected path. A path marked `ticket` opens when `CHANGE_TICKET` holds a ticket id. They ask before a push to the default branch, a force, mirror, all, or delete push, a merge, an approval, and a declared production deploy with no approval.

Hooks do not replace server-side or organization controls.
A developer with shell access can run commands outside Claude Code or modify local settings unless your organization enforces managed settings and GitHub branch protection.
Read [plugins/sdlc/docs/hooks.md](plugins/sdlc/docs/hooks.md) for what each hook blocks and cannot stop, and complete the controls in [plugins/sdlc/docs/organization.md](plugins/sdlc/docs/organization.md) before relying on the plugin in production.
