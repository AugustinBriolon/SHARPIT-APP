"""How the body's points follow its bones: SteelBones.bin, one for the man and the woman (ADR 0089).

    python3 -P scripts/steel-human-bones.py <SHARPIT-APP/Steel/Body>

Both bodies share their points, so they share these weights; only where the joints are differs. The file is
the man's joints then the woman's (three floats each, in the order of JOINTS: across to the athlete's left, up
from the floor, ahead), then four bones and four weights a point, eight bytes, in the order of BONES.
Needs numpy and scipy.
"""
import struct
import sys

import numpy as np
from scipy.sparse import coo_matrix, diags

BONES = ['hips', 'chest', 'head',
         'upperArmL', 'forearmL', 'handL', 'fingersL', 'thighL', 'shinL', 'footL',
         'upperArmR', 'forearmR', 'handR', 'fingersR', 'thighR', 'shinR', 'footR']

# On the man, read off his own points; the woman's sit in the same place among the same points.
JOINTS = {'pelvis': (0, .86, -.005), 'chest': (0, 1.39, -.03), 'neck': (0, 1.46, -.03), 'shoulder': (.178, 1.39, -.03), 'elbow': (.225, 1.10, -.03),
          'wrist': (.262, .855, .02), 'palm': (.27, .785, .035), 'tip': (.265, .69, .06), 'hip': (.09, .86, -.005), 'knee': (.078, .475, -.012),
          'ankle': (.078, .085, -.045)}


def joints(man, other):
    out = []
    for name, at in JOINTS.items():
        at = np.array(at)
        if at[0] == 0:
            around = (np.abs(man[:, 1] - at[1]) < .02) & (np.abs(man[:, 0]) < .16)
        else:
            around = np.argsort(np.linalg.norm(man - at, axis=1))[:600]
        there = other[around].mean(0) + at - man[around].mean(0)
        out.append(there * [at[0] != 0, 1, 1])
    return np.array(out, '<f4')


def read(path):
    data = open(path, 'rb').read()
    count, faces = struct.unpack('<II', data[:8])
    points = np.frombuffer(data, dtype=[('p', '<i2', 3), ('m', 'u1'), ('w', 'u1'), ('n', 'i1', 4)], count=count, offset=8)
    return points, np.frombuffer(data, dtype='<u2', offset=8 + count * 12, count=faces).reshape(-1, 3).astype(int)


def step(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def weights(points, faces):
    p = points['p'] * 3e-5
    side, out, up, ahead = p[:, 0] > 0, np.abs(p[:, 0]), p[:, 1] + 0.858, p[:, 2]
    n = len(p)
    w = np.zeros((n, len(BONES)))
    # The arm is free of the trunk up to the armpit; above, the seam goes from there to the shoulder's top.
    seam = np.interp(up, [0.5, 0.83, 0.98, 1.08, 1.18, 1.25, 1.47], [0.2, 0.19, 0.172, 0.165, 0.158, 0.156, 0.176])
    arm = np.where(up < 1.2, (out > seam).astype(float), step((out - seam) / 0.07 + 0.5))
    elbow, wrist = step((1.10 - up) / 0.09 + 0.5), step((0.855 - up) / 0.035 + 0.5)
    knuckle = step((0.765 - up) / 0.03 + 0.5)
    thigh = step((0.905 + (0.09 - np.minimum(out, 0.17)) * -0.35 - up) / 0.15 + 0.5) * (1 - arm)
    knee, ankle = step((0.475 - up) / 0.11 + 0.5), step((0.085 + np.clip(ahead, -0.06, 0.06) * 0.3 - up) / 0.05 + 0.5)
    chest, head = step((up - 1.1) / 0.3 + 0.5), step((up - 1.475) / 0.09 + 0.5)
    trunk = (1 - arm) * (1 - thigh)
    w[:, 0], w[:, 1], w[:, 2] = trunk * (1 - chest), trunk * chest * (1 - head), trunk * chest * head
    for offset, mine in ((3, side), (10, ~side)):
        for k, part in enumerate((arm * (1 - elbow), arm * elbow * (1 - wrist), arm * wrist * (1 - knuckle), arm * wrist * knuckle,
                                  thigh * (1 - knee), thigh * knee * (1 - ankle), thigh * knee * ankle)):
            w[:, offset + k] = part * mine
    e = np.r_[faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]]
    e = np.r_[e, e[:, ::-1]]
    near = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)).tocsr()
    near.data[:] = 1
    mean = diags(1 / np.maximum(1, np.asarray(near.sum(1)).ravel())) @ near
    for _ in range(14):
        w = 0.4 * w + 0.6 * (mean @ w)
    return w


def pack(w):
    best = np.argsort(-w, axis=1)[:, :4]
    kept = np.take_along_axis(w, best, 1)
    kept = np.round(kept / kept.sum(1, keepdims=True) * 255).astype(int)
    kept[:, 0] += 255 - kept.sum(1)
    return np.c_[best, kept].astype('u1')


if __name__ == '__main__':
    here = sys.argv[1]
    man, faces = read(here + '/SteelMan.bin')
    at = [read(f'{here}/{who}.bin')[0]['p'] * 3e-5 + [0, .858, 0] for who in ('SteelMan', 'SteelWoman')]
    packed = pack(weights(man, faces))
    open(here + '/SteelBones.bin', 'wb').write(b''.join(joints(at[0], other).tobytes() for other in at) + packed.tobytes())
    print(len(packed), 'points')
