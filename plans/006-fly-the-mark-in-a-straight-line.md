# 006 — Fly the launch mark in a straight line

- **Status**: DONE (2026-11-29; signed-out path checked frame by frame, signed-in avatar landing not re-recorded)
- **Commit**: 84fe5bb, plus the uncommitted avatar flight in `SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift` (if `SharpitLaunchSplash.swift` has no `isBackdropUp` state, STOP: the baseline is missing).
- **Severity**: MEDIUM
- **Category**: Easing & duration (path of on-screen movement)
- **Estimated scope**: 3 files, ~10 lines

## Problem

On a cold launch the splash's mark flies from the screen's centre to where the landing screen keeps
it (Résumé's avatar, top right; the welcome's mark, top left). The athlete asked for a straight
line: the mark currently draws a bent path, because its vertical offset is eased on its own
(`1 - (1 - p)²`, it rises first) while its horizontal offset follows progress linearly. On top of
the timing curve, the two axes reach their targets at different rates and the path bows.

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:124 — current
nonisolated static func pose(at progress: CGFloat, from start: CGRect, to landing: CGRect) -> Pose {
    let endScale = start.height > 0 ? landing.height / start.height : 1
    return Pose(
        scale: 1 + (endScale - 1) * progress,
        // An arc, not a line: its rise runs ahead of its drift sideways.
        offset: CGSize(
            width: (landing.midX - start.midX) * progress,
            height: (landing.midY - start.midY) * (1 - (1 - progress) * (1 - progress))
        )
    )
}
```

The timing is already the strong ease-in-out for on-screen movement and stays:

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:106 — current, unchanged by this plan
static var animation: Animation { .timingCurve(0.77, 0, 0.175, 1, duration: travel).delay(delay) }
```

## Target

Both axes move with the same `progress`, so the mark's centre stays on the segment from start to
landing at every frame. All easing comes from the animation's curve, cubic-bezier(0.77, 0, 0.175, 1)
(strong ease-in-out: on-screen movement from one place to another). Scale keeps following progress
linearly, so the mark shrinks evenly along the line.

```swift
// target
nonisolated static func pose(at progress: CGFloat, from start: CGRect, to landing: CGRect) -> Pose {
    let endScale = start.height > 0 ? landing.height / start.height : 1
    return Pose(
        scale: 1 + (endScale - 1) * progress,
        // A straight line: the animation's ease-in-out is the only easing.
        offset: CGSize(
            width: (landing.midX - start.midX) * progress,
            height: (landing.midY - start.midY) * progress
        )
    )
}
```

## Repo conventions to follow

- The pose is a pure `nonisolated static` function so it is tested without a view
  (exemplar: `SHARPIT-APPTests/LaunchMarkFlightTests.swift`, Swift Testing, `#expect`).
- One-line comments that say why (exemplar: the existing comment on the `delay` constant, line 99).
- The launch is described in prose in `CLAUDE.md` (repo root), in the paragraph that starts
  « for at least 0.6 s and at most 3.5 s »; it must match the code.

## Steps

1. `SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift`, in `pose(at:from:to:)`: replace the comment
   line `// An arc, not a line: its rise runs ahead of its drift sideways.` with
   `// A straight line: the animation's ease-in-out is the only easing.` and replace
   `height: (landing.midY - start.midY) * (1 - (1 - progress) * (1 - progress))` with
   `height: (landing.midY - start.midY) * progress`. Change nothing else in the function.
2. `SHARPIT-APPTests/LaunchMarkFlightTests.swift`: replace the test `risesAheadOfItsDriftSideways`
   (lines 19–22) with:
   ```swift
   @Test func travelsInAStraightLine() {
       let total = LaunchMarkFlight.pose(at: 1, from: start, to: landing).offset
       for progress in [0.25, 0.5, 0.75] as [CGFloat] {
           let offset = LaunchMarkFlight.pose(at: progress, from: start, to: landing).offset
           #expect(offset == CGSize(width: total.width * progress, height: total.height * progress))
       }
   }
   ```
3. `CLAUDE.md`: in the launch paragraph, replace the words « an arc of » with « a straight line of »
   (the duration that follows stays whatever it is: 0.55 s, or 0.4 s if plan 003 ran first).
4. `grep -rn "An arc\|an arc of\|rise runs ahead" SHARPIT-APP CLAUDE.md` → no result.

## Boundaries

- Do NOT change the animation curve, `travel`, `delay` or the scale interpolation.
- Do NOT touch `dismissMark()`, the backdrop or the landing report.
- If the `height:` line does not read exactly as quoted in **Problem**, STOP and report: the path may have been changed since.

## Verification

- **Mechanical** (repo root `SHARPIT-APP/`):
  `xcodebuild -project SHARPIT-APP.xcodeproj -scheme SHARPIT-APP -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' -derivedDataPath <a scratch folder outside the repo> -parallel-testing-enabled NO test -only-testing:SHARPIT-APPTests/LaunchMarkFlightTests -only-testing:SHARPIT-APPTests/LaunchCurtainTests`
  → `** TEST SUCCEEDED **`, including `travelsInAStraightLine`.
- **Feel check**, signed in (simulator `iPhone 17`) and signed out (another simulator where the app is signed out, e.g. `iPhone 18 Pro`):
  1. `xcrun simctl terminate <udid> app.sharpit.ios`; start `xcrun simctl io <udid> recordVideo --force out.mov`; `xcrun simctl launch <udid> app.sharpit.ios`; stop the recording after 20 s with SIGINT.
  2. Tile the flight at 30 fps: `ffmpeg -ss <lift time - 0.1> -t 0.9 -i out.mov -vf "fps=30,scale=240:-1,tile=14x2" -frames:v 1 path.png`.
  3. Lay a ruler from the mark's centre on the first flight frame to its centre on the landing: every frame in between has the mark's centre on that line (within ~2 pt), signed in towards the avatar and signed out towards the welcome's mark.
  4. Spacing between successive centres is small at both ends and largest mid-way (ease-in-out), with no frame where the mark stalls or jumps.
- **Done when**: the test passes, the doc says « a straight line », and both recordings show a straight, eased path.
