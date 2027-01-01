# 127. The journal is a notebook

Date: 2027-01-01

## Status

Accepted. Carries [0122](0122-each-measure-has-its-own-object.md) to the journal.

## Context

The journal asked some twenty-three questions, a switch a line. Over ninety days the athlete answered « no » a dozen times a day by hand, and wrote less and less from mid-December. They chose a mock-up made of their own 28 December (`maquettes/carnet-2027-01/`) and asked that a sticker peel off under the finger, go when let go beside the notebook, and that a sticker taken leave only its hollow, with no tick.

## Decision

1. **The day is a page of a notebook, and a « yes » is a sticker on it** (`SteelNotebook`). They shrink as the page fills: `SteelStickerLayout`, tested up to forty, keeps each one whole and apart.
2. **Held a moment, a sticker peels off** (`SteelStickerView`: a fold across the picture, its back white, lit at the bend). Let go on the page it stays there; let go beside it the answer goes back to « not answered », never to « no ». The hold leaves the page's scroll and the turn of the day to a finger that moves at once.
3. **Where it was put is kept on this iPhone alone** (`SteelStickerPlaces`, sixty days, erased with the account). The others leave it its spot.
4. **On their sheets a sticker has three states**: there to take, gone and leaving its hollow, struck out for « no ». A touch goes from one to the next; held, it names them.
5. **« Le reste, c’est non » answers all that was left**, and can be taken back. It shows once one answer was given: a day nobody opened must not fill with « no ».
6. **What is taken on the same days is stuck in one touch**, read in the days this iPhone keeps (five at least, 85 % alike). Nothing is offered before that.
7. **Amounts are rounds of glass**, and a drink fills its own. What the watch counted is stamped, not stuck; what it said nothing of is not shown.
8. **Nothing moves while a value is set** (the athlete's recording, the same evening). « Ta page est vide » is written on the paper: under it, the page went up at the first drop of water, the panel changed size and its rule went back to zero. A panel now keeps the room it opened with (`SteelPopover`), and the three amounts share one short panel, its figure large and kept live.
9. **An action stands in one place.** The effects and the choice of stickers are in the page's « … » only.

## Consequences

- The sentence of the day is gone, and with it « aucun café »: the server holds zero when nothing was said, so it was a claim the athlete had not made.
- No Metal: the fold is two draws in a `Canvas`, so the build needs no extra toolchain.
