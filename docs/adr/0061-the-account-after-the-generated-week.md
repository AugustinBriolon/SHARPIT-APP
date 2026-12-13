# 61. The account after the generated week

Date: 2026-12-13

## Status

Accepted. Changes the end of the path of `docs/adr/0059` and `docs/adr/0060` (the account is no longer
asked on Confidentialité); the pages themselves are unchanged.

## Context

The first run asked for the account on Confidentialité, before the athlete had seen anything SharpIt
makes: every server route needed a Clerk session, and the first week is written from what the server
holds. The athlete asked for the week first (2026-12-13): answer, read the week the coach wrote, then
create the account to keep it. SHARPIT-WEBAPP ADR-190 makes that possible with a guest athlete: a
profile without a Clerk user, reached by a bearer on the onboarding routes only, erased after 48 h
unless an account claims it.

## Decision

- **The path ends … Corps → Confidentialité → Première semaine → Compte → Sources.**
  `OnboardingStep.order` puts `.firstWeek` before `.account`; `OnboardingStore.accountSteps` is
  `[.sources]`, and « Terminer » is on Sources.
- **« Tout accepter et continuer » opens a guest.** Before sign-up and with the AI consent,
  `OnboardingStore.openGuestWeek` asks `POST /api/v1/onboarding/guest` (`OnboardingGuestClient`), writes
  every answered step to it — the consents first, then the health data they allow — and moves to the
  week, which the coach writes as for an account. The first name is not sent: it lives on the Clerk
  user.
- **« Garder cette semaine » asks for the account.** The week and the choice are kept in the draft
  (`OnboardingDraft.keptWeek`, `weekDecided`, `guestToken`) and the sign-up drawer opens.
  « Continuer sans ces séances » asks for the account too, without the week.
- **The gate claims the guest before its first read.** `AccountGateModel.claimGuest` sends
  `POST /api/v1/onboarding/claim`. Claimed: the draft notes it (`guestClaimed`), and the signed-in
  wizard writes nothing twice, saves the first name, adds the kept week to the plan and opens on
  Sources. Refused (the identity already has a profile): the draft forgets the guest
  (`OnboardingDraft.forgetGuest`) and the answers are replayed onto the account as before.
- **Every other case asks for the account first, as in 0060**: no AI consent, a guest the server will
  not open (rate limit, offline), or an answer that could not be written to it. The signed-in wizard
  then opens on the week being written.
- **The Pro prompt waits for the account**: the week's page shows it only to a signed-in athlete.

## Options considered

### Option A — A guest athlete on the server (chosen)
The week shown before sign-up is the real one, written by the same generator from the same stored
answers, under the same consents and safety gate. Cost: an unauthenticated route, and health data held
up to 48 h for someone who never signs up.

### Option B — Keep the account before the week (0060)
Nothing new on the server. The athlete creates an account on a promise, which is what they asked to
change.

### Option C — A sample week drawn on the iPhone
No server work and no data before sign-up, but the week would not be the coach's: a made-up plan shown
as the product, and a different one after sign-up.

## Consequences

### Positive
- The athlete sees what the coach writes for them before giving an e-mail or an Apple ID.
- No second generation after sign-up: the kept week is the one added to the plan.

### Negative
- Health answers leave the iPhone before an account exists (after the health consent, onto a profile
  erased within 48 h if unclaimed).
- A claim whose answer is lost in transit after it landed leaves the app replaying the answers onto the
  claimed profile: a second goal can be created (noted as a `shortcut:` in `AccountGateModel`).
- The draft holds the guest bearer in a file on the iPhone until the account is created.

### Neutral
- Stored raw values of `OnboardingStep` are unchanged; a draft from an earlier build reopens on the page
  before the account.
- The Debug demo walks the pre-account pages with `-SharpitOnboardingGuest YES`.

## References
- SHARPIT-WEBAPP `docs/adr/ADR-190-a-guest-athlete-writes-the-first-week-before-the-account.md`
- `docs/adr/0059`, `docs/adr/0060`
