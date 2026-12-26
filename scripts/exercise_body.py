"""The mannequin's body and its forward kinematics, as the app's `Mannequin.bones` computes them.
Shared by exercise-motions.py, which writes the motions, and exercise_biomechanics.py, which reviews them."""
import math

L = {"torso": .5, "neck": .1, "upperArm": .28, "forearm": .27, "thigh": .42, "shin": .42, "foot": .2, "hand": .09}
SH, HH = .2, .1  # Mannequin.shoulderHalfWidth and hipHalfWidth

PLAIN = ("lift", "twist", "kneeL", "kneeR")  # values eased as they are, not directions (the knees': exercise-motions.py `planted`)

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

def handle_axis(forearm, lat, neutral):
    """A dumbbell's handle across the forearm (as the app's Mannequin.handleAxis)."""
    f = norm(forearm)
    if neutral: v = [lat[1] * f[2] - lat[2] * f[1], lat[2] * f[0] - lat[0] * f[2], lat[0] * f[1] - lat[1] * f[0]]
    else:
        k = sum(lat[i] * f[i] for i in range(3)); v = [lat[i] - k * f[i] for i in range(3)]
    return norm(v) if math.sqrt(sum(c * c for c in v)) > 1e-4 else ([1, 0, 0] if neutral else lat)

def pose(m, phase):
    """The pelvis and the directions at `phase`. A shipped motion is « linear », straight from sample to
    sample, as the app reads it; the keys a motion is written with are joined by a curve instead."""
    keys = m["keys"]
    nxt = next((i for i, k in enumerate(keys) if k["t"] >= phase), None)
    if nxt is None or nxt == 0: k = keys[0] if nxt == 0 else keys[-1]; return k["p"], k["d"]
    a, b = keys[nxt - 1], keys[nxt]
    span = max(b["t"] - a["t"], 1e-9); r = (phase - a["t"]) / span
    linear = m.get("linear"); e = r if linear else r * r * (3 - 2 * r)
    # Hermite: eased from key to key, plus the speed each key is passed with. A key where the movement
    # turns back or holds has none, so the ease alone is left; one on the way through is not a stop.
    go, stop = r * (1 - r) ** 2 * span, -r * r * (1 - r) * span
    def through(i, value):
        """The speed at key `i`, limited so that the curve never overshoots (Fritsch-Carlson)."""
        loop = keys[0]["p"] == keys[-1]["p"] and keys[0]["d"] == keys[-1]["d"]
        if i in (0, len(keys) - 1) and not loop: return [0, 0, 0]
        here = keys[i]
        before, after = keys[i - 1] if i else keys[-2], keys[i + 1] if i < len(keys) - 1 else keys[1]
        h0 = here["t"] - before["t"] if i else 1 - before["t"]
        h1 = after["t"] - here["t"] if i < len(keys) - 1 else after["t"]
        u, v, w_ = value(before), value(here), value(after)
        out = []
        for c in range(3):
            s0, s1 = (v[c] - u[c]) / max(h0, 1e-9), (w_[c] - v[c]) / max(h1, 1e-9)
            out.append(0 if s0 * s1 <= 0 else 3 * (h0 + h1) / ((2 * h1 + h0) / s0 + (h1 + 2 * h0) / s1))
        return out
    def curve(mid, value):
        if linear: return mid
        s_, t_ = through(nxt - 1, value), through(nxt, value)
        return [mid[c] + go * s_[c] + stop * t_[c] for c in range(3)]
    d = {}
    for n in set(a["d"]) | set(b["d"]):
        s = a["d"].get(n, b["d"].get(n)); t = b["d"].get(n, s)
        plain = n in PLAIN
        def value(k, n=n, s=s): v = k["d"].get(n, s); return v if plain else norm(v)
        d[n] = curve([s[i] + (t[i] - s[i]) * e for i in range(3)] if plain else arc(s, t, e), value)
    return curve([a["p"][i] + (b["p"][i] - a["p"][i]) * e for i in range(3)], lambda k: k["p"]), d

def joints(m, phase): return posed(m, *pose(m, phase))

def posed(m, p, d):
    """Every joint of the pose whose pelvis is at `p` and whose segments point along `d`."""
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

def cross(a, b): return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]

def trunk_axes(j):
    """The trunk's own front, up and left (as MannequinRig.basis: the shoulders' line gives the left)."""
    up, across = norm(sub(j["chest"], j["pelvis"])), sub(j["shoulderL"], j["shoulderR"])
    front = norm(cross(up, across)); return front, up, cross(front, up)

def on_trunk(j, offset):
    """A point that rides the chest: `offset` is forward, up along the trunk, and to the left."""
    out = j["chest"]
    for axis, k in zip(trunk_axes(j), offset): out = add(out, axis, k)
    return out

# ---- mass ----------------------------------------------------------------------------------------
# Shares of body mass and where each segment's centre lies, from its proximal end (Winter / de Leva).
MASS = {"upperArm": (.028, .436), "forearm": (.022, .55), "thigh": (.1, .433), "shin": (.0465, .433), "foot": (.0145, .5)}
TRUNK_SHARE, HEAD_SHARE = .497, .081
# A working load, as a share of body mass: enough to say where the pair balances.
LOAD = {"barbell": .5, "barbellOnBack": .5, "barbellOnHips": .5, "dumbbells": .15, "kettlebell": .2, "medicineBall": .06}

def centre_of_mass(motion, j):
    m, c = TRUNK_SHARE, [x * TRUNK_SHARE for x in lerp(j["pelvis"], j["chest"], .5)]
    def put(p, w):
        nonlocal m, c
        c = add(c, p, w); m += w
    put(j["head"], HEAD_SHARE)
    for s in "LR":
        for seg, a, b in (("upperArm", "shoulder", "elbow"), ("forearm", "elbow", "wrist"), ("thigh", "hip", "knee"),
                          ("shin", "knee", "ankle"), ("foot", "ankle", "toe")):
            put(lerp(j[a + s], j[b + s], MASS[seg][1]), MASS[seg][0])
    middle = lerp(j["handL"], j["handR"], .5)
    for p in motion["props"]:
        w = LOAD.get(p["kind"])
        if not w or p.get("grip") == "landmine": continue
        if p["kind"] == "barbellOnBack": put(on_trunk(j, p["at"]), w)
        elif p["kind"] == "barbellOnHips": put(add(j["pelvis"], p["at"]), w)
        elif p.get("hand"): put(j["hand" + p["hand"]], w / 2)
        else: put(middle, w)
    return [x / m for x in c]

HOLDS = {"bench", "block", "pullUpBar", "dipBars", "rings", "ball", "pole", "wheel", "footplate"}  # carry the body or part of it
PULLS = {"cable", "band"}  # pull on the hands: the feet need not be under the centre of mass
