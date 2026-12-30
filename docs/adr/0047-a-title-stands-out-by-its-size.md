# 47. A title stands out by its size

Date: 2026-11-30

## Status

Accepted. Its sizes are replaced by [ADR 0111](0111-text-has-six-sizes.md). Amends the type ramp of ADR-012 (Ink & Lime on SF Pro); ADR-035 kept it unchanged.

## Context

The athlete found pages hard to scan: a section title (18 pt semibold) sat over rows whose names
were 17 pt semibold and whose text was 15–16 pt regular. Titles and text differed by weight alone,
so a page read as one block of text with some of it in bold.

## Decision

- The heading tokens of `SharpitTypography` are spaced by size, at least 3 pt apart:
  page title 30 (was 26), section title 22 (was 18, now scaled as `.title2`), card title 19 (was
  17, now `.title3`). Body stays 16, meta drops from 13 to 12 so captions sit clearly below body.
- Figures (`instrument`, `data`, gauges, hero scores) and labels keep their sizes.
- Every section title goes through `SharpitTypography.sectionTitle` (`SharpitEyebrow` in a
  grouped list, `SharpitCardHeader`, the screens' own section headers), so the change reaches
  them without per-screen edits. A row's name stays 17 pt semibold, Apple's list size.
- Sheet and drawer titles written at 24–28 pt are left as they are: they already stand well above
  their text.

## Consequences

- Sections read as sections on every page; a two-line section title is more likely on narrow
  screens (« Semaine du 30 novembre » with its count fits on iPhone 17).
- Dynamic Type still scales every token through `UIFontMetrics`.
- Pages with long text rows at the accessibility sizes still wrap their controls (the journal's
  steppers); that predates this change.
