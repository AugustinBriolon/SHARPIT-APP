# 65. A zone is confirmed, and a refused claim keeps the week already seen

Date: 2026-12-13

## Status

Accepted

Amends [ADR-0064](0064-a-sessions-shape-and-a-zone-in-one-tap.md) (a tile no longer adds and closes) and
[ADR-0061](0061-the-account-after-the-generated-week.md) (what a refused claim forgets).

## Context

The athlete tried the build of ADR-0064 on the iPhone the same day. Two things came back.
The zone sheet still showed « Gauche / Droite / Les deux » although the tap on the silhouette had
already said the side, and a tile that adds and closes left no place for the pain and its age,
which the athlete wants asked at once: the kind, since when, how much.
And an account created by e-mail after the first week landed on another week: the sign-in had
provisioned an empty profile a few seconds before the claim, the server answered
`account_exists` and erased the guest, and the app forgot the week it had shown and asked the
coach for a new one (prod logs, 19:14–19:16 UTC).

## Decision

The zone sheet has no side selector. The side is the one touched; a declared zone touched on its
other side becomes « both » (`OnboardingInjuryDraft.sideAfterTouch`). The sheet holds the three
kind tiles, then for a pain or an injury the staircase and « Depuis quand », and a docked
« Ajouter » (« Enregistrer » for a declared zone). « Ce que tu peux encore faire » is no longer asked.

A refused claim forgets the guest and what was sent to it, never the week: `keptWeek`,
`generatedWeek` and `weekDecided` stay in the draft, so the answers are replayed onto the account
and the same sessions are added. The server also lets a guest take the place of a profile
provisioned less than 15 minutes ago and not onboarded (SHARPIT-WEBAPP ADR-190, amended).

## Options considered

### Option A — Keep the side selector, preselected
Lets a mis-tap be corrected in the sheet. It asks a question the finger has answered, on every
zone; a wrong side costs « Retirer » and one more tap.

### Option B — No selector, the other side touched makes both (chosen)
Nothing to read for the common case. « Both » is reached by touching each side.

### Option C — Fix the claim on the server only
Covers the race seen. Any other refusal (a real second account) would still swap the week under
the athlete, so the app keeps the week as well.

## Consequences

### Positive
- The sheet asks three things; a zone carries its pain and age from the first declaration.
- The week kept is the week seen, claimed or not.

### Negative
- Declaring a zone is three taps again (silhouette, tile, « Ajouter »), not two.
- After a real refusal the week is inserted without the guest's server-side record of it: the
  sessions are the same, their ids are new.

### Neutral
- `ableTo` is no longer written from the onboarding; Santé's own zone sheet is unchanged.

## References
- SHARPIT-WEBAPP `packages/server/src/lib/auth/guest-athlete.ts`, ADR-190
- `SHARPIT-APP/Features/Onboarding/CLAUDE.md`
