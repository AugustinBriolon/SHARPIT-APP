# 71. The week is written on its own rail

Date: 2026-12-16

## Status

Accepted

## Context

« Remplir ma semaine » showed a wait, then a list. The wait named what the coach « reads » on a
three-second timer, injuries included for an athlete who had none. The drafts it should have shown
never appeared: the server sent them without a date and the app filtered them out. The finished week
was a list of sessions without the free days, and its total did not move when one was set aside.

## Decision

1. One view from the first second to « Ajouter »: `GeneratedWeekTimeline` draws every day asked for
   on Plan's rail (`PlanRailMark`). Sessions land on their day; a day passed over reads « Repos »; the
   one under way breathes.
2. The wait shows the server's own stage as four steps and up to five things it read, with their
   values (SHARPIT ADR-198). Nothing runs on a timer.
3. The finished week opens on its shape, a bar a day as tall as its load in its sport's hue, then
   Séances, Volume and Charge. All count the sessions kept.
4. The request offers four common asks to tap.
5. Offline, the wait says the week goes on being written. A job silent for three minutes reads as
   failed.

## Options considered

- **Restyle the list.** Smaller, but the wait and the result stay two screens, and rest days stay
  invisible. Rejected.
- **Share the onboarding's view (ADR 0063).** It sells a first week to a newcomer and hides the load.
  Rejected.

## Consequences

- Plan, the wait and the proposal read alike: changing the rail changes all three.
- « Ajuster le planning » still names its reading on a timer (`CoachWorkingHeader`): its stream
  carries no stage yet.
