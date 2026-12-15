---
id: decision-1
title: Write Backlog files directly in Swift
date: '2026-12-15T14:02:49Z'
status: proposed
---
## Context

<!-- SECTION:CONTEXT:BEGIN -->
iOS cannot run the backlog CLI, and bundling another project adds a dependency.
<!-- SECTION:CONTEXT:END -->

## Decision

<!-- SECTION:DECISION:BEGIN -->
Parse and write the markdown files in Swift, with conformance tests against the real CLI. Revisit if performance disappoints.
<!-- SECTION:DECISION:END -->

## Consequences

<!-- SECTION:CONSEQUENCES:BEGIN -->
The app must reproduce the CLI format exactly and track format changes. Baseline: CLI 1.57.4.
<!-- SECTION:CONSEQUENCES:END -->

