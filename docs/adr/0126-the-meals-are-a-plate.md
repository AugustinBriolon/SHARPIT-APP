# 126. The meals are a plate

Date: 2027-01-01

## Status

Accepted. Carries [0122](0122-each-measure-has-its-own-object.md) to the meals.

## Context

The page opened on « Mange encore 1 133 kcal » and, on a day gone by, on « Il manquait 800 kcal ». Its athlete had logged 47 days in all, most of them in part: the page took what was not written for what was not eaten. They chose a mock-up made of their own 20 December (`maquettes/repas-2027-01/`), having asked elsewhere that nothing be imposed on what they log.

## Decision

1. **The day is a plate seen from above.** Each food logged lies on it, as large as its energy, in the colour of what it holds most; the day's goal fills it (`SteelServing`, tested: inside the plate, apart, always the same way).
2. **What was not logged is never said to be missing.** Today has room left; a day gone by is a minimum. In athletes, intake logged by hand falls [19 % short](https://www.mdpi.com/2072-6643/9/12/1313) on average.
3. **An empty day asks for nothing** and offers the foods the athlete comes back to, one touch each, in the meal of the hour (SHARPIT ADR-263).
4. **Each meal has its own plate**, empty while nothing is written in it. Every gesture of the page before stays: adding, photo, scan, words, held menus, copying the day before, goal, diet, coach.
5. **The weeks are rounds, not bars held to a goal.** The count of days « in the goal » is gone: on days written in part it meant nothing. What a full day holds is said instead, from days of three meals or more.
6. **Drawings carry the page, words do not explain them** (the athlete, 2027-01-01). The coach's view is one line, as a meal is, and opens on its own page: his verdicts run to ninety characters, which no glass word holds.

## Consequences

- Against a server before ADR-263 the usual foods are not there and the calendar holds two weeks.
- The plate's clay has colours of its own, the only ones on the page that are not the app's.
