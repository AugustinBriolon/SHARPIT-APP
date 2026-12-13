# 59. The account is the last thing the first run asks, and a tap is an answer

Date: 2026-12-13

## Status

Accepted. Changes the order and four pages set by `docs/adr/0058` (one question a screen stays);
replaces the week page of `docs/adr/0031` (effort first); builds on `docs/adr/0046` (glass on controls).

## Context

The athlete ran `docs/adr/0058`'s first run on their iPhone on 2026-12-13, beside its design canvas,
and found the two apart:

- **The account still came before the consents**, three pages from the end. Everything the wizard
  asks before it is already kept on the iPhone (`OnboardingDraftFile`) and replayed once an account
  exists; the consents were the one answer left on the account's side.
- **« Ton objectif » had a choice made for the athlete** (« Une course ») and a button to confirm it.
- **The goal's detail asked for typing**: a name, an aim, a place for a race; a name, a value and a
  unit, all free text, for a figure.
- **The week page was not the canvas's**: four rows of intensity, then a count that had to equal the
  number of days chosen. The canvas draws a count under a flame and days that are preferences.
- **The rows carried no hue** on « Ce que tu suis aussi », and Corps listed zones as rows above the
  silhouette where the canvas shows chips under it. The canvas, for its part, had no health grounds.
- **The ruler said « touche le chiffre »** and a tap typed nothing.
- **The welcome's rising lines stopped at four rows and a half**, leaving the lower half of the page empty.
- **No weight is asked.** The athlete wants it.

## Decision

We ask the account last, and we take a tap for an answer wherever a tap can be one.

- **Order.** … Corps → Confidentialité → Compte → Sources → Première semaine. The consents are chosen
  before sign-up and kept in the draft (`OnboardingDraft.consents`); the account's first writes are
  the consents, then the health data they allow, and the wizard reopens on Sources with the week
  already being written. `OnboardingStore.accountSteps` is now `[.sources, .firstWeek]`: only what
  cannot exist without the server follows the account.
- **Objectif** shows three rows, none chosen, and no button (`OnboardingStep.advancesOnChoice`). A tap
  shows the choice for a quarter of a second and moves on; coming back to the page clears it
  (`OnboardingStore.chosenGoal`).
- **A race** is a discipline, a distance and a day, as chips and one date field. **A figure** is one
  of seven presets read from the sports practiced (`OnboardingMetricPreset`: VMA, FTP, 100 m, squat,
  bench, deadlift, pull-ups) and its value on the ruler. Nothing is typed; a name, a place, an aim
  and any other figure are set later in Objectifs.
- **Ta semaine** is a count, 1 to 7, nudged around a flame that grows and warms with it, and the
  days the athlete prefers. The two are independent: the server stores them apart
  (`targetSessionsPerWeek`, `availableWeekdays`) and the intensity it keeps follows the count
  (`TrainingIntensity.matching(sessions:)`). The page proposes three sessions spread for recovery;
  skipped untouched, the proposal is dropped.
- **Hues.** A row on Objectif, « Ce que tu suis aussi » and Confidentialité carries its glyph on a
  tile in its pillar's hue; chosen, the tile fills and the row takes 8 % of the hue under an ink line.
  The title stays ink (`MotivationRow`, `OnboardingConsentCard`).
- **Corps** puts the silhouette first, the declared zones as chips under it, then the health
  grounds. The canvas gains the grounds and their stage sheet.
- **Controls.** The sex is chosen under a glass thumb that follows the finger
  (`SharpitSegmentedChoice(hasGlassThumb:)`); a date field carries a calendar; a tap on the ruler's
  figure opens the number pad; endurance's four sports sit two by two.
- **The welcome's lines** fill the height between the headline and the buttons
  (`ProPerkConveyor(fillsHeight:)`).

## Options considered

### Option A — The account after the first week (the canvas's first order)

The athlete sees their week, then signs up to keep it. This is the strongest reason to create an
account, and what the athlete first drew. `/api/v1/coach/plan` needs an authenticated athlete, a
stored profile, the AI consent on record and a rate limit per account; StoreKit purchases must be
tied to an account too. It needs an anonymous, rate-limited generation route on the server and a
migration of the draft into it. Not rejected: left for a server decision the athlete has not made.

### Option B — The account as the last question, the consents before it (chosen)

Works with the draft and replay the app already has, with no server change. Sources and the first
week still follow the account, since both are the server's.

### Option C — Keep 0058's order

The account three pages from the end, the consents after it. No work, and the athlete's remark stays.

### Option D — Ask the weight on the height page

Wanted by the athlete. The server has no route that takes a typed weight: `DailyHealth.weightKg` is
written by Apple Santé's upload (which links Apple Santé as a source) and
`BodyCompositionMeasurement` by Withings and Renpho, whose `source` enum has no manual value. Sending
it as an Apple Santé sample would record a source the athlete never linked. Rejected here; it needs a
`MANUAL` source and a write route on the server first.

## Consequences

### Positive
- Every answer before the account stays on the iPhone, the consents included: one write order
  (consents, then health data) holds for a sign-up after the wizard and for a wizard signed in.
- A race or a figure is declared without the keyboard, in three taps and a date.
- The week page no longer holds « Continuer » for a count that differs from the days chosen.

### Negative
- Consents are chosen before the account exists: their server timestamp is the replay's, a few
  seconds to minutes later than the tap.
- A figure outside the seven presets, or a half unit (15,5 km/h), cannot be declared in the first run.
- Skipping Objectif after coming back from « Garder la forme » with an account leaves that goal
  created (unchanged from 0058).
- `SharpitSegmentedChoice` has two thumbs, ink and glass, until the other screens are moved to one.

### Neutral
- Draft files written by 0058's build decode: `consents` is optional, and a draft left on an account
  step still reopens on the account page. A draft left before the consents opens the signed-in
  wizard on Confidentialité.
- 12 or 13 dashes, as before.

## References
- `docs/adr/0058-the-first-run-asks-one-question-a-screen.md`
- `docs/adr/0031` (the week page this replaces), `docs/adr/0046` (glass on controls)
- SHARPIT ADR-097 (the wizard before an account), ADR-124 (health grounds)
- Design canvas « SharpIt onboarding », version of 2026-12-13
