# 131. An open page costs nothing at rest

Date: 2027-01-02

## Status

Accepted. Completes [0122](0122-each-measure-has-its-own-object.md).

## Context

The pages redrawn since 2027-01-01 each have a drawing of their own. Measured once loaded (optimised build, simulator at 60 frames a second), all rest at zero but two: the heart redrew its trace and its glow at every frame (12 % of a core), the age its rings (14 %). The deletion of the first design (0103) had also left behind helpers only their tests called, and nearly a quarter of the strings.

## Decision

1. **What moves for ever is drawn once and slid** (`SteelBeats`: ten seconds of beats and one more). What must be redrawn, as the rings' swell, is at the slowest rate the eye takes for smooth, 30 a second.
2. **A drawing that stands is clipped, never masked** (`steelTraced`): a mask is a picture of its own for as long as the drawing is there.
3. **What the finger moves is alone in its view** (`SteelThreads`), and what it reads is worked out once a reading, not once a step (`SteelBodyStore.muscleCourse`).
4. **A picture made on the phone is 8-bit sRGB and given back when memory is short** (`SteelStickerCut`, `NSCache`).
5. **No code that only a test calls, no string the compiler does not extract.** The strings a build uses are in its `.stringsdata` files; words looked up at run time are kept by their literal.

## Consequences

- Old and new measured in turn: the heart went from 11.9 to 7.8 %, the age from 14.4 to 10.8 %. Single readings vary by half; compare in turn.
- Unread answers are no longer asked for: the goals' achievements, and the profile at each read of the sore places.
- The `+` between two `Text` stays where it is, deprecated: interpolating them would put keys made of placeholders in the catalog.
