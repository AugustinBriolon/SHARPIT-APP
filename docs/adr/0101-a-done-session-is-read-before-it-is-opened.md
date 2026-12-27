# 101. A done session is read before it is opened, and felt on one line

Date: 2026-12-27

## Status

Accepted. Amends `docs/adr/0094` (the order of a done session) and `docs/adr/0097` (its muscles).

## Context

A session never opened before was only asked for once its page was on screen. The page then showed grey shapes on a loop, and that loop also caught the page's own settling: the whole head slid up and down (the athlete's remark, 2026-12-27). Its map was drawn again at each launch.

On the page itself, two rows of five faces took a quarter of the screen for two answers. « Comparée » stood between the coach and the graphs, and the athlete did not see what it was for, while the score they do read sat in its corner. The names of the exercises under a muscle said what the list beside it already said.

## Decision

- **Sessions are read ahead**: those of the week shown and around today, and those whose row comes on screen in the history, the records and a race. One at a time, the latest wanted first, and 24 at most in waiting, so a fast scroll does not read years. What the iPhone already holds costs no request.
- **Each session has its own shelf** in `SteelRecordings`: one more read ahead redraws only what shows it.
- **Maps are kept on the disk**, beside the sessions, and leave with them at sign-out. The course is drawn at once, its streets come under it.
- **A wait shows the system's wheel, still, after a third of a second.** No shapes, no loop.
- **The feeling is one line**, two seats: the face chosen, or a plus. Held or touched, a seat opens its faces in an arc; the finger slides along them, the one under it grows and says its word, and letting go answers. A finger gone away answers nothing.
- **The score moves to the head**, with what it is made of in one sentence. The comparison leaves the page. What was asked of each exercise stays beside it, and the graph keeps what was planned behind its line.
- **Muscles are read, not touched**, and an exercise's own page shows them on the same signs.
- The line of a graph is drawn once: a finger moving over it redraws only its bead.

## Consequences

- A first launch after signing in asks for up to 24 sessions, two requests each. The limit is 1,500 in five minutes.
- The comparison to the last session alike is gone for a sport with a plan; without one, it stays behind the graph.
