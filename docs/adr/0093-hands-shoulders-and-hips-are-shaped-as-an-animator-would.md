# 93. Hands, shoulders and hips are shaped as an animator would

Date: 2026-12-26

## Status

Accepted. Amends [0090](0090-exercises-play-poses-worked-out-ahead.md).

## Context

The athlete turned the figures and came near: fingers went through the bar, a shoulder made a step, a hip a trench, a bar was shorter than the hands on it, and an arm locked overhead was bent (« c'est souvent moche »). The checks of 0090 had passed: they looked at small pictures of a simpler skin than the one the app draws, and at collisions, not at what the movement meant.

## Decision

- **Judge what the app draws.** `scripts/animation/look.py` draws the shipped skin, shapes and equipment at any size; `survey.py` lays every movement on sheets.
- **Hands are sculpted, not bent by bones.** `grip.py` gives each finger its three joints and folds it until it touches: four handles, a ball, flat, at rest, a fist. A hand keeps its shape for a whole movement, so the app copies it once over the body's points (`SteelHands.bin`, 1.6 MB) and the shader does nothing more.
- **The skin of the shoulders and hips is smoothed, then its relief is laid back** (delta mush) over the elastic sheet, which now only holds the arm and half of the trunk. The app plays 64 shapes fitted to that (42 before), within 0.7 mm on average.
- **The hands go where this body's arms put them.** The drawn intent has shorter arms than the scan: a handle follows the direction the limbs were meant to point, not the drawn point. A bar one hangs from goes up instead.
- **A hand holds something**: the elbow, foot or shin in a stretch, a big ball, a machine's handles, a sledgehammer.
- **The stage frames again as it turns**, a pinch narrows the view and never enters the body, and a post or a wall in front of the body is seen through.

## Consequences

- `python3 meant.py man.pkl` lists the elbows and knees that stray from what was meant. Elbows more than 35° off: 45 movements of 301 before, 10 after, where a joint limit or the equipment decides.
- The app gains about 2.5 MB (hands, shapes, clips).
- A shoulder that moves after its handle was placed left an arm meant straight bent (shoulder press, overhead cable). The solver now places the handles again until it is straight; 13 movements were redone for both figures, the rope climb among them.
- The 301 movements were looked at on the woman too, in the skin the app draws.
- An arm raised behind the head keeps up to 3 cm of difference in the armpit. A few loops keep a small fault: the pole climb, the Pallof press with a band.
- A finger down the figure now scrolls the page: the camera keeps its height.
