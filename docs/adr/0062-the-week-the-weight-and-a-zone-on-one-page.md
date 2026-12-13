# 62. The week, the weight and a zone, redrawn

Date: 2026-12-13

## Status

Accepted. Changes the week page and the weight wheel of `docs/adr/0060`, and replaces the zone
sheet's one-question-a-page flow of `docs/adr/0059` and `docs/adr/0060`.

## Context

The athlete found three onboarding screens weak and was not convinced by how a pain is declared
(2026-12-13). On screen: the flame carried an orange halo, which the design system forbids, and its
steppers sat far from the figure they change; the preferred days were heavy lime keys in a grey tray,
with a « 3 / 7 » unrelated to the count above; the weight's wheel was three flat rows boxed in a card,
unlike the height's ruler beside it; a zone took four to five pages (kind, since when, pain, what it
allows, summary), and rated pain on a notched track while the rest of the app rates on the staircase
(`docs/adr/0053`).

## Decision

- **Flame.** One flame, no halo and no side flames. It grows and turns from yellow to deep orange with
  the count, and a soft light at its foot rises with it — never a second shape, which read as a flame
  in a flame. The steppers flank the figure.
- **Preferred days.** Seven discs with the day's initial, no tray; a preferred day is a lime disc. A
  drag still paints. The days chosen are written out (« Mar · Jeu · Sam ») where « 3 / 7 » was.
- **Weight.** The same vertical wheel, on the sheet itself: five rows, the middle one large with its
  unit beside it, the others shrinking and fading continuously with their distance from the middle
  (`SharpitWheelPicker`, a `visualEffect` read from the scroll view's bounds).
- **A zone is one page.** `OnboardingZoneSheet` shows the kind, the side of a paired part, and — for a
  pain or an injury in progress — the pain on `CliniqueScale` (compact, coloured from 4), « Depuis
  quand » and « Ce que tu peux encore faire » as chips. « Ajouter » is docked and needs the kind and
  the side only (`OnboardingInjuryDraft.isComplete`); an unrated pain is noted at the threshold, as
  the note already did. `ZoneQuestion` is removed.

## Options considered

### Option A — One page with optional detail (chosen)
One tap on the kind is enough to tell the coach; the detail is visible, not hidden behind pages.
Cost: some zones will be declared without a rating.

### Option B — Keep one question a page, shorten it
Every answer stays required, but a zone still costs four taps and three page changes, on a step most
athletes skip.

### Option C — Seven small flames, one per session
Reads as a streak counter, and the athlete had asked for a single flame.

## Consequences

### Positive
- A zone is declared in one tap and one button; the pain scale is the app's own.
- No coloured glow left in the wizard.

### Negative
- Pain, onset and impact may be missing from a note: the coach reads severity 5 and no start date.
- Chips for the impact drop the one-line explanation each rung had.

### Neutral
- `NotchTrack`, `ZoneLadderRow` and `ZoneChoiceTile` stay: Santé › Zones still uses them.

## References
- `docs/adr/0053`, `docs/adr/0059`, `docs/adr/0060`
