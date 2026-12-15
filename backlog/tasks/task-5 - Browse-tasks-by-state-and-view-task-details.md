---
id: TASK-5
title: Browse tasks by state and view task details
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-15T03:39:52Z'
updated_date: '2026-12-15T19:25:47Z'
labels: []
milestone: m-0
dependencies:
  - TASK-2
  - TASK-4
documentation:
  - docs/prds/front-log-PRD.md
  - docs/rfcs/261214-front-log-RFC.md
ordinal: 5000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The basic reason to open the app away from the desk. Covers FR-030 to FR-034 and FR-070 to FR-073.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Tasks are grouped by the configured statuses and can be searched and filtered
- [ ] #2 Task detail shows every section with rendered markdown and navigable dependencies
- [ ] #3 Layout adapts on iPhone, iPad, Mac and both iPhone Duo postures, keeping selection
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. Board grouped by configured statuses, search and filters.
2. Task detail with every section, rendered inline markdown, dependency links.
3. NavigationSplitView by size class; verify on Duo, iPad, Mac.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Board, search, filter menu and detail are built. UI tests pass on macOS and iPhone Duo. Not yet verified: both Duo postures with selection kept, and block-level markdown (headings, lists) is shown as plain inline text.
<!-- SECTION:NOTES:END -->
