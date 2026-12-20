# 84. « Où tu en es » is one sentence a sport, set by one docked staircase

Date: 2026-12-20

## Status

Accepted

Amends [ADR-0083](0083-the-onboarding-asks-where-you-are-by-sliding.md) (three staircases per sport).

## Context

Seen on his iPhone, the staircase version repeated one component six times for two sports (« à chaque fois qu'on fait
un sport, on fait 6 fois la même chose »); the page itself had to be designed. A mock-up drew three ways; the athlete
picked A, « une phrase ».

## Decision

1. **Each endurance sport is one sentence** under its tile and name: « Depuis 1 à 3 ans, 3 fois par semaine, et je tiens
   45 min sans marcher. » Each part is a word to touch: answered, it sits on the sport's tint in ink; unanswered, it is its
   question in slate inside an outline (« depuis quand ? », « combien par semaine ? », « combien de temps ? »); the word
   being set is ink with white text. The wording reads for any answer (`OnboardingPractice.words`), and a duration never
   breaks across lines.
2. **One staircase is docked over « Continuer »**, a hairline above it (`OnboardingPracticeDock`): its title is the
   touched word's question with the sport opposite, a bar per answer with a short word under each, lit in the sport's hue
   up to the answer, the answer in ink; tapped or slid across, a notch per step. Touching a word retargets it.
3. **The page walks itself**: it opens on the first word unanswered, and when the finger lifts it moves to the next word
   left, reading on and coming back round (`OnboardingStore.practiceFocus`, `advancePracticeFocus`); a drag never hands
   its end to the next word. « Continuer » waits, as before, for the span and the length of each sport; an unanswered
   week is sent as 0.
4. The page keeps one line under its title, « Raconte ta pratique comme à ton coach. Touche un mot pour le changer. »:
   touching a word is a gesture nothing else on the page shows.
5. `SharpitFlowLayout` measures a child wider than its row at the row's width, so a long phrase wraps instead of widening
   the page that holds it.

## Consequences

- Two sports are six words and one control and fit on an iPhone 17 without scrolling; three scroll a little under the dock.
- The sport reads « Course », the app's name for it, where the mock-up wrote « Course à pied ».
