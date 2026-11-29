# 45. The app rewards every win

Date: 2026-11-29

## Status

Accepted. Lifts, in the root CLAUDE.md: « no streak counters », « a success is only seen, never
felt », « confetti nowhere but the guided session's recap » and « no motivational micro-copy ».

## Context

The pages read well but gave nothing back: a record, a faster run or a full journal day looked like
any other day. The athlete asked for interactions that reward the use of the app, and to lift the
rules that stood in the way.

## Decision

- A session says the records it holds (« 🏆 Record · … ») and how it compares with the last session
  of its sport; the first time a fresh record (under 14 days) is seen, confetti falls once on this
  iPhone (`ActivityCelebrations`). A strength exercise at its best load carries « 🏆 Record ».
- Saving a check-in (morning wellness, ressenti, a zone's check-in) or the sign-in code lands a seal
  before the sheet closes (`SharpitDoneSeal`).
- The journal says « ✅ Journée complète » and the days in a row with something noted.
- `SharpitHaptics.success` (a rising double tap) plays with each of these; notches stay for the
  finger dialling. Zones fill in turn. Hero figures show at once: the count-up on arrival was
  dropped the same day, the athlete read it as a gimmick. The journal says the streak in words,
  beside the day, not as a badge, and no longer counts signals noted.
- Every figure stays true: a gain is said only past a threshold (2 s/km, 0.3 km/h, 3 % of volume),
  a step back is said too, neutrally.

## Consequences

- No nag: a streak lost is never said. Reduce Motion keeps the seals and drops the travel and confetti.
- A record's freshness and the comparison rest on what the iPhone keeps (records, the list): a page
  opened before they were read says less, never something false.
