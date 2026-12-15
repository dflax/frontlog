# PRD: Front Log

**Created:** 2026-12-14
**Jira:** N/A
**Status:** Reviewed 2026-12-15, approved for v1 build
**RFC:** [docs/rfcs/261214-front-log-RFC.md](../rfcs/261214-front-log-RFC.md)

> Drafted from the product brief and revised after review on 2026-12-15. Items marked **[Assumption]**
> are proposed defaults that have not been confirmed.

## Problem Statement

[Backlog.md](https://github.com/MrLesk/Backlog.md) keeps a project's tasks as markdown files in its
Git repo, which works well for AI-assisted development. It is used from a terminal or a local web
browser, both at the desk. Someone steering an AI agent away from the desk (for example through Claude
Code's `/remote-control`) cannot see the backlog, answer what is waiting on them, or update a task.

Front Log gives that person a native app for reading and changing the backlog of any repo they can
access, and writes the changes back to the source repo.

**Precondition (v1):** the app reads the hosted repo. Work that exists only in a local working copy
(uncommitted or unpushed) is not visible to it. A later release lets the Mac app work directly in a
local folder (FR-090).

## Goals

- See and update a repo's backlog from iPhone, iPad and Mac.
- Surface what needs a human across many tasks: blockers, human actions and open checklist items.
- Write changes back to the source repo in a form the `backlog` CLI reads without loss.
- Be an open source (MIT) companion to Backlog.md, with a clean public repo, a high quality README and
  good documentation.

## Non-Goals

- Replacing the `backlog` CLI or its web UI.
- A Front Log server or account. The app talks directly to the Git host.
- Running AI agents or controlling Claude Code sessions.
- General Git client features: code browsing, diffs of source, branch management, pull requests.
- Combining tasks from several repos in one view. **[Assumption]** v1 combines tasks within one repo.
- Merging task state across branches into one view. The user picks the branch to read and write (FR-022),
  defaulting to the repo's default branch.
- Permanently deleting tasks (`backlog task delete`). Archiving and Clean Up are supported.

- Android, Windows and web.

## Functional Requirements

### License

**FR-001:** The project is published under the MIT License, with a `LICENSE` file at the repo root.
**FR-002:** The public repo contains a README (what it is, screenshots, install, sign-in setup, usage,
building, contributing), `CONTRIBUTING.md`, a code of conduct and documentation under `docs/`.
**FR-003:** Files used only for AI-assisted development of this project (`CLAUDE.md`, `.claude/` and
similar) are git-ignored and not published.

### Accounts and authentication

**FR-010:** The user can sign in to GitHub.com.
**FR-011:** The user can sign in to GitLab.com.
**FR-012:** The user can add a self-hosted GitHub Enterprise or GitLab instance by base URL.
**FR-013:** The user can add any other Git location by entering its URL and credentials. This uses a
generic Git library; provider APIs are used wherever a host has a documented, stable API.
**FR-014:** The user can keep several accounts signed in, switch between them and sign out. Signing out
removes that account's credentials and cached data from the device.
**FR-015:** When a token expires or is revoked, the app asks the user to sign in again and keeps any
unsent edits.

Provider priority:

| Provider | Priority | Note |
|---|---|---|
| GitHub.com | v1 | Stated in the brief |
| GitLab.com | v1 | Stated in the brief |
| Any other Git URL (manual) | v1 | Stated in the brief; see Open Questions |
| GitHub Enterprise, self-managed GitLab | v1 **[Assumption]** | Same APIs, different base URL |
| Bitbucket Cloud | Later **[Assumption]** | Third large host |
| Azure DevOps | Later **[Assumption]** | Fourth large host |
| Gitea, Forgejo, Codeberg | Later **[Assumption]** | Common self-hosted and open source choice |

Until a later provider has native support, FR-013 covers it.

### Repositories

**FR-020:** The app lists the repos the signed-in credential can access, and only those. On GitHub this
is the set of repos the user enabled for Front Log.
**FR-021:** The user can search and sort the repo list and pin favorites.
**FR-022:** The user can open a repo and pick which branch to read and write. The branch is remembered
per repo and shown on every screen of that repo.
**FR-023:** The app finds the Backlog project from its configuration (`backlog/`, `.backlog/`, a custom
directory or a root config file) and reads its statuses, task prefix and other settings.
**FR-024:** A repo with no Backlog project shows an explanation instead of an empty board.

### Browse and view

**FR-030:** Tasks are shown grouped by the statuses configured in that repo, in the configured order.
No status names are hard-coded.
**FR-031:** The task list can be searched, sorted and filtered by status, priority, label, assignee,
milestone and type.
**FR-032:** A task detail view shows every field and section, including description, acceptance
criteria, Definition of Done, plan, notes, comments, final summary, references and dependencies.
**FR-033:** Dependencies and parent/subtask links are navigable.
**FR-034:** Markdown is rendered.
**FR-035:** The user can refresh on demand. The app also refreshes on launch and on return to the
foreground, and shows when the data was last synced.

### Edit a task

**FR-040:** The user can change status, title, priority, assignee, labels, milestone, type, due date
and description.
**FR-041:** The user can check, uncheck, add, edit and remove acceptance criteria and Definition of Done
items.
**FR-042:** The user can add a comment, attributed to them.
**FR-043:** The user can edit dependencies.
**FR-044:** The user can edit the plan, implementation notes and final summary. Identifiers and
timestamps are always app-managed.
**FR-045:** Changes are committed and pushed to the source repo with a descriptive commit message, using
the signed-in user's identity. `updated_date` is set as the CLI sets it.
**FR-046:** If the repo changed since the app last read it, the app never silently overwrites. It
re-reads, reapplies non-overlapping changes, and asks the user to resolve overlapping ones.
**FR-047:** A change that cannot be sent is kept on the device, clearly marked as unsent, and can be
retried or discarded.

### Bulk actions

**FR-050:** The user can select several tasks and change status, assignee, labels, priority or milestone
in one action.
**FR-051:** **Clean Up** archives tasks in the final status, optionally only those older than a chosen
age, matching the outcome of `backlog cleanup`: tasks keep their IDs and move to the archive.
**FR-052:** The user can archive selected tasks.
**FR-053:** A bulk action shows what will change and asks for confirmation before writing.
**FR-054:** A bulk action is written as one commit, so it applies completely or not at all.

### Combined views

**FR-060:** A **Needs Me** view lists, across all tasks, the items waiting on a person. A task qualifies
if it is not finished and is assigned to the user or carries the human-needed marker (default `human`).
**FR-061:** A **Blockers** view lists tasks with at least one dependency that is not satisfied, showing
what blocks each. A dependency is satisfied when the other task is in the final status.
**FR-062:** An **Action Items** view lists every unchecked acceptance criterion and Definition of Done
item across open tasks. **[Assumption]** "Action Items" in the brief means these.
**FR-063:** Combined views can be filtered by status, priority, label, assignee and milestone.
**FR-064:** Each item links to its task, and checklist items can be checked off in place.
**FR-065:** The human-needed marker is a setting. A user who marks such tasks with another word or
phrase (for example "by me") enters it, and Front Log applies it to the Needs Me view. Several markers
can be set.

### User interface and platforms

**FR-070:** The app is native SwiftUI for iOS 27, iPadOS 27 and macOS 27, following each platform's
conventions.
**FR-071:** Layout adapts to the available size class. No layout depends on device model, orientation or
fixed screen dimensions.
**FR-072:** On iPhone Duo the inner display shows a multi-column layout, the outer display shows a compact
layout, and folding or unfolding keeps the current selection and unsaved edits.
**FR-073:** On iPad and Mac the app supports resizable and multiple windows, keyboard shortcuts and menu
commands.

### Create

**FR-080:** The user can create tasks and drafts, and promote drafts to tasks. New tasks get an ID that
does not collide with tasks created elsewhere, including on other branches.

### After the minimum

**FR-081:** Browse drafts, decisions, documents and milestones. **[Assumption]** Not a v1 blocker.
**FR-090:** (Next release, Mac) Open a local working copy of a repo and read and write the files in place,
which also shows uncommitted and unpushed work.

## Non-Functional Requirements

- **Performance:** The list stays responsive while syncing, and cached data is shown before the network
  responds. # TODO: target repo size (task count) and time limits for first sync and refresh.
- **Reliability:** No edit is lost on a network failure, expired token, conflict or app termination.
  A failed write leaves the repo unchanged.
- **Data integrity:** Unknown frontmatter fields, unmanaged text and formatting outside the edited field
  are preserved byte for byte.
- **Security:** Credentials are stored only in the Keychain. Each provider is asked for the narrowest
  access that works. No credential or repo content goes anywhere except the user's Git host. No client
  secret ships in the app or the public repo.
- **Privacy:** No analytics or third-party SDKs.

- **Accessibility:** VoiceOver, Dynamic Type, keyboard navigation and sufficient contrast.
- **Observability:** Local logging of sync and write failures, with no credentials or task content.
  The user can see the last sync time and the last error.
- **Quality:** Unit tests with the Testing framework at 100% coverage, XCUIAutomation UI tests, and
  tests that use only temporary fixture repos.
- **Dependencies:** One third-party library is approved in principle: a generic Git library for FR-013.
  Any other needs explicit approval. The `backlog` CLI is never bundled or required.

## Acceptance Criteria

- [ ] An MIT `LICENSE` file exists at the repo root, with a README and contribution docs, and no
      AI-tooling files are tracked.
- [ ] The user can switch branches in a repo and the board reflects that branch.
- [ ] A task created on the device gets a unique ID and is readable by the CLI.
- [ ] The Needs Me view honors a user-entered marker.
- [ ] A user can sign in to GitHub and see exactly the repos they enabled for Front Log.
- [ ] A user can sign in to GitLab and open a repo from their project list.
- [ ] A user can add a repo by URL from a host other than GitHub or GitLab, then read and write it.
- [ ] Tasks appear under the repo's configured statuses, including custom status names.
- [ ] A change made on the device appears as a commit on the chosen branch of the host.
- [ ] After that commit is pulled, `backlog task view` shows the change and `backlog doctor` reports no
      new problem.
- [ ] Editing one field of a fixture task changes only that field and `updated_date` in the file diff.
- [ ] A conflicting remote change is detected and no data from either side is lost.
- [ ] Clean Up archives the same set of tasks, with the same resulting paths, as `backlog cleanup` on an
      identical fixture.
- [ ] A bulk change to several tasks produces one commit.
- [ ] Needs Me, Blockers and Action Items return the expected items for a fixture backlog.
- [ ] The app builds and passes its tests on iPhone, iPad and Mac.
- [ ] On the iPhone Duo simulator, folding and unfolding keeps the selection and unsaved edits.
- [ ] No token appears in UserDefaults, SwiftData, logs or the repo.

## Dependencies and Risks

| Item | Type | Notes |
|------|------|-------|
| GitHub App registration | Dependency | Needed for per-repo access selection (FR-020) |
| GitLab OAuth application registration | Dependency | Self-managed instances need their own registration |
| Backlog.md file format | Dependency | Baseline is CLI 1.57.4; a later version may change it |
| Writing files without the CLI | Risk | iOS cannot run `backlog`; the app must reproduce its format exactly |
| Unpushed local work | Risk | The app cannot see it, which affects the remote-control use case most |
| Concurrent writes by an agent | Risk | Agents edit tasks while the user does; FR-046 is essential |
| Duplicate task IDs | Risk | Relevant once FR-080 creates tasks while others are being created elsewhere |
| Generic Git library | Dependency | Approved in principle; the choice (license, HTTPS push, maintenance, size) needs a spike |
| Provider token policy changes | Risk | Token lifetimes and OAuth rules change; keep refresh handling general |
| Project rule against hand-editing Backlog files | Risk | Backlog.md advises CLI-only edits; the app is a deliberate second writer (decided, see Decisions) |

## Decisions (review of 2026-12-15)

1. **Writing files:** directly in Swift, with conformance tests against the real CLI. Revisit if
   performance disappoints. Bundling another project is deliberately avoided. (DRAFT-1)
2. **Git access:** provider APIs where documented and stable; a generic Git library for FR-013. (DRAFT-2)
3. **Local folders on Mac:** wanted, in the next release (FR-090). (DRAFT-3)
4. **Human actions:** the FR-060 default plus a configurable marker (FR-065). (DRAFT-4)
5. **Editable fields:** plan, notes and final summary are editable (FR-044). (DRAFT-5)
6. **Creating tasks from the phone:** in v1 (FR-080).
7. **Agents commit and push backlog changes as they go:** yes. This is guidance for the repos Front Log
   is used with, to be documented in the README.
8. **Distribution:** App Store, free.

## Open Questions

- Which generic Git library? Needs a spike on license, HTTPS push, maintenance and size.
- Does a marker match labels only, or also text in the title or description?
- How are new task IDs kept unique when creating from a phone (other branches, concurrent agents)?
- Which provider API calls give a consistent, atomic multi-file commit on GitHub and GitLab?
- Which authentication methods are offered for generic Git hosts (token, username and password, SSH key)?
