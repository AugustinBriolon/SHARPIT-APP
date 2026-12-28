# 98. A planted hand keeps its heading

Date: 2026-12-27

## Status

Accepted. Amends [0093](0093-hands-shoulders-and-hips-are-shaped-as-an-animator-would.md).

## Context

The athlete looked at the push-up and saw the hands pivot on the floor, « ce qui n'est pas possible », and said many movements had problems of that kind. Measured over the 301 movements, 16 of the 38 hands that bear on something turned by more than 20 degrees during the loop (push-up 112, stationary bike 90, handstand push-up 70), and 32 forearms wound by more than 60 degrees.

The solver asked a planted hand to be flat and in its place. Nothing said where its fingers point, and nothing kept a forearm from winding: it was free to choose again at every frame, and no check looked.

## Decision

- **A hand that bears on something has one heading for the whole loop** (`aim` in `solve.py`): towards the head for one who faces the floor, towards the feet for one who has it behind, up a wall, behind the back upside down.
- **A forearm that holds something stays near its own middle**, with 28 degrees of freedom on each side.
- **The push-up is told from its hands**: they stay where they are and the arms are worked out from them, elbows half way between the ribs and the shoulders.
- **Upright rows end with the elbows above the hands**, and the bike's hands go round its handlebar.
- **The Bulgarian split squat stands on the ball of its back foot**, the knee going down under the hip. The knee went out to the side, so the foot rolled by up to 80 degrees above the bench.
- **`joints.py` measures it**: planted hands and feet that turn or slide, forearms that wind, wrists that bend. The app's tests hold seven planted movements to it, on both bodies.

## Consequences

- Every movement was solved again for the man and the woman, and the pictures of the lists were redrawn. No planted hand turns by more than 6 degrees on either body.
- Twelve movements kept their earlier solution (five on the man, seven on the woman: front squat, reverse fly, concentration curls, band twists among them), because the new one wound a forearm further or touched the body. Solving the whole set again would bring those back: judge them first.
- Left as they are: feet that turn by about 17 degrees in the lateral lunge and the farmer's walk, 32 in the woman's hamstring stretch, and the hands of the Pallof press with a band, up to 5 cm from their handle.
- A new movement with a planted hand needs no correction of its own to keep it still; `joints.py` is part of judging it.
