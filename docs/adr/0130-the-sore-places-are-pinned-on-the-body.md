# 130. The sore places are pinned on the body

Date: 2027-01-02

## Status

Accepted. Carries [0122](0122-each-measure-has-its-own-object.md) to the sore places.

## Context

« Zones sensibles » was a figure and a list. A rounded shoulder at « 5/10 » stood beside a real pain as if it hurt, though its own programme says nothing needs fixing while it does not. The readings, some over six months old, were a list of zeros. The athlete chose a mock-up made of their own places (`maquettes/zones-2027-01/`).

## Decision

1. **The object is their body, each place tied to its name by a thread** (`SteelPinnedBody`). The threads follow the body as it turns; one to the far side is dashed.
2. **The body touched says where it hurts**: a place already followed opens, any other starts a new report with that place filled in.
3. **A posture is not a pain.** Postures and mobility are blue, never given a figure, under « rien à réparer », and no longer listed as sore on Santé. A pain at zero is green, one that is felt takes the colour of its strength.
4. **Time is a string** (`SteelZoneString`): it hums on the days it hurt, as wide as it did, and is still between. Six months at most.
5. **A place's page is a close-up, a sentence, the string, what the plan does, and what may help.** The sentence only says what the readings hold: « Jamais au-dessus de 2 sur 10 depuis le 5 juillet » needs three readings and two weeks.
6. **A check-in is touched, not written**: a track from 0 to 10 that colours the place as it slides, then chips for when and for the session.

## Consequences

- How many weeks a programme takes is not in the API: its phases are shown, not their length. The mock-up showed both.
- A name is the title the athlete gave, not a shorter one made up by the app.
- Every action of the page before stays, a healed place only loses its line on the plan; checking in on a posture moved to the « … » menu.
