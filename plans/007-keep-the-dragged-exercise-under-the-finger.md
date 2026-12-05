# 007 — Keep the dragged exercise under the finger, and out of the page's state

- **Status**: DONE (2026-12-05; `GuidedReorderRow` with `@GestureState`, lifted row out of the animation; tests green; a three-place drag checked on the simulator — the 1:1 tracking mid-drag and the Instruments count not seen: the simulator could not record)
- **Commit**: 742a462, plus the uncommitted guided-session work of 2026-12-05 (if `GuidedStrengthWorkoutView.swift` has no `reorderColumn`, STOP: the baseline is missing).
- **Severity**: HIGH
- **Category**: Interruptibility (1:1 tracking) + Performance
- **Estimated scope**: 1 file, ~60 lines moved, ~20 changed

Covers two audit findings that share the same code: the dragged row leaves the finger on each place it
crosses, and every drag frame recomputes the whole page.

## Problem

« Réordonner les exercices » lays the exercises as a column; a row is dragged by its handle. The drag
lives in the page's own state and its moves are animated with the dragged row included.

```swift
// SHARPIT-APP/Features/Plan/GuidedStrength/GuidedStrengthWorkoutView.swift:37 — current
@State private var reorderDrag: (name: String, start: Int, offset: CGFloat)?
```

```swift
// GuidedStrengthWorkoutView.swift:684 — current (inside reorderGesture)
.onChanged { value in
    let groups = session.exerciseGroups
    guard let current = groups.firstIndex(where: { $0.name == name }) else { return }
    let start = reorderDrag?.name == name ? reorderDrag?.start ?? current : current
    let steps = Int((value.translation.height / Self.reorderRowHeight).rounded())
    let target = min(max(start + steps, 0), groups.count - 1)
    let offset = value.translation.height - CGFloat(target - start) * Self.reorderRowHeight
    guard target != current else {
        reorderDrag = (name, start, offset)
        return
    }
    SharpitMotion.run(SharpitMotion.selection) {
        session.moveExercises(fromOffsets: [current], toOffset: target > current ? target + 1 : target)
        reorderDrag = (name, start, offset)
    }
    SharpitHaptics.play(.notch(major: false))
}
```

1. **Tracking.** When a place is crossed, the dragged row's new layout position springs over
   ~0.24 s (`SharpitMotion.selection`). The next `onChanged` sets its `offset` without animation, so
   for those 0.24 s the row sits at « animating layout + raw offset » and drifts off the finger. A row
   held by the finger must never animate; only the rows it passes should.
2. **Cost.** `reorderDrag` is `@State` of `GuidedStrengthWorkoutView`. Every drag frame (60–120 Hz)
   re-evaluates the whole page body — the hero, the hidden overview `ScrollView` with every exercise
   card (kept mounted at opacity 0 on purpose), the foot — not just the column.

## Target

- The finger's offset lives in a small child view's `@GestureState`, so a drag frame redraws that row only.
- The page keeps one piece of state for the drag: which exercise is lifted (`String?`), changed twice per drag.
- A crossing moves the exercise inside `SharpitMotion.run(SharpitMotion.selection)` as today; the lifted
  row opts out of that animation with `.transaction { $0.animation = nil }` while lifted, so it stays
  1:1 with the finger. Other rows keep the spring (critically damped, response 0.24 — the existing
  `SharpitMotion.selection`; do not add a new curve).
- On release the lifted row settles into its slot with `SharpitMotion.selection`.
- Haptic notch per place crossed: unchanged (`SharpitHaptics.play(.notch(major: false))`).

## Repo conventions to follow

- Motion only through `SharpitMotion` (`SHARPIT-APP/DesignSystem/SharpitMotion.swift`): `run(_:_:)`,
  `selection`. Never `withAnimation` with a literal curve.
- Haptics only through `SharpitHaptics`.
- Exemplar of a small gesture-owning child view: `GuidedHeartRateChip` (`GuidedStrengthWorkoutView.swift`,
  bottom of the file) — a `private struct` taking what it needs as parameters and closures.

## Steps

1. Replace `@State private var reorderDrag: (name: String, start: Int, offset: CGFloat)?` with
   `@State private var liftedExercise: String?`. Update `reorderColumn`'s
   `.scrollDisabled(reorderDrag != nil)` to `.scrollDisabled(liftedExercise != nil)`.
2. Add, at the bottom of the file, `private struct GuidedReorderRow: View` holding what `reorderRow`
   draws today (picture with its `matchedGeometryEffect(id: group.name, in: namespace)`, name, handle,
   divider, lifted background, accessibility actions). Parameters: `group`, `index`, `count`,
   `namespace: Namespace.ID`, `rowHeight: CGFloat`, `isLifted: Bool`, and closures
   `lift: () -> Void`, `move: (_ toIndex: Int) -> Void`, `drop: () -> Void`, `moveBy: (Int) -> Void`
   (the VoiceOver « Monter » / « Descendre »).
3. In `GuidedReorderRow`, keep the finger's state local:
   `@GestureState private var translation: CGFloat = 0` and `@State private var startIndex: Int?`.
   The handle's gesture (keep `.highPriorityGesture`, `minimumDistance: 2`, `.global`):
   - `.updating($translation) { value, state, _ in state = value.translation.height }`
   - `.onChanged`: on first call set `startIndex = index` and call `lift()`; compute
     `target = clamp(startIndex! + Int((value.translation.height / rowHeight).rounded()), 0, count - 1)`;
     if `target != index`, call `move(target)` (the page moves the exercise and plays the notch).
   - `.onEnded`: `startIndex = nil`, call `drop()`.
   - Offset drawn: `.offset(y: isLifted ? translation - CGFloat(index - (startIndex ?? index)) * rowHeight : 0)`.
   - `.transaction { if isLifted { $0.animation = nil } }` on the row.
4. In the page, replace `reorderRow(_:index:count:)` and `reorderGesture(_:)` with the row:
   `lift: { liftedExercise = group.name }`,
   `move: { target in SharpitMotion.run(SharpitMotion.selection) { session.moveExercises(fromOffsets: [index], toOffset: target > index ? target + 1 : target) }; SharpitHaptics.play(.notch(major: false)) }`,
   `drop: { SharpitMotion.run(SharpitMotion.selection) { liftedExercise = nil } }`,
   `moveBy: { delta in moveExercise(from: index, to: index + delta) }`.
5. Delete the now-unused `reorderDrag` code paths. Keep `moveExercise(from:to:)` and `reorderRowHeight`.

## Boundaries

- Do NOT touch the strip, the hero, the foot or `GuidedStrengthSession.moveExercises`.
- Do NOT change the row's look (sizes, font, divider, shadow values).
- Do NOT add dependencies.
- If the code at the cited lines differs, STOP and report.

## Verification

- **Mechanical**: from `SHARPIT-APP/`,
  `xcodebuild -project SHARPIT-APP.xcodeproj -scheme SHARPIT-APP -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO test -only-testing:SHARPIT-APPTests/GuidedStrengthSessionTests`
  → `** TEST SUCCEEDED **` (`moveExercises` keeps each exercise's sets with it).
- **Feel check**: `xcrun simctl spawn booted defaults write app.sharpit.ios SharpitScreenDemo stress-strength`,
  launch, « … » → « Réordonner les exercices », drag « Squat » down three places slowly by its handle:
  - the row never leaves the finger, even right after each notch;
  - the rows it passes slide up smoothly, no jump;
  - on release it settles into its slot without overshoot.
  - In the simulator, Debug → Slow Animations: the lifted row still follows the pointer 1:1 while the others move slowly.
- **Done when**: no `reorderDrag` left in the file; Instruments' SwiftUI template shows `GuidedStrengthWorkoutView.body`
  evaluated only on crossings during a drag, not per frame.
