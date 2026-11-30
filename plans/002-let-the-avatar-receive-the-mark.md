# 002 — Let the avatar receive the mark instead of double-exposing it

- **Status**: TODO
- **Commit**: 4da7d4c, plus the uncommitted avatar flight in `SharpitLaunchSplash.swift` and `AccountAvatarButton.swift` (see plan 001's stamp).
- **Severity**: MEDIUM
- **Category**: Physicality & origin (crossfade between two shapes)
- **Estimated scope**: 1 file, ~15 lines
- **Depends on**: 001 (uses `LaunchCurtain.isHandedOver`)

## Problem

When the mark lands on Résumé's avatar, the green six-dot mark and the round photo are two
different shapes at the same place. The splash fades the mark out over 0.2 s at full size and
sharp, while the avatar shows through the fading backdrop: for those frames both are visible on
top of each other.

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:39 — current
Self.mark
    .symbolEffect(.breathe, isActive: !reduceMotion && markExit == nil)
    .modifier(LaunchMarkFlight(progress: hasLanded ? 1 : 0, landing: curtain?.markLanding))
    .scaleEffect(markExit == .fading ? 1.08 : 1)
    .opacity(markExit == .fading || markExit == .landed ? 0 : 1)
```

The avatar itself does nothing as the mark arrives:

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:154 — current
private struct LaunchMarkLandingReport: ViewModifier {
    @Environment(LaunchCurtain.self) private var curtain: LaunchCurtain?

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            guard let curtain, curtain.isUp else { return }
            curtain.markLanding = frame
        }
    }
}
```

## Target

- As it fades on the landing, the mark shrinks a little and blurs 2 pt, so the eye reads it
  dissolving *into* the avatar rather than sitting on it.
- The landing (avatar or welcome mark) starts at 94 % scale under the splash and settles to
  100 % when the hand-over happens, so it seems to take the mark in.

Values: mark on `.landed` → `scaleEffect(0.9)`, `blur(radius: 2)`, opacity 0 (already);
landing → `scaleEffect(0.94)` until `isHandedOver`, then `.spring(duration: 0.35, bounce: 0)`
to `1`. Bounce 0: the app's springs are critically damped (see `SharpitMotion.revealDamping`).

## Repo conventions to follow

- Animations go through `SharpitMotion.run(_:_:)` (`SHARPIT-APP/DesignSystem/SharpitMotion.swift:74`),
  which drops them under Reduce Motion.
- State-driven modifiers on the mark live in the same chain (exemplar: the `.scaleEffect(markExit == .fading ? 1.08 : 1)` line above).

## Steps

1. In `SharpitLaunchSplash.swift`, replace the two lines
   ```swift
   .scaleEffect(markExit == .fading ? 1.08 : 1)
   .opacity(markExit == .fading || markExit == .landed ? 0 : 1)
   ```
   with
   ```swift
   .scaleEffect(markExit == .fading ? 1.08 : markExit == .landed ? 0.9 : 1)
   // Dissolves into what it landed on rather than double-exposing a different shape.
   .blur(radius: markExit == .landed ? 2 : 0)
   .opacity(markExit == .fading || markExit == .landed ? 0 : 1)
   ```
2. Replace `LaunchMarkLandingReport` with:
   ```swift
   private struct LaunchMarkLandingReport: ViewModifier {
       @Environment(LaunchCurtain.self) private var curtain: LaunchCurtain?
       /// False while the splash covers it: it settles as the mark lands, as if taking it in.
       @State private var hasReceived = true

       func body(content: Content) -> some View {
           content
               .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                   // Only the launch reads it: once lifted, a scroll or a rotation is nobody's business.
                   guard let curtain, curtain.isUp else { return }
                   curtain.markLanding = frame
               }
               // After the geometry read, so the reported frame is the settled one.
               .scaleEffect(hasReceived ? 1 : 0.94)
               .onChange(of: curtain?.isHandedOver, initial: true) { _, handedOver in
                   if handedOver == false {
                       hasReceived = false
                   } else if !hasReceived {
                       SharpitMotion.run(.spring(duration: 0.35, bounce: 0)) { hasReceived = true }
                   }
               }
       }
   }
   ```
   The modifier order matters: `onGeometryChange` must come before `scaleEffect`.

## Boundaries

- Do NOT change the flight path, its curve or its duration.
- Do NOT add anything to `AccountAvatarButton.swift` or `AuthGate.swift`: the landing behaviour lives in `LaunchMarkLandingReport` only.
- If `LaunchCurtain.isHandedOver` does not exist, STOP: run plan 001 first.

## Verification

- **Mechanical**: same `xcodebuild ... test -only-testing:SHARPIT-APPTests/LaunchCurtainTests -only-testing:SHARPIT-APPTests/LaunchMarkFlightTests` as plan 001 → `** TEST SUCCEEDED **`.
- **Feel check** (recording and tiling as in plan 001, but at 30 fps: `fps=30`):
  - On the frames of the final fade, the six dots never sit sharp over the photo: they are smaller and soft while the photo comes up.
  - The avatar grows slightly (94 % → 100 %) as the backdrop fades, with no overshoot.
  - Signed out: the welcome's mark does the same settle, and nothing jumps when the splash's mark disappears.
- **Done when**: no frame shows a sharp six-dot mark over the round photo, and no frame shows the landing jump in size.
