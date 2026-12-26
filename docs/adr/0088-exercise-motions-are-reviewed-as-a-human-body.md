# 88. Exercise motions are reviewed as a human body, on every frame

Date: 2026-12-26

## Status

Accepted. The review holds for what a motion means (`scripts/animation/intent.json`); the poses the app plays are solved from it by [ADR 0090](0090-exercises-play-poses-worked-out-ahead.md), so `exercise-motions.json` no longer carries them. All of them were solved again from these corrected intents the same day.

## Context

The mannequin's 301 motions (ADR 0037, ADR 0042) were checked for collisions, closed loops and bars held rigid, on 25 samples a repetition. Nothing asked whether a human could do them. Read frame by frame, 129 of them had 266 faults: joints past their range or bent the wrong way (135), jolts of a joint between two frames (37), a trunk or a head in the floor (36), planted hands, knees or feet that slid (31), a body out of balance (18), jumps that did not follow gravity (7), a medicine ball the hands never touched (2).

## Decision

- `scripts/exercise_biomechanics.py` reviews every motion at 60 frames a second, the rate the app plays, and `exercise-motions.py` fails on any finding.
- Limits belong to the position, not to the joint alone: a straight knee stops the hip sooner, a raised arm goes less far behind the trunk, a kneeling foot lies flat.
- Balance is read from the zero-moment point: the centre of mass, load included, corrected for its acceleration, must stay over what touches the floor. A step may pass out of balance for 0.3 s.
- A body in the air must fall at g, so a leap's height sets its time. Some repetitions last longer than they did.
- The body and its forward kinematics are one module, `scripts/exercise_body.py`, shared by the generator and the review.
- All motions are solved at 60 frames a second, then thinned to 2 mm. Supports hold between the keys, not only on them.
- A bar on the back is placed on the trunk's own axes in the app.
- A number is not a look: after the review passes, the motions are drawn with the figure's own shapes and looked at. The first pass had none of the findings above and still left every standing knee soft, a burpee's plank on bent legs and a crouched run. An ankle raised onto the floor now lifts the hips with it, and a leg close to straight opens by its knee's angle (`unlocked`), not by its foot's travel.

## Options considered

### Option A: one table of joint limits
- Pros: simple.
- Cons: a pose can respect every limit and still fall over, slide or jump without gravity. One table also refuses correct technique, such as a deep squat or a press-up from the floor.

### Option B: a muscle and joint-torque simulation
- Pros: would say whether the effort itself is plausible.
- Cons: needs a musculoskeletal model, far beyond what a figure of cylinders shows.

### Option C: ranges by position, contacts, balance and flight (chosen)
- Pros: covers what the eye can see being wrong, runs in half a minute with no dependency.
- Cons: the limits are ours to justify.

## Consequences

### Positive
- No finding is left on the 301 motions, and a new one cannot ship with any.

### Negative
- `exercise-motions.json` goes from 1.4 MB to 2.6 MB (0.15 to 0.30 MB compressed). It is decoded off the main thread.
- Pictures rendered before this change no longer match their motion and must be rendered again on a Mac, in both looks.
- Not covered: joint torques, a spine that bends (the trunk is one rigid block, so the hip's range carries the lumbar share), hands and feet, which are not drawn.

## References
- ADR 0037 (the mannequin), ADR 0042 (every exercise is drawn by the app), ADR 0086 (the steel figures)
