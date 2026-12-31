# 113. A session is read on one ground, without boxes

Date: 2026-12-31

## Status

Accepted. Amends [0110](0110-a-done-session-is-read-in-cards-under-four-names.md) and [0112](0112-a-session-to-come-is-read-in-the-same-cards.md): their names, their order and their parts stand, their cards and their tinted ground go.

## Context

Seen in the app, the athlete liked the new session pages but found them set apart from the rest: bordered cards on a tinted ground, where every other page is laid flat. They asked for the same sections, better fitted, without losing the depth the cards gave.

Drawn on the real pages and refused, in this order: a hairline between the parts, tiles without a border, one section in two on a lighter ground (« j'aimais bien quand il y avait une seule couleur »). Kept: one ground, the gaps alone, and sizes that set the depth.

## Decision

- **One ground, the app's own**, and its 24 pt margins. No card, no line between two parts, no tint. Hairlines stay between the rows of a true list: steps, exercises, legs.
- **The gap says what belongs together**: 12 inside a part, 40 between the parts of a section (`SharpitSpacing.part`), 60 between two sections (`SharpitSpacing.chapter`).
- **The depth is in the sizes** (`SteelLead`): a section of measures opens on its answer at 52 pt, a muscle's name at 34. A session is told by its distance, by what was lifted, else by its length; a race by its time (`SteelDoneFigure.opening`). The other figures stand under it, three to a row, each over its name.
- **How it felt belongs to the head**, right under the day, without the title « Ressenti »: a gap as wide as the others left it far from everything.
- **The figures come before the plan's score**, so that the section opens on them.
- **Drawings are larger**: a line 200 pt high that starts at the edge of an iPhone's screen, the body as tall as half of it. The edge itself still answers to the way back.
- **The sport's sign is tinted, beside the name**, as on every row of Semaine.

## Consequences

- `SteelSessionPart` and `SteelSessionSection` replace the card and its group; `steelPage` has one ground again.
- The pages are longer.
- The App Store picture of a run's page shows the old layout: it is to be taken again.
