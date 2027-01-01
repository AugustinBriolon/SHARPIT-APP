# 119. A session's start is read as the clock on the wall

Date: 2027-01-01

## Status

Accepted. The app's side of SHARPIT ADR-258.

## Context

The server holds a session's start as the athlete's wall clock written in UTC. The app read it as an instant and showed it in its own zone: a Garmin session of 17:52 stood at 18:52, two hours late in summer, and a late one fell on the next day. Sessions written by hand were sent as the instant, which hid it for them alone.

## Decision

1. **A start is turned into a true instant as it is decoded** (`Date.sessionStart`), in the lists, the detail, the records, a goal's sessions and a zone's. Everything after works on ordinary dates.
2. **A window or a page is asked for in the server's own terms** (`APIDate.wallClock`).
3. **A start is sent with its offset** (`APIDate.withOffset`), as Apple Health's are: the server keeps the hour as written, whatever zone it believes the athlete in.

## Consequences

- A new answer that holds a session's start must decode it with `Date.sessionStart`, never `fromAPI`.
- A session done in another zone reads at the hour it was done there.
