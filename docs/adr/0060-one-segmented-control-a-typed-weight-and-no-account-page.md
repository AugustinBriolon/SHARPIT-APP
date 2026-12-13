# 60. One segmented control, a typed weight, and no account page

Date: 2026-12-13

## Status

Accepted. Changes four pages of `docs/adr/0059` (the account stays last before Sources); replaces the
ink thumb of `docs/adr/0046`'s segmented rows with a glass one; reverses 0058 and 0059's "no weight is
asked".

## Context

The athlete ran `docs/adr/0059`'s first run on their iPhone on 2026-12-13 and came back with remarks:

- The app drew two segmented controls: the sex under a glass thumb that follows the finger
  (`SharpitSegmentedChoice(hasGlassThumb:)`), Face / Dos and every other row under an ink thumb
  (`SharpitSegmentedControl`), and one native `.segmented` picker in the goal form.
- The height's figure opened an alert to be typed, and a sentence under the ruler said so.
- The weight was still not asked, though the mock-up they validated drew it as a wheel. 0059 left it
  out because the server had no route for a typed weight.
- « Garde tes réponses » — the page that read the answers back before sign-up — left out part of
  what had been declared and did not convince them.
- The week's flame showed a flame inside the flame (the SF Symbol's own cut-out), its day keys and
  the grounds' rows did not look like the pages around them, and a card explained the page.
- Testing the first run means starting it over, which took deleting the app.

## Decision

- **One segmented control.** `SharpitSegmentedChoice` is the glass thumb on a flat tile track, dragged
  or tapped, with an optional symbol; `SharpitSegmentedControl` is a wrapper over it for a non-optional
  selection. No native segmented picker and no ink thumb remain; `CorpsRangePicker` takes the same thumb.
- **A figure is typed where it is read.** A tap on the ruler's figure turns it into a number-pad field;
  each digit moves the ruler once the figure is in range. No alert, no helper sentence.
- **The weight is asked, on a wheel.** « Tes mesures » holds the height's ruler and
  `SharpitWheelPicker`: three rows in a well, the value between two ink lines, « kg » at the line's end,
  typed in place by a tap. It is optional. It is health data: the app sends it to
  `POST /api/v1/body-weight` (SHARPIT-WEBAPP `285936e7`, the day's `DailyHealth.weightKg`) only after
  the health consent, with the injuries and the grounds.
- **No account page.** The recap page is removed; « Tout accepter et continuer » on Confidentialité
  opens the sign-up drawer, and the hint under it says so. `OnboardingStep.account` stays declared (its
  raw value is on iPhones) but is never in `OnboardingStore.path`; a draft left on it reopens on the
  page before.
- **Ta semaine.** The flame is one shape (the symbol as a mask, its cut-out filled), leaps on a count
  change and arrives with the page's parts in turn; the days are seven keys in one tray, painted by a
  drag; the explanatory card is gone.
- **Corps.** The grounds are chips with their glyph on a tile, as the declared zones are. The zone sheet
  shows the way done as dashes with a way back instead of answer chips, a tap shows its choice before the
  next question slides in, and « Depuis quand ? » is three rows.
- **A shake resets the first run.** During the wizard only, a shake asks « Réinitialiser le parcours ? »;
  confirmed, `OnboardingStore.resetJourney()` erases both drafts and the step memory and opens the first
  page. What an account already sent stays noted as sent, so no second goal is created.

## Options considered

### Option A — Keep two segmented looks, one per context
Ink for filters, glass for a form's choice. No migration. The athlete read it as two components for one
job, and asked for one everywhere.

### Option B — One control with the glass thumb (chosen)
One look to maintain and to learn. Glass sits on more rows than before; none is in a scrolled list of
many, where glass costs frames.

### Option C — The weight on a second ruler
Reuses `SharpitRulerPicker` as is. Rejected by the athlete: the validated mock-up drew a wheel, and two
identical tapes stacked read as one control repeated.

### Option D — The account after the generated week
What the athlete asked for. `/api/v1/coach/plan` needs an athlete, the AI consent on record, the safety
gate and a per-athlete rate limit; before sign-up there is none of them. It needs a server feature (a
provisional athlete claimed at sign-up) and is left for its own decision.

## Consequences

### Positive
- A segmented choice looks and moves the same on its 15 call sites.
- The coach's energy figures can read a weight from the first day, without a scale.
- A tester restarts the first run with a shake instead of reinstalling.
- One page fewer before sign-up.

### Negative
- A typed weight is a new kind of health data leaving the iPhone: it must stay behind the health consent
  and be covered by App Privacy's health declaration.
- A shake is invisible; an athlete who shakes by accident sees an alert (Annuler is the default).
- The account is still asked before the week is generated (Option D open).
- Four screen snapshots were re-recorded for the new Face / Dos.

### Neutral
- `OnboardingRecapLine`, `OnboardingStore.recap` and `OnboardingWeekLevel.note` are removed.
- `OnboardingServices` gains `bodyWeight`.

## References
- `docs/adr/0059`, `docs/adr/0058`, `docs/adr/0046`
- SHARPIT-WEBAPP `packages/server/src/handlers/v1/body-weight/handler.ts`
