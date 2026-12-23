# Steel

The new design, built beside the Clinique screens (`docs/adr/0085`). Loaded when working here. Repo-wide rules live in the root `CLAUDE.md`; its « Design system » section describes Clinique and does not apply here.

**No bridge.** A steel page uses only what is in this directory, over the existing stores and clients. No Clinique screen uses a steel component. Unreleased: reached in Debug builds only.

**The rules the athlete set (2026-12-22 and 23).**

- **Engraved is read, glass is touched.** Steel carries what is known; a sentence is answered by its one glass word (`GlassWord`).
- **`SteelTemperedButtonStyle` commits the body or the plan**: one a screen at most, often none. Everything else is `SteelColdButtonStyle`.
- **A number is never picked from a list**: its glass word opens a `SteelRule`. What waits behind it `stepsBack`.
- **A personal value is never coloured as good or bad**: rails fill in `SteelColor.fill`, whatever the value.
- **Engravings** (`SteelEngraving`) stand at the head of a line. Colour means on, done or a sport; bare metal means off or a plain door. A table of numbers has none. Provider logos are the owners' official files, plain, never engraved.
- **Switches** are metal in both states (`.toggleStyle(.steel)`), never a tint.
- **No container, no coloured bar in the margin of a row, 24 pt at the sides**, one place of colour a page.
- **A chart is filled downwards and fades.**
- **A page opens from what was touched**, never pushed from the right. An animation is caused by the finger or understood at once; Reduce Motion always has its still version.
- **Never sculpt or draw a human body.**

**Building blocks.** A page ends on `.steelPage()`, which lays it on `SteelPlate` and undoes the root's rounded font. Type is Geist through `SteelType` and `SteelSentence`, which follow the athlete's text size. `SteelTrack` is a milled length holding amounts, `SteelSlider` a value set by a knob on it, `SteelBall` and `SteelKnob` the turned balls, `SteelKnot` the brand's mark, whose trace runs once.

**Jour and Semaine (lot 1, 2026-12-23).** `SteelShell` replaces the tab bar when Paramètres → « Nouveau design » is on (`SteelPreview`, Debug only); `RootView` keeps everything under it. Pages never open each other: they hand a `SteelOpening` to the shell, which shows the steel page or, until its lot, the shipped one. A link or a notification still speaks in `ShellTab`s; the shell follows them.

- **What is said is read apart from what is drawn.** `SteelDayReading`, `SteelWeekReading` and `SteelSessionReading` are pure and tested. The day's sentence comes from the day's own data for the hour under the finger; a session whose hour has passed is asked about, never assumed done. A shape not known is not drawn.
- **The ring covers the day the athlete lives**, from this morning's wake-up to tonight's bedtime.
- **The track** (`Track/`) is one shader from ring to rail. Its source is a string compiled at launch: a `.metal` file would ask every Mac and CI for a toolchain Xcode no longer ships. `SteelFold` moves one number on the display's clock while SwiftUI sleeps; at rest each page draws its own track, in flight the stage draws the only one and carries the balls.
- **A read never sends Jour back to loading**: two reads crossing left it waiting for good.
- **An offer is refused or accepted on its own row** (`SteelWeekOffer`, over `PlanAdjustmentStore`); a change with no row on screen is listed under them, so nothing is applied unseen.
- `-SharpitSteelDemo day|week|rest|sick|empty|offline|proposal|done` shows the pages without an account.

Haptics go through `SharpitHaptics`, a notch under the finger only: `sensoryFeedback` froze the first touch for seconds.

**Looking at it.** `-SharpitSteelGallery YES`, or Paramètres → « Nouveau design » in a Debug build. The pill at the bottom counts the frames the screen waited for; a tap starts it again.
