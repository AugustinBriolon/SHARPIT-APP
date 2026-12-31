# 112. A session to come is read in the same cards

Date: 2026-12-31

## Status

Accepted; its cards and its tinted ground are replaced by [0113](0113-a-session-is-read-on-one-ground-without-boxes.md). Extends [0110](0110-a-done-session-is-read-in-cards-under-four-names.md) to the planned session, supersedes the layout of [0027](0027-the-planned-session-drawer-leads-with-its-steps.md) and the row of muscle signs of [0097](0097-a-session-shows-the-muscles-it-works.md).

## Context

0110 left the session to come on its flat page « for now ». Once the done session stood in cards, the athlete asked for the same logic on the planned one. It was drawn first, for a run, a swim and a lift, and agreed before any code.

## Decision

- **The same head as a done session**: the sport on its disc, its name, « Séance clé », then the day and the hour on a word that changes them.
- **Its own names, in the order one gets ready**: « La séance » (its length, which answers to a touch, its load, its steps or its exercises, why the coach wrote it), « Te préparer » (the place and the sky, what goes before and after, the watch), « Muscles », « Pour te situer » (the last one of the same name), « Cette séance prépare » (its goal).
- **The cards of the done session are used as they are**: the muscles, the goal, the coach's head and button. A card with nothing to say is not there.
- **The place is a choice of two** on the weather's card, for a run or a ride only, kept on the iPhone. Done inside, the sky is not shown. The forecast is taken as outside until the athlete says otherwise.
- **Every change stays where it is read**, nothing leaves before « Garder », and everything the page could do is still in it or in its « … ».

## Consequences

- The goal is read through the desk (`SteelSessionDesk.readGoal`), for both pages.
- A brick has the same cards (agreed on mock-ups the same day). To come: the whole on one line, a card a sport with the change between them, the watch sport by sport, the muscles of the chain, each sport counted for its own load. Its day is changed on a leg's page. Done (`SteelBrickDonePage`): the effort, the sensations and the transitions on one line of faces, asked once every leg is recorded, then the legs with their change, the whole and the muscles.
