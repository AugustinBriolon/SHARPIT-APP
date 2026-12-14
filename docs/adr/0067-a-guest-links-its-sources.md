# 67. A guest links its sources

Date: 2026-12-14

## Status

Accepted

Supersedes the guest's limits in [ADR-0066](0066-the-sources-before-the-week.md) (Option D, « not built »).

## Context

Since ADR-0066 the Sources page comes before the week and before the account. Only Apple Santé
worked there: the switches of Strava, Garmin, Withings and Google Agenda opened the sign-up. The
athlete read that as a bug the same day (« j'appuie pour activer une des sources, j'ai la connexion
qui s'affiche »). A switch that does something else than what it shows is one, whatever the reason
behind it — the OAuth hand-off signed a browser in with a Clerk ticket, which a guest cannot get.

## Decision

We let a guest link Strava, Garmin, Withings and Google Agenda. The server's hand-off answers a
guest token with the provider's own sign-in URL (SHARPIT-WEBAPP ADR-190, amended); the app opens it
in the same authentication session as for an account. Once linked, `OnboardingStore.pullLinkedSources`
asks the server for a pull at once, and the coach waits for it — 45 s at most — before writing the
week (`waitForSourcePull`). Only the Apple calendar still asks for the account: it writes the plan
into the iPhone's calendar, and a guest has no plan yet.

## Options considered

### Option A — Say it instead of doing it
Rows marked « Après ton compte », no switch. An hour of work, nothing new on the server. A Strava
or Garmin athlete — most of them — still gets a week written from answers alone.

### Option B — A guest OAuth hand-off (chosen)
Every athlete's week is written from their history. Provider tokens sit on a profile that may be
erased 48 h later, so the erasure has to revoke them at the provider first.

## Consequences

### Positive
- The week of a Strava or Garmin athlete is written from real load, before any account.
- A switch on the Sources page does what it shows.

### Negative
- Provider data reaches the server before an account exists; the privacy policy says so, and the
  purge revokes the grants.
- « Écrire ma semaine » can wait up to 45 s more on a slow provider, on top of Apple Santé's 30 s.
- Garmin delivers its history by push, minutes after the link: the first week may be written before
  it lands.

### Neutral
- The linked sources follow the profile to the account when the guest is claimed.

## References
- SHARPIT-WEBAPP ADR-190 (amended 2026-12-14), `packages/server/src/handlers/v1/oauth-handoff/handler.ts`
- `SHARPIT-APP/Features/Onboarding/CLAUDE.md`
