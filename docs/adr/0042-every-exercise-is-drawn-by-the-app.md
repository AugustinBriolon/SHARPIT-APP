# 42. Every exercise is drawn by the app

Date: 2026-11-28

## Status

Accepted. Supersedes [0037](0037-every-exercise-shows-its-gym-visual-picture.md).

## Context

Exercises showed Gym Visual's GIFs and stills, fetched from a public dataset's CDN. The pictures are
180 px, and their licence for SharpIt was never settled (0037); buying the originals is out of the
athlete's budget. The app now draws every one of the catalog's 1,324 exercises with its own 3D
mannequin (`ExerciseMannequin.swift`, `scripts/exercise-motions.py`, `scripts/exercise_coverage.py`).

## Decision

- No third-party picture is shown or fetched: the GIF player, the remote stills, the CDN address and
  the « © Gym visual » notice are removed. Lists show the mannequin's still, rendered ahead and
  bundled (HEIC); sheets show the mannequin moving.
- The bundled `exercises-index.json` keeps what is not anyone's work: ids, exercise names, aliases,
  body part, equipment and target muscle. The dataset's media ids are dropped from it.
- The « Comment faire » texts and the body map are our own.

## Consequences

- Nothing to license before an App Store submission; no network read to show an exercise.
- A new exercise in the catalog needs a motion (or falls back to the plain motion of the muscle it
  works) and a rendered still (`scripts/exercise-thumbs.sh`).
