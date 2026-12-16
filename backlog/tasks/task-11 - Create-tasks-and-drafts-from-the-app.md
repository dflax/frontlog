---
id: TASK-11
title: Create tasks and drafts from the app
status: Done
assignee:
  - '@claude'
created_date: '2026-12-15T14:02:50Z'
updated_date: '2026-12-16T23:12:02Z'
labels: []
milestone: m-0
dependencies:
  - TASK-6
ordinal: 11000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Capturing a task is the most natural thing to do from a phone. Covers FR-080.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 A task or draft can be created with a unique ID that avoids collisions with other branches
- [x] #2 A draft can be promoted to a task
- [x] #3 The CLI reads what the app created
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. Core: NewTaskInput, BacklogTask.make, promote, BacklogIDs (numbers from every branch's file names), Workspace.create/promote with conflict retry that re-picks the ID.
2. App: New task sheet (task or draft), drafts selectable, Promote to task button.
3. Tests: stubbed unit tests, CLI conformance (doctor clean, CLI reads created and promoted files), UI tests for create and promote.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Verified 2026-12-16: 138 core tests at 100% line coverage (ID choice across branches and archive, conflict re-pick, promote); CreationConformanceTests runs the real CLI (view, draft view, doctor clean); 10 UI tests pass on macOS, iPhone Duo, iPad Pro 13 (create task, promote draft). New task button lives in the footer because a toolbar item pushed Actions into the iPad overflow.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Tasks and drafts can be created from the app and drafts promoted. The ID is chosen at commit time from file names on every branch plus the archive; a conflict reloads and re-picks (3 tries). Drafts have their own sequence and can be opened, edited and promoted. Created and promoted files are read cleanly by the backlog CLI. Risk: ID checks read every branch's file tree, which is slow on repos with very many branches.
<!-- SECTION:FINAL_SUMMARY:END -->
