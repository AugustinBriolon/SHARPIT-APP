"""Run from SHARPIT-APP/: python3 scripts/exercise-motions.py. Writes scripts/animation/intent.json, what each movement means — the poses the app plays are worked out from it by scripts/animation — and checks every pose with the app's own
forward kinematics (Mannequin.bones): nothing under the floor, planted feet and hands kept still. Then exercise_biomechanics.py reviews every
frame as a human body; any finding fails the run."""
import json, math, os, re, sys

sys.dont_write_bytecode = True

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exercise_body import (HH, HOLDS, L, PULLS, SH, add, arc, centre_of_mass, dot, handle_axis, joints, lerp, norm, on_trunk, pose, posed, sub, trunk_axes, turn)
from exercise_biomechanics import G, arcsine, cross, joint_findings, review, swing

def two_bone(root, target, l1, l2, hint):
    """Directions of the two segments from root to target, bending toward hint."""
    d = sub(target, root); dist = min(math.sqrt(dot(d, d)), l1 + l2 - 1e-3); u = norm(d)
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist); h = math.sqrt(max(l1 * l1 - a * a, 0))
    perp = sub(hint, [u[i] * dot(hint, u) for i in range(3)]); perp = norm(perp)
    mid = [root[i] + u[i] * a + perp[i] * h for i in range(3)]
    end = [root[i] + u[i] * dist for i in range(3)]
    return norm(sub(mid, root)), norm(sub(end, mid))

REACH = []
FPS = 60  # as MannequinLoop: every pose the app shows is solved, none is guessed between two others

def frames_of(motion): return max(24, int(round(motion["duration"] * FPS)))

ANKLE = .065  # an ankle over a foot flat on the floor: the leg's round end touches it
MID_FOOT = .05  # where the weight sits, ahead of the ankle

def planted(base, feet=True, hands=False, knee=(1, 0, .15), elbow=(0, 0, 1), hand_target=None, foot_target=None, balance=True,
            pin=None, free_foot=None, arms="LR", at=None):
    """Resamples a motion, solving legs (and/or arms) so the ankles (hands) stay where t=0 put them.
    `hand_target(joints, side_sign, t)` gives the hands something to hold instead: a fixed bar the body
    moves under, or a bar the body carries.

    Standing, two more things hold. The knees bend by the angle the poses ask, which sets the height of
    the hips — a height eased on its own makes a straight knee snap. And the hips go back or forward
    until the centre of mass, the load included, is over the middle of the feet (`balance`).

    `pin` names the joint the body turns about (a knee on the floor, the shoulders on a mat): the hips
    move so that it stays. `free_foot(joints, side_sign, t)` carries a foot that is not planted, `arms`
    says which arms are solved, and `at` places an ankle elsewhere than the first pose does."""
    start = joints(base, 0); n = frames_of(base); kinds = {p_["kind"] for p_ in base["props"]}
    sides = [("L", 1), ("R", -1)]
    planted_sides = [s_ for s_, _ in sides if feet is True or feet == s_]
    standing = bool(planted_sides) and not foot_target and start["pelvis"][1] > .55 and start["chest"][1] > start["pelvis"][1]
    ankles = {s_: list(start["ankle" + s_]) for s_ in "LR"}; ankles.update(at or {})
    written = {s_: list(a) for s_, a in ankles.items()}
    lat = norm(base.get("lateral", [0, 0, 1]))
    for s_ in planted_sides:
        if ankles[s_][1] < .11 and not foot_target: ankles[s_][1] = ANKLE if ankles[s_][1] < .08 else ankles[s_][1]
    split = len(planted_sides) == 2 and abs(ankles["L"][0] - ankles["R"][0]) > .25
    balance = balance and standing and not split and not kinds & (HOLDS | PULLS)
    if standing:
        # How far each planted knee is bent at each key, from where the key puts the hips and the ankle as
        # written: an ankle raised onto the floor lifts the hips with it, it does not bend the knee.
        def bent(k, side, s):
            reach_ = min(math.dist(add(k["p"], lat, s * HH), written[side]), .8397)
            return [2 * math.acos(reach_ / (2 * L["thigh"])), 0, 0]
        base = dict(base, keys=[dict(k, d={**k["d"], **{"knee" + a_: bent(k, a_, s) for a_, s in sides if a_ in planted_sides}}) for k in base["keys"]])

    def solve(t, shift):
        p, d = pose(base, t); p = add(p, shift); d = {k: list(v) for k, v in d.items()}
        if pin: p = add(p, sub(start[pin], posed(base, p, d)[pin]))
        if standing:
            heights = []
            for side, s in sides:
                if side not in planted_sides: continue
                long = 2 * L["thigh"] * math.cos(d.pop("knee" + side)[0] / 2)
                hip = add(p, lat, s * HH); a = ankles[side]
                heights.append(a[1] + math.sqrt(max(long ** 2 - (hip[0] - a[0]) ** 2 - (hip[2] - a[2]) ** 2, .01)))
            p[1] = min(heights)
        for side, s in sides:
            suffix = "" if side == "L" else "R"
            if side in planted_sides or foot_target or free_foot:  # « L »: only the left foot stays put (a step-up)
                hip = add(p, lat, s * HH)
                goes = foot_target or (free_foot if side not in planted_sides else None)
                ankle = goes(posed(base, p, d), s, t) if goes else ankles[side]
                way = knee(posed(base, p, d), s, t) if callable(knee) else [knee[0], knee[1], knee[2] * s]
                d["thigh" + suffix], d["shin" + suffix] = two_bone(hip, ankle, L["thigh"], L["shin"], way)
            # Asymmetric pieces now written for the right too: keep its foot as the base wrote it.
            if feet is True and "foot" + suffix not in d and suffix: d["footR"] = d.get("foot", [1, 0, 0])
        j = posed(base, p, d)
        if hands or hand_target:
            for side, s in sides:
                if side not in arms: continue
                suffix = "" if side == "L" else "R"
                shoulder = j["shoulder" + side]
                goal = hand_target(j, s, t) if hand_target else start["hand" + side]
                if math.dist(shoulder, goal) > L["upperArm"] + L["forearm"] + .01:
                    REACH.append(f"{base['keys'][0]['p']} {[p_['kind'] for p_ in base['props']]} {base['duration']}s: hand cannot reach its grip at t={t:.1f} ({math.dist(shoulder, goal):.2f} m)")
                bend = elbow(j, s, t) if callable(elbow) else [elbow[0], elbow[1], elbow[2] * s]
                d["upperArm" + suffix], d["forearm" + suffix] = two_bone(shoulder, goal, L["upperArm"], L["forearm"], bend)
        return p, d

    keys, shift = [], [0, 0, 0]
    for i in range(n + 1):
        t = i / n
        for _ in range(8 if balance else 0):
            p, d = solve(t, shift); mass = centre_of_mass(base, posed(base, p, d))
            on = [ankles[s_] for s_ in planted_sides]
            off = sum(a[0] for a in on) / len(on) + MID_FOOT - mass[0]
            aside = on[0][2] - mass[2] if len(on) == 1 else 0
            shift = add(shift, [off, 0, aside], .9)
            if abs(off) + abs(aside) < .001: break
        p, d = solve(t, shift)
        keys.append({"t": t, "p": p, "d": d})
    out = dict(base); out["keys"] = keys; out["linear"] = True
    return out

# ---- movements written frame by frame: steps, hops, jumps ------------------------------------------
def monotone(knots, x, rise=0):
    """The curve through `knots` [(x, point)] with no overshoot, at rest at both ends and at every turn —
    or, for a foot that springs off the floor and comes back to it, rising and falling at `rise` there."""
    if x <= knots[0][0]: return list(knots[0][1])
    if x >= knots[-1][0]: return list(knots[-1][1])
    i = next(k for k in range(1, len(knots)) if knots[k][0] >= x)
    def speed(k, c):
        if k in (0, len(knots) - 1): return (rise if k == 0 else -rise) if c == 1 else 0
        (x0, a), (x1, b), (x2, e) = knots[k - 1:k + 2]
        h0, h1 = x1 - x0, x2 - x1; s0, s1 = (b[c] - a[c]) / h0, (e[c] - b[c]) / h1
        return 0 if s0 * s1 <= 0 else 3 * (h0 + h1) / ((2 * h1 + h0) / s0 + (h1 + 2 * h0) / s1)
    (x0, a), (x1, b) = knots[i - 1], knots[i]
    return [hermite(x0, a[c], speed(i - 1, c), x1, b[c], speed(i, c), x) for c in range(len(a))]

def hermite(x0, a, u, x1, b, v, x):
    """From `a` leaving at speed `u` to `b` reached at speed `v`."""
    h = x1 - x0; r = (x - x0) / h
    return a + (b - a) * r * r * (3 - 2 * r) + h * (u * r * (1 - r) ** 2 - v * r * r * (1 - r))

def bounding(duration, flights, rests=()):
    """The height of the hips, in seconds, looped: in `flights` [(leaves, height, lands, height)] nothing
    but gravity acts; on the floor the legs take the landing and give the next leap its speed."""
    knots = [(t, y, 0, False) for t, y in rests]
    for t0, y0, t1, y1 in flights:
        up = (y1 - y0) / (t1 - t0) + G * (t1 - t0) / 2
        knots += [(t0, y0, up, True), (t1, y1, up - G * (t1 - t0), False)]
    knots.sort(); knots = [(knots[-1][0] - duration, *knots[-1][1:])] + knots + [(knots[0][0] + duration, *knots[0][1:])]
    def at_(t):
        (t0, y0, v0, air), (t1, y1, v1, _) = next((a, b) for a, b in zip(knots, knots[1:]) if a[0] <= t <= b[0])
        return y0 + v0 * (t - t0) - G * (t - t0) ** 2 / 2 if air else hermite(t0, y0, v0, t1, y1, v1, t)
    return at_

def looped(knots, period, rise=0):
    """`monotone` over a loop: written from the moment the foot leaves the floor to the next one."""
    return lambda t: monotone(knots, knots[0][0] + (t - knots[0][0]) % period, rise)

def unlocked(hip, ankle, straight, from_=.72):
    """An ankle on its way to or from a leg stretched to `straight` metres. Moved evenly, it would throw
    the knee out in a frame or two; the knee's angle is what opens evenly over the last of the way."""
    d = math.dist(hip, ankle); whole = 2 * L["thigh"]
    if not from_ < d < straight: return ankle
    a, b = 2 * math.acos(from_ / whole), 2 * math.acos(straight / whole)
    bend = hermite(from_, a, -1 / math.sqrt(L["thigh"] ** 2 - from_ ** 2 / 4), straight, b, (b - a) / (straight - from_), d)
    return lerp(hip, ankle, whole * math.cos(bend / 2) / d)

def by_frame(duration, props, body, feet, over=None, flights=(), knee=(1, 0, .1), still=.5, toes=1):
    """A motion solved at every frame. `body(s)` gives the hips and the directions at `s` seconds,
    `feet(s, hips)` where the ankles are ({side: point}); `over(s)` the point (x, z) the centre of mass
    stays above and how much it is held to it (0 to 1). In `flights` [(from, to)] it falls at g. A foot
    whose heel is up keeps its toes on the floor, pointing forward (`toes` 1) or back (-1)."""
    out = m(duration, [], props, [], still=still); n = frames_of(out); solved = []
    for i in range(n + 1):
        s = (i % n) / n * duration; asked, d = body(s); shift = [0, 0, 0]
        x, z, hold = over(s) if over else (None, None, 0)
        for turn_ in range(9 if hold else 1):
            # The last turn applies the share of the shift that is held.
            p = add(asked, shift, hold if turn_ == 8 else 1); dd = dict(d)
            for side, sx, sg in (("L", "", 1), ("R", "R", -1)):
                ankle = feet(s, p)[side]; down = -min(max((ankle[1] - .02) / L["foot"], 0), .94)
                dd["foot" + sx] = [toes * math.sqrt(1 - down * down), down, 0]
                dd["thigh" + sx], dd["shin" + sx] = two_bone(add(p, [0, 0, 1], sg * HH), ankle, L["thigh"], L["shin"], [knee[0], knee[1], knee[2] * sg])
            if turn_ == 8 or not hold: break
            mass = centre_of_mass(out, posed(out, p, dd))
            shift = add(shift, [0 if want is None else want - mass[c] for want, c in ((x, 0), (None, 1), (z, 2))], .9)
        solved.append((p, dd))
    for t0, t1 in flights:
        a, b = round(t0 / duration * n), round(t1 / duration * n)
        mass = {i: centre_of_mass(out, posed(out, *solved[i])) for i in range(a, b + 1)}
        for i in range(a, b + 1):
            s, whole = (i - a) / n * duration, (b - a) / n * duration
            want = lerp(mass[a], mass[b], s / whole); want[1] += G * s * (whole - s) / 2
            solved[i] = (add(solved[i][0], sub(want, mass[i])), solved[i][1])
    solved[n] = solved[0]
    out["keys"] = [{"t": i / n, "p": p, "d": d} for i, (p, d) in enumerate(solved)]; out["linear"] = True
    return out


# ---- shared pieces -------------------------------------------------------------------------
STAND = {"torso": [0, 1, 0], "neck": [.08, 1, 0], "upperArm": [0, -1, .12], "forearm": [.05, -1, .08],
         "thigh": [0, -1, .04], "shin": [0, -1, 0], "foot": [1, 0, 0]}
UP = [0, .9, 0]

def m(duration, worked, props, keys, still=.5, lateral=None):
    out = {"duration": duration, "props": props, "still": still,  # `worked` is not drawn (yet)
           "keys": [{"t": t, "p": p, "d": d} for t, p, d in keys]}
    if lateral: out["lateral"] = lateral
    return out

def cycle(a, b, pa, pb, hold=.1):
    """Top → bottom → top, a short hold at each end."""
    return [(0, pa, a), (hold, pa, a), (.5, pb, b), (.5 + hold, pb, b), (1, pa, a)]

def beat(t, hold=.1):
    """A repetition's shape: 0 at the start, 1 at its middle, held a moment at each end."""
    def smooth(r): return r * r * (3 - 2 * r)
    if t <= hold: return 0
    if t < .5: return smooth((t - hold) / (.5 - hold))
    if t <= .5 + hold: return 1
    return 1 - smooth((t - .5 - hold) / (.5 - hold))

def bezier(a, c, b, k):
    """A point along a curved bar path: from a to b, pulled toward c."""
    return [(1 - k) ** 2 * a[i] + 2 * (1 - k) * k * c[i] + k * k * b[i] for i in range(3)]

def w(base, **kw): d = dict(base); d.update(kw); return d

M = {}

# Bench press — lying on a bench, bar from over the shoulders to the chest.
LYING_BENCH = {"torso": [-1, 0, 0], "neck": [-1, .12, 0], "thigh": [1, -.15, .3], "shin": [.25, -1, .05], "foot": [1, -.1, 0]}
bench = {"kind": "bench", "at": [.05, .42, 0], "size": [1.25, .07, .32]}
M["bench-press"] = m(2.6, ["upperArm", "torso"], [bench, {"kind": "barbell"}], cycle(
    w(LYING_BENCH, upperArm=[0, 1, .38], forearm=[0, 1, .38]),
    w(LYING_BENCH, upperArm=[.3, -.45, .84], forearm=[-.05, 1, .05]), [.3, .56, 0], [.3, .56, 0]), still=.5)
M["bench-press-dumbbell"] = m(2.6, ["upperArm", "torso"], [bench, {"kind": "dumbbells"}], cycle(
    w(LYING_BENCH, upperArm=[0, 1, .18], forearm=[0, 1, .1]),
    w(LYING_BENCH, upperArm=[.25, -.4, .88], forearm=[0, 1, 0]), [.3, .56, 0], [.3, .56, 0]))

# Bent-over row — hinged, the bar pulled to the belly.
HINGE = {"torso": [.85, .5, 0], "neck": [.9, .4, 0], "thigh": [.25, -1, .05], "shin": [-.1, -1, 0], "foot": [1, -.1, 0]}
M["barbell-row"] = m(2.4, ["upperArm", "torso"], [{"kind": "barbell"}], cycle(
    w(HINGE, upperArm=[0, -1, .1], forearm=[0, -1, .04]),
    w(HINGE, upperArm=[-.75, .2, .2], forearm=[.05, -1, .05]), [0, .86, 0], [0, .86, 0]), still=.5)

# Deadlift — from the floor to standing tall, feet planted.
dl_floor = {"torso": [.87, .5, 0], "neck": [.8, .6, 0], "upperArm": [0, -1, .12], "forearm": [0, -1, .05],
            "thigh": [.95, -.31, .06], "shin": [-.2, -1, 0], "foot": [1, -.1, 0]}
dl_top = w(STAND, upperArm=[0, -1, .1], forearm=[0, -1, .04])
M["deadlift"] = m(3.0, ["thigh", "torso"], [{"kind": "barbell"}],
                  [(0, [-.05, .6, 0], dl_floor), (.12, [-.05, .6, 0], dl_floor), (.45, [.27, .9, 0], dl_top),
                   (.6, [.27, .9, 0], dl_top), (1, [-.05, .6, 0], dl_floor)], still=.1)

# Squats — the pelvis down and back, knees out, feet planted.
SQ_TOP = w(STAND, thigh=[0, -1, .06])
SQ_LOW = w(STAND, torso=[.55, .83, 0], neck=[.6, .8, 0], thigh=[.95, -.15, .2], shin=[-.4, -.92, 0])
sq_p = ([0, .9, 0], [-.24, .5, 0])
back_arms = {"upperArm": [-.45, .05, .89], "forearm": [.15, .6, .3]}
M["back-squat"] = m(2.8, ["thigh"], [{"kind": "barbellOnBack", "at": [-.06, .04, 0]}],
                    cycle(w(SQ_TOP, **back_arms), w(SQ_LOW, **back_arms), *sq_p))
M["bodyweight-squat"] = m(2.4, ["thigh"], [], cycle(
    w(SQ_TOP, upperArm=[1, -.1, .08], forearm=[1, 0, .02]),
    w(SQ_LOW, upperArm=[1, .15, .08], forearm=[1, .1, .02]), *sq_p))
goblet = {"upperArm": [.35, -.85, .35], "forearm": [.3, .9, -.45]}
M["goblet-squat"] = m(2.8, ["thigh"], [{"kind": "kettlebell"}], cycle(w(SQ_TOP, **goblet), w(SQ_LOW, **goblet), *sq_p))

# Split squats and lunges — left foot in front, right behind; the back knee drops to the floor.
split_top = w(STAND, thigh=[.475, -.88, .04], shin=[.475, -.88, 0], thighR=[-.475, -.88, -.04], shinR=[-.475, -.88, 0],
              footR=[.5, -.85, 0])
split_low = w(STAND, thigh=[.95, -.3, .04], shin=[0, -1, 0], thighR=[0, -1, -.04], shinR=[-.95, -.3, 0], footR=[.5, -.85, 0])
M["split-squat"] = m(2.6, ["thigh"], [], cycle(split_top, split_low, [0, .8, 0], [0, .58, 0]))
M["barbell-lunge"] = m(2.6, ["thigh"], [{"kind": "barbellOnBack", "at": [-.06, .04, 0]}],
                       cycle(w(split_top, **back_arms), w(split_low, **back_arms), [0, .8, 0], [0, .58, 0]))
bulg_top = w(STAND, thigh=[.475, -.88, .04], shin=[.475, -.88, 0], thighR=[-.25, -.97, -.04], shinR=[-1, .1, 0], footR=[-.3, .95, 0])
bulg_low = w(STAND, thigh=[.95, -.3, .04], shin=[0, -1, 0], thighR=[-.1, -1, -.04], shinR=[-.83, .55, 0], footR=[-.2, .98, 0])
# The bottom goes low enough that the back knee nearly brushes the floor: the picture shows it.
M["bulgarian-split-squat"] = m(2.6, ["thigh"], [{"kind": "bench", "at": [-.5, .42, 0], "size": [.4, .06, .35]}],
                               cycle(bulg_top, w(bulg_low, torso=[.24, .97, 0], neck=[.28, .96, 0]), [0, .8, 0], [.03, .54, 0]))

# Dips — on parallel bars or rings, the body lowered by the elbows.
dip_top = w(STAND, upperArm=[0, -1, .15], forearm=[0, -1, .05], thigh=[.1, -1, .05], shin=[-.6, -.8, 0], foot=[.2, -1, 0])
dip_low = w(dip_top, torso=[.2, 1, 0], upperArm=[-.6, -.75, .25], forearm=[.15, -1, .05])
M["dip"] = m(2.4, ["upperArm"], [{"kind": "dipBars"}], cycle(dip_top, dip_low, [0, 1.25, 0], [.03, 1.19, 0]))
M["ring-dip"] = m(2.4, ["upperArm"], [{"kind": "rings", "at": [0, 2.5, 0]}], cycle(dip_top, dip_low, [0, 1.25, 0], [.03, 1.19, 0]))

# Crunch and sit-up — lying, knees bent, the trunk curled up.
floor_back = {"torso": [-1, 0, 0], "neck": [-1, .1, 0], "upperArm": [-.5, .3, .8], "forearm": [-.2, .3, -.9],
              "thigh": [.6, .75, .08], "shin": [.45, -.9, 0], "foot": [1, -.1, 0]}
M["crunch"] = m(2.0, ["torso"], [{"kind": "mat", "at": [0, .01, 0], "size": [1.7, .02, .6]}],
                cycle(floor_back, w(floor_back, torso=[-.85, .5, 0], neck=[-.7, .7, 0]), [0, .12, 0], [0, .12, 0]))
M["sit-up"] = m(2.8, ["torso"], [{"kind": "mat", "at": [0, .01, 0], "size": [1.7, .02, .6]}],
                cycle(floor_back, w(floor_back, torso=[-.18, 1, 0], neck=[-.02, 1, 0]), [0, .12, 0], [0, .12, 0]))

# Curl, lateral raise — standing, dumbbells.
M["dumbbell-curl"] = m(2.2, ["upperArm"], [{"kind": "dumbbells"}],
                       cycle(w(STAND, upperArm=[0, -1, .1], forearm=[.05, -1, .06]), w(STAND, upperArm=[.05, -1, .1], forearm=[.15, 1, .02]),
                             [0, .9, 0], [0, .9, 0]))
M["lateral-raise"] = m(2.4, ["upperArm"], [{"kind": "dumbbells"}],
                       cycle(w(STAND, upperArm=[0, -1, .15], forearm=[.05, -1, .15]), w(STAND, upperArm=[0, -.05, 1], forearm=[.05, -.05, 1]),
                             [0, .9, 0], [0, .9, 0]))

# Plank — on the forearms, the body a straight line, breathing.
plank = {"torso": [-1, .02, 0], "neck": [-1, .1, 0], "upperArm": [0, -1, 0], "forearm": [-1, -.02, -.1],
         "thigh": [1, -.21, .04], "shin": [1, -.21, 0], "foot": [-.2, -.98, 0]}
M["plank"] = m(3.0, ["torso"], [{"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .6]}],
               [(0, [0, .34, 0], plank), (.5, [0, .35, 0], plank), (1, [0, .34, 0], plank)], still=.5)

# Pull-up — hanging, pulled until the chin clears the bar.
hang = {"torso": [0, 1, 0], "neck": [.05, 1, 0], "upperArm": [0, 1, .3], "forearm": [0, 1, .3],
        "thigh": [.15, -1, .05], "shin": [-.3, -1, 0], "foot": [.4, -1, 0]}
pulled = w(hang, torso=[-.15, 1, 0], upperArm=[0, -.3, .95], forearm=[0, .91, -.41])
M["pull-up"] = m(2.6, ["upperArm", "torso"], [{"kind": "pullUpBar"}], cycle(hang, pulled, [0, 1.125, 0], [0, 1.5, 0]))

# Push-up — hands under the shoulders, the body lowered as one line.
pu_top = {"torso": [-.94, .34, 0], "neck": [-.94, .38, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .05],
          "thigh": [.94, -.34, .04], "shin": [.94, -.34, 0], "foot": [-.35, -.94, 0]}
pu_low = w(pu_top, torso=[-1, .04, 0], neck=[-1, .1, 0], thigh=[1, -.04, .04], shin=[1, -.04, 0],
           upperArm=[.3, -.25, .92], forearm=[-.09, -.47, -.88])
M["push-up"] = m(2.2, ["upperArm", "torso"], [{"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .7]}],
                 cycle(pu_top, pu_low, [0, .45, 0], [-.05, .2, 0]))

# Ring row — heels on the floor, the body pulled up to the rings.
rr_low = {"torso": [-.906, .423, 0], "neck": [-.9, .45, 0], "upperArm": [0, 1, .15], "forearm": [0, 1, .1],
          "thigh": [.906, -.423, .04], "shin": [.906, -.423, 0], "foot": [.4, .9, 0]}
rr_top = w(rr_low, torso=[-.839, .545, 0], thigh=[.839, -.545, .04], shin=[.839, -.545, 0],
           upperArm=[.55, .1, .83], forearm=[-.35, .9, -.25])
M["ring-row"] = m(2.4, ["upperArm", "torso"], [{"kind": "rings", "at": [0, 2.3, 0]}],
                  cycle(rr_low, rr_top, [.139, .415, 0], [.195, .518, 0]))

# Glute bridge and hip thrust — the hips driven up, shoulders down.
gb_low = {"torso": [-1, 0, 0], "neck": [-1, .1, 0], "upperArm": [1, -.2, .2], "forearm": [1, 0, .05],
          "thigh": [.62, .785, .05], "shin": [.44, -.9, 0], "foot": [1, -.1, 0]}
gb_top = w(gb_low, torso=[-.83, -.56, 0], thigh=[.95, .32, .05], shin=[.21, -.98, 0])
M["glute-bridge"] = m(2.4, ["thigh"], [{"kind": "mat", "at": [0, .01, 0], "size": [1.7, .02, .6]}],
                      cycle(gb_low, gb_top, [0, .12, 0], [-.05, .38, 0]))
ht_low = {"torso": [-.86, .5, 0], "neck": [-.9, .4, 0], "upperArm": [.3, -.9, .3], "forearm": [.5, .3, .1],
          "thigh": [.81, .58, .05], "shin": [.36, -.93, 0], "foot": [1, -.1, 0]}
ht_top = w(ht_low, torso=[-1, -.05, 0], neck=[-.95, .3, 0], thigh=[1, -.05, .05], shin=[.07, -1, 0])
M["hip-thrust"] = m(2.6, ["thigh"], [{"kind": "bench", "at": [-.62, .42, 0], "size": [.36, .06, 1.1]},
                                     {"kind": "barbellOnHips", "at": [-.05, .13, 0]}],
                    cycle(ht_low, ht_top, [-.05, .22, 0], [0, .5, 0]))

# Quadruped (cat and cow) — on hands and knees, the head up then down.
quad = {"torso": [-.97, .24, 0], "neck": [-.8, .6, 0], "upperArm": [0, -1, .05], "forearm": [0, -1, 0],
        "thigh": [0, -1, .05], "shin": [1, -.05, 0], "foot": [1, 0, 0]}
M["cat-cow"] = planted(m(4.0, ["torso"], [{"kind": "mat", "at": [.05, .01, 0], "size": [1.5, .02, .6]}],
                 cycle(quad, w(quad, torso=[-.97, .22, 0], neck=[-.75, -.66, 0]), [.25, .49, 0], [.25, .49, 0], hold=.15)),
                       feet=False, hands=True, elbow=(.3, 0, 1))

def fixed(point, half_width):
    """Hands on something that does not move: the body moves around it."""
    return lambda j, side, t=0: [point[0], point[1], side * half_width]

# Child's pose — kneeling, sitting back on the heels, arms long on the floor, breathing.
child = {"torso": [-.98, .2, 0], "neck": [-.85, -.5, 0], "upperArm": [-1, -.3, .1], "forearm": [-1, -.1, .05],
         "thigh": [-.8, -.43, .42], "shin": [1, -.02, -.1], "foot": [1, 0, 0]}
M["child-pose"] = planted(m(4.0, ["torso"], [{"kind": "mat", "at": [-.1, .01, 0], "size": [1.5, .02, .7]}],
                            [(0, [.25, .28, 0], child), (.5, [.25, .28, 0], w(child, torso=[-.97, .24, 0])), (1, [.25, .28, 0], child)]),
                          feet=False, hand_target=fixed([-.68, .07, 0], .24), elbow=(0, .3, 1))

# 90/90 — seated, the front leg across, the back leg to the side; the trunk leans over the front shin.
# The pelvis tilts toward the front leg, as sitting between a hip turned out and a hip turned in asks.
ninety = {"torso": [.1, .9, .42], "neck": [.1, .95, .3], "upperArm": [.2, -1, .3], "forearm": [.5, -.5, 0],
          "thigh": [1, -.04, .12], "shin": [-.12, -.05, -1], "foot": [-.1, 0, -1],
          "thighR": [.55, -.2, -.82], "shinR": [-.9, -.1, -.42], "footR": [-1, 0, -.4],
          "upperArmR": [.2, -1, -.3], "forearmR": [.5, -.5, 0]}
M["ninety-ninety"] = planted(m(4.0, ["thigh"], [{"kind": "mat", "at": [0, .01, -.2], "size": [1.4, .02, 1.2]}],
                       cycle(ninety, w(ninety, torso=[.55, .76, .35], neck=[.6, .72, .3]), [0, .14, 0], [0, .14, 0], hold=.15), lateral=[0, -.42, .91]),
                       feet=False, hand_target=lambda j, side, t: add(lerp([.27, .25, .02], [.44, .15, .02], beat(t, .15)), [0, 0, 1], side * .18), elbow=(-.5, .1, 1))

# Clamshell — lying on the right side, knees bent, the top knee opening.
shell = {"torso": [-1, 0, 0], "neck": [-1, 0, 0], "upperArm": [.9, .1, .3], "forearm": [.9, .1, .2],
         "upperArmR": [-.3, .35, .9], "forearmR": [-.9, .1, .1],
         "thigh": [.6, 0, .8], "shin": [.9, 0, -.4], "foot": [1, 0, 0],
         "thighR": [.6, 0, .8], "shinR": [.9, 0, -.4], "footR": [1, 0, 0]}
M["clamshell"] = m(2.4, ["thigh"], [{"kind": "mat", "at": [0, .01, .15], "size": [1.6, .02, .8]}],
                   cycle(shell, shell, [0, .22, 0], [0, .22, 0]), lateral=[0, 1, 0])
# The heels stay together: the top knee opens about the line from its hip to its ankle.
def opened(motion, angle):
    out = json.loads(json.dumps(motion)); n = frames_of(motion); out["linear"] = True; out["keys"] = []
    for i in range(n + 1):
        p, d = pose(motion, i / n); j = posed(motion, p, d); axis = sub(j["ankleL"], j["hipL"])
        out["keys"].append({"t": i / n, "p": p, "d": dict(d, **{k: turn(norm(d[k]), axis, angle * beat(i / n)) for k in ("thigh", "shin")})})
    return out

def on_back_elbow(j, side, t=0):
    """Under a bar on the back the elbows point down along the trunk and a little behind it."""
    front, up, left = trunk_axes(j)
    return add(add([-c for c in up], front, -.45), left, side * .35)

def riding(offset, half_width):
    """Hands on a bar the trunk carries: `offset` in the trunk's own frame, `half_width` out."""
    return lambda j, side, t=0: on_trunk(j, [offset[0], offset[1], side * half_width])

M["clamshell"] = opened(M["clamshell"], -.75)

def grip(anchor, offset, half_width):
    """Hands on a bar the body carries: `offset` from a joint, `half_width` out to each side."""
    return lambda j, side, t=0: add(add(j[anchor], offset), [0, 0, 1], side * half_width)

for name in ["deadlift", "bodyweight-squat", "goblet-squat", "bulgarian-split-squat"]:
    M[name] = planted(M[name])
# In a split stance the back foot stands on its toes, the heel high: flat, the ankle would fold past its range.
REAR = {"R": [-.5, .18, -.1]}
M["split-squat"] = planted(M["split-squat"], at=REAR)
# The shoulders stay on the mat, the trunk turns about them; the hands press the floor beside the hips.
M["glute-bridge"] = planted(M["glute-bridge"], pin="chest", hands=True, elbow=(0, .3, 1))
# The bar rides on the back: the hands hold it all the way down.
on_back = riding([-.06, .04, 0], .42)
for name in ["back-squat", "barbell-lunge"]:
    M[name] = planted(M[name], hand_target=on_back, elbow=on_back_elbow, at=REAR if "lunge" in name else None)
M["hip-thrust"] = planted(M["hip-thrust"], hand_target=grip("pelvis", [-.05, .13, 0], .32), elbow=(0, .2, 1))
# The body is one line that turns about the toes.
M["push-up"] = planted(M["push-up"], feet=False, pin="ankleL", hands=True, elbow=(.3, .2, 1))

# Pull-up — the bar stays put and the body rises to it, the head passing behind the bar.
BAR = [0, 2.05, 0]
M["pull-up"]["props"] = [{"kind": "pullUpBar", "at": BAR}]
M["pull-up"]["keys"] = [{"t": t, "p": p, "d": d} for t, p, d in cycle(
    hang, w(hang, torso=[-.2, 1, 0], neck=[0, 1, 0], thigh=[.3, -1, .05]), [0, 1.02, 0], [-.12, 1.39, 0])]
M["pull-up"] = planted(M["pull-up"], feet=False, hand_target=fixed(BAR, .3), elbow=(0, -1, 1))

# Dips — the hands stay on the bars (or the rings) and the body goes down between them.
# Held high enough that the bent legs hang well clear of the floor: at 1.03 m the feet nearly touched
# it and the figure read as standing (the athlete's remark, 2026-11-30).
DIP_LIFT = .35
dip_keys = cycle(dip_top, w(dip_top, torso=[.25, 1, 0], neck=[.3, 1, 0], shin=[-1, -.15, 0], foot=[-.3, -1, 0]), [0, 1.07 + DIP_LIFT, 0], [-.05, .85 + DIP_LIFT, 0])
for name, anchor in (("dip", "dipBars"), ("ring-dip", "rings")):
    M[name]["keys"] = [{"t": t, "p": p, "d": d} for t, p, d in dip_keys]
    M[name] = planted(M[name], feet=False, hand_target=fixed([0, 1.03 + DIP_LIFT, 0], .28), elbow=(-1, .1, .3))
# The elbows drive back close to the body (« coudes le long du corps »), not flared out.
M["ring-row"] = planted(M["ring-row"], feet=False, hands=True, elbow=(.2, -1, .35))

# ---- second batch (2026-11-28) -------------------------------------------------------------
def variant(name, props):
    """The same movement with other equipment."""
    out = json.loads(json.dumps(M[name])); out["props"] = props
    return out

def keyed(*poses):
    return [(t, p, d) for t, p, d in poses]

MAT = {"kind": "mat", "at": [0, .01, 0], "size": [1.7, .02, .6]}

# Hands by the ears, elbows wide, all the way up: they never pull on the head.
def by_the_ears(j, side, t=0): return on_trunk(j, [.02, .2, side * .19])
def elbows_wide(j, side, t=0): front, up, left = trunk_axes(j); return add(add(up, front, .3), left, side)
for name in ("crunch", "sit-up"): M[name] = planted(M[name], hand_target=by_the_ears, elbow=elbows_wide)

# Overhead press — from the collarbones to overhead, the bar passing in front of the face.
op_low = w(STAND, upperArm=[.4, -.8, .45], forearm=[0, 1, -.15])
op_mid = w(STAND, upperArm=[.5, .6, .3], forearm=[-.1, 1, 0])
op_top = w(STAND, upperArm=[0, 1, .15], forearm=[0, 1, 0])
SP = [0, .9, 0]
M["overhead-press"] = m(2.6, [], [{"kind": "barbell"}], keyed(
    (0, SP, op_low), (.1, SP, op_low), (.3, SP, op_mid), (.5, SP, op_top), (.6, SP, op_top), (.8, SP, op_mid), (1, SP, op_low)))
M["overhead-press-dumbbell"] = variant("overhead-press", [{"kind": "dumbbells"}])

# Romanian deadlift and good morning — the hips go back, the legs stay almost straight.
rdl_low = {"torso": [.9, .44, 0], "neck": [.9, .5, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .04],
           "thigh": [.2, -1, .04], "shin": [0, -1, 0], "foot": [1, 0, 0]}
M["romanian-deadlift"] = planted(m(2.8, [], [{"kind": "barbell"}], cycle(
    w(STAND, upperArm=[0, -1, .1], forearm=[0, -1, .04]), rdl_low, [0, .9, 0], [-.18, .86, 0])))
M["romanian-deadlift-dumbbell"] = variant("romanian-deadlift", [{"kind": "dumbbells"}])
M["good-morning"] = planted(m(2.8, [], [{"kind": "barbellOnBack", "at": [-.06, .04, 0]}], cycle(
    w(STAND, **back_arms), w(rdl_low, **back_arms), [0, .9, 0], [-.18, .86, 0])),
    hand_target=on_back, elbow=on_back_elbow)

# Front squat — the bar on the front of the shoulders, elbows high, the trunk upright.
front_arms = {"upperArm": [.9, -.25, .25], "forearm": [-.9, .35, -.15]}
M["front-squat"] = planted(m(2.8, [], [{"kind": "barbell"}], cycle(
    w(SQ_TOP, **front_arms), w(SQ_LOW, torso=[.3, .95, 0], neck=[.3, .95, 0], **front_arms), [0, .9, 0], [-.2, .5, 0])))

M["barbell-curl"] = m(2.2, [], [{"kind": "barbell"}], cycle(
    w(STAND, upperArm=[0, -1, .06], forearm=[.05, -1, .03]), w(STAND, upperArm=[.05, -1, .06], forearm=[.15, 1, 0]), SP, SP))

# Skull crusher — lying, the upper arms still, the bar lowered to the forehead.
M["skull-crusher"] = m(2.6, [], [bench, {"kind": "barbell"}], cycle(
    w(LYING_BENCH, upperArm=[0, 1, .1], forearm=[0, 1, .05]),
    w(LYING_BENCH, upperArm=[-.25, 1, .1], forearm=[-1, -.2, 0]), [.3, .56, 0], [.3, .56, 0]))

# Dumbbell fly — lying, the arms opened wide and brought back over the chest.
M["dumbbell-fly"] = m(2.8, [], [bench, {"kind": "dumbbells"}], cycle(
    w(LYING_BENCH, upperArm=[0, 1, .2], forearm=[0, 1, .1]),
    w(LYING_BENCH, upperArm=[0, -.1, 1], forearm=[0, .15, 1]), [.3, .56, 0], [.3, .56, 0]))

# Hanging leg raise — the bar stays put, the legs come up to the horizontal.
M["hanging-leg-raise"] = planted(m(2.8, [], [{"kind": "pullUpBar", "at": BAR}], cycle(
    w(hang, thigh=[.1, -1, .05], shin=[0, -1, 0], foot=[.4, -1, 0]),
    w(hang, thigh=[1, .05, .05], shin=[1, .05, 0], foot=[1, .3, 0]), [0, 1.02, 0], [-.05, 1.02, 0])),
    feet=False, hand_target=fixed(BAR, .3), elbow=(0, -1, 1))

# Lying leg raise and flutter kicks — on the back, arms along the body.
on_back_floor = {"torso": [-1, 0, 0], "neck": [-1, .1, 0], "upperArm": [1, 0, .2], "forearm": [1, 0, .05]}
legs_low = {"thigh": [1, .08, .05], "shin": [1, .08, 0], "foot": [1, .4, 0]}
legs_up = {"thigh": [.1, 1, .05], "shin": [.1, 1, 0], "foot": [1, .2, 0]}
FP = [0, .12, 0]
M["leg-raise"] = m(2.8, [], [MAT], cycle(w(on_back_floor, **legs_low), w(on_back_floor, **legs_up), FP, FP))
kick_l = w(on_back_floor, thigh=[1, .32, .05], shin=[1, .32, 0], foot=[1, .5, 0],
           thighR=[1, .08, -.05], shinR=[1, .08, 0], footR=[1, .4, 0])
kick_r = w(on_back_floor, thigh=[1, .08, .05], shin=[1, .08, 0], foot=[1, .4, 0],
           thighR=[1, .32, -.05], shinR=[1, .32, 0], footR=[1, .5, 0])
M["flutter-kicks"] = m(1.2, [], [MAT], keyed((0, FP, kick_l), (.5, FP, kick_r), (1, FP, kick_l)))

# Russian twist — seated, leaning back, the weight carried from one side to the other.
twist = {"torso": [-.55, .83, 0], "neck": [-.4, .9, 0], "thigh": [.75, .66, .08], "shin": [.9, -.35, 0], "foot": [1, .3, 0]}
twist_l = w(twist, upperArm=[.5, -.4, .75], forearm=[.6, -.1, .2], upperArmR=[.6, -.5, .4], forearmR=[.3, -.1, .95])
twist_r = w(twist, upperArm=[.6, -.5, -.4], forearm=[.3, -.1, -.95], upperArmR=[.5, -.4, -.75], forearmR=[.6, -.1, -.2])
M["russian-twist"] = m(2.4, [], [MAT, {"kind": "kettlebell"}], keyed(
    (0, FP, twist_l), (.1, FP, twist_l), (.5, FP, twist_r), (.6, FP, twist_r), (1, FP, twist_l)))

# Mountain climber — a high plank, one knee then the other driven to the chest.
tucked = {"thigh": [-.8, -.6, .04], "shin": [.9, -.4, 0], "foot": [.9, .2, 0]}
straight = {"thigh": [.953, -.3, .04], "shin": [.953, -.3, 0], "foot": [.7, -.6, 0]}
def legs(left, right):
    out = dict(left)
    for k, v in right.items(): out[k + "R"] = [v[0], v[1], -v[2]]
    return out
CLIMB = 1.6
back_foot, front_foot = [.782, .165, .1], [.08, .2, .1]
climb_foot = [(0, back_foot), (.1, back_foot), (.37, [.42, .33, .12]), (.62, front_foot), (.72, front_foot), (.97, [.42, .33, .12]), (1.24, back_foot), (CLIMB, back_foot)]
def climb_feet(s, hips):
    out = {}
    for side, late, sg in (("L", 0, 1), ("R", CLIMB / 2, -1)):
        x, y, z = monotone(climb_foot, (s + late) % CLIMB)
        hip = add(hips, [0, 0, 1], sg * HH); out[side] = unlocked(hip, [x, y, sg * z], math.dist([0, .46, .1], back_foot))
    return out
# One foot goes back as the other knee comes in; the hips and the shoulders stay where they are.
M["mountain-climber"] = by_frame(CLIMB, [{"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .7]}], lambda s: ([0, .46, 0], w(pu_top, torso=[-.947, .32, 0])),
                                 climb_feet, knee=(-1, -.6, .5), still=0, toes=-1)

# Kettlebell swing — hinged with the bell between the legs, then driven up to chest height.
swing_low = {"torso": [.8, .6, 0], "neck": [.8, .6, 0], "upperArm": [-.3, -1, .05], "forearm": [-.4, -1, -.05],
             "thigh": [.5, -.87, .08], "shin": [-.2, -1, 0], "foot": [1, 0, 0]}
M["kettlebell-swing"] = planted(m(1.8, [], [{"kind": "kettlebell"}], cycle(
    swing_low, w(STAND, upperArm=[1, 0, .05], forearm=[1, 0, -.03]), [-.15, .84, 0], [0, .9, 0])))

# Inverted row — the ring row's line, under a fixed bar.
M["inverted-row"] = variant("ring-row", [{"kind": "pullUpBar"}])

# Upright row, front raise, reverse fly, dumbbell row.
ur_top = w(STAND, upperArm=[0, .25, 1], forearm=[.1, -.62, -.78])
M["upright-row"] = m(2.4, [], [{"kind": "barbell"}], cycle(w(STAND, upperArm=[0, -1, .05], forearm=[.05, -1, 0]), ur_top, SP, SP))
M["upright-row-dumbbell"] = variant("upright-row", [{"kind": "dumbbells"}])
M["front-raise"] = m(2.4, [], [{"kind": "dumbbells"}], cycle(
    w(STAND, upperArm=[0, -1, .1], forearm=[.05, -1, .06]), w(STAND, upperArm=[1, .05, .08], forearm=[1, .05, .04]), SP, SP))
M["front-raise-barbell"] = variant("front-raise", [{"kind": "barbell"}])
M["dumbbell-row"] = variant("barbell-row", [{"kind": "dumbbells"}])
M["reverse-fly"] = m(2.4, [], [{"kind": "dumbbells"}], cycle(
    w(HINGE, upperArm=[0, -1, .1], forearm=[0, -1, .04]), w(HINGE, upperArm=[0, .1, 1], forearm=[0, .1, 1]), [0, .86, 0], [0, .86, 0]))
M["dumbbell-lunge"] = variant("split-squat", [{"kind": "dumbbells"}])

# ---- what is held stays clear of the body (found by `collisions`, 2026-11-28) -----------------
def leg_front(j, y):
    """How far forward a bar at height `y` has to be to pass in front of the legs. A leg pushes it the
    less the further above or below it is, so the bar never jumps as a knee goes by."""
    out = -9
    for side in "LR":
        for a_, b_ in ((j["hip" + side], j["knee" + side]), (j["knee" + side], j["ankle" + side])):
            dx, dy, up = b_[0] - a_[0], b_[1] - a_[1], y - a_[1]
            k = min(max((up * dy + dx / 8) / max(dy * dy, 1e-6), 0), 1)
            out = max(out, a_[0] + dx * k + .13 - 4 * (up - k * dy) ** 2)
    return out

def hanging(j, t=0):
    """A bar in straight arms: under the shoulders, pushed in front of the legs, never under the floor."""
    cx, cy = lerp(j["shoulderL"], j["shoulderR"], .5)[:2]
    x, y = cx, cy - .53
    def above(a, b): return (a + b + math.sqrt((a - b) ** 2 + .0016)) / 2  # the greater, one easing into the other
    for _ in range(12):
        x += (min(above(cx, leg_front(j, y)) - .005, cx + .45) - x) * .6
        y = above(cy - math.sqrt(max(.53 ** 2 - (x - cx) ** 2, .01)), .205)
    return [x, y, 0]

def held(name, target, half, elbow, feet=False):
    """The hands on a bar that follows `target(joints, t)`, `half` out to each side."""
    M[name] = planted(M[name], feet=feet, elbow=elbow,
                      hand_target=lambda j, side, t: add(target(j, t), [0, 0, 1], side * half))

NEUTRAL = [{"kind": "dumbbells", "grip": "neutral"}]  # handles pointing forward, beside the legs

# Dumbbells hang beside the legs, a bar in front of them.
M["romanian-deadlift-dumbbell"] = variant("romanian-deadlift", NEUTRAL)
# In a lunge the front thigh comes up beside the hand: the arms hang a little wider.
M["dumbbell-lunge"] = planted(variant("split-squat", NEUTRAL), feet=False, elbow=(-.2, -1, .3),
                              hand_target=lambda j, side, t: add(j["shoulderL" if side > 0 else "shoulderR"], [0, -.52, side * .13]))
M["lateral-raise"]["props"] = NEUTRAL
held("romanian-deadlift", hanging, .3, (-.2, -1, .3))
held("deadlift", hanging, .3, (-.2, -1, .3))

# Rows: from straight arms to the belly, under the trunk.
def row_path(j, t):
    low = hanging(j)
    along = norm(sub(j["chest"], j["pelvis"])); under = [along[1], -along[0], 0]
    high = add(lerp(j["pelvis"], j["chest"], .4), under, .17)
    return lerp(low, high, beat(t))
held("barbell-row", row_path, .3, (-1, .3, .3))
M["dumbbell-row"] = variant("barbell-row", NEUTRAL)

# Curls: the elbows stay at the sides, the forearms turn around them.
def curl_path(j, t):
    angle = math.radians(35 + 115 * beat(t))
    elbow = add(lerp(j["shoulderL"], j["shoulderR"], .5), [0, -.28, 0])
    return add(elbow, [math.sin(angle) * .27, -math.cos(angle) * .27, 0])
held("barbell-curl", curl_path, .2, (-.3, -1, 0))
M["dumbbell-curl"] = variant("barbell-curl", NEUTRAL)
M["dumbbell-curl"] = planted(M["dumbbell-curl"], feet=False, elbow=(-.3, -1, 0),
                             hand_target=lambda j, side, t: add(curl_path(j, t), [0, 0, 1], side * .27))

# Upright row and front raise: close to the body, then away from it.
def upright_path(j, t):
    return lerp(hanging(j), [.15, j["chest"][1] - .08, 0], beat(t))
held("upright-row", upright_path, .12, (0, .5, 1))
# Dumbbells are thicker than a bar: a hand's width further from the trunk.
M["upright-row-dumbbell"] = variant("upright-row", [{"kind": "dumbbells"}])
held("upright-row-dumbbell", lambda j, t: add(upright_path(j, t), [.09, .03 * (1 - beat(t)), 0]), .17, (0, .5, 1))
def raise_path(j, t):
    angle = math.radians(24 + 66 * beat(t))
    return add(lerp(j["shoulderL"], j["shoulderR"], .5), [math.sin(angle) * .53, -math.cos(angle) * .53, 0])
M["front-raise"]["props"] = [{"kind": "dumbbells"}]
held("front-raise", raise_path, .2, (0, -1, .4))
M["front-raise-barbell"] = variant("front-raise", [{"kind": "barbell"}])

# Dumbbell press: wider than the head all the way up.
dp_low = w(STAND, upperArm=[.1, -.6, .8], forearm=[0, 1, 0])
dp_top = w(STAND, upperArm=[0, 1, .35], forearm=[0, 1, .1])
M["overhead-press-dumbbell"] = m(2.6, [], [{"kind": "dumbbells"}], cycle(dp_low, dp_top, SP, SP))

# Front squat: the bar rests on the front of the shoulders, the hands under it.
on_front = [.15, .02, 0]
M["front-squat"]["props"] = [{"kind": "barbellOnBack", "at": on_front}]
M["front-squat"] = planted(M["front-squat"], hand_target=riding(on_front, .3), elbow=(1, -.3, .2))

# Russian twist: the weight passes over the thighs, from one side to the other.
def twist_path(j, t):
    side = math.cos(2 * math.pi * t)
    return [.12, .5 + .1 * (1 - side * side), .15 * side]
M["russian-twist"] = planted(m(2.4, [], [MAT, {"kind": "kettlebell"}], keyed((0, FP, twist), (1, FP, twist))),
                             feet=False, elbow=(0, -1, 0),
                             hand_target=lambda j, side, t: add(twist_path(j, t), [0, 0, 1], side * .06))

# Benches the body rests on, not in.
M["bulgarian-split-squat"]["props"] = [{"kind": "bench", "at": [-.55, .33, 0], "size": [.4, .06, .35]}]
M["hip-thrust"]["props"][0] = {"kind": "bench", "at": [-.74, .37, 0], "size": [.4, .06, 1.1]}

CATALOG = {
    "0025": "bench-press", "0289": "bench-press-dumbbell", "0027": "barbell-row", "0032": "deadlift",
    "0043": "back-squat", "0852": "back-squat", "1685": "bodyweight-squat", "0534": "goblet-squat",
    "1760": "goblet-squat", "0054": "barbell-lunge", "2810": "split-squat", "0099": "bulgarian-split-squat",
    "0251": "dip", "1767": "dip", "0677": "ring-dip", "0274": "crunch", "0001": "sit-up",
    "0294": "dumbbell-curl", "0334": "lateral-raise", "0464": "plank", "0652": "pull-up", "0841": "pull-up",
    "0662": "push-up", "0808": "ring-row", "1409": "glute-bridge", "3562": "hip-thrust", "1512": "cat-cow",
    "1710": "child-pose", "2567": "ninety-ninety", "3006": "clamshell",
}
HANDPICKED = set(CATALOG)
CATALOG.update({
    "1457": "overhead-press", "0426": "overhead-press-dumbbell", "2137": "overhead-press-dumbbell",
    "0287": "overhead-press-dumbbell", "0085": "romanian-deadlift", "1459": "romanian-deadlift-dumbbell",
    "0044": "good-morning", "0042": "front-squat", "0039": "front-squat", "0533": "goblet-squat",
    "0031": "barbell-curl", "0447": "barbell-curl", "0313": "dumbbell-curl", "0312": "dumbbell-curl",
    "0060": "skull-crusher", "0061": "skull-crusher", "0308": "dumbbell-fly", "0472": "hanging-leg-raise",
    "0865": "leg-raise", "0459": "flutter-kicks", "0687": "russian-twist", "0846": "russian-twist",
    "0630": "mountain-climber", "0549": "kettlebell-swing", "1326": "pull-up", "1327": "pull-up",
    "0674": "pull-up", "0499": "inverted-row", "0497": "inverted-row", "0120": "upright-row",
    "0437": "upright-row-dumbbell", "0310": "front-raise", "0041": "front-raise-barbell",
    "0293": "dumbbell-row", "0383": "reverse-fly", "0378": "reverse-fly", "0336": "dumbbell-lunge",
    "0381": "dumbbell-lunge", "0078": "barbell-lunge", "1460": "split-squat", "0117": "deadlift",
    "0484": "glute-bridge",
})

# Names the catalog's own aliases do not spell (folded as ExerciseMediaCatalog.normalize folds them).
ALIASES = {
    "developpe militaire": "overhead-press", "developpe militaire halteres": "overhead-press-dumbbell",
    "developpe epaules": "overhead-press-dumbbell", "souleve de terre roumain": "romanian-deadlift",
    "souleve de terre jambes tendues": "romanian-deadlift", "good morning": "good-morning",
    "squat avant": "front-squat", "front squat": "front-squat", "curl barre": "barbell-curl",
    "curl marteau": "dumbbell-curl", "barre au front": "skull-crusher", "ecarte couche": "dumbbell-fly",
    "ecarte halteres": "dumbbell-fly", "releve de jambes suspendu": "hanging-leg-raise",
    "releve de jambes": "leg-raise", "battements de jambes": "flutter-kicks", "rotation russe": "russian-twist",
    "russian twist": "russian-twist", "mountain climber": "mountain-climber", "grimpeur": "mountain-climber",
    "swing kettlebell": "kettlebell-swing", "kettlebell swing": "kettlebell-swing",
    "traction supination": "pull-up", "chin up": "pull-up", "rowing inverse": "inverted-row",
    "traction australienne": "inverted-row", "tirage menton": "upright-row",
    "elevation frontale": "front-raise", "rowing halteres": "dumbbell-row", "oiseau": "reverse-fly",
    "fentes halteres": "dumbbell-lunge", "fente arriere": "dumbbell-lunge", "fentes arriere": "dumbbell-lunge",
    "fentes marchees": "split-squat", "souleve de terre sumo": "deadlift", "pont fessier": "glute-bridge",
    "gainage": "plank",
    # English names an athlete types, for an app read in English.
    "overhead press": "overhead-press", "military press": "overhead-press",
    "shoulder press": "overhead-press-dumbbell", "cable fly": "cable-crossover",
    "hip flexor stretch": "hip-flexor-stretch",
}
# The coach's French names (the athlete's remarks, 2026-11-29): a face pull is « tirage face », a
# goblet squat sometimes « gobelet squat », and an « oiseau » with a band is pulled apart standing.
ALIASES.update({
    "face pull": "face-pull", "tirage face": "face-pull", "tirage face a la poulie": "face-pull",
    "tirage face avec rotation externe": "face-pull", "tirage face avec elastique": "face-pull-band",
    "gobelet squat": "goblet-squat", "squat gobelet": "goblet-squat",
    "oiseau avec elastique": "band-pull-apart", "band pull apart": "band-pull-apart",
    "ecartement elastique": "band-pull-apart",
    "chaise contre un mur": "wall-sit", "isometrie chaise contre un mur": "wall-sit", "chaise au mur": "wall-sit",
    "marche contre un mur": "wall-march", "montees de genoux contre un mur": "wall-march",
    "etirement pectoraux au mur": "chest-stretch-wall", "etirement pectoraux au mur ou sol": "chest-stretch-wall",
    "etirement des pectoraux au mur": "chest-stretch-wall",
    "pompes contre un mur": "wall-push-up", "pompes au mur": "wall-push-up",
})



# ---- third batch: the whole catalog, free weights and bodyweight (2026-11-28) ---------------
def rot(v, deg):
    """A direction turned in the side view (around z), counter-clockwise."""
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return [v[0] * c - v[1] * s_, v[0] * s_ + v[1] * c, v[2]]

def mirrored(d):
    """The right side written out as the left's mirror, whatever it was."""
    out = dict(d)
    for seg in ("upperArm", "forearm", "thigh", "shin", "foot"):
        if seg in d: out[seg + "R"] = [d[seg][0], d[seg][1], -d[seg][2]]
    return out

def box_along(a, b, thickness, width, below, kind="block"):
    """A pad lying along the segment a→b (side view), `below` metres under it."""
    u = norm(sub(b, a))
    if u[0] < 0: u = [-u[0], -u[1], -u[2]]
    n = [u[1], -u[0], 0]  # the side under the segment
    c = add(lerp(a, b, .5), n, below + thickness / 2)
    return {"kind": kind, "at": [round(c[0], 3), round(c[1], 3), 0],
            "size": [round(math.dist(a, b), 3), thickness, width], "angle": round(math.degrees(math.atan2(u[1], u[0])), 1)}

HANG = {"upperArm": [0, -1, .15], "forearm": [.05, -1, .15]}
STOOD = [0, .9, 0]

# Calf raise — up on the toes and down, the toes staying where they are.
M["calf-raise"] = m(1.8, [], NEUTRAL, cycle(w(STAND, **HANG), w(STAND, foot=[.71, -.7, 0], **HANG), STOOD, [.057, 1.0, 0]))
# With a barbell (or a Smith machine's bar) on the back: the same rise, the hands holding the bar.
M["calf-raise-barbell"] = planted(m(1.8, [], [{"kind": "barbellOnBack", "at": [-.06, .04, 0]}], cycle(
    w(STAND, **back_arms), w(STAND, foot=[.71, -.7, 0], **back_arms), STOOD, [.057, 1.0, 0])),
    feet=False, hand_target=on_back, elbow=on_back_elbow)

# Shrug — straight arms, the shoulders drawn up to the ears.
M["shrug"] = planted(m(1.8, [], [{"kind": "barbell"}], cycle(
    w(STAND, lift=[0, 0, 0]), w(STAND, lift=[.08, 0, 0]), STOOD, STOOD)), feet=False, elbow=(-.2, -1, .3),
    hand_target=lambda j, side, t: add(hanging(j), [0, 0, 1], side * .3))

# Seated: on a bench, thighs level, feet on the floor.
SEAT = {"thigh": [1, -.05, .12], "shin": [0, -1, 0], "foot": [1, -.1, 0]}
SEATED = [0, .52, 0]
seat_bench = {"kind": "bench", "at": [-.02, .42, 0], "size": [.5, .06, .36]}

# Preacher curl — the upper arms on a sloping pad, only the forearms move.
pc_low = w(SEAT, torso=[.3, 1, 0], neck=[.35, 1, 0], upperArm=[.85, -.5, .12], forearm=[.75, -.66, .1])
pc_top = w(pc_low, forearm=[.05, 1, .05])
M["preacher-curl"] = m(2.4, [], [seat_bench, {"kind": "barbell"}], cycle(pc_low, pc_top, SEATED, SEATED))
j0 = joints(M["preacher-curl"], 0)


# Concentration curl — seated, leaning over the knees, the elbows inside them.
cc = w(SEAT, thigh=[.75, -.05, .66], torso=[.35, .94, 0], neck=[.45, .9, 0], upperArm=[.3, -.95, -.25])
M["concentration-curl"] = m(2.2, [], [seat_bench, {"kind": "dumbbells", "grip": "neutral"}], cycle(
    w(cc, forearm=[.35, -.95, -.15]), w(cc, forearm=[.7, .7, -.1]), SEATED, SEATED))

# Overhead triceps extension — the elbows up by the head, the forearms lowered behind it.
ote = w(STAND, upperArm=[.12, 1, .12])
M["overhead-triceps-extension"] = m(2.4, [], NEUTRAL, cycle(w(ote, forearm=[.1, 1, .08]), w(ote, forearm=[-.55, -.83, .12]), STOOD, STOOD))

# Triceps kickback — hinged, the upper arms along the trunk, the forearms pushed back.
kb = w(HINGE, upperArm=[-.9, -.3, .15])
M["triceps-kickback"] = m(2.2, [], NEUTRAL, cycle(w(kb, forearm=[0, -1, .05]), w(kb, forearm=[-.95, -.25, .1]), [0, .86, 0], [0, .86, 0]))

# Pullover — lying on the bench, straight arms from over the chest to behind the head.
M["dumbbell-pullover"] = m(2.8, [], [bench, {"kind": "dumbbells"}], cycle(
    w(LYING_BENCH, upperArm=[.1, 1, .12], forearm=[.1, 1, .08]),
    w(LYING_BENCH, upperArm=[-1, -.08, .12], forearm=[-1, -.02, .08]), [.3, .56, 0], [.3, .56, 0]))

# Incline press — lying back on a bench raised 35°, pressed up from the upper chest.
INC = -35
inc_body = w(SEAT, torso=rot([-1, 0, 0], INC), neck=rot([-1, .12, 0], INC), thigh=[.95, -.2, .2], shin=[.05, -1, 0])
INC_P = [.15, .55, 0]
inc_top = w(inc_body, upperArm=rot([0, 1, .38], INC), forearm=rot([0, 1, .38], INC))
inc_low = w(inc_body, upperArm=rot([.3, -.45, .84], INC), forearm=rot([-.05, 1, .05], INC))
back = rot([0, -1, 0], INC)
incline_props = [
    {"kind": "bench", "at": [round(c, 3) for c in add(add(INC_P, rot([-1, 0, 0], INC), .3), back, .15)], "size": [.75, .07, .32], "angle": INC},
    {"kind": "bench", "at": [INC_P[0] + .06, INC_P[1] - .15, 0], "size": [.4, .07, .32]},
]
M["incline-bench-press"] = m(2.6, [], incline_props + [{"kind": "barbell"}], cycle(inc_top, inc_low, INC_P, INC_P))
M["incline-bench-press-dumbbell"] = m(2.6, [], incline_props + [{"kind": "dumbbells"}], cycle(
    w(inc_body, upperArm=rot([0, 1, .18], INC), forearm=rot([0, 1, .1], INC)),
    w(inc_body, upperArm=rot([.25, -.4, .88], INC), forearm=rot([0, 1, 0], INC)), INC_P, INC_P))

# Bench dip — hands on a bench behind, heels on the floor, the body lowered by the elbows.
bd_top = w(STAND, torso=[0, 1, 0], neck=[.1, 1, 0], upperArm=[-.45, -.9, .1], forearm=[-.45, -.9, .05],
           thigh=[.95, -.3, .05], shin=[.6, -.8, 0], foot=[.3, .95, 0])
bd_low = w(bd_top, torso=[.12, 1, 0])
M["bench-dip"] = planted(m(2.4, [], [{"kind": "bench", "at": [-.43, .44, 0], "size": [.4, .06, .6]}],
                           cycle(bd_top, bd_low, [0, .5, 0], [.0, .365, 0])), hands=True, elbow=(-1, .2, .3))

# Jumping jack — feet and hands apart and back, a hop between.
# Two hops: the arms swing the whole way round, the feet move only while the body is in the air.
JACK = 1.3
jack_y = bounding(JACK, [(.205, .985, .445, .925), (.855, .925, 1.095, .985)])
def jack_body(s):
    a = math.radians(8 + 142 * (1 - math.cos(2 * math.pi * s / JACK)) / 2)
    return [0, jack_y(s), 0], w(STAND, upperArm=[0, -math.cos(a), math.sin(a)], forearm=[0, -math.cos(a + .1), math.sin(a + .1)], foot=[.85, -.5, 0])
def jack_feet(s, hips):
    out = monotone([(0, [.12]), (.205, [.12]), (.445, [.4]), (.855, [.4]), (1.095, [.12]), (JACK, [.12])], s)[0]
    top = .985 if s < .205 or s > 1.095 else .925
    y = .165 + .85 * (jack_y(s) - top) if s <= .205 or .445 <= s <= .855 or s >= 1.095 else .165 + jack_y(s) - lerp([.985] * 3, [.925] * 3, (out - .12) / .28)[0]
    return {"L": [0, y, out], "R": [0, y, -out]}
M["jumping-jack"] = by_frame(JACK, [], jack_body, jack_feet, flights=[(.205, .445), (.855, 1.095)])

# Jump squat — down into the squat, up into the air, landing soft on the balls of the feet.
LEAVES, LANDS = 1.3, 101 / 60
jump_y = bounding(2.4, [(LEAVES, .975, LANDS, .975)], [(0, .902), (.15, .902), (.85, .52), (1.95, .74), (2.35, .902)])
def squat_at(y):
    """The bodyweight squat's trunk when the hips are at height `y`."""
    k = min(max((.9 - y) / .4, 0), 1)
    return {"torso": [.55 * k, 1 - .17 * k, 0], "neck": [.08 + .52 * k, 1 - .2 * k, 0]}
def spring_foot(s, y, leaves, lands, top):
    """The height of an ankle around a leap: flat, up on the toes as fast as the body leaves, hanging, down again."""
    v = G * (lands - leaves) / 2; roll = .2 / v
    if s < leaves: return ANKLE + .1 * max(1 - (leaves - s) / roll, 0) ** 2
    if s > lands: return ANKLE + .1 * max(1 - (s - lands) / roll, 0) ** 2
    return .165 + y - top
def jump_body(s):
    arms_ = monotone([(0, [80]), (.15, [80]), (.85, [100]), (1.28, [172]), (1.7, [172]), (2.3, [80]), (2.4, [80])], s)[0]
    a = math.radians(arms_); arm = [math.sin(a), -math.cos(a), .1]
    return [0, jump_y(s), 0], w(STAND, **squat_at(jump_y(s)), upperArm=arm, forearm=arm)
M["jump-squat"] = by_frame(2.4, [], jump_body, lambda s, hips: {k: [0, spring_foot(s, jump_y(s), LEAVES, LANDS, .975), z] for k, z in (("L", .125), ("R", -.125))},
                           over=lambda s: (MID_FOOT + .05 * min(max(1 - abs(s - LEAVES) / .3, 1 - abs(s - LANDS) / .3, float(LEAVES < s < LANDS), 0), 1), None, 1),
                           flights=[(LEAVES, LANDS)])

# V-up — from flat, arms overhead, to a V balanced on the hips.
vflat = w(on_back_floor, upperArm=[-1, .08, .15], forearm=[-1, .08, .1], **legs_low)
vtop = {"torso": [-.55, .83, 0], "neck": [-.4, .9, 0], "thigh": [.55, .83, .05], "shin": [.55, .83, 0], "foot": [.8, .6, 0],
        "upperArm": [.6, .8, .12], "forearm": [.7, .7, .06]}
M["v-up"] = m(2.4, [], [MAT], cycle(vflat, vtop, FP, FP), still=.5)

# Bicycle crunch — hands behind the head, the trunk curled, one knee in as the other leg goes long.
bc = w(floor_back, torso=[-.88, .47, 0], neck=[-.75, .66, 0])
knee_in = {"thigh": [.35, .93, .05], "shin": [.95, -.2, 0], "foot": [1, .1, 0]}
leg_out = {"thigh": [1, .28, .05], "shin": [1, .28, 0], "foot": [1, .4, 0]}
M["bicycle-crunch"] = m(1.6, [], [MAT], keyed(
    (0, FP, w(bc, **legs(knee_in, leg_out))), (.5, FP, w(bc, **legs(leg_out, knee_in))), (1, FP, w(bc, **legs(knee_in, leg_out)))))
M["bicycle-crunch"] = planted(M["bicycle-crunch"], feet=False, hand_target=by_the_ears, elbow=elbows_wide)

# Reverse crunch — on the back, knees bent, the hips curled off the floor.
# The pelvis rolls up off the mat, the shoulders stay on it, the hands press beside the hips.
rc_low = w(on_back_floor, thigh=[.1, 1, .05], shin=[1, 0, 0], foot=[1, .2, 0])
rc_top = w(on_back_floor, torso=[-.94, -.34, 0], thigh=[-.62, .78, .05], shin=[.8, .6, 0], foot=[1, .4, 0])
M["reverse-crunch"] = planted(m(2.2, [], [MAT], cycle(rc_low, rc_top, FP, FP)), feet=False, pin="chest",
                              hand_target=fixed([.04, .07, 0], .26), elbow=(0, .3, 1))

# Dead bug — on the back, arms up, knees at 90°: one arm and the other leg go long, in turn.
db_n = mirrored(w(on_back_floor, upperArm=[0, 1, .15], forearm=[0, 1, .12], thigh=[0, 1, .1], shin=[1, 0, 0], foot=[1, .3, 0]))
db_a = w(db_n, upperArm=[-1, .12, .15], forearm=[-1, .1, .12], thighR=[1, .12, -.05], shinR=[1, .12, 0], footR=[1, .3, 0])
db_b = w(db_n, upperArmR=[-1, .12, -.15], forearmR=[-1, .1, -.12], thigh=[1, .12, .05], shin=[1, .12, 0], foot=[1, .3, 0])
M["dead-bug"] = m(3.2, [], [MAT], keyed((0, FP, db_n), (.25, FP, db_a), (.5, FP, db_n), (.75, FP, db_b), (1, FP, db_n)), still=.25)

# Side plank — on the right forearm, the body one straight line, breathing.
sp = {"torso": [-.94, .33, 0], "neck": [-.94, .33, 0], "upperArm": [0, 1, .05], "forearm": [0, 1, 0],
      "upperArmR": [0, -1, .1], "forearmR": [-.15, 0, 1],
      "thigh": [.97, -.24, .02], "shin": [.97, -.24, 0], "foot": [0, 0, 1],
      "thighR": [.97, -.24, -.02], "shinR": [.97, -.24, 0], "footR": [0, 0, 1]}
M["side-plank"] = m(3.0, [], [{"kind": "mat", "at": [.1, .01, .1], "size": [1.8, .02, .7]}],
                    [(0, [0, .378, 0], sp), (.5, [0, .368, 0], sp), (1, [0, .378, 0], sp)], lateral=[0, 1, 0])

# Side bend — standing, a dumbbell in each hand, the trunk leaning to one side then the other.
# The arms stay along the trunk's sides: the hand on the bending side slides down the thigh.
def side_lean(z):
    return w(STAND, torso=[0, .96, z], neck=[0, .96, z], upperArm=[0, -.96, -z + .12], forearm=[0, -.96, -z + .1],
             upperArmR=[0, -.96, -z - .12], forearmR=[0, -.96, -z - .1])
bend_l, bend_r = side_lean(.28), side_lean(-.28)
M["side-bend"] = m(2.6, [], NEUTRAL, cycle(bend_l, bend_r, STOOD, STOOD))

# Lateral lunge — feet wide, the hips sit back over one bent leg, the other straight.
# Without a load the hands meet at the chest; a barbell rides on the back; a dumbbell or a kettlebell is
# held at the chest in both hands (« fente latérale avec haltère »).
wide = w(STAND, thigh=[0, -.94, .33], shin=[0, -.94, .33], **back_arms)
ll_keys = cycle(wide, w(wide, torso=[.45, .9, 0], neck=[.5, .87, 0]), [0, .87, 0], [-.15, .6, .22])
at_chest = lambda j, side, t=0: add(add(j["chest"], [.32, -.14, 0]), [0, 0, 1], side * .12)
M["lateral-lunge-barbell"] = planted(m(2.6, [], [{"kind": "barbellOnBack", "at": [-.06, .04, 0]}], ll_keys),
    hand_target=on_back, elbow=on_back_elbow)
M["lateral-lunge"] = planted(m(2.6, [], [], ll_keys), hand_target=at_chest, elbow=(.2, -1, .6))
M["lateral-lunge-dumbbell"] = planted(m(2.6, [], [{"kind": "dumbbells", "hand": "L"}], ll_keys),
    hand_target=at_chest, elbow=(.2, -1, .6))
M["lateral-lunge-kettlebell"] = planted(m(2.6, [], [{"kind": "kettlebell"}], ll_keys), hand_target=at_chest, elbow=(.2, -1, .6))

# Sumo squat — feet wide, toes out, a kettlebell hanging between the legs.
sumo = w(STAND, thigh=[0, -.94, .33], shin=[0, -.94, .33], foot=[.8, 0, .6])
M["sumo-squat"] = planted(m(2.8, [], [{"kind": "kettlebell"}], cycle(
    sumo, w(sumo, torso=[.25, .97, 0], neck=[.3, .95, 0]), [0, .87, 0], [-.05, .52, 0])), knee=(.7, 0, .7), elbow=(0, 0, 1),
    hand_target=lambda j, side, t: [j["chest"][0] + .2, j["chest"][1] - .48, side * .05])

# Step-up — the left foot on a box, the body driven up onto it, the right knee rising.
# The box stands under the left foot only, so the right leg passes beside it.
su_low = w(STAND, thigh=[.85, -.35, .04], shin=[0, -1, 0], thighR=[0, -1, -.04], shinR=[0, -1, 0], footR=[1, 0, 0], **HANG)
su_top = w(su_low, thighR=[.75, -.66, -.04], shinR=[0, -1, 0], footR=[1, -.3, 0])
def stepped(j, side, t):
    """The back foot leaves the floor straight up, then its knee rises in front of the hips."""
    k = beat(t); up = add(j["pelvis"], [.315, -.7, -.1])
    return bezier([-.02, ANKLE, -.1], [-.06, .42, -.1], up, k)
box = {"kind": "block", "at": [.4, .125, .12], "size": [.45, .25, .26]}
M["step-up"] = planted(m(2.6, [], NEUTRAL + [box], cycle(su_low, su_top, [0, .87, 0], [.36, 1.12, 0])), feet="L", knee=(1, 0, .1),
                       free_foot=stepped)

# Side leg raise — lying on the right side, legs long, the top leg lifted.
sl = {"torso": [-1, 0, 0], "neck": [-1, 0, 0], "upperArm": [.9, .1, .3], "forearm": [.9, .1, .2],
      "upperArmR": [-.3, .35, .9], "forearmR": [-.9, .1, .1],
      "thigh": [1, 0, .05], "shin": [1, 0, 0], "foot": [0, 0, 1], "thighR": [1, 0, .05], "shinR": [1, 0, 0], "footR": [0, 0, 1]}
M["side-leg-raise"] = m(2.2, [], [{"kind": "mat", "at": [0, .01, .15], "size": [1.6, .02, .8]}],
                        cycle(sl, w(sl, thigh=[.9, .43, 0], shin=[.9, .43, 0]), [0, .22, 0], [0, .22, 0]), lateral=[0, 1, 0])

# Back extension — on a 45° bench, the hips on the pad: the trunk lowered, then raised in line with the legs.
hx_legs = {"thigh": [-.707, -.707, .05], "shin": [-.707, -.707, 0], "foot": [.3, -.95, 0]}
hx_up = w(hx_legs, torso=[.707, .707, 0], neck=[.75, .66, 0], upperArm=[-.65, -.7, .2], forearm=[.5, .3, -.6])
hx_down = w(hx_legs, torso=[.62, -.78, 0], neck=[.55, -.83, 0], upperArm=[-.55, .8, .2], forearm=[.75, -.3, -.6])
HX = [0, .95, 0]
jh = joints(m(1, [], [], [(0, HX, hx_up)]), 0)
M["hyperextension"] = m(2.8, [], [box_along(jh["kneeL"], lerp(jh["kneeL"], jh["pelvis"], .75), .07, .4, .07, "bench"),
                                  {"kind": "block", "at": [round(jh["ankleL"][0] - .02, 3), round(jh["ankleL"][1] - .1, 3), 0], "size": [.3, .05, .45], "angle": 20}],
                        cycle(hx_up, hx_down, HX, HX))
def crossed(j, side, t=0):
    """Arms crossed on the chest, each hand near the other shoulder."""
    return on_trunk(j, [.2, -.12 - .05 * (side > 0), -side * .07])
def by_the_ribs(j, side, t=0):
    front, up, left = trunk_axes(j); return add(add([-c for c in up], front, .3), left, side * .6)
M["hyperextension"] = planted(M["hyperextension"], feet=False, hand_target=crossed, elbow=by_the_ribs)

# Cobra — prone, the hands under the shoulders, the chest lifted on straight arms.
prone_legs = {"thigh": [1, -.02, .06], "shin": [1, 0, 0], "foot": [1, -.2, 0]}
M["cobra"] = planted(m(3.6, [], [{"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .7]}], cycle(
    w(prone_legs, torso=[-1, .05, 0], neck=[-1, .1, 0], upperArm=[0, -1, .1], forearm=[0, -1, 0]),
    w(prone_legs, torso=[-.6, .8, 0], neck=[-.3, .95, 0], upperArm=[0, -1, .1], forearm=[0, -1, 0]), [0, .12, 0], [0, .12, 0], hold=.15)),
    feet=False, hand_target=fixed([-.38, .07, 0], .28), elbow=(1, 0, .3))

# Standing hamstring stretch — legs long, the hips pushed back, the trunk folded from the hips, the
# hands sliding from the knees down to the ankles (redone on the athlete's audit, 2026-11-30: the head
# hung by the feet with the arms thrown back).
fold = w(STAND, thigh=[.1, -1, .05], shin=[-.04, -1, 0], foot=[1, -.05, 0])
fold_low = w(fold, torso=[.99, -.08, 0], neck=[.97, -.2, 0])
def down_the_legs(j, side, t):
    """The hands slide down the front of the legs as the shoulders come lower."""
    y = j["shoulderL"][1] - .45; hip, knee, ankle = j["hipL"], j["kneeL"], j["ankleL"]
    a, b = (hip, knee) if y > knee[1] else (knee, ankle)
    return [a[0] + (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + .13, y, side * .17]
M["hamstring-stretch"] = planted(m(4.0, [], [], cycle(
    w(fold, torso=[.9, .35, 0], neck=[.92, .3, 0]), fold_low, [-.1, .86, 0], [-.14, .85, 0], hold=.15)),
    hand_target=down_the_legs,
    elbow=(0, .3, 1))

# Standing quad stretch — on the right leg, the left heel pulled to the seat by the left hand holding
# the foot (the athlete's audit, 2026-11-30: the hand hung free beside it).
# The left side faces the pictures' camera: the knee drawn a little out, so the hand on the foot shows.
qs = w(STAND, thigh=[-.12, -1, .14], shin=[-.3, .94, .16], foot=[-.8, .6, 0], upperArmR=[.6, .55, -.3], forearmR=[.7, .6, -.2],
       thighR=[0, -1, -.04], shinR=[0, -1, 0], footR=[1, 0, 0])
M["quad-stretch"] = planted(m(4.0, [], [], [(0, STOOD, qs), (.5, [0, .895, 0], w(qs, torso=[-.02, 1, 0], neck=[.08, 1, 0])), (1, STOOD, qs)]),
    feet="R", elbow=(-1, -.3, .4),
    hand_target=lambda j, side, t: add(j["ankleL"], [-.05, .02, .04]) if side == 1 else j["handR"])

# Calf stretch — hands on a wall, the back leg straight and its heel down, the front knee bent.
cs = w(STAND, torso=[.45, .89, 0], neck=[.5, .87, 0], upperArm=[1, .15, .12], forearm=[1, .2, .05],
       thigh=[.45, -.89, .05], shin=[-.1, -1, 0], thighR=[-.4, -.92, -.05], shinR=[-.4, -.92, 0], footR=[1, 0, 0])
wall = {"kind": "block", "at": [.86, .9, 0], "size": [.08, 1.8, .9]}
M["calf-stretch"] = m(4.0, [], [wall], [(0, [0, .86, 0], cs), (.5, [.03, .85, 0], cs), (1, [0, .86, 0], cs)])

# Standing side stretch — the left arm overhead, the trunk leaning right.
ss = w(STAND, upperArm=[0, .9, -.45], forearm=[0, .7, -.7], upperArmR=[0, -1, -.1], forearmR=[0, -1, -.05])
M["standing-side-stretch"] = m(4.0, [], [], cycle(w(ss, torso=[0, 1, -.08], neck=[0, 1, -.1]), w(ss, torso=[0, .95, -.32], neck=[0, .93, -.36]), STOOD, STOOD, hold=.15))

# Burpee — squat, hands down, feet back to a plank, back in, and a jump up.
# Written in seconds: the hands reach the floor, the feet hop back while the arms carry the body, a
# plank held, the feet hop in, and a real jump — its flight is the time gravity gives it.
BURPEE, B_UP, B_DOWN = 4.5, 3.25, 3.25 + 19 / 60
b_keys = [(0, [-.02, .902], [.02, 1]), (.12, [-.02, .902], [.02, 1]), (.5, [-.16, .66], [.66, .75]), (.92, [.1, .57], [1, 0]), (.98, [.1, .57], [1, 0]),
          (1.4, [.13, .45], [.94, .34]), (1.85, [.13, .45], [.94, .34]), (2.27, [.1, .57], [1, 0]), (2.36, [.1, .57], [1, 0]),
          (2.8, [-.12, .62], [.62, .78]), (3.23, [.02, .975], [.04, 1]), (3.6, [.02, .975], [.04, 1]), (3.87, [-.1, .78], [.32, .94]), (4.4, [-.02, .902], [.02, 1]), (BURPEE, [-.02, .902], [.02, 1])]
b_y = bounding(BURPEE, [(B_UP, .975, B_DOWN, .975)], [(2.8, .62), (3.85, .76), (4.4, .902)])
def b_body(s):
    p = monotone([(t, q) for t, q, _ in b_keys], s); tr = monotone([(t, q) for t, _, q in b_keys], s)
    y = b_y(s) if 2.8 < s < 4.4 else p[1]
    return [p[0], y, 0], w(STAND, torso=[tr[0], tr[1], 0], neck=[tr[0] * .95, tr[1] + .12, 0], foot=[1, 0, 0])
b_toes = [(0, [0, ANKLE]), (.4, [0, ANKLE]), (.85, [.05, .16]), (.98, [.05, .16]), (1.19, [-.31, .31]), (1.4, [-.655, .165]), (1.85, [-.655, .165]),
          (2.06, [-.31, .31]), (2.27, [.05, .16]), (2.36, [.05, .16]), (2.9, [0, ANKLE]), (BURPEE, [0, ANKLE])]
def b_feet(s, hips):
    x, y = monotone(b_toes, s)
    if s > 2.95: y = spring_foot(s, b_y(s), B_UP, B_DOWN, .975)
    out = {"L": [x, y, .125], "R": [x, y, -.125]}
    if not .98 < s < 2.27: return out
    return {k: unlocked(add(hips, [0, 0, 1], z), out[k], B_PLANK, .42) for k, z in (("L", HH), ("R", -HH))}
B_PLANK = math.dist([.13, .45, HH], [-.655, .165, .125])
def b_over(s):
    held_ = monotone([(0, [1]), (.35, [1]), (.8, [0]), (2.45, [0]), (2.95, [1]), (BURPEE, [1])], s)[0]
    return MID_FOOT + .05 * min(max(1 - abs(s - B_UP) / .3, 1 - abs(s - B_DOWN) / .3, float(B_UP < s < B_DOWN), 0), 1), None, held_
B_HANDS = [(0, lambda j: add(j["chest"], [.06, -.53, 0])), (.6, lambda j: add(j["chest"], [.3, -.4, 0])), (.82, lambda j: [.58, .25, 0]), (1.0, lambda j: [.6, .07, 0]), (2.27, lambda j: [.6, .07, 0]), (2.45, lambda j: [.54, .2, 0]),
           (2.7, lambda j: add(j["chest"], [.26, -.32, 0])), (3.0, lambda j: add(j["chest"], [.46, .08, 0])), (3.32, lambda j: add(j["chest"], [.1, .52, 0])), (3.54, lambda j: add(j["chest"], [.1, .52, 0])),
           (3.88, lambda j: add(j["chest"], [.46, -.05, 0])), (4.36, lambda j: add(j["chest"], [.06, -.53, 0])), (BURPEE, lambda j: add(j["chest"], [.06, -.53, 0]))]
M["burpee"] = by_frame(BURPEE, [{"kind": "mat", "at": [-.05, .01, 0], "size": [1.8, .02, .7]}], b_body, b_feet, over=b_over, flights=[(B_UP, B_DOWN)], still=.35)
M["burpee"] = planted(M["burpee"], feet=False, elbow=(-.3, 0, 1),
    hand_target=lambda j, side, t: add(monotone([(q, f(j)) for q, f in B_HANDS], t * BURPEE), [0, 0, 1], side * .22))

# ---- cable station and machines (2026-11-28) ---------------------------------------------------
def path(a, b, half):
    """Both hands from `a` to `b` and back with the repetition, `half` out to each side."""
    return lambda j, side, t: add(lerp(a, b, beat(t)), [0, 0, 1], side * half)

def body_relative(fa, fb, half):
    """As `path`, the two points given from the joints: a handle that follows the body."""
    return lambda j, side, t: add(lerp(fa(j), fb(j), beat(t)), [0, 0, 1], side * half)

UPRIGHT_SEAT = w(SEAT, torso=[-.08, 1, 0], neck=[0, 1, 0])
machine_seat = {"kind": "bench", "at": [.03, .42, 0], "size": [.45, .07, .42]}
machine_back = {"kind": "block", "at": [-.2, .85, 0], "size": [.07, .62, .42], "angle": -6}

# Lat pulldown — seated, thighs under the pad, the bar pulled from overhead to the collarbones.
M["lat-pulldown"] = planted(m(2.6, [], [
    machine_seat, {"kind": "block", "at": [.4, .64, 0], "size": [.14, .08, .5]},
    {"kind": "cable", "at": [.12, 2.3, 0], "grip": "bar"}], cycle(
    w(SEAT, torso=[-.12, 1, 0], neck=[-.05, 1, 0]), w(SEAT, torso=[-.2, .98, 0], neck=[-.1, 1, 0]), SEATED, SEATED)),
    feet=False, elbow=(-.3, -1, .9), hand_target=path([.12, 1.46, 0], [.2, 1.08, 0], .32))

# Seated cable row — on a low seat, feet on the plate, the handle pulled to the belly.
row_legs = {"thigh": [1, .05, .08], "shin": [.9, -.45, 0], "foot": [.3, .95, 0]}
M["seated-cable-row"] = planted(m(2.6, [], [
    {"kind": "block", "at": [-.05, .1, 0], "size": [.5, .2, .36]},
    {"kind": "block", "at": [.88, .2, 0], "size": [.04, .32, .5]},
    {"kind": "cable", "at": [.95, .32, 0], "grip": "bar"}], cycle(
    w(row_legs, torso=[.35, .94, 0], neck=[.4, .92, 0]), w(row_legs, torso=[-.08, 1, 0], neck=[0, 1, 0]), [0, .3, 0], [0, .3, 0])),
    feet=False, elbow=(-1, -.2, .3), hand_target=path([.68, .62, 0], [.3, .68, 0], .08))

# Cable curl — the barbell curl, the bar on a low pulley in front.
M["cable-curl"] = variant("barbell-curl", [{"kind": "cable", "at": [.45, .1, 0], "grip": "bar"}])

# Face pull — standing, the rope at head height, pulled apart to the face, elbows high.
M["face-pull"] = planted(m(2.4, [], [{"kind": "cable", "at": [1.15, 1.6, 0]}], cycle(
    w(STAND, torso=[-.06, 1, 0]), w(STAND, torso=[-.1, 1, 0]), STOOD, STOOD)),
    feet=False, elbow=(0, .3, 1), hand_target=lambda j, side, t: lerp([.48, 1.45, side * .1], [.14, 1.55, side * .28], beat(t)))

# Triceps pushdown — the elbows at the sides, the bar pushed from the chest to the thighs.
pd = w(STAND, torso=[.12, 1, 0], neck=[.15, 1, 0], upperArm=[0, -1, .06])
M["triceps-pushdown"] = m(2.2, [], [{"kind": "cable", "at": [.45, 2.1, 0], "grip": "bar"}], cycle(
    w(pd, forearm=[.84, .54, .02]), w(pd, forearm=[.18, -1, .01]), STOOD, STOOD))

# Cable crunch — kneeling, the rope held by the head, the trunk curled down toward the knees.
kneel = {"thigh": [0, -1, .08], "shin": [-1, -.05, 0], "foot": [-1, 0, 0]}
M["cable-crunch"] = planted(m(2.4, [], [MAT, {"kind": "cable", "at": [.8, 2.0, 0]}], cycle(
    w(kneel, torso=[.15, .99, 0], neck=[.2, .98, 0]), w(kneel, torso=[.85, -.4, 0], neck=[.8, -.6, 0], thigh=[.12, -1, .08]), [0, .49, 0], [-.05, .49, 0])),
    feet=False, pin="kneeL", elbow=(1, -.3, .5), hand_target=lambda j, side, t: add(j["head"], [.12, -.04, side * .12]))

# Cable crossover — two high pulleys, the hands brought down and together in front of the hips.
# The hands go from wide and high to together in front of the hips.
M["cable-crossover"] = planted(m(2.6, [], [{"kind": "cable", "at": [-.05, 2.05, .95]}], cycle(
    w(STAND, torso=[.22, .97, 0], neck=[.25, .97, 0]), w(STAND, torso=[.28, .96, 0], neck=[.3, .95, 0]), STOOD, STOOD)), feet=False, elbow=(-.35, -.1, 1),
    hand_target=lambda j, side, t: add(bezier(add(j["chest"], [.12, .1, 0]), add(j["chest"], [.4, .05, 0]), add(j["chest"], [.4, -.34, 0]), beat(t)), [0, 0, 1], side * (.49 - .43 * beat(t))))

# Cable lateral raise — the dumbbell raise, a low cable to each hand.
M["cable-lateral-raise"] = variant("lateral-raise", [{"kind": "cable", "at": [0, .1, .25]}])

# ---- machines ---------------------------------------------------------------------------------
# Leg press — reclined on the sled, the platform pushed along a 45° line from the chest to straight legs.
LP = [0, .5, 0]
lp_body = {"torso": [-.75, .66, 0], "neck": [-.6, .8, 0], "upperArm": [.2, -.98, .1], "forearm": [1, 0, .02],
           "thigh": [.3, .95, .12], "shin": [.95, -.3, 0], "foot": [-.66, .75, 0]}
press_line = norm([.72, .69, 0])
def press_feet(j, side, t):
    reach = .5 + .32 * beat(t)
    return add(add(LP, press_line, reach), [0, 0, 1], side * .14)
jl = joints(m(1, [], [], [(0, LP, lp_body)]), 0)
M["leg-press"] = planted(m(2.8, [], [
    box_along(jl["pelvis"], jl["chest"], .07, .45, .08, "block"),
    {"kind": "block", "at": [.05, .38, 0], "size": [.42, .07, .45], "angle": 10},
    {"kind": "footplate", "at": [.03, .03, 0], "size": [.5, .04, .6], "angle": -46}],
    [(0, LP, lp_body), (.5, LP, lp_body), (1, LP, lp_body)]), feet=False, hands=True,
    foot_target=press_feet, knee=(-.5, 1, .2))

# Lying leg curl — prone on the bench, the pad behind the ankles curled up to the seat.
lc = {"torso": [-1, .03, 0], "neck": [-1, .15, 0], "upperArm": [.1, -1, .25], "forearm": [-.2, -1, 0], "thigh": [1, -.04, .06], "foot": [1, -.2, 0]}
M["leg-curl"] = m(2.4, [], [{"kind": "bench", "at": [-.05, .5, 0], "size": [1.3, .07, .36]},
                            {"kind": "footplate", "at": [-.06, .07, 0], "size": [.1, .1, .5]}], cycle(
    w(lc, shin=[1, 0, 0]), w(lc, shin=[-.3, .95, 0], foot=[-.4, .9, 0]), [0, .62, 0], [0, .62, 0]))

# Leg extension — seated against the back pad, the shins lifted from hanging to level.
le = w(UPRIGHT_SEAT, thigh=[1, .02, .12], upperArm=[.1, -1, .25], forearm=[.6, -.8, .05])
M["leg-extension"] = m(2.4, [], [machine_seat, machine_back, {"kind": "footplate", "at": [.08, .02, 0], "size": [.1, .1, .5]}], cycle(
    w(le, shin=[-.34, -.94, 0], foot=[1, -.3, 0]), w(le, shin=[1, .08, 0], foot=[.1, 1, 0]), SEATED, SEATED))

# Chest press — seated upright, the handles pushed forward from beside the chest.
M["chest-press-machine"] = m(2.4, [], [machine_seat, machine_back], cycle(
    w(UPRIGHT_SEAT, upperArm=[-.45, -.2, .87], forearm=[1, 0, .02]), w(UPRIGHT_SEAT, upperArm=[1, 0, .2], forearm=[1, 0, .05]), SEATED, SEATED))

# Shoulder press — seated upright, the handles pressed from the shoulders to overhead.
M["shoulder-press-machine"] = m(2.4, [], [machine_seat, machine_back], cycle(
    w(UPRIGHT_SEAT, upperArm=[.1, -.6, .8], forearm=[0, 1, 0]), w(UPRIGHT_SEAT, upperArm=[0, 1, .35], forearm=[0, 1, .1]), SEATED, SEATED))

# Hip abduction — seated, the knees pushed apart against the pads, and back.
M["hip-abduction-machine"] = m(2.2, [], [machine_seat, machine_back], cycle(
    w(UPRIGHT_SEAT, upperArm=[.1, -1, .3], forearm=[.7, -.7, 0], thigh=[1, -.03, .08], shin=[.36, -1, 0]),
    w(UPRIGHT_SEAT, upperArm=[.1, -1, .3], forearm=[.7, -.7, 0], thigh=[.85, -.03, .55], shin=[.3, -1, .2]), SEATED, SEATED))

# ---- a bar is rigid: the hands ride it, it does not slide in them (the athlete's remark, 2026-11-28) ---
def bar_path(start, end, bulge=(0, 0, 0)):
    """A bar from `start` (t=0) to `end` (the repetition's middle) and back, bowed by `bulge`."""
    ctrl = add(lerp(start, end, .5), list(bulge))
    return lambda j, t: bezier(start, ctrl, end, beat(t))

# Bench press: from straight arms over the shoulders to the lower chest, in a slight J.
jb = joints(M["bench-press"], 0)
sh = lerp(jb["shoulderL"], jb["shoulderR"], .5)
held("bench-press", bar_path([sh[0] + .02, sh[1] + .505, 0], [sh[0] + .16, sh[1] + .15, 0], (.04, 0, 0)), .4, (.2, -1, .8))

# Incline press: the same, the bar from over the shoulders to the upper chest.
ji = joints(M["incline-bench-press"], 0)
si = lerp(ji["shoulderL"], ji["shoulderR"], .5); front = rot([0, 1, 0], INC); down_body = rot([1, 0, 0], INC)
held("incline-bench-press", bar_path(add(si, [0, 1, 0], .47), add(add(si, front, .15), down_body, .06), (.03, 0, 0)), .4, (.2, -1, .8))

# Overhead press: from the collarbones up past the face — the bar goes round the chin — to overhead.
def press_path(j, t):
    c = j["chest"]
    return bezier([c[0] + .17, c[1] + .03, 0], [c[0] + .27, c[1] + .3, 0], [c[0] + .02, c[1] + .535, 0], beat(t))
held("overhead-press", press_path, .3, (.6, -1, .6))

# Preacher curl: the forearms turn about the elbows resting on the pad.
jp = joints(M["preacher-curl"], 0)
ep = lerp(jp["elbowL"], jp["elbowR"], .5)
def preacher_path(j, t):
    a = math.atan2(-.66, .75) + (math.atan2(1, .05) - math.atan2(-.66, .75)) * beat(t)
    return add(ep, [math.cos(a) * .27, math.sin(a) * .27, 0])
held("preacher-curl", preacher_path, abs(jp["elbowL"][2]), (0, -1, .2))
# The pad under the upper arms as solved, from mid-arm to just short of the elbows.
jq = joints(M["preacher-curl"], 0)
M["preacher-curl"]["props"].append(box_along(lerp(jq["shoulderL"], jq["elbowL"], .35), lerp(jq["shoulderL"], jq["elbowL"], .92), .06, .55, .075))

# ---- the rest of the catalog (2026-11-28): wrists, balls, wheel, Olympic lifts, gymnastics, cardio --
def ball_at(c, d=.65): return {"kind": "ball", "at": [round(c[0], 3), round(c[1], 3), round(c[2], 3)], "size": [d, d, d]}
def feet_ball(d=.55): return {"kind": "ball", "grip": "feet", "at": [0, round(-(d / 2 + .07), 3), 0], "size": [d, d, d]}

# Wrist curl — seated, forearms along the thighs, only the hands curl the bar up and down.
wc = w(SEAT, torso=[.6, .8, 0], neck=[.65, .76, 0], upperArm=[-.18, -.98, -.12], forearm=[1, -.08, 0])
M["wrist-curl"] = m(1.8, [], [seat_bench, {"kind": "barbell"}], cycle(w(wc, hand=[.35, -.94, 0]), w(wc, hand=[.3, .95, 0]), SEATED, SEATED))
M["wrist-curl-dumbbell"] = variant("wrist-curl", [seat_bench, {"kind": "dumbbells"}])

# On a gym ball. Seated: hips on the ball's top, feet on the floor.
BALL_SEAT = [0, .63, 0]
ball_seat = w(SEAT, torso=[.05, 1, 0], neck=[.1, 1, 0], thigh=[.9, -.36, .12], shin=[-.05, -1, 0])
M["ball-seated-curl"] = m(2.2, [], [ball_at([-.03, .275, 0], .55), {"kind": "dumbbells", "grip": "neutral"}], cycle(
    w(ball_seat, upperArm=[0, -1, .15], forearm=[.75, -.3, .1]), w(ball_seat, upperArm=[.05, -1, .15], forearm=[.5, 1, .02]), BALL_SEAT, BALL_SEAT))

# Lying with the upper back on the ball, hips up, feet on the floor: the bench's work, the bench a ball.
BRIDGE_P = [.28, .7, 0]
ball_bridge = {"torso": [-1, .02, 0], "neck": [-1, .15, 0], "thigh": [.8, -.6, .12], "shin": [0, -1, 0], "foot": [1, -.1, 0]}
def on_ball(name, props):
    """A lying-on-bench movement redone on the ball: same arms, the bridge's legs and hips."""
    out = json.loads(json.dumps(M[name])); out["props"] = [ball_at([-.22, .325, 0])] + props; out["linear"] = False
    keys = []
    for k in [k for k in M[name]["keys"] if k["t"] in (0, .1, .5, .6, 1)] or M[name]["keys"]:
        d = {s_: v for s_, v in k["d"].items() if s_.rstrip("R") in ("upperArm", "forearm", "hand")}
        keys.append({"t": k["t"], "p": BRIDGE_P, "d": w(ball_bridge, **d)})
    out["keys"] = keys
    return out
M["ball-dumbbell-press"] = on_ball("bench-press-dumbbell", [{"kind": "dumbbells"}])
M["ball-dumbbell-fly"] = on_ball("dumbbell-fly", [{"kind": "dumbbells"}])
M["ball-pullover"] = on_ball("dumbbell-pullover", [{"kind": "dumbbells"}])

# Crunch on the ball — the back arched over it, feet on the floor, the trunk curled up.
ball_back = {"neck": [-1, .1, 0], "upperArm": [-.5, .3, .8], "forearm": [-.2, .3, -.9], "thigh": [.82, -.57, .12], "shin": [-.05, -1, 0], "foot": [1, -.1, 0]}
M["ball-crunch"] = m(2.2, [], [ball_at([0, .325, 0])], cycle(
    w(ball_back, torso=[-1, 0, 0], neck=[-1, .05, 0]), w(ball_back, torso=[-.75, .66, 0], neck=[-.6, .8, 0]), [.2, .72, 0], [.2, .72, 0]))

# Back extension on the ball — hips on it, feet behind on the floor, the trunk lowered over it and raised.
be_legs = {"thigh": [-.74, -.67, .06], "shin": [-.74, -.67, 0], "foot": [.65, -.75, 0], "upperArm": [-.3, -.95, .25], "forearm": [.5, .3, -.8]}
M["ball-back-extension"] = m(2.6, [], [ball_at([.08, .275, 0], .55)], cycle(
    w(be_legs, torso=[1, .1, 0], neck=[1, .2, 0]), w(be_legs, torso=[.85, -.25, 0], neck=[.75, -.45, 0]), [-.1, .72, 0], [-.1, .72, 0]))

# Pull-in on the ball — a plank on the hands, shins on the ball, the knees drawn in rolling it.
pi_plank = {"torso": [-.97, -.2, 0], "neck": [-.95, -.1, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .05], "foot": [.3, -.95, 0]}
def on_the_ball(straight_, bent_, y):
    """Ankles on a ball that rolls: how far they are from the hips follows the knees, eased from one angle to the other."""
    def target(j, side, t):
        a = math.radians(straight_ + (bent_ - straight_) * beat(t)); reach_ = 2 * L["thigh"] * math.cos(a / 2)
        return [j["pelvis"][0] + math.sqrt(max(reach_ ** 2 - (j["pelvis"][1] - y) ** 2, .0)), y, side * .1]
    return target
pull_in_feet = on_the_ball(12, 112, .63)
M["ball-pull-in"] = planted(m(2.4, [], [feet_ball()], cycle(
    w(pi_plank, thigh=[1, -.05, .05], shin=[1, 0, 0]), w(pi_plank, torso=[-.9, -.42, 0], thigh=[-.2, -.97, .05], shin=[1, 0, 0]), [0, .725, 0], [.03, .84, 0])),
    feet=False, hands=True, foot_target=pull_in_feet, knee=(-1, -1, .1), elbow=(.3, .2, 1))

# Hamstring curl on the ball — on the back, heels on the ball, hips up, the ball curled in.
hc = {"torso": [-.96, -.28, 0], "neck": [-1, .1, 0], "upperArm": [1, -.05, .3], "forearm": [1, 0, .1], "foot": [.3, .95, 0]}
curl_feet = on_the_ball(12, 95, .62)
M["ball-leg-curl"] = planted(m(2.4, [], [feet_ball()], cycle(
    w(hc, thigh=[.98, .2, .05], shin=[.98, .2, 0]), w(hc, torso=[-.9, -.44, 0], thigh=[.6, .8, .05], shin=[.6, -.8, 0]), [0, .44, 0], [0, .6, 0])),
    feet=False, pin="chest", foot_target=curl_feet, knee=(0, 1, .1))

# Push-up with the hands on a ball (a gym ball, a Bosu or a medicine ball): an incline push-up.
ib_top = {"torso": [-.794, .608, 0], "neck": [-.75, .66, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .05],
          "thigh": [.794, -.608, .04], "shin": [.794, -.608, 0], "foot": [-.5, -.85, 0]}
ib_low = w(ib_top, torso=[-.91, .414, 0], neck=[-.88, .47, 0], thigh=[.91, -.414, .04], shin=[.91, -.414, 0])
M["push-up-on-ball"] = planted(m(2.2, [], [ball_at([-.44, .2, 0], .4)], cycle(ib_top, ib_low, [0, .676, 0], [-.097, .513, 0])),
                               feet=False, pin="ankleL", hand_target=fixed([-.44, .45, 0], .14), elbow=(.8, -.3, 1))

def on_the_ball_sides(j, side):
    """A hand on its side of the medicine ball the two carry, a hand's thickness off its .12 m radius."""
    return add(lerp(j["handL"], j["handR"], .5), [0, 0, 1], side * .165)

# Medicine ball slam — the ball overhead, then thrown down hard in front of the feet.
slam_top = w(STAND, torso=[-.08, 1, 0], upperArm=[.15, .99, .1], forearm=[.15, .99, .05])
slam_low = w(STAND, torso=[.75, .66, 0], neck=[.8, .6, 0], thigh=[.55, -.83, .1], shin=[-.25, -.97, 0], upperArm=[.55, -.83, .1], forearm=[.5, -.86, .05])
M["medicine-ball-slam"] = planted(m(1.8, [], [{"kind": "medicineBall", "at": [.08, 0, 0]}], cycle(slam_top, slam_low, STOOD, [-.12, .72, 0], hold=.05)), elbow=(0, .3, 1),
                                  hand_target=lambda j, side, t: on_the_ball_sides(j, side))

# Medicine ball chest pass — the ball at the chest, pushed straight out and caught back.
cp = w(STAND, thigh=[.12, -.99, .1], shin=[-.1, -1, 0])
M["medicine-ball-chest-pass"] = planted(m(1.6, [], [{"kind": "medicineBall", "at": [.08, 0, 0]}], cycle(
    w(cp, upperArm=[-.2, -.5, .84], forearm=[1, .15, -.3]), w(cp, upperArm=[1, .05, .12], forearm=[1, .05, .02]), [-.02, .89, 0], [-.02, .89, 0], hold=.05)),
    elbow=(-.3, -.4, 1), hand_target=lambda j, side, t: on_the_ball_sides(j, side))

# Ab wheel rollout — kneeling, the wheel under the shoulders, rolled out until the body is long.
wheel_kneel = {"neck": [.9, .4, 0], "shin": [-1, 0, 0], "foot": [-1, .2, 0]}
M["ab-wheel-rollout"] = planted(m(2.8, [], [{"kind": "wheel"}, {"kind": "mat", "at": [.3, .01, 0], "size": [1.6, .02, .6]}], cycle(
    w(wheel_kneel, torso=[.92, .4, 0], thigh=[0, -1, .05]), w(wheel_kneel, torso=[1, .05, 0], neck=[1, .15, 0], thigh=[-.83, -.55, .05]), [0, .5, 0], [.35, .3, 0])),
    feet=False, pin="kneeL", elbow=(-1, 0, .2),
    # Straight arms, the wheel on the floor: how far it has rolled follows from where the shoulders are.
    hand_target=lambda j, side, t: [j["shoulderL"][0] + math.sqrt(max(.535 ** 2 - (j["shoulderL"][1] - .17) ** 2 - .06 ** 2, 0)), .17, side * .14])

# Olympic lifts: the bar rides the hands from the floor or the hang to the shoulders or overhead.
def rack(j): return add(j["chest"], on_front)
def overhead(j): return add(j["chest"], [.02, .535, 0])
def past_face(j): return add(j["chest"], [.27, .3, 0])  # the bar goes round the chin
def staged(points, half=.3):
    """A bar path through stages: [(t, f(joints)), …], one curve through them all; the hands `half` out."""
    def target(j, side, t):
        return add(monotone([(t0, f0(j)) for t0, f0 in points], t), [0, 0, 1], side * half)
    return target
front_rack = {"upperArm": [.9, -.25, .25], "forearm": [-.9, .35, -.15]}
tall = w(STAND, foot=[.85, -.5, 0])
catch_rack = w(SQ_LOW, torso=[.25, .97, 0], neck=[.3, .95, 0], thigh=[.8, -.55, .2], shin=[-.3, -.95, 0], **front_rack)
def lifting_elbow(points):
    """Out to the sides while the arms hang and pull, forward under the bar once it is on the shoulders."""
    target = staged(points)
    def elbow(j, side, t):
        k = min(max((target(j, 1, t)[1] - j["chest"][1] + .5) / .5, 0), 1); k = k * k * (3 - 2 * k)
        out = lerp([-.25, -.1, 1], [.45, -.2, 1], k); return [out[0], out[1], side]
    return elbow
CLEAN_PATH = [(0, hanging), (.25, hanging), (.42, rack), (.6, rack), (.8, hanging), (1, hanging)]
M["power-clean"] = planted(m(4.0, [], [{"kind": "barbell"}], keyed(
    (0, [-.05, .6, 0], dl_floor), (.25, [.05, .95, 0], tall), (.42, [-.1, .72, 0], catch_rack), (.6, [0, .9, 0], w(STAND, **front_rack)),
    (.8, [0, .9, 0], w(STAND, upperArm=[0, -1, .1], forearm=[0, -1, .04])), (1, [-.05, .6, 0], dl_floor))),
    hand_target=staged(CLEAN_PATH), elbow=lifting_elbow(CLEAN_PATH))
M["push-jerk"] = planted(m(2.6, [], [{"kind": "barbell"}], keyed(
    (0, STOOD, w(STAND, **front_rack)), (.15, [-.04, .82, 0], w(STAND, thigh=[.35, -.94, .1], shin=[-.25, -.97, 0], **front_rack)),
    (.35, [0, .93, 0], tall), (.5, [-.04, .84, 0], w(STAND, thigh=[.3, -.95, .1], shin=[-.2, -.98, 0])), (.65, STOOD, STAND), (1, STOOD, w(STAND, **front_rack)))),
    hand_target=staged([(0, rack), (.13, rack), (.25, past_face), (.37, overhead), (.65, overhead), (.82, past_face), (1, rack)]), elbow=(.35, -.1, 1))
M["thruster"] = planted(m(2.8, [], [{"kind": "barbell"}], keyed(
    (0, STOOD, w(STAND, **front_rack)), (.3, [-.2, .5, 0], w(SQ_LOW, torso=[.3, .95, 0], neck=[.3, .95, 0], **front_rack)),
    (.55, STOOD, STAND), (.7, STOOD, STAND), (1, STOOD, w(STAND, **front_rack)))),
    hand_target=staged([(0, rack), (.3, rack), (.45, rack), (.53, past_face), (.62, overhead), (.75, overhead), (.88, past_face), (1, rack)]), elbow=(.35, -.1, 1))
SNATCH_PATH = [(0, hanging), (.19, hanging), (.33, past_face), (.45, overhead), (.62, overhead), (.72, past_face), (.86, hanging), (1, hanging)]
M["snatch"] = planted(m(4.4, [], [{"kind": "barbell"}], keyed(
    (0, [-.05, .6, 0], dl_floor), (.25, [.05, .95, 0], tall), (.42, [-.15, .6, 0], w(SQ_LOW, torso=[.3, .95, 0], neck=[.3, .95, 0])),
    (.56, STOOD, STAND), (.78, STOOD, STAND), (1, [-.05, .6, 0], dl_floor))),
    hand_target=staged(SNATCH_PATH), elbow=(-.05, 0, 1))
for lift in ("push-jerk", "thruster"):
    M[lift + "-dumbbell"] = variant(lift, [{"kind": "dumbbells"}])

# Gymnastics holds and skills.
HS = {"torso": [0, -1, 0], "neck": [0, -1, 0], "upperArm": [0, -1, .12], "forearm": [0, -1, .05],
      "thigh": [0, 1, .04], "shin": [0, 1, 0], "foot": [.3, .95, 0]}
M["handstand"] = planted(m(3.0, [], [MAT], [(0, [0, 1.12, 0], HS), (.5, [.01, 1.12, 0], w(HS, thigh=[.03, 1, .04])), (1, [0, 1.12, 0], HS)]),
                         feet=False, hands=True, elbow=(-.3, 0, 1))
M["handstand-push-up"] = planted(m(2.6, [], [MAT], cycle(HS, w(HS, torso=[.1, -1, 0]), [0, 1.1, 0], [.02, .85, 0])),
                                 feet=False, hand_target=fixed([0, .1, 0], .25), elbow=(-.3, 0, 1))
PL = {"torso": [-1, .02, 0], "neck": [-1, .2, 0], "thigh": [1, 0, .05], "shin": [1, 0, 0], "foot": [1, -.1, 0]}
M["planche"] = planted(m(3.0, [], [MAT], [(0, [0, .40, 0], PL), (.5, [0, .405, 0], PL), (1, [0, .40, 0], PL)]),
                       feet=False, hand_target=fixed([-.08, .07, 0], .22), elbow=(1, 0, .3))
FL = {"torso": [-1, 0, 0], "neck": [-1, .1, 0], "thigh": [1, 0, .03], "shin": [1, 0, 0], "foot": [1, .2, 0]}
M["front-lever"] = planted(m(3.2, [], [{"kind": "pullUpBar", "at": BAR}], cycle(
    w(hang, thigh=[.1, -1, .05], shin=[0, -1, 0]), FL, [0, 1.02, 0], [.42, 1.55, 0], hold=.15)),
    feet=False, hand_target=fixed(BAR, .3), elbow=(0, -1, 1))
M["muscle-up"] = planted(m(3.6, [], [{"kind": "pullUpBar", "at": BAR}], keyed(
    (0, [0, 1.02, 0], hang), (.3, [-.12, 1.39, 0], w(hang, torso=[-.2, 1, 0], neck=[0, 1, 0], thigh=[.3, -1, .05])),
    (.45, [-.3, 1.8, 0], w(hang, torso=[.35, .94, 0], neck=[.5, .87, 0], thigh=[-.1, -1, .05])),
    (.62, [-.17, 2.08, 0], w(hang, torso=[.15, 1, 0], thigh=[-.05, -1, .05])), (.75, [-.17, 2.08, 0], w(hang, torso=[.15, 1, 0], thigh=[-.05, -1, .05])),
    (.88, [-.12, 1.39, 0], w(hang, torso=[-.2, 1, 0], neck=[0, 1, 0], thigh=[.3, -1, .05])),
    (1, [0, 1.02, 0], hang))), feet=False, hand_target=fixed(BAR, .3), elbow=(-.3, -1, .8))
FLAG = {"torso": [-1, .05, 0], "neck": [-1, .05, 0], "upperArm": [-.55, .83, 0], "forearm": [-.55, .83, 0],
        "upperArmR": [-.6, -.8, 0], "forearmR": [-.6, -.8, 0], "thigh": [1, 0, .04], "shin": [1, 0, 0], "foot": [1, 0, 0],
        "thighR": [1, 0, -.04], "shinR": [1, 0, 0], "footR": [1, 0, 0]}
M["human-flag"] = m(3.0, [], [{"kind": "pole", "at": [-.8, 0, 0], "size": [.06, 2.4, .06]}],
                    [(0, [.0, 1.25, 0], FLAG), (.5, [.0, 1.27, 0], FLAG), (1, [.0, 1.25, 0], FLAG)], lateral=[0, 1, 0])
climb = w(hang, thigh=[.6, -.8, .05], shin=[-.3, -.95, 0])
M["rope-climb"] = m(2.4, [], [{"kind": "pole", "at": [.02, 0, 0], "size": [.04, 3.2, .04]}], keyed(
    (0, [-.1, 1.0, 0], w(climb, upperArm=[.1, 1, .1], forearm=[.05, 1, -.3], upperArmR=[.1, .6, -.8], forearmR=[.1, .9, .4])),
    (.5, [-.1, 1.2, 0], w(climb, upperArmR=[.1, 1, -.1], forearmR=[.05, 1, .3], upperArm=[.1, .6, .8], forearm=[.1, .9, -.4])),
    (1, [-.1, 1.0, 0], w(climb, upperArm=[.1, 1, .1], forearm=[.05, 1, -.3], upperArmR=[.1, .6, -.8], forearmR=[.1, .9, .4]))))

# Cardio. Running in place: one knee driven up, the opposite arm forward, a little bounce.
stance = {"thigh": [-.05, -1, .04], "shin": [-.15, -.99, 0], "foot": [1, -.1, 0]}
arm_fwd = {"upperArm": [.6, -.8, .1], "forearm": [.75, .66, 0]}
arm_back = {"upperArm": [-.5, -.86, .1], "forearm": [.3, -.3, -.2]}
def arms_swung(forward):
    """Opposite arms: `forward` is 1 when the right arm is ahead, -1 when the left is."""
    k = (1 + forward) / 2
    out = {n: arc(arm_fwd[n], arm_back[n], k) for n in arm_fwd}
    out.update({n + "R": (lambda v: [v[0], v[1], -v[2]])(arc(arm_back[n], arm_fwd[n], k)) for n in arm_fwd})
    return out
# Each foot is on the floor a third of the time, under the hips, near the middle line; both are off it
# between two steps.
RUN = .96
run_y = bounding(RUN, [(.175, .95, .305, .95), (.655, .95, .785, .95)])
def on_the_ball_of_the_foot(s): return .14 + run_y(s) - .95
run_foot = looped([(.655, [0, .14]), (.82, [-.06, .31]), (.98, [.12, .39]), (1.265, [0, .14])], RUN, .55)
def run_feet(s, hips):
    out = {}
    for side, late, z in (("L", 0, .05), ("R", RUN / 2, -.05)):
        q = (s + late) % RUN; x, y = run_foot(q)
        out[side] = [x, on_the_ball_of_the_foot(s) if .305 <= q <= .655 else y, z]
    return out
M["run"] = by_frame(RUN, [], lambda s: ([0, run_y(s), 0], w(STAND, torso=[.1, 1, 0], neck=[.15, 1, 0], **arms_swung(math.cos(2 * math.pi * s / RUN)))),
                    run_feet, over=lambda s: (.09, None, 1), flights=[(.175, .305), (.655, .785)], still=0)
# Jump rope: small hops on the balls of the feet, the hands turning by the hips, twice a second.
rope_y = bounding(.5, [(.13, .98, .37, .98)])
def rope_body(s):
    a = 2 * math.pi * s / .5
    return [0, rope_y(s), 0], w(STAND, upperArm=[.1, -1, .35], forearm=[.75, -.05 + .12 * math.sin(a), .55 + .12 * math.cos(a)], foot=[.8, -.6, 0])
def rope_feet(s, hips):
    y = .165 + (rope_y(s) - .98) * (1 if .13 < s < .37 else .72)
    return {"L": [0, y, .1], "R": [0, y, -.1]}
M["jump-rope"] = by_frame(.5, [], rope_body, rope_feet, over=lambda s: (.13, None, 1), flights=[(.13, .37)])
# Skater: a bound from one leg to the other, the free leg crossing behind. The foot lands well outside
# the body, which is what stops it and sends it back.
SKATE = 1.6
skate_y = bounding(SKATE, [(.225, .875, .575, .875), (1.025, .875, 1.375, .875)])
def skate_z(s):
    v = .44 / .35; q = s % SKATE
    if q > SKATE - .225: q -= SKATE
    if q <= .225: return hermite(-.225, .22, v, .225, .22, -v, q) if q > -.225 else .22
    if q < .575: return .22 - v * (q - .225)
    if q <= 1.025: return -hermite(.575, .22, v, 1.025, .22, -v, q)
    return -.22 + v * (q - 1.025)
skate_foot = looped([(.225, [0, .115, .56]), (.52, [-.26, .32, .12]), (.8, [-.42, .26, -.32]), (1.08, [-.26, .32, .12]), (1.375, [0, .115, .56])], SKATE, 1.1)
def skate_feet(s, hips):
    out = {}
    for side, late, sg in (("L", 0, 1), ("R", SKATE / 2, -1)):
        q = (s + late) % SKATE; q = q - SKATE if q > 1.375 else q
        if -.225 <= q <= .225: x, z = 0, .56; y = ANKLE + .05 * max(1 - min(q + .225, .225 - q) / .09, 0) ** 2
        else: x, y, z = skate_foot(q)
        out[side] = [x, y, sg * z]
    return out
def skate_body(s):
    k = math.cos(2 * math.pi * s / SKATE); low = (.875 - min(skate_y(s), .875)) / .19
    return [0, skate_y(s), skate_z(s)], w(STAND, torso=[.36 + .16 * low, .9, 0], neck=[.42 + .14 * low, .88, 0], **arms_swung(k))
M["skater"] = by_frame(SKATE, [], skate_body, skate_feet, over=lambda s: (.06, None, 1), flights=[(.225, .575), (1.025, 1.375)], still=0)

# Stationary bike: seated, hands on the bars, the feet turning the pedals.
BIKE_P = [-.1, .95, 0]
bike = w(STAND, torso=[.55, .83, 0], neck=[.65, .76, 0], foot=[1, -.15, 0])
def pedal(j, side, t):
    a = 2 * math.pi * t + (0 if side > 0 else math.pi)
    return [.25 + .17 * math.cos(a), .38 + .17 * math.sin(a), side * .12]
M["stationary-bike"] = planted(m(1.2, [], [
    {"kind": "block", "at": [-.12, .84, 0], "size": [.28, .06, .2]}, {"kind": "block", "at": [-.12, .45, 0], "size": [.06, .72, .06]},
    {"kind": "block", "at": [.3, .4, 0], "size": [.9, .06, .1], "angle": 25}, {"kind": "block", "at": [.64, .99, 0], "size": [.06, .06, .5]},
    {"kind": "block", "at": [.25, .35, 0], "size": [.1, .1, .1]}],
    [(0, BIKE_P, bike), (.5, BIKE_P, bike), (1, BIKE_P, bike)]), feet=False, foot_target=pedal, knee=(1, .3, .1),
    hand_target=fixed([.6, 1.08, 0], .22), elbow=(-.3, -1, .4))
M["stationary-bike"]["linear"] = True
# Battling ropes: a half squat, the arms whipping up and down in turn.
br = w(STAND, torso=[.35, .94, 0], neck=[.4, .92, 0], thigh=[.5, -.86, .12], shin=[-.25, -.97, 0])
br_a = w(br, upperArm=[.7, -.2, .15], forearm=[.9, .45, 0], upperArmR=[.6, -.8, -.15], forearmR=[.95, -.3, 0])
br_b = w(br, upperArmR=[.7, -.2, -.15], forearmR=[.9, .45, 0], upperArm=[.6, -.8, .15], forearm=[.95, -.3, 0])
M["battling-ropes"] = m(.8, [], [{"kind": "band", "grip": "rope", "at": [2.4, .2, 0]}], keyed(
    (0, [-.12, .78, 0], br_a), (.5, [-.12, .78, 0], br_b), (1, [-.12, .78, 0], br_a)), still=0)
# Ski erg: the handles pulled from overhead down past the hips, hinging.
M["ski-erg"] = planted(m(1.8, [], [{"kind": "cable", "at": [.55, 2.2, .25]}], cycle(
    w(STAND, torso=[.05, 1, 0]), w(STAND, torso=[.75, .66, 0], neck=[.8, .6, 0], thigh=[.35, -.94, .08], shin=[-.2, -.98, 0]), STOOD, [-.15, .82, 0])),
    elbow=(-.4, -.6, 1), hand_target=lambda j, side, t: add(bezier(add(j["chest"], [.25, .45, 0]), add(j["chest"], [.62, -.1, 0]), add(j["pelvis"], [.16, .0, 0]), beat(t)), [0, 0, 1], side * .25))
# Sledgehammer: overhead, swung down onto a tyre in front.
M["sledgehammer"] = planted(m(1.8, [], [{"kind": "medicineBall", "at": [.15, .1, 0]}, {"kind": "block", "at": [.85, .12, 0], "size": [.6, .24, .7]}], cycle(
    w(STAND, torso=[-.1, 1, 0]), w(STAND, torso=[.65, .76, 0], neck=[.7, .7, 0], thigh=[.4, -.92, .1], shin=[-.2, -.98, 0]), STOOD, [-.1, .8, 0], hold=.05)),
    elbow=(0, -.4, 1), hand_target=lambda j, side, t: add(bezier(add(j["chest"], [.12, .48, 0]), add(j["chest"], [.6, .25, 0]), add(j["chest"], [.4, -.3, 0]), beat(t)), [0, 0, 1], side * .04))
# Bear crawl in place: on hands and toes, knees off the floor, opposite hand and foot stepping in turn.
# The knees stay a hand above the floor; the weight goes over the hand and the foot that stay.
bear = w(STAND, torso=[-.997, .08, 0], neck=[-.95, .25, 0], upperArm=[0, -1, .1], forearm=[0, -1, .05])
BEAR = 1.6
def rise(s, late, length, height):
    """A step on the spot: up from the floor and down on it at rest, `height` at the top."""
    q = (s - late) % BEAR / length
    return height * math.sin(math.pi * q) ** 2 if q < 1 else 0
def bear_feet(s, hips):
    return {side: [.33, .18 + rise(s, late, .5, .09), z] for side, late, z in (("R", .15, -.1), ("L", .95, .1))}
M["bear-crawl"] = by_frame(BEAR, [MAT], lambda s: ([0, .575, .05 * -math.sin(2 * math.pi * s / BEAR)], bear), bear_feet, knee=(-1, -1, .1), toes=-1)
M["bear-crawl"] = planted(M["bear-crawl"], feet=False, elbow=(.3, 0, 1),
    hand_target=lambda j, side, t: [-.5, .075 + rise(t * BEAR, .15 if side > 0 else .95, .5, .09), side * .2])
# Walking in place with dumbbells (a farmer's walk): one foot always down, the hips passing over it.
WALK = 1.2
walk_foot = looped([(-.27, [0, ANKLE]), (0, [.13, .24]), (.27, [0, ANKLE])], WALK)
def walk_feet(s, hips):
    out = {}
    for side, late, z in (("L", 0, .06), ("R", WALK / 2, -.06)):
        q = (s + late + .27) % WALK - .27; x, y = walk_foot(q) if q < .27 else (0, ANKLE); out[side] = [x, y, z]
    return out
M["farmers-walk"] = by_frame(WALK, NEUTRAL, lambda s: ([0, .888, -.045 * math.cos(2 * math.pi * s / WALK)], w(STAND, **HANG)), walk_feet,
                             over=lambda s: (MID_FOOT, None, 1), still=0)

# Shoulder rotation: the elbow at the side, the forearm turned out from across the belly.
M["external-rotation"] = m(2.2, [], NEUTRAL, cycle(
    w(STAND, upperArm=[0, -1, .08], forearm=[.7, 0, -.7]), w(STAND, upperArm=[0, -1, .08], forearm=[.6, 0, .8]), STOOD, STOOD))
# Woodchop: both hands on one handle, from high on one side down across the body to the other hip.
M["woodchop"] = planted(m(2.2, [], [{"kind": "cable", "at": [.1, 2.0, .7], "grip": "bar"}], cycle(
    w(STAND, torso=[0, .98, .2], thigh=[0, -.95, .3], shin=[0, -.95, .3]), w(STAND, torso=[.35, .92, -.18], thigh=[0, -.95, .3], shin=[0, -.95, .3]), [0, .87, 0], [-.05, .82, 0])),
    elbow=(0, -.5, 1), hand_target=lambda j, side, t: add(lerp([.3, 1.65, .12], [.4, .95, -.12], beat(t)), [0, 0, 1], side * .05))
# Pallof press: side-on to the cable, the handle pressed out from the chest and held against the pull.
M["pallof-press"] = planted(m(2.4, [], [{"kind": "cable", "at": [.35, 1.3, 1.1], "grip": "bar"}], cycle(
    w(STAND, thigh=[0, -.95, .3], shin=[0, -.95, .3]), w(STAND, thigh=[0, -.95, .3], shin=[0, -.95, .3]), [0, .87, 0], [0, .87, 0])),
    elbow=(0, -1, .3), hand_target=lambda j, side, t: add(lerp([.2, 1.25, 0], [.45, 1.25, 0], beat(t)), [0, 0, 1], side * .04))
# Windmill: a kettlebell locked overhead in one hand, the hips pushed out, the other hand reaching down the leg.
# The weight stays over its shoulder on a straight vertical arm: the trunk turns and tips under it.
wm_top = w(STAND, twist=[0, 0, 0], thigh=[0, -.98, .2], shin=[0, -.98, .2])
wm_low = w(wm_top, torso=[.42, .68, -.6], neck=[.42, .72, -.55], twist=[-.5, 0, 0])
M["windmill"] = planted(m(3.0, [], [{"kind": "kettlebell", "hand": "L"}], cycle(wm_top, wm_low, [0, .885, 0], [-.05, .87, .08])), elbow=(0, -.2, 1),
    hand_target=lambda j, side, t: add(j["shoulderL"], [0, .54, .03]) if side > 0 else add(j["shoulderR"], [.05, -.53, -.03]))

# Stretches and holds still missing.
M["neck-stretch"] = m(4.0, [], [], cycle(
    w(STAND, neck=[0, 1, -.1], upperArm=[0, -1, .1], forearm=[0, -1, .05]), w(STAND, neck=[0, .8, -.6], upperArm=[0, -1, .1], forearm=[0, -1, .05]), STOOD, STOOD, hold=.15))
M["chest-stretch"] = m(4.0, [], [], cycle(
    w(STAND, upperArm=[-.3, -.2, .93], forearm=[-.4, -.3, .87]), w(STAND, torso=[.08, 1, 0], upperArm=[-.6, -.1, .8], forearm=[-.7, -.2, .7]), STOOD, STOOD, hold=.15))
M["triceps-stretch"] = m(4.0, [], [], cycle(
    w(STAND, upperArm=[-.1, 1, .15], forearm=[-.5, -.9, -.3], upperArmR=[.2, .7, -.7], forearmR=[-.2, .6, .78]),
    w(STAND, upperArm=[-.15, 1, .05], forearm=[-.5, -.9, -.35], upperArmR=[.2, .75, -.65], forearmR=[-.25, .6, .76]), STOOD, STOOD, hold=.15))
M["cross-body-stretch"] = planted(m(4.0, [], [], cycle(
    w(STAND, upperArm=[.75, -.05, -.6], forearm=[.68, 0, -.73], upperArmR=[.5, -.6, .4], forearmR=[.5, .7, .5]),
    w(STAND, upperArm=[.68, -.05, -.7], forearm=[.6, 0, -.8], upperArmR=[.55, -.55, .4], forearmR=[.45, .75, .45]), STOOD, STOOD, hold=.15)),
    feet=False, arms="R", elbow=(.2, -1, -.1), hand_target=lambda j, side, t: add(lerp(j["shoulderL"], j["elbowL"], .85), [.12, -.02, 0]))
lt = {"torso": [-1, 0, 0], "neck": [-1, .1, 0], "upperArm": [0, 0, 1], "forearm": [0, 0, 1], "upperArmR": [0, 0, -1], "forearmR": [0, 0, -1],
      "thigh": [.3, .95, -.3], "shin": [.95, -.3, -.2], "foot": [1, 0, 0], "thighR": [1, 0, -.05], "shinR": [1, 0, 0], "footR": [.3, .95, 0]}
M["lying-twist"] = m(4.0, [], [MAT], [(0, FP, lt), (.5, FP, w(lt, thigh=[.3, .8, -.55])), (1, FP, lt)])
M["knees-to-chest"] = m(3.6, [], [MAT], cycle(
    w(on_back_floor, thigh=[-.6, .8, .1], shin=[1, .2, 0], upperArm=[.6, .8, .2], forearm=[.8, -.2, -.3]),
    w(on_back_floor, thigh=[-.78, .62, .1], shin=[.95, .3, 0], upperArm=[.5, .86, .2], forearm=[.7, -.3, -.4]), FP, FP, hold=.15))
# The hands hold the shins just under the knees and draw them in.
M["knees-to-chest"] = planted(M["knees-to-chest"], feet=False, elbow=(0, -.2, 1), hand_target=lambda j, side, t:
    add(lerp(j["kneeL" if side > 0 else "kneeR"], j["ankleL" if side > 0 else "ankleR"], .12), [0, .1, side * .03]))
M["butterfly-stretch"] = m(4.0, [], [MAT], cycle(
    w({"torso": [.15, 1, 0], "neck": [.2, 1, 0], "upperArm": [.4, -.9, .2], "forearm": [.6, -.6, -.4]}, thigh=[.6, .22, .8], shin=[.6, -.32, -.8], foot=[1, 0, 0]),
    w({"torso": [.5, .87, 0], "neck": [.6, .8, 0], "upperArm": [.6, -.8, .15], "forearm": [.6, -.6, -.4]}, thigh=[.55, .1, .84], shin=[.6, -.2, -.8], foot=[1, 0, 0]),
    [0, .12, 0], [0, .12, 0], hold=.15))
# The soles stay together where they are, the knees sink toward the floor.
M["butterfly-stretch"] = planted(M["butterfly-stretch"], feet=False, foot_target=lambda j, side, t: [.49, .08, side * .09],
                                 knee=lambda j, side, t: [0, .32 - .17 * beat(t, .15), side])
# An isometric hold: both feet stay down, only the arms breathe.
M["wall-sit"] = m(3.0, [], [{"kind": "block", "at": [-.2, .9, 0], "size": [.06, 1.8, .9]}], cycle(
    w(STAND, torso=[0, 1, 0], thigh=[1, 0, .1], shin=[0, -1, 0], upperArm=[0, -1, .2], forearm=[.3, -.95, .1]),
    w(STAND, torso=[0, 1, 0], thigh=[1, 0, .1], shin=[0, -1, 0], upperArm=[0, -1, .2], forearm=[.34, -.94, .1]),
    [-.1, .48, 0], [-.1, .48, 0]))
M["pistol-squat"] = planted(m(3.0, [], [], cycle(
    w(STAND, thighR=[.35, -.94, -.04], shinR=[.35, -.94, 0], upperArm=[1, 0, .1], forearm=[1, 0, .05]),
    w(STAND, torso=[.5, .87, 0], neck=[.55, .83, 0], thigh=[.9, -.1, .1], shin=[-.45, -.9, 0], thighR=[1, -.06, -.04], shinR=[1, -.03, 0], upperArm=[1, .1, .1], forearm=[1, .1, .05]),
    STOOD, [-.25, .48, 0])), feet="L", knee=(1, 0, .1))
guard = {"upperArm": [.3, -.9, .3], "forearm": [.4, .9, -.2]}
M["shadow-boxing"] = m(1.4, [], [], keyed(
    (0, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], **guard)),
    (.25, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], upperArm=[1, .05, -.05], forearm=[1, .05, -.1])),
    (.5, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], **guard)),
    (.75, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], **guard, upperArmR=[1, .05, .05], forearmR=[1, .05, .1])),
    (1, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], **guard))), still=.25)
M["reverse-plank"] = planted(m(3.0, [], [MAT], cycle(
    {"torso": [-.915, .403, 0], "neck": [-.9, .45, 0], "upperArm": [0, -1, .15], "forearm": [0, -1, .05], "thigh": [.915, -.403, .05], "shin": [.915, -.403, 0], "foot": [.4, .92, 0]},
    {"torso": [-.915, .403, 0], "neck": [-.9, .45, 0], "upperArm": [0, -1, .15], "forearm": [0, -1, .05], "thigh": [.915, -.403, .05], "shin": [.915, -.403, 0], "foot": [.4, .92, 0]},
    [0, .414, 0], [0, .419, 0])), feet=False, hands=True, elbow=(-1, 0, .3))

# ---- standing hip extension: bent forward a little, one leg driven straight back -------------------
she = w(STAND, torso=[.35, .94, 0], neck=[.4, .92, 0], upperArm=[.25, -.97, .15], forearm=[.3, -.95, .1],
        thighR=[0, -1, -.04], shinR=[0, -1, 0], footR=[1, 0, 0])
M["standing-hip-extension"] = m(2.2, [], [], cycle(
    w(she, thigh=[.1, -1, .04], shin=[-.05, -1, 0], foot=[1, -.1, 0]),
    w(she, thigh=[-.6, -.8, .04], shin=[-.62, -.78, 0], foot=[.6, -.8, 0]), [0, .88, 0], [0, .88, 0]))
# The foot leaves the floor before it goes back.
M["standing-hip-extension"] = planted(M["standing-hip-extension"], feet="R", knee=(1, 0, .1),
    free_foot=lambda j, side, t: unlocked(j["hipL"], bezier([-.03, .125, .1], [-.12, .2, .1], add(j["pelvis"], [-.51, -.66, .13]), beat(t)), .839, .6))

# ---- the catalog: the hand-picked ids, then the coverage rules; then each exercise's own equipment ---
from exercise_coverage import catalog as rule_catalog, load as load_catalog
# ---- against a wall, and the band held between the hands (the athlete's remarks, 2026-11-29) --------
# Band pull-apart (« oiseau avec élastique ») — standing, the arms straight ahead at shoulder height,
# the band pulled apart until the arms make a T. The band runs from one hand to the other.
M["band-pull-apart"] = m(2.4, [], [{"kind": "band", "grip": "hands"}], cycle(
    w(STAND, upperArm=[1, 0, .12], forearm=[1, 0, .1]), w(STAND, upperArm=[.4, 0, .92], forearm=[.4, 0, .92]), STOOD, STOOD))

# Chest stretch at a wall — side on to it, the right forearm up the wall (the side away from the
# camera, so the wall does not hide the body), the body stepping past it.
side_wall = {"kind": "block", "at": [0, .9, -.53], "size": [.9, 1.8, .06]}
on_wall = [0, 1.67, -.47]
csw = w(STAND, upperArmR=[0, 0, -1], forearmR=[0, 1, 0])
M["chest-stretch-wall"] = planted(m(4.0, [], [side_wall], cycle(csw, w(csw, torso=[.08, 1, .05]), STOOD, [.1, .9, 0], hold=.15)),
    elbow=(0, -.3, 1), knee=(1, 0, .1),
    hand_target=lambda j, side, t: on_wall if side == -1 else add(j["shoulderL"], [0, -.55, .03]))

def leaning(deg):
    """The whole body one straight line from the ankles, leaning `deg` toward a wall in front."""
    a = math.radians(deg); s_, c_ = math.sin(a), math.cos(a)
    body = w(STAND, torso=[s_, c_, 0], neck=[s_, c_, 0], thigh=[-s_, -c_, .02], shin=[-s_, -c_, 0], foot=[1, 0, 0])
    return body, [round(.835 * s_, 4), round(ANKLE + .835 * c_, 4), 0]

# Wall push-up — hands on the wall at chest height, the straight body lowered toward it.
front_wall = {"kind": "block", "at": [1.0, .9, 0], "size": [.08, 1.8, .9]}
(wp_top, wp_pt), (wp_low, wp_pl) = leaning(20), leaning(29)
M["wall-push-up"] = planted(m(2.4, [], [front_wall], cycle(wp_top, wp_low, wp_pt, wp_pl)),
    feet=False, elbow=(-.2, -.3, 1), hand_target=fixed([.94, 1.25, 0], .26))

# High knees against a wall (« marche contre un mur ») — leaning on the wall, arms long, one knee
# then the other driven up under the hips.
far_wall = {"kind": "block", "at": [1.19, .9, 0], "size": [.08, 1.8, .9]}
wm_body, wm_p = leaning(35)
MARCH = 2.4
ground, high = [0, .15], [wm_p[0] + .38, wm_p[1] - .5]
march_foot = looped([(-.59, ground), (-.295, [.42, .4]), (0, high), (.295, [.42, .42]), (.59, ground)], MARCH)
MARCH_P = [wm_p[0], wm_p[1] + .075]
def march_feet(s, hips):
    out = {}
    for side, late, z in (("L", 0, .1), ("R", MARCH / 2, -.1)):
        q = (s + late + .59) % MARCH - .59; x, y = march_foot(q) if q < .59 else ground
        hip = add(hips, [0, 0, 1], math.copysign(HH, z)); out[side] = unlocked(hip, [x, y, z], math.dist(MARCH_P, ground), .42)
    return out
# On the ball of the foot that stays, the body one line from it; the other knee comes up under the hips.
M["wall-march"] = planted(by_frame(MARCH, [far_wall], lambda s: (MARCH_P + [0], wm_body), march_feet, still=0),
    feet=False, elbow=(-.2, -.3, 1), hand_target=fixed([1.14, 1.3, 0], .2))

# ---- the athlete's own exercises the audit found undrawn or drawn as something else (2026-11-30) ----
FLOOR = {"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .7]}

# Half-kneeling hip flexor stretch (« étirement du psoas ») — the right knee down, the left foot ahead;
# the pelvis glides forward, the trunk tall, until the front of the right hip stretches.
hf = w(STAND, thigh=[.97, -.1, .04], shin=[0, -1, 0], thighR=[-.1, -1, -.04], shinR=[-1, -.08, 0], footR=[-1, 0, 0],
       upperArm=[.1, -1, .25], forearm=[.7, -.2, -.7])
M["hip-flexor-stretch"] = planted(m(4.0, [], [FLOOR], cycle(hf, w(hf, torso=[-.06, 1, 0], neck=[0, 1, 0]), [0, .5, 0], [.12, .47, 0], hold=.15)),
    knee=(1, 0, .1))

# Bird dog — on all fours, the left arm and the right leg reached long, then the other pair.
on_fours = dict(quad, upperArmR=[0, -1, -.05], forearmR=[0, -1, 0], thighR=[0, -1, -.05], shinR=[1, -.05, 0], footR=[1, 0, 0])
reach_left = w(on_fours, torso=[-.978, .2, 0], upperArm=[-1, .08, .05], forearm=[-1, .08, 0], thighR=[1, .06, -.04], shinR=[1, .06, 0], footR=[.2, -.98, 0])
reach_right = w(on_fours, torso=[-.978, .2, 0], upperArmR=[-1, .08, -.05], forearmR=[-1, .08, 0], thigh=[1, .06, .04], shin=[1, .06, 0], foot=[.2, -.98, 0])
QP, QP_UP = [.25, .499, 0], [.25, .515, 0]  # the hips rise a little as a knee leaves the floor
M["bird-dog"] = m(4.4, [], [FLOOR], keyed((0, QP, on_fours), (.2, QP_UP, reach_left), (.35, QP_UP, reach_left), (.5, QP, on_fours),
                                          (.7, QP_UP, reach_right), (.85, QP_UP, reach_right), (1, QP, on_fours)), still=.3)
def reached(t, up):
    """How far a limb is from the floor to its reach: 0, up from t = `up` over .2, held, and back."""
    return monotone([(up, [0]), (up + .2, [1]), (up + .32, [1]), (up + .5, [0])], t)[0] if up <= t <= up + .5 else 0
def dog_hand(j, side, t):
    """The hand leaves the floor straight up before it reaches ahead."""
    k = reached(t, 0 if side > 0 else .5); sh_ = j["shoulderL" if side > 0 else "shoulderR"]
    return bezier([sh_[0], .07, side * .2], [sh_[0] - .1, .42, side * .22], add(sh_, [-.545, .04, side * .01]), k)
def dog_foot(j, side, t):
    k = reached(t, .5 if side > 0 else 0); hip = j["hipL" if side > 0 else "hipR"]
    return bezier([hip[0] + .42, .075, side * .1], [hip[0] + .5, .3, side * .1], add(hip, [.836, .04, side * .02]), k)
M["bird-dog"] = planted(M["bird-dog"], feet=False, foot_target=dog_foot, knee=(-.7, -1, .05), hand_target=dog_hand, elbow=(.4, -.3, 1))

# Quadruped hip extension — on all fours, the left leg driven back straight, level with the trunk.
M["quadruped-hip-extension"] = planted(m(2.6, [], [FLOOR], cycle(on_fours, w(on_fours, torso=[-.978, .2, 0]), QP, QP_UP)), feet=False, knee=(-.7, -1, .05), hands=True, elbow=(.3, 0, 1),
    foot_target=lambda j, side, t: bezier([.67, .075, side * .1], [.75, .3, side * .1], [1.083, .575, side * .11], beat(t) if side > 0 else 0))

# Thoracic rotation, the « open book » — on the side, knees bent and stacked, both arms ahead. The top arm
# draws a half circle over the body until it opens behind: the chest turns to the sky, the eyes follow the
# hand, the hips and the knees do not move. Seen from the front, the chest opens towards who looks (docs/adr/0114).
def opened_book(i, n=60):
    t = i / n
    def smooth(r): r = min(max(r, 0), 1); return r * r * (3 - 2 * r)
    u = smooth((t - .05) / .43) if t < .55 else 1 - smooth((t - .57) / .41)
    arm = math.radians(-20 + 186 * u)      # 0: straight ahead, 90: to the sky, 180: behind
    turned = math.radians(-8 + 57 * smooth((u - .12) / .88))
    look = math.radians(-6 + 100 * smooth((u - .08) / .92))
    reach_ = [-.12 * math.sin(math.pi * u), math.sin(arm), math.cos(arm)]
    return t, [0, .2, 0], dict(torso=[-1, .02, 0], neck=[-1, .02, 0], twist=[turned, 0, 0], gaze=[0, math.sin(look), math.cos(look)],
        upperArm=reach_, forearm=reach_, hand=reach_, upperArmR=[0, .25, 1], forearmR=[0, .25, 1], handR=[0, .25, 1],
        thigh=[.06, -.2, 1], shin=[1, -.06, .05], foot=[.35, 0, .94], thighR=[.06, -.02, 1], shinR=[1, 0, .05], footR=[.35, 0, .94])
M["thoracic-rotation"] = m(7.0, [], [{"kind": "mat", "at": [-.05, .01, .15], "size": [1.7, .02, 1.0]}, {"kind": "block", "at": [-.76, .06, .03], "size": [.26, .1, .4]}],
                           [opened_book(i) for i in range(61)], still=.52, lateral=[0, 1, 0])

# Single-leg glute bridge — the right leg held long in line with the left thigh while the hips rise.
M["single-leg-glute-bridge"] = planted(m(2.4, ["thigh"], [{"kind": "mat", "at": [0, .01, 0], "size": [1.7, .02, .6]}], cycle(
    w(gb_low, thighR=[.62, .785, -.05], shinR=[.95, .3, 0], footR=[1, .1, 0]),
    w(gb_top, thighR=[.95, .32, -.05], shinR=[.95, .32, 0], footR=[1, .2, 0]), [0, .12, 0], [-.05, .38, 0])), feet="L", pin="chest", hands=True, elbow=(0, .3, 1))

# Seated hamstring stretch — sitting on the floor, legs long, the trunk folding over them, hands to the shins.
sh_up = {"torso": [-.15, .99, 0], "neck": [-.1, 1, 0], "upperArm": [.45, -.88, .15], "forearm": [.8, -.55, .05],
         "thigh": [1, -.06, .05], "shin": [1, -.06, 0], "foot": [0, 1, 0]}
sh_fold = w(sh_up, torso=[.46, .89, 0], neck=[.6, .8, 0], upperArm=[.86, -.5, .1], forearm=[.93, -.36, .04])
M["seated-hamstring-stretch"] = m(4.0, [], [FLOOR], cycle(sh_up, sh_fold, [0, .12, 0], [0, .12, 0], hold=.15))

# Bulgarian split squat with dumbbells hanging, or a barbell on the back.
# The dumbbells hang a hand's width out from the hips, clear of the thighs that pass between them.
M["bulgarian-split-squat-dumbbell"] = planted(dict(json.loads(json.dumps(M["bulgarian-split-squat"])),
    props=M["bulgarian-split-squat"]["props"] + NEUTRAL), elbow=(0, 0, 1),
    hand_target=lambda j, side, t: [j["pelvis"][0], j["pelvis"][1] - .02, side * .36])
M["bulgarian-split-squat-barbell"] = planted(dict(json.loads(json.dumps(M["bulgarian-split-squat"])),
    props=M["bulgarian-split-squat"]["props"] + [{"kind": "barbellOnBack", "at": [-.06, .04, 0]}]), hand_target=on_back, elbow=on_back_elbow)

# Overhead lunge (« fente marchée avec haltère au-dessus de la tête ») — one dumbbell held overhead in both hands.
M["overhead-lunge-dumbbell"] = planted(m(2.6, ["thigh"], [{"kind": "dumbbells", "hand": "L", "grip": "neutral"}],
    cycle(split_top, split_low, [0, .8, 0], [0, .58, 0])), elbow=(0, -.2, 1), at=REAR,
    hand_target=lambda j, side, t: add(add(j["chest"], [.03, .5, 0]), [0, 0, 1], side * .07))

# Seated hip internal rotation against a band — sitting on a box, the left shin swung outward from the
# knee, the band tied low on the inside pulling the ankle back in.
seat = {"kind": "block", "at": [-.05, .2, 0], "size": [.45, .4, .5]}
hir = w(STAND, thigh=[1, 0, .05], shin=[0, -1, 0], foot=[1, 0, 0], upperArm=[.35, -.93, .1], forearm=[.95, -.2, 0])
M["hip-internal-rotation-band"] = m(2.4, [], [seat, {"kind": "band", "grip": "ankle", "at": [.47, .08, -.25]}], cycle(
    w(hir, thigh=[1, .08, .05]), w(hir, thigh=[1, .08, .05], shin=[0, -.82, .57], foot=[.8, -.1, .55]), [0, .52, 0], [0, .52, 0]))

# Band shoulder dislocates (« circumduction des épaules avec élastique ») — standing, the band held wide,
# the straight arms carried from the thighs over the head to behind the back and back again.
sd_front = w(STAND, upperArm=[.45, -.72, .53], forearm=[.45, -.72, .53])
sd_up = w(STAND, upperArm=[.05, .85, .53], forearm=[.05, .85, .53])
sd_back = w(STAND, upperArm=[-.5, -.68, .53], forearm=[-.5, -.68, .53])
M["shoulder-dislocate-band"] = m(4.0, [], [{"kind": "band", "grip": "hands"}], keyed(
    (0, STOOD, sd_front), (.25, STOOD, sd_up), (.5, STOOD, sd_back), (.75, STOOD, sd_up), (1, STOOD, sd_front)), still=.25)

# Without a load: a good morning with the hands behind the head, a step-up with nothing in the hands.
M["good-morning-bodyweight"] = dict(json.loads(json.dumps(M["good-morning"])), props=[])
M["step-up-bodyweight"] = dict(json.loads(json.dumps(M["step-up"])), props=[p_ for p_ in M["step-up"]["props"] if p_["kind"] != "dumbbells"])

# ---- the audit's leftovers (the athlete's audit, 2026-11-30) ------------------------------------
# L-sit (« L-sit », « équerre ») — on parallettes, the hands planted beside the hips, arms locked, the
# legs long and level; held, breathing.
# Parallettes: a handle under each hand (`dipBars`) on two short posts.
PARALLETTES = [{"kind": "dipBars"}] + [{"kind": "pole", "at": [x, 0, z], "size": [.04, .3, .04]} for x in (-.22, .28) for z in (.36, -.36)]
lsit = {"torso": [-.1, 1, 0], "neck": [-.02, 1, 0], "thigh": [1, .02, .05], "shin": [1, .02, 0], "foot": [.5, .87, 0]}
M["l-sit"] = planted(m(3.0, [], PARALLETTES, [(0, [0, .36, 0], lsit), (.5, [0, .355, 0], w(lsit, thigh=[1, .07, .05], shin=[1, .07, 0])),
                                             (1, [0, .36, 0], lsit)]),
                     feet=False, hand_target=fixed([.03, .33, 0], .36), elbow=(-1, 0, .2))

# Hollow body (« hollow body », « position creuse ») — on the back, the lower back pressed down, the
# shoulders and the straight legs off the floor, the arms long past the head; held, breathing.
hollow = {"torso": [-.95, .3, 0], "neck": [-.88, .46, 0], "upperArm": [-.97, .24, .1], "forearm": [-.97, .24, .06],
          "thigh": [.96, .27, .04], "shin": [.96, .27, 0], "foot": [.85, .5, 0]}
M["hollow-body"] = m(3.0, [], [MAT], [(0, FP, hollow), (.5, FP, w(hollow, torso=[-.93, .36, 0], thigh=[.94, .33, .04], shin=[.94, .33, 0])),
                                      (1, FP, hollow)])

# A loop above the knees (« avec élastique » on a bridge, a squat, an abduction): the knees push it apart.
KNEE_BAND = {"kind": "band", "grip": "knees"}
for name in ("glute-bridge", "bodyweight-squat"):
    M[name + "-band"] = dict(json.loads(json.dumps(M[name])), props=M[name]["props"] + [KNEE_BAND])
# Seated hip abduction with a band — sitting on a bench, the loop above the knees, the knees pushed apart.
# The feet stay on the floor: the knees open about the line from the hips to the ankles.
sab = w(UPRIGHT_SEAT, torso=[.1, 1, 0], neck=[.15, 1, 0], upperArm=[.1, -1, .3], forearm=[.7, -.7, 0], thigh=[1, -.05, .1], shin=[-.05, -1, 0])
M["seated-hip-abduction-band"] = planted(m(2.2, [], [machine_seat, KNEE_BAND], cycle(sab, sab, SEATED, SEATED)),
    foot_target=lambda j, side, t: [.4, ANKLE, side * .2], knee=lambda j, side, t: [1, 1, side * (-.25 + 1.5 * beat(t))])
KNEE_BANDED = {"glute-bridge": "glute-bridge-band", "bodyweight-squat": "bodyweight-squat-band", "back-squat": "bodyweight-squat-band",
               "hip-abduction-machine": "seated-hip-abduction-band", "clamshell": "seated-hip-abduction-band"}

# The torso turned with a bar on the back (« rotation du buste avec barre »), standing or seated: the
# shoulders turn (`twist`), the hips stay square, the hands hold the bar where it rests.
ON_BACK = {"kind": "barbellOnBack", "at": [-.06, .04, 0]}
twist_stand = w(STAND, thigh=[0, -1, .12], shin=[0, -1, .02], **back_arms)
M["barbell-twist"] = planted(m(2.8, [], [ON_BACK], cycle(w(twist_stand, twist=[-.6, 0, 0]), w(twist_stand, twist=[.6, 0, 0]), STOOD, STOOD)),
                             hand_target=on_back, elbow=on_back_elbow)
twist_seat = w(UPRIGHT_SEAT, torso=[0, 1, 0], neck=[.08, 1, 0], **back_arms)
M["seated-barbell-twist"] = planted(m(2.8, [], [machine_seat, ON_BACK], cycle(
    w(twist_seat, twist=[-.6, 0, 0]), w(twist_seat, twist=[.6, 0, 0]), SEATED, SEATED)), feet=False, hand_target=on_back, elbow=on_back_elbow)
# The side bend with the bar on the back (« flexion latérale avec barre »).
M["side-bend-barbell"] = planted(m(2.6, [], [ON_BACK], cycle(w(bend_l, **back_arms), w(bend_r, **back_arms), STOOD, STOOD)),
                                 feet=False, hand_target=on_back, elbow=on_back_elbow)
# A barbell on the back for the step-up and the wide (sumo) squat.
M["step-up-barbell"] = planted(dict(json.loads(json.dumps(M["step-up"])), props=[ON_BACK, box]), feet="L", knee=(1, 0, .1),
                               free_foot=stepped, hand_target=on_back, elbow=on_back_elbow)
M["sumo-squat-barbell"] = planted(dict(json.loads(json.dumps(M["sumo-squat"])), props=[ON_BACK]), knee=(.7, 0, .7),
                                  hand_target=on_back, elbow=on_back_elbow)

# Landmine 180 — the bar's end held in both hands at arm's length, swung in an arc from one hip to the
# other over the head's height, the shoulders turning with it, the feet planted.
LANDMINE = [1.4, .03, 0]
def on_sphere(pivot, r2, x, z):
    """The point at `x`, `z` on the sphere a bar of fixed length sweeps around its pivot."""
    return [x, pivot[1] + math.sqrt(max(r2 - (x - pivot[0]) ** 2 - (z - pivot[2]) ** 2, .01)), z]
lm_stance = w(STAND, torso=[.2, 1, 0], neck=[.2, 1, 0], thigh=[.1, -.97, .2], shin=[-.05, -1, .02], foot=[1, 0, .3], twist=[0, 0, 0])
M["landmine-180"] = planted(m(2.4, [], [{"kind": "barbell", "grip": "landmine", "at": LANDMINE}], keyed(
    (0, [-.03, .86, 0], w(lm_stance, twist=[-.8, 0, 0])), (.25, [-.03, .86, 0], lm_stance), (.5, [-.03, .86, 0], w(lm_stance, twist=[.8, 0, 0])),
    (.75, [-.03, .86, 0], lm_stance), (1, [-.03, .86, 0], w(lm_stance, twist=[-.8, 0, 0])))),
    hand_target=lambda j, side, t: add(on_sphere(LANDMINE, 2.41, .38, .3 * math.cos(2 * math.pi * t)), [0, 0, side * .05]),
    elbow=(-.2, -.9, 1))
# Landmine lateral raise — side-on to the pivot, the bar's end in the right hand from in front of the
# left hip up and out to shoulder height, the left arm at rest.
LANDMINE_SIDE = [.22, .03, -1.0]
M["landmine-lateral-raise"] = planted(m(2.4, [], [{"kind": "barbell", "grip": "landmine", "at": LANDMINE_SIDE, "hand": "R"}],
                                        cycle(w(STAND, torso=[.12, 1, 0], thigh=[0, -1, .1]), w(STAND, torso=[.05, 1, 0], thigh=[0, -1, .1]), STOOD, STOOD)),
    hand_target=lambda j, side, t: on_sphere(LANDMINE_SIDE, 1.94, .34 - .2 * beat(t), -.7 * beat(t)) if side == -1 else j["handL"],
    elbow=(-.3, -.3, 1))

# Cleans, snatches and the high pull with dumbbells or kettlebells: the same lift, a weight in each
# hand outside the legs instead of a bar in front of them.
for lift, stages in (("power-clean", CLEAN_PATH), ("snatch", SNATCH_PATH)):
    for suffix, props, half in (("-dumbbell", NEUTRAL, .3), ("-kettlebell", [{"kind": "kettlebell", "hand": "L"}, {"kind": "kettlebell", "hand": "R"}], .32)):
        M[lift + suffix] = planted(dict(json.loads(json.dumps(M[lift])), props=props), hand_target=staged(stages, half), elbow=lifting_elbow(stages) if lift == "power-clean" else (-.05, 0, 1))
M["upright-row-kettlebell"] = variant("upright-row", [{"kind": "kettlebell"}])
held("upright-row-kettlebell", lambda j, t: add(upright_path(j, t), [.2 * beat(t), 0, 0]), .06, (0, .5, 1))
# A dumbbell in each hand swung across the body (a spell caster, a dumbbell chop): the woodchop's path,
# the hands a dumbbell's width apart.
M["woodchop-dumbbell"] = planted(dict(json.loads(json.dumps(M["woodchop"])), props=[{"kind": "dumbbells"}]), elbow=(0, -.5, 1),
    hand_target=lambda j, side, t: add(lerp([.35, 1.45, .2], [.4, .95, -.12], beat(t)), [0, 0, 1], side * .2))
# The dumbbell deadlift: the dumbbells hang beside the legs, under the shoulders.
M["deadlift-dumbbell"] = planted(dict(json.loads(json.dumps(M["deadlift"])), props=NEUTRAL), elbow=(0, 0, 1),
    hand_target=lambda j, side, t: [j["shoulderL"][0], max(j["shoulderL"][1] - .52, .14), side * .3])

ALIASES.update({
    "l sit": "l-sit", "l sit au sol": "l-sit", "l sit sur parallettes": "l-sit", "l sit aux parallettes": "l-sit",
    "equerre": "l-sit", "equerre au sol": "l-sit", "equerre sur parallettes": "l-sit", "maintien en equerre": "l-sit",
    "hollow body": "hollow-body", "hollow body hold": "hollow-body", "hollow hold": "hollow-body", "hollow": "hollow-body",
    "position creuse": "hollow-body", "gainage creuse": "hollow-body", "gainage hollow": "hollow-body", "gainage en position creuse": "hollow-body",
    "pont fessier avec elastique": "glute-bridge-band", "pont fessier avec mini bande": "glute-bridge-band",
    "pont fessier avec elastique aux genoux": "glute-bridge-band", "pont fessier elastique": "glute-bridge-band",
    "squat avec elastique": "bodyweight-squat-band", "squat avec mini bande": "bodyweight-squat-band",
    "squat avec elastique aux genoux": "bodyweight-squat-band", "squat elastique": "bodyweight-squat-band",
    "abduction de hanche avec elastique": "seated-hip-abduction-band", "abduction de hanche assis avec elastique": "seated-hip-abduction-band",
    "abduction assis avec elastique": "seated-hip-abduction-band", "abduction des hanches avec elastique": "seated-hip-abduction-band",
    "abduction avec elastique": "seated-hip-abduction-band",
    "landmine 180": "landmine-180", "rotation landmine": "landmine-180", "landmine rotation": "landmine-180",
    "elevation laterale landmine": "landmine-lateral-raise", "landmine lateral raise": "landmine-lateral-raise",
    "rotation du buste avec barre": "barbell-twist", "rotation du tronc avec barre": "barbell-twist",
    "rotation du buste assis avec barre": "seated-barbell-twist", "flexion laterale avec barre": "side-bend-barbell",
})

# The athlete's own names the audit found drawn as something else or not at all (2026-11-30): the
# equipment the name says wins (« aux anneaux », « avec haltère »), and a name with none is the
# body-weight movement (« Squat », « Fente »), as the home sessions mean it.
ALIASES.update({
    "tirage horizontal aux anneaux": "ring-row", "tractions horizontales aux anneaux": "ring-row",
    "tirage inverse aux anneaux": "ring-row", "tirage inverse aux anneaux ou barre basse": "ring-row",
    "rowing aux anneaux": "ring-row", "australian pullups": "inverted-row", "australian pull ups": "inverted-row",
    "dip en suspension": "ring-dip", "dips en suspension": "ring-dip", "dips aux anneaux": "ring-dip",
    "dip avec lest": "dip", "tractions avec poids villageois": "pull-up",
    "squat": "bodyweight-squat", "squat au poids du corps": "bodyweight-squat", "squat profond": "bodyweight-squat",
    "squat partiel controle": "bodyweight-squat", "squat sans charge": "bodyweight-squat",
    "squats sautes ouverts": "jump-squat", "squat thrusts": "burpee", "ecartes sautes": "jumping-jack",
    "fente": "split-squat", "fentes": "split-squat", "fente arriere": "split-squat", "fentes arriere": "split-squat",
    "fente arriere avec halteres": "dumbbell-lunge", "fente marchee avec halteres": "dumbbell-lunge",
    "fente marchee avec haltere au dessus de la tete": "overhead-lunge-dumbbell",
    "fente laterale": "lateral-lunge", "fente laterale avec haltere": "lateral-lunge-dumbbell",
    "fente laterale avec halteres": "lateral-lunge-dumbbell", "fente sur le cote avec halteres": "lateral-lunge-dumbbell",
    "bulgarian split squat": "bulgarian-split-squat", "squat bulgare": "bulgarian-split-squat", "fente bulgare": "bulgarian-split-squat",
    "fente bulgare halteres": "bulgarian-split-squat-dumbbell", "squat bulgare aux halteres": "bulgarian-split-squat-dumbbell",
    "squat en fente bulgare avec halteres": "bulgarian-split-squat-dumbbell",
    "squat bulgare avec barre a disques": "bulgarian-split-squat-barbell",
    "squat gobelet avec haltere": "goblet-squat-dumbbell", "squat avec haltere": "goblet-squat-dumbbell",
    "squat avec halteres": "goblet-squat-dumbbell", "squat avec kettlebell": "goblet-squat",
    "etirement des flechisseurs de hanche": "hip-flexor-stretch", "etirement des flechisseurs de la hanche": "hip-flexor-stretch",
    "etirement des flechisseurs de la hanche en fente": "hip-flexor-stretch", "etirement flechisseur de la hanche en fente": "hip-flexor-stretch",
    "etirement du psoas": "hip-flexor-stretch", "etirement du psoas a genoux": "hip-flexor-stretch",
    "etirement du psoas et flechisseurs de hanche": "hip-flexor-stretch", "etirement du psoas et ouverture de hanche": "hip-flexor-stretch",
    "etirement des quadriceps debout": "quad-stretch", "etirement quadriceps debout": "quad-stretch",
    "etirement du quadriceps": "quad-stretch", "etirement des quadriceps": "quad-stretch",
    "rotation interne de hanche avec elastique": "hip-internal-rotation-band",
    "rotation interne de hanche assis avec elastique": "hip-internal-rotation-band",
    "rotation interne de hanche assis": "hip-internal-rotation-band",
    "circumduction des epaules avec elastique leger": "shoulder-dislocate-band",
    "circumduction des epaules avec elastique": "shoulder-dislocate-band", "circumduction des epaules": "shoulder-dislocate-band",
    "etirement du dos": "child-pose",
    "exercice de mollet debout": "calf-raise-bodyweight", "excentrique mollets sur une marche": "calf-raise-bodyweight",
    "etirement du mollet": "calf-stretch", "etirement du mollet sur une marche": "calf-stretch",
    "extension de la hanche": "quadruped-hip-extension", "extension de hanches a quatre pattes": "quadruped-hip-extension",
    "extension de hanche sur une jambe": "single-leg-glute-bridge",
    "extension des hanches sur une jambe avec pied sur le rouleau pilates": "single-leg-glute-bridge",
    "rotation thoracique": "thoracic-rotation",
    "etirement ischio jambiers assis": "seated-hamstring-stretch", "etirement des ischio jambiers au sol": "seated-hamstring-stretch",
    "bras et jambe opposes en equilibre": "bird-dog", "bird dog": "bird-dog",
    "pont fessier unilateral": "single-leg-glute-bridge", "pont fessier a une jambe": "single-leg-glute-bridge",
    "pont fessier avec extension de jambe": "single-leg-glute-bridge",
    "pont fessier isometrique": "glute-bridge", "pont fessier avec elastique": "glute-bridge-band", "pont avec elastique": "glute-bridge-band",
    "pont fessier avec elastique et bascule du bassin": "glute-bridge-band", "glute bridge": "glute-bridge",
    "glute bridge avec elastique": "glute-bridge",
    "good morning avec elastique": "good-morning-bodyweight",
    "montee": "step-up-bodyweight", "montee sur banc excentrique": "step-up-bodyweight",
    "planche laterale": "side-plank", "gainage lateral": "side-plank", "gainage lateral cote droit": "side-plank",
    "gainage lateral cote gauche": "side-plank", "planche laterale a une jambe": "side-plank",
    "planche laterale avec levee de jambe": "side-plank", "planche laterale avec rotation": "side-plank",
    "planche laterale avec rotation du genou": "side-plank", "gainage planche laterale avec rotation": "side-plank",
    "gainage planche laterale dynamique": "side-plank", "side plank": "side-plank",
    "planche abdominale": "plank", "gainage planche abdominale chronometree": "plank",
    "gainage planche abdominale face au sol": "plank", "planche avec elevation de bras": "plank", "gainage planche": "plank",
    "position grimpeur": "mountain-climber", "crunch bicyclette": "bicycle-crunch",
    "flexion buste avant": "hamstring-stretch", "avancee des mains en position de pompe": "bear-crawl",
    "etirement de la poitrine": "chest-stretch", "etirement pectoral": "chest-stretch", "etirement du grand pectoral": "chest-stretch",
    "etirement des pectoraux a la porte": "chest-stretch-wall",
    "etirement de la posture du pigeon": "ninety-ninety", "poste du pigeon au sol": "ninety-ninety",
    "etirement du muscle piriforme": "ninety-ninety", "etirement du muscle piriforme au sol": "ninety-ninety",
    "etirement des fessiers et du pyramidal": "ninety-ninety", "etirement fessier": "ninety-ninety", "etirement fessier assis": "ninety-ninety",
    "etirement des obliques": "standing-side-stretch", "exercice de la palourde": "clamshell",
    # The catalog's alias sends them to a seated machine; lying on the side is what the name means.
    "clamshell": "clamshell", "clamshells": "clamshell", "clam shell": "clamshell", "clam shells": "clamshell",
    "clamshell avec elastique": "clamshell", "clam shell avec elastique": "clamshell",
    "abduction de la hanche en position couchee sur le cote": "side-leg-raise",
    "exercice dead bug avec haltere": "dead-bug",
    "souleve de terre jambes tendues avec halteres": "romanian-deadlift-dumbbell",
    "rotation externe de l epaule avec elastique": "external-rotation-band",
})
CATALOG = rule_catalog(set(M), CATALOG)
# Exercises done at a wall: the wall drawn, not a mat or a run (2026-11-29).
CATALOG.update({"0658": "wall-push-up", "0659": "wall-push-up", "1355": "chest-stretch-wall", "3636": "wall-march"})

HELD = ("dumbbells", "barbell", "kettlebell", "cable")

def band_variant(base):
    """The same movement against an elastic: stood on, or tied where the cable's pulley was."""
    out = json.loads(json.dumps(base)); props = []
    for p_ in out["props"]:
        if p_["kind"] == "cable":
            props.append({"kind": "band", "at": p_["at"]})
            # Tied off the floor: to a post standing where the pulley's column stood, not to the air.
            if p_["at"][1] > .3:
                for z in ({p_["at"][2], -p_["at"][2]}):
                    props.append({"kind": "pole", "at": [round(p_["at"][0] + (.05 if p_["at"][0] >= 0 else -.05), 3), 0, z], "size": [.06, round(p_["at"][1] + .1, 3), .06]})
        elif p_["kind"] in ("dumbbells", "barbell", "kettlebell"): props.append({"kind": "band"})
        else: props.append(p_)
    out["props"] = props
    return out

def alternating_variant(base):
    """One arm then the other: the right arm runs half a repetition behind the left."""
    keys, n = [], frames_of(base)
    for i in range(n + 1):
        t = i / n
        p_, d = pose(base, t); _, late = pose(base, (t + .5) % 1)
        d = {k: list(v) for k, v in d.items()}
        for seg in ("upperArm", "forearm"):
            v = late[seg]; d[seg + "R"] = [v[0], v[1], -v[2]]
        keys.append({"t": t, "p": p_, "d": d})
    out = json.loads(json.dumps(base)); out["keys"] = keys; out["linear"] = True
    return out

def one_arm_variant(base):
    """One arm works; the other rests where the repetition starts, empty-handed."""
    out = json.loads(json.dumps(base)); rest = pose(base, 0)[1]
    for k in out["keys"]:
        for seg in ("upperArm", "forearm"):
            v = rest[seg]; k["d"][seg + "R"] = [v[0], v[1], -v[2]]
    for p_ in out["props"]:
        if p_["kind"] in ("dumbbells", "kettlebell"): p_["hand"] = "L"
    return out

names = load_catalog()
for cid, key in list(CATALOG.items()):
    name, equipment = names.get(cid, ("", ""))
    kinds = {p_["kind"] for p_ in M[key]["props"]}
    if not kinds & set(HELD): continue
    # Applied in this order, each on the last: « band alternating biceps curl » is both.
    steps = []
    if re.search(r"alternat", name) and kinds & {"dumbbells", "kettlebell"} and not M[key].get("lateral"):
        steps.append(("-alternating", alternating_variant))
    elif re.search(r"one arm|single arm|one hand", name) and kinds & {"dumbbells", "kettlebell"}:
        steps.append(("-one-arm", one_arm_variant))
    if re.search(r"band|resist", equipment): steps.append(("-band", band_variant))
    for suffix, build in steps:
        if key + suffix not in M: M[key + suffix] = build(M[key])
        key += suffix
    CATALOG[cid] = key
# A band on a bridge, a squat or a seated abduction is a loop above the knees, not a load in the hands.
for cid, key in list(CATALOG.items()):
    if key in KNEE_BANDED and re.search(r"band|resist", names.get(cid, ("", ""))[1]): CATALOG[cid] = KNEE_BANDED[key]

# ---- every key names the same segments --------------------------------------------------------
# A key that writes a right-side segment (« thighR ») and its neighbour that leaves it to the mirror
# would make the right side jump to the written value at once: both are given it, mirrored.
def lateral_mirror(motion, v):
    lat = norm(motion.get("lateral", [0, 0, 1])); k = dot(v, lat)
    return [v[i] - 2 * k * lat[i] for i in range(3)]

for motion in M.values():
    named = {n for k in motion["keys"] for n in k["d"] if n.endswith("R")}
    for k in motion["keys"]:
        for n in named:
            if n not in k["d"] and n[:-1] in k["d"]: k["d"][n] = lateral_mirror(motion, k["d"][n[:-1]])

# ---- collisions ----------------------------------------------------------------------------
LIMB_R, HEAD_R, TORSO_R, TOL = .07, .15, .11, .03

def seg_seg(p1, q1, p2, q2):
    """Smallest distance between two segments."""
    d1, d2, r = sub(q1, p1), sub(q2, p2), sub(p1, p2)
    a, e, f = dot(d1, d1), dot(d2, d2), dot(d2, r)
    if a < 1e-9 and e < 1e-9: return math.dist(p1, p2)
    if a < 1e-9: sN, tN = 0, min(max(f / e, 0), 1)
    else:
        c = dot(d1, r)
        if e < 1e-9: tN, sN = 0, min(max(-c / a, 0), 1)
        else:
            b = dot(d1, d2); den = a * e - b * b
            sN = min(max((b * f - c * e) / den, 0), 1) if den > 1e-9 else 0
            tN = (b * sN + f) / e
            if tN < 0: tN, sN = 0, min(max(-c / a, 0), 1)
            elif tN > 1: tN, sN = 1, min(max((b - c) / a, 0), 1)
    return math.dist(add(p1, d1, sN), add(p2, d2, tN))

def body(j):
    """The body as capsules (name, from, to, radius)."""
    parts = [("head", j["head"], j["head"], HEAD_R), ("torso", j["pelvis"], j["chest"], TORSO_R)]
    for s_ in "LR":
        parts += [("upperArm" + s_, j["shoulder" + s_], j["elbow" + s_], LIMB_R), ("forearm" + s_, j["elbow" + s_], j["wrist" + s_], LIMB_R),
                  ("thigh" + s_, j["hip" + s_], j["knee" + s_], LIMB_R), ("shin" + s_, j["knee" + s_], j["ankle" + s_], LIMB_R)]
    return parts

def disc_hits(center, axis, radius, half, a, b, r):
    """Whether a capsule a→b of radius r enters a disc (a plate, a dumbbell's head)."""
    for k in range(7):
        pt = lerp(a, b, k / 6); rel = sub(pt, center)
        along = dot(rel, axis); out = math.sqrt(max(dot(rel, rel) - along * along, 0))
        if abs(along) < half + r - TOL and out < radius + r - TOL: return True
    return False

def collisions(name, motion):
    found = set()
    lat = norm(motion.get("lateral", [0, 0, 1]))
    kinds = {p["kind"]: p for p in motion["props"]}
    for i in range(25):
        j = joints(motion, i / 24); parts = body(j)
        mid = lerp(j["handL"], j["handR"], .5)
        across = norm(sub(j["shoulderL"], j["shoulderR"]))  # the lateral axis, turned with a twist
        def bar(center, half, r, skip=(), axis=lat):
            a, b = add(center, axis, -half), add(center, axis, half)
            for part, p1, p2, pr in parts:
                if part.rstrip("LR") in skip: continue
                if seg_seg(a, b, p1, p2) < r + pr - TOL: found.add(f"{name}: bar through the {part}")
        def plates(center, skip=(), axis=lat):
            for side in (-.66, .66):
                for part, p1, p2, pr in parts:
                    if part.rstrip("LR") in skip: continue
                    if disc_hits(add(center, axis, side), axis, .2, .05, p1, p2, pr): found.add(f"{name}: plate through the {part}")
        # A bar held is in the hands: the forearms end on it.
        if kinds.get("barbell", {}).get("grip") == "landmine":
            # One end in the pivot, the other in the hands, its plate a hand's width below them.
            lm = kinds["barbell"]; held_at = j["hand" + lm["hand"]] if lm.get("hand") else mid
            pivot = lm["at"]; along = norm(sub(held_at, pivot)); plate = add(held_at, along, -.15)
            for part, p1, p2, pr in parts:
                if part.startswith("forearm"): continue
                if seg_seg(pivot, add(held_at, along, -.05), p1, p2) < .02 + pr - TOL: found.add(f"{name}: bar through the {part}")
                if disc_hits(plate, along, .2, .05, p1, p2, pr): found.add(f"{name}: plate through the {part}")
        elif "barbell" in kinds: bar(mid, .85, .02, skip=("forearm",)); plates(mid)
        if "barbellOnBack" in kinds:
            c = on_trunk(j, kinds["barbellOnBack"]["at"])  # it rides the trunk
            bar(c, .85, .02, skip=("forearm", "torso", "upperArm"), axis=across); plates(c, axis=across)
        if "barbellOnHips" in kinds:
            c = add(j["pelvis"], kinds["barbellOnHips"]["at"]); bar(c, .85, .02, skip=("forearm", "torso", "thigh")); plates(c)
        if "pullUpBar" in kinds: bar(mid, .65, .025, skip=("forearm",))
        if "cable" in kinds:
            c = kinds["cable"]
            if c.get("grip") == "bar": bar(mid, .25, .018, skip=("forearm",))
            pulleys = [c["at"]] if c["at"][2] == 0 else [c["at"], [c["at"][0], c["at"][1], -c["at"][2]]]
            for pul in pulleys:
                col_x = pul[0] + (.08 if pul[0] >= 0 else -.08)
                for part, p1, p2, pr in parts:
                    if seg_seg([col_x, 0, pul[2]], [col_x, max(pul[1], .3) + .15, pul[2]], p1, p2) < .04 + pr - TOL:
                        found.add(f"{name}: the cable column through the {part}")
                    if seg_seg(pul, pul, p1, p2) < .045 + pr - TOL: found.add(f"{name}: the pulley through the {part}")
        if "band" in kinds and kinds["band"].get("grip") != "knees":  # a loop round the knees touches only them
            bd = kinds["band"]
            for s_ in "LR":
                anchor = bd.get("at") or [j["ankle" + s_][0], .02, j["ankle" + s_][2]]
                for part, p1, p2, pr in parts:
                    if part not in ("torso", "head"): continue
                    # The strand's last 15 cm are in the hand: only the rest must stay clear.
                    end = lerp(anchor, j["hand" + s_], .85)
                    if seg_seg(anchor, end, p1, p2) < .012 + pr - TOL: found.add(f"{name}: the band through the {part}")
        for ball in (p_ for p_ in motion["props"] if p_["kind"] == "ball"):
            r = ball["size"][0] / 2
            on_feet = ball.get("grip") == "feet"
            centre = add(lerp(j["ankleL"], j["ankleR"], .5), ball["at"]) if on_feet else ball["at"]
            for part, p1, p2, pr in parts:
                if on_feet and part.startswith("shin"): continue
                if seg_seg(centre, centre, p1, p2) < r + pr - TOL - .04: found.add(f"{name}: the {part} sinks into the ball")
            continue
            for part, p1, p2, pr in parts:
                # A body rests on a ball: only sinking into it is wrong.
                if seg_seg(ball["at"], ball["at"], p1, p2) < r + pr - TOL - .04: found.add(f"{name}: the {part} sinks into the ball")
        if "medicineBall" in kinds:
            c = add(mid, kinds["medicineBall"].get("at", [0, 0, 0]))
            for part, p1, p2, pr in parts:
                if part.startswith(("forearm", "upperArm")): continue
                if seg_seg(c, c, p1, p2) < .12 + pr - TOL: found.add(f"{name}: the medicine ball through the {part}")
        if "wheel" in kinds:
            for part, p1, p2, pr in parts:
                if part.startswith(("forearm", "upperArm")): continue
                if seg_seg(mid, mid, p1, p2) < .1 + pr - TOL: found.add(f"{name}: the wheel through the {part}")
        if "footplate" in kinds:
            fp = kinds["footplate"]; c = add(lerp(j["ankleL"], j["ankleR"], .5), fp.get("at", [0, 0, 0]))
            for part, p1, p2, pr in parts:
                if part.startswith(("shin", "foot")): continue
                if seg_seg(c, c, p1, p2) < .06 + pr - TOL: found.add(f"{name}: the foot plate through the {part}")
        if "dumbbells" in kinds:
            db = kinds["dumbbells"]
            for s_ in ("LR" if not db.get("hand") else db["hand"]):
                bent = math.dist(j["hand" + s_], j["wrist" + s_]) > .01
                axis = handle_axis(sub(j["hand" + s_], j["wrist" + s_] if bent else j["elbow" + s_]), lat, db.get("grip") == "neutral")
                for end in (-.12, .12):
                    for part, p1, p2, pr in parts:
                        if part in ("forearm" + s_, "upperArm" + s_): continue
                        if disc_hits(add(j["hand" + s_], axis, end), axis, .085, .045, p1, p2, pr):
                            found.add(f"{name}: dumbbell through the {part}")
        if "kettlebell" in kinds:
            kb_hand = kinds["kettlebell"].get("hand")
            bell = add(j["hand" + kb_hand] if kb_hand else mid, [0, -.1, 0])
            for part, p1, p2, pr in parts:
                if part.startswith(("forearm", "upperArm")): continue
                if seg_seg(bell, bell, p1, p2) < .11 + pr - TOL - .03: found.add(f"{name}: kettlebell through the {part}")
        if "dipBars" in kinds:
            for s_ in "LR":
                a, b = add(j["hand" + s_], [1, 0, 0], -.4), add(j["hand" + s_], [1, 0, 0], .4)
                for part, p1, p2, pr in parts:
                    if part.startswith(("forearm", "upperArm")): continue
                    if seg_seg(a, b, p1, p2) < .03 + pr - TOL: found.add(f"{name}: dip bar through the {part}")
        for box in motion["props"]:
            if box["kind"] not in ("bench", "block"): continue
            at, size = box["at"], box["size"]
            a = -math.radians(box.get("angle", 0)); ca, sa = math.cos(a), math.sin(a)
            for part, p1, p2, pr in parts:
                for k in range(5):
                    q = sub(lerp(p1, p2, k / 4), at)
                    q = [q[0] * ca - q[1] * sa, q[0] * sa + q[1] * ca, q[2]]  # into the box's own frame
                    inside = abs(q[0]) < size[0] / 2 and abs(q[2]) < size[2] / 2
                    if inside and -size[1] / 2 - pr + .05 < q[1] < size[1] / 2 + pr - .05:
                        found.add(f"{name}: the {part} sinks into the {box['kind']}")
        # The body through itself: a hand inside the head, the trunk or a thigh.
        for s_ in "LR":
            hand = j["hand" + s_]
            if math.dist(hand, j["head"]) < HEAD_R - .05: found.add(f"{name}: a hand inside the head")
            if seg_seg(hand, hand, j["pelvis"], j["chest"]) < TORSO_R - .04: found.add(f"{name}: a hand inside the trunk")
            for o in "LR":
                if seg_seg(hand, hand, j["hip" + o], j["knee" + o]) < LIMB_R - .02: found.add(f"{name}: a hand inside a thigh")
    # A bar is rigid: the hands keep their width on it, side by side along it, all the way.
    if (any(k in kinds for k in ("barbell", "pullUpBar")) and kinds.get("barbell", {}).get("grip") != "landmine") or kinds.get("cable", {}).get("grip") == "bar":
        widths, offsets = [], []
        for i in range(25):
            j = joints(motion, i / 24); dv = sub(j["handL"], j["handR"])
            along = dot(dv, lat); widths.append(math.sqrt(dot(dv, dv)))
            offsets.append(math.sqrt(max(dot(dv, dv) - along * along, 0)))
        if max(widths) - min(widths) > .03: found.add(f"{name}: the hands slide along the bar ({min(widths):.2f}–{max(widths):.2f} m)")
        if max(offsets) > .04: found.add(f"{name}: the hands are not on one bar ({max(offsets):.2f} m apart)")
    # One repetition closes on itself, and nothing jumps between two samples.
    first, last = joints(motion, 0), joints(motion, 1)
    if max(math.dist(first[k], last[k]) for k in first) > .01: found.add(f"{name}: the loop does not close")
    prev = first
    for i in range(1, 49):
        cur = joints(motion, i / 48)
        # A burpee is fast by nature: its hands travel further between two samples.
        if max(math.dist(prev[k], cur[k]) for k in cur) > ({"burpee": .6, "snatch": .35}.get(name.split("-")[0], .2)):
            k = max(cur, key=lambda k: math.dist(prev[k], cur[k])); found.add(f"{name}: a joint jumps ({k} at t={i / 48:.2f})")
        prev = cur
    return found

# ---- each exercise drawn with its own equipment (the athlete's audit, 2026-11-30) -------------
# The coverage rules file a cable, kettlebell or barbell exercise under the free-weight movement it
# repeats: 283 of 1,324 exercises showed dumbbells for a cable, a barbell for dumbbells… Each now gets
# the same movement with what the catalog says it is done with, kept only when it passes the same
# collision checks as the rest; `equipment_mismatches` lists what is still drawn otherwise.
LOADED = {"dumbbells", "barbell", "barbellOnBack", "barbellOnHips", "kettlebell", "cable", "medicineBall"}

def gear_of(equipment):
    """What the catalog's equipment means for the drawing: a held kind, « none » (body weight) or None (leave)."""
    for pattern, gear in ((r"cable", "cable"), (r"kettlebell", "kettlebell"), (r"dumbbell", "dumbbells"),
                          (r"barbell|smith|trap bar", "barbell"), (r"band|resist", "band"), (r"^(?:body weight|assisted)$", "none")):
        if re.search(pattern, equipment): return gear
    return None

def drawn_gear(motion):
    kinds = {p_["kind"] for p_ in motion["props"]}
    if kinds & {"barbell", "barbellOnBack", "barbellOnHips"}: return "barbell"
    for kind in ("cable", "kettlebell", "dumbbells", "band", "medicineBall"):
        if kind in kinds: return kind
    return "none"

def hands_used(motion):
    held = [p_ for p_ in motion["props"] if p_["kind"] in ("dumbbells", "kettlebell", "cable")]
    return held[0].get("hand") if len(held) == 1 else None

def swap_props(motion, gear):
    """The props with the load swapped for `gear`; None when the movement cannot carry it as drawn."""
    out, swapped = [], False
    for p_ in motion["props"]:
        kind, hand = p_["kind"], p_.get("hand")
        if kind in ("barbellOnBack", "barbellOnHips") and gear != "none": return None  # a bar on the body stays a bar
        if kind not in LOADED: out.append(p_); continue
        swapped = True
        if gear == "none": continue
        if gear == "dumbbells":
            # One bell held in both hands (a goblet) becomes one dumbbell held upright, as a goblet squat holds it.
            single = not hand and (kind in ("kettlebell", "medicineBall") or p_.get("grip") == "bar")
            out.append({"kind": "dumbbells", **({"hand": hand} if hand else {"hand": "L", "grip": "neutral"} if single else {})})
        elif gear == "kettlebell":
            if kind == "dumbbells" and not hand: out += [{"kind": "kettlebell", "hand": "L"}, {"kind": "kettlebell", "hand": "R"}]
            else: out.append({"kind": "kettlebell", **({"hand": hand} if hand else {})})
        elif gear == "barbell":
            out.append({"kind": "barbell"})
        elif gear == "cable":
            two_hands = kind == "dumbbells" and not hand
            out.append({"kind": "cable", "at": [0, 0, 0], **({} if two_hands else {"hand": hand} if hand else {"grip": "bar"})})
    return out if swapped else None

def cable_spots(motion):
    """Where a pulley may stand, the likeliest first: below the hands as the free weight hangs, then to
    the sides (a crossover), behind, above."""
    pts = [joints(motion, i / 8) for i in range(9)]
    hx = sum((j["handL"][0] + j["handR"][0]) / 2 for j in pts) / len(pts)
    spread = max(abs(j["handL"][2] - j["handR"][2]) for j in pts)
    low_front, low_back = [round(hx + .6, 3), .15, 0], [round(hx - .7, 3), .15, 0]
    high_front, high_back = [round(hx + .6, 3), 2.1, 0], [round(hx - .6, 3), 2.1, 0]
    sides = [[round(hx, 3), .15, .8], [round(hx, 3), 1.9, .8]]
    return (sides + [low_front, low_back, high_front, high_back]) if spread > .45 else [low_front, low_back, high_front, high_back] + sides

def equipment_variant(base, gear):
    props = swap_props(base, gear)
    if props is None: return None
    out = json.loads(json.dumps(base)); out["props"] = props
    if gear == "barbell":
        # A bar is rigid: both hands hold it at one width all the way. Free hands that drift apart
        # (a pullover, an overhead extension) are put back on one bar at their narrowest width.
        if hands_used(base): return None
        widths = [math.dist(joints(base, i / 24)["handL"], joints(base, i / 24)["handR"]) for i in range(25)]
        if min(widths) < .25: return None
        if max(widths) - min(widths) > .03:
            half = round(min(widths) / 2, 3)
            out = planted(out, feet=False, elbow=(0, -.3, 1),
                          hand_target=lambda j, side, t: add(lerp(j["handL"], j["handR"], .5), [0, 0, 1], side * half))
    clear = lambda m_: not (collisions("variant", m_) - collisions("variant", base))
    cable = next((p_ for p_ in props if p_["kind"] == "cable"), None)
    if cable:
        spots = [s_ for s_ in cable_spots(base) if not (s_[2] and ("grip" in cable or "hand" in cable))]  # one line never stands twice
        for spot in spots:
            cable["at"] = spot
            if clear(out): return out
        return None
    return out if clear(out) else None

GEAR_SUFFIX = {"cable": "-cable", "kettlebell": "-kettlebell", "dumbbells": "-dumbbell", "barbell": "-barbell", "none": "-bodyweight"}
for cid, key in sorted(CATALOG.items()):
    gear = gear_of(names.get(cid, ("", ""))[1])
    drawn = drawn_gear(M[key])
    if gear in (None, "band") or gear == drawn or drawn in ("none", "band", "medicineBall"): continue
    if gear == "none" and not ({p_["kind"] for p_ in M[key]["props"]} & {"dumbbells", "barbell", "kettlebell", "barbellOnBack", "barbellOnHips"}): continue
    name = key + GEAR_SUFFIX[gear]
    if name not in M:
        built = equipment_variant(M[key], gear)
        if built is None: continue
        M[name] = built
    CATALOG[cid] = name

for alias_motion in ("calf-raise-bodyweight", "romanian-deadlift-dumbbell-bodyweight", "external-rotation-cable", "goblet-squat-dumbbell"):
    if alias_motion not in M:
        base_key, gear = alias_motion.rsplit("-", 1)
        M[alias_motion] = equipment_variant(M[base_key], {"bodyweight": "none", "dumbbell": "dumbbells"}.get(gear, gear))
# The catalog's own entries for the movements drawn for the athlete's names, so their sheet names them.
CATALOG.update({"3645": "single-leg-glute-bridge", "0984": "hip-internal-rotation-band", "0996": "hip-internal-rotation-band",
                "0410": "bulgarian-split-squat-dumbbell", "0768": "bulgarian-split-squat-barbell"})
HANDPICKED |= {"1373", "3223", "2368", "3533", "3645", "0996"}
# Knee circles are done standing, knees bent, hands on them: a shallow squat draws them better than a
# calf raise (every catalog exercise keeps a picture, the athlete's call of 2026-11-28).
for cid, (cname, _) in names.items():
    if re.search(r"circles knee|knee circles", cname): CATALOG[cid] = "bodyweight-squat"

# ---- the exercises of the server's list that had no movement, or another one's (ADR 0114) -----------
# Push-up on the knees — one line from the knees to the head, turning about the knees; the shins stay up.
def on_the_knees(deg):
    a = math.radians(deg); s_, c_ = math.sin(a), math.cos(a)
    return dict(torso=[-c_, s_, 0], neck=[-c_, s_ + .06, 0], thigh=[c_, -s_, .05], shin=[.86, .5, 0], foot=[.5, .86, 0])
M["knee-push-up"] = planted(m(2.2, [], [FLOOR], cycle(
    dict(on_the_knees(35), upperArm=[0, -1, .1], forearm=[0, -1, .05]), dict(on_the_knees(9), upperArm=[.3, -.25, .92], forearm=[-.09, -.47, -.88]),
    [0, .305, 0], [.03, .13, 0])), feet=False, pin="kneeL", hands=True, elbow=(.3, .2, 1))

# Pike push-up — hands and feet stay, hips high; the head goes down between the hands.
pike = {"foot": [-.6, -.8, 0], "upperArm": [-.6, -.8, .15], "forearm": [-.6, -.8, .1], "thigh": [.45, -.89, .04], "shin": [.45, -.89, 0]}
M["pike-push-up"] = planted(m(2.4, [], [FLOOR], cycle(
    dict(pike, torso=[-.62, -.78, 0], neck=[-.6, -.8, 0]), dict(pike, torso=[-.57, -.82, 0], neck=[-.45, -.89, 0]), [0, .85, 0], [-.05, .77, 0])),
    feet=False, foot_target=lambda j, side, t: [.375, .11, side * .1], knee=(-1, -1, .1),
    hand_target=fixed([-.68, .07, 0], .25), elbow=(.6, .1, 1))

# Sliding leg curl — on the back, hips up, the heels slid along the floor towards the seat and away.
slide = {"neck": [-1, .1, 0], "upperArm": [1, -.05, .3], "forearm": [1, 0, .1], "foot": [.3, .95, 0]}
M["sliding-leg-curl"] = planted(m(2.8, [], [MAT], cycle(
    w(slide, torso=[-.98, -.2, 0], thigh=[.98, -.1, .05], shin=[.98, -.2, 0]), w(slide, torso=[-.86, -.51, 0], thigh=[.8, .6, .05], shin=[.3, -.95, 0]),
    [0, .2, 0], [0, .36, 0])), feet=False, pin="chest", foot_target=on_the_ball(18, 98, .09), knee=(0, 1, .1))

# Nordic hamstring — kneeling, the ankles held under a pad, the straight body lowered forward by the thighs' back.
def leant(deg):
    a = math.radians(deg); s_, c_ = math.sin(a), math.cos(a)
    return dict(torso=[s_, c_, 0], neck=[s_ + .04, c_, 0], thigh=[-s_, -c_, .04], shin=[-1, .0, 0], foot=[-1, -.05, 0],
                upperArm=[.35 * c_ - .6 * s_, -.6 * c_ - .35 * s_, .25], forearm=[.9 * c_ + .5 * s_, .5 * c_ - .9 * s_, -.05]), [.42 * s_, .07 + .42 * c_, 0]
(nh_up, nh_p), (nh_low, nh_q) = leant(4), leant(52)
M["nordic-hamstring"] = m(3.0, [], [{"kind": "mat", "at": [.2, .01, 0], "size": [1.7, .02, .6]}, {"kind": "block", "at": [-.4, .2, 0], "size": [.12, .07, .5]}],
                          cycle(nh_up, nh_low, nh_p, nh_q))
M["nordic-hamstring"] = planted(M["nordic-hamstring"], feet=False, pin="kneeL")

# Copenhagen plank — a side plank, the upper leg on a bench, the lower one bent under it.
cp = w(sp, torso=[-1, .06, 0], neck=[-1, .1, 0], thigh=[1, -.02, .0], shin=[1, -.02, 0], foot=[0, 0, 1],
       thighR=[.9, -.42, .1], shinR=[.35, -.12, -.93], footR=[.8, -.1, -.5])
M["copenhagen-plank"] = m(3.0, [], [{"kind": "mat", "at": [-.3, .01, .1], "size": [1.2, .02, .7]}, {"kind": "bench", "at": [.8, .505, 0], "size": [.3, .06, .5]}],
                          [(0, [0, .5, 0], cp), (.5, [0, .49, 0], cp), (1, [0, .5, 0], cp)], lateral=[0, 1, 0])

# Calf raise on one leg — the foot under the middle of the body, the other leg folded behind.
one_leg = w(STAND, thigh=[0, -1, -.1], shin=[0, -1, -.1], thighR=[.12, -1, -.06], shinR=[-.86, -.5, 0], footR=[-.3, -.95, 0])
for suffix, props, held_ in (("", [], {}), ("-dumbbell", NEUTRAL, HANG)):
    M["single-leg-calf-raise" + suffix] = m(2.0, [], props, cycle(
        w(one_leg, **held_), w(one_leg, foot=[.71, -.7, 0], **held_), [0, .9, 0], [.057, 1.0, 0]))

# Seated calf raise — on a bench, a dumbbell across each thigh by the knee, the heels raised and lowered.
def seated_heel(j, side, t):
    k = beat(t); return [.42 + .035 * k, ANKLE + .1 * k, side * .18]
M["seated-calf-raise-dumbbell"] = planted(m(2.0, [], [machine_seat, {"kind": "dumbbells"}], cycle(
    w(UPRIGHT_SEAT, torso=[.26, .96, 0], neck=[.26, .96, 0], foot=[1, 0, 0]), w(UPRIGHT_SEAT, torso=[.26, .96, 0], neck=[.26, .96, 0], foot=[.71, -.7, 0]), SEATED, SEATED)),
    foot_target=seated_heel, knee=(1, 1, .05), elbow=(-.6, -.4, 1), hand_target=lambda j, side, t: add(j["kneeL" if side > 0 else "kneeR"], [-.05, .165, side * .01]))

# Ankle hops — the skipping rope's bounce without the rope.
M["ankle-hops"] = variant("jump-rope", [])
for k_ in M["ankle-hops"]["keys"]:
    k_["d"].update(upperArm=[-.1, -1, .2], forearm=[.3, -1, .1])

# Hip circles — hands on the hips, which go round over feet that stay.
def circled(i, n=24):
    a = 2 * math.pi * i / n
    return i / n, [.02 + .06 * math.cos(a), .885, .07 * math.sin(a)], w(STAND, torso=[-.1 * math.cos(a), 1, -.12 * math.sin(a)], neck=[.06, 1, 0], thigh=[0, -1, .14])
M["hip-circles"] = planted(m(3.2, [], [], [circled(i) for i in range(25)]), balance=False, knee=(1, 0, .1), at={"L": [0, ANKLE, .19], "R": [0, ANKLE, -.19]},
                           hand_target=lambda j, side, t: add(j["pelvis"], [.03, .09, side * .17]), elbow=(-.35, 0, 1))

# Leg swings — on one leg, the other swung forward and back like a pendulum, the arms still.
def swung(i, n=24):
    c = math.cos(2 * math.pi * i / n); a = math.radians(8 + 34 * c); b = a - math.radians(12 + 26 * (1 - c * c))
    return i / n, [0, .9, 0], w(STAND, torso=[-.05 * c, 1, .06], thigh=[math.sin(a), -math.cos(a), .06], shin=[math.sin(b), -math.cos(b), 0], foot=[math.cos(b), math.sin(b) - .1, 0],
                                thighR=[0, -1, .08], shinR=[0, -1, .08], footR=[1, 0, 0], upperArm=[-.05 * c, -1, .2], upperArmR=[.05 * c, -1, -.2])
M["leg-swings"] = m(1.8, [], [], [swung(i) for i in range(25)], still=0)

# Shoulder circles — straight arms: forward, up by the ears, and down by the sides.
sc = lambda x, y, z: w(STAND, upperArm=[x, y, z], forearm=[x, y, z * .9])
M["shoulder-circles"] = m(3.0, [], [], keyed((0, STOOD, sc(0, -1, .16)), (.2, STOOD, sc(.95, -.3, .2)), (.45, STOOD, sc(.12, 1, .28)), (.72, STOOD, sc(-.1, .1, 1)), (1, STOOD, sc(0, -1, .16))), still=.45)

CATALOG.update({"0696": "nordic-hamstring", "1775": "copenhagen-plank", "1387": "single-leg-calf-raise", "0409": "single-leg-calf-raise-dumbbell",
                "1379": "seated-calf-raise-dumbbell", "0400": "seated-calf-raise-dumbbell", "3211": "knee-push-up"})
HANDPICKED |= {"0696", "1775", "1387", "0409", "1379", "3211"}

# The names of the server's one list of exercises (ADR-252, `exercise-library.json`), its other spellings
# included, each drawn with the gear it says: a name added there is added here.
LIBRARY = {
    "bodyweight-squat": ["squat", "squat au poids du corps", "squat sans charge", "air squat"],
    "goblet-squat-dumbbell": ["squat gobelet", "gobelet squat", "goblet squat", "squat avec haltere", "squat avec halteres", "squat gobelet avec haltere"],
    "back-squat": ["squat avec barre", "squat barre", "back squat", "squat arriere"],
    "front-squat": ["squat avant avec barre", "squat avant", "front squat"],
    "bodyweight-squat-band": ["squat avec elastique"],
    "jump-squat": ["squat saute", "jump squat", "squats sautes"],
    "pistol-squat": ["pistol squat", "squat une jambe", "squat sur une jambe"],
    "wall-sit": ["chaise contre un mur", "chaise", "chaise contre le mur", "chaise au mur", "wall sit"],
    "leg-press": ["presse a cuisses", "leg press"],
    "leg-extension": ["extension de jambes a la machine", "leg extension", "extension de jambes"],
    "split-squat": ["fente", "fentes", "fente avant", "fente arriere", "fentes arriere", "fente sur place", "lunge", "reverse lunge"],
    "dumbbell-lunge": ["fente avec halteres", "fentes avec halteres", "fente arriere avec halteres", "fente marchee avec halteres"],
    "barbell-lunge": ["fente avec barre"],
    "lateral-lunge": ["fente laterale", "fentes laterales", "side lunge"],
    "lateral-lunge-dumbbell": ["fente laterale avec halteres", "fente laterale avec haltere"],
    "bulgarian-split-squat": ["fente bulgare", "squat bulgare", "bulgarian split squat"],
    "bulgarian-split-squat-dumbbell": ["fente bulgare avec halteres", "squat bulgare avec halteres", "squat bulgare aux halteres"],
    "step-up-bodyweight": ["montee sur une marche", "montee sur banc", "montee de banc", "step up", "montee sur marche"],
    "step-up": ["montee sur une marche avec halteres", "montee sur banc avec halteres", "step up avec halteres"],
    "deadlift": ["souleve de terre avec barre", "souleve de terre", "deadlift"],
    "deadlift-dumbbell": ["souleve de terre avec halteres", "souleve de terre halteres", "souleve de terre aux halteres"],
    "romanian-deadlift": ["souleve de terre roumain avec barre", "souleve de terre roumain", "romanian deadlift"],
    "romanian-deadlift-dumbbell": ["souleve de terre roumain avec halteres", "souleve de terre jambes tendues avec halteres", "souleve de terre roumain aux halteres", "souleve de terre jambes semi tendues"],
    "romanian-deadlift-band": ["souleve de terre roumain avec elastique"],
    "good-morning-bodyweight": ["good morning", "good morning sans charge", "good morning avec elastique"],
    "hip-thrust": ["hip thrust avec barre", "hip thrust"],
    "glute-bridge": ["pont fessier", "glute bridge", "pont"],
    "glute-bridge-band": ["pont fessier avec elastique", "pont fessier avec mini bande"],
    "single-leg-glute-bridge": ["pont fessier sur une jambe", "extension de hanche sur une jambe", "pont fessier une jambe", "pont fessier unilateral"],
    "clamshell": ["clamshell avec elastique", "coquillage avec elastique", "clamshell", "coquillage", "exercice de la palourde"],
    "seated-hip-abduction-band": ["abduction de hanche avec elastique", "abduction de hanche assis avec elastique"],
    "side-leg-raise": ["elevation laterale de jambe", "abduction de hanche"],
    "sliding-leg-curl": ["leg curl glisse", "sliding leg curl"],
    "leg-curl": ["leg curl allonge a la machine", "leg curl allonge", "leg curl"],
    "nordic-hamstring": ["nordic hamstring", "nordic curl", "descente nordique"],
    "copenhagen-plank": ["planche de copenhague", "copenhagen plank"],
    "calf-raise-bodyweight": ["montee sur pointes", "exercice de mollet debout", "mollets debout", "elevation de mollets", "releve de mollets", "extension des mollets", "calf raise", "montee sur pointes genoux plies"],
    "single-leg-calf-raise": ["mollet debout sur une jambe", "montee sur pointe sur une jambe", "montee sur pointe un pied", "single leg calf raise", "excentrique mollets sur une marche"],
    "single-leg-calf-raise-dumbbell": ["mollet debout sur une jambe avec haltere", "mollet debout sur une jambe avec halteres"],
    "calf-raise": ["mollets debout avec halteres"],
    "seated-calf-raise-dumbbell": ["mollet assis avec halteres", "mollet assis", "mollets assis", "seated calf raise"],
    "ankle-hops": ["sauts de cheville", "pogos", "pogo jumps", "petits sauts sur place"],
    "jump-rope": ["corde a sauter"],
    "pull-up": ["traction", "tractions", "traction pronation", "pull up", "traction supination", "chin up", "traction lestee", "tractions lestees"],
    "ring-row": ["tirage horizontal aux anneaux", "rowing aux anneaux", "tirage aux anneaux", "tirage inverse aux anneaux", "ring row", "tirage horizontal au trx", "rowing au trx", "tirage au trx", "tirage horizontal avec sangles"],
    "inverted-row": ["tirage australien", "rowing inverse", "tirage inverse", "traction australienne", "inverted row"],
    "dumbbell-row-one-arm": ["rowing haltere", "rowing avec haltere", "rowing haltere a un bras", "dumbbell row"],
    "dumbbell-row": ["rowing avec halteres", "rowing halteres", "rowing aux halteres"],
    "barbell-row": ["rowing barre", "rowing avec barre", "rowing", "barbell row"],
    "seated-cable-row-band": ["rowing avec elastique", "tirage horizontal avec elastique", "tirage avec elastique"],
    "seated-cable-row": ["tirage horizontal a la poulie", "rameur assis", "tirage assis", "seated cable row"],
    "lat-pulldown": ["tirage vertical a la poulie", "tirage vertical", "tirage poitrine", "lat pulldown"],
    "face-pull-band": ["tirage face avec elastique", "face pull avec elastique"],
    "face-pull": ["tirage face a la poulie", "tirage face", "face pull"],
    "band-pull-apart": ["oiseau avec elastique", "band pull apart", "ecartement elastique", "ecarte avec elastique", "ouverture des bras avec elastique"],
    "reverse-fly": ["oiseau avec halteres", "oiseau"],
    "muscle-up": ["muscle up"],
    "push-up": ["pompe", "pompes", "pompe classique", "push up", "pompe lestee", "pompes lestees"],
    "knee-push-up": ["pompe sur les genoux", "pompes sur les genoux", "pompes genoux", "knee push up"],
    "wall-push-up": ["pompe contre un mur", "pompes contre un mur", "pompes au mur"],
    "pike-push-up": ["pompe piquee", "pike push up", "pompes piquees"],
    "dip": ["dips", "dip", "dip avec poids du corps", "dips au poids du corps", "dips lestes", "dip leste"],
    "ring-dip": ["dips aux anneaux", "dips anneaux", "dip en suspension"],
    "bench-press": ["developpe couche avec barre", "developpe couche", "developpe couche barre", "bench press"],
    "bench-press-dumbbell": ["developpe couche avec halteres", "developpe avec halteres", "developpe couche halteres"],
    "overhead-press": ["developpe militaire avec barre", "developpe militaire", "developpe vertical", "overhead press"],
    "overhead-press-dumbbell": ["developpe militaire avec halteres", "developpe militaire halteres", "developpe epaules", "developpe epaules avec halteres", "developpe epaules halteres"],
    "overhead-press-band": ["developpe militaire avec elastique", "developpe epaules avec elastique"],
    "dumbbell-fly": ["ecarte couche avec halteres", "ecarte couche", "ecarte", "ecarte avec halteres"],
    "lateral-raise": ["elevation laterale avec halteres", "elevation laterale", "elevations laterales", "lateral raise"],
    "lateral-raise-band": ["elevation laterale avec elastique"],
    "dumbbell-curl": ["curl avec halteres", "curl", "curl halteres", "curl biceps", "biceps curl"],
    "dumbbell-curl-band": ["curl avec elastique"],
    "overhead-triceps-extension": ["extension triceps avec haltere", "extension triceps", "extension des triceps"],
    "external-rotation-band": ["rotation externe d epaule avec elastique", "rotation externe d epaule", "rotation externe de l epaule avec elastique"],
    "farmers-walk": ["marche du fermier", "farmer s walk", "port de charge"],
    "plank": ["planche", "gainage", "gainage planche", "planche abdominale", "gainage ventral", "gainage frontal", "plank"],
    "side-plank": ["planche laterale", "gainage lateral", "gainage planche laterale", "side plank"],
    "dead-bug": ["dead bug"],
    "bird-dog": ["bird dog", "bras et jambe opposes en equilibre", "bras et jambe opposes"],
    "pallof-press-band": ["pallof press avec elastique", "pallof press", "presse pallof", "resister a la rotation avec elastique"],
    "hollow-body": ["gainage creux", "hollow body", "hollow hold", "gainage hollow"],
    "mountain-climber": ["grimpeur", "mountain climber", "position grimpeur"],
    "crunch": ["crunch", "abdominaux"],
    "leg-raise": ["releve de jambes au sol", "releve de jambes"],
    "hanging-leg-raise": ["releve de jambes suspendu"],
    "hip-circles": ["cercles de hanche", "cercle de hanches debout", "cercles de hanches", "cercles de hanche debout", "hip circles"],
    "shoulder-circles": ["cercles d epaules", "cercles des epaules", "rotations d epaules"],
    "leg-swings": ["balancement des jambes avant et arriere", "balancement de jambe", "balancement des jambes", "leg swing"],
    "shoulder-dislocate-band": ["circumduction des epaules avec elastique", "circumduction des epaules"],
    "thoracic-rotation": ["rotation thoracique", "ouverture thoracique", "livre ouvert"],
    "cat-cow": ["etirement chat et vache", "chat vache", "chat et vache", "cat cow", "dos rond dos creux"],
    "child-pose": ["etirement posture de l enfant", "posture de l enfant", "child pose"],
    "ninety-ninety": ["etirement 90 90", "90 90", "hanches 90 90", "etirement fessier", "etirement des fessiers", "etirement du muscle piriforme", "etirement piriforme"],
    "hamstring-stretch": ["etirement ischio debout", "flexion buste avant", "flexion du buste avant", "etirement des ischio jambiers", "etirement ischio jambiers"],
    "hip-flexor-stretch": ["etirement flechisseur de la hanche en fente", "etirement des flechisseurs de la hanche en fente", "etirement du psoas", "etirement des flechisseurs de hanche", "etirement des flechisseurs de la hanche"],
    "quad-stretch": ["etirement des quadriceps", "etirement du quadriceps"],
    "calf-stretch": ["etirement du mollet", "etirement des mollets"],
    "chest-stretch-wall": ["etirement des pectoraux au mur", "etirement pectoraux au mur", "etirement de la poitrine", "etirement des pectoraux dans une porte"],
    "standing-side-stretch": ["etirement des obliques"],
}
ALIASES.update({name: motion for motion, names_ in LIBRARY.items() for name in names_})

def representatives():
    """The catalog exercise each motion stands for, for a name a motion's alias spells: drawn with what
    the motion draws first, then one of the hand-picked, then the lowest id. The sheet's « À propos »
    then names what the picture shows (« Tirage face à la poulie » read « cable pulldown » before)."""
    best = {}
    for cid, key in sorted(CATALOG.items()):
        gear = gear_of(names.get(cid, ("", ""))[1]) or "none"
        score = (gear != drawn_gear(M[key]), cid not in HANDPICKED, cid)
        if key not in best or score < best[key][0]: best[key] = (score, cid)
    return {key: cid for key, (_, cid) in best.items()}

def equipment_mismatches():
    out = []
    for cid, key in sorted(CATALOG.items()):
        gear = gear_of(names.get(cid, ("", ""))[1])
        drawn = drawn_gear(M[key])
        if gear in (None, "band", "none") or drawn in ("none", "band"): continue
        if gear != drawn: out.append(f"{cid} {names[cid][0]}: {names[cid][1]} drawn as {drawn} ({key})")
    return out

# ---- every motion settled as a body, then sampled as the app plays it ------------------------------
def stands_still(motion):
    """Both feet flat and unmoving for the whole repetition: what carries the body is known."""
    if joints(motion, 0)["pelvis"][1] < .55 or motion.get("lateral"): return False
    every = [joints(motion, i / 24) for i in range(25)]
    return all(j["ankle" + s_][1] < .1 and math.dist(j["ankle" + s_], every[0]["ankle" + s_]) < .05 for j in every for s_ in "LR")

def natural_feet(motion):
    """The feet are not drawn, but they carry the body. A foot flat on the floor stays as written; any
    other follows its shin, pointed or flexed as written but no further than an ankle goes."""
    frames = [(k, posed(motion, k["p"], k["d"])) for k in motion["keys"]]
    facing = joint_findings(motion, [i / 12 for i in range(12)])[1]
    keys = [dict(k, d=dict(k["d"])) for k, _ in frames]
    for s_, sx in (("L", ""), ("R", "R")):
        reads = []
        for k, j in frames:
            foot, up = norm(sub(j["toe" + s_], j["ankle" + s_])), norm(sub(j["knee" + s_], j["ankle" + s_]))
            reads.append((foot, up, arcsine(dot(foot, up)), j["ankle" + s_][1] < .1 and abs(foot[1]) < .35))
        if all(flat and -60 < bend < 42 for _, _, bend, flat in reads):
            for k, (foot, *_) in zip(keys, reads): k["d"]["foot" + sx] = foot
            continue
        for k, (_, j), (_, up, bend, _) in zip(keys, frames, reads):
            trunk = norm(sub(j["chest"], j["pelvis"])); left = [facing * c for c in norm(motion.get("lateral", [0, 0, 1]))]
            front = cross(trunk, left); thigh = norm(sub(j["knee" + s_], j["hip" + s_]))
            ahead = swing(swing(front, [-c for c in trunk], thigh), thigh, [-c for c in up])
            ahead = norm(ahead); low = max((.015 - j["ankle" + s_][1]) / L["foot"], -1)
            def bent(a): return add([c * math.cos(math.radians(a)) for c in ahead], up, math.sin(math.radians(a)))
            # The toes stop at the floor: the nearest angle the ankle has that keeps them on it.
            want = min(max(bend, -60), 25)
            least = -89 if j["knee" + s_][1] < .2 and j["ankle" + s_][1] < .2 else -60  # kneeling or face down, the foot lies flat
            foot = bent(min((a / 2 for a in range(2 * least, 81)), key=lambda a: (max(low - bent(a)[1], 0), abs(a - want))) if bent(want)[1] < low else want)
            k["d"]["foot" + sx] = foot
    return dict(motion, keys=keys, linear=True)

THIN = .002  # how far a joint may stray from the solved frames once most of them are dropped, in metres
def thinned(motion):
    """The frames a straight line between their neighbours cannot stand for: what the file ships."""
    n = frames_of(motion); dense = []
    for i in range(n + 1):
        p, d = pose(motion, i / n); dense.append((i / n, p, d, list(posed(motion, p, d).values())))
    def fits(i, k):
        for q in range(i + 1, k):
            r = (q - i) / (k - i)
            if any(math.dist(lerp(a, b, r), c) > THIN for a, b, c in zip(dense[i][3], dense[k][3], dense[q][3])): return False
        return True
    kept, i = [0], 0
    while i < n:
        k = i + 1
        while k < n and k - i < 40 and fits(i, k + 1): k += 1
        kept.append(k); i = k
    names = sorted({name for f in dense for name in f[2]})
    def value(f, name): v = f[2][name] if name in f[2] else lateral_mirror(motion, f[2][name[:-1]]); return v if name in ("lift", "twist") else norm(v)
    keys = [{"t": round(dense[q][0], 4), "p": [round(c, 4) + 0.0 for c in dense[q][1]],
             "d": {name: [round(c, 4) + 0.0 for c in value(dense[q], name)] for name in names}} for q in kept]
    # A right side that is the left's mirror all along is not written: the app mirrors it.
    for name in [x for x in names if x.endswith("R")]:
        if all(math.dist(k["d"][name], lateral_mirror(motion, k["d"][name[:-1]])) < .0006 for k in keys):
            for k in keys: del k["d"][name]
    return dict(motion, keys=keys, linear=True)

for name in M:
    if stands_still(M[name]): M[name] = planted(M[name])
    if not M[name].get("linear"): M[name] = dict(M[name], keys=[dict(zip(("t", "p", "d"), (i / frames_of(M[name]), *pose(M[name], i / frames_of(M[name]))))) for i in range(frames_of(M[name]) + 1)], linear=True)
    M[name] = thinned(natural_feet(M[name]))

# ---- checks --------------------------------------------------------------------------------
problems = []
PLANTED = {"romanian-deadlift", "good-morning", "front-squat", "kettlebell-swing", "overhead-press", "barbell-curl",
           "upright-row", "front-raise", "reverse-fly", "deadlift", "back-squat", "bodyweight-squat", "goblet-squat", "split-squat", "barbell-lunge",
           "push-up", "glute-bridge", "hip-thrust", "barbell-row", "dumbbell-curl", "lateral-raise"}
for name, motion in M.items():
    ts = [k["t"] for k in motion["keys"]]
    if ts[0] != 0 or ts[-1] != 1 or ts != sorted(ts): problems.append(f"{name}: keys not 0…1 rising")
    lowest = {}
    feet = {"ankleL": [], "ankleR": []}
    for i in range(25):
        j = joints(motion, i / 24)
        for part, pt in j.items():
            lowest[part] = min(lowest.get(part, 9), pt[1])
        for a in feet: feet[a].append(j[a])
    for part, y in lowest.items():
        if y < -0.04: problems.append(f"{name}: {part} under the floor ({y:.2f})")
    if name in PLANTED:
        for a, pts in feet.items():
            drift = max(math.dist(p, pts[0]) for p in pts)
            if drift > 0.08: problems.append(f"{name}: {a} slides {drift:.2f} m")
for cid, key in list(CATALOG.items()) + list(ALIASES.items()):
    if key not in M: problems.append(f"{cid} → unknown motion {key}")

# The body has a front (docs/adr/0092): these are done belly down, or on the other side, where a trunk
# laid towards the back would be drawn belly up.
OVER = {"knee-push-up", "pike-push-up", "ball-pull-in", "bear-crawl", "bird-dog", "cat-cow", "child-pose", "clamshell", "cobra", "leg-curl", "mountain-climber", "planche",
        "plank", "push-up", "push-up-on-ball", "quadruped-hip-extension", "side-leg-raise", "side-plank", "thoracic-rotation"}
for name in OVER: M[name]["over"] = True

# Two files: lists only need which motion draws an exercise (the small one, read at once); the
# poses are read when a demonstration is shown, or ahead, off the main thread.
path = sys.argv[1] if len(sys.argv) > 1 else "scripts/animation/intent.json"
with open(path, "w") as f:
    json.dump({"motions": M}, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
if len(sys.argv) <= 1:
    with open("SHARPIT-APP/Resources/exercise-catalog.json", "w") as f:
        json.dump({"catalog": CATALOG, "aliases": ALIASES, "exercises": representatives()}, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
print(len(M), "motions,", len(CATALOG), "catalog ids,", sum(len(json.dumps(v, separators=(",", ":"))) for v in M.values()) // len(M), "bytes avg")
problems += sorted(set(REACH))
for name, motion in M.items(): problems += sorted(collisions(name, motion))
print("\n".join(problems) or "no problems")
mismatches = equipment_mismatches()
print(len(mismatches), "exercises drawn with other equipment than the catalog's (list: EXERCISE_MISMATCHES=1)")
if os.environ.get("EXERCISE_MISMATCHES") or mismatches: print("\n".join(mismatches))
# Every catalog exercise is drawn with what the catalog says it is done with (the athlete's audit,
# 2026-11-30): a new mismatch fails the run instead of shipping.
# Joints, supports, balance, flight and jolts, on every frame of every motion (docs/adr/0088).
findings = review(M)
for name, found in findings.items():
    for _, text in found.values(): print(f"{name}: {text}")
print(sum(map(len, findings.values())), "findings in the biomechanics review")
if mismatches or problems or findings: sys.exit(1)
