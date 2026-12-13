# 63. The first week follows the canvas and survives a relaunch

Date: 2026-12-13

## Status

Accepted

Amends [ADR-0058](0058-the-first-run-asks-one-question-a-screen.md) and
[ADR-0061](0061-the-account-after-the-week.md).

## Context

The first week's page had drifted from the design canvas: the wait reused Plan's generator
(header, streamed rows, placeholders) and the written week reused Plan's rows. The athlete found
the gap too wide. A week already written was also lost on a quit: only a week the athlete had
chosen to keep was saved, so reopening the app asked the coach again.

## Options considered

### Option A: keep the components shared with Plan, restyle them
One component for both pages. Every change for the onboarding would move Plan's generator too.

### Option B: the onboarding draws its own wait and rows
Matches the canvas and leaves Plan untouched, at the price of a second row for a session.

## Decision

Option B. The wait is four lines ticked in turn, the last one holding until the week arrives;
they describe what the coach reads, not measured server progress. A session is its sport's tile,
its name, the day and the length, « Séance clé » for the key one.

The written week is saved in the draft (`OnboardingDraft.generatedWeek`) as soon as it arrives,
while it still answers the current answers; signed out, a launch with such a week opens the
wizard on it instead of the welcome. A session kept on disk is encoded as the server sent it, so
its prescriptions survive the round trip.

## Consequences

### Positive
- A quit no longer costs a second generation.
- A kept week now reaches the plan with the coach's prescriptions, which a saved draft dropped.

### Negative
- Two session rows to maintain (onboarding and Plan).
- The sessions are no longer shown as they stream in; the load figure leaves this page.
- A quit while the coach is still writing generates again.

### Neutral
- The hint announcing the account under the button is gone.
