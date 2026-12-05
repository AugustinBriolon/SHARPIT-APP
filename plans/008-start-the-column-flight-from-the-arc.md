# 008 — Start the strip → column flight from where the pictures are drawn

- **Status**: DONE (2026-12-05; a slowed recording showed the pictures jump up at the first frame and their ring and checks stay behind; the arc is now a real offset (`GuidedStripArcItem`) and the match wraps the whole picture; re-recorded: no jump, checks travel)
- **Commit**: 742a462, plus the uncommitted guided-session work of 2026-12-05.
- **Severity**: MEDIUM
- **Category**: Physicality & origin
- **Estimated scope**: 1 file, ~10 lines — only if the feel check confirms the jump

## Problem

Opening « Réordonner les exercices », each strip picture flies to its row with `matchedGeometryEffect`.
The strip draws its pictures on an arc with `visualEffect`, which moves them only at render time; the
matched geometry reads the layout frame, before that offset. The ends of the strip sit up to 30 pt
lower than their layout frame, so they may start their flight 30 pt above where they were seen.
The strip's edge-fade `.mask` may also clip a picture at the first frame.

```swift
// SHARPIT-APP/Features/Plan/GuidedStrength/GuidedStrengthWorkoutView.swift:582 — current
.visualEffect { content, proxy in
    let frame = proxy.frame(in: .named(Self.stripSpace))
    let width = proxy.bounds(of: .named(Self.stripSpace))?.width ?? frame.maxX
    let half = max(width / 2, 1)
    let distance = min(abs(frame.midX - half) / half, 1.2)
    return content.offset(y: Self.stripArc * distance * distance)
}
```

```swift
// GuidedStrengthWorkoutView.swift:728 — current, in exerciseStripItem
.matchedGeometryEffect(id: group.name, in: stripNamespace)
```

This cannot be judged from code alone: confirm it first.

## Target

The flight starts exactly where each picture is drawn on the arc, at full opacity, and lands in its row.
Same curve as today (the page's toggle runs `SharpitMotion.run`, i.e. `SharpitMotion.reveal`:
critically damped spring, response 0.32). No new curve.

## Repo conventions to follow

- Motion through `SharpitMotion` only.
- The arc stays a `visualEffect` (no state per scroll frame) — documented in
  `SHARPIT-APP/Features/Plan/CLAUDE.md` (« the strip is an arc … `visualEffect` … »).

## Steps

1. Feel check first (see Verification). If no picture jumps at the start, set this plan DONE with
   « checked, no jump » and stop.
2. If a jump shows: move the arc offset into layout for the matched picture only — compute the same
   `distance` with `onGeometryChange(for: CGFloat.self)` on the strip item in the
   `.named(Self.stripSpace)` space, store it in a per-item `@State` of a small `private struct`
   wrapping the strip item, and apply `.offset(y: arc)` *before* `.matchedGeometryEffect`. Keep the
   `visualEffect` path for everything else. Only do this if step 1 showed the jump.
3. If a picture is clipped at the first frame instead, move `.matchedGeometryEffect` outside the
   strip's `.mask` by giving the strip item `.zIndex(1)` while `isReordering` flips, or report.

## Boundaries

- Do NOT change the arc's depth (`stripArc = 30`) or the column layout.
- Do NOT replace `visualEffect` for the scrolling arc.
- If the cited lines differ, STOP and report.

## Verification

- **Mechanical**: build and `GuidedStrengthSessionTests` as in plan 007 → `** TEST SUCCEEDED **`.
- **Feel check**: `stress-strength` demo, select the 4th exercise so pictures sit at both ends, enable
  Simulator → Debug → Slow Animations, open « Réordonner les exercices »:
  - the end pictures leave from where they were drawn (low on the arc), not from 30 pt higher;
  - no picture is cut by the strip's edge fade on the first frames;
  - « OK » brings them back onto the arc without a jump at the end.
- **Done when**: recorded with `xcrun simctl io booted recordVideo`, stepped frame by frame: no discontinuity at frame 1 or the last frame.
