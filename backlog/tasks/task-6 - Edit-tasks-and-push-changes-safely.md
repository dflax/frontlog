---
id: TASK-6
title: Edit tasks and push changes safely
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-15T03:39:52Z'
updated_date: '2026-12-15T19:25:48Z'
labels: []
milestone: m-0
dependencies:
  - TASK-5
documentation:
  - docs/prds/front-log-PRD.md
  - docs/rfcs/261214-front-log-RFC.md
ordinal: 6000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Viewing alone does not unblock work, and agents change the same files concurrently. Covers FR-040 to FR-047, including editing plan, notes and final summary (FR-044).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Editable fields and checklist items can be changed and comments added
- [x] #2 Each change appears as a commit on the selected branch
- [x] #3 Conflicting remote changes are detected and nothing is silently overwritten
- [x] #4 Unsent changes are kept and can be retried or discarded
- [x] #5 Branch can be chosen and is remembered per repo
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. Workspace.edit builds one commit per change set via the host clients.
2. Detect a moved branch; keep unsent edits for retry or discard.
3. Edit form, status menu, checklist toggles, comments.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Commit, conflict, retry/discard and per-repo branch memory are covered by core tests against an in-memory host and stubbed GitHub and GitLab REST. A status change from the detail screen is a UI test.
AC 1 stays open until the edit form has a UI test. A live push to a real repo is still to be done by a person after signing in.
<!-- SECTION:NOTES:END -->
