# 118. Recovery and effort are read as the night is

Date: 2027-01-01

## Status

Accepted. Carries [0115](0115-a-night-is-read-against-the-athletes-own-months.md), [0116](0116-a-month-of-nights-comes-in-one-answer.md) and [0117](0117-depth-is-light-never-a-box.md) to the two other pages of the day.

## Context

Récupération and Effort still stood as they did before Sommeil was redone: marks out of a hundred with no meaning, flat bars, and a page that filled itself a part at a time. The athlete chose the mock-ups of both (2027-01-01).

## Decision

1. **What is out of the ordinary stands large, what is not stands small.** On Récupération the measures that hold the body back come first with their month (`SteelSleepStandout`), the others on a small rule (`SteelSleepGauge`). Only the harmful side holds back: a heart rate variability above usual is a good sign.
2. **The stress of a day still running says nothing of the morning**, and its steps are not held against whole days.
3. **Effort is said on its scale**, the zone between two marks, then the heart hour by hour with each session under its hours. Its warmth is the day's own span, never a training zone.
4. **The two lines of fitness are named in the sentence that explains them**, each in its colour.
5. **A month comes at once** (`GET /api/v1/body/days`, SHARPIT ADR-256) through `SteelMonths`, which the nights now use too: kept on the iPhone, read at most once in ten minutes, the month before asked for ahead. Against a server without it, both pages read a day at a time and Récupération shows its marks (`parts`).

## Consequences

- A client that reads by the month must conform to `SleepNightsServing` and `BodyDaysServing`: the store casts, and a conformance forgotten is silent. `SteelNightsTests.realClient` holds `SharpitClient` to both.
- The battery is the watch's own only since it has been sent; before, it is estimated and says so.
