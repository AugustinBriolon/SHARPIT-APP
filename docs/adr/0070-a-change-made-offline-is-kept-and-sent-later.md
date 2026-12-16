# 70. A change made offline is kept and sent later

Date: 2026-12-16

## Status

Accepted

Amends [ADR-0048](0048-a-read-is-shared-and-an-unchanged-health-day-is-not-resent.md).

## Context

Reads already work offline: every screen paints its last answer (ADR 0021, ADR 0038). Writes did
not. A change showed on the tap, `SharpitRetry` tried for about seven seconds, then the change was
put back or lost: a check-in filled in on a plane, a food logged in a basement. The same happened
with a network when the app was closed within those seconds.

ADR 0048's memory of reads also answered the reads that ask whether something moved. A week being
written, and a coach answer being recovered, stood still for up to fifteen seconds at a time.

## Decision

`SharpitOutbox` keeps on the iPhone the writes the network stopped, and sends them in order.

- A store opts in with `SharpitRetry.run(keptAs:)`. The request is written down at the first
  failure of the network, so closing the app loses nothing. When the tries run out,
  `SharpitOutbox.Kept` is thrown and the store keeps what it shows.
- The key says what the write is about: `.whole` (a day's journal) replaces the one before it,
  `.change` (a session's fields) is sent after it.
- It is sent when the network comes back, when the app comes to the front, at 3, 15 and 60 s, and
  before the next read, so a screen never reads the server as it was before the athlete's change.
- A write never overtakes one that waits. The network, a 401, a 429 or a 5xx stops the pass; a
  refusal drops that write and is said in a toast. Nothing older than fourteen days is sent.
- The token is never written down. The file is protected until the first unlock, excluded from
  backups, and erased with the account (`LocalAccountData`).
- Only a write that can be sent twice without harm is kept: the day journal, the morning check-in,
  a session's feeling, the training mode, an edit, move or deletion in the plan, and the food log,
  whose entries carry an id chosen here (SHARPIT ADR-198).
- A read that polls passes `isFresh: true` and is never answered from memory.

## Options considered

- **SwiftData models synchronised both ways.** Full offline editing, at the price of a second
  source of truth and conflict rules for every model. Rejected.
- **A background `URLSession` upload.** The system sends even when the app is closed, but the token
  lives sixty seconds: the upload would leave with an expired one. Rejected.
- **An outbox of requests (chosen).** One file, one queue; each store opts in with one argument.

## Consequences

- Creating a session, an activity or a goal, the coach, and the pain answer after a session still
  need the network: sent twice, they would exist twice.
- The last write wins. A day's journal edited on two devices while one is offline keeps the version
  sent last.
- Offline and after a relaunch, Plan paints its last answer from the server: a session moved
  offline shows its old day until the network is back. The move itself is not lost.
- A kept check-in is accepted by the server for its own day and the day after, no later.
