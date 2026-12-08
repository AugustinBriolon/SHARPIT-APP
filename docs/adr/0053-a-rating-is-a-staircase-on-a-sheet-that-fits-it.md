# 53. A rating is a staircase, on a sheet that fits it

Date: 2026-12-07

## Status

Accepted. Supersedes the « Scales » rule of `CLAUDE.md` (« one track of steps … ink only, but for a
done session's effort ») and the track of `docs/adr/0051`'s effort scale (`CliniqueScale.effortRamp`).

## Context

The athlete found the rating screens old-fashioned next to the rest of the app: a bar, a round knob
and ticks, on a sheet opened at full height with two thirds of it white. Eight screens rate something,
all through `CliniqueScale` or the morning's tiles: a session's effort and feeling, a brick's effort,
transitions and feeling, the effort on the session's edit page, a guided strength session's feeling,
the morning feeling and its three details, the four-question check-in, the next-morning pain of a
zone, a sensitive zone's pain. The same question — the feeling — was answered on a slider after a
session and on five tiles in the morning.

Mock-ups were approved on 2026-12-07 (canvas « SharpIt — écrans d'évaluation, refonte »), after
three rounds: no emoji beside the effort, livelier colours, no « Enregistré » line at the foot (the
app's toast instead), « Enregistrer » greyed until an answer rather than « Choisis ta douleur », the
figures rolling up or down with the step, no « Ce que ta réponse change » card, and sheets opened
at half the screen or a little more.

## Decision

- **A scale is a staircase** (`CliniqueScale`): one bar per step, each taller than the one before,
  lit up to the answer, the chosen bar lifted a touch. A tap or a slide across the bars sets it; a
  notch per step under the finger, a firmer one where the colour band changes. `.hero` asks one
  question in full — its name, the figure in 56 pt rolling up or down to the new step
  (`numericText`), the word sliding in from the side it came from, the bars, the two ends;
  `.compact` is one row among several — the name and the word on a line, short bars under them.
- **Colour lights the bars, not the type** (`CliniqueScaleHue`). The effort's bars take a vivid
  ramp — cyan, green, yellow, orange, red — each in its place on it; a compact row (the morning's
  details, a brick's transitions) is lit in its answer's colour, green where the answer is good
  news whichever end that is. Figures and words stay ink, as every figure in the app; pain is the
  one exception, its figure caution from 4 and risk from 7, the bands Santé already reads a zone with
  (`ZoneSeverityTint`). No glow under a bar: coloured glow shadows stay forbidden.
- **A feeling is five tiles wherever it is asked** (`RessentiStepPicker`, `SessionFeelingPicker`):
  the chosen tile takes an ink border on the grey tile and its face grows a touch.
- **The next-morning pain marks last evening on the bars** (« hier », dashed while unlit) and says
  the night's change opposite the scale's name (`MorningZoneReadout.overnight`), in place of the
  bordered line that repeated it.
- **A question sheet opens at the height of what it asks** (`sharpitSheetPart()`,
  `sharpitFittedDetents()`): its parts report their heights, the sheet adds the home indicator's
  band, follows when a part grows (details unfolded, a hint) and can be pulled to large.
- **A sheet that saves on every answer says it in the app's toast, inside the sheet**
  (`sharpitSaveToast`): « Enregistré » when the write lands, the cause when it fails for good —
  the root's toast sits under a presented sheet. `SaveStatusLine` is gone.
- **« Enregistrer » is the button's only word**, disabled until there is an answer.

## Consequences

- The 1–10 effort's word lost its emoji; `SessionEffortReadout.emoji` is gone.
- The bar colours are the system's (`systemCyan` … `systemRed`), which adapt to dark mode on their
  own; the darker lower end of each bar is fixed.
- `ActivityDraft.effortWord` (the edit page) still says « Difficile » where the session's sheet says
  « Dur »: two word lists for one scale, left as they were.
- Not checked: the accessibility text sizes, dark mode, the iPhone mini width.
