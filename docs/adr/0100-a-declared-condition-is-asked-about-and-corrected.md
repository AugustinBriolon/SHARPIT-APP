# 100. A declared condition is asked about, and corrected at any time

Date: 2026-12-27

## Status

Accepted. Extends [0094](0094-a-done-session-opens-on-its-course-and-hides-no-figure.md).

## Context

A condition declared in the first questions could not be corrected afterwards, and no session ever asked about it. The server now keeps an answer after a session and holds the plan on it (SHARPIT ADR-243).

## Decision

- **« Ton souffle ? »** stands under the feelings of a done session, with the pains: one line, three answers from the word, and one sentence on who to see when the answer is a sign to act on. « Alléger la suite » follows as for a pain.
- **« Ta santé »** is a page of « Toi », with the same lines as the first questions (`SteelHealthGrounds`). A change is shown at once and taken back if it could not be sent.
- **An answer touched again counts as a new one** (`renewed`). That is how a stop after a warning sign is lifted, and the page says so for the two conditions that stop.

## Consequences

- The words of the question come from the server; the app holds none of them.
