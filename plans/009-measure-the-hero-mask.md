# 009 — Measure the hero's fade mask, replace it if it costs frames

- **Status**: DONE (2026-12-05; the mask is gone at the athlete's request — it veiled the top of the figure — so there is nothing left to measure)
- **Commit**: 742a462, plus the uncommitted guided-session work of 2026-12-05.
- **Severity**: MEDIUM
- **Category**: Performance
- **Estimated scope**: 1 file, ~10 lines — only if the measure confirms the cost

## Problem

The guided session's hero (a RealityKit mannequin moving every frame) is masked by a gradient so a bar
or cable fades out at the top instead of being cut. A `.mask` over a continuously rendering 3D view is
a likely offscreen pass per frame. Unmeasured.

```swift
// SHARPIT-APP/Features/Plan/GuidedStrength/GuidedStrengthWorkoutView.swift:538 — current
ExerciseMannequinView(motion: motion, showsStage: false, isHeld: heroIsCovered || isReordering)
    .mask(
        LinearGradient(
            stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 1)],
            startPoint: .top, endPoint: .bottom
        )
    )
```

## Target

Same look — the top 14 % of the hero fades to the page's background — with no mask on the 3D view, if
and only if the mask shows a cost.

## Repo conventions to follow

- The page's background is `cliniqueSheet(wash: .neutral, height: 470)` on the overview: at the hero's
  top the visible colour is `SharpitColor.washNeutral` blending into `SharpitColor.card`.
- Colours only from `SharpitColor` tokens.

## Steps

1. Measure (see Verification) with the mask, then with the `.mask(...)` lines commented out. Same
   exercise, same device, 20 s each.
2. If the hitch rate or GPU time differs by less than 5 %, set this plan DONE with the figures and stop.
3. Otherwise replace the mask with an overlay at the top:
   `.overlay(alignment: .top) { LinearGradient(colors: [SharpitColor.washNeutral, SharpitColor.washNeutral.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 260 * 0.14).allowsHitTesting(false) }`
   and check in light and dark mode that no band shows against the wash.

## Boundaries

- Do NOT change the hero's height, the mannequin or its `isHeld` logic.
- If the overlay shows a visible band in either appearance, revert to the mask and report the figures.

## Verification

- **Mechanical**: build as in plan 007.
- **Measure**: on « iPhone Agt » (Debug build, `devicectl` install), `stress-strength` demo, rowing
  exercise shown, run `xctrace record --template 'Animation Hitches' --time-limit 20s --device "iPhone Agt" --attach SharpIt`
  with and without the mask; compare hitch ratio (ms/s).
- **Feel check**: the cables of the ring row still fade out at the top in light and dark; no hard edge.
- **Done when**: figures for both runs are written in this file's Status line.
