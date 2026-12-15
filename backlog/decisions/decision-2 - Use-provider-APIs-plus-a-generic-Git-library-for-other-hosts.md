---
id: decision-2
title: Use provider APIs, plus a generic Git library for other hosts
date: '2026-12-15T14:02:49Z'
status: proposed
---
## Context

<!-- SECTION:CONTEXT:BEGIN -->
iOS has no system git. Hosts differ in API quality.
<!-- SECTION:CONTEXT:END -->

## Decision

<!-- SECTION:DECISION:BEGIN -->
Use documented, stable provider APIs where they exist (GitHub, GitLab). Use a generic Git library for any other Git location.
<!-- SECTION:DECISION:END -->

## Consequences

<!-- SECTION:CONSEQUENCES:BEGIN -->
One third-party library is approved in principle; the specific library needs a spike.
<!-- SECTION:CONSEQUENCES:END -->

