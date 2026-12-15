---
id: DRAFT-1
title: Decide the read/write strategy
status: Draft
assignee: []
created_date: '2026-12-15T03:39:51Z'
labels: []
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Front Log must change Backlog files without damaging them, and iOS cannot run the backlog CLI. Choose between writing files directly in Swift and running the CLI somewhere else. CLAUDE.md forbids hand edits, so the choice needs a decision record. Leaning: direct writes with conformance tests against the real CLI.
<!-- SECTION:DESCRIPTION:END -->
