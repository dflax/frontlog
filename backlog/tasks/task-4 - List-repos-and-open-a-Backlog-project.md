---
id: TASK-4
title: List repos and open a Backlog project
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-15T03:39:52Z'
updated_date: '2026-12-16T22:49:19Z'
labels: []
milestone: m-0
dependencies:
  - TASK-3
documentation:
  - docs/prds/front-log-PRD.md
  - docs/rfcs/261214-front-log-RFC.md
ordinal: 4000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The user picks what to work on from what their credential allows. Covers FR-020 to FR-022, FR-024 and FR-035.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The list matches the repos granted to the credential
- [x] #2 A repo and branch can be opened and refreshed, showing last sync time
- [x] #3 A repo without a Backlog project shows an explanation
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. Repo list per account from GitHub installations and GitLab memberships.
2. Branch menu, remembered per repo. Open, refresh, last sync time.
3. Explain repos with no Backlog project.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Repo list, branch menu, reload and the "No Backlog.md project" state are in the app. UI tests (macOS, iPhone Duo) open repos and switch branches; core tests cover loading and remembered branches.
AC 1 (list matches what the credential grants) needs a live GitHub sign-in with the app installed.

2026-12-16: Daniel navigated repos and saw tasks on his phone. Repo listing then changed to /user/repos, so AC1 stays open until he re-tests on the new build.
<!-- SECTION:NOTES:END -->
