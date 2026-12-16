# 72. No session replay, and a tab's stores read when it opens

Date: 2026-12-16

## Status

Accepted

## Context

The App Launch template of Instruments, on an iPhone 16 Pro with a Release build, showed two costs
on the main thread that no simulator run had shown:

- Sentry's session replay, sampled on errors only, still draws the whole screen every second to
  have the last thirty seconds at hand: 65 ms each time, about eight frames at 120 Hz, always.
- `SanteView.init` made stores that decode their kept answers. SwiftUI calls it with every pass of
  `RootView`: 220 ms at launch with the tab closed, then 115 ms when the tabs were drawn again.

## Decision

- Session replay is off, on errors too. Crash reports, breadcrumbs, logs and MetricKit stay.
- Santé's stores live in one holder (`SanteStores`) and each is made the first time the page asks.
  A view's `init` never reads the disk or decodes.

## Options considered

- **Keep the replay at a lower frame rate or quality.** The SDK keeps the same main-thread drawing;
  the pause would be rarer, not gone. Rejected.
- **Decode in a task after the page shows.** Santé would open on a placeholder, against ADR 0038.
  Rejected.

## Consequences

| Main thread | Before (2 runs) | After (1 run) |
| --- | --- | --- |
| First frame rendering | 287 ms | 207 ms |
| First 3 s | 1,220 to 1,332 ms | 884 ms |
| 6 s at rest | 481 to 486 ms | 80 ms |

- A crash no longer comes with a film of what led to it.
- Santé pays its reads when it is first opened. That first opening was not measured.
- Scrolling was not measured: it needs a hand on the phone.
