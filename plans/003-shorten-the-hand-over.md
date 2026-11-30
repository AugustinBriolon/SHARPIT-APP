# 003 — Shorten the mark's flight to 0.4 s

- **Status**: TODO
- **Commit**: 4da7d4c, plus the uncommitted avatar flight (see plan 001's stamp).
- **Severity**: MEDIUM
- **Category**: Easing & duration
- **Estimated scope**: 2 files, 3 lines
- **Depends on**: 001 (after it, no screen copies the duration)

## Problem

Every cold launch now adds to the curtain's own wait (at least 0.6 s) a 0.1 s hold, a 0.55 s
flight and a 0.2 s fade: about 0.85 s before the athlete sees Résumé. The flight is on-screen
movement between two places, which takes a strong ease-in-out; the curve is right, the length is
not.

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:101 — current
static let delay: TimeInterval = 0.1
static let travel: TimeInterval = 0.55
static let duration = delay + travel

/// Eased hard at both ends: it moves from one place on screen to another.
static var animation: Animation { .timingCurve(0.77, 0, 0.175, 1, duration: travel).delay(delay) }
```

## Target

```swift
static let travel: TimeInterval = 0.4
```

Curve unchanged: `cubic-bezier(0.77, 0, 0.175, 1)`, the strong ease-in-out for on-screen movement.
The 0.1 s `delay` stays here; plan 005 decides whether it can go.

## Repo conventions to follow

- The launch is documented in prose in `CLAUDE.md` (repo root of `SHARPIT-APP/`), in the paragraph
  that starts « for at least 0.6 s and at most 3.5 s ». Durations there must match the code.

## Steps

1. `SharpitLaunchSplash.swift:102`: `static let travel: TimeInterval = 0.55` → `static let travel: TimeInterval = 0.4`.
2. `CLAUDE.md`: in the launch paragraph, replace « an arc of 0.55 s eased hard at both ends » with « an arc of 0.4 s eased hard at both ends ». If the paragraph still says the avatar flight was « tried and dropped », replace that sentence with: « Signed in, it flies to Résumé's avatar the same way, the backdrop held until it lands. »
3. `grep -rn "0.55" SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift SHARPIT-APP/Auth/AuthGate.swift CLAUDE.md` → no result about the flight.

## Boundaries

- Do NOT change the curve, the arc (`pose(at:from:to:)`) or the `delay`.
- Do NOT edit any other paragraph of `CLAUDE.md`.

## Verification

- **Mechanical**: `LaunchMarkFlightTests` and `LaunchCurtainTests` pass (command in plan 001). The pose tests do not depend on duration.
- **Feel check**: record signed in and signed out (plan 001's method), tile at 30 fps:
  - The flight spans about 12 frames at 30 fps (0.4 s), not 16–17.
  - The mark still accelerates out of the centre and decelerates into the landing; it never looks like it jumps there.
  - Watch it at full speed too: it should read as one quick gesture, not a trip.
- **Done when**: the flight is 0.4 s and the doc says so.
