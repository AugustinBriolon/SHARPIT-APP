# 129. The muscles through time

Date: 2027-01-02

## Status

Accepted. Carries [0122](0122-each-measure-has-its-own-object.md) to the muscles. Reads SHARPIT ADR-265.

## Context

« Tes muscles » showed the body in colours and a list of percentages. It said where each muscle stood, never the question one has: when will it be ready? The athlete chose a mock-up made of their own sessions (`maquettes/muscles-2027-01/`), and asked that the forecast count the planned sessions and how hard they are meant to be.

## Decision

1. **The object is their body, and time under it.** `SteelMuscleRail` runs from two days before to two after; slid, the body, the sentence and the groups are those of that moment (`SteelMuscleCourse`).
2. **The curve is one muscle's**: the one touched, else the one that goes the lowest. Behind now it is a line, ahead it is dotted; a session done is a full round on it, a planned one a dashed round.
3. **The sentence says what is about to happen before what is**: « Ta course de 11:15 va recharger tes mollets et tes cuisses ». Ahead, it says what it counts on: the planned sessions, or rest.
4. **Ready means ready for good**: 80 % and no fall below it in the days read.
5. **A muscle touched says where its fatigue comes from**, each session by what is left of it at that moment, and asks how it feels, now only.
6. **The room of the sentence is kept**, or the rail would move under the finger.
7. **The list is two groups of rounds**, in the order of now: while time slides, a muscle only changes group. Every gesture of the page before stays: turning and zooming the body, choosing a day, saying how a muscle feels (also held on its round).

## Consequences

- Against a server before ADR-265 there is no rail nor sources; the body, the sentence and the groups stand.
- The times are the athlete's wall clock written as UTC, read with a calendar of that zone.
