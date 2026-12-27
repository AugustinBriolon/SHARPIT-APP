# 96. The welcome is a plan that repairs itself

Date: 2026-12-27

## Status

Accepted.

## Context

The welcome showed a ring that meant nothing yet to someone who had never opened the app, and a promise (« Ton plan se répare tout seul. ») that nothing on screen kept. The athlete wanted it worked again, liked a first version where a week lost a session and found it another day, and asked for one that runs without end, with a different programme each week, without names or durations, and that answers the finger.

## Decision

- **The promise is shown** (`SteelWelcomeWeek`): a plan without end runs down the screen on the season's own line, one session missed each week and moved to a rest day, its load with it.
- **A session is missed once, in time, as it is read** (`SteelEndlessPlan`, tested), and stays where it went. It was first a function of the place: a throw then played weeks of repairs in a second. `SteelDrift` keeps the finger's speed, up to seven days a second, then the plan takes its own pace again.
- **One `Canvas` draws it all.** With the balls as views over a drawn line, the iPhone showed them a frame apart, off the line, and skipped frames.
- **The light belongs to the sessions**: each one lights the land beside it and the line near it, and its light leaves with it. A rainbow of loads in three bands was found ugly.
- **A session touched is missed too.** The whole row answers, since a ball that moves is hard to aim at.
- **Only the days are written**, the one read large; the headline never changes.
- The sign-in sheet is as tall as what it asks, so the plan stays in sight behind it.

## Consequences

- The screen draws at every frame while it is shown. Under Reduce Motion it does not run by itself and still follows the finger; at the accessibility text sizes the words take its place.
- The drawing is hidden from VoiceOver: the headline and the two buttons say all there is to do.
