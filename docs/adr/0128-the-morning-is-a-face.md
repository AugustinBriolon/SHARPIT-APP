# 128. The morning is a face

Date: 2027-01-01

## Status

Accepted. Follows [0127](0127-the-journal-is-a-notebook.md).

## Context

The morning check-in asked its four questions with four rows of the same emojis, grey until slid: « un peu vieillot comparé au reste de l'app » (the athlete, 2027-01-01). They chose the mock-up of a face (`maquettes/humeur-2027-01/`).

## Decision

1. **One face, a feature an answer** (`SteelMorningFace`): the mouth is the mood, the eyes the energy, the brows the stress, the plasters the soreness. Not answered, a feature is a dotted line and the face is pale.
2. **Stress is worry, never anger**: the inner end of the brows goes up. Turned down, a good morning under stress looked wicked.
3. **Four tracks of five steps** (`SteelStepTrack`), read by a finger that goes sideways only, so that the page still scrolls. Nothing is answered before a touch.
4. **The face stands in the journal's « Humeur » round, not on the page**: water, coffee, driving and mood are the four rounds, stickers are what was done. Stuck there too for one evening, it was taken off (the athlete, 2027-01-02).
5. **Until the check-in is read, the mood the journal holds draws the mouth, over plain eyes**, so the round does not change twice.
6. **Where stickers were put goes to a protected file** out of the backups, as the drafts of the check-in: their names are answers.

## Consequences

- The journal reads the check-in of each day it opens, one request more on days whose row already had its mood.
