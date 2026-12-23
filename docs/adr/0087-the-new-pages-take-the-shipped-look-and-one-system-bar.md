# 87. The new pages take the shipped look, and one system bar

Date: 2026-12-24

## Status

Accepted. Amends [ADR 0085](0085-the-steel-design-is-built-beside-the-old-one.md) (no look of its own) and [ADR 0086](0086-the-steel-figures-are-drawn-by-our-own-renderer.md) (the shipped figure's colours).

## Context

The new design (ADR 0085) changed two things at once: how the athlete goes through the app, and what the app looks like (tempered steel, Geist, engravings). Tried whole on the iPhone, the athlete kept the first and refused the second (2026-12-23): the paths are better, the look of before is preferred by far. Three more remarks came with it: pages opening over Jour and out of the coach's button felt odd, the bar did not use Liquid Glass as the system does, and the shipped strength session was better than the new one.

## Decision

- The pages of `Steel/` keep their content and their sentences, and take every colour, size and font from the shipped design system. The metal, its font, its pictures and its shader's look are gone.
- One bar, the system's `TabView`: Jour, Semaine, Saison, Corps, and the coach on the button the system sets apart (`TabRole.prominent` from iOS 27, `.search` before), drawn as the app's mark. It stays under every page.
- What is read is pushed in its tab, what is written comes in a sheet. Each tab has one path: pages asked by a page join it through `SteelPusher`, because a path mixed with `navigationDestination(item:)` lost a page on the way back.
- The strength session under way is the shipped `GuidedWorkoutDockHost`; `SteelWorkout` and its pages are removed.
- The steel widgets, icon and launch screen (never committed) are dropped: the shipped ones stay.

## Consequences

- Both designs now share one look, so a page can be released without the others.
- The track no longer bends from the ring to the rail: the two pages are two tabs.
- The directory, its types and the setting keep the name « Steel »; renaming them waits until the old screens go, or the history of both would be lost in one change.
- Steel map engraving is gone, and with it the question of whether Apple's terms allowed it.
