"""Рыбы и акула: пухлое тельце, толстые плавники, круглые глаза - как на рендере моря. Нос к -z, размеры в метрах."""

import math

import numpy as np

from lib import Mesh, hx
from flora import knob

BLACK, WHITE = 0x1F1A1A, 0xFDFAF2


def turn_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]], float)


def lump(m, c, r, col, su=6, sv=4, R=None):
    """Плоский или круглый комок: плавник, глаз."""
    V, F = knob((0, 0, 0), r, su, sv, 0.0, 0.0)
    N = V / np.square(np.asarray(r, float))
    if R is not None:
        V, N = V @ R.T, N @ R.T
    m.add(V + np.asarray(c, float), F, hx(col), N)


def body(m, prof, back, belly, stripe=None, bands=(), n=10):
    """Тельце по кольцам [z, полуширина, полувысота]: спина темнее, брюшко светлое, поперёк - полосы."""
    back, belly = hx(back), hx(belly)
    P, C = [], []
    for q, (z, w, h) in enumerate(prof):
        a = np.arange(n) * 2 * np.pi / n + np.pi / 2
        P.append(np.stack([np.cos(a) * w, np.sin(a) * h, np.full(n, z)], 1))
        t = np.clip((0.10 - np.sin(a)) / 0.55, 0, 1)[:, None]
        c = back * (1 - t) + belly * t
        C.append(np.tile(hx(stripe), (n, 1)) * 0.85 + c * 0.15 if q in bands else c)
    k = len(prof)
    P += [np.array([[0, 0, prof[0][0] - prof[0][1] * 0.6]]), np.array([[0, 0, prof[-1][0]]])]
    C += [((back + belly) / 2)[None], back[None]]
    F = []
    for i in range(k - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            F += [[a, b, b + n], [a, b + n, a + n]]
    for j in range(n):
        F += [[k * n, (j + 1) % n, j], [k * n + 1, (k - 1) * n + j, (k - 1) * n + (j + 1) % n]]
    P, F = np.concatenate(P), np.array(F)
    # Грани наружу: проверяем по первой.
    f = F[0]
    if np.cross(P[f[1]] - P[f[0]], P[f[2]] - P[f[0]]) @ (P[f].mean(0) * [1, 1, 0]) < 0:
        F = F[:, ::-1]
    m.add(P, F, np.concatenate(C))


def fish(back, belly, fin, s=1.0, tall=1.0, stripe=None, bands=()):
    m = Mesh(1)
    k = 0.45 * s
    prof = []
    for i in range(9):
        t = i / 8
        w = math.sin(min(t * 0.80 + 0.045, 1) * math.pi) ** 0.75
        prof.append((k * (-0.32 + t * 0.62), k * 0.105 * w, k * 0.17 * w * tall))
    body(m, prof, back, belly, stripe, bands)
    for q in (-1, 1):
        lump(m, [0, k * q * 0.085 * tall, k * 0.375], [k * 0.022, k * 0.115 * tall, k * 0.062], fin, R=turn_x(q * 0.62))
        lump(m, [k * q * 0.125, k * -0.055, k * 0.01], [k * 0.060, k * 0.016, k * 0.045], fin, 5, 3)
        lump(m, [k * q * 0.068, k * 0.045 * tall, k * -0.205], [k * 0.026, k * 0.040, k * 0.040], WHITE)
        lump(m, [k * q * 0.088, k * 0.045 * tall, k * -0.213], [k * 0.012, k * 0.023, k * 0.023], BLACK, 5, 3)
    lump(m, [0, k * 0.150 * tall, k * 0.03], [k * 0.020, k * 0.085 * tall, k * 0.155], fin, 7, 4, turn_x(0.25))
    lump(m, [0, k * -0.145 * tall, k * 0.10], [k * 0.018, k * 0.055 * tall, k * 0.085], fin, 6, 3, turn_x(-0.35))
    return m


def shark():
    m = Mesh(1)
    prof = [(-1.20, 0.10, 0.09), (-1.05, 0.21, 0.19), (-0.75, 0.31, 0.30), (-0.30, 0.36, 0.38), (0.15, 0.31, 0.34), (0.60, 0.20, 0.23), (0.98, 0.10, 0.12), (1.16, 0.06, 0.08)]
    body(m, prof, 0x7F92A4, 0xF2F5F6, n=14)
    g = 0x6C8094
    lump(m, [0, 0.50, 0.00], [0.055, 0.36, 0.22], g, 8, 6, turn_x(0.45))
    lump(m, [0, 0.27, 1.32], [0.045, 0.40, 0.14], g, 8, 6, turn_x(0.62))
    lump(m, [0, -0.14, 1.26], [0.040, 0.24, 0.11], g, 8, 5, turn_x(-0.62))
    lump(m, [0, 0.20, 0.78], [0.030, 0.10, 0.10], g, 6, 4, turn_x(0.4))
    for q in (-1, 1):
        c, d = math.cos(0.42), math.sin(0.42) * q
        lump(m, [q * 0.52, -0.20, -0.18], [0.34, 0.045, 0.15], g, 8, 5, np.array([[c, d, 0], [-d, c, 0], [0, 0, 1]]))
        lump(m, [q * 0.235, 0.075, -0.90], [0.035, 0.050, 0.050], WHITE, 7, 5)
        lump(m, [q * 0.262, 0.075, -0.912], [0.016, 0.030, 0.030], BLACK, 6, 4)
        for i in range(3):
            lump(m, [q * (0.325 + 0.012 * i), -0.02, -0.52 + i * 0.075], [0.022, 0.085, 0.014], 0x5E7286, 5, 3)
    # Улыбка по нижней стороне морды.
    a = np.linspace(-1.15, 1.15, 9)
    m.tube(np.stack([np.sin(a) * 0.235, -0.120 - 0.02 * np.cos(a), -1.115 + 0.25 * (1 - np.cos(a))], 1), [0.012] * 9, 5, 0x4A5866)
    return m


FISH = {
    "perch": (0xA9C45C, 0xF8F0C8, 0xE58A4C, 1.0, 1.05, 0x5F7E3E, (3, 5)),
    "salmon": (0xF0A488, 0xFDECDE, 0xD87E68, 1.6, 0.90, None, ()),
    "cod": (0xDDB060, 0xFDF4DE, 0xB98A48, 1.8, 0.92, 0xF6E6BE, (4,)),
    "tropic": (0x3F9BDC, 0xF7DC62, 0xF2A03E, 0.8, 1.35, 0xFDF4D8, (3, 5)),
}


def build():
    out = {**{f"a_fish_{k}": fish(*a) for k, a in FISH.items()}, "a_shark": shark()}
    for k, m in out.items():
        m.reach = 0.5 if k == "a_shark" else 0.08  # тень только в складках: рыбка маленькая
    return out
