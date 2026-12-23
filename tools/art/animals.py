"""Звери и птицы: тело, голова и ноги отдельными частями - игра качает их сама."""

import math

import numpy as np

from items import fish_mesh
from lib import Mesh, hx, n3, ss

META = {}


def loft(m, st, top, belly, n=12, back=None, belly_at=-0.35, bump=0.0, stripes=None, spots=None):
    """Тело по сечениям (z, y, полуширина, полувысота), голова в -z."""
    th = np.arange(n) * 2 * np.pi / n
    V, C = [], []
    a, b, k = hx(top), hx(belly), hx(back if back is not None else top)
    for i, (z, y, rx, ry) in enumerate(st):
        s, c = np.sin(th), np.cos(th)
        r = 1 + bump * np.array([n3((t * 1.3, z * 3, 1), 1) for t in th])
        V.append(np.stack([c * rx * r, y + s * ry * r, np.full(n, z)], 1))
        col = a + (b - a) * ss(belly_at + 0.25, belly_at - 0.25, s)[:, None]
        col = col + (k - col) * ss(0.72, 0.98, s)[:, None]
        if stripes is not None:
            w = ss(0.25, 0.55, np.sin(z * stripes[1] + 0.7 * np.sin(th * 2)))
            col = col + (hx(stripes[0]) - col) * (w * ss(-0.5, 0.1, s))[:, None] if np.ndim(w) else col
        if spots is not None:
            w = np.array([ss(0.12, 0.3, n3((math.cos(t) * 2, math.sin(t) * 2, z * spots[1]), 1, 4)) for t in th])
            col = col + (hx(spots[0]) - col) * w[:, None]
        C.append(col)
    V, C = np.concatenate(V), np.concatenate(C)
    q, i = np.arange(n)[None], np.arange(len(st) - 1)[:, None] * n
    q2 = (q + 1) % n
    F = np.concatenate([np.stack([i + q, i + n + q2, i + q2], -1).reshape(-1, 3), np.stack([i + q, i + n + q, i + n + q2], -1).reshape(-1, 3)])
    m.add(V, F[:, ::-1], C)
    for k_, z, s_ in ((0, st[0], -1), (len(st) - 1, st[-1], 1)):
        ring = V[k_ * n:(k_ + 1) * n]
        m.add(np.vstack([ring, [[0, z[1], z[0] + s_ * z[2] * 0.25]]]), [[(j + 1) % n, j, n] if s_ < 0 else [j, (j + 1) % n, n] for j in range(n)][:], np.vstack([C[k_ * n:(k_ + 1) * n], [C[k_ * n]]]))


def leg(h, r, col, foot, hoof=True, bend=0.05, paw=1.0):
    m = Mesh(2)
    P = [[0, 0.04, 0], [0, -h * 0.25, 0.01], [0, -h * 0.52, bend], [0, -h * 0.80, bend * 0.35], [0, -h * 0.93, 0]]
    m.tube(P, [r * 1.35, r * 1.15, r * 0.66, r * 0.52, r * 0.60], 7, [col, col, col, foot if not hoof else col, foot])
    if hoof:
        m.tube([[0, -h * 0.92, 0], [0, -h, -0.01]], [r * 0.60, r * 0.78], 7, 0x3A3028, caps=0x2A221C)
    else:
        m.ball([0, -h + r * 0.45 * paw, -r * 0.45], [r * 0.85 * paw, r * 0.5 * paw, r * 1.15 * paw], foot, k=1)
    return m


def eyes(m, x, y, z, r=0.012, col=0x15120F):
    for s in (-1, 1):
        m.ball([s * x, y, z], r, col, k=1)
        m.ball([s * (x + r * 0.55), y + r * 0.45, z - r * 0.5], r * 0.3, 0xFFFFFF, k=0)


def ears(m, x, y, z, h, w, col, inner, out=0.4, back=0.2):
    for s in (-1, 1):
        a, t = np.array([s * x, y, z]), np.array([s * (x + h * out), y + h, z + h * back])
        b0, b1 = a + [0, 0, -w * 0.5], a + [s * w * 0.4, -w * 0.1, w * 0.5]
        mid = (a + t) / 2 + [s * w * 0.45, 0, w * 0.2]
        V = [b0, b1, t, mid]
        m.add(V, [[0, 1, 3], [1, 2, 3], [2, 0, 3], [0, 2, 1], [0, 3, 1], [1, 3, 2], [2, 3, 0], [0, 1, 2]], np.array([hx(col), hx(col), hx(col), hx(inner)]), np.tile([s * 0.5, 0.3, -0.8], (4, 1)))


def antlers(m, base, size, col=0xC9B48E, tines=3):
    for s in (-1, 1):
        p = np.array([s * base[0], base[1], base[2]])
        P = [p, p + np.array([s * 0.10, 0.14, 0.06]) * size, p + np.array([s * 0.20, 0.30, 0.04]) * size, p + np.array([s * 0.18, 0.46, -0.04]) * size]
        m.tube(P, np.array([0.018, 0.016, 0.012, 0.004]) * size, 6, col)
        for q in range(tines):
            a = P[1] + (P[3] - P[1]) * (q / tines)
            m.tube([a, a + np.array([s * 0.02, 0.09, -0.11]) * size], np.array([0.011, 0.003]) * size, 5, col)


def beast(o, name, body, head, legs, tail=None, hoof=True, extra=None, head_at=None, scale=1.0):
    """Собрать части и запомнить точки крепления."""
    (hf, rf, xf, zf, yf), (hh, rh, xh, zh, yh), c, foot = legs
    o[f"a_{name}_body"], o[f"a_{name}_head"] = body.bake(14, 0.35, 0.5), head.bake(14, 0.2, 0.5)
    o[f"a_{name}_legf"], o[f"a_{name}_legh"] = leg(hf, rf, c, foot, hoof, 0.03), leg(hh, rh, c, foot, hoof, 0.07)
    if tail is not None:
        o[f"a_{name}_tail"] = tail[0]
    META[name] = {"head": list(head_at), "legf": [xf, yf, zf], "legh": [xh, yh, zh], "tail": list(tail[1]) if tail else None, "h": float(max(yf, yh)), "len": abs(zf - zh)}


def build():
    o = {}
    # олень
    b = Mesh(1)
    loft(b, [(-0.62, 1.12, 0.10, 0.15), (-0.45, 1.02, 0.17, 0.23), (-0.15, 0.98, 0.20, 0.25), (0.20, 0.99, 0.20, 0.23), (0.48, 1.01, 0.18, 0.21), (0.60, 1.02, 0.08, 0.11)], 0x9A6A42, 0xDCC3A0, back=0x6E4A2E)
    b.ball([0, 1.05, 0.62], [0.09, 0.11, 0.05], 0xEFE3D0, k=1)
    h = Mesh(1)
    loft(h, [(-0.50, 0.44, 0.035, 0.035), (-0.42, 0.46, 0.05, 0.05), (-0.30, 0.51, 0.075, 0.08), (-0.18, 0.52, 0.08, 0.09), (-0.10, 0.44, 0.075, 0.10), (-0.02, 0.18, 0.085, 0.12), (0.06, -0.06, 0.11, 0.17)], 0x9A6A42, 0xD8BE9A, back=0x7E5636)
    h.ball([0, 0.445, -0.51], [0.028, 0.024, 0.02], 0x2A221C, k=1)
    eyes(h, 0.072, 0.545, -0.27, 0.016)
    ears(h, 0.055, 0.58, -0.16, 0.14, 0.07, 0x8A5E3A, 0xE0C8A8, 0.9)
    g = Mesh(1).put(h)
    antlers(h, (0.04, 0.60, -0.18), 1.25)
    beast(o, "deer", b, h, ((0.88, 0.055, 0.12, -0.40, 0.88), (0.92, 0.062, 0.12, 0.42, 0.92), 0x8A5E3A, 0x7A5232), head_at=(0, 1.10, -0.55))
    o["a_doe_body"], o["a_doe_legf"], o["a_doe_legh"], o["a_doe_head"] = o["a_deer_body"], o["a_deer_legf"], o["a_deer_legh"], g.bake(14, 0.2, 0.5)
    META["doe"] = META["deer"]
    # кабан
    b = Mesh(2)
    loft(b, [(-0.55, 0.62, 0.15, 0.20), (-0.35, 0.62, 0.22, 0.29), (0.0, 0.58, 0.22, 0.26), (0.35, 0.56, 0.20, 0.23), (0.52, 0.56, 0.10, 0.12)], 0x5A4434, 0x6E5644, back=0x33261E, bump=0.08)
    for q in range(9):
        z = -0.5 + q * 0.09
        b.hull([[0.02, 0.84 - q * 0.012, z], [-0.02, 0.84 - q * 0.012, z], [0, 0.97 - q * 0.016, z + 0.09], [0, 0.82 - q * 0.012, z + 0.10]], 0x33261E)
    h = Mesh(2)
    loft(h, [(-0.46, -0.10, 0.055, 0.055), (-0.40, -0.09, 0.06, 0.065), (-0.22, 0.0, 0.10, 0.12), (-0.06, 0.06, 0.15, 0.18), (0.08, 0.04, 0.17, 0.21)], 0x5A4434, 0x6E5644, back=0x3E2E24)
    h.tube([[0, -0.10, -0.455], [0, -0.10, -0.475]], 0.058, 9, 0xA57A6A, caps=0x8A5E52)
    for s in (-1, 1):
        h.tube([[s * 0.05, -0.12, -0.38], [s * 0.085, -0.07, -0.41], [s * 0.085, -0.02, -0.40]], [0.012, 0.009, 0.002], 5, 0xF2EBDD)
    eyes(h, 0.092, 0.055, -0.20, 0.013)
    ears(h, 0.08, 0.13, -0.05, 0.12, 0.09, 0x4A382C, 0x8A6A5A, 0.4)
    beast(o, "boar", b, h, ((0.44, 0.055, 0.13, -0.34, 0.44), (0.44, 0.06, 0.13, 0.34, 0.44), 0x4A382C, 0x3A2C22), head_at=(0, 0.64, -0.52), tail=(Mesh(1).tube([[0, 0, 0], [0, -0.06, 0.05], [0, -0.14, 0.05]], [0.014, 0.010, 0.016], 5, 0x33261E), (0, 0.62, 0.55)))
    # кролик
    b = Mesh(3)
    loft(b, [(-0.13, 0.13, 0.045, 0.05), (-0.05, 0.14, 0.075, 0.08), (0.06, 0.15, 0.09, 0.10), (0.15, 0.13, 0.06, 0.07)], 0xA08A6E, 0xE6DAC6, back=0x8A745A)
    b.ball([0, 0.15, 0.19], 0.035, 0xF4EFE6, k=1)
    h = Mesh(3).ball([0, 0.05, -0.05], [0.05, 0.05, 0.065], 0xA08A6E, k=2, top=0x8A745A).ball([0, 0.035, -0.105], [0.022, 0.018, 0.018], 0xE6DAC6, k=1)
    eyes(h, 0.043, 0.062, -0.07, 0.010)
    ears(h, 0.018, 0.09, -0.03, 0.14, 0.04, 0x9A8468, 0xE0B4A4, 0.15, 0.25)
    beast(o, "rabbit", b, h, ((0.10, 0.018, 0.04, -0.09, 0.10), (0.11, 0.030, 0.06, 0.09, 0.11), 0x9A8468, 0xC9B79E), hoof=False, head_at=(0, 0.17, -0.13))

    # хищники одной породы
    def canine(name, top, belly, back, s, tailc, ear=0.10):
        b = Mesh(4)
        loft(b, [(-0.40, 0.66, 0.11, 0.15), (-0.25, 0.62, 0.15, 0.20), (0.05, 0.62, 0.135, 0.16), (0.32, 0.64, 0.125, 0.15), (0.44, 0.65, 0.07, 0.09)], top, belly, back=back, bump=0.06)
        h = Mesh(4)
        loft(h, [(-0.36, 0.05, 0.030, 0.030), (-0.30, 0.055, 0.038, 0.040), (-0.20, 0.08, 0.060, 0.055), (-0.13, 0.115, 0.095, 0.095), (-0.02, 0.10, 0.10, 0.11), (0.10, 0.0, 0.11, 0.15)], top, belly, back=back, belly_at=-0.1)
        h.ball([0, 0.075, -0.365], 0.017, 0x1A1512, k=1)
        eyes(h, 0.062, 0.135, -0.175, 0.012, 0x3A2A12)
        ears(h, 0.045, 0.19, -0.07, ear, 0.075, back, belly, 0.25, 0.1)
        t = Mesh(4).tube([[0, 0, 0], [0, -0.06, 0.12], [0, -0.18, 0.24], [0, -0.32, 0.30]], [0.035, 0.055, 0.055, 0.008], 8, [top, top, back, tailc], ridge=0.05)
        beast(o, name, Mesh(4).put(b, s=s), Mesh(4).put(h, s=s), ((0.55 * s, 0.045 * s, 0.09 * s, -0.27 * s, 0.55 * s), (0.56 * s, 0.05 * s, 0.09 * s, 0.32 * s, 0.56 * s), top, belly), hoof=False, head_at=(0, 0.74 * s, -0.40 * s), tail=(Mesh(4).put(t, s=s), (0, 0.70 * s, 0.44 * s)))

    canine("wolf", 0x7E7C78, 0xC9C4BA, 0x504E4C, 1.25, 0x3E3C3A)
    canine("fox", 0xCC6A2C, 0xF0E4D2, 0xB0541E, 0.72, 0xF6F0E6, 0.14)
    canine("dog", 0xB08A58, 0xEADFC8, 0x8A6638, 0.95, 0xEADFC8)

    def bear(name, top, belly, back):
        b = Mesh(5)
        loft(b, [(-0.72, 0.98, 0.22, 0.25), (-0.45, 1.02, 0.33, 0.38), (0.0, 0.95, 0.36, 0.38), (0.42, 0.94, 0.34, 0.36), (0.68, 0.92, 0.18, 0.20)], top, belly, back=back, bump=0.05, n=14)
        h = Mesh(5)
        loft(h, [(-0.46, -0.03, 0.060, 0.055), (-0.38, -0.02, 0.075, 0.075), (-0.26, 0.04, 0.12, 0.12), (-0.14, 0.08, 0.17, 0.17), (0.02, 0.07, 0.19, 0.20), (0.16, 0.0, 0.21, 0.24)], top, belly, back=back, belly_at=-0.3)
        h.ball([0, 0.015, -0.47], [0.035, 0.026, 0.02], 0x1A1512, k=1)
        eyes(h, 0.092, 0.12, -0.25, 0.016)
        for s in (-1, 1):
            h.ball([s * 0.13, 0.24, -0.06], [0.055, 0.055, 0.03], back, k=1)
        beast(o, name, b, h, ((0.72, 0.105, 0.22, -0.45, 0.72), (0.72, 0.115, 0.22, 0.42, 0.72), top, back), hoof=False, head_at=(0, 1.08, -0.72))

    bear("bear", 0x6B4A32, 0x7E5A3E, 0x503624)
    bear("polar", 0xEDEAE0, 0xF8F6F0, 0xDCD8CC)
    # тигр
    b = Mesh(6)
    loft(b, [(-0.55 + i * 0.075, 0.72 + 0.02 * math.sin(i), 0.13 + 0.05 * math.sin(math.pi * min(1, (i + 2) / 16)), 0.16 + 0.06 * math.sin(math.pi * min(1, (i + 2) / 16))) for i in range(15)], 0xD98A32, 0xF6EBDA, back=0xC27424, stripes=(0x2A1E16, 34))
    h = Mesh(6)
    loft(h, [(-0.30, 0.02, 0.05, 0.05), (-0.25, 0.03, 0.07, 0.07), (-0.17, 0.07, 0.115, 0.11), (-0.06, 0.08, 0.13, 0.13), (0.08, 0.02, 0.13, 0.16)], 0xD98A32, 0xF6EBDA, belly_at=-0.1)
    h.ball([0, 0.05, -0.31], [0.022, 0.016, 0.014], 0xB5605A, k=1)
    eyes(h, 0.072, 0.115, -0.185, 0.015, 0x3A4A1A)
    for s in (-1, 1):
        h.ball([s * 0.09, 0.20, -0.05], [0.04, 0.042, 0.02], 0x2A1E16, k=1)
        for q in range(3):
            h.tube([[s * 0.05, 0.17 - q * 0.03, -0.17 + 0.02 * q], [s * 0.115, 0.16 - q * 0.05, -0.13]], 0.008, 4, 0x2A1E16)
    beast(o, "tiger", b, h, ((0.62, 0.065, 0.12, -0.38, 0.62), (0.62, 0.075, 0.12, 0.38, 0.62), 0xD98A32, 0xF6EBDA), hoof=False, head_at=(0, 0.82, -0.55), tail=(Mesh(6).tube([[0, 0, 0], [0, -0.12, 0.14], [0, -0.35, 0.24], [0, -0.45, 0.40], [0, -0.40, 0.52]], [0.03, 0.028, 0.026, 0.026, 0.022], 7, [0xD98A32, 0x2A1E16, 0xD98A32, 0x2A1E16, 0x2A1E16]), (0, 0.80, 0.50)))

    # домашние и копытные
    def cattle(name, top, belly, back, s=1.0, spots=None, horns=True, hump=0, neck=0.0, snout=0xD9A594, woolly=False, tail=True):
        b = Mesh(7)
        st = [(-0.68, 1.02, 0.18, 0.24), (-0.45, 1.00, 0.27, 0.34), (0.0, 0.96, 0.31, 0.36), (0.45, 0.98, 0.28, 0.33), (0.66, 1.02, 0.14, 0.18)]
        loft(b, st, top, belly, back=back, spots=spots, n=14, bump=0.0 if not woolly else 0.10)
        if woolly:
            for q in range(26):
                a, z = q * 2.4, -0.62 + 1.2 * ((q * 0.618) % 1)
                b.ball([math.cos(a) * 0.29, 0.99 + math.sin(a) * 0.31, z], 0.15, back if q % 5 == 0 else top, k=1, bump=0.3, f=3)
        for q in range(hump):
            b.ball([0, 1.36, -0.22 + q * 0.5], [0.17, 0.24, 0.20], back, k=2)
        h = Mesh(7)
        n_ = neck
        loft(h, [(-0.56, -0.02 + n_, 0.075, 0.075), (-0.48, 0.0 + n_, 0.09, 0.09), (-0.32, 0.08 + n_, 0.10, 0.11), (-0.18, 0.13 + n_, 0.115, 0.13), (-0.06, 0.08 + n_ * 0.8, 0.11, 0.15), (0.08, -0.06 + n_ * 0.2, 0.15, 0.22)], top, belly, back=back, belly_at=-0.6)
        h.ball([0, -0.03 + n_, -0.57], [0.075, 0.062, 0.035], snout, k=1)
        eyes(h, 0.102, 0.155 + n_, -0.30, 0.018)
        ears(h, 0.10, 0.18 + n_, -0.14, 0.14, 0.09, back, snout, 1.3, 0.1)
        if horns:
            for s_ in (-1, 1):
                h.tube([[s_ * 0.07, 0.23 + n_, -0.16], [s_ * 0.17, 0.27 + n_, -0.18], [s_ * 0.21, 0.36 + n_, -0.22]], [0.025, 0.020, 0.004], 6, 0xE6DCC4)
        if woolly:
            for q in range(5):
                h.ball([0.07 * math.sin(q * 1.3), 0.21 + n_, -0.18 + 0.04 * q], 0.07, top, k=1, bump=0.3, f=3)
        t = (Mesh(7).put(Mesh(7).tube([[0, 0, 0], [0, -0.25, 0.05], [0, -0.52, 0.04], [0, -0.66, 0.04]], [0.02, 0.014, 0.012, 0.034], 5, [back, back, back, 0x3A2C22]), s=s), (0, 1.12 * s, 0.68 * s)) if tail else None
        beast(o, name, Mesh(7).put(b, s=s), Mesh(7).put(h, s=s), ((0.78 * s, 0.075 * s, 0.17 * s, -0.42 * s, 0.78 * s), (0.80 * s, 0.085 * s, 0.17 * s, 0.44 * s, 0.80 * s), top if not woolly else 0x3E342E, belly if not woolly else 0x3E342E), head_at=(0, 1.12 * s, -0.64 * s), tail=t)

    cattle("cow", 0xEFE6D8, 0xF6F0E6, 0xE6DCCB, 1.0, spots=(0x5A3E2C, 2.4))
    cattle("sheep", 0xF1EBDD, 0xE6DECC, 0xE2DAC8, 0.64, horns=False, woolly=True, snout=0x3E342E, tail=False)
    cattle("goat", 0xC9B79E, 0xEFE6D8, 0x8A745A, 0.62, snout=0xB89A84, neck=0.12)
    cattle("horse", 0x8A5230, 0x9A6440, 0x6E3E22, 1.18, horns=False, neck=0.52, snout=0x4A3426)
    m = o["a_horse_head"]
    for q in range(9):
        m.hull([[0.018, 0.80 - q * 0.075, -0.20 + q * 0.035], [-0.018, 0.80 - q * 0.075, -0.20 + q * 0.035], [0, 0.90 - q * 0.075, -0.12 + q * 0.04], [0.03, 0.72 - q * 0.075, -0.02 + q * 0.04]], 0x2E1E14)
    cattle("camel", 0xC9A066, 0xD9B884, 0xB58A50, 1.25, horns=False, hump=2, neck=0.60, snout=0xB08A60)
    # курица
    b = Mesh(8)
    b.ball([0, 0.22, 0.02], [0.085, 0.09, 0.13], 0xF2EADC, k=2, top=0xE6D8BE)
    for q in range(5):
        b.blade([0, 0.25, 0.11], [(q - 2) * 0.03, 0.40 - 0.02 * abs(q - 2), 0.20], 0.05, 0xD9C4A0, 0x5A3E2C, kind=0, seg=2)
        b.blade([0, 0.25, 0.112], [(q - 2) * 0.03, 0.40 - 0.02 * abs(q - 2), 0.202], 0.05, 0xD9C4A0, 0x5A3E2C, kind=0, seg=2, up=[0, -1, 0])
    for s in (-1, 1):
        b.ball([s * 0.08, 0.23, 0.03], [0.02, 0.055, 0.085], 0xD9C4A0, k=1)
    h = Mesh(8).tube([[0, -0.06, 0.03], [0, 0.05, 0], [0, 0.10, -0.01]], [0.05, 0.032, 0.034], 8, 0xF2EADC).ball([0, 0.115, -0.015], 0.038, 0xF2EADC, k=2)
    h.hull([[0.012, 0.115, -0.045], [-0.012, 0.115, -0.045], [0, 0.10, -0.045], [0, 0.108, -0.085]], 0xE9A236)
    for q in range(3):
        h.ball([0, 0.155 - 0.004 * q, -0.035 + 0.022 * q], [0.008, 0.017, 0.013], 0xD0382E, k=1)
    h.ball([0, 0.08, -0.048], [0.008, 0.016, 0.008], 0xD0382E, k=1)
    eyes(h, 0.032, 0.125, -0.032, 0.006)
    o["a_chicken_body"], o["a_chicken_head"] = b, h
    lg = Mesh(8).tube([[0, 0, 0], [0, -0.13, 0]], 0.009, 5, 0xE9A236)
    for q in (-1, 0, 1):
        lg.tube([[0, -0.128, 0], [q * 0.028, -0.133, -0.045]], [0.007, 0.003], 4, 0xE9A236)
    o["a_chicken_legf"] = o["a_chicken_legh"] = lg
    META["chicken"] = {"head": [0, 0.28, -0.08], "legf": [0.04, 0.14, 0.02], "legh": None, "tail": None, "h": 0.14, "len": 0.2}
    # обезьяна
    b = Mesh(9)
    b.ball([0, 0.42, 0.02], [0.13, 0.19, 0.12], 0x7A5638, k=2).ball([0, 0.40, -0.04], [0.09, 0.14, 0.08], 0xC9A57E, k=2)
    h = Mesh(9).ball([0, 0.10, -0.01], [0.10, 0.10, 0.09], 0x7A5638, k=2).ball([0, 0.085, -0.055], [0.075, 0.07, 0.05], 0xD9B48E, k=2).ball([0, 0.05, -0.09], [0.045, 0.03, 0.03], 0xE0C09C, k=1)
    eyes(h, 0.03, 0.11, -0.095, 0.010)
    for s in (-1, 1):
        h.ball([s * 0.105, 0.10, 0.0], [0.02, 0.04, 0.03], 0xD9B48E, k=1)
    o["a_monkey_body"], o["a_monkey_head"], o["a_monkey_legf"], o["a_monkey_legh"] = b, h, leg(0.42, 0.034, 0x7A5638, 0xD9B48E, False, 0.03), leg(0.30, 0.040, 0x7A5638, 0xD9B48E, False, 0.06)
    o["a_monkey_tail"] = Mesh(9).tube([[0, 0, 0], [0, 0.02, 0.18], [0, 0.18, 0.30], [0, 0.34, 0.24], [0, 0.34, 0.14]], [0.02, 0.018, 0.016, 0.014, 0.010], 6, 0x6A4A30)
    META["monkey"] = {"head": [0, 0.60, 0], "legf": [0.13, 0.52, -0.02], "legh": [0.08, 0.30, 0.04], "tail": [0, 0.32, 0.12], "h": 0.3, "len": 0.2}
    # крокодил
    b = Mesh(10)
    loft(b, [(-0.55, 0.24, 0.15, 0.10), (-0.3, 0.25, 0.22, 0.13), (0.15, 0.25, 0.23, 0.13), (0.55, 0.23, 0.15, 0.10), (1.0, 0.19, 0.08, 0.07), (1.45, 0.16, 0.02, 0.02)], 0x5E7040, 0xC9C08A, back=0x46562E, belly_at=-0.3)
    for q in range(14):
        z = -0.5 + q * 0.13
        w = 0.09 * (1 - max(0, z) * 0.5)
        for s in (-1, 1):
            b.hull([[s * w, 0.33 - max(0, z - 0.3) * 0.10, z], [s * w + 0.02, 0.32 - max(0, z - 0.3) * 0.10, z + 0.05], [s * w - 0.02, 0.32 - max(0, z - 0.3) * 0.10, z + 0.05], [s * w, 0.38 - max(0, z - 0.3) * 0.10, z + 0.06]], 0x46562E)
    h = Mesh(10)
    loft(h, [(-0.72, -0.02, 0.055, 0.03), (-0.5, -0.01, 0.075, 0.045), (-0.25, 0.01, 0.10, 0.06), (-0.12, 0.03, 0.13, 0.085), (0.08, 0.01, 0.14, 0.10)], 0x5E7040, 0xC9C08A, back=0x46562E)
    for s in (-1, 1):
        h.ball([s * 0.07, 0.115, -0.16], 0.03, 0x5E7040, k=1).ball([s * 0.085, 0.125, -0.172], 0.017, 0xE0C040, k=1)
        for q in range(7):
            h.hull([[s * 0.08, 0.0, -0.66 + q * 0.07], [s * 0.07, 0.0, -0.64 + q * 0.07], [s * 0.075, 0.0, -0.625 + q * 0.07], [s * 0.083, -0.035, -0.645 + q * 0.07]], 0xF6F1E2)
    beast(o, "croc", b, h, ((0.22, 0.05, 0.22, -0.34, 0.22), (0.22, 0.055, 0.22, 0.38, 0.22), 0x5E7040, 0x46562E), hoof=False, head_at=(0, 0.25, -0.55))
    # птица в полёте: тело и крылья
    for name, c, w, k in (("gull", 0xF4F2EC, 0xA9B4BE, 1.0), ("crow", 0x2A2A2E, 0x1E1E22, 0.9), ("eagle", 0x6A4A30, 0x4A3220, 2.0), ("parrot", 0xD0382E, 0x2E7FC0, 0.7)):
        b = Mesh(11)
        b.ball([0, 0, 0], np.array([0.055, 0.055, 0.15]) * k, c, k=2).ball(np.array([0, 0.03, -0.15]) * k, 0.045 * k, c if name != "eagle" else 0xF4EFE4, k=2)
        b.hull(np.array([[0.012, 0.03, -0.185], [-0.012, 0.03, -0.185], [0, 0.015, -0.185], [0, 0.02, -0.235]]) * k, 0xE9A236)
        b.hull(np.array([[0.02, 0, 0.12], [-0.02, 0, 0.12], [0.05, 0.005, 0.27], [-0.05, 0.005, 0.27], [0, 0.015, 0.14]]) * k, w)
        o[f"a_{name}_body"] = b
        m = Mesh(11)
        V = np.array([[0, 0, -0.06], [0, 0, 0.07], [0.22, 0.02, -0.07], [0.22, 0.02, 0.06], [0.50, 0.0, 0.03], [0.46, 0.0, 0.07]]) * k
        F = np.array([[0, 2, 1], [1, 2, 3], [2, 4, 3], [3, 4, 5]])
        C = np.array([hx(c), hx(w), hx(c), hx(w), hx(w) * 0.6, hx(w) * 0.6])
        m.add(V, F, C, np.tile([0, 1.0, 0], (6, 1))).add(V - [0, 0.004, 0], F[:, ::-1], C * 0.92, np.tile([0, -1.0, 0], (6, 1)))
        o[f"a_{name}_wing"] = m
    for k, a in {"perch": (0x5E7A46, 0xE6DDB8, 0xD0623A, 1.0, 1.0), "salmon": (0x6E7E8C, 0xF0D2C4, 0x5A6A78, 1.7, 0.95), "cod": (0x7E7258, 0xEFE6D0, 0x6A5E48, 1.9, 1.0), "tropic": (0x2E7FC0, 0xF4D84E, 0xF0A030, 0.8, 1.5)}.items():
        o[f"a_fish_{k}"] = fish_mesh(a[0], a[1], a[2], s=a[3], tall=a[4])
    s = fish_mesh(0x66727E, 0xE9ECEC, 0x55606A, s=1.0, tall=0.95, long=1.0)
    sh = Mesh(12).put(s, s=[8.0, 8.0, 8.5])
    sh.hull([[0.03, 0.42, -0.2], [-0.03, 0.42, -0.2], [0, 0.85, 0.22], [0, 0.40, 0.3], [0.02, 0.4, 0.1], [-0.02, 0.4, 0.1]], 0x55606A)
    o["a_shark"] = sh
    for k in list(o):
        if k.endswith("_body") and k.split("_")[1] in ("gull", "crow", "parrot", "eagle", "chicken", "monkey"):
            o[k] = o[k].bake(10, 0.15, 0.4)
    return o
