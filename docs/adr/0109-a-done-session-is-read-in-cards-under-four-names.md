# 109. A done session is read in cards, under four names

Date: 2026-12-30

## Status

Accepted. Supersedes the layout of [0094](0094-a-done-session-opens-on-its-course-and-hides-no-figure.md) and amends [0076](0076-fewer-decorations-one-list-of-actions.md) for this page, [0097](0097-a-session-shows-the-muscles-it-works.md) for its muscles and [0101](0101-a-done-session-is-read-before-it-is-opened.md) for its head.

## Context

The athlete compared the page of a swim they had just done with another app's: « ça part dans tous les sens », « ça donne pas envie ». Everything stood at the same level on one white sheet, the heart was in three places (its mean at the top, its line behind a tab, its zones at the very bottom of a swim), and each part had a shape of its own to learn.

On 2026-12-27 they had refused a first page laid out like that app's, and 0094 left cards out. They now ask for that structure in so many words: technical data has to be readable by someone who is not technical.

## Decision

- **Four names, always in the same order, whatever the sport** (`SteelDoneGroup`): « Ton ressenti », « Ta séance », « Ton cœur », « Tes muscles », then what surrounds the session. Only « Ta séance » changes with the sport: a swim's sets, a run's kilometres, a ride's power, a hike's relief, a lift's exercises.
- **One question a card** (`SteelDoneCard`): its sign and its name in slate, one answer, one drawing. A card with nothing to say is not there, nor is a name with no card.
- **The page stands on the tinted ground**, so that the cards lift from it in light as in dark. No other page changes.
- **A figure stands under its name, its unit beside it** (`SteelDoneFigure`): « Allure moyenne, 2:03 /100 m », no longer « 2:03, aux 100 m ».
- **The heart is told in one place**: its line with its mean, its lowest and its highest, the time in each zone on a line of its own, how fast it came down, its drift.
- **A zone has a number, a word and one colour**: « 3, Modéré », the same on the line, in the list and on the effort's steps. Those five colours are kept for the zones: a pace, a relief and the kilometres are drawn in the sport's hue.
- **The effort is one word** (`SteelEffortReading`): the hardest zone in which, or above which, a fifth of the session was spent, with that share beside it. No score out of a hundred: we compute none for a session.
- **The heart's recovery is read from the recording** (`SteelHeartRecovery`): the minute in which it fell the most, starting at or above the session's mean. Nothing is shown when the watch read it less often than every twenty seconds, or when it fell by less than ten beats. It is not judged: a personal value is never good or bad.
- **The muscles are shares out of a hundred, in the sport's hue, and said to be estimated.** A length says how much, so the colour no longer does.
- **The sport's name takes its hue**, darkened by a third of ink to stay readable: the one coloured text of the page.

Left out: the aerobic and anaerobic split (the server does not keep it) and a word on the training trend (« surentraînement »), which one session cannot tell.

## Consequences

- The course still heads the page and takes the colours of the line last chosen.
- The heart leaves the choice of lines; the page with every line together still shows it.
- A session to come keeps its flat page for now.
