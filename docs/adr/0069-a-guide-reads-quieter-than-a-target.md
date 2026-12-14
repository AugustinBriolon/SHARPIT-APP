# 69. A guide reads quieter than a target

Date: 2026-12-14

## Status

Accepted

Applies SHARPIT-WEBAPP ADR-191 (« the steps around the work carry a guide, not a target ») to the session drawer.

## Context

The server now sends two optional fields, `guideCeiling` and `guideFeel`, on a warm-up, a recovery or a cool-down step that has no target. For example `max 5:38/km` and `RPE 2–4 · monte progressivement`. Before this change, the drawer's step table showed nothing on those steps.

A guide is not a target. The athlete must hold the work's band. The guide's ceiling is the only bound worth respecting, and the feel leads. If the two looked alike, the athlete would read the warm-up as policed and would stop noticing which number actually matters.

## Decision

In `PlannedStepLine`:

- **The work's target is unchanged.** It is a filled tile capsule in foreground semibold.
- **The ceiling appears only when the step has no target.** It is an outlined capsule (1 pt slate border at 35 %) with slate text and a small « Repère » caption above it.
- **The feel is a slate footnote under the step's label**, in the same place and style as the coach's notes.
- **VoiceOver reads « repère … » and then the feel**, after the target slot.

Both fields are decoded leniently. A payload from before the change still decodes, and its steps simply show no guide.

## Consequences

- Seen in the drawer only: the Today card and the watch push do not draw steps.
- Two catalog keys added: « Repère » and « repère %@ ».
