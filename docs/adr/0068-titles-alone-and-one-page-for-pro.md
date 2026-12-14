# 68. Titles alone, and one page for Pro

Date: 2026-12-14

## Status

Accepted

## Context

The athlete read the first run on 2026-12-14 and found it wordy. Almost every page put a sentence
under its title that repeated what the page showed (« Touche tes disciplines… », « Un seul choix… »).
A held « Continuer » carried a capsule above it naming the missing field, at all times, even before
the athlete had tried anything. The paywall opened on a « SharpIt Pro » pill over a two-line title.
Réglages › Pro, which a subscriber opens, looked like another app: a card and three lists on the
grey canvas, while the paywall that sold the subscription was a white sheet with the perks rising.

## Decision

We will keep a page's title alone unless the sentence under it says something the page cannot show:
the consents can be changed later, the coach reads the sources before writing. The held button stays
held and silent; touched anyway, it says what is missing in a toast of a few words. The paywall loses
its pill and keeps a short title. Réglages › Pro takes the paywall's layout for every athlete:
standing as the title, the ten perks rising, one docked action.

## Options considered

### Option A — Keep the capsule above the button, shorter
Always visible, so nothing to discover. It is text the athlete did not ask for on every page that
holds, and it sat between the content and the action.

### Option B — Enable the button and refuse on tap
The button would look ready when it is not; a refusal after a tap that looked allowed reads as a bug.

### Option C — Disabled look, a toast on touch (chosen)
The state is visible (the button is greyed), the reason comes when it is wanted. A disabled SwiftUI
button hears no tap, so a clear layer outside it catches the touch; VoiceOver reads the reason as the
button's hint.

## Consequences

### Positive
- Pages read as one question each; the onboarding loses about forty words of chrome.
- A subscriber in Réglages sees the page that sold Pro, with its management in one button.

### Negative
- An athlete who never touches the held button gets no reason; the greyed button and the empty field
  must say it on their own.
- The server's « Déjà inclus » and « Bientôt » lists are no longer drawn in the app.

### Neutral
- `ProPerkGroup` is removed; the paywall's ten local perk lines are the one list.

## References
- `SHARPIT-APP/Features/Onboarding/CLAUDE.md`, `SHARPIT-APP/Features/Pro/CLAUDE.md`
- ADR 0026 (text that earns its place), ADR 0039 (the perks in a loop)
