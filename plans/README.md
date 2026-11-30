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
