"""Столярка: доски и брусья с круглыми краями и всё, что стоит в таверне, - стойка, посуда на ней, полка с бутылками."""

import math

import numpy as np

from items import WOOD, Kit, Soft, slab
from lib import hx, rot

IRON, BRASS = 0x6D6A70, 0xC9A04A


def pill(size, axis, r, e, corner=3, rings=4, flare=0.14):
    """Брусок без острых мест: в плоскости поперёк axis углы скруглены радиусом r, к торцам по axis края завалены на e.

    Возвращает точки, грани и нормали в метрах. Граней: 2 * n * (rings - 1) + 2 * (n - 2), где n = 4 * corner.
    """
    h = np.asarray(size, float) / 2
    u, w = (axis + 1) % 3, (axis + 2) % 3
    r = min(r, h[u] * 0.98, h[w] * 0.98)
    e, deep = min(e, r * 0.9), min(e, h[axis] * 0.96)
    out, dirs = [], []
    for q, (su, sw) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for a in (np.linspace(0, 90, corner) if corner > 1 else [45]) + q * 90:
            c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
            out.append([su * (h[u] - r), sw * (h[w] - r)])
            dirs.append([c, s])
    out, dirs = np.array(out), np.array(dirs)
    n = len(out)
    rows = {4: ((1.0, e, 1.0, flare), (1.0 - deep / h[axis] * 0.72, 0.0, 0.42, 1.0), (-1.0 + deep / h[axis] * 0.72, 0.0, -0.42, 1.0), (-1.0, e, -1.0, flare)),
            3: ((1.0, e, 1.0, flare), (0.0, 0.0, 0.0, 1.0), (-1.0, e, -1.0, flare)),
            2: ((1.0, 0.0, 0.5, 1.0), (-1.0, 0.0, -0.5, 1.0))}[rings]
    V, N = np.zeros((n * rings, 3)), np.zeros((n * rings, 3))
    for i, (y, inset, up, side) in enumerate(rows):
        p = out + dirs * (r - inset)
        k = slice(i * n, (i + 1) * n)
        V[k, axis], V[k, u], V[k, w] = y * h[axis], p[:, 0], p[:, 1]
        N[k, axis], N[k, u], N[k, w] = up, dirs[:, 0] * side, dirs[:, 1] * side
    F = []
    for i in range(rings - 1):
        for j in range(n):
            a, b, c, d = i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j
            F += [[a, d, c], [a, c, b]]
    F += [[0, j, j + 1] for j in range(1, n - 1)] + [[(rings - 1) * n, (rings - 1) * n + j + 1, (rings - 1) * n + j] for j in range(1, n - 1)]
    return V, np.array(F), N / np.linalg.norm(N, axis=1, keepdims=True)


def timber(size, axis, r, e, col, corner=3, rings=4):
    """Доска или брус, приведённые к единичному кубу: растянутся до любой длины, края останутся круглыми."""
    size = np.asarray(size, float)
    V, F, N = pill(size, axis, r, e, corner, rings)
    N = N / size  # в шейдере нормаль тянется вместе с деталью
    m = Soft(1)
    m.add(V / size, F, hx(col), N / np.linalg.norm(N, axis=1, keepdims=True), kind=12)
    return m


def plank(m, c, size, axis, r, e, col, kind=12, corner=3, var=0.04, R=None):
    """Скруглённая доска на своём месте в большой модели."""
    V, F, N = pill(size, axis, r, e, corner)
    R = np.eye(3) if R is None else R
    m.add(np.asarray(c, float) + V @ R.T, F, hx(col) * (1 + m.rng.uniform(-var, var)), N @ R.T, kind=kind)
    return m


def boards():
    """Настил в метрах: 2,0 вдоль x на 1,2, четыре доски со стыком вразбежку. Концы и края круглые, в щелях тень. Восемнадцать граней на кусок."""
    m = Soft(7)
    for i, cut in enumerate((0.35, -0.55, 0.62, -0.20)):
        z0, z1 = -0.6 + i * 0.3 + 0.007, -0.3 + i * 0.3 - 0.007
        mid, half = (z0 + z1) / 2, (z1 - z0) / 2
        for a, b in ((-1.0, cut - 0.006), (cut + 0.006, 1.0)):
            V, N = [], []
            for x, e, narrow, low in ((a, -1.0, 0.050, 0.55), (a + 0.055, -0.25, 0.0, 1.0), (b - 0.055, 0.25, 0.0, 1.0), (b, 1.0, 0.050, 0.55)):
                for s, t, y, n in ((-1, 1.0, 0.0, 0.35), (-1, 0.80, 0.024, 1.0), (1, 0.80, 0.024, 1.0), (1, 1.0, 0.0, 0.35)):
                    V.append([x, y * low, mid + s * (half * t - narrow)])
                    N.append([e * 0.8, n, s * (1.0 if y == 0 else 0.30)])
            F = [f for q in range(3) for k in range(3) for f in ([q * 4 + k, q * 4 + k + 1, q * 4 + k + 5], [q * 4 + k, q * 4 + k + 5, q * 4 + k + 4])]
            N = np.array(N) / np.linalg.norm(N, axis=1, keepdims=True)
            m.add(V, F, hx((0xD6A366, 0xCC985A, 0xDFAE72, 0xC69052)[int(m.rng.integers(4))]) * m.rng.uniform(0.96, 1.04), N, kind=12.3)
    m.fade = (1, 0.012, 0.50)
    return m


def counter():
    """Стойка таверны, 2,86 м вдоль x: пухлые доски стоймя, толстая круглая столешница, медная подножка.

    Ноль - середина верха несущей доски, 1,065 м над полом; гости с -z.
    """
    m = Kit(41)
    H, W, D = 1.065, 2.86, 0.56
    cols = (0xB9763F, 0xA9683A, 0xC48049, 0xB0703C)
    n = 9
    for i in range(n):
        w = (W - 0.10) / n
        plank(m, [(i - (n - 1) / 2) * w, -H / 2 - 0.02, -0.215], [w - 0.006, H - 0.10, 0.075], 2, 0.050, 0.030, cols[(i * 3) % 4], kind=18, corner=2)
    for s in (-1, 1):
        for i, z in enumerate((-0.10, 0.09)):
            plank(m, [s * (W / 2 - 0.075), -H / 2 - 0.02, z], [0.075, H - 0.10, 0.20], 0, 0.050, 0.030, cols[(i + s) % 4], kind=18, corner=2)
        # Точёный столб на углу держит столешницу.
        m.turned([s * (W / 2 - 0.045), -H, -0.225], [(0.066, 0.0), (0.076, 0.03), (0.074, 0.10), (0.052, 0.15), (0.060, 0.40), (0.052, 0.80), (0.074, 0.86), (0.078, 0.94), (0.070, 0.99)], 0x8E5630, 11, kind=18)
    plank(m, [0, -H + 0.065, -0.262], [W - 0.16, 0.13, 0.060], 0, 0.028, 0.03, 0x8E5630, corner=2)
    m.limb([-W / 2 + 0.05, -0.085, -0.262], [W / 2 - 0.05, -0.085, -0.262], 0.030, 0.030, 0x8E5630, 8, kind=12)
    plank(m, [0, -0.012, -0.015], [W + 0.20, 0.105, D + 0.18], 1, 0.150, 0.040, 0xCB8D4E, corner=5)
    m.limb([-W / 2 + 0.16, -H + 0.20, -0.375], [W / 2 - 0.16, -H + 0.20, -0.375], 0.021, 0.021, BRASS, 8, kind=16)
    for x in (-1.10, 0.0, 1.10):
        m.limb([x, -H + 0.20, -0.375], [x, -H + 0.24, -0.25], 0.017, 0.020, BRASS, 7, kind=16)
    m.open = 0.8
    return m


def mug(m, at, foam=True, yaw=0.0, s=1.0):
    """Деревянная кружка с обручами; пена шапкой."""
    x, y, z = at
    m.turned([x, y, z], [(0.0, 0.004 * s), (0.044 * s, 0.0), (0.054 * s, 0.014 * s), (0.052 * s, 0.070 * s), (0.049 * s, 0.128 * s), (0.044 * s, 0.136 * s), (0.040 * s, 0.128 * s), (0.036 * s, 0.050 * s), (0.0, 0.046 * s)], 0xC98A4B, 11, kind=25)
    for h in (0.026, 0.104):
        m.turned([x, y + h * s, z], [(0.050 * s, -0.011 * s), (0.0575 * s, -0.006 * s), (0.0575 * s, 0.006 * s), (0.050 * s, 0.011 * s)], IRON, 11, kind=16)
    a, b = math.cos(yaw), math.sin(yaw)
    m.tube([[x + a * r * s, y + h * s, z + b * r * s] for r, h in ((0.046, 0.032), (0.088, 0.036), (0.098, 0.066), (0.086, 0.098), (0.046, 0.102))], 0.0115 * s, 6, 0x9C6236)
    if foam:
        m.turned([x, y + 0.122 * s, z], [(0.045 * s, 0.0), (0.051 * s, 0.012 * s), (0.040 * s, 0.030 * s), (0.020 * s, 0.037 * s), (0.0, 0.038 * s)], 0xFBF5E6, 10)
        m.ball([x + 0.026 * s, y + 0.148 * s, z - 0.014 * s], 0.020 * s, 0xFFFBF0, 1)
        m.ball([x - 0.022 * s, y + 0.146 * s, z + 0.016 * s], 0.018 * s, 0xFBF5E6, 1)


def flask(m, at, col, s=1.0, fat=1.0, cork=0xC9A06A, tag=None):
    """Пухлая бутыль с пробкой."""
    x, y, z = at
    r = 0.046 * s * fat
    m.turned([x, y, z], [(0.0, 0.004), (r * 0.86, 0.0), (r, 0.018 * s), (r * 1.02, 0.095 * s), (r * 0.86, 0.140 * s), (r * 0.40, 0.176 * s), (r * 0.34, 0.215 * s), (r * 0.44, 0.222 * s), (r * 0.44, 0.238 * s), (r * 0.30, 0.243 * s)], col, 11)
    m.turned([x, y + 0.236 * s, z], [(r * 0.30, 0.0), (r * 0.32, 0.022 * s), (r * 0.20, 0.030 * s), (0.0, 0.031 * s)], cork, 8)
    if tag:
        m.turned([x, y + 0.060 * s, z], [(r * 1.00, -0.026 * s), (r * 1.06, -0.022 * s), (r * 1.06, 0.022 * s), (r * 1.00, 0.026 * s)], tag, 11)


def jug(m, at, col, band, s=1.0, yaw=0.0):
    """Глиняный кувшин с ручкой и пояском."""
    x, y, z = at
    m.turned([x, y, z], [(0.0, 0.004), (0.050 * s, 0.0), (0.078 * s, 0.040 * s), (0.084 * s, 0.085 * s), (0.062 * s, 0.140 * s), (0.042 * s, 0.172 * s), (0.052 * s, 0.205 * s), (0.046 * s, 0.212 * s), (0.034 * s, 0.180 * s), (0.0, 0.150 * s)], col, 12, kind=23)
    m.turned([x, y + 0.092 * s, z], [(0.080 * s, -0.013 * s), (0.0865 * s, -0.007 * s), (0.0855 * s, 0.007 * s), (0.078 * s, 0.013 * s)], band, 12)
    a, b = math.cos(yaw), math.sin(yaw)
    m.tube([[x + a * r * s, y + h * s, z + b * r * s] for r, h in ((0.046, 0.190), (0.092, 0.186), (0.108, 0.140), (0.080, 0.085))], 0.012 * s, 6, col)


def bowls(m, at, cols):
    """Стопка мисок: каждая сидит в предыдущей."""
    x, y, z = at
    for i, c in enumerate(cols):
        h = y + i * 0.026
        q = [(0.0, 0.004), (0.040, 0.0), (0.046, 0.012), (0.086, 0.052), (0.092, 0.060), (0.084, 0.060)]
        m.turned([x, h, z], q + ([(0.050, 0.022), (0.0, 0.016)] if i == len(cols) - 1 else []), c, 13, kind=23)


def goods(o):
    """Что стоит на стойке: бочонок с краном и кружка под ним, кружки с пеной, кувшин, бутылки, хлеб с сыром, миски и полотенце."""
    m = Kit(42)
    y = 0.0405
    # Бочонок лежит на козлах, краном к гостям.
    x, z, r = -1.00, 0.06, 0.175
    for s in (-1, 1):
        plank(m, [x, y + 0.045, z + s * 0.12], [0.34, 0.09, 0.055], 2, 0.030, 0.018, WOOD[2], corner=2)
    keg = Kit(43)
    n, seg = 12, 36
    th = np.arange(seg) * 2 * np.pi / seg
    k = np.tile([0.93, 1.0, 1.0], n)
    prof = [(0.80, 0.030), (0.88, 0.0), (0.97, 0.07), (1.07, 0.215), (0.97, 0.36), (0.88, 0.43), (0.80, 0.40)]
    V = np.concatenate([np.stack([np.cos(th) * r * q * k, np.full(seg, h), -np.sin(th) * r * q * k], 1) for q, h in prof])
    F = [f for i in range(len(prof) - 1) for j in range(seg) for f in ([i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + (j + 1) % seg], [i * seg + j, (i + 1) * seg + (j + 1) % seg, (i + 1) * seg + j])]
    tone = [hx(0xC58449) * keg.rng.uniform(0.92, 1.10) for _ in range(n)]
    keg.add(V, F, np.tile(np.array([tone[((j + 1) // 3) % n] * (1.0 if j % 3 else 0.70) for j in range(seg)]), (len(prof), 1)), kind=18)
    for h, q in ((0.075, 0.985), (0.150, 1.045), (0.280, 1.045), (0.355, 0.985)):
        keg.turned([0, h, 0], [(r * q * 0.96, -0.016), (r * q * 1.02, -0.010), (r * q * 1.02, 0.010), (r * q * 0.96, 0.016)], IRON, 18, kind=16)
    for h, d in ((0.026, 1), (0.404, -1)):
        keg.turned([0, h, 0], [(0.0, 0.0), (r * 0.84, 0.0)][::d], 0xDCAE70, 12, kind=12)
    m.put(keg, R=rot([1, 0, 0], 90), t=[x, y + 0.075 + r, z - 0.215])
    # Кран.
    f = z - 0.215 + 0.03
    m.limb([x, y + 0.165, f], [x, y + 0.160, f - 0.115], 0.018, 0.016, BRASS, 8, kind=16)
    m.limb([x, y + 0.158, f - 0.100], [x, y + 0.118, f - 0.108], 0.015, 0.013, BRASS, 8, kind=16)
    m.limb([x, y + 0.168, f - 0.065], [x, y + 0.215, f - 0.065], 0.010, 0.010, BRASS, 7, kind=16).limb([x - 0.032, y + 0.217, f - 0.065], [x + 0.032, y + 0.217, f - 0.065], 0.012, 0.012, 0x9C6236, 7)
    mug(m, [x, y, f - 0.108], foam=False, yaw=2.6, s=0.80)
    for q in ((-0.62, -0.13, 0.3), (-0.49, 0.02, 1.2), (-0.655, 0.075, 2.4)):
        mug(m, [q[0], y, q[1]], yaw=q[2])
    jug(m, [-0.24, y, 0.10], 0xC2673F, 0xF1E3C6, 1.0, 0.4)
    flask(m, [0.02, y, 0.12], 0x4E7A4C, 1.05, tag=0xF1E3C6)
    flask(m, [0.145, y, 0.06], 0x8A4A2E, 0.92, 1.16)
    flask(m, [0.255, y, 0.135], 0x3F6E86, 1.0, 0.9, tag=0xE0B13E)
    # Доска с хлебом и сыром.
    plank(m, [0.62, y + 0.014, -0.05], [0.46, 0.028, 0.29], 1, 0.075, 0.012, 0xDDAA6A, corner=4)
    m.put(o["bread"], R=rot([0, 1, 0], 18), t=[0.55, y + 0.026, -0.02], s=0.95)
    m.put(o["cheese"], R=rot([0, 1, 0], -35), t=[0.735, y + 0.026, -0.08], s=0.72)
    bowls(m, [1.00, y, 0.10], (0xC9774A, 0xE4CFA6, 0xB9653C, 0xD98C5A))
    # Полотенце свисает со стойки.
    R, out = [], []
    for s, h, zz in ((0, y + 0.014, -0.13), (1, y + 0.015, -0.24), (2, y + 0.014, -0.335), (3, y - 0.002, -0.388), (4, y - 0.05, -0.408), (5, y - 0.12, -0.402), (6, y - 0.20, -0.410)):
        for j in range(7):
            v = j / 3 - 1
            R.append([0.335 + v * (0.095 + 0.004 * s), h + (0.005 if s < 3 else 0.0) * (1 + math.cos(j * 2.1)), zz - (0.008 if s > 3 else 0.0) * math.cos(j * 2.1)])
    F = [q for i in range(6) for j in range(6) for q in ([i * 7 + j, i * 7 + j + 8, i * 7 + j + 1], [i * 7 + j, i * 7 + j + 7, i * 7 + j + 8])]
    stripe = lambda i: hx(0xC94F3A) if i in (1, 5) else hx(0xF6EFDC)
    V = np.array(R)
    C = np.array([stripe(i // 7) for i in range(49)])
    m.add(V, [f[::-1] for f in F], C, kind=22).add(V - [0, 0.004, -0.004], F, C * 0.8, kind=22)
    m.open = 0.6
    return m


def shelf(o):
    """Полка за стойкой, 2,0 м: бутылки, кружки донцем вниз, кувшин и баночка. Ноль - верх доски, стена с +z."""
    m = Kit(44)
    plank(m, [0, -0.022, 0], [2.04, 0.055, 0.29], 1, 0.060, 0.022, 0xB9763F, corner=4)
    for x in (-0.80, 0.0, 0.80):
        m.limb([x, -0.055, 0.115], [x, -0.24, 0.125], 0.024, 0.020, 0x8E5630, 8).limb([x, -0.055, -0.080], [x, -0.215, 0.115], 0.020, 0.020, 0x8E5630, 8)
    y = 0.006
    cols = (0x4E7A4C, 0x8A4A2E, 0x3F6E86, 0xB5533A, 0x5E8A56, 0x7A5A8E)
    for i, (x, s, fat) in enumerate(((-0.92, 1.05, 1.0), (-0.79, 0.9, 1.2), (-0.665, 1.1, 0.9), (-0.55, 0.95, 1.05), (0.55, 1.05, 1.1), (0.675, 0.92, 1.0))):
        flask(m, [x, y, 0.03 + 0.03 * (i % 2)], cols[i], s, fat, tag=(0xF1E3C6, None, 0xE0B13E)[i % 3])
    for x, q in ((-0.36, 0.6), (-0.215, -0.7), (-0.07, 0.4)):
        mug(m, [x, y, 0.0], foam=False, yaw=-1.6 + q)
    jug(m, [0.16, y, 0.02], 0x4F8F8A, 0xF1E3C6, 1.05, -2.7)
    bowls(m, [0.36, y, 0.0], (0xE4CFA6, 0xC9774A, 0x4F8F8A))
    jug(m, [0.87, y, 0.02], 0xC2673F, 0xE0B13E, 0.9, -0.5)
    m.open = 0.7
    return m


def stick():
    """Палка и жердь: гладкая сосиска с лёгким изгибом и круглыми концами, приведённая к единичному кубу.

    Кольца стоят строго поперёк длины: у длинной жерди наклонённое кольцо вытянулось бы в остриё за край.
    """
    m = Soft(1)
    k = 9
    th = np.arange(k) * 2 * np.pi / k
    X, R = (-0.5, -0.496, -0.482, -0.18, 0.16, 0.482, 0.496, 0.5), (0.16, 0.34, 0.45, 0.46, 0.46, 0.44, 0.33, 0.15)
    Y, Z = (0.0, 0.0, 0.0, 0.05, -0.03, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, -0.04, 0.05, 0.0, 0.0, 0.0)
    T = (-0.95, -0.55, -0.10, 0.0, 0.0, 0.10, 0.55, 0.95)
    V = np.concatenate([np.stack([np.full(k, x), y + r * np.cos(th), z + r * np.sin(th)], 1) for x, r, y, z in zip(X, R, Y, Z)])
    N = np.concatenate([np.stack([np.full(k, t), np.cos(th) * (1 - t * t) ** 0.5, np.sin(th) * (1 - t * t) ** 0.5], 1) for t in T])
    F = [f for i in range(7) for j in range(k) for f in ([i * k + j, (i + 1) * k + (j + 1) % k, (i + 1) * k + j], [i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k])]
    F += [[0, j + 1, j] for j in range(1, k - 1)] + [[7 * k, 7 * k + j, 7 * k + j + 1] for j in range(1, k - 1)]
    m.add(V, np.array(F), hx(0xC98A4B), N, kind=12)
    return m


def build(o):
    n = {"p_stick": stick()}
    for k, c in (("p_plank", WOOD[1]), ("p_plank2", WOOD[0]), ("p_plank_dark", 0x7A5638)):
        n[k] = timber([2.0, 0.055, 0.27], 1, 0.055, 0.024, c)
        n[k + "_mid"] = timber([2.0, 0.055, 0.27], 1, 0.055, 0.024, c, corner=2, rings=3)
    n["p_plank2_far"] = slab([2.0, 0.05, 0.25], WOOD[0], bev=0)
    n["p_beam"] = timber([2.0, 0.18, 0.18], 0, 0.056, 0.030, WOOD[1])
    n["p_beam_mid"] = timber([2.0, 0.18, 0.18], 0, 0.050, 0.030, WOOD[1], corner=2, rings=2)
    n["p_boards"] = boards()
    n["p_bar0"], n["p_bar1"] = counter().put(goods(o)), shelf(o)
    return n

