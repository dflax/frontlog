---
id: TASK-2
title: Read and write the Backlog.md format without loss
status: Done
assignee:
  - '@claude'
created_date: '2026-12-15T03:39:51Z'
updated_date: '2026-12-15T14:18:49Z'
labels: []
milestone: m-0
dependencies:
  - TASK-1
documentation:
  - docs/prds/front-log-PRD.md
  - docs/rfcs/261214-front-log-RFC.md
ordinal: 2000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Every screen and every change depends on this, and a mistake here corrupts user data. Start after DRAFT-1 is settled. Covers FR-023 and the data integrity requirement.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Fixtures created by CLI 1.57.4 parse, including custom statuses and directory locations
- [x] #2 Writing an unchanged file reproduces it byte for byte
- [x] #3 The CLI reads edited files and backlog doctor reports no new problem
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
FrontLogCore: surgical frontmatter and section editing, config and location discovery, fixtures from the real CLI, conformance tests that run the CLI.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Verified: 32 core tests pass, 100% line coverage; CLIConformanceTests run backlog 1.57.4 against app-edited files (task view and doctor) and against the archive move.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
FrontLogCore reads and writes tasks, drafts and config without touching unedited bytes; an edit changes only its field or section; renaming follows the CLI file name rules. Includes the Clean Up planner and the Needs Me, Blockers and Action Items queries (used later by TASK-7 and TASK-8). Open: CLI's cleanup age basis inferred as updated_date.
<!-- SECTION:FINAL_SUMMARY:END -->
