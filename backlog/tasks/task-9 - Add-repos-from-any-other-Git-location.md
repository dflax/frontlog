---
id: TASK-9
title: Add repos from any other Git location
status: To Do
assignee: []
created_date: '2026-12-15T03:39:52Z'
updated_date: '2026-12-15T14:02:49Z'
labels: []
milestone: m-0
dependencies:
  - TASK-6
documentation:
  - docs/prds/front-log-PRD.md
  - docs/rfcs/261214-front-log-RFC.md
ordinal: 9000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Hosts without a documented API must still work. Uses the approved generic Git library; a spike picks it first. Covers FR-013.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A repo added by URL and credentials can be read and written
- [ ] #2 Credentials are stored only in the Keychain
- [ ] #3 A spike records the library choice with license, HTTPS push support, maintenance and size
<!-- AC:END -->
