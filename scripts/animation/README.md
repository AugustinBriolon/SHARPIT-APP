# The exercise animations

`exercise-motions.py` says what a movement means: where the limbs point at a few moments, and what is held.
These scripts find, frame by frame, the pose a real body can hold for it, on the man and on the woman of
`SHARPIT-APP/Steel/Body`, and write what the app plays. See `docs/adr/0090`.

Needs Python 3.11, numpy, scipy and Pillow. From `scripts/animation`, about an hour on eight cores:

```bash
(cd ../.. && python3 scripts/exercise-motions.py)   # intent.json, what each movement means
python3 grip.py hands.png                           # hands.pkl, every way a hand holds
python3 runall.py man.pkl                           # solves, then lists what still fails
WHO=SteelWoman python3 runall.py woman.pkl
EVERY=8 python3 bake.py fit man.pkl woman.pkl       # how the skin of the shoulders and hips gives
EVERY=2 python3 bake.py coef man.pkl woman.pkl
R=../../SHARPIT-APP; python3 export.py man.pkl woman.pkl $R/Resources $R/Steel/Body/SteelBones.bin ../../SHARPIT-APPTests/Fixtures/mannequin-poses.json
python3 grip.py write $R/Steel/Body/SteelHands.bin
```

Then `scripts/exercise-thumbs.sh`, four times, for the pictures of the lists.

| File | What it does |
| --- | --- |
| `body.py`, `solids.py` | Joints, skin weights, and the solids each part is measured by |
| `animator.py` | The skeleton and its joint limits |
| `rig.py` | Reads the intent |
| `solve.py` | The solver, the corrections of single movements (`EDIT`), and the first judge (`report`) |
| `check.py` | The second judge: the skin itself against the floor, the equipment and the rest of the body |
| `flesh.py`, `bake.py` | The elastic skin, and the few shapes that stand for it in the app |
| `skin.py`, `sheets.py`, `close.py` | Pictures: `python3 sheets.py man.pkl out bases`, `python3 close.py man.pkl pull-up .5 upperArmL .3 out.png` |
| `grip.py` | The hands: every finger folded until it touches what is held |
| `look.py`, `survey.py` | What the app draws, near or as sheets of every movement (`TARGET=1`: the skin before its shapes are fitted) |
| `meant.py` | The elbows and knees that stray from what was meant |
| `joints.py` | What hands, wrists and forearms do over a loop: `python3 joints.py man.pkl` lists the planted hands that turn or slide, and the forearms that wind too far |
| `columns.py` | No machine column through a seat or a body |
| `export.py` | Writes the clips, their index, the skeleton, and the poses the app's tests are held to |

One movement: `python3 solve.py back-squat`; into a set already solved: `python3 runall.py man.pkl back-squat`.
