# Backlog.md file format

What Front Log relies on, observed from Backlog.md CLI **1.57.4**.

## Where files live

| File | Purpose |
|---|---|
| `backlog/config.yml` | Project configuration. May instead be `.backlog/config.yml` or a root `backlog.config.yml` |
| `<dir>/tasks/task-N - Title-slug.md` | Active tasks. Subtasks are `task-N.M` |
| `<dir>/archive/tasks/` | Archived tasks, same file names |
| `<dir>/drafts/draft-N - ...md` | Drafts (`DRAFT-N`) |
| `<dir>/decisions/`, `<dir>/milestones/` | Decision records and milestones |

A root `backlog.config.yml` names the directory with `backlog_directory`. Statuses come from
`statuses` (the last one is the final status) and the ID prefix from `task_prefix`.

## A task file

```markdown
---
id: TASK-1
title: Example
status: To Do
assignee:
  - '@name'
created_date: '2026-12-15T14:03:07Z'
updated_date: '2026-12-15T14:03:07Z'
labels:
  - human
dependencies: []
priority: high
ordinal: 1000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Text
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 First
<!-- AC:END -->
```

Other sections follow the same pattern: Definition of Done (`DOD`), Implementation Plan
(`SECTION:PLAN`), Implementation Notes (`SECTION:NOTES`), Comments (`COMMENTS`) and Final Summary
(`SECTION:FINAL_SUMMARY`). Strings are single-quoted when YAML needs it. Optional keys include
`due_date`, `milestone`, `references`, `documentation`, `parent_task_id` and `type`.

## Rules Front Log follows

- An unedited file is written back byte for byte.
- An edit replaces only the lines of the changed field or section; unknown keys and text survive.
- Changing a title renames the file the way the CLI does.
- Every edit sets `updated_date`.

## Clean Up

`backlog cleanup` only runs in an interactive terminal. Front Log reproduces it: tasks in the final
status are moved to `<dir>/archive/tasks/` with their file names, optionally only those not updated for
a number of days. The CLI's age appears to count from `updated_date`, not `created_date`.
