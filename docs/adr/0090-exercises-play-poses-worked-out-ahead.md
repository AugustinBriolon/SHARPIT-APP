# 90. Exercises play poses worked out ahead

Date: 2026-12-25

## Status

Accepted. Completes [0089](0089-one-body-everywhere.md); replaces its reading of a limb's turn and `scripts/steel-human-bones.py`.

## Context

The figure followed key poses written for a stick man: a limb went through a thigh, a hand slid on its bar, a shoulder tore when the arm went up. The athlete asked for the work of a 3D animator: real joints, no part through another nor through the equipment, no corner in the movement, right from every side, and an app that stays fluid with every exercise in one session (2026-12-25).

## Decision

- **Solve ahead, play in the app.** `scripts/exercise-motions.py` still says what a movement means. `scripts/animation` finds the pose a body can hold for it, 24 or 48 frames a repetition, on the man and on the woman: joint limits, planted feet and hands, the bar in the hands, nothing through anything, smooth in time.
- **Two judges.** The solver measures the body as solids. A second check folds the real skin and measures it against the floor, the equipment and itself; what it catches goes back to the solver as room to keep. Tolerances: 12 mm for solids, 20 to 30 mm for skin, more where flesh presses on flesh. A movement meant even on both sides is kept even.
- **Skin that gives.** Bones alone tear the armpit. An elastic sheet is relaxed over the shoulders and the hips for every frame; the weights are fitted to it, and what is left is told by 42 shapes, a few numbers a frame. Mean gap: under 2 mm at the shoulder.
- **One file, mapped.** `exercise-clips.bin` (3 MB) holds the frames as 16-bit numbers, read in place. The app takes four frames, runs a smooth curve through them, and a compute shader does the skin. A pose costs 0.2 ms in a debug build.
- **The muscles were read again.** Twenty movements lit the wrong one: the catalog files a triceps pushdown under the back.
- New in the scenes: a skipping rope, a machine whose column stands clear of its seat, a roller that turns with the shins.

## Consequences

- Changing a movement means solving it again: a few seconds for one, about an hour for all, then the pictures of the lists.
- The arithmetic of the skeleton lives twice, in `scripts/animation/animator.py` and in `MannequinSkeleton`. `MannequinSkeletonTests` holds them to the same poses.
- The app gains about 2.3 MB (clips and shapes in, key poses out).
- One loop of 602 is 2 mm over its tolerance: the woman's kettlebell woodchop.
- The intentions are ours, checked by eye and by rule. No coach or physiotherapist has reviewed the technique.
