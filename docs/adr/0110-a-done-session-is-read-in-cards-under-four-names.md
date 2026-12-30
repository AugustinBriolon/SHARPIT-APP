# 110. A done session is read in cards, under four names

Date: 2026-12-30

## Status

Accepted. Supersedes the layout of [0094](0094-a-done-session-opens-on-its-course-and-hides-no-figure.md) and amends [0076](0076-fewer-decorations-one-list-of-actions.md) for this page, [0097](0097-a-session-shows-the-muscles-it-works.md) for its muscles and [0101](0101-a-done-session-is-read-before-it-is-opened.md) for its head.

## Context

The athlete compared the page of a swim they had just done with another app's: « ça part dans tous les sens », « ça donne pas envie ». Everything stood at the same level on one white sheet, the heart was in three places (its mean at the top, its line behind a tab, its zones at the very bottom of a swim), and each part had a shape of its own to learn.

On 2026-12-27 they had refused a first page laid out like that app's, and 0094 left cards out. They now ask for that structure in so many words: technical data has to be readable by someone who is not technical.

A first version was built the same evening from one quick sketch, and refused: too far from what had been asked, and never shown before it was coded. Three directions were then drawn on the athlete's own swim; they chose the one closest to the reference, then saw it drawn for six sports before any code.

## Decision

- **Drawn first, coded after**: a page redone whole is agreed on mock-ups, a sport at a time, and seen by the athlete before it is pushed.
- **Four names whatever the sport** (`SteelDoneGroup`): « Ressenti », « Détails de la séance », « Cœur », « Muscles », then what surrounds the session. A lift shows its muscles before its heart; a race its legs before its details.
- **Only the details change with the sport**: a swim's sets, a run's lines and kilometres, a ride's lines, power zones and stretches of 5 km, a hike's relief and descent, a lift's exercises. A sport shows what its mock-up shows.
- **One question a card** (`SteelDoneCard`): its name in slate, without a sign, one answer, one drawing. A card with nothing to say is not there.
- **The page stands on a dark or tinted ground**, a touch of night at its head, its cards lifted from it and 16 pt from the edges. No other page changes.
- **A figure stands under its name, its unit beside it** (`SteelDoneFigure`). The load stands among them, with how many times a usual day it was.
- **The effort is a ring and a word** (`SteelEffortReading`): the hardest zone in which, or above which, a fifth of the session was spent. The ring is that share of time, never a score. A ride is read on its power, weights have none.
- **A zone has one colour**, the same on the line, on the marks where it begins, in the list and on the ring. Those five are kept for the zones: a pace, a relief, the sets and the kilometres take the sport's hue, the muscles five hues of their own.
- **The heart's recovery is read from the recording** (`SteelHeartRecovery`): the minute in which it fell the most, starting at or above the session's mean; nothing when the watch read it less often than every twenty seconds, or for less than ten beats. How it is worked out is said on the card, and it is not judged.
- **The muscles are shares out of a hundred**, on a ring and as bars, said to be estimated.

Left out: the aerobic and anaerobic split (the server does not keep it), a word on the training trend, which one session cannot tell, and, from the page before, the heart's drift, a hike's kilometres and a set's rest, which no mock-up kept (VoiceOver still says the rest).

## Consequences

- The course still heads the page and takes the colours of the line last chosen.
- The heart leaves the choice of lines; every line together opens from the heart's card.
- A session to come keeps its flat page for now.
