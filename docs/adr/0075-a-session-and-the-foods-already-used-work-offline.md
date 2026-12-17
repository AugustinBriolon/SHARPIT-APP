# 75. A session and the foods already used work offline

Date: 2026-12-17

## Status

Accepted

Extends [ADR-0070](0070-a-change-made-offline-is-kept-and-sent-later.md) (writes kept offline) to the reads
they need.

## Context

The athlete, in airplane mode: a planned session opened from Résumé showed its title and a few figures, not its
steps. The week was on the iPhone, with every step, but kept under its window (« Monday..Sunday »), and the
drawer looked under the session's own day only. A food could not be logged either: the search, « Mes
aliments » and « Mes repas » all asked the server, and the recent foods were kept per day.

## Decision

1. **Every session read is kept on its own**, under its id, as the server sent it (`ActivityDiskCache`
   `.plannedSession`), whatever window it came in. Résumé's drawer, its prescription and a brick's legs open on
   it, and its edits work (they wait in the outbox). Résumé reads the next 14 days, not 7, so they are kept.
2. **The foods already used are kept** (`FoodShelf`): the recent foods of every day read (80 at most, newest
   first), the own foods and the saved meals.
3. **Offline, a search looks through them**, accents and case aside, and says it is offline. A food picked is
   logged as any other: the server needs only its id and the grams, so the outbox sends it later.
4. **A saved meal or the day before is logged food by food offline** (the batch the outbox keeps), the day
   before from its copy on the iPhone.

## Options considered

- **Bundle the Ciqual table in the app.** Any generic food offline, but 3,000 foods to ship and keep in step
  with the server's. Not now.
- **Cache every search answer.** Only the exact words typed would come back. Rejected.

## Consequences

- Offline, only foods already used on this iPhone can be found; a new food still needs the network.
- A session edited elsewhere since it was kept shows its older version until the network is back.
