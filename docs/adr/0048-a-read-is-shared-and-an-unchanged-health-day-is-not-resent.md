# 48. A read is shared, and an unchanged Health day is not sent again

Date: 2026-11-30

## Status

Accepted

## Context

The API runs on Vercel Functions, billed by active CPU, provisioned memory and invocations. The
Pro plan's $20 monthly credit is the budget, and this cost grows with every athlete.

Vercel's metrics for `sharpit-api` over 14 days, with a single athlete (the developer), showed
two patterns that come from the app rather than from use:

- 3,064 `GET /api/v1/athlete-profile`. About ten callers read the profile independently: the
  root view, the account gate, the display mode, the features, the language sync, two reminders,
  Zones, Goals, Sleep and Today. Most of them read it at launch. `LoadGate` (45 s) stops a store
  from repeating its own read, but not from repeating its neighbours' reads.
- 1,918 `POST /api/v1/health-samples`. Every sync re-reads the last 7 days so that a night filled
  in late still arrives, then sends all 7 days, even when nothing changed.

## Decision

1. Every GET through `URLSession.sharpitData` goes through `SharpitReadShare`:
   - identical reads sent at the same time are sent once (same session, URL and `Authorization`
     header);
   - a 2xx answer is reused for 15 s;
   - only `URLSession.shared` (the app's own session) shares: a session made for a test or with its
     own protocol classes reads the server every time;
   - a non-GET through the transport empties the memory before it is sent;
   - the end of a coach stream also empties it (`CoachChatClient` and `CoachPlanClient` use
     `session.bytes`, outside the transport).

   A read sent before a write cannot refill the memory after that write.
2. `AppleHealthSource` still reads the last 7 days on every sync, but sends only the days whose
   encoded summary (`JSONEncoder`, sorted keys) differs from the one last sent for that account.
   The last-sent summaries are stored per account in `UserDefaults` and pruned to the week.
   Switching Apple Health back on clears them.

## Options considered

### Option A — Share reads in the transport (chosen)

All 66 request sites already go through `sharpitData`, so one change reaches every endpoint, and
callers keep their own `LoadGate` and `ResponseCache`. On the other hand, the reuse window applies
to every GET, including the ones where 15 s of staleness is noticeable.

### Option B — One shared `AthleteProfileStore` injected everywhere

This fixes the profile only. It means touching about ten call sites, some of them outside the
view tree (reminders, app delegate), and it leaves the same pattern in place for every other
endpoint.

### Option C — Server-side `Cache-Control` / `ETag`

A 304 still invokes the function, so it saves bandwidth, not invocations or CPU. Responses also
depend on the bearer token, which rules out a shared CDN cache.

### Option D — Health: compare whole batches instead of days

This is simpler to store, but today's steps change all day, so almost every batch differs and all
7 days would still be sent. Comparing days sends only today.

## Consequences

### Positive

- The launch burst of profile reads becomes a single request. Any GET repeated within 15 s
  (tab changes, sheets reopened) costs no invocation.
- A Health sync with no new data sends nothing. A sync during the day sends today's summary
  instead of 7 days, so the server's upsert work shrinks accordingly.
- The phone uses less radio and battery.

### Negative

- A change made outside the app (web, Garmin push, cron sync) can take up to 15 s to show in the
  app. Pull to refresh within that window returns the remembered answer.
- If the server loses Health days the app already sent, it does not get them back until the day
  changes on the phone or the athlete switches Apple Health off and on.
- A request that bypasses `sharpitData` and writes without emptying the memory would leave up to
  15 s of stale reads. New streaming clients must call `SharpitReadShare.shared.forget()`.

### Neutral

- A screen that leaves while its shared read is still in flight gets `CancellationError` as
  before, but the read itself completes for the other callers.
- The memory key holds the bearer token in process memory only. Nothing is written to disk.

## References

- `SHARPIT-APP/Networking/SharpitReadShare.swift`, `SharpitTransport.swift`
- `SHARPIT-APP/Features/Health/AppleHealthSource.swift`
- [ADR-038](0038-a-known-structure-is-never-a-skeleton-and-kept-answers-paint-first.md) (kept answers paint first)
- Vercel Observability, project `sharpit-api`, 2026-11-16 → 2026-11-30
