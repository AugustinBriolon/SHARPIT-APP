# 123. Santé answers four questions

Date: 2027-01-01

## Status

Accepted. Replaces the parts under the figure of [0120](0120-sante-says-first-what-is-apart.md); its figure stays.

## Context

Santé was ordered by how a measure is compared: today to its aim, the month to the athlete's own days, the rest to a norm. One organ was read in three places, and nearly every figure had a graph of its own to decipher. The athlete found it held too much and was hard to make out, and asked for the new pages to be easier to see, without their large drawings (2027-01-01). They chose this structure on a mock-up (`maquettes/sante-2027-01/planche-5.png`).

## Decision

1. **Four chapters under the figure** (`SteelChapter`): the day, the weight, the heart, the age. Each has one small sign, taken from its own page, a sentence that concludes, then its figures, three on a line.
2. **The day always comes first.** Of the three others, the one the server watches leads, its conclusion in the colour of what is apart; with nothing to watch, nothing has that colour.
3. **A figure has no graph here.** Its curve is on its page; each figure opens it.
4. **A chapter's sentence opens nothing** (the athlete's call): the day has no page of its own, Jour is that page.
5. **A sentence never goes past what was read** (`SteelChapterWords`, tested): the effort is held to the day's own zone, the heart is called calm only when its norm says so, and an age that can no longer be computed says what it lacks.

## Consequences

- Every measure shown before is still there and still opens its page. The effects of the journal are reached through the journal.
- The small graphs only this page used are gone (`SteelMonthly`, `SteelAgeRule`).
