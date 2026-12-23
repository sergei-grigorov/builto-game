"""Люди и руки игрока: бруски со скруглёнными рёбрами. Размеры - в долях U, рост 32. Двигает их person.gd."""

import numpy as np

from lib import Mesh, hx
from rig import Fig

RIG = ["hips", "spine", "chest", "head", "armL", "foreL", "handL", "armR", "foreR", "handR", "legL", "shinL", "footL", "legR", "shinR", "footR"]
PARENT = {"hips": "", "spine": "hips", "chest": "spine", "head": "chest", "armL": "chest", "foreL": "armL", "handL": "foreL", "armR": "chest", "foreR": "armR", "handR": "foreR", "legL": "hips", "shinL": "legL", "footL": "shinL", "legR": "hips", "shinR": "legR", "footR": "shinR"}
SKIN, WHITE, BOOT, BELT, GOLD = 0xF7C096, 0xFFFFFF, 0x7E4E30, 0x5E3C26, 0xF7C94A
U = 0.0545
SIDES = ((-1, "L"), (1, "R"))


def person(woman, beard=False, hat=False, scarf=False):
    f = Fig(RIG)
    u = lambda *a: np.array(a, float) * U
    f.joint(hips=u(0, 12, 0), spine=u(0, 14, 0), chest=u(0, 18, 0), head=u(0, 24, 0))
    b = lambda o, h, col, bone, kind=0, r=0.7, near=False, fine=False: f.rbox(u(*o), u(*h), r * U, col, bone, kind, near, None, fine)
    shade = lambda c, k: hx(c) * k
    for s, q in SIDES:
        b((0, 7.0, 2.0 * s), (2.0, 5.2, 1.95), WHITE, "leg" + q, 7)
        b((0.15, 2.3, 2.0 * s), (2.35, 2.3, 2.12), BOOT, "leg" + q, r=0.8)
        b((0.05, 4.5, 2.0 * s), (2.45, 0.55, 2.22), 0xA06C44, "leg" + q, r=0.4, near=True)
        b((0, 20.3, 6.05 * s), (2.0, 3.7, 2.0), WHITE, "arm" + q, 6)
        b((0, 14.6, 6.05 * s), (1.82, 2.6, 1.82), SKIN, "arm" + q, 8)
        b((0, 16.8, 6.05 * s), (2.12, 0.6, 2.12), [0.82] * 3, "arm" + q, 6, 0.4, near=True)
        f.joint(**{"leg" + q: u(0, 12, 2.0 * s), "shin" + q: u(0, 6, 2.0 * s), "foot" + q: u(0, 1.5, 2.0 * s), "arm" + q: u(0, 22.4, 5.4 * s), "fore" + q: u(0, 17.5, 6.05 * s), "hand" + q: u(0, 13.4, 6.05 * s)})
    b((0, 18.0, 0), (2.0, 6.0, 4.0), WHITE, "chest", 6)
    if woman:
        for s, q in SIDES:
            b((0, 9.2, 2.05 * s), (2.45, 3.7, 2.15), WHITE, "leg" + q, 6)
            b((0, 5.9, 2.05 * s), (2.6, 0.55, 2.25), 0xFBEFD2, "leg" + q, r=0.4, near=True)
    else:
        b((0, 11.9, 0), (2.22, 1.1, 4.2), [0.88] * 3, "hips", 6, 0.5)
    b((0, 13.4, 0), (2.25, 0.65, 4.25), BELT, "hips", r=0.4)
    b((2.25, 13.4, 0), (0.25, 0.85, 0.85), GOLD, "hips", r=0.2, near=True)
    b((1.95, 23.0, 0), (0.2, 0.9, 1.3), SKIN, "chest", 8, 0.2, near=True)
    # голова: лицо - простые плашки
    b((0, 28.0, 0), (4.0, 4.0, 4.0), SKIN, "head", 8, 0.9, fine=True)
    for s in (-1, 1):
        b((3.98, 28.2, 1.9 * s), (0.16, 0.95, 0.95), 0xFFFFFF, "head", r=0.12)
        b((4.08, 28.1, 1.55 * s), (0.16, 0.80, 0.55), 0x3A2A24, "head", r=0.12)
        b((4.02, 29.75, 1.85 * s), (0.2, 0.28 if not woman else 0.2, 1.05), [0.72] * 3, "head", 9, 0.12, near=True)
        b((3.96, 26.4, 2.7 * s), (0.1, 0.42, 0.62), 0xF2A084, "head", 0, 0.08, near=True)
    b((4.35, 27.0, 0), (0.55, 0.95, 0.62), 0xEBA880, "head", 8, 0.35)
    if beard:
        b((1.2, 24.9, 0), (3.25, 1.5, 4.18), WHITE, "head", 9, 0.6)
        b((4.1, 25.75, 0), (0.3, 0.42, 2.0), [0.9] * 3, "head", 9, 0.2, near=True)
    else:
        b((4.0, 25.4, 0), (0.12, 0.28, 1.15), 0xA8503C, "head", r=0.1, near=True)
    hair = lambda o, h, k=1.0, r=0.6: b(o, h, [k] * 3, "head", 9, r)
    if not scarf:
        hair((-0.35, 31.2, 0), (4.05, 1.35, 4.35), 1.0, 0.8)
        hair((-3.0, 28.6, 0), (1.35, 2.9 if not woman else 4.6, 4.3), 0.95)
        for s in (-1, 1):
            hair((-0.6, 29.6, 4.05 * s), (1.6 if not woman else 2.6, 1.2, 0.35), 0.95, 0.3)
        if woman:
            for s in (-1, 1):
                hair((-0.9, 26.6, 4.12 * s), (2.3, 3.3, 0.42), 0.95, 0.35)
            hair((3.75, 31.0, 1.4), (0.45, 0.95, 2.6), 1.0, 0.35)
        else:
            hair((3.7, 31.15, -0.8), (0.45, 0.75, 3.0), 1.0, 0.35)
    else:
        for o, h in (((-0.25, 31.1, 0), (4.35, 1.6, 4.45)), ((-2.6, 27.6, 0), (1.95, 4.1, 4.45)), ((-0.2, 28.4, 4.15), (4.0, 2.2, 0.4)), ((-0.2, 28.4, -4.15), (4.0, 2.2, 0.4)), ((-3.3, 23.6, 0), (1.0, 1.6, 2.4))):
            b(o, h, [0.92] * 3, "head", 6, 0.6)
        hair((3.9, 30.5, 0), (0.3, 0.6, 3.2), 1.0, 0.25)
    if hat:
        b((0, 31.4, 0), (6.6, 0.42, 6.6), 0xF0CF7C, "head", r=0.4)
        b((-0.1, 33.0, 0), (4.35, 1.6, 4.35), 0xF6DA8E, "head", r=0.8)
        b((-0.1, 32.2, 0), (4.5, 0.5, 4.5), 0xCC5C44, "head", r=0.35, near=True)
    return f


def rigs():
    out = {}
    for name, k in {"man0": {"woman": False, "beard": True}, "man1": {"woman": False}, "man2": {"woman": False, "hat": True}, "woman0": {"woman": True}, "woman1": {"woman": True, "scarf": True}}.items():
        f = person(**k)
        out[name] = f.build(1.0)
        out[name + "_far"] = f.build(0.3)
    return out


def player_arm(side):
    """Рука от первого лица - цельный брусок. Ноль - место, где в ней зажато древко; само древко идёт вдоль y."""
    f = Fig(["hand"])
    d = np.array([-0.62, -0.62, 0.40 * side])
    d /= np.linalg.norm(d)
    side_ = np.cross(d, [0, 1.0, 0])
    side_ /= np.linalg.norm(side_)
    R = np.stack([d, np.cross(side_, d), side_], 1)
    at = lambda t: d * t
    f.rbox(at(0.105), [0.165, 0.050, 0.050], 0.024, SKIN, "hand", 8, R=R, fine=True)
    f.rbox(at(0.300), [0.030, 0.060, 0.060], 0.014, [0.84] * 3, "hand", 6, R=R, fine=True)
    f.rbox(at(0.76), [0.46, 0.056, 0.056], 0.024, WHITE, "hand", 6, R=R, fine=True)
    return f.mesh(1.0)


def arms():
    return {"arm_r": player_arm(1), "arm_l": player_arm(-1)}
