"""Which bundled motion draws each exercise of the catalog. Run from SHARPIT-APP/:
python3 scripts/exercise_coverage.py prints the coverage (-v lists what nothing draws yet);
scripts/exercise-motions.py imports `catalog`.

Each catalog exercise is read by its English name and its equipment (the dataset's `details`) and gets
one of three answers: a motion (the same movement, maybe with other equipment or grip), excluded (a
movement the mannequin does not draw: cardio machines, balls, rollers, gymnastics holds, Olympic
lifts…), or none yet. Excluded and undrawn exercises keep the strength glyph."""
import json, os, re, sys
from collections import Counter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
INDEX = os.path.join(ROOT, "SHARPIT-APP/Resources/exercises-index.json")
MOTIONS = os.path.join(ROOT, "SHARPIT-APP/Resources/exercise-motions.json")

# Nothing is left out any more (the athlete's call, 2026-11-28): every exercise has a motion, the last
# ones by the muscle the catalog says they work (`FALLBACK`).
EXCLUDED = []

# Equipment and skills added for the rest of the catalog: read before the general rules below.
FIRST = [
    # The audit's leftovers (2026-11-30): drawn with their own equipment, or their own movement.
    (r"\bl sit\b", None, "l-sit"),
    (r"landmine 180|barbell skier", None, "landmine-180"),
    (r"landmine lateral raise", None, "landmine-lateral-raise"),
    (r"barbell seated twist", None, "seated-barbell-twist"),
    (r"barbell standing twist", None, "barbell-twist"),
    (r"rear delt raise", r"barbell", "barbell-row"),
    (r"standing concentration curl", r"barbell|ez", "barbell-curl"),
    (r"concentration curl", r"barbell|ez", "preacher-curl"),
    (r"floor fly", r"barbell", "bench-press"),
    (r"sumo pull through", r"dumbbell", "romanian-deadlift-dumbbell"),
    (r"wrist curl|finger curl|wrist roller|gripper|hand squeeze|wrist circles|pronation|supination|one arm rotate", r"dumbbell", "wrist-curl-dumbbell"),
    (r"wrist curl|finger curl|wrist roller|gripper|hand squeeze|wrist circles|pronation|supination", None, "wrist-curl"),
    (r"medicine ball (?:overhead )?slam|slam with medicine ball|catch and overhead throw", None, "medicine-ball-slam"),
    (r"chest pass|chest push|chest throw|svend press|isometric chest squeeze", None, "medicine-ball-chest-pass"),
    (r"push up.*(?:ball|bosu)|(?:ball|bosu).*push up|medicine ball close grip push up|narrow push up on exercise ball|pike push up", None, "push-up-on-ball"),
    (r"crunch on stability ball|stability ball crunch|overhead crunch on stability ball|side bend crunch bosu", None, "ball-crunch"),
    (r"back extension.*ball|ball back extension|hyperextension on stability ball|hyper extension on stability ball|prone leg raise|ball hug|prone twist|lower body rotation", None, "ball-back-extension"),
    (r"pull in on stability ball|alternating arm ups", None, "ball-pull-in"),
    (r"ball.*hamstring curl|hamstring curl.*ball", None, "ball-leg-curl"),
    (r"pullover.*(?:exercise|stability) ball", None, "ball-pullover"),
    (r"fly.*(?:exercise|stability) ball", None, "ball-dumbbell-fly"),
    (r"(?:press|french press|triceps extension).*(?:exercise|stability) ball|exercise ball supine triceps", None, "ball-dumbbell-press"),
    (r"kickbacks? on exercise ball", None, "triceps-kickback"),
    (r"exercise ball dip", None, "bench-dip"),
    (r"curl.*(?:exercise ball|stability ball|bosu)|(?:exercise ball|stability ball).*curl", None, "ball-seated-curl"),
    (r"twist.*stability ball|russian twists on stability ball", None, "russian-twist"),
    (r"side bend on stability ball", None, "side-bend"),
    (r"squat on bosu|balance board|half knee bends", None, "bodyweight-squat"),
    (r"rollerout|ab wheel|body saw", None, "ab-wheel-rollout"),
    (r"power clean|hang clean|two arm clean|\bclean\b(?! grip)", None, "power-clean"),
    (r"snatch(?! pull)", None, "snatch"),
    (r"thruster|squat jerk", r"dumbbell|kettle", "thruster-dumbbell"),
    (r"thruster|squat jerk", None, "thruster"),
    (r"jerk", r"dumbbell|kettle", "push-jerk-dumbbell"),
    (r"jerk", None, "push-jerk"),
    (r"handstand push up", None, "handstand-push-up"),
    (r"handstand", None, "handstand"),
    (r"dumbbell iron cross|landmine lateral raise", None, "lateral-raise"),
    (r"planche|maltese|stalder", None, "planche"),
    (r"front lever|back lever|skin the cat", None, "front-lever"),
    (r"muscle up", None, "muscle-up"),
    (r"\bflag\b", None, "human-flag"),
    (r"rope climb|london bridge", None, "rope-climb"),
    (r"\brun\b|sprint|high knee|quick feet|treadmill|stepmill|push to run|wheel run", None, "run"),
    (r"skater|ski step", None, "skater"),
    (r"jump rope", None, "jump-rope"),
    (r"stationary bike|cycle cross trainer|elliptical|hands bike", None, "stationary-bike"),
    (r"battling ropes", None, "battling-ropes"),
    (r"ski ergometer|barbell skier", None, "ski-erg"),
    (r"sledge hammer|tire flip", None, "sledgehammer"),
    (r"bear crawl|inchworm|spider crawl", None, "bear-crawl"),
    (r"farmers walk|overhead carry|monster walk", None, "farmers-walk"),
    (r"internal rotation|external rotation|cuban press", None, "external-rotation"),
    (r"pallof", None, "pallof-press"),
    (r"standing lift|woodchop|cable twist|twisting pull|judo flip|landmine 180|spell caster|standing twist|twist row|twisting crunch|around world|figure 8", None, "woodchop"),
    (r"windmill|turkish get up|pirate", None, "windmill"),
    (r"\bneck\b(?!.*(?:press|extension|pulldown|curl|shrug))", None, "neck-stretch"),
    (r"chest (?:and front of shoulder )?stretch|pec stretch|chest stretch|shoulder flexor", None, "chest-stretch"),
    (r"triceps stretch", None, "triceps-stretch"),
    (r"rear deltoid stretch|upper back stretch", None, "cross-body-stretch"),
    (r"lying twist|spine stretch|side lying floor stretch|iron cross stretch|seated lower back stretch|roller back stretch", None, "lying-twist"),
    (r"hug k|knees to chest", None, "knees-to-chest"),
    (r"butterfly|frog stretch", None, "butterfly-stretch"),
    (r"wall sit|march sit", None, "wall-sit"),
    (r"pistol|one leg squat|single leg squat", None, "pistol-squat"),
    (r"boxing|\bhook\b", None, "shadow-boxing"),
    (r"reverse plank|rear decline bridge", None, "reverse-plank"),
    (r"swing 360|kneeling step with swing", None, "kettlebell-swing"),
    (r"box jump|forward jump|backward jump", None, "jump-squat"),
    (r"bradford|behind neck press|behind head military", None, "overhead-press"),
    (r"guillotine", None, "bench-press"),
    (r"incline shoulder raise", r"dumbbell", "incline-bench-press-dumbbell"),
    (r"incline shoulder raise", None, "incline-bench-press"),
    (r"incline breeding", None, "dumbbell-fly"),
    (r"concentration extension", None, "triceps-kickback"),
    (r"hip adduction|hip internal rotation", None, "hip-abduction-machine"),
    (r"one arm lateral bent over", None, "reverse-fly"),
    (r"sumo high pull", None, "upright-row"),
    (r"kneeling twist", None, "russian-twist"),
    (r"throw down", r"assist", "leg-raise"),
    (r"side lying biceps curl", None, "dumbbell-curl"),
    (r"one arm against wall", None, "calf-stretch"),
    (r"posterior step to overhead reach", None, "split-squat"),
    (r"platform slide", None, "lateral-lunge"),
    (r"ankle circles", None, "calf-raise"),
    (r"pelvic tilt|butt ups", None, "glute-bridge"),
    (r"isometric wipers|body up|push and pull", None, "push-up"),
    (r"roller hip|roller side lat|roller reverse crunch", None, "reverse-crunch"),
    (r"rear pulldown behind neck", None, "lat-pulldown"),
    (r"snatch pull", None, "deadlift"),
    (r"press on floor", None, "bench-press-dumbbell"),
    (r"alternating press", None, "overhead-press-dumbbell"),
    (r"external shoulder rotation", None, "external-rotation"),
    (r"single leg bridge", None, "glute-bridge"),
    (r"world greatest stretch", None, "split-squat"),
    (r"pectoralis major stretch", None, "chest-stretch"),
    (r"abdominal fallout", None, "ab-wheel-rollout"),
    (r"back and forth step", None, "run"),
]

# The last resort: what the catalog says the exercise works (its `target`), drawn by a plain motion.
FALLBACK = {
    "abs": "crunch", "pectorals": "push-up", "biceps": "dumbbell-curl", "glutes": "glute-bridge", "delts": "overhead-press-dumbbell",
    "triceps": "skull-crusher", "upper back": "reverse-fly", "lats": "pull-up", "calves": "calf-raise", "quads": "bodyweight-squat",
    "forearms": "wrist-curl-dumbbell", "cardiovascular system": "run", "hamstrings": "romanian-deadlift-dumbbell", "spine": "hyperextension",
    "traps": "shrug", "adductors": "sumo-squat", "serratus anterior": "push-up", "abductors": "side-leg-raise", "levator scapulae": "neck-stretch",
}

# (pattern on the name, equipment pattern or None, motion). The first match wins, so the specific
# comes before the general. Names are the dataset's, lower-case English.
RULES = [
    # ---- mobility (only a stretch draws a stretch: see `classify`) ----------------------------
    (r"cobra|upward facing dog|sphinx", None, "cobra"),
    (r"child|pyramid", None, "child-pose"),
    (r"hamstring and calf", None, "hamstring-stretch"),
    (r"calf|calves|peroneals|tibialis", None, "calf-stretch"),
    (r"hamstring|toe touch|forward fold|seated wide angle|runners stretch|big toe pose|chair leg extended", None, "hamstring-stretch"),
    (r"quad|rectus femoris|hip flexor|all fours squad", None, "quad-stretch"),
    (r"piriformis|glute|gluteus", None, "ninety-ninety"),
    (r"lateral stretch|side stretch|lat stretch", None, "standing-side-stretch"),
    # ---- legs -------------------------------------------------------------------------------
    (r"calf|toe raise", r"barbell|smith", "calf-raise-barbell"),
    (r"calf|toe raise", None, "calf-raise"),
    (r"leg press|sled .*press|lying squat", r"sled|lever|smith", "leg-press"),
    (r"hack squat", r"sled|lever", "leg-press"),
    (r"leg extension", None, "leg-extension"),
    (r"leg curl|femoral", None, "leg-curl"),
    (r"seated hip abduction|seated hip adduction", None, "hip-abduction-machine"),
    (r"side lying hip adduction|side hip abduction|straight leg outer hip|side bridge hip abduction", None, "side-leg-raise"),
    (r"sumo (?:squat|deadlift)|wide squat|sumo pull through", None, "sumo-squat"),
    (r"step up", None, "step-up"),
    (r"lateral lunge|side split squat|cossack", r"barbell|smith|weighted", "lateral-lunge-barbell"),
    (r"lateral lunge|side split squat|cossack", r"dumbbell", "lateral-lunge-dumbbell"),
    (r"lateral lunge|side split squat|cossack", r"kettle", "lateral-lunge-kettlebell"),
    (r"lateral lunge|side split squat|cossack", None, "lateral-lunge"),
    (r"jump squat|squat jump|plyo squat|drop jump squat|speed squat|kneeling jump", None, "jump-squat"),
    (r"\bjack\b|star jump|astride jumps|scissor jumps", r"body", "jumping-jack"),
    (r"burpee", None, "burpee"),
    (r"split squat|lunge|curtsey", r"barbell|smith|weighted", "barbell-lunge"),
    (r"split squat|lunge|curtsey", r"dumbbell|kettle", "dumbbell-lunge"),
    (r"split squat|lunge|curtsey", None, "split-squat"),
    (r"front squat|zercher|clean grip front|overhead squat", r"barbell|smith", "front-squat"),
    (r"goblet|kettlebell front squat|dumbbell squat|supported squat|bench squat", r"dumbbell|kettle", "goblet-squat"),
    (r"squat(?!.*row)", r"barbell|smith|weighted|band", "back-squat"),
    (r"squat(?!.*row|.*calf|.*curl)", r"body", "bodyweight-squat"),
    (r"good morning", None, "good-morning"),
    (r"romanian|stiff leg|straight leg deadlift|single leg deadlift|pull through", r"barbell|band|cable|smith|lever", "romanian-deadlift"),
    (r"romanian|stiff leg|straight leg deadlift|single leg deadlift|pull through", r"dumbbell|kettle", "romanian-deadlift-dumbbell"),
    (r"deadlift|rack pull", None, "deadlift"),
    (r"swing", r"kettle|dumbbell", "kettlebell-swing"),
    (r"hip thrust|lifting on hip|glute bridge two legs on bench|hip raise", r"barbell|resist|smith", "hip-thrust"),
    (r"glute bridge|hip lift|pelvic tilt into bridge|single leg bridge|bridge march|hip raise bent knee", None, "glute-bridge"),
    (r"bent over hip extension|standing hip extension|donkey kick|glute kickback", None, "standing-hip-extension"),
    (r"reverse hyper|back extension|hyperextension|bench hip extension|lower back curl|lever hip extension|glute ham raise", None, "hyperextension"),
    # ---- chest ------------------------------------------------------------------------------
    (r"chest press|seated fly", r"lever|cable|band|resist", "chest-press-machine"),
    (r"side plank", None, "side-plank"),
    (r"reverse fly|rear lateral|rear delt raise|rear fly|deltoid rear|revers fly|\by raise|\bt raise", None, "reverse-fly"),
    (r"(?:cross ?over|cable (?:standing |middle |low |upper )?fly|crossovers)(?!.*row)", r"cable|band", "cable-crossover"),
    (r"fly|flyes", r"dumbbell|barbell|cable", "dumbbell-fly"),
    (r"pullover", None, "dumbbell-pullover"),
    (r"incline .*press", r"barbell|smith|ez", "incline-bench-press"),
    (r"incline .*press", r"dumbbell|kettle|cable", "incline-bench-press-dumbbell"),
    (r"bench press|decline .*press|close grip press|floor press|pin presses|jm bench|wide grip press|reverse grip press|lying .*press|tate press|elbow press|neutral grip bench|hammer press|twisting bench", r"barbell|smith|ez|olympic|band", "bench-press"),
    (r"bench press|decline .*press|close grip press|floor press|lying .*press|tate press|elbow press|neutral grip bench|hammer press|twisting bench|reverse grip press", r"dumbbell|kettle|cable", "bench-press-dumbbell"),
    (r"push ?up|pike to cobra", None, "push-up"),
    # ---- back -------------------------------------------------------------------------------
    (r"shrug", None, "shrug"),
    (r"pulldown|pull down|lat pull", None, "lat-pulldown"),
    (r"upright row", r"barbell|smith|cable|ez", "upright-row"),
    (r"upright row", None, "upright-row-dumbbell"),
    (r"face pull|rear delt row|rear drive|high row", r"cable|band|lever", "face-pull"),
    (r"seated .*row|low row|floor seated|kayak row|cable .*row|rope .*row|squat row|row v bar|upper row|palm rotational row|band .*row", r"cable|band|resist|lever", "seated-cable-row"),
    (r"inverted row|suspended row|bodyweight .*row|towel row|squatting row", r"body", "inverted-row"),
    (r"row", r"barbell|smith|ez|lever|cable", "barbell-row"),
    (r"row", r"dumbbell|kettle", "dumbbell-row"),
    (r"\bchin|(?<!dip )pull ?ups?\b|archer|elevator", None, "pull-up"),
    (r"bench dip|three bench dip|dips floor|reverse dip|between benches|dip on floor|dip knees bent|dip bench leg", None, "bench-dip"),
    (r"ring dip|korean dip", None, "ring-dip"),
    (r"\bdips?\b", None, "dip"),
    # ---- shoulders --------------------------------------------------------------------------
    (r"shoulder press|military press|overhead press|push press|seated press|alternate press|behind neck press|behind head military|arnold|w press|palms? in press|scott press|anti gravity press|side press|bent press|seesaw press|alternate shoulder|twisting overhead", r"lever", "shoulder-press-machine"),
    (r"shoulder press|military press|overhead press|push press|seated press|alternate press|behind neck press|behind head military|arnold|w press|palms? in press|scott press|anti gravity press|side press|bent press|seesaw press|alternate shoulder|twisting overhead", r"barbell|ez|band|resist|smith", "overhead-press"),
    (r"shoulder press|military press|overhead press|push press|seated press|alternate press|behind neck press|behind head military|arnold|w press|palms? in press|scott press|anti gravity press|side press|bent press|seesaw press|alternate shoulder|twisting overhead", r"dumbbell|kettle|cable", "overhead-press-dumbbell"),
    (r"lateral raise|lateral to front|full can|side lying one hand raise|incline raise|incline one arm lateral", r"cable", "cable-lateral-raise"),
    (r"lateral raise|lateral to front|full can|side lying one hand raise|incline raise|incline one arm lateral", None, "lateral-raise"),
    (r"front raise|forward raise|front shoulder raise|alternate raise|dumbbell raise|front lateral raise|round arm", r"barbell|ez", "front-raise-barbell"),
    (r"front raise|forward raise|front shoulder raise|alternate raise|dumbbell raise|front lateral raise|round arm", None, "front-raise"),
    # ---- arms -------------------------------------------------------------------------------
    (r"wrist curl", None, "wrist-curl"),
    (r"preacher|spider curl", None, "preacher-curl"),
    (r"concentration curl", None, "concentration-curl"),
    (r"pushdown|push down", None, "triceps-pushdown"),
    (r"kickback", None, "triceps-kickback"),
    (r"overhead .*extension|overhead triceps|french press|behind neck triceps|seated .*triceps extension|standing .*triceps extension|standing one arm extension|seated bench extension|bodyweight kneeling triceps|bent over .*extension", None, "overhead-triceps-extension"),
    (r"lying .*extension|skull|extension across face|decline .*triceps extension|incline .*triceps extension|incline two arm extension|triceps extension|tricep extension|triceps press", None, "skull-crusher"),
    (r"curl(?!.*press)", r"cable", "cable-curl"),
    (r"curl", r"barbell|ez|olympic|lever|weighted|smith", "barbell-curl"),
    (r"curl", r"dumbbell|band|resist|kettle", "dumbbell-curl"),
    # ---- trunk ------------------------------------------------------------------------------
    (r"side bridge|incline side plank", None, "side-plank"),
    (r"plank|shoulder tap", None, "plank"),
    (r"mountain climber", None, "mountain-climber"),
    (r"bicycle|air bike|cross body crunch|elbow to knee|oblique crunch|heel touch|knee touch crunch|twisting crunch", None, "bicycle-crunch"),
    (r"reverse crunch|tuck crunch|leg pull in|cocoons|bottoms up|groin crunch|frog crunch", None, "reverse-crunch"),
    (r"dead bug", None, "dead-bug"),
    (r"v up|v sit|jackknife|jack knife|l sit|hanging pike|seated leg raise|kick out sit|sitted alternate leg raise", None, "v-up"),
    (r"crunch", r"cable|lever|band", "cable-crunch"),
    (r"hanging|captains chair|vertical leg raise|knee raise|parallel bars|arm slingers", r"body|weight|assist", "hanging-leg-raise"),
    (r"flutter|swimmer kicks", None, "flutter-kicks"),
    (r"leg raise|leg hip raise", None, "leg-raise"),
    (r"sit up|curl up|otis", None, "sit-up"),
    (r"crunch", None, "crunch"),
    (r"russian twist|seated twist|spine twist", None, "russian-twist"),
    (r"side bend|side bent", None, "side-bend"),
]

# A stretch is drawn only by a stretch: « overhead triceps stretch » is not a triceps extension.
STRETCHES = {"cobra", "child-pose", "hamstring-stretch", "quad-stretch", "ninety-ninety", "calf-stretch",
             "standing-side-stretch"}

def load():
    d = json.load(open(INDEX))
    names = {}
    for name, cid in d["names"].items(): names.setdefault(cid, name)
    return {cid: (names.get(cid, ""), d["details"][cid][1]) for cid in d["details"]}

def targets():
    return {cid: v[2] for cid, v in json.load(open(INDEX))["details"].items()}

def classify(name, equipment, target=None):
    """(motion or None, why): « rule », « fallback » (by target muscle) or « none »."""
    stretch = bool(re.search(r"(?<!weighted )stretch|pose|sphinx|upward facing dog|toe touch|calves$|^quads$|prone hamstring", name))
    for pattern, gear, motion in FIRST:
        if re.search(pattern, name) and (gear is None or re.search(gear, equipment)):
            return motion, "rule"
    for pattern, gear, motion in RULES:
        if stretch != (motion in STRETCHES): continue
        if re.search(pattern, name) and (gear is None or re.search(gear, equipment)):
            return motion, "rule"
    if target in FALLBACK: return FALLBACK[target], "fallback"
    return None, "none"

def catalog(available, manual):
    """Catalog id → motion: the hand-written entries first, then the rules, for motions that exist."""
    out = dict(manual); goals = targets()
    for cid, (name, equipment) in load().items():
        if cid in out: continue
        motion, _ = classify(name, equipment, goals.get(cid))
        if motion in available: out[cid] = motion
    return out

if __name__ == "__main__":
    motions = set(json.load(open(MOTIONS))["motions"])
    counts, wanted, left = Counter(), Counter(), []
    goals = targets()
    for cid, (name, equipment) in sorted(load().items()):
        motion, why = classify(name, equipment, goals.get(cid))
        if why in ("rule", "fallback") and motion in motions: counts["drawn" if why == "rule" else "drawn by its muscle"] += 1
        elif why in ("rule", "fallback"): counts["motion to write"] += 1; wanted[motion] += 1
        else: counts[why] += 1
        if why in ("none", "fallback"): left.append(f"{cid} {equipment[:8]:8} {why[:4]} {name}")
    print(dict(counts))
    print("motions to write:", dict(wanted.most_common()))
    if "-v" in sys.argv: print("\n".join(left))
