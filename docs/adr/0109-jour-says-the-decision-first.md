# 0109: Jour says the decision first

- **Status**: Accepted
- **Date**: 2026-12-30

## Context

On a cautious morning with a tempo in the evening, the ring said « Tempo, à 18 h 30 » in large type and « reste facile » in small grey under it. The athlete read both a yes and a no, on the one question of the morning.

The coach's proposal (« Nuit courte, on allège ? ») already says it well, but only when the server makes one.

## Decision

- **The verdict asks for less, a hard session waits, and nothing was proposed**: the ring says « Reste facile, allège ta séance. », or « Repose-toi, laisse ta séance. » when it calls for rest. The cause and the session stand under it.
- The words on glass open the adjustment of the plan with Pro, the session itself otherwise.
- Nothing is said once the athlete has answered, nor once the session's hour has come. What was decided takes the advice's place.
- An easy session and a strength session keep the usual sentence.
- The line under the sentence is in ink, not in grey.

The ring, its size and its hours do not change.

## Consequences

- `SteelTimeTests` holds that no verdict can stand under a hard session it contradicts.
- An athlete whose verdict is often cautious will read « Reste facile » often: the verdict is what to look at then, not this page.
