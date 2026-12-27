# 94. A done session opens on its course and hides no figure

Date: 2026-12-27

## Status

Accepted. Amends [0087](0087-the-new-pages-take-the-shipped-look-and-one-system-bar.md).

## Context

The athlete found the page of a done session confusing: five figures out of six were buttons and looked like the sixth, and the kilometres and the other figures stood behind a door and a fold. They then sent a recording of another app's page and asked for its design and its features to inspire ours.

## Decision

- **Figures are read, choices are controls.** The line is chosen in the system's segmented control right above it.
- **The course is the head of the page**, from edge to edge under the bar, melting into the page; the name, the hours and the place stand under it, without a popover.
- **A line has marks** (`SteelChart`): the athlete's own zones for heart and power, round values for the rest, and the time below.
- **The open map carries the line**: a finger on it walks the route. All lines also stand together on one page and answer the same finger.
- **Zones and kilometres are tables**, with the values a zone runs between.
- **A session is shared as a poster**: on its map, on ink, or with no background. It is a PNG, and Apple's map keeps its name on it.

Left out: cards around each part and a badge out of 100 (our look has neither), the order of the lines set by hand, and what we do not measure: the heart in the minutes after the session, and the share of each muscle in a run.

## Consequences

- `SteelRouteDrawing` draws the route for Jour, the page and the posters; `SteelPosterStrip` slides the posters of a session and of the body.
- A session linked to the plan wears the plan's name, so its title is only edited in place without one.
- The map of the head is asked from Apple once per launch, beside the smaller one of Jour.
