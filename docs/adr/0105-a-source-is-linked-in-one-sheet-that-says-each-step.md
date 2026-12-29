# 105. A source is linked in one sheet that says each step

Date: 2026-12-29

## Status

Accepted.

## Context

« Relier » opened the provider's page at once, with a small spinner in the row. Nothing said what would be asked, a
success only turned the button into a switch, and a failure was a line at the top of « Tes sources », often off screen.
The athlete brought a recording of a bank being linked: a sheet, two marks turning round each other, the step under way,
what is never shared, then the account linked.

## Decision

- « Relier » opens `SteelLinkSheet`, from « Tes sources » and from the first questions alike. It has four states: what
  will be asked, the link under way, linked, refused with « Réessayer ».
- `SteelLinks.stage` follows calls the app really waits on: the handoff, the provider's page, the server's answer. No step
  is timed for show, so a fast one passes fast.
- A promise is made per source (`SteelLinkWords`), checked against the scopes the server asks for. « Lecture seule » is
  said of Strava and Withings only: Garmin receives sessions, Google and Apple calendars are written in, Apple Santé
  receives meals, weight and strength sessions.
- Linked, Garmin says it does not send the past, and names what does.
- Before iOS's own window (Apple Santé, Calendrier Apple) the sheet has one button, « Continuer », and no way out: the
  guidelines ask for one button that opens the alert, and nothing to close or cancel (HIG, Privacy, pre-alert screens).
- The sources are a grid of tiles, as in the recording (the athlete's call, 2026-12-29; a list with switches was offered
  first and refused): a mark, a name, a check once linked, a warning when the permission ran out. Six sources need no search.
- A tile opens the sheet whatever its state: on a linked source it says what comes and holds « Déconnecter », confirmed.

## Consequences

- Linking takes one more touch than before, and so does letting go: a tile has no switch.
- What a source brings is read in its sheet, no longer under its name.
- The provider's page is iOS's and covers the sheet: the marks are mostly seen just before and just after it.
- The server returns neither the account linked nor what was imported, so the linked state shows no such figure.
- A new source needs its promises and what comes next written in `SteelLinkWords`; its `switch` does not compile otherwise.
