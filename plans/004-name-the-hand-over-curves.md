# 004 — Name the launch hand-over's curves in SharpitMotion

- **Status**: TODO
- **Commit**: 4da7d4c, plus the uncommitted avatar flight (see plan 001's stamp).
- **Severity**: LOW
- **Category**: Cohesion & tokens
- **Estimated scope**: 3 files, ~15 lines
- **Depends on**: 001, 003 (touches the same lines; do it last of the three)

## Problem

One hand-over, three hand-typed curves, one of them copied between two files:

```swift
// SHARPIT-APP/App/SharpitApp.swift:15 — current
@State private var launchCurtain = LaunchCurtain { lift in
    // Critically damped: it settles without a bounce, quick enough not to hold Résumé back.
    SharpitMotion.run(.spring(response: 0.35, dampingFraction: 1), lift)
}
```

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:21 — current
/// The curtain's own lift (`SharpitApp`): the mark fades in step with the backdrop.
private static let fadeOut = Animation.spring(response: 0.35, dampingFraction: 1)
```

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:79 — current (inside dismissMark)
withAnimation(.easeOut(duration: 0.2)) {
```

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:106 — current
static var animation: Animation { .timingCurve(0.77, 0, 0.175, 1, duration: travel).delay(delay) }
```

## Target

Two named values in `SharpitMotion`, used everywhere above:

```swift
/// The launch curtain lifting and the splash's backdrop fading with it: critically damped,
/// quick enough not to hold the first screen back.
static let curtainLift = Animation.spring(response: 0.35, dampingFraction: 1)

/// Movement from one place on screen to another (the launch mark's flight): eased hard at both
/// ends, cubic-bezier(0.77, 0, 0.175, 1).
static func move(duration: TimeInterval) -> Animation {
    .timingCurve(0.77, 0, 0.175, 1, duration: duration)
}
```

The final fade after landing uses the existing `SharpitMotion.fade` (`easeOut`, 0.28 s), not a
new 0.2 s literal.

## Repo conventions to follow

- Tokens live in `SHARPIT-APP/DesignSystem/SharpitMotion.swift`, each with a one-line why
  (exemplar: `arrivalDuration` and its comment at lines 9–12).
- Callers go through `SharpitMotion.run(_:_:)` when the change must be dropped under Reduce Motion.

## Steps

1. `SharpitMotion.swift`: add `curtainLift` and `move(duration:)` from **Target**, after `selectionDamping` (line 22).
2. `SharpitApp.swift:17`: `SharpitMotion.run(.spring(response: 0.35, dampingFraction: 1), lift)` → `SharpitMotion.run(SharpitMotion.curtainLift, lift)`. Keep the comment above it.
3. `SharpitLaunchSplash.swift`: delete `fadeOut` and its comment (lines 21–22); replace its use `withAnimation(Self.fadeOut) {` with `withAnimation(SharpitMotion.curtainLift) {`.
4. `SharpitLaunchSplash.swift`, `LaunchMarkFlight.animation`: body becomes `SharpitMotion.move(duration: travel).delay(delay)`.
5. `SharpitLaunchSplash.swift`, `dismissMark()`: `withAnimation(.easeOut(duration: 0.2)) {` → `withAnimation(SharpitMotion.fade) {`.
6. `grep -n "timingCurve\|easeOut(duration\|dampingFraction" SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift SHARPIT-APP/App/SharpitApp.swift` → no result.

## Boundaries

- Do NOT change any other screen's animations to the new tokens.
- Do NOT change values: the lift spring, the curve and the travel stay what they are; only the 0.2 s fade becomes 0.28 s, on purpose.

## Verification

- **Mechanical**: build and the two launch test suites (plan 001's command) pass.
- **Feel check**: one signed-in recording (plan 001's method): the final fade is a touch slower (0.28 s) and still ends cleanly on the avatar; nothing else differs from before this plan.
- **Done when**: step 6's grep is empty and the tests pass.
