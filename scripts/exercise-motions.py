"""Run from SHARPIT-APP/: python3 scripts/exercise-motions.py. Writes scripts/animation/intent.json, what each movement means — the poses the app plays are worked out from it by scripts/animation — and checks every pose with the app's own
forward kinematics (Mannequin.bones): nothing under the floor, planted feet and hands kept still."""
import json, math, os, re, sys

L = {"torso": .5, "neck": .1, "upperArm": .28, "forearm": .27, "thigh": .42, "shin": .42, "foot": .2, "hand": .09}
SH, HH = .19, .1

def norm(v):
    n = math.sqrt(sum(c * c for c in v))
    return [c / n for c in v] if n > 1e-4 else [0, -1, 0]

def add(a, b, k=1.0): return [a[i] + b[i] * k for i in range(3)]

def arc(s, t, e):
    """A segment turns about its joint: its direction sweeps an arc (as the app's Mannequin.arc)."""
    a, b = norm(s), norm(t)
    c = max(min(sum(a[i] * b[i] for i in range(3)), 1), -1)
    if c <= -.995 or c >= .9999: return [a[i] + (b[i] - a[i]) * e for i in range(3)]
    ang = math.acos(c)
    return [(math.sin((1 - e) * ang) * a[i] + math.sin(e * ang) * b[i]) / math.sin(ang) for i in range(3)]

def turn(v, axis, angle):
    """`v` turned about `axis` by `angle` radians (Rodrigues; as the app's simd_quatf.act)."""
    if not angle: return list(v)
    k = norm(axis); c, s_ = math.cos(angle), math.sin(angle); kv = sum(k[i] * v[i] for i in range(3))
    cr = [k[1] * v[2] - k[2] * v[1], k[2] * v[0] - k[0] * v[2], k[0] * v[1] - k[1] * v[0]]
    return [v[i] * c + cr[i] * s_ + k[i] * kv * (1 - c) for i in range(3)]

def rotate_with(v, a, b):
    """`v` turned by the rotation taking unit `a` to unit `b` (as simd_quatf(from:to:))."""
    axis = [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
    s_ = math.sqrt(dot(axis, axis))
    return turn(v, axis, math.atan2(s_, dot(a, b))) if s_ > 1e-6 else list(v)

def handle_axis(forearm, lat, neutral):
    """A dumbbell's handle across the forearm (as the app's Mannequin.handleAxis)."""
    f = norm(forearm)
    if neutral: v = [lat[1] * f[2] - lat[2] * f[1], lat[2] * f[0] - lat[0] * f[2], lat[0] * f[1] - lat[1] * f[0]]
    else:
        k = sum(lat[i] * f[i] for i in range(3)); v = [lat[i] - k * f[i] for i in range(3)]
    return norm(v) if math.sqrt(sum(c * c for c in v)) > 1e-4 else ([1, 0, 0] if neutral else lat)

def pose(m, phase):
    keys = m["keys"]
    nxt = next((i for i, k in enumerate(keys) if k["t"] >= phase), None)
    if nxt is None or nxt == 0: k = keys[0] if nxt == 0 else keys[-1]; return k["p"], k["d"]
    a, b = keys[nxt - 1], keys[nxt]
    r = (phase - a["t"]) / max(b["t"] - a["t"], 1e-9); e = r if m.get("linear") else r * r * (3 - 2 * r)
    d = {}
    for n in set(a["d"]) | set(b["d"]):
        s = a["d"].get(n, b["d"].get(n)); t = b["d"].get(n, s)
        d[n] = [s[i] + (t[i] - s[i]) * e for i in range(3)] if n in ("lift", "twist") else arc(s, t, e)
    return [a["p"][i] + (b["p"][i] - a["p"][i]) * e for i in range(3)], d

def joints(m, phase):
    p, d = pose(m, phase)
    lat = norm(m.get("lateral", [0, 0, 1]))
    def dirn(seg, right):
        if right and seg + "R" in d: return norm(d[seg + "R"])
        v = norm(d.get(seg, [0, -1, 0]))
        if right:
            dot = sum(v[i] * lat[i] for i in range(3)); v = [v[i] - 2 * dot * lat[i] for i in range(3)]
        return v
    j = {"pelvis": p}
    chest = add(p, dirn("torso", False), L["torso"]); j["chest"] = chest
    lift = d.get("lift", [0])[0]  # a shrug: both shoulders raised along the trunk
    across = turn(lat, dirn("torso", False), d.get("twist", [0])[0])  # a torso rotation: the shoulders turn, the hips stay
    j["head"] = add(chest, dirn("neck", False), .22)  # the head's centre, as MannequinRig places it
    for side, right in (("L", False), ("R", True)):
        s = -1 if right else 1
        sh = add(add(chest, across, s * SH), dirn("torso", False), lift); el = add(sh, dirn("upperArm", right), L["upperArm"]); j["shoulder" + side] = sh
        wr = add(el, dirn("forearm", right), L["forearm"]); j["wrist" + side] = wr; j["elbow" + side] = el
        # A written « hand » bends the wrist: what is held rides its end (the app's Mannequin.bones).
        j["hand" + side] = add(wr, dirn("hand", right), L["hand"]) if ("hand" in d or "handR" in d) else wr
        hip = add(p, lat, s * HH); kn = add(hip, dirn("thigh", right), L["thigh"]); j["hip" + side] = hip
        an = add(kn, dirn("shin", right), L["shin"]); j["knee" + side] = kn; j["ankle" + side] = an
        j["toe" + side] = add(an, dirn("foot", right), L["foot"])
    return j


def sub(a, b): return [a[i] - b[i] for i in range(3)]
def lerp(a, b, k): return [a[i] + (b[i] - a[i]) * k for i in range(3)]
def dot(a, b): return sum(a[i] * b[i] for i in range(3))

def two_bone(root, target, l1, l2, hint):
    """Directions of the two segments from root to target, bending toward hint."""
    d = sub(target, root); dist = min(math.sqrt(dot(d, d)), l1 + l2 - 1e-3); u = norm(d)
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist); h = math.sqrt(max(l1 * l1 - a * a, 0))
    perp = sub(hint, [u[i] * dot(hint, u) for i in range(3)]); perp = norm(perp)
    mid = [root[i] + u[i] * a + perp[i] * h for i in range(3)]
    end = [root[i] + u[i] * dist for i in range(3)]
    return norm(sub(mid, root)), norm(sub(end, mid))

REACH = []

def planted(base, feet=True, hands=False, knee=(1, 0, .15), elbow=(0, 0, 1), samples=11, hand_target=None, foot_target=None):
    """Resamples a motion, solving legs (and/or arms) so the ankles (hands) stay where t=0 put them.
    `hand_target(joints, side_sign, t)` gives the hands something to hold instead: a fixed bar the body
    moves under, or a bar the body carries."""
    start = joints(base, 0)
    keys = []
    for i in range(samples):
        t = i / (samples - 1)
        p, d = pose(base, t); d = {k: list(v) for k, v in d.items()}
        j = joints(base, t)
        lat = [0, 0, 1]
        for side, s in (("L", 1), ("R", -1)):
            suffix = "" if side == "L" else "R"
            if feet is True or feet == side or foot_target:  # « L »: only the left foot stays put (a step-up)
                hip = add(p, lat, s * HH)
                hint = [knee[0], knee[1], knee[2] * s]
                ankle = foot_target(j, s, t) if foot_target else start["ankle" + side]
                d["thigh" + suffix], d["shin" + suffix] = two_bone(hip, ankle, L["thigh"], L["shin"], hint)
            if hands or hand_target:
                shoulder = j["shoulder" + side]
                hint = [elbow[0], elbow[1], elbow[2] * s]
                goal = hand_target(j, s, t) if hand_target else start["hand" + side]
                if math.dist(shoulder, goal) > L["upperArm"] + L["forearm"] + .01:
                    REACH.append(f"{[p_['kind'] for p_ in base['props']]} {base['duration']}s: hand cannot reach its grip at t={t:.1f} ({math.dist(shoulder, goal):.2f} m)")
                d["upperArm" + suffix], d["forearm" + suffix] = two_bone(shoulder, goal, L["upperArm"], L["forearm"], hint)
            # Asymmetric pieces now written for the right too: keep its foot as the base wrote it.
            if feet is True and "foot" + suffix not in d and suffix: d["footR"] = d.get("foot", [1, 0, 0])
        keys.append({"t": round(t, 4), "p": [round(c, 4) for c in p], "d": {k: [round(c, 4) for c in v] for k, v in d.items()}})
    out = dict(base); out["keys"] = keys; out["linear"] = True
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
              footR=[.95, -.3, 0])
split_low = w(STAND, thigh=[.95, -.3, .04], shin=[0, -1, 0], thighR=[0, -1, -.04], shinR=[-.95, -.3, 0], footR=[1, -.2, 0])
M["split-squat"] = m(2.6, ["thigh"], [], cycle(split_top, split_low, [0, .8, 0], [0, .61, 0]))
M["barbell-lunge"] = m(2.6, ["thigh"], [{"kind": "barbellOnBack", "at": [-.06, .04, 0]}],
                       cycle(w(split_top, **back_arms), w(split_low, **back_arms), [0, .8, 0], [0, .61, 0]))
bulg_top = w(STAND, thigh=[.475, -.88, .04], shin=[.475, -.88, 0], thighR=[-.25, -.97, -.04], shinR=[-1, .1, 0], footR=[-.3, .95, 0])
bulg_low = w(STAND, thigh=[.95, -.3, .04], shin=[0, -1, 0], thighR=[-.1, -1, -.04], shinR=[-.83, .55, 0], footR=[-.2, .98, 0])
# The bottom goes low enough that the back knee nearly brushes the floor: the picture shows it.
M["bulgarian-split-squat"] = m(2.6, ["thigh"], [{"kind": "bench", "at": [-.5, .42, 0], "size": [.4, .06, .35]}],
                               cycle(bulg_top, w(bulg_low, torso=[.15, .99, 0], neck=[.2, .98, 0]), [0, .8, 0], [.03, .54, 0]))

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
M["sit-up"] = m(2.6, ["torso"], [{"kind": "mat", "at": [0, .01, 0], "size": [1.7, .02, .6]}],
                cycle(floor_back, w(floor_back, torso=[.2, 1, 0], neck=[.3, 1, 0]), [0, .12, 0], [0, .12, 0]))

# Curl, lateral raise — standing, dumbbells.
M["dumbbell-curl"] = m(2.2, ["upperArm"], [{"kind": "dumbbells"}],
                       cycle(w(STAND, upperArm=[0, -1, .1], forearm=[.05, -1, .06]), w(STAND, upperArm=[.05, -1, .1], forearm=[.15, 1, .02]),
                             [0, .9, 0], [0, .9, 0]))
M["lateral-raise"] = m(2.4, ["upperArm"], [{"kind": "dumbbells"}],
                       cycle(w(STAND, upperArm=[0, -1, .15], forearm=[.05, -1, .15]), w(STAND, upperArm=[0, -.05, 1], forearm=[.05, -.05, 1]),
                             [0, .9, 0], [0, .9, 0]))

# Plank — on the forearms, the body a straight line, breathing.
plank = {"torso": [-1, .05, 0], "neck": [-1, .1, 0], "upperArm": [0, -1, 0], "forearm": [-1, -.02, -.1],
         "thigh": [1, -.25, .05], "shin": [1, -.25, 0], "foot": [.7, -.55, 0]}
M["plank"] = m(3.0, ["torso"], [{"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .6]}],
               [(0, [0, .33, 0], plank), (.5, [0, .35, 0], plank), (1, [0, .33, 0], plank)], still=.5)

# Pull-up — hanging, pulled until the chin clears the bar.
hang = {"torso": [0, 1, 0], "neck": [.05, 1, 0], "upperArm": [0, 1, .3], "forearm": [0, 1, .3],
        "thigh": [.15, -1, .05], "shin": [-.3, -1, 0], "foot": [.4, -1, 0]}
pulled = w(hang, torso=[-.15, 1, 0], upperArm=[0, -.3, .95], forearm=[0, .91, -.41])
M["pull-up"] = m(2.6, ["upperArm", "torso"], [{"kind": "pullUpBar"}], cycle(hang, pulled, [0, 1.125, 0], [0, 1.5, 0]))

# Push-up — hands under the shoulders, the body lowered as one line.
pu_top = {"torso": [-.953, .3, 0], "neck": [-.95, .35, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .05],
          "thigh": [.953, -.3, .04], "shin": [.953, -.3, 0], "foot": [.7, -.6, 0]}
pu_low = w(pu_top, torso=[-1, .03, 0], neck=[-1, .1, 0], thigh=[1, -.03, .04], shin=[1, -.03, 0],
           upperArm=[.3, -.25, .92], forearm=[-.09, -.47, -.88])
M["push-up"] = m(2.2, ["upperArm", "torso"], [{"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .7]}],
                 cycle(pu_top, pu_low, [0, .43, 0], [-.04, .204, 0]))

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
quad = {"torso": [-1, .1, 0], "neck": [-.8, .6, 0], "upperArm": [0, -1, .05], "forearm": [0, -1, 0],
        "thigh": [0, -1, .05], "shin": [1, -.05, 0], "foot": [1, 0, 0]}
M["cat-cow"] = m(4.0, ["torso"], [{"kind": "mat", "at": [.05, .01, 0], "size": [1.5, .02, .6]}],
                 cycle(quad, w(quad, torso=[-1, .2, 0], neck=[-.6, -.8, 0]), [.25, .5, 0], [.25, .55, 0], hold=.15))

# Child's pose — kneeling, sitting back on the heels, arms long on the floor, breathing.
child = {"torso": [-.9, -.15, 0], "neck": [-.9, -.3, 0], "upperArm": [-1, -.3, .1], "forearm": [-1, -.1, .05],
         "thigh": [-.7, -.7, .15], "shin": [1, -.05, 0], "foot": [1, .3, 0]}
M["child-pose"] = m(4.0, ["torso"], [{"kind": "mat", "at": [-.1, .01, 0], "size": [1.5, .02, .7]}],
                    [(0, [.25, .32, 0], child), (.5, [.25, .36, 0], w(child, torso=[-.9, -.05, 0])), (1, [.25, .32, 0], child)])

# 90/90 — seated, the front leg across, the back leg to the side; the trunk leans over the front shin.
ninety = {"torso": [.1, 1, 0], "neck": [.1, 1, 0], "upperArm": [.2, -1, .3], "forearm": [.5, -.5, 0],
          "thigh": [1, 0, .25], "shin": [-.1, 0, -1], "foot": [-.1, 0, -1],
          "thighR": [0, 0, -1], "shinR": [-1, 0, 0], "footR": [-1, 0, 0],
          "upperArmR": [.2, -1, -.3], "forearmR": [.5, -.5, 0]}
M["ninety-ninety"] = m(4.0, ["thigh"], [{"kind": "mat", "at": [0, .01, -.2], "size": [1.4, .02, 1.2]}],
                       cycle(ninety, w(ninety, torso=[.6, .8, 0], neck=[.7, .7, 0]), [0, .12, 0], [0, .12, 0], hold=.15))

# Clamshell — lying on the right side, knees bent, the top knee opening.
shell = {"torso": [-1, 0, 0], "neck": [-1, 0, 0], "upperArm": [.9, .1, .3], "forearm": [.9, .1, .2],
         "upperArmR": [-.3, 0, .95], "forearmR": [-.9, .2, .1],
         "thigh": [.6, 0, .8], "shin": [.9, 0, -.4], "foot": [1, 0, 0],
         "thighR": [.6, 0, .8], "shinR": [.9, 0, -.4], "footR": [1, 0, 0]}
M["clamshell"] = m(2.4, ["thigh"], [{"kind": "mat", "at": [0, .01, .15], "size": [1.6, .02, .8]}],
                   cycle(shell, w(shell, thigh=[.5, .6, .62], shin=[.9, .2, -.4]), [0, .22, 0], [0, .22, 0]),
                   lateral=[0, 1, 0])

def grip(anchor, offset, half_width):
    """Hands on a bar the body carries: `offset` from a joint, `half_width` out to each side."""
    return lambda j, side, t=0: add(add(j[anchor], offset), [0, 0, 1], side * half_width)

def fixed(point, half_width):
    """Hands on something that does not move: the body moves around it."""
    return lambda j, side, t=0: [point[0], point[1], side * half_width]

for name in ["deadlift", "bodyweight-squat", "goblet-squat", "split-squat", "bulgarian-split-squat", "glute-bridge"]:
    M[name] = planted(M[name])
# The bar rides on the back: the hands hold it all the way down.
on_back = grip("chest", [-.06, .04, 0], .42)
for name in ["back-squat", "barbell-lunge"]:
    M[name] = planted(M[name], hand_target=on_back, elbow=(-.2, -1, .2))
M["hip-thrust"] = planted(M["hip-thrust"], hand_target=grip("pelvis", [-.05, .13, 0], .32), elbow=(0, .2, 1))
M["push-up"] = planted(M["push-up"], feet=False, hands=True, elbow=(.3, .2, 1))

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
    hand_target=on_back, elbow=(-.2, -1, .2))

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
climb_l = w(pu_top, **legs(tucked, straight))
climb_r = w(pu_top, **legs(straight, tucked))
# The legs cross under the hips: knees low, shins level, so no foot goes through the floor.
passing = {"thigh": [0, -1, .04], "shin": [1, 0, 0], "foot": [.9, .2, 0]}
climb_mid = w(pu_top, **legs(passing, passing))
M["mountain-climber"] = m(1.2, [], [{"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .7]}], keyed(
    (0, [0, .43, 0], climb_l), (.25, [0, .43, 0], climb_mid), (.5, [0, .43, 0], climb_r),
    (.75, [0, .43, 0], climb_mid), (1, [0, .43, 0], climb_l)), still=0)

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
def beat(t, hold=.1):
    """A repetition's shape: 0 at the start, 1 at its middle, held a moment at each end."""
    def smooth(r): return r * r * (3 - 2 * r)
    if t <= hold: return 0
    if t < .5: return smooth((t - hold) / (.5 - hold))
    if t <= .5 + hold: return 1
    return 1 - smooth((t - .5 - hold) / (.5 - hold))

def leg_front(j, y):
    """How far forward the legs reach at height y: a bar hangs in front of that."""
    xs = []
    for side in "LR":
        for a_, b_ in ((j["hip" + side], j["knee" + side]), (j["knee" + side], j["ankle" + side])):
            lo, hi = sorted((a_[1], b_[1]))
            if lo - .08 <= y <= hi + .08:
                k = 0 if abs(b_[1] - a_[1]) < 1e-6 else min(max((y - a_[1]) / (b_[1] - a_[1]), 0), 1)
                xs.append(a_[0] + (b_[0] - a_[0]) * k)
    return max(xs) if xs else max(j["hipL"][0], j["ankleL"][0])

def hanging(j, t=0):
    """A bar in straight arms: under the shoulders, pushed in front of the legs, never under the floor."""
    cx, cy = j["chest"][0], j["chest"][1]
    x, y = cx, cy - .53
    for _ in range(3):
        x = max(cx, leg_front(j, y) + .12)
        y = max(cy - math.sqrt(max(.53 ** 2 - (x - cx) ** 2, .01)), .21)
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
held("upright-row-dumbbell", lambda j, t: add(upright_path(j, t), [.09, 0, 0]), .17, (0, .5, 1))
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
M["front-squat"] = planted(M["front-squat"], hand_target=grip("chest", on_front, .3), elbow=(1, -.3, .2))

# Russian twist: the weight passes over the thighs, from one side to the other.
def twist_path(j, t):
    side = math.cos(2 * math.pi * t)
    return [.12, .5 + .1 * (1 - side * side), .15 * side]
M["russian-twist"] = planted(m(2.4, [], [MAT, {"kind": "kettlebell"}], keyed((0, FP, twist), (1, FP, twist))),
                             feet=False, samples=13, elbow=(0, -1, 0),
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
    feet=False, hand_target=on_back, elbow=(-.2, -1, .2))

# Shrug — straight arms, the shoulders drawn up to the ears.
M["shrug"] = planted(m(1.8, [], [{"kind": "barbell"}], cycle(
    w(STAND, lift=[0, 0, 0]), w(STAND, lift=[.08, 0, 0]), STOOD, STOOD)), feet=False, elbow=(-.2, -1, .3),
    hand_target=lambda j, side, t: add(add(hanging(j), [0, .08 * beat(t), 0]), [0, 0, 1], side * .3))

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
bd_low = w(bd_top, torso=[.05, 1, 0])
M["bench-dip"] = planted(m(2.4, [], [{"kind": "bench", "at": [-.45, .44, 0], "size": [.4, .06, .6]}],
                           cycle(bd_top, bd_low, [0, .5, 0], [.02, .27, 0])), hands=True, elbow=(-1, .2, .3))

# Jumping jack — feet and hands apart and back, a hop between.
jj_in = w(STAND, upperArm=[0, -1, .12], forearm=[0, -1, .1])
jj_out = w(STAND, thigh=[0, -.94, .33], shin=[0, -.96, .28], upperArm=[0, .85, .53], forearm=[0, .95, .3])
# Halfway, the arms are level: eased through it, they sweep the arc instead of cutting across it.
jj_mid = w(STAND, thigh=[0, -.97, .2], shin=[0, -.98, .17], upperArm=[0, 0, 1], forearm=[0, .1, 1])
M["jumping-jack"] = m(1.2, [], [], keyed((0, STOOD, jj_in), (.25, [0, .885, 0], jj_mid), (.5, [0, .87, 0], jj_out),
                                         (.75, [0, .885, 0], jj_mid), (1, STOOD, jj_in)), still=.5)

# Jump squat — down into the squat, up into the air, landing soft.
bw = [k for k in M["bodyweight-squat"]["keys"] if k["t"] <= .5]
air = mirrored(w(STAND, thigh=[0, -1, .04], shin=[0, -1, 0], foot=[.5, -.87, 0], upperArm=[.2, 1, .15], forearm=[.15, 1, .1]))
top0 = bw[0]
M["jump-squat"] = {"duration": 2.4, "props": [], "still": .5, "linear": True, "keys":
    [{"t": round(k["t"] * .9, 4), "p": k["p"], "d": k["d"]} for k in bw] +
    [{"t": .62, "p": [0, 1.12, 0], "d": air}, {"t": .72, "p": [0, 1.0, 0], "d": mirrored(w(air, upperArm=[.8, .6, .15], forearm=[.8, .6, .1]))},
     {"t": .84, "p": top0["p"], "d": top0["d"]}, {"t": 1, "p": top0["p"], "d": top0["d"]}]}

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

# Reverse crunch — on the back, knees bent, the hips curled off the floor.
rc_low = w(on_back_floor, thigh=[.1, 1, .05], shin=[1, 0, 0], foot=[1, .2, 0])
rc_top = w(on_back_floor, thigh=[-.45, .9, .05], shin=[.95, .3, 0], foot=[1, .4, 0])
M["reverse-crunch"] = m(2.2, [], [MAT], cycle(rc_low, rc_top, FP, [.02, .17, 0]))

# Dead bug — on the back, arms up, knees at 90°: one arm and the other leg go long, in turn.
db_n = mirrored(w(on_back_floor, upperArm=[0, 1, .15], forearm=[0, 1, .12], thigh=[0, 1, .1], shin=[1, 0, 0], foot=[1, .3, 0]))
db_a = w(db_n, upperArm=[-1, .12, .15], forearm=[-1, .1, .12], thighR=[1, .12, -.05], shinR=[1, .12, 0], footR=[1, .3, 0])
db_b = w(db_n, upperArmR=[-1, .12, -.15], forearmR=[-1, .1, -.12], thigh=[1, .12, .05], shin=[1, .12, 0], foot=[1, .3, 0])
M["dead-bug"] = m(3.2, [], [MAT], keyed((0, FP, db_n), (.25, FP, db_a), (.5, FP, db_n), (.75, FP, db_b), (1, FP, db_n)), still=.25)

# Side plank — on the right forearm, the body one straight line, breathing.
sp = {"torso": [-.94, .33, 0], "neck": [-.94, .33, 0], "upperArm": [0, 1, .05], "forearm": [0, 1, 0],
      "upperArmR": [0, -1, .1], "forearmR": [-.15, 0, 1],
      "thigh": [.94, -.33, .02], "shin": [.94, -.33, 0], "foot": [0, 0, 1],
      "thighR": [.94, -.33, -.02], "shinR": [.94, -.33, 0], "footR": [0, 0, 1]}
M["side-plank"] = m(3.0, [], [{"kind": "mat", "at": [.1, .01, .1], "size": [1.8, .02, .7]}],
                    [(0, [0, .375, 0], sp), (.5, [0, .355, 0], sp), (1, [0, .375, 0], sp)], lateral=[0, 1, 0])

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
    hand_target=on_back, elbow=(-.2, -1, .2))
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
box = {"kind": "block", "at": [.4, .125, .12], "size": [.45, .25, .26]}
M["step-up"] = planted(m(2.6, [], NEUTRAL + [box], cycle(su_low, su_top, [0, .87, 0], [.36, 1.12, 0])), feet="L", knee=(1, 0, .1))

# Side leg raise — lying on the right side, legs long, the top leg lifted.
sl = {"torso": [-1, 0, 0], "neck": [-1, 0, 0], "upperArm": [.9, .1, .3], "forearm": [.9, .1, .2],
      "upperArmR": [-.3, 0, .95], "forearmR": [-.9, .2, .1],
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

# Cobra — prone, the hands under the shoulders, the chest lifted on straight arms.
prone_legs = {"thigh": [1, -.02, .06], "shin": [1, 0, 0], "foot": [1, -.2, 0]}
M["cobra"] = planted(m(3.6, [], [{"kind": "mat", "at": [.1, .01, 0], "size": [1.8, .02, .7]}], cycle(
    w(prone_legs, torso=[-1, .05, 0], neck=[-1, .1, 0], upperArm=[0, -1, .1], forearm=[0, -1, 0]),
    w(prone_legs, torso=[-.6, .8, 0], neck=[-.3, .95, 0], upperArm=[0, -1, .1], forearm=[0, -1, 0]), [0, .12, 0], [0, .12, 0], hold=.15)),
    feet=False, hand_target=fixed([-.45, .08, 0], .27), elbow=(1, 0, .3))

# Standing hamstring stretch — legs long, the hips pushed back, the trunk folded from the hips, the
# hands sliding from the knees down to the ankles (redone on the athlete's audit, 2026-11-30: the head
# hung by the feet with the arms thrown back).
fold = w(STAND, thigh=[.1, -1, .05], shin=[-.04, -1, 0], foot=[1, -.05, 0])
fold_low = w(fold, torso=[.72, -.5, 0], neck=[.8, -.35, 0])
M["hamstring-stretch"] = planted(m(4.0, [], [], cycle(
    w(fold, torso=[.85, -.15, 0], neck=[.9, -.05, 0]), fold_low, [-.1, .86, 0], [-.14, .85, 0], hold=.15)),
    hand_target=lambda j, side, t: (lambda p_: [p_[0] + .11, p_[1] + .02, side * .17])(lerp(j["kneeL"], j["ankleL"], .1 + .75 * beat(t))),
    elbow=(.3, -.2, .35))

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
crouch = mirrored(w(STAND, torso=[.9, .45, 0], neck=[.9, .4, 0], upperArm=[.15, -1, .15], forearm=[0, -1, .05],
                    thigh=[.9, .2, .2], shin=[-.3, -.95, 0], foot=[1, 0, 0]))
plank_up = mirrored({"torso": [.953, .3, 0], "neck": [.95, .35, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .05],
                     "thigh": [-.953, -.3, .04], "shin": [-.953, -.3, 0], "foot": [-.7, -.6, 0]})
kick = mirrored(w(plank_up, thigh=[-.6, -.8, .04], shin=[-.9, -.42, 0], foot=[-.8, .15, 0]))
# Between the squat and the plank the knees pass under the hips, the shins level, clear of the floor.
tuck = mirrored(w(plank_up, thigh=[.1, -.99, .04], shin=[-1, .05, 0], foot=[-.6, .8, 0]))
half = mirrored(w(STAND, torso=[.6, .8, 0], neck=[.6, .8, 0], upperArm=[.4, -.9, .15], forearm=[.3, -.95, .05],
                  thigh=[.6, -.55, .15], shin=[-.2, -.98, 0], foot=[1, 0, 0]))
reach = mirrored(w(crouch, upperArm=[1, 0, .15], forearm=[1, .05, .1]))
arms_front = mirrored(w(STAND, upperArm=[1, 0, .12], forearm=[1, 0, .1]))
rise = mirrored(w(STAND, torso=[.3, .95, 0], neck=[.3, .95, 0], thigh=[.6, -.8, .1], shin=[-.25, -.97, 0], upperArm=[.6, .8, .15], forearm=[.5, .86, .1]))
stand_b = mirrored(w(STAND, upperArm=[0, -1, .12], forearm=[0, -1, .1]))
leap = mirrored(w(STAND, foot=[.5, -.87, 0], upperArm=[.15, 1, .15], forearm=[.1, 1, .1]))
M["burpee"] = m(4.2, [], [{"kind": "mat", "at": [-.2, .01, 0], "size": [1.8, .02, .7]}], keyed(
    (0, STOOD, stand_b), (.09, [-.1, .7, 0], half), (.18, [-.2, .38, 0], crouch), (.23, [-.19, .62, 0], tuck), (.29, [-.18, .58, 0], kick), (.36, [-.19, .45, 0], plank_up),
    (.48, [-.19, .45, 0], plank_up), (.55, [-.18, .58, 0], kick), (.61, [-.19, .62, 0], tuck), (.67, [-.2, .38, 0], crouch),
    (.73, [-.17, .5, 0], reach), (.79, [-.1, .8, 0], rise), (.86, [0, 1.1, 0], leap), (.93, [0, .95, 0], arms_front), (1, STOOD, stand_b)), still=.36)
M["burpee"]["linear"] = True  # many short keys: eased, the body would stall at each one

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
    w(kneel, torso=[.15, .99, 0], neck=[.2, .98, 0]), w(kneel, torso=[.85, -.4, 0], neck=[.8, -.6, 0]), [0, .49, 0], [-.05, .49, 0])),
    feet=False, elbow=(1, -.3, .5), hand_target=lambda j, side, t: add(j["head"], [.12, -.04, side * .12]))

# Cable crossover — two high pulleys, the hands brought down and together in front of the hips.
# The hands go from wide and high to together in front of the hips.
M["cable-crossover"] = planted(m(2.6, [], [{"kind": "cable", "at": [-.05, 2.05, .95]}], cycle(
    w(STAND, torso=[.22, .97, 0], neck=[.25, .97, 0]), w(STAND, torso=[.28, .96, 0], neck=[.3, .95, 0]), STOOD, STOOD)), feet=False, elbow=(0, .4, 1),
    hand_target=lambda j, side, t: add(lerp(add(j["chest"], [-.02, .15, 0]), add(j["chest"], [.42, -.32, 0]), beat(t)), [0, 0, 1], side * (.5 - .44 * beat(t))))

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
    [(0, LP, lp_body), (.5, LP, lp_body), (1, LP, lp_body)]), feet=False, hands=True, samples=13,
    foot_target=press_feet, knee=(-.5, 1, .2))

# Lying leg curl — prone on the bench, the pad behind the ankles curled up to the seat.
lc = {"torso": [-1, .03, 0], "neck": [-1, .15, 0], "upperArm": [.1, -1, .25], "forearm": [-.2, -1, 0], "thigh": [1, -.04, .06], "foot": [1, -.2, 0]}
M["leg-curl"] = m(2.4, [], [{"kind": "bench", "at": [-.05, .5, 0], "size": [1.3, .07, .36]},
                            {"kind": "footplate", "at": [-.06, .07, 0], "size": [.1, .1, .5]}], cycle(
    w(lc, shin=[1, 0, 0]), w(lc, shin=[-.3, .95, 0], foot=[-.4, .9, 0]), [0, .62, 0], [0, .62, 0]))

# Leg extension — seated against the back pad, the shins lifted from hanging to level.
le = w(UPRIGHT_SEAT, upperArm=[.1, -1, .25], forearm=[.6, -.8, .05])
M["leg-extension"] = m(2.4, [], [machine_seat, machine_back, {"kind": "footplate", "at": [.08, .02, 0], "size": [.1, .1, .5]}], cycle(
    w(le, shin=[-.15, -.99, 0], foot=[1, -.1, 0]), w(le, shin=[1, .08, 0], foot=[.1, 1, 0]), SEATED, SEATED))

# Chest press — seated upright, the handles pushed forward from beside the chest.
M["chest-press-machine"] = m(2.4, [], [machine_seat, machine_back], cycle(
    w(UPRIGHT_SEAT, upperArm=[-.45, -.2, .87], forearm=[1, 0, .02]), w(UPRIGHT_SEAT, upperArm=[1, 0, .2], forearm=[1, 0, .05]), SEATED, SEATED))

# Shoulder press — seated upright, the handles pressed from the shoulders to overhead.
M["shoulder-press-machine"] = m(2.4, [], [machine_seat, machine_back], cycle(
    w(UPRIGHT_SEAT, upperArm=[.1, -.6, .8], forearm=[0, 1, 0]), w(UPRIGHT_SEAT, upperArm=[0, 1, .35], forearm=[0, 1, .1]), SEATED, SEATED))

# Hip abduction — seated, the knees pushed apart against the pads, and back.
M["hip-abduction-machine"] = m(2.2, [], [machine_seat, machine_back], cycle(
    w(UPRIGHT_SEAT, upperArm=[.1, -1, .3], forearm=[.7, -.7, 0], thigh=[1, -.05, .08]),
    w(UPRIGHT_SEAT, upperArm=[.1, -1, .3], forearm=[.7, -.7, 0], thigh=[.85, -.05, .55], shin=[0, -1, .1]), SEATED, SEATED))

# ---- a bar is rigid: the hands ride it, it does not slide in them (the athlete's remark, 2026-11-28) ---
def bezier(a, c, b, k):
    """A point along a curved bar path: from a to b, pulled toward c."""
    return [(1 - k) ** 2 * a[i] + 2 * (1 - k) * k * c[i] + k * k * b[i] for i in range(3)]

def bar_path(start, end, bulge=(0, 0, 0)):
    """A bar from `start` (t=0) to `end` (the repetition's middle) and back, bowed by `bulge`."""
    ctrl = add(lerp(start, end, .5), list(bulge))
    return lambda j, t: bezier(start, ctrl, end, beat(t))

# Bench press: from straight arms over the shoulders to the lower chest, in a slight J.
jb = joints(M["bench-press"], 0)
sh = lerp(jb["shoulderL"], jb["shoulderR"], .5)
held("bench-press", bar_path([sh[0] + .02, sh[1] + .48, 0], [sh[0] + .16, sh[1] + .15, 0], (.04, 0, 0)), .4, (.2, -1, .8))

# Incline press: the same, the bar from over the shoulders to the upper chest.
ji = joints(M["incline-bench-press"], 0)
si = lerp(ji["shoulderL"], ji["shoulderR"], .5); front = rot([0, 1, 0], INC); down_body = rot([1, 0, 0], INC)
held("incline-bench-press", bar_path(add(si, [0, 1, 0], .47), add(add(si, front, .15), down_body, .06), (.03, 0, 0)), .4, (.2, -1, .8))

# Overhead press: from the collarbones up past the face — the bar goes round the chin — to overhead.
def press_path(j, t):
    c = j["chest"]
    return bezier([c[0] + .17, c[1] + .03, 0], [c[0] + .27, c[1] + .3, 0], [c[0] + .03, c[1] + .51, 0], beat(t))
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
    w(ball_seat, upperArm=[0, -1, .15], forearm=[.75, -.3, .1]), w(ball_seat, upperArm=[.05, -1, .15], forearm=[.15, 1, .02]), BALL_SEAT, BALL_SEAT))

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
be_legs = {"thigh": [-.67, -.74, .06], "shin": [-.67, -.74, 0], "foot": [-.9, -.3, 0], "upperArm": [-.3, -.95, .25], "forearm": [.5, .3, -.8]}
M["ball-back-extension"] = m(2.6, [], [ball_at([.08, .275, 0], .55)], cycle(
    w(be_legs, torso=[1, .1, 0], neck=[1, .2, 0]), w(be_legs, torso=[.85, -.25, 0], neck=[.75, -.45, 0]), [-.1, .72, 0], [-.1, .72, 0]))

# Pull-in on the ball — a plank on the hands, shins on the ball, the knees drawn in rolling it.
pi_plank = {"torso": [-.97, -.2, 0], "neck": [-.95, -.1, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .05], "foot": [.3, -.95, 0]}
def pull_in_feet(j, side, t):
    return add(lerp([.84, .63, 0], [.42, .66, 0], beat(t)), [0, 0, 1], side * .1)
M["ball-pull-in"] = planted(m(2.4, [], [feet_ball()], cycle(
    w(pi_plank, thigh=[1, -.05, .05], shin=[1, 0, 0]), w(pi_plank, torso=[-.9, -.42, 0], thigh=[-.2, -.97, .05], shin=[1, 0, 0]), [0, .67, 0], [.02, .78, 0])),
    feet=False, hands=True, foot_target=pull_in_feet, knee=(-1, -1, .1), elbow=(.3, .2, 1))

# Hamstring curl on the ball — on the back, heels on the ball, hips up, the ball curled in.
hc = {"torso": [-.96, -.28, 0], "neck": [-1, .1, 0], "upperArm": [1, -.05, .3], "forearm": [1, 0, .1], "foot": [.3, .95, 0]}
def curl_feet(j, side, t):
    return add(lerp([.82, .62, 0], [.45, .62, 0], beat(t)), [0, 0, 1], side * .1)
M["ball-leg-curl"] = planted(m(2.4, [], [feet_ball()], cycle(
    w(hc, thigh=[.98, .2, .05], shin=[.98, .2, 0]), w(hc, torso=[-.9, -.44, 0], thigh=[.6, .8, .05], shin=[.6, -.8, 0]), [0, .44, 0], [0, .6, 0])),
    feet=False, foot_target=curl_feet, knee=(0, 1, .1))

# Push-up with the hands on a ball (a gym ball, a Bosu or a medicine ball): an incline push-up.
ib_top = {"torso": [-.85, .53, 0], "neck": [-.8, .6, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .05],
          "thigh": [.85, -.53, .04], "shin": [.85, -.53, 0], "foot": [.7, -.7, 0]}
ib_low = w(ib_top, torso=[-.92, .38, 0], thigh=[.92, -.38, .04], shin=[.92, -.38, 0])
M["push-up-on-ball"] = planted(m(2.2, [], [ball_at([-.48, .2, 0], .4)], cycle(ib_top, ib_low, [0, .7, 0], [-.04, .52, 0])),
                               feet=True, knee=(1, 1, .1), hand_target=fixed([-.5, .45, 0], .14), elbow=(.3, .2, 1))

# Medicine ball slam — the ball overhead, then thrown down hard in front of the feet.
slam_top = w(STAND, torso=[-.08, 1, 0], upperArm=[.15, .99, .1], forearm=[.15, .99, .05])
slam_low = w(STAND, torso=[.75, .66, 0], neck=[.8, .6, 0], thigh=[.55, -.83, .1], shin=[-.25, -.97, 0], upperArm=[.55, -.83, .1], forearm=[.5, -.86, .05])
M["medicine-ball-slam"] = planted(m(1.8, [], [{"kind": "medicineBall", "at": [.08, 0, 0]}], cycle(slam_top, slam_low, STOOD, [-.12, .72, 0], hold=.05)), elbow=(0, .3, 1))
M["medicine-ball-slam"]["props"][0]["at"] = [.08, 0, 0]

# Medicine ball chest pass — the ball at the chest, pushed straight out and caught back.
cp = w(STAND, thigh=[.12, -.99, .1], shin=[-.1, -1, 0])
M["medicine-ball-chest-pass"] = m(1.6, [], [{"kind": "medicineBall", "at": [.12, 0, 0]}], cycle(
    w(cp, upperArm=[-.2, -.5, .84], forearm=[1, .15, -.3]), w(cp, upperArm=[1, .05, .12], forearm=[1, .05, .02]), [-.02, .89, 0], [-.02, .89, 0], hold=.05))

# Ab wheel rollout — kneeling, the wheel under the shoulders, rolled out until the body is long.
wheel_kneel = {"neck": [.9, .4, 0], "shin": [-1, 0, 0], "foot": [-1, .2, 0]}
M["ab-wheel-rollout"] = planted(m(2.8, [], [{"kind": "wheel"}, {"kind": "mat", "at": [.3, .01, 0], "size": [1.6, .02, .6]}], cycle(
    w(wheel_kneel, torso=[.9, .44, 0], thigh=[0, -1, .05]), w(wheel_kneel, torso=[1, .05, 0], neck=[1, .15, 0], thigh=[-.83, -.55, .05]), [0, .5, 0], [.35, .3, 0])),
    feet=False, hand_target=path([.5, .17, 0], [1.3, .17, 0], .14), elbow=(-1, 0, .2))

# Olympic lifts: the bar rides the hands from the floor or the hang to the shoulders or overhead.
def rack(j): return add(j["chest"], on_front)
def overhead(j): return add(j["chest"], [.02, .51, 0])
def past_face(j): return add(j["chest"], [.27, .3, 0])  # the bar goes round the chin
def past_hips(j): return add(j["pelvis"], [.25, .05, 0])
def staged(points, half=.3):
    """A bar path through stages: [(t, f(joints)), …], eased between them; the hands `half` out."""
    def target(j, side, t):
        for (t0, f0), (t1, f1) in zip(points, points[1:]):
            if t0 <= t <= t1:
                k = (t - t0) / max(t1 - t0, 1e-6); k = k * k * (3 - 2 * k)
                return add(lerp(f0(j), f1(j), k), [0, 0, 1], side * half)
        return add(points[-1][1](j), [0, 0, 1], side * half)
    return target
front_rack = {"upperArm": [.9, -.25, .25], "forearm": [-.9, .35, -.15]}
tall = w(STAND, foot=[.85, -.5, 0])
catch_rack = w(SQ_LOW, torso=[.25, .97, 0], neck=[.3, .95, 0], thigh=[.8, -.55, .2], shin=[-.3, -.95, 0], **front_rack)
CLEAN_PATH = [(0, hanging), (.25, hanging), (.42, rack), (.6, rack), (.8, hanging), (1, hanging)]
M["power-clean"] = planted(m(3.6, [], [{"kind": "barbell"}], keyed(
    (0, [-.05, .6, 0], dl_floor), (.25, [.05, .95, 0], tall), (.42, [-.1, .72, 0], catch_rack), (.6, [0, .9, 0], w(STAND, **front_rack)),
    (.8, [0, .9, 0], w(STAND, upperArm=[0, -1, .1], forearm=[0, -1, .04])), (1, [-.05, .6, 0], dl_floor))),
    hand_target=staged(CLEAN_PATH), elbow=(.35, -.1, 1), samples=97)
M["push-jerk"] = planted(m(2.6, [], [{"kind": "barbell"}], keyed(
    (0, STOOD, w(STAND, **front_rack)), (.15, [-.04, .82, 0], w(STAND, thigh=[.35, -.94, .1], shin=[-.25, -.97, 0], **front_rack)),
    (.35, [0, .93, 0], tall), (.5, [-.04, .84, 0], w(STAND, thigh=[.3, -.95, .1], shin=[-.2, -.98, 0])), (.65, STOOD, STAND), (1, STOOD, w(STAND, **front_rack)))),
    hand_target=staged([(0, rack), (.15, rack), (.25, past_face), (.35, overhead), (.65, overhead), (.82, past_face), (1, rack)]), elbow=(.35, -.1, 1), samples=97)
M["thruster"] = planted(m(2.8, [], [{"kind": "barbell"}], keyed(
    (0, STOOD, w(STAND, **front_rack)), (.3, [-.2, .5, 0], w(SQ_LOW, torso=[.3, .95, 0], neck=[.3, .95, 0], **front_rack)),
    (.55, STOOD, STAND), (.7, STOOD, STAND), (1, STOOD, w(STAND, **front_rack)))),
    hand_target=staged([(0, rack), (.3, rack), (.45, rack), (.53, past_face), (.62, overhead), (.75, overhead), (.88, past_face), (1, rack)]), elbow=(.35, -.1, 1), samples=97)
SNATCH_PATH = [(0, hanging), (.25, hanging), (.34, past_face), (.42, overhead), (.74, overhead), (.84, past_face), (.92, past_hips), (1, hanging)]
M["snatch"] = planted(m(3.8, [], [{"kind": "barbell"}], keyed(
    (0, [-.05, .6, 0], dl_floor), (.25, [.05, .95, 0], tall), (.42, [-.15, .6, 0], w(SQ_LOW, torso=[.3, .95, 0], neck=[.3, .95, 0])),
    (.6, STOOD, STAND), (.8, STOOD, STAND), (1, [-.05, .6, 0], dl_floor))),
    hand_target=staged(SNATCH_PATH), elbow=(.35, -.1, 1), samples=97)
for lift in ("push-jerk", "thruster"):
    M[lift + "-dumbbell"] = variant(lift, [{"kind": "dumbbells"}])

# Gymnastics holds and skills.
HS = {"torso": [0, -1, 0], "neck": [0, -1, 0], "upperArm": [0, -1, .12], "forearm": [0, -1, .05],
      "thigh": [0, 1, .04], "shin": [0, 1, 0], "foot": [.3, .95, 0]}
M["handstand"] = m(3.0, [], [MAT], [(0, [0, 1.12, 0], HS), (.5, [.02, 1.12, 0], w(HS, thigh=[.05, 1, .04])), (1, [0, 1.12, 0], HS)])
M["handstand-push-up"] = planted(m(2.6, [], [MAT], cycle(HS, w(HS, torso=[.1, -1, 0]), [0, 1.1, 0], [.02, .85, 0])),
                                 feet=False, hand_target=fixed([0, .1, 0], .25), elbow=(-.3, 0, 1))
PL = {"torso": [-1, .05, 0], "neck": [-1, .2, 0], "thigh": [1, 0, .05], "shin": [1, 0, 0], "foot": [1, -.1, 0]}
M["planche"] = planted(m(3.0, [], [MAT], [(0, [.45, .58, 0], PL), (.5, [.43, .6, 0], PL), (1, [.45, .58, 0], PL)]),
                       feet=False, hand_target=fixed([-.2, .12, 0], .25), elbow=(1, 0, .3))
FL = {"torso": [-1, 0, 0], "neck": [-1, .1, 0], "thigh": [1, 0, .03], "shin": [1, 0, 0], "foot": [1, .2, 0]}
M["front-lever"] = planted(m(3.2, [], [{"kind": "pullUpBar", "at": BAR}], cycle(
    w(hang, thigh=[.1, -1, .05], shin=[0, -1, 0]), FL, [0, 1.02, 0], [.42, 1.55, 0], hold=.15)),
    feet=False, hand_target=fixed(BAR, .3), elbow=(0, -1, 1))
M["muscle-up"] = planted(m(3.6, [], [{"kind": "pullUpBar", "at": BAR}], keyed(
    (0, [0, 1.02, 0], hang), (.3, [-.12, 1.39, 0], w(hang, torso=[-.2, 1, 0], neck=[0, 1, 0], thigh=[.3, -1, .05])),
    (.45, [-.3, 1.8, 0], w(hang, torso=[.35, .94, 0], neck=[.5, .87, 0], thigh=[-.1, -1, .05])),
    (.62, [-.17, 2.08, 0], w(hang, torso=[.15, 1, 0], thigh=[-.05, -1, .05])), (.75, [-.17, 2.08, 0], w(hang, torso=[.15, 1, 0], thigh=[-.05, -1, .05])),
    (.88, [-.12, 1.39, 0], w(hang, torso=[-.2, 1, 0], neck=[0, 1, 0], thigh=[.3, -1, .05])),
    (1, [0, 1.02, 0], hang))), feet=False, hand_target=fixed(BAR, .3), elbow=(-.3, -1, .8), samples=97)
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
knee_up = {"thigh": [.95, -.1, .05], "shin": [-.1, -1, 0], "foot": [.7, -.7, 0]}
stance = {"thigh": [-.05, -1, .04], "shin": [-.15, -.99, 0], "foot": [1, -.1, 0]}
arm_fwd = {"upperArm": [.6, -.8, .1], "forearm": [.75, .66, 0]}
arm_back = {"upperArm": [-.5, -.86, .1], "forearm": [.3, -.3, -.2]}
def run_pose(left_up):
    legs_ = legs(knee_up, stance) if left_up else legs(stance, knee_up)
    arms = dict(arm_back if left_up else arm_fwd)
    arms.update({k + "R": [v[0], v[1], -v[2]] for k, v in (arm_fwd if left_up else arm_back).items()})
    return w(STAND, torso=[.1, 1, 0], neck=[.15, 1, 0], **legs_, **arms)
M["run"] = m(.8, [], [], keyed((0, [0, .93, 0], run_pose(True)), (.5, [0, .93, 0], run_pose(False)), (1, [0, .93, 0], run_pose(True))), still=0)
# Jump rope: small hops, the hands turning by the hips.
jr = w(STAND, upperArm=[.1, -1, .35], forearm=[.75, -.2, .55], foot=[.95, -.3, 0])
M["jump-rope"] = m(.6, [], [], cycle(jr, w(jr, forearm=[.75, .25, .55]), STOOD, [0, .97, 0], hold=.05), still=.5)
# Skater: a bound from one leg to the other, the free leg crossing behind.
sk = w(STAND, torso=[.5, .86, 0], neck=[.55, .83, 0], thigh=[.45, -.86, .1], shin=[-.25, -.97, 0],
       thighR=[-.35, -.6, .72], shinR=[-.6, -.5, .2], footR=[1, 0, 0], upperArm=[.5, -.85, -.1], forearm=[.6, .3, -.3],
       upperArmR=[-.5, -.85, -.15], forearmR=[-.2, -.9, -.2])
def skater_mirror(d):
    out = {}
    for k_, v in d.items():
        if k_.endswith("R"): out[k_[:-1]] = [v[0], v[1], -v[2]]
        elif k_ + "R" in d or k_ in ("upperArm", "forearm", "thigh", "shin", "foot"): out[k_ + "R"] = [v[0], v[1], -v[2]]
        else: out[k_] = v
    return out
M["skater"] = m(1.6, [], [], keyed((0, [-.1, .78, .3], sk), (.5, [-.1, .78, -.3], skater_mirror(sk)), (1, [-.1, .78, .3], sk)))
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
    hand_target=fixed([.6, 1.08, 0], .22), elbow=(-.3, -1, .4), samples=17)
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
    elbow=(0, -1, .3), hand_target=lambda j, side, t: add(lerp(add(j["chest"], [.25, .45, 0]), add(j["pelvis"], [.15, -.05, 0]), beat(t)), [0, 0, 1], side * .25))
# Sledgehammer: overhead, swung down onto a tyre in front.
M["sledgehammer"] = planted(m(1.8, [], [{"kind": "medicineBall", "at": [.15, .1, 0]}, {"kind": "block", "at": [.85, .12, 0], "size": [.6, .24, .7]}], cycle(
    w(STAND, torso=[-.1, 1, 0]), w(STAND, torso=[.65, .76, 0], neck=[.7, .7, 0], thigh=[.4, -.92, .1], shin=[-.2, -.98, 0]), STOOD, [-.1, .8, 0], hold=.05)),
    elbow=(0, .4, 1), hand_target=lambda j, side, t: add(lerp(add(j["chest"], [.05, .5, 0]), add(j["chest"], [.4, -.3, 0]), beat(t)), [0, 0, 1], side * .04))
# Bear crawl in place: on hands and toes, knees off the floor, opposite hand and foot stepping in turn.
bear = {"torso": [-.97, -.22, 0], "neck": [-.9, .1, 0], "upperArm": [0, -1, .1], "forearm": [0, -1, .05],
        "thigh": [-.1, -1, .08], "shin": [.9, -.42, 0], "foot": [-.95, -.2, 0]}
M["bear-crawl"] = planted(m(1.6, [], [MAT], cycle(bear, w(bear, torso=[-.97, -.25, 0]), [0, .67, 0], [-.02, .66, 0])), hands=True, knee=(-1, 0, .1), elbow=(.3, .2, 1))
# Walking in place with dumbbells (a farmer's walk).
step_up = {"thigh": [.55, -.83, .04], "shin": [-.2, -.98, 0], "foot": [1, -.2, 0]}
M["farmers-walk"] = m(1.2, [], NEUTRAL, keyed(
    (0, [0, .9, 0], w(STAND, **legs(step_up, stance), **HANG)), (.5, [0, .9, 0], w(STAND, **legs(stance, step_up), **HANG)),
    (1, [0, .9, 0], w(STAND, **legs(step_up, stance), **HANG))), still=0)

# Shoulder rotation: the elbow at the side, the forearm turned out from across the belly.
M["external-rotation"] = m(2.2, [], NEUTRAL, cycle(
    w(STAND, upperArm=[0, -1, .08], forearm=[.7, 0, -.7]), w(STAND, upperArm=[0, -1, .08], forearm=[.6, 0, .8]), STOOD, STOOD))
# Woodchop: both hands on one handle, from high on one side down across the body to the other hip.
M["woodchop"] = planted(m(2.2, [], [{"kind": "cable", "at": [.1, 2.0, .7], "grip": "bar"}], cycle(
    w(STAND, torso=[0, .98, .2], thigh=[0, -.95, .3], shin=[0, -.95, .3]), w(STAND, torso=[.35, .92, -.18], thigh=[0, -.95, .3], shin=[0, -.95, .3]), [0, .87, 0], [-.05, .82, 0])),
    elbow=(0, -.5, 1), hand_target=lambda j, side, t: add(lerp([.3, 1.65, .12], [.4, .95, -.12], beat(t)), [0, 0, 1], side * .05), samples=21)
# Pallof press: side-on to the cable, the handle pressed out from the chest and held against the pull.
M["pallof-press"] = planted(m(2.4, [], [{"kind": "cable", "at": [.35, 1.3, 1.1], "grip": "bar"}], cycle(
    w(STAND, thigh=[0, -.95, .3], shin=[0, -.95, .3]), w(STAND, thigh=[0, -.95, .3], shin=[0, -.95, .3]), [0, .87, 0], [0, .87, 0])),
    elbow=(0, -1, .3), hand_target=lambda j, side, t: add(lerp([.2, 1.25, 0], [.45, 1.25, 0], beat(t)), [0, 0, 1], side * .04), samples=21)
# Windmill: a kettlebell locked overhead in one hand, the hips pushed out, the other hand reaching down the leg.
wm_top = w(STAND, upperArm=[0, 1, .15], forearm=[0, 1, .05], upperArmR=[0, -1, -.1], forearmR=[0, -1, -.05],
           thigh=[0, -.95, .3], shin=[0, -.95, .3])
wm_low = w(wm_top, torso=[.3, .55, -.78], neck=[.3, .5, -.8], upperArm=[-.2, .5, .85], forearm=[-.2, .5, .85],
           upperArmR=[.1, -1, 0], forearmR=[.1, -1, 0])
M["windmill"] = m(3.0, [], [{"kind": "kettlebell", "hand": "L"}], cycle(wm_top, wm_low, [0, .87, 0], [-.05, .84, .1]))

# Stretches and holds still missing.
M["neck-stretch"] = m(4.0, [], [], cycle(
    w(STAND, neck=[0, 1, -.1], upperArm=[0, -1, .1], forearm=[0, -1, .05]), w(STAND, neck=[0, .8, -.6], upperArm=[0, -1, .1], forearm=[0, -1, .05]), STOOD, STOOD, hold=.15))
M["chest-stretch"] = m(4.0, [], [], cycle(
    w(STAND, upperArm=[-.3, -.2, .93], forearm=[-.4, -.3, .87]), w(STAND, torso=[.08, 1, 0], upperArm=[-.6, -.1, .8], forearm=[-.7, -.2, .7]), STOOD, STOOD, hold=.15))
M["triceps-stretch"] = m(4.0, [], [], cycle(
    w(STAND, upperArm=[-.1, 1, .15], forearm=[-.2, -1, -.2], upperArmR=[.2, .7, -.7], forearmR=[-.2, .6, .78]),
    w(STAND, upperArm=[-.15, 1, .05], forearm=[-.2, -1, -.25], upperArmR=[.2, .75, -.65], forearmR=[-.25, .6, .76]), STOOD, STOOD, hold=.15))
M["cross-body-stretch"] = m(4.0, [], [], cycle(
    w(STAND, upperArm=[.7, -.05, -.7], forearm=[.3, 0, -.95], upperArmR=[.5, -.6, .6], forearmR=[.5, .7, .5]),
    w(STAND, upperArm=[.6, -.05, -.8], forearm=[.25, 0, -.97], upperArmR=[.55, -.55, .6], forearmR=[.45, .75, .45]), STOOD, STOOD, hold=.15))
lt = {"torso": [-1, 0, 0], "neck": [-1, .1, 0], "upperArm": [0, 0, 1], "forearm": [0, 0, 1], "upperArmR": [0, 0, -1], "forearmR": [0, 0, -1],
      "thigh": [.3, .95, -.3], "shin": [.95, -.3, -.2], "foot": [1, 0, 0], "thighR": [1, 0, -.05], "shinR": [1, 0, 0], "footR": [.3, .95, 0]}
M["lying-twist"] = m(4.0, [], [MAT], [(0, FP, lt), (.5, FP, w(lt, thigh=[.3, .8, -.55])), (1, FP, lt)])
M["knees-to-chest"] = m(3.6, [], [MAT], cycle(
    w(on_back_floor, thigh=[-.1, 1, .1], shin=[1, .2, 0], upperArm=[.6, .8, .2], forearm=[.8, -.2, -.3]),
    w(on_back_floor, thigh=[-.45, .9, .1], shin=[.95, .3, 0], upperArm=[.5, .86, .2], forearm=[.7, -.3, -.4]), FP, FP, hold=.15))
M["butterfly-stretch"] = m(4.0, [], [MAT], cycle(
    w({"torso": [.15, 1, 0], "neck": [.2, 1, 0], "upperArm": [.4, -.9, .2], "forearm": [.6, -.6, -.4]}, thigh=[.6, .05, .8], shin=[.6, -.05, -.8], foot=[1, 0, 0]),
    w({"torso": [.5, .87, 0], "neck": [.6, .8, 0], "upperArm": [.6, -.8, .15], "forearm": [.6, -.6, -.4]}, thigh=[.55, -.05, .84], shin=[.6, -.05, -.8], foot=[1, 0, 0]),
    [0, .12, 0], [0, .12, 0], hold=.15))
M["wall-sit"] = m(3.0, [], [{"kind": "block", "at": [-.2, .9, 0], "size": [.06, 1.8, .9]}], cycle(
    w(STAND, torso=[0, 1, 0], thigh=[1, 0, .1], shin=[0, -1, 0], upperArm=[0, -1, .2], forearm=[.3, -.95, .1]),
    w(STAND, torso=[0, 1, 0], thigh=[1, 0, .1], shin=[0, -1, 0], upperArm=[0, -1, .2], forearm=[.3, -.95, .1], thighR=[.9, .4, -.1], shinR=[0, -1, 0]),
    [-.1, .48, 0], [-.1, .48, 0]))
M["pistol-squat"] = planted(m(3.0, [], [], cycle(
    w(STAND, thighR=[.35, -.94, -.04], shinR=[.35, -.94, 0], upperArm=[1, 0, .1], forearm=[1, 0, .05]),
    w(STAND, torso=[.55, .83, 0], neck=[.6, .8, 0], thigh=[.9, -.1, .1], shin=[-.45, -.9, 0], thighR=[1, .25, -.04], shinR=[1, .2, 0], upperArm=[1, .1, .1], forearm=[1, .1, .05]),
    STOOD, [-.25, .48, 0])), feet="L", knee=(1, 0, .1))
guard = {"upperArm": [.3, -.9, .3], "forearm": [.4, .9, -.2]}
M["shadow-boxing"] = m(1.4, [], [], keyed(
    (0, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], **guard)),
    (.25, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], upperArm=[1, .05, -.05], forearm=[1, .05, -.1])),
    (.5, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], **guard)),
    (.75, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], **guard, upperArmR=[1, .05, .05], forearmR=[1, .05, .1])),
    (1, [0, .87, 0], w(STAND, torso=[.15, .99, 0], thigh=[.3, -.94, .15], shin=[-.1, -.99, 0], **guard))), still=.25)
M["reverse-plank"] = planted(m(3.0, [], [MAT], cycle(
    {"torso": [-.95, .3, 0], "neck": [-.9, .45, 0], "upperArm": [0, -1, .15], "forearm": [0, -1, .05], "thigh": [.95, -.3, .05], "shin": [.95, -.3, 0], "foot": [.3, .95, 0]},
    {"torso": [-.95, .3, 0], "neck": [-.9, .45, 0], "upperArm": [0, -1, .15], "forearm": [0, -1, .05], "thigh": [.95, -.3, .05], "shin": [.95, -.3, 0], "foot": [.3, .95, 0]},
    [0, .38, 0], [0, .385, 0])), feet=False, hands=True, elbow=(-1, 0, .3))

# ---- standing hip extension: bent forward a little, one leg driven straight back -------------------
she = w(STAND, torso=[.35, .94, 0], neck=[.4, .92, 0], upperArm=[.25, -.97, .15], forearm=[.3, -.95, .1],
        thighR=[0, -1, -.04], shinR=[0, -1, 0], footR=[1, 0, 0])
M["standing-hip-extension"] = m(2.2, [], [], cycle(
    w(she, thigh=[.1, -1, .04], shin=[-.05, -1, 0], foot=[1, -.1, 0]),
    w(she, thigh=[-.6, -.8, .04], shin=[-.62, -.78, 0], foot=[.6, -.8, 0]), [0, .88, 0], [0, .88, 0]))
M["standing-hip-extension"] = planted(M["standing-hip-extension"], feet="R", knee=(1, 0, .1))

# ---- the catalog: the hand-picked ids, then the coverage rules; then each exercise's own equipment ---
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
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
    return body, [round(.84 * s_, 4), round(.84 * c_, 4), 0]

# Wall push-up — hands on the wall at chest height, the straight body lowered toward it.
front_wall = {"kind": "block", "at": [1.0, .9, 0], "size": [.08, 1.8, .9]}
(wp_top, wp_pt), (wp_low, wp_pl) = leaning(20), leaning(29)
M["wall-push-up"] = planted(m(2.4, [], [front_wall], cycle(wp_top, wp_low, wp_pt, wp_pl)),
    feet=False, elbow=(-.2, -.3, 1), hand_target=fixed([.94, 1.25, 0], .26))

# High knees against a wall (« marche contre un mur ») — leaning on the wall, arms long, one knee
# then the other driven up under the hips.
far_wall = {"kind": "block", "at": [1.19, .9, 0], "size": [.08, 1.8, .9]}
wm_body, wm_p = leaning(35)
knee_up = {"thigh": [.85, -.25, .05], "shin": [0, -1, 0]}
left_up = w(wm_body, **knee_up)
right_up = w(wm_body, thighR=knee_up["thigh"][:2] + [-.05], shinR=[0, -1, 0])
right_up["thigh"], right_up["shin"] = wm_body["thigh"], wm_body["shin"]
left_up["thighR"], left_up["shinR"] = wm_body["thigh"][:2] + [-.02], wm_body["shin"]
# Between the two, both feet tucked under: the knee that drops and the one that rises cross with the
# heels lifted, as a quick switch does, instead of the feet sweeping through the floor.
switch = w(wm_body, thigh=[.3, -.95, .05], shin=[-.8, -.6, 0], thighR=[.3, -.95, -.05], shinR=[-.8, -.6, 0])
M["wall-march"] = planted(m(1.2, [], [far_wall], keyed(
    (0, wm_p, left_up), (.15, wm_p, left_up), (.35, wm_p, switch), (.5, wm_p, right_up), (.65, wm_p, right_up),
    (.85, wm_p, switch), (1, wm_p, left_up))),
    feet=False, elbow=(-.2, -.3, 1), hand_target=fixed([1.14, 1.3, 0], .2), samples=17)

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
reach_left = w(on_fours, upperArm=[-1, .08, .05], forearm=[-1, .08, 0], thighR=[1, .06, -.04], shinR=[1, .06, 0], footR=[.2, -.98, 0])
reach_right = w(on_fours, upperArmR=[-1, .08, -.05], forearmR=[-1, .08, 0], thigh=[1, .06, .04], shin=[1, .06, 0], foot=[.2, -.98, 0])
QP = [.25, .5, 0]
M["bird-dog"] = m(4.4, [], [FLOOR], keyed((0, QP, on_fours), (.2, QP, reach_left), (.35, QP, reach_left), (.5, QP, on_fours),
                                          (.7, QP, reach_right), (.85, QP, reach_right), (1, QP, on_fours)), still=.3)

# Quadruped hip extension — on all fours, the left leg driven back straight, level with the trunk.
M["quadruped-hip-extension"] = m(2.6, [], [FLOOR], cycle(on_fours, w(on_fours, thigh=[1, .1, .04], shin=[1, .1, 0], foot=[.2, -.98, 0]), QP, QP))

# Thoracic rotation on all fours — the right hand planted, the left arm sweeping from under the body to the sky.
M["thoracic-rotation"] = m(3.6, [], [FLOOR], cycle(
    w(on_fours, upperArm=[-.15, -.6, -.78], forearm=[-.1, -.4, -.9]), w(on_fours, upperArm=[-.05, .9, .42], forearm=[-.05, .95, .3]), QP, QP, hold=.15))

# Single-leg glute bridge — the right leg held long in line with the left thigh while the hips rise.
M["single-leg-glute-bridge"] = planted(m(2.4, ["thigh"], [{"kind": "mat", "at": [0, .01, 0], "size": [1.7, .02, .6]}], cycle(
    w(gb_low, thighR=[.62, .785, -.05], shinR=[.95, .3, 0], footR=[1, .1, 0]),
    w(gb_top, thighR=[.95, .32, -.05], shinR=[.95, .32, 0], footR=[1, .2, 0]), [0, .12, 0], [-.05, .38, 0])), feet="L")

# Seated hamstring stretch — sitting on the floor, legs long, the trunk folding over them, hands to the shins.
sh_up = {"torso": [-.15, .99, 0], "neck": [-.1, 1, 0], "upperArm": [.45, -.88, .15], "forearm": [.8, -.55, .05],
         "thigh": [1, 0, .05], "shin": [1, 0, 0], "foot": [0, 1, 0]}
sh_fold = w(sh_up, torso=[.72, .69, 0], neck=[.8, .6, 0], upperArm=[.92, -.35, .12], forearm=[.97, -.2, .05])
M["seated-hamstring-stretch"] = m(4.0, [], [FLOOR], cycle(sh_up, sh_fold, [0, .12, 0], [0, .12, 0], hold=.15))

# Bulgarian split squat with dumbbells hanging, or a barbell on the back.
# The dumbbells hang a hand's width out from the hips, clear of the thighs that pass between them.
M["bulgarian-split-squat-dumbbell"] = planted(dict(json.loads(json.dumps(M["bulgarian-split-squat"])),
    props=M["bulgarian-split-squat"]["props"] + NEUTRAL), elbow=(0, 0, 1),
    hand_target=lambda j, side, t: [j["pelvis"][0], j["pelvis"][1] - .02, side * .36])
M["bulgarian-split-squat-barbell"] = planted(dict(json.loads(json.dumps(M["bulgarian-split-squat"])),
    props=M["bulgarian-split-squat"]["props"] + [{"kind": "barbellOnBack", "at": [-.06, .04, 0]}]), hand_target=on_back, elbow=(-.2, -1, .2))

# Overhead lunge (« fente marchée avec haltère au-dessus de la tête ») — one dumbbell held overhead in both hands.
M["overhead-lunge-dumbbell"] = planted(m(2.6, ["thigh"], [{"kind": "dumbbells", "hand": "L", "grip": "neutral"}],
    cycle(split_top, split_low, [0, .8, 0], [0, .61, 0])), elbow=(0, -.2, 1),
    hand_target=lambda j, side, t: add(add(j["chest"], [.03, .5, 0]), [0, 0, 1], side * .07))

# Seated hip internal rotation against a band — sitting on a box, the left shin swung outward from the
# knee, the band tied low on the inside pulling the ankle back in.
seat = {"kind": "block", "at": [-.05, .2, 0], "size": [.45, .4, .5]}
hir = w(STAND, thigh=[1, 0, .05], shin=[0, -1, 0], foot=[1, 0, 0], upperArm=[.35, -.93, .1], forearm=[.95, -.2, 0])
M["hip-internal-rotation-band"] = m(2.4, [], [seat, {"kind": "band", "grip": "ankle", "at": [.47, .08, -.25]}], cycle(
    hir, w(hir, shin=[0, -.82, .57], foot=[.8, -.1, .55]), [0, .5, 0], [0, .5, 0]))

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
M["seated-hip-abduction-band"] = dict(json.loads(json.dumps(M["hip-abduction-machine"])), props=[machine_seat, KNEE_BAND])
KNEE_BANDED = {"glute-bridge": "glute-bridge-band", "bodyweight-squat": "bodyweight-squat-band", "back-squat": "bodyweight-squat-band",
               "hip-abduction-machine": "seated-hip-abduction-band", "clamshell": "seated-hip-abduction-band"}

# The torso turned with a bar on the back (« rotation du buste avec barre »), standing or seated: the
# shoulders turn (`twist`), the hips stay square, the hands hold the bar where it rests.
def on_back_turned(j, side, t):
    across = norm(sub(j["shoulderL"], j["shoulderR"]))
    return add(add(j["chest"], rotate_with([-.06, .04, 0], [0, 0, 1], across)), across, side * .42)
ON_BACK = {"kind": "barbellOnBack", "at": [-.06, .04, 0]}
twist_stand = w(STAND, thigh=[0, -1, .12], shin=[0, -1, .02], **back_arms)
M["barbell-twist"] = planted(m(2.8, [], [ON_BACK], cycle(w(twist_stand, twist=[-.6, 0, 0]), w(twist_stand, twist=[.6, 0, 0]), STOOD, STOOD)),
                             hand_target=on_back_turned, elbow=(-.2, -1, .2))
twist_seat = w(UPRIGHT_SEAT, torso=[0, 1, 0], neck=[.08, 1, 0], **back_arms)
M["seated-barbell-twist"] = planted(m(2.8, [], [machine_seat, ON_BACK], cycle(
    w(twist_seat, twist=[-.6, 0, 0]), w(twist_seat, twist=[.6, 0, 0]), SEATED, SEATED)), feet=False, hand_target=on_back_turned, elbow=(-.2, -1, .2))
# The side bend with the bar on the back (« flexion latérale avec barre »).
M["side-bend-barbell"] = planted(m(2.6, [], [ON_BACK], cycle(w(bend_l, **back_arms), w(bend_r, **back_arms), STOOD, STOOD)),
                                 feet=False, hand_target=on_back_turned, elbow=(-.2, -1, .2))
# A barbell on the back for the step-up and the wide (sumo) squat.
M["step-up-barbell"] = planted(dict(json.loads(json.dumps(M["step-up"])), props=[ON_BACK, box]), feet="L", knee=(1, 0, .1),
                               hand_target=on_back_turned, elbow=(-.2, -1, .2))
M["sumo-squat-barbell"] = planted(dict(json.loads(json.dumps(M["sumo-squat"])), props=[ON_BACK]), knee=(.7, 0, .7),
                                  hand_target=on_back_turned, elbow=(-.2, -1, .2))

# Landmine 180 — the bar's end held in both hands at arm's length, swung in an arc from one hip to the
# other over the head's height, the shoulders turning with it, the feet planted.
LANDMINE = [1.4, .03, 0]
def on_sphere(pivot, r2, x, z):
    """The point at `x`, `z` on the sphere a bar of fixed length sweeps around its pivot."""
    return [x, pivot[1] + math.sqrt(max(r2 - (x - pivot[0]) ** 2 - (z - pivot[2]) ** 2, .01)), z]
lm_stance = w(STAND, torso=[.2, 1, 0], neck=[.2, 1, 0], thigh=[.1, -.97, .2], shin=[-.05, -1, .02], foot=[1, 0, .3])
M["landmine-180"] = planted(m(2.4, [], [{"kind": "barbell", "grip": "landmine", "at": LANDMINE}], keyed(
    (0, [-.03, .86, 0], w(lm_stance, twist=[-.8, 0, 0])), (.25, [-.03, .86, 0], lm_stance), (.5, [-.03, .86, 0], w(lm_stance, twist=[.8, 0, 0])),
    (.75, [-.03, .86, 0], lm_stance), (1, [-.03, .86, 0], w(lm_stance, twist=[-.8, 0, 0])))),
    hand_target=lambda j, side, t: add(on_sphere(LANDMINE, 2.41, .38, .3 * math.cos(2 * math.pi * t)), [0, 0, side * .05]),
    elbow=(.2, -1, .3), samples=25)
# Landmine lateral raise — side-on to the pivot, the bar's end in the right hand from in front of the
# left hip up and out to shoulder height, the left arm at rest.
LANDMINE_SIDE = [.22, .03, -1.0]
M["landmine-lateral-raise"] = planted(m(2.4, [], [{"kind": "barbell", "grip": "landmine", "at": LANDMINE_SIDE, "hand": "R"}],
                                        cycle(w(STAND, torso=[.12, 1, 0], thigh=[0, -1, .1]), w(STAND, torso=[.05, 1, 0], thigh=[0, -1, .1]), STOOD, STOOD)),
    hand_target=lambda j, side, t: on_sphere(LANDMINE_SIDE, 1.94, .34 - .2 * beat(t), -.7 * beat(t)) if side == -1 else j["handL"],
    elbow=(-.3, -.3, 1), samples=17)

# Cleans, snatches and the high pull with dumbbells or kettlebells: the same lift, a weight in each
# hand outside the legs instead of a bar in front of them.
for lift, stages in (("power-clean", CLEAN_PATH), ("snatch", SNATCH_PATH)):
    for suffix, props, half in (("-dumbbell", NEUTRAL, .3), ("-kettlebell", [{"kind": "kettlebell", "hand": "L"}, {"kind": "kettlebell", "hand": "R"}], .33)):
        M[lift + suffix] = planted(dict(json.loads(json.dumps(M[lift])), props=props), hand_target=staged(stages, half), elbow=(.35, -.1, 1), samples=97)
M["upright-row-kettlebell"] = variant("upright-row", [{"kind": "kettlebell"}])
held("upright-row-kettlebell", lambda j, t: add(upright_path(j, t), [.2 * beat(t), 0, 0]), .06, (0, .5, 1))
# A dumbbell in each hand swung across the body (a spell caster, a dumbbell chop): the woodchop's path,
# the hands a dumbbell's width apart.
M["woodchop-dumbbell"] = planted(dict(json.loads(json.dumps(M["woodchop"])), props=[{"kind": "dumbbells"}]), elbow=(0, -.5, 1), samples=21,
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
    "rotation thoracique": "thoracic-rotation", "rotation thoracique a genoux": "thoracic-rotation",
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

def alternating_variant(base, samples=17):
    """One arm then the other: the right arm runs half a repetition behind the left."""
    keys = []
    for i in range(samples):
        t = i / (samples - 1)
        p_, d = pose(base, t); _, late = pose(base, (t + .5) % 1)
        d = {k: list(v) for k, v in d.items()}
        for seg in ("upperArm", "forearm"):
            v = late[seg]; d[seg + "R"] = [v[0], v[1], -v[2]]
        keys.append({"t": round(t, 4), "p": p_, "d": d})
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
            c = add(j["chest"], rotate_with(kinds["barbellOnBack"]["at"], lat, across))  # it turns with the shoulders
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
            out = planted(out, feet=False, samples=17, elbow=(0, -.3, 1),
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

# The body has a front (docs/adr/0089): these are done belly down, or on the other side, where a trunk
# laid towards the back would be drawn belly up.
OVER = {"ball-pull-in", "bear-crawl", "bird-dog", "cat-cow", "child-pose", "clamshell", "cobra", "leg-curl", "mountain-climber", "planche",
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
if mismatches: sys.exit(1)
