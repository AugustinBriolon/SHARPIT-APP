# 116. A month of nights comes in one answer

Date: 2027-01-01

## Status

Accepted. Extends [0102](0102-a-page-seen-once-never-waits-again.md) for the Sommeil page of [0115](0115-a-night-is-read-against-the-athletes-own-months.md); goes with SHARPIT-WEBAPP ADR-255.

## Context

Two sections of Sommeil came a moment after the rest, on opening and on turning to another date. The nights kept on the iPhone were older than the sections, and each date turned asked for about fourteen things, the neighbours one after the other: a quick finger was always ahead.

## Decision

1. **`SteelDayStore.nights` holds the nights gone by, whole**, from `/api/v1/sleep/nights`: thirty-one in one answer, kept on the iPhone and recalled at launch before any network.
2. **A past night asks for nothing when it is opened.** The month before is asked for seven nights ahead of the last one known, in one call.
3. **Today keeps its own read**, which also says tonight. A kept copy without its months borrows the month's.
4. The month is read again after ten minutes, after something was written, or pulled down; two wanting it at once share one answer.
5. **The course is there from the first frame**: the night's totals laid out at once, the watch's own record put in its place ahead of the finger, three nights on each side.

## Consequences

- Twenty-one nights turned one by one make no call after the opening; a test counts them.
- Against a server without the route, the nights are read one by one as before.
