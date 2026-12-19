# 77. A zone is reported on one page

Date: 2026-12-19

## Status

Superseded by [ADR 0078](0078-zone-screens-rebuilt-on-their-mock-ups.md)

Supersedes the declare flow of the zones page (six pages, one question each, after the onboarding's ADR-0032).
Pairs with SHARPIT-WEBAPP ADR-213 (the declaration is the latest reading of a zone).

## Context

« Signaler une zone » asked one question a page: where, what, side, how much, what still works, then a
summary. A pain on the knee took seven touches and five slides, each page resizing the sheet. The athlete
asked for a report that is faster, more fluid, aligned with the web and in Liquid Glass (2026-12-19).

## Decision

1. **One page.** The body fills the sheet (440 pt); a touch names the place and its side, the figure shrinks
   (260 pt) and the questions rise under it: what it is, how much, what still works, then the name, notes
   and plan switch folded under « Nom, notes, prise en compte ».
2. **A pain is chosen ahead** on a new report (`SensitiveZoneDraft.newReport()`): most zones are one, and one
   tap changes it. A pain on the map is reported in three touches: the spot, the level, « Signaler » — the
   kind already set.
3. **Choices are chips on a glass track** (`ZoneChipRow`, `sharpitGlassTrack`), the chosen one ink; the level
   is `CliniqueScale`'s staircase (ADR 0053), pain hue from 4.
4. **The send button says what it records** (« Signaler · Genou gauche · 4/10 », glass, prominent) and, above it,
   the first answer still missing (`ZoneReportGap`). An edit opens the same page, filled.

`SharpitScreenDemo zone-report`, `zone-report-filled`, `zone-report-bottom` show it.

## Consequences

- `ZoneFormQuestion` and the page-by-page transitions are gone; the onboarding keeps its own sheet.
- Seen on the iPhone 17 simulator (blank, filled, bottom). The simulator did not pass taps to the app during
  the check, so the touches themselves were not exercised on screen; the unit tests cover the draft's gaps.
