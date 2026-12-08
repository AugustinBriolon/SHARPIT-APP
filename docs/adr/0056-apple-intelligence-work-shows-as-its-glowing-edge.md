# 56. Apple Intelligence's work shows as its glowing edge

Date: 2026-12-08

## Status

Accepted. Narrows the root `CLAUDE.md` ban on coloured glow; follows `docs/adr/0054` and `0055`.

## Context

The athlete asked for the animation Apple shows while Apple Intelligence works: a light turning
around what is read (Siri's screen edge, Writing Tools' text). On the iPhone the model read a note in
a second or two with nothing on screen, which read as nothing happening.

- The iOS 27.2 SDK has no public API for that effect (SwiftUI, UIKit, FoundationModels searched);
  Writing Tools draws its own, and Siri and Visual Intelligence are the system's.
- The HIG (Generative AI, updated 2026-06-08) asks to « Clearly identify when and where you use AI »
  and, while generating, for specific feedback rather than « Processing… ». It says nothing on
  imitating Apple's visuals, and the App Store marketing guidelines do not either.

Inventory of where Apple Intelligence now touches SharpIt:

| Surface | Who runs it | Glow |
|---|---|---|
| Free coach note → injury / trip / constraint | SharpIt, on-device model | **this ADR** |
| Writing Tools on prose fields | iOS | iOS's own |
| Siri phrases, verdict snippet, entities on screen | iOS | iOS's own |
| Visual Intelligence → « Décrire ce repas » | iOS | iOS's own |
| Meal estimate, lab reports, health narration | not Apple Intelligence (rejected on evals) | — |
| Coach on Private Cloud Compute | waits for Apple (`2026-12-08-pcc-entitlement-request.md`) | to add with it |

## Decision

- `sharpitIntelligenceGlow(isActive:)` (DesignSystem) draws the edge on a view while SharpIt's own
  model reads it: a 1.5 pt iridescent line and a soft halo of the same colours, turning once in 4 s,
  fading in and out with the work. Under Reduce Motion or Low Power Mode the colours stay still.
- It is the one coloured glow allowed, and only for a model at work — never decoration, never on a
  result, never where iOS already draws its own.
- The line under the field says what happens: « Apple Intelligence lit ta note sur l'iPhone… ».

## Consequences

- A future PCC coach answer gets the same edge while it is written.
- The palette is sampled by eye, not Apple's; a public API, if Apple ships one, replaces it.
