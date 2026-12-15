# RFC: Front Log, a native client for Backlog.md in hosted Git repos

**Created:** 2026-12-14
**Status:** Draft (design questions decided in the PRD review of 2026-12-15; see the PRD)
**Source:** idea
**Trigger:** product brief, 2026-12-14
**PRD:** [docs/prds/front-log-PRD.md](../prds/front-log-PRD.md) (holds the numbered functional requirements)

## Summary

Build an open source (MIT) SwiftUI app for iPhone, iPad and Mac that reads and changes the
[Backlog.md](https://github.com/MrLesk/Backlog.md) data in any Git repo the user can access, and pushes
changes back. Backlog.md suits AI-assisted development but assumes a desk: a terminal or a local
browser. When work is steered remotely, the backlog is out of reach. The idea holds up, provided the
project accepts two things: the app becomes a second writer of the Backlog file format, and it sees only
what has been pushed.

## Evidence

- The user works with Backlog.md and cannot view the backlog while using Claude Code `/remote-control`. — brief
- Tasks, drafts, decisions and milestones are markdown files with YAML frontmatter under the Backlog
  directory, so a client can read them from any Git host. — observed, CLI 1.57.4
- Task sections are delimited by markers (`<!-- SECTION:…:BEGIN/END -->`, `<!-- AC:BEGIN -->`,
  `<!-- DOD:BEGIN -->`, `<!-- COMMENTS:BEGIN -->`), and checklist items are numbered `#1`, `#2`. — observed, CLI 1.57.4
- The Backlog directory can be `backlog`, `.backlog` or a custom path, with configuration in the folder
  or at the root. — `backlog init --help`
- `backlog cleanup` asks for an age and a confirmation and exits non-zero without an interactive
  terminal, so it cannot be driven by another program. — `backlog cleanup --help` and a trial run
- Archiving moves a task file to `backlog/archive/tasks/` and keeps its ID. — observed, CLI 1.57.4
- A new project has three statuses (To Do, In Progress, Done) set in `config.yml`; they are
  configurable. It has no "blocked" or "needs a human" field. — observed, CLI 1.57.4
- The repo is greenfield: project guidance and empty `docs/` folders, no code. — repo listing, 2026-12-14
- The project guidelines forbid hand-editing Backlog files and records three open design questions. — project guidelines
- The local toolchain is Xcode 27.3, which includes an iPhone Duo simulator. — `xcrun simctl list devicetypes`
- A web search found no existing Backlog.md iOS client. This is a single search and not proof that none
  exists.

### Git hosting providers

| Provider | Sign-in available to a native app | Confidence |
|---|---|---|
| GitHub | GitHub App: device flow, or web flow with PKCE. Device-flow tokens refresh without a client secret. The web flow still expects one. Users choose which repos the app can reach. | [GitHub docs](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/refreshing-user-access-tokens), [changelog](https://github.blog/changelog/2025-07-14-pkce-support-for-oauth-and-github-app-authentication/) |
| GitLab | OAuth with PKCE as a public client, or device grant | [GitLab docs](https://docs.gitlab.com/api/oauth2) |
| Bitbucket Cloud | OAuth appears to require a client secret; an API token may be the practical route | Unverified, secondary sources |
| Azure DevOps | Legacy OAuth is deprecated; Microsoft Entra ID or a personal access token | [Microsoft docs](https://learn.microsoft.com/en-us/azure/devops/integrate/get-started/authentication/oauth?view=azure-devops) |
| Gitea, Forgejo, Codeberg | OAuth public client with a loopback redirect; no device flow | [Forgejo docs](https://forgejo.org/docs/latest/user/oauth2-provider/) |

GitHub, GitLab, Bitbucket and Azure DevOps are the large hosts. Gitea and Forgejo cover most self-hosting.

## Problem Statement

A developer directing AI agents needs to know what is in progress, what is blocked and what is waiting on
them, often away from the computer that holds the repo. Today that means going back to the desk. Work
stalls on questions that would take a minute to answer, and the developer loses track of the backlog that
the agents are working from. Viewing alone is not enough: the useful act is usually a change, such as
checking off an item, adding a comment or moving a task.

## Desired Outcomes

**DO-001:** A user can reach the backlog of any repo their credential allows, from iPhone, iPad or Mac.
**DO-002:** Tasks can be browsed by state and read in full.
**DO-003:** The human-changeable parts of a task can be edited, and the change reaches the source repo.
**DO-004:** Groups of tasks can be changed at once, including the equivalent of Backlog cleanup.
**DO-005:** Blockers, human actions and open checklist items are visible and filterable across tasks.
**DO-006:** The app feels native on every platform, including both iPhone Duo displays.
**DO-007:** The app never damages or silently overwrites Backlog data.
**DO-008:** The source is available under the MIT License.

## Non-Goals

- Replacing the `backlog` CLI or web UI.
- A Front Log backend or user account.
- Controlling AI agents or remote sessions.
- General Git client features.
- Cross-repo or cross-branch aggregation in the first release (proposed).
- Permanent task deletion.
- Android, Windows and web.

## Affected Areas

| Repo | Component / path | Why it's affected |
|------|------------------|-------------------|
| front-log | app project (new) | No code exists yet |
| front-log | authentication and credential storage (new) | DO-001 |
| front-log | repo access and Git host integration (new) | DO-001, DO-003 |
| front-log | Backlog format reading and writing (new) | DO-002, DO-003, DO-007 |
| front-log | user interface (new) | DO-002, DO-004, DO-005, DO-006 |
| front-log | `LICENSE`, `README.md` (new) | DO-008 |
| front-log | `Project_Context.md` | Status and decisions |

## Constraints

- SwiftUI, Swift 6 strict concurrency, iOS, iPadOS and macOS 27 only. No Combine. — project guidelines
- No third-party dependency beyond an approved generic Git library. — project guidelines
- The Git repo is the source of truth; any cache is rebuildable from it. — project guidelines
- Credentials stay in the Keychain. — project guidelines
- Unknown frontmatter fields and unmanaged text survive an edit. — project guidelines
- Output must be readable by the `backlog` CLI without loss. Binding because the CLI and agents keep
  using the same files.
- iOS and iPadOS have no system `git` and cannot run the CLI. A platform fact that limits the design.
- The project is public and MIT licensed, so no client secret can ship in it.
- Unit tests cover 100% of what is built, using only temporary fixture repos. — project guidelines

## Acceptance Signals

- [ ] From a phone, away from the desk, a user finds what is waiting on them and responds, and the
      response arrives as a commit in the repo.
- [ ] After pulling that commit, the CLI shows the change and `backlog doctor` reports no new problem.
- [ ] An edit to one field changes only that field and `updated_date` in the diff.
- [ ] A concurrent change by an agent is detected, with nothing lost.
- [ ] Clean Up in the app and `backlog cleanup` produce the same tree from the same fixture.
- [ ] The repo list matches what the user granted on the host.
- [ ] Folding and unfolding the iPhone Duo simulator keeps the selection and unsaved edits.

## Risks & Unknowns

### Unpushed work is invisible

This is the largest risk to the motivating use case. Backlog's `auto_commit` setting is off in a new
project, and a commit alone does not push. An agent can update tasks all afternoon while the app shows
this morning's state. Options: agent instructions that require commit and push after backlog changes, a
Git hook, or (for a Mac on the same desk) reading a local working copy, which does not help a phone. The
first is the cheapest to try.

The app also reads one branch, while the CLI by default checks active branches. Work on a feature branch
can look different in the two.

### Open design questions

These are filed as Backlog drafts and are deliberately not decided here.

| Draft | Question | Options | Leaning |
|---|---|---|---|
| DRAFT-1 | How are changes written? | Write files directly in Swift; or run the CLI on a Mac or a server | Direct writes. iOS cannot run the CLI and a server is a non-goal. Needs format conformance tests against the real CLI. |
| DRAFT-2 | How is Git reached? | Host REST/GraphQL APIs; a Swift Git library; both | APIs first for GitHub and GitLab. "Any other Git location" requires real Git transport, so a library decision cannot be avoided for v1 as briefed. |
| DRAFT-3 | Does the Mac open local folders? | Hosted only; hosted plus local folder with security-scoped bookmarks | Hosted only in v1. |
| DRAFT-4 | What marks a task as needing a human? | Assignee, label, status, or a combination | Assignee is the user, or label `human`, configurable. |
| DRAFT-5 | Which fields can a person edit? | All; or agent-owned sections read-only | Plan, notes and final summary read-only in v1. |

### Other risks

- **Project rule conflict:** The project guidelines require CLI-only edits to Backlog files. A direct-write app
  departs from that for the files it manages and should be recorded as a decision if chosen.
- **Format drift:** Backlog.md changes often. The baseline is 1.57.4; newer versions need a
  compatibility check.
- **Git library:** candidates exist (libgit2 wrappers), but none was verified as maintained, suitably
  licensed and able to push over HTTPS. Needs a spike.
- **GitLab scope:** OAuth access is believed to cover all of a user's projects rather than a chosen set,
  with a broad `api` scope needed to write. Verify before promising per-repo selection.
- **GitHub organizations:** an organization owner may need to approve the app before its repos appear.
- **Token policy:** a secondary source says GitHub will require expiring user tokens for apps registered
  from 2027-01-05. Unconfirmed; the app should handle expiry and refresh either way.
- **Manual hosts:** they may offer only a username with a token, or SSH keys. Which to support is open.
- **Unset targets:** no performance targets or maximum backlog size have been given.
- **Distribution:** App Store intent and pricing are not stated.

## Verdict

**Worth building.** Nothing found rules it out. Before implementation planning, settle DRAFT-1 and
DRAFT-2, because they determine most of the architecture, and try the commit-and-push instruction for
agents, because the remote-control use case depends on it.

## Handoff

The PRD linked above already covers this RFC. Next: `/dev-planning:review-rfc`, then
`/dev-flow:review-prd`, then `/dev-flow:create-spec`.
