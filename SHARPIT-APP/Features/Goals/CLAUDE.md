# Objectifs

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Objectifs.** `GoalsView` is one list, no tabs: the next race on the ink plate
(`GoalOrdering.nextRace`: the nearest A race ahead, else the nearest race), the goals in progress,
then — further down, only when there are any — the goals reached. Its `GoalStore` is owned by
`PlanView`, so reopening Objectifs shows the goals at once and refreshes them quietly.

*A reached goal's single result (`_performance`) is left out
(`GoalOrdering.recentAchievements`): its « Atteints » card already reads it.

**A race run.** The server reads where each race stands (`status`: upcoming / raceDay / done /
awaitingResult, and `result`: the linked session and its time, from `raceGoalStanding`) and marks a
race reached when a session is linked once its day has come; unlinking never un-reaches it. A done
race sits under « Atteints » and reads « Terminée · 5:40:03 · −19:57 vs objectif »; its page swaps
the projection for « Résultat » (« Prévu 6:05 · Réalisé 5:40 ») and drops the projected split. The session's race header
offers « Valider l'objectif » while the race is not reached, « Objectif atteint » once it is.

**The projection is the server's.** `V1Goal.projection` (`V1RaceProjection`, decoded leniently) is the
only race projection; the app computes none. No projection reads « Projection indisponible pour ce format ». A done race's « Prévu » is the frozen pre-race projection, « Prévu (recalculé) » when not frozen.

*Sessions and time are two plain figures; « Valider l'objectif » is the app's ink capsule.

**Skeleton (2026-11-16).** The loading page's race carries a placeholder projection, so its plate is
as tall as the real one (finish, legs, reliability) and nothing jumps when the goals land.
