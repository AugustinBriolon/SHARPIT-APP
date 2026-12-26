# 85. The steel design is built beside the old one, and the app asks for iOS 26

Date: 2026-12-23

## Status

Accepted. [ADR 0089](0089-testflight-offers-the-steel-design-behind-a-switch.md) opens it to TestFlight. Will supersede [ADR 0035](0035-shared-components-turn-clinique-in-place.md) once its last lot removes the Clinique screens.

## Context

The athlete approved a new identity on mock-ups: brushed steel, Liquid Glass on what is touched, engraved marks, Geist, and three pages of time (Jour, Semaine, Saison) in place of five tabs. The layouts change, not only the colours, and the features hold about 85,000 lines.

Three facts shape how it can enter the app:

- Every push to `main` that touches the app uploads to TestFlight, so a half-finished design reaches testers.
- ADR 0035 found that a screen in one look borrowing components of the other needs a bridge for each, and leaves mixed content. It answered by restyling the shared components in place, which worked because layouts did not change.
- The minimum was iOS 18, where glass does not exist: 21 checks drew a flat stand-in. In this design the glass word is how a sentence is answered, so the stand-in would be a second design to draw and check on every page.

## Decision

We will build the new design in `SHARPIT-APP/Steel/`, over the existing stores, clients and links, and leave the Clinique screens untouched until the last lot deletes them.

- A steel page uses only steel components, and no Clinique screen uses one. There is no bridge.
- Until it is released, the steel design is reachable in Debug builds only, where it is on at first: Paramètres → « Nouveau design », or `-SharpitSteelGallery YES` for the gallery of foundations. TestFlight and the App Store never show it.
- The app asks for iOS 26. iPhones that cannot run it, the XS and XR among them, keep the last version they have.
- Components are native first: the switch is a `ToggleStyle`, the rule is a `ScrollView`, the buttons are `ButtonStyle`s, so VoiceOver, momentum and Dynamic Type come from the system.
- The font is Geist, bundled with its SIL Open Font License. The brushed steel is a picture, since it never moves.

The lots and their order are in the project plan of 2026-12-23: foundations, Jour and Semaine, sessions, strength, season, body, food and journal, coach, first opening and Pro and settings, then widgets, icon and release.

## Options considered

### Option A — Restyle the shared components in place, as ADR 0035 did
- Pros: the whole app moves together, no duplicate code.
- Cons: every page would take steel inside a layout made for white cards; testers would live in it for the whole build.

### Option B — A long-lived branch
- Pros: `main` never holds two designs.
- Cons: the repository works on `main` only, and fixes to the shipped app would have to be merged again and again.

### Option C — Beside the old one, hidden (chosen)
- Pros: `main` stays releasable at every commit, and each page is drawn for steel from its first line.
- Cons: two designs in the code until the last lot, and view-level fixes made meanwhile must be made twice.

## Consequences

### Positive
- The shipped look cannot change by accident.
- One design to draw: glass is always there.

### Negative
- Any update released before the new design is finished also leaves iOS 18 to 25 behind.
- The fallbacks for iOS 18 in the Clinique screens are dead code until those screens go.

### Neutral
- The web app keeps its own look; the steel tokens are not generated from the web's.

## References
- ADR 0008 (Apple's guidelines win), ADR 0046 (glass is chrome and controls), ADR 0076 (flat sheets)
