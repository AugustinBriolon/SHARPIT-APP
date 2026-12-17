# 73. A morning change shows what moves, and the proof

Date: 2026-12-17

## Status

Accepted

## Context

The morning card read « Endurance 75 min → Tempo 75 min ». The blocks, the target and the load were not on
it, and nothing said which measures justified the change. « Ce qui a changé » had the same gap once accepted.

## Decision

1. The card's title is the change itself: « 3 × 8 min tempo ».
2. A table under it gives each figure that moves, before and after, as the server sends them (SHARPIT
   ADR-200). `SessionChangeTable` draws it on the card and in « Ce qui a changé ».
3. « Voir le détail » opens on the body's figures, each with the athlete's own range and a tick or an arrow
   (`BodySignalList`), then both versions' steps.
4. Without these fields, an older server or an older change reads as before.

## Options considered

- **Everything behind « Voir le détail ».** The card would still hide what changes. Rejected.
- **Colour for a figure out of range.** An arrow and its words say it without another hue. Rejected.

## Consequences

- The card is taller by two to four lines.
- The wording is the server's: a new figure needs no app update.
