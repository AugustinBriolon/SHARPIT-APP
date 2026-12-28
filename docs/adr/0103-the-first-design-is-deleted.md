# 103. The first design is deleted

Date: 2026-12-28

## Status

Accepted. Supersedes [ADR 0089](0089-testflight-offers-the-steel-design-behind-a-switch.md), and [ADR 0085](0085-the-steel-design-is-built-beside-the-old-one.md) on keeping both.

## Context

Two designs stood side by side, a switch between them. Each fix was made twice or forgotten once, a third of the app's code served the one nobody was meant to keep, and the next release moves everyone to the new one.

## Decision

- **Every screen of the first design was read against the new ones**, action by action, before it went. What only it did was given a place first (links to any planned session, the next-morning pain question, a week finished while the app was closed, trips the plan does not fit, load warnings…).
- **All of it goes at once**: the switch, the old tabs, sign-in, consent and first opening, the galleries. Taken away a tab at a time, the old design would have stood half empty for those who still used it.
- **What the pages read with stays in `Features/`**: stores, readouts, drafts, and the shared views (guided strength session, exercise list). A declaration no live code names is deleted, its tests and its texts with it.
- **The tag `first-design` keeps the last commit that held both.**

## Consequences

- About 53,000 lines, 99 files, 1,400 texts and 210 tests are gone.
- TestFlight moves everyone to the new design, and version 1.4 will do the same in the App Store, with no way back but an older build.
- Screen snapshots went with the views they photographed: pages are checked through `SteelDemo`.
- Left out on the athlete's call: the technical pages of effort and adaptation, a session's expert figures (IF, VI, efficiency), the day's timeline and streak. Still to come back in the new design: a triathlon read sport by sport, the review's comparisons, the detail of a night, the days left to recover.
