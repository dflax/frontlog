# Project Context: Front Log

Running status log for AI assistants picking up this project.

## Status

| Platform | Build |
|---|---|
| iOS (iPhone Duo simulator) | Builds; 10 UI tests and app unit tests pass (UI tests use an in-memory Git host) |
| iPadOS (iPad Pro 13", portrait) | 10 UI tests pass |
| macOS | Builds; unit and 10 UI tests pass |

Core library (formats, HTTP, GitHub/GitLab clients, sign-in, workspace model) has 100% line coverage. App screens: sign-in, repo list, branch menu, board, task detail and edit, Clean Up, Needs me, Blocked, Action items, settings. Create task/draft and promote draft are built (TASK-11). Not built yet: generic Git hosts (TASK-9). Real GitHub/GitLab sign-in has not been exercised by a person yet.

## Where things are

- `docs/prds/front-log-PRD.md`: requirements (FR numbers, acceptance criteria, open questions)
- `docs/rfcs/261214-front-log-RFC.md`: the case, provider research, risks
- `backlog/`: milestones "v1.0 Minimum" and "v2 Local folders", tasks, decision records

## Decisions (2026-12-15 PRD review; see `backlog/decisions/`)

- Write Backlog files directly in Swift, verified against the real CLI.
- Provider APIs where documented and stable; a generic Git library for other hosts (library TBD by spike).
- Hosted repos only in v1; opening a local Mac folder is the next release.
- Human-needed marker is configurable (default `human`). Plan, notes and final summary are editable.
- Creating tasks is in v1. App Store, free. Open source (MIT).
- `CLAUDE.md` and other AI-tooling files are git-ignored (public repo). `Project_Context.md` stays tracked.

## Code map

- `project.yml` (XcodeGen; `FrontLog.xcodeproj` is generated and ignored), `App/Sources`, `App/Tests`, `App/UITests`
- `Packages/FrontLogCore`: format layer (`YAMLScalar`, `Frontmatter`, `BacklogDocument`, `BacklogTask`,
  `BacklogConfig`/`BacklogLocation`, `TaskQueries`, `CleanupPlanner`, `NewTask` with `NewTaskInput`, `BacklogTask.make`/`promote` and `BacklogIDs`); `Net` (HTTP transport); `Auth`
  (device flow, PKCE, `AccountSession`, `AccountManager`, `SignInCoordinator`, `CredentialStore`); `Host`
  (`GitHubClient`, `GitLabClient`, `BacklogLoader`, `InMemoryGitHost`); `Workspace` (`Workspace` model,
  `TaskFilter`, `Preferences`). 100% line coverage; tests use stubbed HTTP only.
- `App/Sources`: thin SwiftUI views over `Workspace` (`RootView`, `ProjectView`, `TaskDetailView`,
  `AddAccountView`, `SettingsView`), `KeychainCredentialStore`, `AppEnvironment`, `UITestFixtures`.
  Logic belongs in the core package so it stays unit-tested; views are covered by UI tests.
- `Config/Base.xcconfig` includes git-ignored `Config/Local.xcconfig` for signing team and bundle prefix; `Config/Local.xcconfig.example` is the tracked template.
- CLI conformance tests (`CLIConformanceTests`) run the real `backlog` CLI in temp repos; skipped if it is not installed.

## Notes

- Backlog format baseline: CLI 1.57.4.
- `backlog cleanup` needs an interactive terminal, so the app has to implement the behavior itself.
- The app reads the hosted repo, so unpushed local work is not visible to it.
- Bundle ID prefix `org.frontlog` is a placeholder; set `DEVELOPMENT_TEAM` and `APP_BUNDLE_PREFIX` in `Config/Local.xcconfig`.
- GitHub token refresh without a client secret is unproven; if it fails the session reports `unauthorized` and the person signs in again.
- GitLab sign-in supports gitlab.com only via OAuth; self-hosted GitLab and GitHub Enterprise use a personal access token.
- Writes: GitHub uses the Git Data API (one commit for many files, ref update with force false, 422 means conflict); GitLab uses the Commits API with an actions array. Both check the branch head before writing.
- GitHub sign-in no longer needs an installation step (Daniel feedback 2026-12-16): repos come from `/user/repos`, the device flow asks for scope `repo`. With the current GitHub App client ID this still only shows installed repos; a GitHub **OAuth App** client ID (device flow on) gives full access with no install and non-expiring tokens, so no refresh problem. Swap `githubClientID` when Daniel registers one.
- GitHub App "Frontlog" registered (device flow, expiring tokens, Contents read+write, no webhook, any account). Client ID is public and lives in `ProviderRegistrations.swift`. Device-code endpoint verified live 2026-12-15. GitLab.com application "Front Log" registered (public client, PKCE, `frontlog://oauth/gitlab`); its ID is in the same file. Probed 2026-12-15: the token endpoint recognizes the client, but the device grant (`/oauth/authorize_device`) returns access_denied, so GitLab sign-in uses PKCE with ASWebAuthenticationSession.
- Clean Up age basis (`updated_date`) is inferred from CLI behavior, not from its source.
- Remote: `origin` is `git@github.com:dflax/frontlog.git`, branch `master`. History was squashed to one clean initial commit before the first push (2026-12-15) so no AI-tooling files appear in it.

## Phase log

- **Phase 0 Session 0.1 (2026-12-14):** Drafted PRD and RFC, initialized git and Backlog.md.
- **Phase 0 Session 0.2 (2026-12-15):** Folded review decisions into PRD, recorded 5 decisions, archived drafts, git-ignored AI tooling files.
- **Phase 1 Session 1.1 (2026-12-15):** Built FrontLogCore (format read/write, queries, Clean Up planner) with 100% coverage and real-CLI conformance tests; XcodeGen app shell; LICENSE, README, CONTRIBUTING, docs.
- **Phase 1 Session 1.2 (2026-12-15):** Added the GitHub remote and rewrote history into a single clean initial commit with Daniel's approval. First push done.
- **Phase 1 Session 1.3 (2026-12-15):** Also recorded the GitLab application ID.  Recorded the GitHub App client ID in FrontLogCore and verified the device-code endpoint responds.
- **Phase 2 Session 2.1 (2026-12-15):** Core networking and hosts: HTTP transport, GitHub device flow, GitLab PKCE, token refresh, GitHub and GitLab REST clients (atomic multi-file commits), Backlog project loader, in-memory host for UI tests. 100% line coverage, no real network in tests.
- **Phase 2 Session 2.2 (2026-12-15):** Workspace model (repos, branches remembered per repo, project load, edit/push with conflict detection, retry and discard, Clean Up), task filter, preferences. Still 100% line coverage in FrontLogCore.
- **Phase 2 Session 2.3 (2026-12-15):** Sign-in coordinator, Keychain store and the app screens: sign-in, repo list, branch menu, board with search and filters, task detail and edit, bulk select, Clean Up, Needs me, Blocked, Action items, settings. 8 UI tests pass on macOS, iPhone Duo and iPad. Narrow windows close the sidebar after a repo is chosen (threshold 1200pt) so it does not cover the tasks.
- **Phase 2 Session 2.5 (2026-12-16):** GitHub repo list now uses `/user/repos` with scope `repo` (no install step needed with an OAuth App).
- **Phase 3 Session 3.1 (2026-12-16):** TASK-11. Create tasks and drafts and promote drafts (core and app). IDs come from file names on every branch plus the archive, chosen at commit time; a conflict reloads and picks again (3 tries). Drafts have their own number sequence, are selectable and editable. Created and promoted files verified against the real CLI (`doctor` clean). Added `Config/Local.xcconfig.example`.
