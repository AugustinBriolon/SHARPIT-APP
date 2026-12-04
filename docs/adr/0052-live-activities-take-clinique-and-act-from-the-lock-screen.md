# 52. Live Activities take Clinique and act from the lock screen

Date: 2026-12-04

## Status

Accepted. Amends [ADR 0035](0035-the-shared-components-turn-clinique-in-place.md), which left the
widgets' Live Activities on Ink & Lime. Client side of SHARPIT-WEBAPP ADR-182.

## Context

The Live Activities kept the earlier brand after the app and the widgets moved to Clinique: an ink
plate, a lime tile, lime as the only accent. The athlete found they read as the old app (2026-12-04)
and asked for a redesign of their look and their content, approved on the canvas « SharpIt — Live
Activities v2 » (the Clinique boards).

What they carried was thin. The guided strength session showed a clock and one « Ensuite » line,
repeated the session's title, gave no position in the session and no action: validating a set or
lengthening a rest meant unlocking the iPhone. Its rest state was never drawn either — nothing in
the session started the rest timer, though the rest page and `restSec` existed. The coach's activity
said « Te répond… » without the question or what the coach was reading. The activities were drawn
for the lock screen and the Island only, not for the dimmed Always-On screen, the Watch's Smart
Stack or CarPlay.

## Decision

- **Clinique, as the widgets** (`LiveActivityStyle`): the card in the phone's own appearance, ink
  figures and buttons, slate words, the subject's hue on its glyph and round tile only (a sport's,
  `SportHue`, now shared; the coach's purple), the good status for what went well, the caution ink
  for a pause or a cut. The Dynamic Island stays black; the same dynamic tokens resolve to their dark
  values there.
- **Dimmed, it steps back** (`isLuminanceReduced`): tiles become outlines, hues and fills turn slate,
  and the buttons turn to slate outlines. They stay: the system keeps the bright layout's height, and
  a removed row left an empty band under the figures (seen on the simulator, 2026-12-04). Timers stay
  on one line (`SharpitLiveTimerText`); one set at the trailing edge is aligned there, since a timer
  reserves the width of its longest spelled-out form.
- **One spacing scale** (`LiveActivityStyle`): 16 pt at the sides, 14 above and below, 8 between
  blocks, 2 between a name and its figure; every state with buttons is laid out to stay inside the
  160 pt the lock screen keeps. « Séance du jour » has no button (the card opens the session), and
  « Jour de course » puts the projected finish on the title's line.
- **Every surface is drawn**: lock screen, Island (compact, minimal, expanded), and the small family
  (`supplementalActivityFamilies([.small])`) for the Watch and CarPlay.
- **The guided session leads with the set in hand**: « Exercice 3/6 · série 2/4 », the exercise and
  its load, a pip per set; at rest the countdown, the set just done in the good status and the next
  one; once saved, the duration, volume and sets stay a quarter of an hour (`.finished`, ended with a
  `.after` dismissal). Its buttons are `LiveActivityIntent`s run in the app (« Série faite »,
  « Passer », −15 s, +30 s, « Passer le repos », « Reprendre ») that reach the running workout
  through `GuidedStrengthLiveActions`; one sent before the workout registers waits for it.
- **Every set but the last opens a rest** (the athlete's call): the plan's `restSec`, else 90 s
  (`GuidedRestPolicy`). The rest runs on the clock and the Live Activity without opening a page
  (`restIsRunning`): the athlete did not want a whole page for the timer, and the in-app rest is
  drawn on the exercise's card by a following change.
- **The coach shows the question and its reads**: the question on top, the tools it has called in
  the thread's words (`CoachActivity.steps`), then the answer's first sentence and the rest, quieter.
- **Two new activities, started by the server** (push-to-start, SHARPIT-WEBAPP ADR-182): « Séance du
  jour » an hour before a planned session with a start time (its sport, title, length, the profile of
  its steps when every step is timed, a countdown, « Voir la séance ») and « Jour de course » on race
  morning (each leg's projected time from the eve's frozen projection, the finish). The app sends each
  push-to-start token iOS issues (`PlanDayLiveActivityTokens`) while notifications are on, and the
  server forgets them when they are turned off.

## Options considered

### Option A — Keep Ink & Lime for the activities

- Pros: the brand's lime stands out on any wallpaper.
- Cons: the athlete saw the old app in it; the app, the widgets and the activities would hold two looks.

### Option B — Clinique, with the system's translucent background

- Pros: closest to Liquid Glass.
- Cons: legibility then depends on the wallpaper; not chosen.

### Option C — Clinique on the card colour (chosen)

- Pros: one look across the app, the widgets and the activities; legible on any wallpaper.
- Cons: a white card in light mode is bright on a dark lock screen; the dimmed screen softens it.

## Consequences

### Positive

- A set is validated and a rest shortened or skipped without unlocking the iPhone.
- The session rests between sets again; the rest state reaches the lock screen.

### Negative

- Heart rate is not on the activity: updating it at each beat would spend the activity's budget,
  and a stale figure would lie.
- Records are not in the finished summary: they are computed by the server after the save.
- « Appliquer » on the coach's answer and « Décaler » on « Séance du jour » are not built: the first
  needs the proposal in the activity's state, the second a flow the lock screen cannot hold.
- The end of a rest is still a local notification: the app is suspended then and cannot update the
  activity with an alert.

### Neutral

- `SportHue` moved to `SharpItShared`; `SharpitSportTone.hue(for:)` reads it.
- `ContentState` fields added since are optional, so an activity written by an older build decodes.
