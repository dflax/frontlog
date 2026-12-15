---
id: TASK-3
title: Sign in to GitHub and GitLab and store credentials
status: To Do
assignee: []
created_date: '2026-12-15T03:39:51Z'
updated_date: '2026-12-15T03:39:52Z'
labels: []
milestone: m-0
dependencies:
  - TASK-1
documentation:
  - docs/prds/front-log-PRD.md
  - docs/rfcs/261214-front-log-RFC.md
ordinal: 3000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Nothing can be read without access. Covers FR-010 to FR-012, FR-014 and FR-015. Requires app registrations on both hosts.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Sign-in works for GitHub.com and GitLab.com and for self-hosted base URLs
- [ ] #2 Tokens are stored only in the Keychain and refresh or prompt on expiry
- [ ] #3 Signing out removes credentials and cached data
<!-- AC:END -->
