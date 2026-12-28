# 89. TestFlight offers the steel design, behind a switch

Date: 2026-12-26

## Status

Superseded by [ADR 0103](0103-the-first-design-is-deleted.md). Superseded [ADR 0085](0085-the-steel-design-is-built-beside-the-old-one.md) on one point: « TestFlight and the App Store never show it ».

## Context

Every lot of the steel design but the last (widgets, icon, release) is built, and what is fixed or added now goes there first. Seen in Debug builds only, none of it could be tried from TestFlight (the athlete's call, 2026-12-26).

## Decision

- **TestFlight offers the design, off at first**: Paramètres → « Nouveau design », and « Toi » to go back. Debug builds keep it on at first.
- **The App Store never shows it.** `SteelShown` is true only where the design is offered, so a choice kept from a TestFlight build does nothing in a copy from the store.
- **StoreKit says which copy this is** (`AppDistribution`), and its last answer is kept: a launch draws one design at once. Without an answer, the last one stands.
- The gallery of pieces and the demos stay in Debug builds.

## Consequences

- App Review runs in the sandbox too, so a reviewer sees the switch: the review notes name it.
- The first launch after an install from TestFlight shows the row once StoreKit has answered.
- A copy moved from TestFlight to the App Store may draw the steel design until StoreKit answers at its first launch.
- The steel pages now run in Release builds, where they had only been compiled.
