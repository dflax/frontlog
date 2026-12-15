---
id: TASK-8
title: Combined views for Needs Me, Blockers and Action Items
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-15T03:39:52Z'
updated_date: '2026-12-15T19:25:48Z'
labels: []
milestone: m-0
dependencies:
  - TASK-6
documentation:
  - docs/prds/front-log-PRD.md
  - docs/rfcs/261214-front-log-RFC.md
ordinal: 8000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Items waiting on a person are scattered across tasks. Covers FR-060 to FR-065, including a user-configurable human-needed marker.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Each view returns the expected items for a fixture backlog
- [ ] #2 Views can be filtered and link to their tasks
- [ ] #3 Checklist items can be checked off in place
- [ ] #4 A marker entered in settings changes which tasks appear in Needs Me
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. Needs me, Blocked and Action items lists with filters and links.
2. Settings for the marker label and my name.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Needs me and Blocked are UI tested; Action items logic is covered by TaskQueries tests. Settings has the marker and name fields. AC 2-4 need UI tests before checking.
<!-- SECTION:NOTES:END -->
