# Animation plans — launch mark hand-over

From an `improve-animations` audit of the splash → Résumé / welcome transition (2026-11-29).
Baseline: commit 4da7d4c plus the uncommitted avatar flight in `SharpitLaunchSplash.swift` and
`AccountAvatarButton.swift`. Commit that flight before running these plans.

| # | Plan | Severity | Status |
| --- | --- | --- | --- |
| 001 | [Reveal the landing screen when the mark lands](001-reveal-the-landing-screen-after-the-mark-lands.md) | HIGH | DONE |
| 002 | [Let the avatar receive the mark](002-let-the-avatar-receive-the-mark.md) | MEDIUM | TODO |
| 003 | [Shorten the hand-over to 0.4 s](003-shorten-the-hand-over.md) | MEDIUM | TODO |
| 004 | [Name the hand-over's curves](004-name-the-hand-over-curves.md) | LOW | TODO |
| 005 | [Check the departure frame by frame](005-check-the-mark-s-departure-frame-by-frame.md) | LOW | TODO |
| 006 | [Fly the mark in a straight line](006-fly-the-mark-in-a-straight-line.md) | MEDIUM | DONE |

## Order and dependencies

1. **001** first: it adds `LaunchCurtain.isHandedOver`, which 002 needs, and removes the copied duration in `AuthGate.swift`, which 003 relies on.
2. **002** and **003** next, in either order (different lines of the same file).
3. **004** after 001 and 003: it rewrites the same lines.
4. **006** at any point before 005: it changes only the path (`pose`), independent of 001–004. If 003 already ran, its doc line reads « an arc of 0.4 s »; 006 turns it into « a straight line of 0.4 s ».
5. **005** last: it judges the final departure, so it must run on the finished flight.

Not planned on purpose: under Reduce Motion the splash leaves without any fade. That is the
documented choice of `docs/adr/0018-cold-launch-holds-one-splash-until-the-landing-screen-is-ready.md`.

---

# Animation plans — guided strength session (2026-12-05)

From an `improve-animations` audit of the guided session's new motion: exercise strip on an arc,
pinned hero, in-page reorder column, rest ring. Baseline: commit 742a462 plus the uncommitted
guided-session work of 2026-12-05 (`GuidedStrengthWorkoutView.swift` with `reorderColumn`). Commit
that work before running these plans.

| # | Plan | Severity | Status |
| --- | --- | --- | --- |
| 007 | [Keep the dragged exercise under the finger, and out of the page's state](007-keep-the-dragged-exercise-under-the-finger.md) | HIGH | DONE |
| 008 | [Start the strip → column flight from the arc](008-start-the-column-flight-from-the-arc.md) | MEDIUM | TODO |
| 009 | [Measure the hero's fade mask](009-measure-the-hero-mask.md) | MEDIUM | TODO |
| 010 | [One spring for a tap in the strip](010-one-spring-for-a-strip-tap.md) | LOW | TODO |
| 011 | [Step the rest ring under Reduce Motion](011-step-the-rest-ring-under-reduce-motion.md) | LOW | TODO |
| 012 | [Lift the picked-up row, mark a finished exercise, fly the names in](012-lift-the-picked-up-row.md) | LOW | TODO |

## Order and dependencies

1. **007** first: it moves the reorder row into `GuidedReorderRow`, which 012 edits.
2. **010** and **011** at any point: one line each, independent.
3. **008** after 007 (same reorder toggle); it starts with a feel check and may end there.
4. **009** needs « iPhone Agt » for the measure; it may end at the measure.
5. **012** last.

Audit findings 1 (dragged row leaves the finger) and 2 (per-frame page redraw) share their code and
are merged into 007.
