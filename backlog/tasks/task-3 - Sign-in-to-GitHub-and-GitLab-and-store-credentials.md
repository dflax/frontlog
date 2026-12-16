---
id: TASK-3
title: Sign in to GitHub and GitLab and store credentials
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-15T03:39:51Z'
updated_date: '2026-12-16T22:49:19Z'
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
- [x] #3 Signing out removes credentials and cached data
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. HTTP transport protocol plus URLSession implementation (stub-tested).
2. Credential model, Keychain-backed store behind a protocol, refresh logic.
3. GitHub device flow; GitLab PKCE (URL building and code exchange); token paste for other hosts.
4. Sign-in UI: GitHub code screen, GitLab browser sheet, token entry, accounts list, sign out.
5. Verify with a real GitHub sign-in, including a token refresh without a client secret.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Built: HTTP transport, GitHub device flow, GitLab PKCE, token refresh, AccountManager, SignInCoordinator, KeychainCredentialStore, sign-in UI with token fallback. Covered by stubbed-HTTP unit tests at 100% line coverage.
Not yet verified live: a real GitHub device-flow sign-in, a real GitLab browser sign-in, and token refresh without a client secret. AC 1 and 2 stay unchecked until a person signs in once.

2026-12-16: Daniel confirmed GitHub sign-in works on his phone (repos and tasks listed). Token refresh stays unproven; planned fix is a GitHub OAuth App client ID (non-expiring tokens, no install step).
<!-- SECTION:NOTES:END -->
