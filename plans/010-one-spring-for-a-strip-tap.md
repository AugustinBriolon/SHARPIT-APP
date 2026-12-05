# 010 — One spring for a tap in the strip

- **Status**: DONE (2026-12-05; built, unit tests green; feel check on the simulator below)
- **Commit**: 742a462, plus the uncommitted guided-session work of 2026-12-05.
- **Severity**: LOW
- **Category**: Cohesion & tokens
- **Estimated scope**: 1 file, 1 line

## Problem

A tap on an exercise in the strip runs two springs: the hero and card swap with
`SharpitMotion.selection` (response 0.24), while the strip re-centres with the default of
`SharpitMotion.run`, `SharpitMotion.reveal` (response 0.32). The picture arrives in the middle after
the page has already changed: one gesture, two endings.

```swift
// SHARPIT-APP/Features/Plan/GuidedStrength/GuidedStrengthWorkoutView.swift:155 — current
SharpitMotion.run(SharpitMotion.selection) { selectedExercise = name }
```

```swift
// GuidedStrengthWorkoutView.swift:607 — current
.onChange(of: selected) { _, name in
    SharpitMotion.run { proxy.scrollTo(name, anchor: .center) }
}
```

## Target

```swift
.onChange(of: selected) { _, name in
    SharpitMotion.run(SharpitMotion.selection) { proxy.scrollTo(name, anchor: .center) }
}
```

## Repo conventions to follow

- `SharpitMotion.selection`: « a control following the finger … faster than `reveal` because the
  athlete is waiting on it » (`SHARPIT-APP/DesignSystem/SharpitMotion.swift`).

## Steps

1. Edit line 607 as in Target. Nothing else.

## Boundaries

- Do NOT touch `selectExercise` or `turnTransition`.

## Verification

- **Mechanical**: build as in plan 007.
- **Feel check**: `stress-strength` demo, Slow Animations on, tap the exercise two to the right: the
  strip's centring and the card's slide end together.
- **Done when**: both motions settle on the same frame in a slowed recording.
