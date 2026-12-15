# Project Context: Front Log

Running status log for AI assistants picking up this project.

## Status

| Platform | Build |
|---|---|
| iOS (iPhone Duo simulator) | Builds, 2 app tests + core tests pass |
| iPadOS | Builds as part of iOS destination; not run separately |
| macOS | Builds, unit tests pass; UI tests not run |

Core library built and tested (TASK-1, TASK-2). No sign-in or repo screens yet.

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
- `Packages/FrontLogCore`: `YAMLScalar`, `Frontmatter`, `BacklogDocument` (sections, checklists, comments),
  `BacklogTask`, `BacklogConfig`/`BacklogLocation`, `TaskQueries`, `CleanupPlanner`. 100% line coverage.
- CLI conformance tests (`CLIConformanceTests`) run the real `backlog` CLI in temp repos; skipped if it is not installed.

## Notes

- Backlog format baseline: CLI 1.57.4.
- `backlog cleanup` needs an interactive terminal, so the app has to implement the behavior itself.
- The app reads the hosted repo, so unpushed local work is not visible to it.
- Bundle ID prefix `org.frontlog` is a placeholder; signing team not set. Needs Daniel's values.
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
