# 43. A sport has its own hue

Date: 2026-11-29

## Status

Accepted. Supersedes the rule « a sport is told by its glyph in a round neutral tile, never by a
colour » of [0035](0035-the-shared-components-turn-clinique-in-place.md) and SHARPIT-WEBAPP ADR-085's monochrome sports, on the
iPhone.

## Context

Activité read as a column of identical grey tiles: a swim, a ride and a strength session only differed
by a small glyph. The athlete asked for colour codes per activity (2026-11-29), pointing at apps where
each sport has a coloured tile and a session page takes its sport's tint.

## Decision

- Each sport has one hue (`SharpitSportTone.hue`): run coral, bike amber, swim teal, strength pink,
  hike green, triathlon indigo, other slate — kept apart from the pillars (sleep blue, recovery lime,
  nutrition orange, coach purple), each with a light and a dark value.
- The hue marks a glyph, its tile (the hue at 14 %), a route line and a session's wash when no verdict
  takes it. Text stays ink; a status keeps its pill and the verdict's wash wins over the sport's.
- `SharpitSportTone` stays the one place a view asks; `CliniqueSportTile(sport:)` draws the tinted tile.

## Consequences

- The web still draws sports in ink: its `--sport-*` tokens should take the same values so both read
  alike (a web task).
- Heart-rate zones keep their own blue-to-red scale; a sport hue never stands for an intensity.
