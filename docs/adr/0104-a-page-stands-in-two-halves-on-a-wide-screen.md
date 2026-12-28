# 104. A page stands in two halves on a wide screen

Date: 2026-12-28

## Status

Accepted.

## Context

Every page of the new design sat in one column of 440 pt, centred. On a 13-inch iPad that left more than half the
screen empty. The athlete saw it on the App Store pictures of 1.4: « on n'utilise pas du tout l'espace disponible ».

## Decision

- `steelColumn(_:)` takes a width: `.narrow` (440 pt: forms, docks, first pages), `.reading` (640 pt: a page that is
  one text or one list) and `.wide` (up to 1,180 pt: a page made of two halves).
- `SteelSides` holds the two halves. Under 800 pt they follow each other, as on an iPhone; from 800 pt they stand side
  by side. The first is the answer or the drawing, the second what explains it or comes after. The order never changes.
- Both are layouts, not measured states: right on the first frame, and they follow a window being resized.
- Jour, Semaine, Saison, Santé, sleep, recovery, effort, meals, a session planned or done and the weekly review have two
  halves. The other pages read in one column of 640 pt.
- Jour adds its week under the two halves, shown and not changed there: the room was empty.
- The map at the head of a session stops at 1.8 times its iPhone size and melts at its sides: stretched to the width, the
  course ran out of its head.
- MapKit draws nothing at a scale the screen does not have. The maps asked for 3x and never came on a 2x screen, every
  iPad and some iPhones: they are asked at the screen's own scale, on a larger plate.

## Consequences

- A new page says which of the three widths it has.
- An iPad in two windows, or an iPhone, shows the one column it always had.
