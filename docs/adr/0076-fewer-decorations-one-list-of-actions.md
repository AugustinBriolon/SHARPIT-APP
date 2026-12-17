# 76. Fewer decorations: flat sheets, no row pills, one list of coach actions

Date: 2026-12-17

## Status

Accepted

Amends [ADR-0035](0035-the-shared-components-turn-clinique-in-place.md) (« one wash per screen ») and the coach's starting points of the
Bevel parity lot 6.

## Context

The athlete's review of the whole app, 2026-12-17: too many gradients (« slop »), pills on every row that no
longer mean anything, a coach card in violet on Plan, Santé and Sommeil, the coach's « + » offering two
actions while three others stood above the box, a system banner over the app while it is open, the verdict's
hour on two lines, a sleep section of sub-sections, and pages that jump when Apple Health answers late.

## Decision

1. **Sheets are flat.** `cliniqueSheet(wash:)` draws the card colour only; the state page too. Résumé keeps its
   verdict's wash, the one place a wash carries a status. Charts keep their area fill.
2. **No pill on a list row.** An activity (Activité, Plan) ends on its plan score as a figure (« 92/100 »), a
   check when done without one, nothing when free (`ActivityRowMark`); a miss is a word in the watch ink.
3. **« Demander au coach » is a section**, not a violet card; it leaves Plan.
4. **One list of coach actions**: the empty thread shows all of them, the « + » shows all of them once a
   conversation runs, and is hidden while the list is on screen.
5. **A notification with the app open** is a toast with its title; Notification Centre keeps it, no banner,
   no sound (`ForegroundNotice`).
6. **What arrives late holds its place**: the sleep course from Apple Health keeps its height while it is read.
7. **Plain names**: « Tes chiffres » (« En mots » / « Avec les sigles ») instead of « Densité de lecture »,
   asked in the onboarding's « Ce que tu suis aussi ». A week reads « 14–20 décembre ».
8. **iPad**: the app runs on iPad in the existing 680 pt column, every orientation.

## Consequences

- The washes' colours stay in the API (`CliniqueWash`): a page still names its subject; nothing draws them but
  Résumé.
- The App Store needs iPad screenshots before the next submission.
- Recovery's « Tendances » shows the two measures the server sends by day (VFC, FC au repos); respiratory rate,
  SpO₂ and wrist temperature need a server series first.

## Amendment (2026-12-17, later)

- Activité's rows carry no score at all; Plan keeps it.
- « Ce soir » on Résumé is a line of the evening — screens off, in bed, awake — not a big title.
- Sommeil always shows « Couché », « Levé » and « Au lit », over the course. A night Apple Health holds no
  course for is drawn from its stage totals (`SleepCourseEstimate`: ~90 min cycles, deep sleep early, REM
  late, each total kept), lighter and dashed, said as an estimate, with Garmin Connect named as where the
  real course comes from. This reverses the earlier rule « never a chart made up from totals », at the
  athlete's request, because the chart is labelled as an estimate.
