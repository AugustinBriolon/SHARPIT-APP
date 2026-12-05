# 011 — Step the rest ring under Reduce Motion

- **Status**: DONE (2026-12-05; built, unit tests green; feel check on the simulator below)
- **Commit**: 742a462, plus the uncommitted guided-session work of 2026-12-05.
- **Severity**: LOW
- **Category**: Accessibility
- **Estimated scope**: 1 file, ~4 lines

## Problem

During a rest, the foot's clock rings its tile with what remains; the ring drains with a 1 s linear
animation every second, Reduce Motion or not. The app's rule is that every motion honours Reduce
Motion through `SharpitMotion` (`SHARPIT-APP/CLAUDE.md`, « `SharpitMotion` honours Reduce Motion »).

```swift
// SHARPIT-APP/Features/Plan/GuidedStrength/GuidedStrengthWorkoutView.swift:1846 — current, in GuidedSessionStat
Circle()
    .trim(from: 0, to: progress)
    .stroke(mark, style: StrokeStyle(lineWidth: 2, lineCap: .round))
    .rotationEffect(.degrees(-90))
    .animation(.linear(duration: 1), value: progress)
```

## Target

With Reduce Motion on, the ring steps once a second (no animation); off, it drains as today.

```swift
@Environment(\.accessibilityReduceMotion) private var reduceMotion
// …
.animation(reduceMotion ? nil : .linear(duration: 1), value: progress)
```

The linear 1 s curve stays: it is a constant-rate countdown, the one case linear is right for.

## Repo conventions to follow

- Views read `@Environment(\.accessibilityReduceMotion)` (`SharpitMotion.swift` comment: « Views should
  prefer `@Environment(\.accessibilityReduceMotion)` »). Exemplar: `ExerciseMannequinView` in
  `ExerciseMannequin.swift`.

## Steps

1. Add `@Environment(\.accessibilityReduceMotion) private var reduceMotion` to `GuidedSessionStat`.
2. Change the `.animation` line as in Target.

## Boundaries

- Do NOT change the ring's width, colour or the 1 s tick.

## Verification

- **Mechanical**: build as in plan 007.
- **Feel check**: tick a set in the `stress-strength` demo to start a rest; with Settings → Accessibility →
  Motion → Reduce Motion on, the ring jumps once a second; off, it drains smoothly.
- **Done when**: both behaviours seen in the simulator.
