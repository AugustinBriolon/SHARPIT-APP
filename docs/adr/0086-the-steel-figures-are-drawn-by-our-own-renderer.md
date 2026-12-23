# 86. The steel figures are drawn by our own renderer, and their list pictures taken by it

Date: 2026-12-23

## Status

Accepted

## Context

The strength pages of the steel design show the app's mannequin (ADR 0037) turned in tempered steel, laid on the page with no tile behind it. A session goes from one figure to the next all the time: the plan, a set, a rest, a hold, the exercise's own page.

`RealityView`, which draws the shipped mannequin, left the second scene blank whenever one followed or covered another, about every other time, on iOS 27. Making the new one wait for the old one to be gone did not help.

The lists show 301 movements, light and dark. The shipped pictures are cut out of screenshots, tile included, which steel pages cannot use.

## Decision

- Live figures are drawn by RealityKit's `RealityRenderer` into a `CAMetalLayer` of ours (`SteelFigureSurface`), on a display link that sleeps when nothing moves. Only the last figure shown plays.
- The scene, its light and its framing are one type (`SteelFigureScene`), used by the live figure and by the pictures.
- The 602 pictures are taken by the same renderer on a clear ground, straight from the app in the simulator (`scripts/steel-stills.sh`), and bundled as HEIC with transparency.
- `MannequinRig` takes a `MannequinPalette`; the shipped look keeps its own, so there is still one mannequin.

## Options considered

### Option A — Keep `RealityView`
- Pros: less code, the system handles the display.
- Cons: blank figures in the middle of a session, with no fix found.

### Option B — Draw every list row live
- Pros: no bundled pictures.
- Cons: a scene per row already made the picker stutter (2026-11-28).

### Option C — `RealityRenderer` for both (chosen)
- Pros: any number of figures one after another, real transparency, and the pictures match what moves. All 602 are taken in about a minute.
- Cons: the display link, the pauses and the frames are ours to look after.

## Consequences

### Positive
- A figure is there on the first frame of its page.

### Negative
- The app carries 3.7 MB more until the last steel lot removes the shipped pictures (1.2 MB). The steel pictures ship before the design does.

## References
- ADR 0037 (the mannequin), ADR 0085 (steel beside the old design)
