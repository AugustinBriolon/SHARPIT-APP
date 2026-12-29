# 107. The goals and the athlete's foods have their own pages

Date: 2026-12-29

## Status

Accepted.

## Context

On « Toi », « Tes objectifs » left for Saison and « Tes aliments » opened the page that adds a food to a meal. The athlete
asked for a point at the end of the rows that open a page, a list of only the foods they made, and a page to add goals and
manage them among themselves. They approved the mock-up.

## Decision

- « Tes aliments » lists the foods and recipes the athlete made. A touch corrects, a held finger offers to delete, « + »
  creates. Nothing there goes in a meal: `SteelOwnFoodPage` takes no meal and closes once the food is made.
- « Tes objectifs » puts the races ahead under the three levels the plan already knows (principal, step, training). Dragged
  under another level, a race takes it (`GoalStore.setPriority`). Goals without a race and those reached follow.
- In a level the races stay by day. The server keeps a level, not a rank: a place held there would mean nothing.
- Two main goals too close are asked about by the question of Saison, taken out into `SteelSeasonAsk`.
- Links and notifications about goals still open Saison, which shows them in the year.
- `SteelItem(opens:)` draws the point, on the rows the athlete named.

## Consequences

- The way from « Toi » to the food search is gone: a meal is added from Jour or the meals' page.
- `SteelDragColumn` now serves three lists; its rows, headers included, share one height.
