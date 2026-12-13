# 64. A session's shape, and a zone declared in one tap

Date: 2026-12-13

## Status

Accepted

Amends [ADR-0027](0027-the-planned-session-drawer-leads-with-its-steps.md) (the order of a session's page) and
[ADR-0062](0062-the-week-the-weight-and-a-zone-on-one-page.md) (a zone on one page).

## Context

The athlete's review of 2026-12-13 named three things. A proposed session never showed its
steps, only one block: the server built the breakdown from the coach's prescription in the
wrong shape (fixed in SHARPIT-WEBAPP `0a556d54`). The session's page, shared by Plan's drawer
and the onboarding's proposal, read as light: a list of lines, the coach's reason at the foot.
And declaring a zone still felt heavy: one page holding the kind as three long rows, the side,
a pain scale, two groups of chips and « Ajouter », for what is usually « my knee hurts ».

## Decision

We will draw a session's shape above its steps: one bar a step, a repeated set unrolled, as wide
as the step lasts and as tall as it is hard (`SessionShapeBar`), read from the `kind` and
`seconds` the server now sends with each endurance step. The coach's reason moves under the
title; a step leads with its length and its target sits in a capsule.

We will declare a zone in one tap: the sheet opened from the silhouette holds the place, its
side (already answered by the finger) and three tiles — Douleur, Blessure en cours, Ancienne
blessure; a tile adds the zone and closes the sheet. The zone's chip under the silhouette opens
the same sheet with what sharpens it (pain, since when, what it still allows), « Enregistrer »
and « Retirer ».

## Options considered

### Option A — Keep one page per zone (ADR-0062), shorten its copy
One sheet to learn. Still five groups on screen for an answer that needs one tap, and
« Ajouter » stays below the fold on a small iPhone.

### Option B — One tap to add, details behind the chip (chosen)
The common case is two taps (silhouette, tile). The details are optional and reachable; the
coach gets a default severity (the pain threshold) until they are given. A zone added by
mistake costs a chip tap and « Retirer ».

### Option C — Intensity blocks coloured by zone for the session's shape
What the web mock-up draws. A step carries no zone, only a kind and a target in words, so the
colours would be invented. The bar's height reads the kind instead.

## Consequences

### Positive
- Declaring a zone takes two taps instead of a page and a button.
- A session's structure is read at a glance, in Plan and in the onboarding, from one component.

### Negative
- A zone added in one tap carries no pain figure: its note is written with the threshold (5)
  until the athlete opens the chip.
- No shape for strength, distance-only steps or an older server: the bar is left out.

### Neutral
- `PlannedSessionSummary` changes for every athlete, not only in the onboarding.

## References
- SHARPIT-WEBAPP `0a556d54`, `6d76022b`
- `SHARPIT-APP/Features/Plan/CLAUDE.md`, `SHARPIT-APP/Features/Onboarding/CLAUDE.md`
