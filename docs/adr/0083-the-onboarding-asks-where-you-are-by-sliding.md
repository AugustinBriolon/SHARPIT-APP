# 83. The onboarding asks where you are by sliding, and asks less

Date: 2026-12-20

## Status

Accepted

Amends [ADR-0058](0058-the-first-run-asks-one-question-a-screen.md) (the path) and the motivation page of the onboarding notes. Pairs with
SHARPIT-WEBAPP ADR-218 (a first week starts from what the athlete does today).

## Context

The athlete asked for the shortest journey, with answers given by a gesture rather than taps, so that it never reads
as long. The new « Où tu en es » page was three rows of chips per sport: a triathlete scrolled about two screens and
tapped nine times. Two pages asked for nothing the first week needs: « Ce que tu suis aussi » (the features, which
all start on when unset) and « En plus, si tu as » (the kit, which defaults to the body's weight). Both live in
Paramètres.

## Decision

1. **« Où tu en es » is three staircases per sport** (`CliniqueScale`, compact): since when, sessions a week this
   month, how long without stopping today. One stroke across sets each, a notch per step under the finger; the word
   of the step (« Moins d'un an », « 2 séances », « 30 min ») reads opposite the title. Two sports hold on one
   screen without scrolling.
2. **The features and the kit leave the path.** `OnboardingStep.order` no longer holds `.motivation` and
   `.equipment`; their cases stay for the raw values iPhones store, and a draft that reached or answered them moves
   on and replays nothing for them. Every feature starts on; strength starts with the body's weight; both are set in
   Paramètres. Their views, state and writes are deleted.

## Consequences

- A runner keeping fit walks nine pages, a triathlete aiming at a race with the consents owed eleven: two fewer each
  (`theJourneyIsAsShortAsItCanBe`).
- A new athlete sees every page of the app until they hide some in Paramètres › Pages et widgets, and gets
  bodyweight strength until they declare a gym.
- The reading density (essentiel / expert) is no longer asked: it starts « essentiel », as Paramètres sets it.
