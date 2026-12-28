# 97. A session shows the muscles it works, on the signs of the muscles page

Date: 2026-12-27

## Status

Accepted. Amends `docs/adr/0092`: the 3D body leaves the done strength session.

## Context

Only a done strength session said which muscles it had worked, on a 3D body that took 360 points and had to be turned to be read. A run, a ride, or any session to come said nothing. The athlete asked for the muscles on every session, planned or done, as the page of the muscles lists them, without the body (2026-12-27).

They also could not read « 1 × 10 par côté » under a strength session of the week: it was the dose of a single exercise. In the page of an exercise, the starting stance, the breathing and the mistakes waited behind folds, and the curve did not answer a finger.

## Decision

- **One strip of round signs**, hardest first, on planned and done sessions alike: `SteelWorkedMuscles`, drawn with the muscles page's own `SteelMuscleSign` and colours.
- In a strength session a sign can be touched and names the exercises that work it. In a sport there is nothing to touch: one sentence says the two zones that work the most.
- A sport's muscles come from the server's table (`ENDURANCE_SETS_PER_TSS`), copied in the app: it is four lines, and a request for it would leave the strip empty offline. **The two must change together.** A sport missing from it shows no strip.
- A strength session is summed up by **its number of exercises**.
- « Le geste » reads from top to bottom with no fold: what the session asks, the stance then the steps on one line, the breathing, the mistakes.
- The curve of « Évolution » stops at each session under the finger and says its figure, its day and its sets. What was read stays once the finger leaves. A finger going up or down still scrolls the page.

## Later

Asked by the athlete the same day, to be planned on its own: better 3D animations and better mannequins (`docs/adr/0090`, `0092`, `0093`). Nothing of it is changed here.

## Consequences

- The done strength session no longer starts a RealityKit scene.
- The strip tells what a session asks, not how tired the muscles are: that stays in Santé.
