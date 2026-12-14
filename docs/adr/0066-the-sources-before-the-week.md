# 66. The sources before the week

Date: 2026-12-14

## Status

Accepted

Amends [ADR-0061](0061-the-account-after-the-generated-week.md): the account still comes after the week,
the sources now come before it.

## Context

The first week was written from the declared answers alone: the sources were linked after the
account, itself after the week. The server's generator reads the athlete's fitness and recent load
(`buildCoachContext`); with none it falls back to a cold-start ceiling of 60 load points a wanted
session. A runner with six weeks of history on the watch got the same first week as a beginner.
The athlete asked (2026-12-13) for the sources before the week, and to keep the account after it.

Two facts bound the answer. Apple Santé is read on the iPhone and uploaded through routes that
resolve the athlete from the token, so a guest athlete can receive it. Strava, Garmin, Withings and
Google are linked through a web hand-off signed in with a Clerk ticket: a guest has no Clerk user.

## Decision

The path ends … Corps → Confidentialité → Sources → Première semaine → account
(`OnboardingStep.order`, `OnboardingStore.guestSteps`). The guest athlete is opened on leaving
Confidentialité, as before, and the wizard moves to Sources instead of the week.

Before sign-up, Apple Santé's switch sends the last six weeks to the guest
(`AppleHealthSource.firstRunHistoryDays`, 42 days: the span the fitness figure reads), and the
coach is asked only once that send is over or 30 s have passed (`OnboardingStore.settleSources`,
`AppleHealthSource.waitForSend`). The account that claims the guest keeps the switch on and is
owed the year (`handGuestSwitch`); a refused claim forgets it.

The guest is opened without the AI consent too: the sources follow Confidentialité either way, and
the week's page then says no week is written before the account is asked.

A provider that needs an account says so on the page and its switch opens the sign-up; the account
then comes back to Sources with the week still to write. With an account, « Garder ma semaine » or
« Plus tard » ends the wizard: no page follows the week.

## Options considered

### Option A — Keep the order, readjust the week once sources are linked
No change before sign-up. The first week, the one that sells the app, stays blind to the history,
and the athlete noticed.

### Option B — Sources before the week, the account before the sources
Every provider can be linked. It gives up the account after the week, which the athlete chose the
day before, and puts the sign-up wall before anything is shown.

### Option C — Sources before the week, Apple Santé on the guest (chosen)
Keeps both asks for whoever has an Apple Watch or lets Santé collect their sessions. A Strava or
Garmin athlete chooses: the account now, or a week from the answers.

### Option D — A guest OAuth hand-off for Strava and Garmin
Would cover every athlete. It needs a second sign-in path on the web hub that trusts a guest
token, and provider accounts attached to profiles that may be erased 48 h later. Not built.

## Consequences

### Positive
- A first week written from six weeks of real load when Apple Santé holds them.
- One page fewer after sign-up: the wizard ends on the week.

### Negative
- Health data reaches the server before an account exists, on a profile erased after 48 h if never
  claimed. It is sent only after the health consent, and the privacy policy must say so.
- The week waits up to 30 s more when a long history is being sent.
- Strava and Garmin athletes get no history without creating the account first.

### Neutral
- The guest's history is six weeks; the rest of the year follows from the account.

## References
- SHARPIT-WEBAPP ADR-190 (amended), `packages/server/src/lib/auth/guest-token.ts`
- `SHARPIT-APP/Features/Onboarding/CLAUDE.md`
