# 117. Depth is light, never a box

Date: 2027-01-01

## Status

Accepted. Dresses the Sommeil page of [0115](0115-a-night-is-read-against-the-athletes-own-months.md); keeps to the boxless ground of [0113](0113-a-session-is-read-on-one-ground-without-boxes.md).

## Context

The athlete found Sommeil right but flat, and asked for more depth. Two drawings were shown: light and volume alone, or the same with each part on a raised panel. They chose the first.

## Decision

1. **A sky stands behind the head of the page** (`SteelSky`) and goes up with it: night and stars in the dark, a pale dawn in the light. It does not move as the nights are turned.
2. **Drawings are lit from above** (`SteelInk.lit`, `fillLit`): stages, bars, pours. Their hue spills a little under them.
3. **A lane is a groove, a curve is fainter the further back it goes**, and the night read glows.
4. **Every colour is made from the page's own ink**, mixed, never a value written by hand. The sky's own blue leans towards the indigo: with black alone it turned to teal.
5. What is not sure, or not the day shown, does not glow.

## Consequences

- Another page takes its sky with `SteelDayLeaf(sky:)` and its own ink. Only Sommeil has one for now.
- Glows need room around a canvas: `SteelLitCanvas` gives twelve points, no more than `steelTraced` lets show.
