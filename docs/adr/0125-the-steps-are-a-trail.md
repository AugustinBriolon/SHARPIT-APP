# 125. The steps are a trail

Date: 2027-01-01

## Status

Accepted. Carries [0122](0122-each-measure-has-its-own-object.md) and [0124](0124-a-chapter-opens-one-whole-page.md) to the steps.

## Context

The steps opened the common page of a marker: a curve, a low, a high. The athlete chose a mock-up made of their own year (2027-01-01, `maquettes/pas-2027-01/`). Their data said one thing nothing showed: the days they ride are those they walk least, under the days of rest.

## Decision

1. **The day is a trail of prints**, one a thousand steps, landing one after the other. Past sixteen thousand a print stands for two, then five, and the page says so.
2. **It is held to the athlete's own weekday, dotted ahead**, never to a target: nothing is left to do. The health reference stands at the foot of the page, as a link observed.
3. **What makes them walk is read from their own days** (`SteelWalk.habits`, tested): a day takes the name of the sport that makes the most steps, and a kind of day needs five of them.
4. **A month or a weekend is named only when it stands out by a tenth.**
5. **A day under 500 steps is a watch left behind**, and leaves every mean; today is never in one.

## Consequences

- The year comes from `/api/v1/body/series` and the sports from the list of activities, kept on the iPhone as every last answer is.
- The graph by spans and under the finger stays, as « Jour par jour ».
