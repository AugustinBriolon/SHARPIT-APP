# 51. A session is edited on its own page

Date: 2026-12-04

## Status

Accepted. Amends the Plan guide's « Editing the plan by hand » and the Activity guide's « Logging
and editing a session ».

## Context

The athlete asked to rebuild the page that edits a planned session « en reprenant la même vue
qu'une activité déjà faite », then, once the mock-ups were approved (2026-12-04, canvas « Séance
prévue — modifier comme une séance faite »), to align the edit of a done session with it.

Both edits were forms of their own: a planned session was a list of fields — a grid of sports, a
date picker, a toggle for the hour, a stepper, a grid of intensities and a text box for the
déroulé — and a done session opened on an ink plate of sport and duration followed by field wells.
Neither looked like the session's page, and the coach's structured steps could not be edited at
all: the form said « Les étapes détaillées du coach restent telles quelles ».

A worst-case pass on the mock-ups (`break-ui`) found the planned session has six intensities (one
row cannot hold them), a 142,8 km ride does not fit a figure flanked by − and +, and a generated
title runs to three lines.

## Decision

- **The edit page is the session's page written in place** (`SharpitSessionEditor`): the sport's
  tile — a menu of sports, a chevron badge saying so — beside the title typed in place (up to three
  lines), then chips for the day, the hour (« + Heure » when it has none) and, for a planned
  session, « ⭐ Clé »; the figures between hairlines; then what the session is made of. No title in
  the bar: the page names the session. Both pages share these parts.
- **The duration** reads big; a tap opens hours and minutes on two wheels; − and + move it by five
  minutes.
- **A planned session's intensity** is a 3 × 2 grid, each with its zone's dot; the load line says
  when it will be worked out again.
- **The coach's steps are edited** (`EnduranceStepsDraft`, `EnduranceStepsEditor`): a repeat's
  count with − and +, a step opened in a sheet (its kind; ending on time, distance or lap; its
  length; its coach target shown), « + Ajouter une étape », « Supprimer l'étape ». The
  prescription is written back whole (`setEndurancePrescription`); what the page does not edit —
  a step's target, stroke, notes, the pool length — goes back as it came. A new step carries no
  target. A creation with steps and no prose writes the steps in words as its déroulé, which the
  server requires.
- **« Clé » is the athlete's to set** on the edit page (`isKey`), against the Plan guide's « the
  athlete does not toggle it »: the approved mock-up shows it, and the server already accepts it.
- **A done session** shows distance, the pace (a speed for a ride, `speedText`) worked out and
  slate, climb and heart rate two to a row, typed in place without − and +; the effort on
  `CliniqueScale`; the feeling as five tiles, emoji and word.
- **Colour, by the athlete's rule** (« more colour » = emojis on neutral tiles): an emoji before
  each label, a zone's dot before an intensity and a step, the sport's wash and tile. The effort
  scale's track takes the zones' ramp, grey to red (`CliniqueScale.effortRamp`, the athlete's call
  once the first build showed it in ink); every other scale stays ink.

## Options considered

### Option A — The session's page, written in place (chosen)

- What the athlete reads is what they change; the two edits look alike.
- The step editor rewrites the prescription the watch is sent: a mistake reaches Garmin.

### Option B — Restyle the forms, keep the steps read only

- Smaller, no risk to the watch workout.
- The steps — what a coach's session is — stay out of reach, the thing the athlete wanted to change.

### Option C — Edit the steps as prose

- One text box.
- Prose cannot be sent to the watch; the structured steps would be lost on save.

## Consequences

### Positive

- A planned session and a done one are edited on the page that shows them.
- A repeat's count, a step's length, a step added or removed reach the watch on the next send.

### Negative

- A changed step's target is the coach's until the server reads the prescription again: the page
  shows the old target text on that step until Plan reloads.
- Steps the page cannot read whole (an unknown kind) are left untouched and not shown as editable.

### Neutral

- `SharpitScreenDemo session-edit`, `session-edit-stress`, `form-edit`, `form-edit-stress` show
  both pages, the stress ones on a generated week's longest names.

## References

- `SHARPIT-APP/DesignSystem/SharpitSessionEditor.swift`
- `SHARPIT-APP/Features/Plan/Editing/EnduranceStepsDraft.swift`, `EnduranceStepsEditor.swift`,
  `PlannedSessionForm.swift`, `PlannedSessionDraft.swift`
- `SHARPIT-APP/Features/Activity/Editing/ActivityForm.swift`
- SHARPIT-WEBAPP `endurance-prescription.ts` (the schema written back)
