# 89. One body everywhere

Date: 2026-12-25

## Status

Accepted. Supersedes the mannequin of [0042](0042-every-exercise-is-drawn-by-the-app.md) and of [0086](0086-the-steel-figures-are-drawn-by-our-own-renderer.md); its skeleton and poses are replaced by [0090](0090-exercises-play-poses-worked-out-ahead.md); completes [0088](0088-the-muscles-are-shown-on-a-real-body.md).

## Context

The muscles page showed a real body. The sore places, the exercises and the pictures in lists still showed the blocky figure built from boxes and cylinders. The athlete asked for one figure everywhere, the one of Santé (2026-12-25).

## Decision

- The body of ADR 0088 gets a skeleton. `scripts/steel-human-bones.py` writes `SteelBones.bin` (440 KB): the joints of the man and of the woman, and for each point the four bones it follows. Both bodies share their points, so they share the weights.
- `MannequinSkin` moves the 55,000 points on the GPU into a RealityKit mesh. The exercises keep their motions, their equipment and their cameras.
- An exercise's bones say where a limb points, not how it is turned. `MannequinPose` reads the turn from the elbow and the knee, which only fold one way; a straight limb keeps the turn of the trunk.
- The old figure had no front, so 17 motions were laid belly up without anyone seeing it. They carry `over` in `exercise-motions.json`. The bear crawl's shins, bent the wrong way, are fixed.
- Hands close on what is held and lie flat on the floor. What would pass under the floor flattens on it.
- The sore places are marked on the body of the muscles page by the same shader, and the body turns round by itself to show a sore back.
- An exercise colours the muscle it works, no longer a whole limb.
- The pictures of the lists are rendered again with this body, a man's and a woman's (1,204).

## Consequences

- The woman's body is now shown to a woman on every page.
- The app grows by the skeleton and by the woman's pictures.
- The credit owed to BodyParts3D stays at the foot of the muscles page.
- Without a GPU, an exercise shows its equipment alone.
