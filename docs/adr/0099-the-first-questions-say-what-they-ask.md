# 99. The first questions say what they ask

Date: 2026-12-27

## Status

Accepted. Amends [0084](0084-where-you-are-is-one-sentence-a-sport.md).

## Context

The athlete went through the first questions as a newcomer. « 90 jours » stood large under a race whose day had never been chosen. The other two aims were small buttons under the first, which moved each time one was touched. A figure hid behind a menu of names nobody explained. The page that links providers was called « Ta montre ? ». Linking Apple Santé held its row for the whole import. Last, a zone at 10/10 gave « Semaine non prête », with nothing to do but try again.

## Decision

- **The three aims stand side by side** and keep their place; the one chosen lights, and what it asks comes under it.
- **A day is asked, never assumed.** The time left appears once the day is said, as weeks to prepare.
- **Every figure is in sight**, with what it means and its rule under it. A time reads as a time, and is sent as one to beat (`lowerIsBetter`).
- **« Depuis quand » is set on the rule**, as the two other words of the sentence are.
- **A hike is no longer offered as a sport to build a week on.** An athlete who had chosen it keeps it, and « Toi » still offers it.
- **« Relie tes applis »** names the page. Apple Santé gives its switch back as soon as access is given, and sends behind it; the week still waits for it.
- **An empty week says why** (the server's words, SHARPIT ADR-241) and leads back to the answers. An answer corrected takes back the zone already written, which used to stay beside the new one and stop the week again.

## Consequences

- The server must let a guest delete a zone it has just written, so it is deployed first.
- Drafts kept by an older version ask for the day of the race once more.
