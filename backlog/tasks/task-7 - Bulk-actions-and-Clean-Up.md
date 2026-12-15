---
id: TASK-7
title: Bulk actions and Clean Up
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
ordinal: 7000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Finished tasks pile up, and backlog cleanup only runs in an interactive terminal. Covers FR-050 to FR-054.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Several tasks can be changed or archived in one confirmed action and one commit
- [x] #2 Clean Up matches the result of backlog cleanup on the same fixture
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. Select mode with set status, set priority, archive; one commit.
2. Clean Up plan and confirmation using CleanupPlanner.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Clean Up and bulk archive are one commit (tested in core). A UI test runs Clean Up through its confirmation dialog. AC 1 stays open until the multi-select flow has a UI test.
<!-- SECTION:NOTES:END -->
