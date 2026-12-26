"""Reviews every exercise motion as a human body, on every frame the app shows (60 a second), not only at its keys.

    python3 scripts/exercise_biomechanics.py [motions.json] [name…]

exercise-motions.py runs the same review and fails on any finding. What is checked, motion by motion:

- joints: each limb read as a clinical angle in the frame of the segment that carries it. Knees and
  elbows are hinges, so the plane they bend in gives the axial rotation of the hip and the shoulder:
  a knee bent backwards reads as a femur turned past its range. Limits depend on the position of the
  neighbours (a straight knee stops the hip sooner, a raised arm goes less far behind the trunk).
- contact: something carries the body, nothing sinks in the floor, what is planted does not slide.
- balance: standing or on the floor, the zero-moment point (the centre of mass, load included,
  corrected for its acceleration) stays over what touches the floor.
- time: no jolt, the repetition loops with its speed, and a body in the air falls at g.
- grip: a medicine ball is held between the two hands.

It is a review of positions and of the forces they imply, not a simulation of muscles: joint torques are
not computed. The trunk is one rigid block in the app, so a hip angle here carries the lumbar spine's
share, which is why its limits are wider than a goniometer's table for the hip alone."""
import json, math, os, sys

sys.dont_write_bytecode = True
from concurrent.futures import ProcessPoolExecutor
from multiprocessing import get_context

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exercise_body import HOLDS, PULLS, add, centre_of_mass, cross, dot, joints, lerp, norm, pose, sub

G = 9.81
LIMB_R, HEAD_R, TRUNK_R = .07, .15, .11

def deg(c): return math.degrees(math.acos(max(-1, min(1, c))))
def arcsine(c): return math.degrees(math.asin(max(-1, min(1, c))))
def ramp(x, x0, x1, y0, y1): return y0 + (y1 - y0) * min(max((x - x0) / (x1 - x0), 0), 1)

def swing(v, a, b):
    """`v` carried by the shortest rotation taking unit `a` to unit `b`."""
    k = cross(a, b); c = dot(a, b)
    if c < -.9999: return [-x for x in v]
    kv = dot(k, v) / (1 + c); kxv = cross(k, v)
    return [v[i] * c + kxv[i] + k[i] * kv for i in range(3)]

def about(axis, a, b):
    """The signed angle from `a` to `b` around `axis`, in degrees."""
    return math.degrees(math.atan2(dot(cross(a, b), axis), dot(a, b)))

# ---- joints --------------------------------------------------------------------------------------
BENT = 15  # below this, a hinge's plane says nothing of the rotation above it

def angles(motion, phase, facing):
    """Every joint of one frame, in degrees. `facing` is 1 when the scene's +lateral is the athlete's
    left, -1 when the figure, the same front and back, is read the other way round (a plank)."""
    j = joints(motion, phase); d = pose(motion, phase)[1]
    up = norm(sub(j["chest"], j["pelvis"])); out = {}
    def frame(left):
        left = [facing * x for x in left]
        left = norm(sub(left, [up[i] * dot(left, up) for i in range(3)]))
        return left, cross(up, left)
    lat = norm(motion.get("lateral", [0, 0, 1]))
    left, front = frame(lat)
    out["trunk lean aside"] = arcsine(abs(dot(up, lat)))
    out["trunk twist"] = abs(math.degrees(d.get("twist", [0])[0]))
    neck = norm(sub(j["head"], j["chest"]))
    out["neck flexion"] = math.degrees(math.atan2(dot(neck, front), dot(neck, up)))
    out["neck aside"] = arcsine(abs(dot(neck, left)))
    out["pelvis down"] = j["pelvis"][1] < .15
    sh_left, sh_front = frame(norm(sub(j["shoulderL"], j["shoulderR"]))); trunk_down = [-x for x in up]
    down = [-x for x in up]
    for s in "LR":
        side = (1 if s == "L" else -1) * facing  # +1 on the athlete's left
        thigh, shin = norm(sub(j["knee" + s], j["hip" + s])), norm(sub(j["ankle" + s], j["knee" + s]))
        foot = norm(sub(j["toe" + s], j["ankle" + s]))
        outward = [side * x for x in left]
        flex = math.degrees(math.atan2(dot(thigh, front), dot(thigh, down)))
        out["hip flexion " + s] = flex if flex > -100 else flex + 360
        out["hip abduction " + s] = arcsine(dot(thigh, outward))
        knee = deg(dot(thigh, shin)); out["knee flexion " + s] = knee
        if knee > BENT:
            # Flexion, then abduction, then rotation (Grood and Suntay): what is left of the pelvis' left
            # axis, square to the thigh, is where the knee's hinge lies when the femur is not turned.
            hinge = norm(cross(shin, thigh)); neutral = norm(sub(left, [thigh[i] * dot(left, thigh) for i in range(3)]))
            out["hip rotation " + s] = side * about(thigh, neutral, hinge)
        out["shin down " + s] = j["knee" + s][1] < .2 and j["ankle" + s][1] < .2
        out["ankle dorsiflexion " + s] = 90 - deg(-dot(shin, foot))
        arm, fore = norm(sub(j["elbow" + s], j["shoulder" + s])), norm(sub(j["wrist" + s], j["elbow" + s]))
        outward = [side * x for x in sh_left]
        raised = deg(dot(arm, trunk_down)); out["shoulder elevation " + s] = raised
        out["shoulder behind " + s] = arcsine(-dot(arm, sh_front))
        out["shoulder across " + s] = arcsine(-dot(arm, outward))
        elbow = deg(dot(arm, fore)); out["elbow flexion " + s] = elbow
        if elbow > BENT:
            if raised < 120:
                hinge = norm(cross(arm, fore))
                out["shoulder rotation " + s] = -side * about(arm, swing(sh_left, trunk_down, arm), hinge)
            else:
                # Overhead, the elbow folds behind the head or over it, never forward and out.
                fold = norm(sub(fore, [arm[i] * dot(fore, arm) for i in range(3)]))
                ref = add([-x for x in sh_front], outward, -1)
                ref = norm(sub(ref, [arm[i] * dot(ref, arm) for i in range(3)]))
                out["elbow fold overhead " + s] = deg(dot(fold, ref))
        if math.dist(j["hand" + s], j["wrist" + s]) > .01:
            out["wrist bend " + s] = deg(dot(fore, norm(sub(j["hand" + s], j["wrist" + s]))))
    return out

def limits(a):
    """The range of each joint in this very position: {angle: (lowest, highest)}."""
    out = {"trunk lean aside": (0, 40), "trunk twist": (0, 50), "neck flexion": (-65, 60), "neck aside": (0, 45)}
    for s in "LR":
        knee, flex, abd = a["knee flexion " + s], a["hip flexion " + s], a["hip abduction " + s]
        # Hamstrings stop a straight-legged hip; the rectus femoris stops a bent-kneed one going back.
        # The rig has one trunk segment: the hip's range carries the lumbar spine's share of the movement.
        # Face down with the pelvis on the floor, the arms press the spine further back than muscles hold it.
        out["hip flexion " + s] = (-ramp(knee, 60, 130, 35, 22) - (20 if a["pelvis down"] else 0), ramp(knee, 0, 60, 117, 140) + ramp(knee, 100, 130, 0, 10))
        out["hip abduction " + s] = (-ramp(flex, 0, 70, 30, 42), ramp(flex, 0, 70, 48, 65))
        out["knee flexion " + s] = (0, 155)
        out["hip rotation " + s] = (-50, ramp(flex, 20, 80, 50, 75) + ramp(abd, 20, 50, 0, 10))
        # Kneeling or lying face down, the weight of the leg presses the foot flat behind it.
        out["ankle dorsiflexion " + s] = (-90 if a["shin down " + s] else -65, 42)
        raised = a["shoulder elevation " + s]
        out["shoulder elevation " + s] = (0, 181)
        out["shoulder behind " + s] = (-91, ramp(raised, 70, 110, 65, 38))
        out["shoulder across " + s] = (-91, ramp(raised, 30, 80, 30, 50))
        out["elbow flexion " + s] = (0, 155)
        out["shoulder rotation " + s] = (-105, 105)
        out["elbow fold overhead " + s] = (0, 115)
        out["wrist bend " + s] = (0, 80)
    return out

def joint_findings(motion, phases):
    """The worst excess of each joint, for the way round that explains the whole repetition best."""
    best = None
    for facing in (1, -1):
        worst = {}
        for t in phases:
            a = angles(motion, t, facing); lim = limits(a)
            for k, v in a.items():
                if k not in lim: continue
                low, high = lim[k]; over = max(low - v, v - high)
                if over > 1 and over > worst.get(k, (0,))[0]: worst[k] = (over, v, low, high, t)
        total = sum(w[0] for w in worst.values())
        if best is None or total < best[0]: best = (total, worst, facing)
    return best[1], best[2]

# ---- contact -------------------------------------------------------------------------------------
TOUCH = .035
def trunk_bottoms(j):
    """The lowest point of the pelvis and of the chest, rounded and wider than they are deep, and half the
    width each lies on: (part, height, half width)."""
    up = norm(sub(j["chest"], j["pelvis"])); out = []
    for part, wide, line in (("pelvis", .19, sub(j["hipL"], j["hipR"])), ("chest", .21, sub(j["shoulderL"], j["shoulderR"]))):
        left = norm(line); front = cross(up, left)
        out.append((part, j[part][1] - math.hypot(TRUNK_R * front[1], wide * left[1], (.12 if part == "pelvis" else .05) * up[1]), .06 if abs(left[1]) > .7 else .15))
    return out

def floor_points(j):
    """Where the body touches the floor in this frame, as (part, x, z)."""
    out = []
    for s in "LR":
        ankle, toe = j["ankle" + s], j["toe" + s]
        along = sub(toe, ankle); along = norm([along[0], 0, along[2]]) if abs(along[0]) + abs(along[2]) > .02 else [0, 0, 0]
        if ankle[1] - LIMB_R < TOUCH:
            out += [("ankle" + s, *(add(ankle, along, k)[i] for i in (0, 2))) for k in (-.06, .2 if toe[1] < .1 else .0)]
        elif toe[1] < .06: out += [("toe" + s, *(add(toe, along, k)[i] for i in (0, 2))) for k in (-.05, .02)]
        for part in ("knee", "elbow", "hand"):
            if j[part + s][1] - LIMB_R < TOUCH: out.append((part + s, j[part + s][0], j[part + s][2]))
    for part, y, reach in trunk_bottoms(j):
        if y < TOUCH:
            # The pelvis rests on its whole length, and curled up the small of the back with it.
            along = sub(j["chest"], j["pelvis"]); along = [along[0], 0, along[2]]
            for k in ((-.24, .4) if part == "pelvis" else (0,)):
                c = add(j[part], along, k); out += [(part, c[0], c[2] + z) for z in (-reach, reach)]
    if j["head"][1] - HEAD_R < TOUCH: out.append(("head", j["head"][0], j["head"][2]))
    return out

def outside(p, points):
    """How far a point lies outside the hull of `points`, in metres (0 inside)."""
    pts = sorted(set((round(a, 4), round(b, 4)) for a, b in points))
    def half(seq):
        h = []
        for q in seq:
            while len(h) > 1 and (h[-1][0] - h[-2][0]) * (q[1] - h[-2][1]) - (h[-1][1] - h[-2][1]) * (q[0] - h[-2][0]) <= 0: h.pop()
            h.append(q)
        return h[:-1]
    hull = half(pts) + half(pts[::-1]) if len(pts) > 2 else pts
    best, inside = 9, len(hull) > 2
    for i, a in enumerate(hull):
        b = hull[(i + 1) % len(hull)]; ab = (b[0] - a[0], b[1] - a[1]); ap = (p[0] - a[0], p[1] - a[1])
        if ab[0] * ap[1] - ab[1] * ap[0] < 0: inside = False
        n = ab[0] ** 2 + ab[1] ** 2; k = min(max((ap[0] * ab[0] + ap[1] * ab[1]) / n, 0), 1) if n else 0
        best = min(best, math.hypot(ap[0] - ab[0] * k, ap[1] - ab[1] * k))
    return 0 if inside else best

SWAY = .3  # how long the body may be out of balance on its way from one support to the next, in seconds
FOOT_HALF = .05  # half a foot's width: the hull is drawn on its middle line

def measure(name, motion):
    """Everything the review knows about one motion: {finding: detail}, and the figures behind it."""
    found, n = {}, max(24, int(round(motion["duration"] * 60)))
    dt = motion["duration"] / n; phases = [i / n for i in range(n)]
    frames = [joints(motion, t) for t in phases]
    def say(kind, value, text):
        if value > found.get(kind, (0, ""))[0]: found[kind] = (value, text)
    worst, _ = joint_findings(motion, phases)
    for k, (over, v, low, high, t) in worst.items():
        say(k, over, f"{k} {v:.0f}° at {t:.2f} (range {low:.0f}…{high:.0f}°)")
    kinds = {p["kind"] for p in motion["props"]}
    carried = bool(kinds & HOLDS)
    com = [centre_of_mass(motion, j) for j in frames]
    def accel(track, i): return [(track[(i + 1) % n][k] - 2 * track[i][k] + track[i - 1][k]) / dt ** 2 for k in range(3)]
    # The centre's acceleration is read over 0.1 s: a frame's difference is mostly rounding.
    span = max(1, round(.05 / dt))
    def com_accel(i): return [(com[(i + span) % n][k] - 2 * com[i][k] + com[i - span][k]) / (span * dt) ** 2 for k in range(3)]
    touches = [floor_points(j) for j in frames]; lost = adrift = 0
    hangs = "pullUpBar" in kinds and not any(touches); bar = lerp(frames[0]["handL"], frames[0]["handR"], .5)
    for i, (t, j) in enumerate(zip(phases, frames)):
        a = com_accel(i); near = [touches[(i + k) % n] for k in range(-span, span + 1)]
        for part, r in (("head", HEAD_R), *((p + s, LIMB_R) for s in "LR" for p in ("knee", "ankle", "elbow", "wrist"))):
            say("under the floor", r - .035 - j[part][1], f"the {part} sinks {r - j[part][1]:.3f} m into the floor at {t:.2f}")
        for part, y, _ in trunk_bottoms(j): say("under the floor", -.05 - y, f"the {part} sinks {-y:.3f} m into the floor at {t:.2f}")
        if hangs:
            # Hanging still, the body comes to rest with its mass under the hands.
            off = abs(com[i][0] - a[0] / (a[1] + G) * (com[i][1] - bar[1]) - bar[0]) if a[1] > -G / 2 else 0
            adrift = adrift + 1 if off > .08 else 0
            if adrift * dt > SWAY: say("balance", off, f"hangs {off * 100:.0f} cm off the bar at {t:.2f}")
        if carried: continue
        if not any(near):
            say("flight", max(abs(a[1] + G) - 2.5, 0), f"in the air at {t:.2f}, the body accelerates at {a[1]:.1f} m/s² instead of -9.8")
        elif all(near):
            if a[1] < -G - 2.5: say("falls", -a[1] - G, f"on the floor at {t:.2f}, the body drops faster than it can fall ({a[1]:.1f} m/s²)")
            if kinds & PULLS: continue
            zmp = [com[i][k] - a[k] * com[i][1] / (a[1] + G) for k in (0, 2)] if a[1] > -G / 2 else [com[i][0], com[i][2]]
            off = outside(zmp, [p[1:] for p in touches[i]]) - FOOT_HALF
            # A step or a landing passes through a moment out of balance; a held one is a fall.
            lost = lost + 1 if off > .015 else 0
            if lost * dt > SWAY: say("balance", off, f"out of balance by {off * 100:.0f} cm at {t:.2f} (x {zmp[0]:.2f}, z {zmp[1]:.2f})")
    # A medicine ball is held between the hands, unless they share one handle (a sledgehammer's head).
    for ball in (p for p in motion["props"] if p["kind"] == "medicineBall"):
        for t, j in zip(phases, frames):
            if math.dist(j["handL"], j["handR"]) < .15: continue
            c = add(lerp(j["handL"], j["handR"], .5), ball.get("at", [0, 0, 0]))
            gap = max(math.dist(j["hand" + s], c) for s in "LR") - .12 - LIMB_R
            say("grip", gap - .03, f"a hand is {gap * 100:.0f} cm off the ball at {t:.2f}")
    # What is planted stays put: on the floor, or on what does not move.
    still = [("ankle" + s, lambda j, s=s: j["ankle" + s][1] < .085) for s in "LR"]
    fixed = bool(kinds & {"pullUpBar", "dipBars"})
    for s in "LR":
        still.append(("hand" + s, (lambda j: True) if fixed else (lambda j, s=s: j["hand" + s][1] < .11)))
        still.append(("knee" + s, lambda j, s=s: j["knee" + s][1] < .078))
    for part, on in still:
        since = None
        for i in range(n + n // 2):
            q = frames[i % n]
            if not on(q): since = None; continue
            since = since or q[part]
            off = math.hypot(q[part][0] - since[0], q[part][2] - since[2])
            say("slides", off - .015, f"the {part} slides {off * 100:.0f} cm while planted, by {(i % n) / n:.2f}")
    # Jolts: a joint's acceleration, against what the same travel eased smoothly would ask.
    for part in ("pelvis", "chest", "head", *(p + s for s in "LR" for p in ("elbow", "hand", "knee", "ankle"))):
        track = [f[part] for f in frames]
        kick = [math.hypot(*accel(track, i)) * dt for i in range(n)]  # the speed gained in one frame
        k = max(range(n), key=lambda i: kick[i])
        say("jolt", kick[k] - .6, f"the {part} jolts at {phases[k]:.2f}: {kick[k]:.2f} m/s in one frame")
    return found

def review(motions):
    """The motions with findings, by name; one process a core, since each motion stands alone."""
    names = sorted(motions)
    # Forked, not spawned (macOS's default): exercise-motions.py is a script a spawned worker would run again.
    with ProcessPoolExecutor(mp_context=get_context("fork")) as pool:
        return {n: f for n, f in zip(names, pool.map(measure, names, [motions[n] for n in names], chunksize=8)) if f}

if __name__ == "__main__":
    args = sys.argv[1:]
    path = args.pop(0) if args and args[0].endswith(".json") else os.path.join(os.path.dirname(os.path.abspath(__file__)), "../SHARPIT-APP/Resources/exercise-motions.json")
    motions = json.load(open(path))["motions"]
    if args: motions = {k: motions[k] for k in args}
    result = review(motions)
    for name, f in result.items():
        for _, text in f.values(): print(f"{name}: {text}")
    print(f"{len(motions)} motions, {len(result)} with findings, {sum(map(len, result.values()))} findings")
    sys.exit(bool(result))
