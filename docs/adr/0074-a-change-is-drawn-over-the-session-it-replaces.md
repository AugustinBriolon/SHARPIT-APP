# 74. A change is drawn over the session it replaces

Date: 2026-12-17

## Status

Accepted

Amends [ADR-0073](0073-a-morning-change-shows-what-moves-and-the-proof.md) and
[ADR-0064](0064-a-sessions-shape-and-a-zone-in-one-tap.md).

## Context

The athlete's review of the day: the detail and « Ce qui a changé » listed the figures in words. Two
columns of text had to be compared in the head, « 67 à 73 ms » did not say how far 58 is, and the page
opened once accepted was not the one read before accepting. The server sent sentences, so the app had
nothing to draw.

## Decision

1. **One drawing, two versions** (`SessionCompareChart`). The old session is an outline, the new one
   filled in the sport's hue, on the same axes. Width is time and height what a minute costs, so each
   area is the session's load. The server sends the steps (SHARPIT ADR-200, `shapes`).
2. **The change is the title, its figures follow** (`SessionChangeFigures`): the new value large, by how
   much, the old one under it. A figure the title already gives is not repeated.
3. **Each measure is drawn over the athlete's own range** (`BodySignalList`): two weeks on the line, four
   weeks under a finger after a tap. What is out of range comes first, with an arrow, a word and the
   « watch » colour.
4. **One page for both moments** (`SessionChangeSheet`): opened from the proposal it carries the two
   answers; opened from the session it says when it was changed.
5. On the session's page the déroulé drops its own bar while the change's card draws the same session.

## Options considered

- **Two charts, one above the other.** The eye has to travel and compare. Rejected.
- **Height as a share of threshold.** Endurance and tempo are 12 points apart: the change barely shows,
  and the area means nothing. Rejected.
- **A « before / after » switch.** Hides one version to show the other. Rejected.
- **Only words for a figure out of range (ADR-0073).** Kept, with the status colour the app already uses.

## Consequences

- Strength has no steps in time: it keeps the figures (sets, volume, length, load) without a drawing.
- A change accepted before this day, or an older server, shows its figures only.
- `SharpitScrubChart` drops the wash under a line drawn over a band, in Corps too.
