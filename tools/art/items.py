"""Предметы, инструменты, детали построек, мебель, машины."""

import math

import numpy as np

from rig import turn
from sdf import Shape
from lib import TIMBER, Mesh, hx, n3, rot, ss

WOOD = (0xC98F52, 0xDDAE6E, 0xAE7840)
BARK = (0x8F5C36, 0xA87142, 0x6A4329)
CUT = 0xF2C884
TIMBER.update([*WOOD, 0x7A5638])
ROPE = (0xE4CD9A, 0xC9AF78)
STONE = 0xA8ACB2
def split(V, N, F, f):
    """Разрезать треугольники по линии f = 0, чтобы граница двух заливок шла ровно, а не по сетке."""
    V, N, f = list(V), list(N), list(f)
    out, seen = [], {}

    def cut(a, b):
        k = (min(a, b), max(a, b))
        if k not in seen:
            t = f[a] / (f[a] - f[b])
            V.append(V[a] + (V[b] - V[a]) * t), N.append(N[a] + (N[b] - N[a]) * t), f.append(0.0)
            seen[k] = len(V) - 1
        return seen[k]

    for tri in F:
        s = [1 if f[q] > 1e-7 else -1 if f[q] < -1e-7 else 0 for q in tri]
        if 1 not in s or -1 not in s:
            out.append(tri)
            continue
        # Поворачиваем так, чтобы первой стояла вершина, одна на своей стороне.
        k = next((q for q in range(3) if s[q] != 0 and s[(q + 1) % 3] != s[q] and s[(q + 2) % 3] != s[q]), 0)
        a, b, c = tri[k], tri[(k + 1) % 3], tri[(k + 2) % 3]
        sb, sc = s[(k + 1) % 3], s[(k + 2) % 3]
        p = cut(a, b) if sb else b
        q = cut(a, c) if sc else c
        out.append([a, p, q])
        if sb:
            out.append([p, b, c])
        if sc:
            out.append([p, c, q] if sb else [b, c, q])
    return np.array(V), np.array(N), np.array(out)


def steel(q, m, tris, res, c, lines=()):
    """Железо двумя ровными тонами: лицо и тень по нижним и правым граням. Светлых пятен и бликов нет.

    lines - дополнительные заливки: (функция от точек, цвет там, где она больше нуля).
    """
    t = Mesh(1)
    V, F, N = q.mesh(t, tris, res)
    V, N = np.asarray(V, float), np.asarray(N, float)
    tones = [(lambda P, M, f=f: f(P), col) for f, col in lines]
    tones += [(lambda P, M: M @ [0.62, -0.66, 0.0] - 0.45, c * [0.74, 0.74, 0.82])]
    for f, _ in tones:
        V, N, F = split(V, N, F, f(V, N))
    P, M = V[F].mean(1), N[F].mean(1)
    C = np.tile(c, (len(F), 1))
    for f, col in tones:
        # Знак берём по вершинам: средняя точка у кривой границы может соврать.
        v = f(V, N)[F]
        C[v[np.arange(len(F)), np.abs(v).argmax(1)] > 0] = col
    m.add(V, F, C, flat=True, kind=16)


METAL = {"stone": 0xA6A8A8, "copper": 0xE08A52, "bronze": 0xD9A84A, "iron": 0xA6B0BD, "steel": 0xD0DCE8}
DARK = 0x4A3526


def wood(k, i):
    return hx(WOOD[(k * 7 + i) % 3])


def bark(k, i):
    return hx(BARK[(k * 5 + i * 3) % 2]) * (0.86 if k % 2 else 1)


def handle(m, a, b, r=0.017, n=8, col=wood):
    a, b = np.asarray(a, float), np.asarray(b, float)
    m.tube([a, a + (b - a) * 0.33 + [0.004, 0, 0], a + (b - a) * 0.7, b], [r * 1.1, r, r * 0.95, r], n, col, caps=CUT, flat=True)


def lash(m, c, ax, r, w=0.05, turns=5):
    """Обвязка верёвкой."""
    c, ax = np.asarray(c, float), np.asarray(ax, float)
    _ = [m.tube([c + ax * (w * (q / (turns - 1) - 0.5)) + rot(ax, a) @ (np.array([1, 0, 0]) if abs(ax[0]) < 0.9 else np.array([0, 1, 0])) * r for a in range(0, 361, 45)], 0.0045, 4, ROPE[q % 2]) for q in range(turns)]


def tool(kind, metal):
    """Рукоять вдоль y, хват у нуля, рабочая часть сверху; лезвие смотрит в -z. Железо пухлое, со светлой кромкой, закрашено ровно."""
    m = Mesh(3)
    c = hx(METAL[metal])
    lt = np.clip(c * 1.10 + 0.02, 0, 1)  # заточка чуть светлее, не белая
    dk = c * 0.82
    st = metal == "stone"
    L = {"axe": 0.34, "pick": 0.38, "shovel": 0.46, "hoe": 0.52, "hammer": 0.30, "knife": 0.04, "saw": 0.05, "spear": 0.9, "sickle": 0.10}[kind]
    long = {"axe": 0.30, "shovel": 0.34, "pick": 0.30, "hoe": 0.34, "hammer": 0.13, "spear": 0.62}.get(kind, 0.14)
    if kind not in ("knife", "saw", "sickle"):
        r = 0.0165 if kind != "spear" else 0.0145
        m.tube([[0, -long, 0], [0, -long * 0.4, 0], [0, L * 0.5, 0], [0, L - 0.005, 0], [0, L, 0]], [r * 1.10, r * 1.04, r, r * 0.95, r * 0.7], 9, 0xC98A4B, caps=0xE9BE80)
        m.tube([[0, -long - 0.004, 0], [0, -long + 0.018, 0]], r * 1.22, 9, 0xA86C36, caps=0xA86C36)

    def rope(y, n=4, r=0.0205):
        for i in range(n):
            t = turn("z", 8 if i % 2 else -7)
            a = np.linspace(0, 2 * np.pi, 13)
            m.tube((np.stack([np.cos(a) * r, a * 0, np.sin(a) * r], 1) @ t.T) + [0, y + i * 0.0115, 0], 0.0072, 5, 0xE9D6A4 if i % 2 else 0xD2BC86)

    q = Shape(0.018)
    if kind == "axe":
        y = L - 0.055
        q.box([0, y, 0.004], [0.024, 0.032, 0.036], 0.012, c).box([0, y, -0.045], [0.0155, 0.034, 0.035], 0.012, c).ell([0, y - 0.006, -0.098], [0.0135, 0.082, 0.046], c)
        steel(q, m, 700, 0.0070, c, [(lambda P: -0.114 - P[:, 2] + 1.2 * (P[:, 1] - y) ** 2, lt)])
        rope(y - 0.085)
    elif kind == "pick":
        y = L - 0.035
        q.box([0, y, 0], [0.028, 0.028, 0.040], 0.012, c)
        for s in (-1, 1):
            P = [[0, y + 0.002, s * 0.03], [0, y + 0.004, s * 0.10], [0, y - 0.022, s * 0.165], [0, y - 0.062, s * 0.215]]
            for a, b, r0, r1 in zip(P, P[1:], (0.026, 0.023, 0.017), (0.023, 0.017, 0.006)):
                q.cap(a, b, r0, r1, c)
        steel(q, m, 700, 0.0080, c, [(lambda P: np.abs(P[:, 2]) - 0.180, lt)])
        rope(y - 0.080)
    elif kind == "shovel":
        y = L
        q.box([0, y + 0.075, 0.004], [0.082, 0.085, 0.0095], 0.009, c, 0.0).ell([0, y + 0.140, 0.0], [0.080, 0.092, 0.0105], c, 0.02)
        q.cap([0, y - 0.07, 0], [0, y + 0.03, -0.004], 0.0225, 0.0165, dk, 0.012).cap([0, y + 0.02, -0.010], [0, y + 0.13, -0.004], 0.010, 0.005, dk, 0.012)
        steel(q, m, 900, 0.0070, c, [(lambda P: np.minimum(P[:, 0], P[:, 1] - y + 0.012), c * [0.86, 0.87, 0.91])])
        rope(y - 0.115)
    elif kind == "hoe":
        y = L - 0.02
        q.cap([0, y, 0.03], [0, y, -0.035], 0.025, 0.021, dk).box([0, y - 0.030, -0.085], [0.080, 0.012, 0.055], 0.010, c, 0.02, turn("x", -32))
        steel(q, m, 560, 0.0080, c, [(lambda P: -0.114 - P[:, 2], lt)])
        rope(y - 0.078)
    elif kind == "hammer":
        y = L - 0.03
        q.box([0, y, 0], [0.033, 0.033, 0.046], 0.012, c).box([0, y, -0.052], [0.040, 0.040, 0.020], 0.013, lt, 0.010).box([0, y, 0.054], [0.036, 0.036, 0.014], 0.012, dk, 0.010)
        steel(q, m, 480, 0.0080, c)
        rope(y - 0.080)
    elif kind == "knife":
        m.tube([[0, -0.105, 0], [0, -0.09, 0], [0, 0.0, 0], [0, 0.018, 0]], [0.014, 0.0185, 0.0165, 0.017], 9, 0xC98A4B, caps=0xA86C36)
        q.box([0, 0.024, 0], [0.013, 0.010, 0.027], 0.007, dk).ell([0, 0.115, 0.004], [0.0075, 0.100, 0.024], c, 0.006)
        steel(q, m, 420, 0.0055, c, [(lambda P: np.minimum(-0.008 - P[:, 2], P[:, 1] - 0.038), lt)])
    elif kind == "saw":
        q.box([0, -0.03, 0], [0.016, 0.066, 0.028], 0.012, 0xC98A4B)
        q.mesh(m, 120, 0.008)
        P, F = [], []
        n = 18
        for i in range(n + 1):
            t = i / n
            P += [[-0.004, 0.03 + 0.46 * t, 0.048 - 0.02 * t], [-0.004, 0.03 + 0.46 * t, -0.054 + 0.055 * t - (0.015 if i % 2 else 0)]]
        P = np.array(P)
        for i in range(n):
            a = i * 2
            F += [[a, a + 1, a + 3], [a, a + 3, a + 2]]
        F = np.array(F)
        m.add(P, F, c, flat=True, kind=16)
        m.add(P + [0.008, 0, 0], F[:, ::-1], lt, flat=True, kind=16)
    elif kind == "spear":
        q.ell([0, L + 0.075, 0], [0.030, 0.105, 0.0125], c).cap([0, L - 0.03, 0], [0, L + 0.02, 0], 0.017, 0.015, dk)
        steel(q, m, 460, 0.0065, c, [(lambda P: np.minimum(P[:, 0], P[:, 1] - L), c * [0.84, 0.85, 0.90])])
        rope(L - 0.065)
    elif kind == "sickle":
        m.tube([[0, -0.12, 0], [0, 0.03, 0]], 0.018, 9, 0xC98A4B, caps=0xA86C36)
        P = [[0, 0.03 + 0.17 * math.sin(a), 0.11 * (math.cos(a) - 1) * 1.1 + 0.02] for a in np.linspace(0, 2.7, 9)]
        m.tube(P, [0.014, 0.017, 0.018, 0.018, 0.017, 0.016, 0.013, 0.009, 0.002], 6, [c, c, lt, lt, lt, lt, lt, lt, lt], sq=0.45, kind=16)
    return m


def disc(m, y, r, col, n=12, h=0.012, c=(0, 0)):
    m.tube([[c[0], y, c[1]], [c[0], y + h, c[1]]], r, n, col, caps=col, flat=True)


def vessel(prof, col, n=14, rim=None, inner=0x4A3226, fill=None, fill_y=0.8):
    """Посуда вращением: prof - (y, r)."""
    m = Mesh(2)
    P = [[0, y, 0] for y, _ in prof]
    R = [r for _, r in prof]
    m.tube(P, R, n, col, caps=(col if not callable(col) else 0x5A4A3A, None))
    y1, r1 = prof[-1]
    q = [(y1, r1), (y1 + 0.004, r1 * 0.95), (y1 - 0.01, r1 * 0.90)] + [(y * 1.0 + 0.012, r * 0.88) for y, r in reversed(prof[:-1])]
    m.tube([[0, y, 0] for y, _ in q], [r for _, r in q], n, [rim or col if not callable(col) else 0x8A7A68] * 2 + [inner] * (len(q) - 2), inside=True)
    m.tube([[0, prof[0][0] + 0.013, 0], [0, prof[0][0] + 0.014, 0]], [prof[0][1] * 0.88, 0.001], n, inner)
    if fill is not None:
        y = prof[0][0] + (y1 - prof[0][0]) * fill_y
        r = np.interp(y, [p[0] for p in prof], R) * 0.9
        m.tube([[0, y - 0.002, 0], [0, y, 0]], [r, 0.001], n, fill)
    return m


def coop(m, prof, n=12, thick=0.03, hoops=(), at=(0, 0, 0), fill=None, fill_y=0.8, big=False):
    """Бочка или ведро из клёпок: у каждой свой тон, между ними щель, стянуто обручами из лозы. prof - (y, r)."""
    at = np.asarray(at, float)
    for q in range(n):
        a0, a1 = (q + 0.035) * 2 * math.pi / n, (q + 0.965) * 2 * math.pi / n
        col = np.array(hx((0xD09A5E, 0xBE8450, 0xDDAE6E, 0xC68F54)[(q * 7) % 4]))
        V, C = [], []
        for y, r in prof:
            for rr in (r, r - thick):
                V += [at + [math.cos(a) * rr, y, math.sin(a) * rr] for a in (a0, a1)]
                C += [col * (1.0 if rr == r else 0.72)] * 2
        F = []
        for i in range(len(prof) - 1):
            b = i * 4
            F += [[b, b + 4, b + 5], [b, b + 5, b + 1], [b + 2, b + 7, b + 6], [b + 2, b + 3, b + 7]]
        t = (len(prof) - 1) * 4
        F += [[t, t + 2, t + 3], [t, t + 3, t + 1]]
        m.add(V, F, np.array(C), flat=True, kind=18 if big else 25)
    y0, r0 = prof[0]
    m.tube([at + [0, y0, 0], at + [0, y0 + thick * 0.8, 0]], r0 - thick * 0.3, n, 0xA06C3E, caps=(0x8A5A34, 0xA06C3E), kind=25, flat=True)
    # Чтобы сквозь щели не было видно насквозь: тонкая тёмная стенка за клёпками.
    m.tube([at + [0, y, 0] for y, _ in prof[:-1]] + [at + [0, prof[-1][0] - thick * 0.6, 0]], [r - thick * 0.5 for _, r in prof], n, 0x6E4628)
    m.tube([at + [0, y, 0] for y, _ in prof[:-1]] + [at + [0, prof[-1][0] - thick * 0.6, 0]], [r - thick * 0.6 for _, r in prof], n, 0x5C3A22, inside=True)
    for y in hoops:
        r = float(np.interp(y, [p[0] for p in prof], [p[1] for p in prof]))
        w = 0.35 * thick + 0.004
        for k, c in ((-1, 0x9A6A3A), (1, 0x855528)):
            m.tube([at + [0, y + k * w - w * 0.92, 0], at + [0, y + k * w, 0], at + [0, y + k * w + w * 0.92, 0]], [r + 0.001, r + thick * 0.34, r + 0.001], n + 4, c, flat=True)
        m.box(at + [0, y, r + thick * 0.32], [w * 3.4, w * 4.6, thick * 0.5], 0xD6BC84, bev=0.3)
    if fill is not None:
        y = prof[0][0] + (prof[-1][0] - prof[0][0]) * fill_y
        r = float(np.interp(y, [p[0] for p in prof], [p[1] for p in prof])) - thick * 0.5
        pond(m, at + [0, y, 0], r, n, fill, 26 if fill == WATER else 0)
    return m


WATER = 0x4FB4CC


def pond(m, c, r, n=14, col=WATER, kind=26):
    """Гладь в ведре или колодце: у стенок темнее, круги и блики рисует шейдер. Радиус лежит в качании."""
    c = np.asarray(c, float)
    V, C = [c], [hx(col) * 1.08 if kind == 0 else hx(col)]
    for q in range(n):
        a = q * 2 * math.pi / n
        V.append(c + [math.cos(a) * r, 0, math.sin(a) * r])
        C.append(hx(col) * 0.80)
    F = [[0, 1 + (q + 1) % n, 1 + q] for q in range(n)]
    return m.add(V, F, np.array(C), flat=True, kind=kind)


def lump(col, s=(0.09, 0.075, 0.085), seed=1, spots=None, k=1, cuts=9):
    m = Mesh(seed).rock([0, s[1], 0], s, col, k=k, cuts=cuts, seed=seed)
    if spots is not None:
        for q in range(7):
            a, h = q * 2.4, -0.4 + q * 0.2
            r = math.sqrt(max(0.05, 1 - h * h)) * 0.86
            m.rock([math.cos(a) * r * s[0], s[1] * (1 + h * 0.86), math.sin(a) * r * s[2]], np.array(s) * 0.32, spots, k=0, cuts=4, seed=q)
    return m


def pile(col, r=0.20, h=0.15, bits=16, seed=1, bit=None):
    m = Mesh(seed)
    m.tube([[0, 0, 0], [0, h * 0.35, 0], [0, h * 0.8, 0], [0, h, 0]], [r, r * 0.8, r * 0.35, 0.01], 10, col, ridge=0.04)
    g = m.rng
    for _ in range(bits):
        a, d = g.uniform(0, 6.28), g.uniform(0.2, 1.05)
        m.rock([math.cos(a) * r * d, max(0.01, h * (1 - d)) + 0.005, math.sin(a) * r * d], g.uniform(0.012, 0.032), bit or col, k=0, cuts=3)
    return m


def ingot(col):
    m = Mesh(1)
    m.hull([[sx * (0.085 if y == 0 else 0.070), y, sz * (0.042 if y == 0 else 0.028)] for sx in (-1, 1) for sz in (-1, 1) for y in (0, 0.045)], col, var=0.03, edge=1.1)
    m.box([0, 0.046, 0], [0.09, 0.006, 0.03], np.clip(hx(col) * 1.15, 0, 1))
    return m


def meat(col, fat=0xF0DCC4, bone=False):
    m = Mesh(4)
    m.ball([0, 0.035, 0], [0.12, 0.034, 0.085], col, k=2, bump=0.16, f=1.6)
    m.ball([0.035, 0.040, -0.01], [0.085, 0.034, 0.055], np.clip(hx(col) * 1.14, 0, 1), k=2, bump=0.12)
    m.tube([[math.cos(a) * 0.117, 0.036, math.sin(a) * 0.084] for a in np.linspace(-1.2, 1.8, 9)], 0.012, 5, fat)
    if bone:
        m.tube([[-0.10, 0.04, 0], [-0.21, 0.055, 0.01]], 0.013, 6, 0xF2EBDD)
        m.ball([-0.22, 0.056, 0.02], 0.02, 0xF2EBDD, k=1)
        m.ball([-0.22, 0.058, 0.0], 0.02, 0xF2EBDD, k=1)
    return m


def fish_mesh(back, belly, fin, s=1.0, tall=1.0, long=1.0):
    """Рыба головой в -z."""
    m = Mesh(5)
    prof = [(-0.16, 0.006), (-0.13, 0.028), (-0.07, 0.046), (0.0, 0.050), (0.07, 0.036), (0.13, 0.016), (0.16, 0.010)]
    b, c = hx(back), hx(belly)
    m.tube([[0, 0, z * long] for z, _ in prof], [r for _, r in prof], 10, lambda k, i: b + (c - b) * ss(0.2, 0.9, 0.5 - 0.5 * math.sin(k * 0.628 + 1.57 * (1 if True else 0))), sq=1.0)
    P, N, C, U, F = m.arrays()
    P[:, 0] *= 0.55
    P[:, 1] *= 1.15 * tall
    C[:] = b + (c - b) * ss(0.012, -0.022, P[:, 1])[:, None]
    m = Mesh(5).add(P, F, C)
    f = hx(fin)
    for q in ([[0, 0.0, 0.15 * long], [0, 0.065 * tall, 0.23 * long], [0, 0.0, 0.195 * long], [0, -0.065 * tall, 0.23 * long]],):
        m.add(q, [[0, 1, 2], [0, 2, 3], [2, 1, 0], [3, 2, 0]], f, np.tile([1.0, 0.2, 0], (4, 1)), kind=0, sway=1)
    m.add([[0, 0.05 * tall, -0.03 * long], [0, 0.095 * tall, 0.03 * long], [0, 0.04 * tall, 0.07 * long]], [[0, 1, 2], [2, 1, 0]], f, np.tile([1.0, 0.2, 0], (3, 1)))
    for s_ in (-1, 1):
        m.add([[s_ * 0.022, -0.008, -0.055 * long], [s_ * 0.06, -0.035, -0.01], [s_ * 0.022, -0.02, -0.02]], [[0, 1, 2], [2, 1, 0]], f, np.tile([0, 1.0, 0], (3, 1)))
        m.ball([s_ * 0.017, 0.012, -0.118 * long], 0.0085, 0xF4EFE2, k=1)
        m.ball([s_ * 0.022, 0.012, -0.120 * long], 0.005, 0x15120F, k=0)
    out = Mesh(5)
    out.put(m, s=s)
    return out


def book(col, open_=False):
    m = Mesh(1)
    m.box([0, 0.022, 0], [0.15, 0.036, 0.20], 0xEFE3C4, bev=0.05)
    for y in (0.002, 0.042):
        m.box([0.003, y, 0], [0.165, 0.007, 0.215], col, bev=0.2)
    m.box([-0.078, 0.022, 0], [0.010, 0.046, 0.215], np.array(hx(col)) * 0.85, bev=0.2)
    m.box([0.02, 0.046, 0], [0.07, 0.002, 0.09], 0xD9B45A)
    return m


def gear(col, r=0.07, t=0.022, teeth=10):
    m = Mesh(1)
    V = []
    n = teeth * 4
    for i in range(n):
        a = 2 * math.pi * i / n
        R = r * (1.0 if i % 4 < 2 else 0.80)
        V.append([math.cos(a) * R, math.sin(a) * R])
    P = [[x, 0, y] for x, y in V] + [[x, t, y] for x, y in V] + [[0, 0, 0], [0, t, 0]]
    F = []
    for i in range(n):
        j = (i + 1) % n
        F += [[i, i + n, j + n], [i, j + n, j], [i + n, 2 * n + 1, j + n], [i, j, 2 * n]]
    m.add(P, F, hx(col), flat=True)
    m.tube([[0, -0.004, 0], [0, t + 0.004, 0]], r * 0.28, 8, np.clip(hx(col) * 1.15, 0, 1), caps=DARK, flat=True)
    return m


def lantern(lit=True):
    m = Mesh(1)
    for y in (0.0, 0.16):
        m.tube([[0, y, 0], [0, y + 0.02, 0]], [0.062, 0.055], 8, 0x6A5A3C, caps=0x6A5A3C, flat=True)
    for q in range(4):
        a = q * 1.571 + 0.78
        m.tube([[math.cos(a) * 0.05, 0.02, math.sin(a) * 0.05], [math.cos(a) * 0.05, 0.16, math.sin(a) * 0.05]], 0.005, 4, 0x6A5A3C)
    m.tube([[0, 0.02, 0], [0, 0.05, 0], [0, 0.12, 0], [0, 0.155, 0]], [0.034, 0.040, 0.036, 0.024], 8, 0xFFE0A0 if lit else 0xC9D8D8, kind=5 if lit else 0)
    m.tube([[0, 0.18, 0], [0, 0.21, 0]], [0.045, 0.012], 8, 0x574A32, caps=0x574A32, flat=True)
    m.tube([[0.04 * math.cos(a), 0.215 + 0.045 * math.sin(a), 0] for a in np.linspace(0, math.pi, 7)], 0.004, 4, 0x6A5A3C)
    return m


def torch():
    m = Mesh(1)
    handle(m, [0, -0.18, 0], [0, 0.24, 0], 0.017)
    m.tube([[0, 0.20, 0], [0, 0.23, 0], [0, 0.31, 0], [0, 0.34, 0]], [0.022, 0.034, 0.036, 0.018], 8, 0x4A3626, caps=0x2A1E16, flat=True)
    return m


def flame(seed=1, s=1.0):
    """Пламя: несколько языков сливаются в одну каплю; цвет слоями даёт шейдер."""
    g = np.random.default_rng(seed)
    q = Shape(0.07)
    for i in range(5):
        a = i * 1.257 + g.uniform(-0.2, 0.2)
        d, h = (0.0, 0.56) if i == 0 else (0.085, g.uniform(0.24, 0.40))
        x, z, w = math.cos(a) * d, math.sin(a) * d, 0.115 if i == 0 else 0.075
        b = g.uniform(-0.03, 0.03)
        q.cap([x, w, z], [x + b, w + (h - w) * 0.45, z], w, w * 0.62, 0xFFFFFF).cap([x + b, w + (h - w) * 0.45, z], [x * 0.7 - b, h, z * 0.7], w * 0.62, 0.006, 0xFFFFFF)
    m = Mesh(seed)
    V, _, _ = q.mesh(m, 420, 0.018, kind=5)
    m.U[-1][:, 1] = np.clip(V[:, 1] / 0.5, 0, 1.2)
    out = Mesh(1)
    out.put(m, s=s)
    return out


def arrow(col=0x8D8981):
    m = Mesh(1)
    m.tube([[0, 0, 0.36], [0, 0, -0.36]], 0.006, 5, WOOD[1])
    m.hull([[0, 0, -0.44], [0.016, 0, -0.37], [-0.016, 0, -0.37], [0, 0.007, -0.36], [0, -0.007, -0.36]], col)
    for q in range(3):
        d = rot([0, 0, 1], q * 120) @ np.array([0, 1.0, 0])
        a = [d * 0.005 + [0, 0, 0.25], d * 0.030 + [0, 0, 0.31], d * 0.030 + [0, 0, 0.36], d * 0.005 + [0, 0, 0.345]]
        m.add(a, [[0, 1, 2], [0, 2, 3], [2, 1, 0], [3, 2, 0]], hx((0xF0E6D2, 0xC8523A)[q % 2]), np.tile(d, (4, 1)))
    return m


def bow():
    m = Mesh(1)
    P = [[0, y, 0.10 * math.cos(y / 0.62 * 1.25) - 0.10 - (0.03 if abs(y) > 0.55 else 0)] for y in np.linspace(-0.62, 0.62, 13)]
    m.tube([[p[0], p[1], -p[2] - 0.0] for p in P], [0.007 + 0.010 * (1 - abs(i - 6) / 6) for i in range(13)], 6, wood, flat=True)
    lash(m, [0, 0, 0], [0, 1, 0], 0.017, 0.10, 8)
    m.tube([[0, -0.61, 0.095], [0, 0.61, 0.095]], 0.0025, 3, 0xEDE3CC)
    return m


def musket():
    m = Mesh(1)
    m.tube([[0, 0.02, 0.10], [0, 0.02, -0.80]], [0.017, 0.013], 8, 0x6E7176, caps=(0x6E7176, 0x1A1A1A), flat=True)
    m.box([0, 0.0, -0.22], [0.036, 0.034, 0.78], 0x7A4F2E, bev=0.25)
    m.hull([[s * 0.018, y, z] for s in (-1, 1) for y, z in ((0.012, 0.10), (-0.03, 0.10), (-0.055, 0.46), (-0.165, 0.47), (-0.07, 0.2))], 0x8A5A34, var=0.02)
    m.box([0.022, 0.018, 0.06], [0.012, 0.035, 0.09], 0xB9A05A)
    m.tube([[0.024, 0.03, 0.08], [0.026, 0.065, 0.10], [0.026, 0.07, 0.07]], 0.006, 5, 0x55585C)
    m.tube([[0, -0.02 - 0.03 * math.sin(a), 0.10 + 0.045 * math.cos(a)] for a in np.linspace(0, math.pi, 7)], 0.004, 4, 0xB9A05A)
    for z in (-0.35, -0.6):
        m.tube([[0, 0.008, z], [0, 0.008, z - 0.02]], 0.026, 8, 0xB9A05A, flat=True)
    return m


def rod():
    m = Mesh(1)
    m.tube([[0, -0.25, 0], [0, 0.35, 0], [0, 0.95, -0.03], [0, 1.45, -0.12]], [0.014, 0.012, 0.008, 0.003], 6, wood, flat=True)
    lash(m, [0, 0.0, 0], [0, 1, 0], 0.016, 0.14, 8)
    m.tube([[0.02, 0.17, 0.02], [0.05, 0.17, 0.02]], 0.028, 8, WOOD[2], caps=WOOD[0], flat=True)
    return m


def cloth_item(kind, c, d):
    m = Mesh(3)
    if kind == "hat":
        m.tube([[0, 0, 0], [0, 0.02, 0], [0, 0.03, 0], [0, 0.10, 0], [0, 0.13, 0]], [0.17, 0.165, 0.09, 0.08, 0.02], 14, [c, c, d, c, c], caps=(d, None))
    elif kind == "furhat":
        m.tube([[0, 0, 0], [0, 0.06, 0], [0, 0.065, 0], [0, 0.13, 0], [0, 0.15, 0]], [0.10, 0.115, 0.09, 0.075, 0.01], 14, [c, c, d, d, d], ridge=0.05)
    elif kind == "coat":
        m.hull([[s * x, y, z] for s in (-1, 1) for z in (-0.05, 0.05) for x, y in ((0.13, 0), (0.12, 0.18), (0.14, 0.32), (0.05, 0.36))], c, var=0.02)
        for s in (-1, 1):
            m.tube([[s * 0.13, 0.31, 0], [s * 0.21, 0.18, 0.02], [s * 0.22, 0.06, 0.03]], [0.045, 0.040, 0.036], 8, c, caps=d)
        m.box([0, 0.17, -0.055], [0.014, 0.34, 0.006], d)
        m.tube([[0.07 * math.cos(a), 0.355, 0.05 * math.sin(a)] for a in np.linspace(0, 6.28, 11)], 0.022, 6, d)
    elif kind == "boots":
        for s in (-1, 1):
            m.tube([[s * 0.06, 0.0, 0.02], [s * 0.06, 0.05, 0.02], [s * 0.06, 0.16, 0.03]], [0.040, 0.040, 0.046], 9, c, caps=(d, d))
            m.ball([s * 0.06, 0.028, -0.04], [0.038, 0.032, 0.065], c, k=2)
            m.box([s * 0.06, 0.006, -0.02], [0.082, 0.014, 0.17], d)
    return m


def sandbag():
    m = Mesh(4)
    m.tube([[-0.34, 0.14, 0], [-0.24, 0.15, 0], [0, 0.16, 0], [0.24, 0.15, 0], [0.32, 0.14, 0], [0.40, 0.14, 0]], [0.05, 0.13, 0.17, 0.14, 0.05, 0.08], 12, lambda k, i: hx(0xC9AE78) * (0.94 + 0.08 * (i % 2)), caps=0xB59A62, sq=0.8)
    m.tube([[0.30, 0.14, 0], [0.33, 0.14, 0]], 0.065, 10, 0x7A5C3A)
    return m


def items():
    o = {}
    for k in ("axe", "pick", "shovel", "hoe", "hammer", "knife", "saw", "spear", "sickle"):
        for mt in METAL:
            if k == "saw" and mt == "stone":
                continue
            o[f"{k}_{mt}"] = tool(k, mt)
    m = Mesh(1)
    m.tube([[-0.42, 0.02, 0], [-0.15, 0.03, 0.02], [0.15, 0.022, -0.01], [0.42, 0.03, 0.03]], [0.020, 0.019, 0.016, 0.011], 6, bark, caps=CUT, flat=True)
    m.tube([[0.10, 0.025, 0], [0.24, 0.07, 0.10]], [0.010, 0.006], 5, bark, caps=CUT, flat=True)
    o["stick"] = m
    m = Mesh(2)
    for q in range(5):
        x = -0.09 + q * 0.045
        m.tube([[x, 0.03 + 0.03 * (q % 2), -0.30], [x * 0.8, 0.045 + 0.03 * (q % 2), 0.0], [x * 1.1, 0.03, 0.30]], [0.020, 0.019, 0.013], 6, bark, caps=CUT, flat=True)
    lash(m, [0, 0.04, 0], [0, 0, 1], 0.115, 0.05, 3)
    o["firewood"] = m
    o["stone"] = grained(lump(STONE, (0.13, 0.10, 0.115), 5, k=2, cuts=12), 13)
    o["pebble"] = Mesh(6).rock([0, 0.03, 0], [0.055, 0.035, 0.045], 0x9A9288, k=1).rock([0.08, 0.02, 0.05], [0.035, 0.025, 0.03], 0x857D74, k=1)
    o["flint"] = lump(0x4E5257, (0.075, 0.05, 0.055), 8, k=1, cuts=12).rock([0.09, 0.03, 0.04], [0.045, 0.028, 0.03], 0x676C72, k=1, cuts=9)
    o["pyrite"] = Mesh(3)
    for q in range(6):
        a = q * 1.05
        o["pyrite"].box([math.cos(a) * 0.035, 0.035 + 0.012 * q, math.sin(a) * 0.035], 0.045 - 0.003 * q, 0xCDB45C, R=rot([1, q, 0.5], q * 31), bev=0.04)
    for k, c in (("copper", 0x4F9A7E), ("tin", 0xC9C8D6), ("iron", 0xB0603A), ("gold", 0xF0C048), ("coal", 0x2A2826), ("sulfur", 0xE0D64E), ("saltpeter", 0xF0ECE0)):
        o[f"ore_{k}"] = lump(STONE if k != "coal" else 0x3A3734, (0.10, 0.08, 0.09), 11, c)
    o["crystal"] = Mesh(3)
    for q in range(6):
        d = np.array([math.cos(q * 1.1) * 0.6, 1.2, math.sin(q * 1.1) * 0.6]) * (0.09 + 0.012 * q)
        o["crystal"].tube([[0, 0, 0], d * 0.8, d], [0.018, 0.022, 0.002], 6, [0x7A5BC0, 0xA98AE0, 0xE0D0FF], flat=True, kind=5)
    o["charcoal"] = lump(0x2B2927, (0.075, 0.05, 0.06), 13, k=1).rock([0.08, 0.03, 0.05], 0.035, 0x33302E, k=1).rock([-0.06, 0.03, 0.07], 0.032, 0x242220, k=1)
    for k, c, b in (("dirt", 0x7E5A39, 0x9A7148), ("sand", 0xDCC18A, 0xE8D3A2), ("gravel", 0x8E867B, 0xA49C92), ("snow", 0xEEF3F8, 0xFFFFFF), ("ash", 0x8E8A86, 0xA8A4A0), ("lime", 0xE6E0D2, 0xF4F0E6), ("flour", 0xF1E8D6, 0xFAF5EA), ("gunpowder", 0x35332F, 0x4A4742), ("salt", 0xF3F1EC, 0xFFFFFF), ("mortar", 0xA9A296, 0xBDB6AA), ("grain", 0xDDB65C, 0xEBCB7C), ("mud", 0x5E4A32, 0x6E583C)):
        o[k] = pile(c, bit=b)
    for k, c in (("clay", 0xB0714A), ("dough", 0xEBDDBE), ("cheese", 0xEFC85A), ("wax", 0xE8CE86), ("resin", 0xD08A2C), ("ice", 0xB9DCEB), ("fat", 0xF1E7CF)):
        o[k] = Mesh(4).ball([0, 0.06, 0], [0.10, 0.062, 0.085], c, k=2, bump=0.18, f=1.4)
    for k, c in (("copper", METAL["copper"]), ("tin", 0xBFC3CB), ("bronze", METAL["bronze"]), ("iron", METAL["iron"]), ("steel", METAL["steel"]), ("gold", 0xEBC04A)):
        o[f"ingot_{k}"] = ingot(c)
    for k, c in (("brick", 0xB5583A), ("brick_raw", 0x9A6B4C), ("adobe", 0xC79A64), ("tile", 0xB4553A)):
        o[k] = Mesh(1).box([0, 0.05, 0], [0.22, 0.10, 0.11], c, bev=0.06) if k != "tile" else Mesh(1)
    o["tile"].tube([[-0.11, 0.0, 0], [0.11, 0.0, 0]], 0.09, 10, 0xB4553A)
    o["glass"] = Mesh(1).box([0, 0.10, 0], [0.18, 0.20, 0.012], 0xBFE0E4, bev=0.2)
    o["fiber"] = Mesh(2)
    for q in range(12):
        o["fiber"].tube([[-0.13, 0.02 + 0.004 * q, 0.02 * math.sin(q)], [0, 0.03 + 0.003 * q, 0.025 * math.cos(q * 2)], [0.13, 0.015 + 0.004 * q, 0.03 * math.sin(q * 3)]], 0.005, 4, (0xA9B46A, 0xC6C98A)[q % 2])
    lash(o["fiber"], [0, 0.035, 0], [1, 0, 0], 0.036, 0.03, 3)

    def coil(c, r=0.08, w=0.012, t=4):
        m = Mesh(1)
        m.tube([[r * math.cos(a) * (1 + 0.04 * math.sin(a * 0.7)), 0.015 + a * w * 0.19 * 1.6, r * math.sin(a)] for a in np.linspace(0, 6.283 * t, 12 * t + 1)], w, 5, c)
        return m

    o["rope"], o["thread"], o["wire"] = coil(ROPE[0]), coil(0xF0E8D8, 0.045, 0.006, 6), coil(0xC77B4A, 0.05, 0.006, 5)
    o["leather"] = Mesh(1).tube([[-0.14, 0.05, 0], [0.14, 0.05, 0]], 0.05, 10, 0x9A6236, caps=0x7E4E2A)
    lash(o["leather"], [0, 0.05, 0], [1, 0, 0], 0.054, 0.12, 2)
    o["cloth"] = Mesh(1).tube([[-0.14, 0.05, 0], [0.14, 0.05, 0]], 0.05, 10, 0xE9DFC8, caps=0xCDC2A8)
    m = Mesh(9)
    V = [[math.cos(a) * r, 0.012, math.sin(a) * r * 0.75] for a, r in zip(np.linspace(0, 6.28, 17)[:-1], (0.30, 0.22, 0.18, 0.30, 0.24, 0.18, 0.18, 0.30, 0.32, 0.22, 0.18, 0.30, 0.24, 0.18, 0.18, 0.30))]
    m.add(V + [[0, 0.03, 0]], [[(i + 1) % 16, i, 16] for i in range(16)], hx(0x8A6440), kind=0)
    m.add([[x, 0.004, z] for x, _, z in V] + [[0, 0.004, 0]], [[i, (i + 1) % 16, 16] for i in range(16)], hx(0xE6CDB0))
    o["hide"] = m
    o["wool"] = Mesh(3).ball([0, 0.07, 0], [0.11, 0.075, 0.09], 0xF1EBDD, k=2, bump=0.45, f=4)
    o["feather"] = Mesh(1)
    o["feather"].blade([-0.10, 0.01, 0], [0.12, 0.03, 0.02], 0.045, 0xE9E3D6, 0x8A7E6C, kind=0, seg=4)
    o["feather"].blade([-0.10, 0.008, 0], [0.12, 0.028, 0.02], 0.045, 0xD9D3C6, 0x7A6E5C, kind=0, seg=4, up=[0, -1, 0])
    o["bone"] = Mesh(1).tube([[-0.10, 0.025, 0], [0, 0.02, 0], [0.10, 0.025, 0]], [0.013, 0.010, 0.013], 7, 0xEFE7D6)
    for s in (-1, 1):
        for z in (-0.014, 0.014):
            o["bone"].ball([s * 0.11, 0.026, z], 0.020, 0xEFE7D6, k=1)
    o["nails"] = Mesh(1)
    for q in range(6):
        a = q * 1.1
        p = np.array([math.cos(a) * 0.03, 0.008, math.sin(a) * 0.03])
        d = np.array([math.cos(a * 2), 0, math.sin(a * 2)]) * 0.05
        o["nails"].tube([p - d, p + d], [0.005, 0.002], 4, METAL["iron"])
        o["nails"].tube([p - d * 1.04, p - d], 0.011, 6, METAL["iron"], caps=METAL["iron"])
    o["wedge"] = Mesh(1).hull([[x, y, z] for z in (-0.03, 0.03) for x, y in ((-0.09, 0), (0.09, 0), (-0.09, 0.05), (0.09, 0.006))], WOOD[1])
    o["gear"] = gear(METAL["iron"])
    o["pipe"] = Mesh(1).tube([[-0.15, 0.04, 0], [0.15, 0.04, 0]], 0.035, 10, METAL["copper"], caps=0x2A1E16)
    m = Mesh(1).tube([[0, 0, 0], [0, 0.16, 0]], 0.065, 12, METAL["iron"], caps=0x2A2A2C)
    for q in range(4):
        m.tube([[0, 0.03 + q * 0.032, 0], [0, 0.042 + q * 0.032, 0]], 0.082, 12, 0x7C8186, caps=0x7C8186, flat=True)
    o["cylinder"] = m
    m = Mesh(1).tube([[0, 0.10, 0], [0, 0.17, 0]], 0.055, 12, METAL["steel"], caps=METAL["steel"])
    m.tube([[0, 0.10, 0], [0, 0.0, 0]], 0.013, 6, METAL["iron"])
    m.tube([[-0.02, 0.0, 0], [0.02, 0.0, 0]], 0.028, 8, METAL["iron"], caps=METAL["iron"])
    o["piston"] = m
    m = Mesh(1)
    P = [[-0.18, 0.05, 0], [-0.08, 0.05, 0], [-0.08, 0.11, 0], [-0.02, 0.11, 0], [-0.02, 0.05, 0], [0.04, 0.05, 0], [0.04, -0.01, 0], [0.10, -0.01, 0], [0.10, 0.05, 0], [0.18, 0.05, 0]]
    for a, b in zip(P[:-1], P[1:]):
        m.tube([a, b], 0.016, 7, METAL["steel"], caps=METAL["steel"])
    o["crank"] = m
    m = Mesh(1).tube([[-0.20, 0.13, 0], [-0.17, 0.13, 0], [0.17, 0.13, 0], [0.20, 0.13, 0]], [0.08, 0.12, 0.12, 0.08], 14, METAL["copper"], caps=METAL["copper"])
    for x in (-0.12, 0, 0.12):
        m.tube([[x - 0.01, 0.13, 0], [x + 0.01, 0.13, 0]], 0.127, 14, 0x9A5C36, flat=True)
    m.tube([[0.08, 0.24, 0], [0.08, 0.33, 0]], 0.025, 8, 0x9A5C36, caps=0x9A5C36)
    o["boiler"] = m
    o["bullet"] = Mesh(1)
    for q in range(5):
        o["bullet"].ball([math.cos(q * 1.26) * 0.025, 0.014 + (0.02 if q == 4 else 0), math.sin(q * 1.26) * 0.025], 0.015, 0x7A7F86, k=1)
    # еда
    o["meat"], o["meat_cooked"], o["meat_burnt"] = meat(0xB8453C, bone=True), meat(0x8A4E2C, 0xD9A860, True), meat(0x2E2622, 0x3E342E, True)
    o["poultry"] = Mesh(2).ball([0, 0.06, 0], [0.075, 0.058, 0.10], 0xE9C3A4, k=2, bump=0.08)
    for s in (-1, 1):
        o["poultry"].ball([s * 0.055, 0.055, 0.06], [0.03, 0.03, 0.05], 0xE3B898, k=2).tube([[s * 0.06, 0.055, 0.10], [s * 0.065, 0.06, 0.16]], 0.009, 5, 0xF0E8DA)
    for k, (a, b, c) in {"fish_perch": (0x5E7A46, 0xE6DDB8, 0xD0623A), "fish_salmon": (0x6E7E8C, 0xF0D2C4, 0x5A6A78), "fish_cod": (0x7E7258, 0xEFE6D0, 0x6A5E48), "fish_tropic": (0x2E7FC0, 0xF4D84E, 0xF0A030)}.items():
        o[k] = Mesh(1).put(fish_mesh(a, b, c, tall=1.35 if k == "fish_tropic" else 1), R=rot([0, 0, 1], 90) @ np.eye(3), t=[0, 0.03, 0])
    o["egg"] = Mesh(1).ball([0, 0.035, 0], [0.028, 0.035, 0.028], 0xF3E6D0, k=2).ball([0.055, 0.03, 0.02], [0.028, 0.028, 0.034], 0xE9D3B4, k=2)
    o["bread"] = Mesh(2).ball([0, 0.05, 0], [0.14, 0.055, 0.075], 0xB9763A, k=2, top=0xD99A52)
    for x in (-0.06, 0, 0.06):
        o["bread"].tube([[x - 0.02, 0.094, -0.04], [x + 0.01, 0.106, 0], [x + 0.03, 0.094, 0.04]], 0.008, 5, 0xF0D29A)
    o["pie"] = Mesh(1).tube([[0, 0, 0], [0, 0.04, 0], [0, 0.055, 0], [0, 0.065, 0]], [0.10, 0.13, 0.125, 0.01], 16, [0xB9763A, 0xCE8E48, 0xE0AA62, 0xE6B870], ridge=0.02)
    o["berries"] = Mesh(3)
    for q in range(12):
        a = q * 2.4
        o["berries"].ball([math.cos(a) * 0.012 * q ** 0.8, 0.018 + 0.022 * (q % 3), math.sin(a) * 0.012 * q ** 0.8], 0.021, (0xC0344A, 0xA82A40)[q % 2], k=1)
    for k, c, l in (("apple", 0xC8402E, True), ("tomato", 0xD84A30, True), ("orange", 0xEE932E, False)):
        o[k] = Mesh(1).ball([0, 0.045, 0], [0.047, 0.043, 0.047], c, k=2, top=np.clip(0, 0, 1) if False else None).tube([[0, 0.08, 0], [0.008, 0.105, 0]], 0.004, 4, 0x5E4630)
        if l:
            o[k].blade([0.004, 0.095, 0], [0.05, 0.105, 0.01], 0.025, 0x5E8F3C, kind=0, seg=2)
    m = Mesh(1)
    for q in range(4):
        a = -0.5 + q * 0.33
        m.tube([[0.02 * math.sin(a), 0.10, 0.02 * math.cos(a)], [0.07 * math.sin(a), 0.055, 0.07 * math.cos(a)], [0.11 * math.sin(a), 0.03, 0.15 * math.cos(a)]], [0.012, 0.020, 0.007], 6, [0x7A6A2C, 0xEDCB45, 0xD9B43A], flat=True)
    o["banana"] = m
    o["coconut"] = Mesh(1).ball([0, 0.075, 0], 0.075, 0x6B4A2E, k=2, bump=0.08, f=5)
    o["mushroom_item"] = Mesh(1).tube([[0, 0, 0], [0, 0.05, 0]], [0.018, 0.014], 7, 0xEFE6D4, caps=0xEFE6D4).tube([[0, 0.045, 0], [0, 0.055, 0], [0, 0.085, 0], [0, 0.098, 0]], [0.014, 0.052, 0.036, 0.004], 10, 0xB5532E)
    o["carrot"] = Mesh(1).tube([[-0.09, 0.02, 0], [0.02, 0.025, 0], [0.09, 0.028, 0], [0.10, 0.028, 0]], [0.003, 0.018, 0.026, 0.012], 8, 0xE07B2E)
    for q in range(5):
        o["carrot"].blade([0.095, 0.028, 0], [0.19, 0.04 + 0.02 * (q % 2), -0.05 + q * 0.025], 0.018, 0x5F9A3C, kind=0, seg=2)
    o["potato"] = Mesh(2).ball([0, 0.035, 0], [0.055, 0.036, 0.04], 0xC39A60, k=2, bump=0.12).ball([0.07, 0.03, 0.04], [0.042, 0.03, 0.034], 0xB58C54, k=2, bump=0.12)
    o["corn"] = Mesh(1).tube([[-0.10, 0.03, 0], [-0.06, 0.03, 0], [0.05, 0.03, 0], [0.11, 0.03, 0]], [0.018, 0.030, 0.028, 0.006], 9, 0xF0C545, ridge=0.06)
    for s in (-1, 1):
        o["corn"].blade([-0.10, 0.03, 0], [0.03, 0.045, s * 0.055], 0.05, 0x7FA548, 0xB5C96A, kind=0, seg=3)
    o["cabbage"] = Mesh(1).ball([0, 0.08, 0], 0.085, 0xA9CC74, k=2, bump=0.14, f=2.6, top=0xC9DF9A)
    o["pumpkin"] = Mesh(1).tube([[0, 0, 0], [0, 0.04, 0], [0, 0.11, 0], [0, 0.17, 0], [0, 0.19, 0]], [0.05, 0.13, 0.15, 0.10, 0.02], 14, lambda k, i: hx(0xEE9A3E) if k % 2 else hx(0xD8782B), ridge=0.05).tube([[0, 0.18, 0], [0.01, 0.24, 0]], [0.018, 0.012], 5, 0x6B7A3C, caps=0x8A9A50)
    o["melon"] = Mesh(1).ball([0, 0.12, 0], [0.12, 0.12, 0.15], 0x4E8A3E, k=2, top=0x8DB85A)
    o["herb"] = Mesh(1)
    for q in range(7):
        a = -0.6 + q * 0.2
        o["herb"].tube([[0, 0.012, 0.08], [math.sin(a) * 0.12, 0.03, -0.12]], 0.003, 3, 0x6FA05A).ball([math.sin(a) * 0.12, 0.032, -0.13], 0.014, 0xB79AD8, k=1)
    o["tea"] = pile(0x4E6B34, 0.10, 0.07, 14, 2, 0x6E8A46)
    o["seeds"] = Mesh(1).ball([0, 0.045, 0], [0.055, 0.050, 0.05], 0xB99A6A, k=2, bump=0.1).tube([[0, 0.085, 0], [0, 0.105, 0], [0, 0.125, 0]], [0.028, 0.018, 0.034], 8, 0xA8885A)
    lash(o["seeds"], [0, 0.10, 0], [0, 1, 0], 0.021, 0.012, 2)
    # посуда
    clay = 0xA96A44
    o["bowl"] = vessel([(0, 0.035), (0.02, 0.065), (0.055, 0.085)], clay)
    for k, c in (("soup", 0xD98A3C), ("stew", 0x8A4E2C), ("porridge", 0xEAD9AE), ("tea_cup", 0x9A6B2E), ("milk", 0xF6F2EA), ("jam", 0x9A2A44), ("water_bowl", 0x7FB4C4)):
        o[k] = vessel([(0, 0.035), (0.02, 0.065), (0.055, 0.085)], clay, fill=c)
    o["pot"] = vessel([(0, 0.07), (0.03, 0.11), (0.10, 0.12), (0.16, 0.09), (0.175, 0.10)], clay)
    o["pot_raw"] = vessel([(0, 0.07), (0.03, 0.11), (0.10, 0.12), (0.16, 0.09), (0.175, 0.10)], 0x9A6B4C)
    m = vessel([(0, 0.09), (0.03, 0.14), (0.12, 0.15), (0.17, 0.14)], 0x4A4C50)
    m.tube([[0.14 * math.cos(a), 0.17 + 0.13 * math.sin(a), 0] for a in np.linspace(0, math.pi, 9)], 0.006, 4, 0x3A3C40)
    o["cauldron"] = m
    m = vessel([(0, 0.12), (0.035, 0.14)], 0x4A4C50)
    m.tube([[0.13, 0.03, 0], [0.34, 0.05, 0]], [0.012, 0.014], 6, wood, caps=CUT, flat=True)
    o["pan"] = m
    for k, f in (("bucket", None), ("bucket_water", WATER), ("bucket_milk", 0xF6F2EA)):
        m = coop(Mesh(2), [(0, 0.092), (0.10, 0.106), (0.205, 0.122)], 11, 0.014, (0.045, 0.155), fill=f)
        for x in (-1, 1):
            m.box([x * 0.122, 0.222, 0], [0.018, 0.075, 0.040], WOOD[2], bev=0.12)
        m.tube([[0.122 * math.cos(a), 0.235 + 0.105 * math.sin(a), 0] for a in np.linspace(0, math.pi, 11)], 0.0075, 5, lambda k, i: hx(ROPE[(k + i) % 2]), kind=22)
        o[k] = m
    m = Mesh(3).ball([0, 0.09, 0], [0.075, 0.095, 0.05], 0x8A5A34, k=2, bump=0.1).tube([[0.03, 0.17, 0], [0.045, 0.215, 0]], [0.018, 0.015], 7, 0xE6D8BC, caps=0x6A4428)
    m.tube([[-0.05, 0.15, 0], [-0.02, 0.24, 0], [0.03, 0.20, 0]], 0.005, 4, ROPE[0])
    o["waterskin"] = m
    o["flask"] = vessel([(0, 0.035), (0.02, 0.045), (0.07, 0.04), (0.10, 0.015), (0.13, 0.017)], 0xBFE0E4, fill=0xE0A93C, fill_y=0.4)
    # снаряжение
    o["torch"], o["lantern"], o["bow"], o["arrow"], o["musket"], o["rod"] = torch(), lantern(), bow(), arrow(), musket(), rod()
    o["candle"] = Mesh(1).tube([[0, 0, 0], [0, 0.11, 0]], 0.022, 8, 0xF1E6C6, caps=0xF6EED6).tube([[0, 0.11, 0], [0, 0.125, 0]], 0.003, 4, DARK)
    m = vessel([(0, 0.05), (0.02, 0.075), (0.045, 0.06)], clay, fill=0xD9A640, fill_y=0.9)
    m.tube([[0.06, 0.035, 0], [0.105, 0.052, 0]], [0.018, 0.010], 6, clay, caps=DARK)
    o["lamp"] = m
    o["hook"] = Mesh(1).tube([[0, 0.10, 0], [0, 0.04, 0], [0.012, 0.015, 0], [0.035, 0.015, 0], [0.045, 0.04, 0]], [0.004, 0.004, 0.004, 0.0035, 0.001], 5, METAL["iron"])
    o["map"] = Mesh(1).tube([[-0.13, 0.03, 0], [0.13, 0.03, 0]], 0.028, 10, 0xE9D9AE, caps=0xC9B586)
    lash(o["map"], [0, 0.03, 0], [1, 0, 0], 0.031, 0.02, 2)
    o["book"], o["book_red"] = book(0x3F6A8A), book(0x9A3A30)
    o["paper"] = Mesh(1).box([0, 0.004, 0], [0.15, 0.006, 0.20], 0xF1E7CB, bev=0.1).box([0.01, 0.010, 0.005], [0.15, 0.005, 0.20], 0xF7EFD9, R=rot([0, 1, 0], 6), bev=0.1)
    m = Mesh(1).tube([[0, 0, 0], [0, 0.02, 0]], 0.05, 14, 0xC29A4E, caps=0xF3EBD6)
    m.hull([[0, 0.024, -0.036], [0.008, 0.024, 0], [-0.008, 0.024, 0], [0, 0.028, 0]], 0xC23A2E).hull([[0, 0.024, 0.036], [0.008, 0.024, 0], [-0.008, 0.024, 0], [0, 0.028, 0]], 0x3A4A5A)
    o["compass"] = m
    m = Mesh(1)
    for q, (a, b, r) in enumerate(((-0.16, -0.04, 0.022), (-0.05, 0.06, 0.027), (0.05, 0.16, 0.033))):
        m.tube([[0, 0.034, a], [0, 0.034, b]], r, 10, (0xC29A4E, 0x7A4F2E, 0xC29A4E)[q], caps=0xBFE0E4 if q != 1 else 0x7A4F2E, flat=True)
    o["spyglass"] = m
    o["bandage"] = Mesh(1).tube([[-0.035, 0.035, 0], [0.035, 0.035, 0]], 0.035, 10, 0xF6F1E6, caps=0xE0D8C8)
    m = Mesh(1).hull([[x, y, z] for z in (-0.02, 0.02) for x, y in ((-0.10, 0), (0.10, 0), (0, 0.17))], 0x8A5A34).box([0, 0.02, 0], [0.24, 0.02, 0.05], WOOD[1])
    m.tube([[0, 0.16, 0], [0, 0.23, 0]], [0.012, 0.008], 6, METAL["iron"], caps=DARK)
    o["bellows"] = m
    m = Mesh(1)
    handle(m, [0, -0.35, 0], [0, 0.55, 0], 0.017)
    m.hull([[s * 0.07, y, z] for s in (-1, 1) for z in (-0.008, 0.008) for y in (0.62, 0.92)] + [[0, 0.52, 0.012], [0, 0.98, 0]], WOOD[1])
    o["paddle"] = m
    o["coin"] = Mesh(1)
    for q in range(6):
        disc(o["coin"], q * 0.008, 0.024, 0xEBC04A, 10, 0.007, (0.012 * math.sin(q), 0.012 * math.cos(q * 2)))
    o["hat"], o["hat_fur"], o["coat_fur"], o["coat_leather"], o["shirt"], o["boots"] = cloth_item("hat", 0xD9BE78, 0x9A6236), cloth_item("furhat", 0x8A6440, 0x6A4A30), cloth_item("coat", 0x7E5A3C, 0xE6DCC8), cloth_item("coat", 0x9A6236, 0x6A4022), cloth_item("coat", 0xDCD2B8, 0xB8A888), cloth_item("boots", 0x7A4C2A, 0x4A3020)
    o["saddle"] = Mesh(1).ball([0, 0.08, 0], [0.13, 0.05, 0.17], 0x8A5230, k=2).ball([0, 0.13, -0.13], [0.06, 0.05, 0.04], 0x6A3E22, k=2).ball([0, 0.13, 0.14], [0.10, 0.05, 0.04], 0x6A3E22, k=2)
    o["thatch"] = Mesh(2)
    for q in range(16):
        o["thatch"].tube([[-0.24, 0.03 + 0.012 * (q % 5), -0.08 + 0.011 * q], [0.24, 0.035 + 0.011 * (q % 4), -0.075 + 0.010 * q]], 0.009, 4, (0xD9B45A, 0xC9A24C, 0xE6C878)[q % 3])
    lash(o["thatch"], [0, 0.055, 0], [1, 0, 0], 0.075, 0.03, 3)
    o["flame"], o["flame_small"] = flame(3), flame(5, 0.38)
    o["float"] = Mesh(1).ball([0, 0.0, 0], [0.028, 0.03, 0.028], 0xD8432E, k=2, top=0xF6F0E4).tube([[0, 0.02, 0], [0, 0.075, 0]], 0.003, 4, 0xF6F0E4)
    o["sack"] = Mesh(3).ball([0, 0.17, 0], [0.17, 0.18, 0.14], 0xB99A6A, k=2, bump=0.1).tube([[0, 0.32, 0], [0, 0.36, 0], [0, 0.40, 0]], [0.08, 0.05, 0.09], 9, 0xA8885A)
    o["medicine"] = vessel([(0, 0.03), (0.02, 0.04), (0.06, 0.036), (0.085, 0.014), (0.11, 0.016)], 0xBFE0E4, fill=0x6FA05A, fill_y=0.5)
    return {k: v.bake(14, 0.10, 0.6) for k, v in o.items()}


def log_mesh(cols, r=0.5, peeled=False, lod=0):
    """Бревно единичного размера: длина 1 по x, диаметр 1. Тянется под нужную длину."""
    m = Mesh(3)
    n = (12, 6)[lod]
    seg = (3, 1)[lod]
    a, b, c = (hx(q) for q in cols)

    def col(k, i):
        v = ss(-0.5, 0.5, n3((k * 0.9, i * 1.7, 2), 1))
        q = a + (b - a) * v
        return q if peeled else q + (c - q) * 0.5 * (k % 2)

    m.tube([[-0.5 + i / seg, 0, 0] for i in range(seg + 1)], [r * (0.97 + 0.03 * (i % 2)) for i in range(seg + 1)], n, col, ridge=0.0 if peeled else 0.035, kind=0 if peeled else 17)
    m.rings([-0.5, 0, 0], [-1, 0, 0], r * 0.97, n)
    m.rings([0.5, 0, 0], [1, 0, 0], r * 0.97, n)
    return m


def unit(col, seed=1, bev=0.05, stripes=False):
    """Кубик 1x1x1 с фаской - для брусьев и досок фаска задаётся по короткой стороне при вставке."""
    return Mesh(seed).box([0, 0, 0], [1, 1, 1], col, bev=bev)


def grained(m, kind):
    for U in m.U:
        U[:, 0] = kind
    return m


def slab(size, col, seed=1, bev=0.10, var=0.03):
    """Деталь с фаской, приведённая к единичному кубу: растянется до size без искажений."""
    m = Mesh(seed).box([0, 0, 0], size, col, bev=bev, var=var)
    for P in m.P:
        P /= np.asarray(size, float)
    return m


def furniture():
    o = {}
    W0, W1, W2 = WOOD
    m = Mesh(1).box([0, 0.80, 0], [1.4, 0.09, 0.7], W1)
    for x in (-0.6, 0.6):
        for z in (-0.27, 0.27):
            m.box([x, 0.38, z], [0.10, 0.76, 0.10], W0)
    m.box([0, 0.25, 0], [1.2, 0.05, 0.5], W2).box([0.45, 0.88, -0.2], [0.22, 0.07, 0.14], METAL["iron"]).box([-0.35, 0.87, 0.1], [0.30, 0.03, 0.05], 0xE3B878)
    o["workbench"] = m
    m = Mesh(1).box([0, 0.24, 0], [0.9, 0.44, 0.52], W0, bev=0.05).tube([[-0.45, 0.46, 0], [0.45, 0.46, 0]], 0.26, 14, 0xA97848, caps=W2, sq=0.65)
    for x in (-0.3, 0.3):
        m.tube([[x - 0.03, 0.46, 0], [x + 0.03, 0.46, 0]], 0.272, 14, 0x6E6A60, sq=0.65, flat=True)
        m.box([x, 0.24, -0.265], [0.06, 0.44, 0.012], 0x6E6A60)
    m.box([0, 0.42, -0.275], [0.10, 0.12, 0.03], 0xC29A4E)
    o["chest"] = m
    m = Mesh(1).box([0, 0.24, 0], [0.95, 0.10, 2.0], W0)
    for x in (-0.42, 0.42):
        for z in (-0.92, 0.92):
            m.box([x, 0.22 + (0.18 if z < 0 else 0), z], [0.10, 0.44 + (0.36 if z < 0 else 0), 0.10], W2)
    m.box([0, 0.62, -0.95], [0.9, 0.34, 0.05], W1).box([0, 0.35, 0.02], [0.86, 0.14, 1.84], 0xE9DFC8, bev=0.3).box([0, 0.44, 0.30], [0.90, 0.07, 1.25], 0x9A3E34, bev=0.35).box([0, 0.47, -0.70], [0.62, 0.13, 0.34], 0xF6F0E4, bev=0.4)
    o["bed"] = m
    m = Mesh(1).box([0, 0.03, 0], [0.8, 0.06, 1.8], 0x8A6440, bev=0.4).box([0, 0.07, -0.7], [0.5, 0.08, 0.28], 0xC9A24C, bev=0.4)
    o["bedroll"] = m
    m = Mesh(1).box([0, 0.72, 0], [1.3, 0.07, 0.8], W1)
    for x in (-0.55, 0.55):
        for z in (-0.3, 0.3):
            m.box([x, 0.34, z], [0.08, 0.68, 0.08], W0)
    o["table"] = m
    m = Mesh(1).box([0, 0.44, 0], [0.44, 0.05, 0.44], W1).box([0, 0.78, 0.20], [0.42, 0.22, 0.04], W0)
    for x in (-0.18, 0.18):
        m.box([x, 0.21, -0.18], [0.05, 0.42, 0.05], W0).box([x, 0.44, 0.20], [0.05, 0.88, 0.05], W0)
    o["chair"] = m
    m = Mesh(1).box([0, 0.42, 0], [1.4, 0.07, 0.34], W1)
    for x in (-0.55, 0.55):
        m.box([x, 0.2, 0], [0.09, 0.4, 0.28], W0)
    o["bench"] = m
    # Бочка из отдельных клёпок, крышка из трёх досок, обручи из лозы.
    prof = [(0.0, 0.258), (0.16, 0.302), (0.45, 0.332), (0.74, 0.302), (0.90, 0.258)]
    m = coop(Mesh(1), prof, 13, 0.030, (0.09, 0.27, 0.63, 0.81), big=True)
    for q, x in enumerate((-0.155, 0.0, 0.155)):
        L = 2 * math.sqrt(0.232 ** 2 - (abs(x) + 0.05 if x else 0.0) ** 2)
        m.box([x, 0.862, 0], [0.147, 0.028, L], (0xCF9A60, 0xC08A50, 0xD9A869)[q], bev=0.1, kind=19)
    m.tube([[0.03, 0.872, 0.11], [0.03, 0.902, 0.11]], [0.026, 0.021], 8, 0x9A6A3A, caps=CUT, flat=True)
    o["barrel"] = m
    # Печь: кирпичный куб с топкой, плитой и трубой сквозь крышу.
    m = Mesh(4)
    for r in range(4):
        for q in range(12):
            side, k = q // 3, q % 3
            u = -0.31 + k * 0.31 + (0.05 if r % 2 else -0.05)
            c = {0: [u, 0, -0.43], 1: [0.43, 0, u], 2: [u, 0, 0.43], 3: [-0.43, 0, u]}[side]
            if side == 0 and k == 1 and r < 3:
                continue
            c[1] = 0.12 + r * 0.215
            m.box(c, [0.29, 0.20, 0.09] if side % 2 == 0 else [0.09, 0.20, 0.29], (0xB5654A, 0xA65A42, 0xC27455)[(q * 5 + r * 3) % 3], bev=0.12)
    m.box([0, 0.44, 0], [0.80, 0.86, 0.80], 0x8D7C6E, bev=0.02).box([0, 0.33, -0.405], [0.30, 0.44, 0.02], 0x1C1412, bev=0)
    m.box([0, 0.60, -0.45], [0.42, 0.07, 0.10], 0x8D7C6E, bev=0.1).box([0, 0.03, -0.52], [0.46, 0.06, 0.22], 0x8D7C6E, bev=0.1)
    m.box([0, 0.90, 0], [0.98, 0.08, 0.98], 0xA79A8C, bev=0.12).tube([[-0.14, 0.942, -0.12], [-0.14, 0.950, -0.12]], 0.15, 14, 0x3C3E42, caps=0x4C4F54, flat=True)
    for r in range(11):
        w = 0.17 if r < 10 else 0.215
        m.box([0.18, 1.06 + r * 0.25, 0.20], [w * 2, 0.24, w * 2], (0xB5654A, 0xA65A42, 0xC27455)[r % 3], bev=0.06)
    o["stove"] = m
    m = Mesh(3)
    for k in range(3):
        m.box([-0.10 - k * 0.19, 0.9 - 0.06 * k, 0], [0.185, 1.7 - 0.16 * k, 0.09], WOOD[k], bev=0.12)
    m.box([0.0, 1.05, 0], [0.12, 2.1, 0.12], WOOD[0], bev=0.12)
    for y in (0.45, 1.35):
        m.box([-0.22, y, 0], [0.56, 0.08, 0.12], 0x5C6066, bev=0.1)
    o["rudder"] = m
    # Полка с посудой и припасами.
    m = Mesh(5).box([0, 0, 0], [1.2, 0.045, 0.26], W1).box([0, 0.38, 0], [1.2, 0.045, 0.26], W0)
    for x in (-0.55, 0.55):
        m.box([x, 0.12, 0.10], [0.05, 0.62, 0.05], W2).box([x, -0.10, 0.02], [0.045, 0.16, 0.16], W2)
    for x, r, h, c in ((-0.42, 0.075, 0.19, 0xB8694A), (-0.22, 0.060, 0.15, 0x7F9A6A), (0.28, 0.085, 0.13, 0xC98A52)):
        m.tube([[x, 0.025, 0], [x, 0.025 + h * 0.5, 0], [x, 0.025 + h * 0.85, 0], [x, 0.025 + h, 0]], [r * 0.7, r, r * 0.7, r * 0.55], 10, c, caps=0x3A2A20)
    m.box([0.02, 0.10, 0.02], [0.17, 0.15, 0.14], 0xD8C08A, bev=0.35).box([0.47, 0.09, 0], [0.10, 0.13, 0.16], 0xC9A04E, bev=0.2)
    for x, c in ((-0.40, 0xD8653A), (-0.30, 0xD8653A), (-0.20, 0xC9503A)):
        m.ball([x, 0.445, 0.01], 0.045, c, k=1)
    m.tube([[0.05, 0.405, 0], [0.05, 0.46, 0], [0.05, 0.50, 0]], [0.06, 0.11, 0.115], 12, 0xD9D2C4, caps=(0xD9D2C4, 0x8A8478)).tube([[0.36, 0.405, 0], [0.36, 0.50, 0], [0.36, 0.60, 0]], [0.055, 0.055, 0.02], 9, 0x5E8F7A, caps=0xC9A878)
    o["shelf"] = m
    # Половик.
    m = Mesh(6)
    for q in range(9):
        m.box([-0.72 + q * 0.18, 0.012, 0], [0.176, 0.024, 1.0], (0xA8483A, 0xD9B06A, 0x5E7F78, 0xD9B06A)[q % 4], bev=0)
    for q in range(10):
        for z in (-0.52, 0.52):
            m.box([-0.72 + q * 0.16, 0.010, z], [0.02, 0.014, 0.07], 0xE4D4B0, bev=0)
    o["rug"] = m
    # Колодезный ворот: вал с ручкой, верёвка, ведро над водой. Ноль - ось вала.
    m = Mesh(7).tube([[-1.06, 0, 0], [1.06, 0, 0]], 0.085, 10, W1, caps=CUT, flat=True)
    m.tube([[1.10, 0, 0], [1.24, 0, 0]], 0.024, 6, 0x55585C, flat=True).tube([[1.24, 0.012, 0], [1.24, -0.30, 0.06]], 0.024, 6, 0x55585C, flat=True).tube([[1.22, -0.30, 0.06], [1.42, -0.30, 0.06]], 0.030, 8, W0, caps=CUT, flat=True)
    for q in range(7):
        m.tube([[-0.16 + q * 0.045, 0, 0], [-0.125 + q * 0.045, 0, 0]], 0.102, 10, (0xCDB681, 0xB99F68)[q % 2], flat=True)
    m.tube([[0, -0.08, 0.09], [0, -0.72, 0.09]], 0.014, 5, 0xCDB681)
    coop(m, [(0, 0.135), (0.13, 0.155), (0.27, 0.178)], 12, 0.018, (0.06, 0.20), at=[0, -1.12, 0.09])
    m.tube([[-0.17, -0.86, 0.09], [-0.10, -0.73, 0.09], [0.10, -0.73, 0.09], [0.17, -0.86, 0.09]], 0.010, 5, 0x55585C)
    pond(m, [0, -1.02, 0], 0.80, 24, WATER, 27)
    o["wellhead"] = m
    m = Mesh(1).box([0, 0.24, 0], [0.42, 0.48, 0.42], W2).box([0, 0.52, 0], [0.24, 0.10, 0.20], 0x55585C).box([0, 0.66, 0], [0.52, 0.16, 0.18], 0x74787E, bev=0.06)
    m.tube([[-0.25, 0.70, 0], [-0.46, 0.725, 0]], [0.075, 0.01], 8, 0x74787E, flat=True)
    o["anvil"] = m
    m = Mesh(1)
    for x in (-0.55, 0.55):
        m.box([x, 0.75, 0], [0.09, 1.5, 0.09], W0).box([x, 0.04, 0], [0.10, 0.08, 0.6], W2)
    for y in (0.35, 1.45):
        m.tube([[-0.6, y, 0], [0.6, y, 0]], 0.045, 8, W2, caps=CUT, flat=True)
    for q in range(16):
        m.box([-0.42 + q * 0.056, 0.9, 0.0], [0.008, 1.08, 0.008], 0xEDE3CC)
    m.box([0, 0.65, 0.012], [0.88, 0.5, 0.012], 0xB5533C)
    o["loom"] = m
    m = Mesh(1)
    for x in (-0.7, 0.7):
        m.tube([[x, 0, -0.25], [x, 1.5, 0]], 0.035, 7, bark, caps=CUT, flat=True).tube([[x, 0, 0.25], [x, 1.5, 0]], 0.035, 7, bark, caps=CUT, flat=True)
    for y in (0.85, 1.42):
        m.tube([[-0.8, y, 0], [0.8, y, 0]], 0.028, 7, bark, caps=CUT, flat=True)
    o["rack"] = m
    m = Mesh(1).tube([[0, 0, 0], [0, 0.34, 0]], [0.40, 0.42], 16, STONE, caps=0x9C948A, flat=True).tube([[0, 0.34, 0], [0, 0.48, 0]], [0.36, 0.35], 16, 0xA49C92, caps=0xB0A89E, flat=True).tube([[0.24, 0.48, 0], [0.24, 0.66, 0]], 0.025, 7, wood, caps=CUT, flat=True).tube([[0, 0.482, 0], [0, 0.484, 0]], 0.06, 10, DARK, caps=DARK)
    o["quern"] = m
    m = Mesh(1).tube([[0, 0, 0], [0, 1.25, 0]], 0.045, 8, bark, caps=CUT, flat=True).box([0.05, 1.05, -0.05], [0.8, 0.42, 0.05], W1)
    o["sign"] = m
    m = Mesh(1)
    for x in (-0.24, 0.24):
        m.tube([[x, -0.5, 0], [x, 0.5, 0]], 0.032, 7, W0, caps=CUT, flat=True)
    for q in range(5):
        m.tube([[-0.27, -0.40 + q * 0.2, 0], [0.27, -0.40 + q * 0.2, 0]], 0.024, 6, W1, caps=CUT, flat=True)
    o["ladder"] = m
    m = Mesh(1)
    for q in range(10):
        a = q * 0.628
        m.rock([math.cos(a) * 0.40, 0.05, math.sin(a) * 0.40], [0.11, 0.10, 0.085], 0x7F786F, k=1, cuts=8)
    o["hearth"] = m
    m = Mesh(2)
    for q in range(8):
        a = q * 0.785 + 0.2
        m.tube([[math.cos(a) * 0.32, 0.02, math.sin(a) * 0.32], [-math.cos(a) * 0.05, 0.40, -math.sin(a) * 0.05]], [0.030, 0.021], 6, lambda k, i: hx((0x5E4433, 0x7A5A44)[k % 2]), caps=(CUT, DARK), flat=True)
    o["fire_wood"] = m
    # Поленья, которые подкинули сверху, и угли под ними.
    m = Mesh(3)
    for q in range(5):
        a, y = q * 1.256 + 0.5, 0.07 + 0.05 * (q % 3)
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.tube([d * 0.36 + [0, y - 0.03, 0], -d * 0.22 + [0, y + 0.13, 0]], [0.050, 0.044], 7, lambda k, i: hx((0x6B4A34, 0x835C42)[k % 2]), caps=(CUT, DARK), flat=True)
    o["fire_more"] = m
    m = Mesh(4)
    g = np.random.default_rng(4)
    for q in range(22):
        a, r = q * 2.4, 0.055 * math.sqrt(q + 0.4)
        s = g.uniform(0.030, 0.052)
        m.rock([math.cos(a) * r, 0.018 + s * 0.35, math.sin(a) * r], [s * 1.2, s * 0.75, s], 0xFFFFFF, k=0, cuts=3, seed=q + 5)
    o["coals"] = m
    m = Mesh(1)
    for x in (-0.62, 0.62):
        m.tube([[x, -0.1, 0], [x * 0.98, 1.14, 0]], 0.026, 6, bark, caps=CUT, flat=True).tube([[x * 0.98, 1.07, 0], [x * 1.12, 1.25, 0]], 0.017, 5, bark, caps=CUT, flat=True)
    m.tube([[-0.8, 1.14, 0], [0.8, 1.14, 0]], 0.018, 6, bark, caps=CUT, flat=True)
    o["spit"] = m
    m = Mesh(1)
    for x in (-0.45, 0.45):
        for z in (-0.45, 0.45):
            m.tube([[x, 0, z], [x * 0.25, 1.35, z * 0.25]], 0.025, 6, bark, caps=CUT, flat=True)
    lash(m, [0, 1.28, 0], [0, 1, 0], 0.14, 0.05, 4)
    m.tube([[0, 1.25, 0], [0, 0.72, 0]], 0.007, 4, 0x55585C)
    m.put(vessel([(0, 0.11), (0.04, 0.17), (0.15, 0.18), (0.22, 0.17)], 0x4A4C50), t=[0, 0.46, 0])
    o["tripod"] = m
    m = Mesh(1).box([0, 0.55, 0], [0.16, 0.04, 1.1], W0)
    for s in (-1, 1):
        for z in (-0.35, 0.35):
            m.tube([[s * 0.22, 0, z], [0, 0.55, z]], 0.03, 6, W0, caps=CUT, flat=True)
    o["sawhorse"] = m
    m = Mesh(1).box([0, 0.13, 0], [1.3, 0.05, 0.42], W0)
    for z in (-0.21, 0.21):
        m.box([0, 0.24, z], [1.3, 0.26, 0.05], W1)
    for x in (-0.63, 0.63):
        m.box([x, 0.22, 0], [0.05, 0.32, 0.40], W2)
    o["trough"] = m
    o["trough_full"] = Mesh(1).put(m).box([0, 0.26, 0], [1.2, 0.10, 0.36], 0xD9B45A, bev=0.3)
    m = Mesh(1).tube([[0, 0, 0], [0, 1.6, 0]], 0.045, 8, bark, caps=CUT, flat=True).tube([[-0.55, 1.25, 0], [0.55, 1.25, 0]], 0.035, 7, bark, caps=CUT, flat=True)
    m.hull([[s * x, y, z] for s in (-1, 1) for z in (-0.12, 0.12) for x, y in ((0.20, 0.75), (0.24, 1.32), (0.10, 1.38))], 0xB5533C).ball([0, 1.58, 0], 0.15, 0xE0C98A, k=2, bump=0.06).put(cloth_item("hat", 0xC9A24C, 0x7A5230), t=[0, 1.66, 0], s=1.2)
    o["scarecrow"] = m
    m = Mesh(1).tube([[0, 0, 0], [0, 0.15, 0], [0, 0.38, 0], [0, 0.52, 0], [0, 0.58, 0]], [0.22, 0.27, 0.25, 0.14, 0.03], 14, [0xC9A24C, 0xD9B45A, 0xC9A24C, 0xD9B45A, 0xC9A24C]).ball([0, 0.10, -0.24], 0.04, DARK, k=1)
    for y in (0.10, 0.22, 0.34, 0.45):
        m.tube([[0.262 * math.cos(a) * (1 - max(0, y - 0.3) * 1.6), y, 0.262 * math.sin(a) * (1 - max(0, y - 0.3) * 1.6)] for a in np.linspace(0, 6.283, 17)], 0.016, 5, 0xB08C40)
    o["beehive"] = m
    # судно и техника
    m = Mesh(1).tube([[0, 0, 0], [0, 0.85, 0]], [0.09, 0.06], 8, W0, caps=W0, flat=True)
    m.tube([[math.cos(a) * 0.34, 1.0 + math.sin(a) * 0.34, -0.10] for a in np.linspace(0, 6.283, 21)], 0.024, 6, W2)
    for q in range(8):
        a = q * 0.785
        m.tube([[0, 1.0, -0.10], [math.cos(a) * 0.47, 1.0 + math.sin(a) * 0.47, -0.10]], [0.018, 0.013], 6, W1, caps=CUT, flat=True)
    m.tube([[0, 1.0, 0.04], [0, 1.0, -0.15]], 0.045, 8, 0xC29A4E, caps=0xC29A4E, flat=True).box([0, 0.92, 0.02], [0.12, 0.26, 0.10], W0)
    o["helm"] = m
    m = Mesh(1).tube([[-0.5, 0.36, 0], [-0.45, 0.36, 0], [0.40, 0.36, 0], [0.45, 0.36, 0]], [0.20, 0.27, 0.27, 0.20], 16, 0xB5683C, caps=0xB5683C)
    for x in (-0.3, 0, 0.3):
        m.tube([[x - 0.02, 0.36, 0], [x + 0.02, 0.36, 0]], 0.285, 16, 0x55585C, flat=True)
    m.box([0, 0.06, 0], [1.0, 0.12, 0.44], 0x55585C).tube([[-0.32, 0.6, 0], [-0.32, 1.25, 0], [-0.32, 1.28, 0], [-0.32, 1.38, 0]], [0.07, 0.07, 0.10, 0.10], 10, 0x3E4044, caps=0x1A1A1A).tube([[0.2, 0.72, 0], [0.55, 0.72, 0]], 0.09, 12, 0x9BA0A5, caps=0x9BA0A5, flat=True).tube([[0.66, 0.36, -0.03], [0.66, 0.36, 0.03]], 0.30, 18, 0x3E4044, caps=0x55585C, flat=True)
    m.box([-0.52, 0.30, 0], [0.04, 0.2, 0.22], DARK)
    o["engine_steam"] = m
    m = Mesh(1).tube([[0, 0, 0.05], [0, 0, -0.08], [0, 0, -0.14]], [0.07, 0.07, 0.01], 10, 0x55585C, caps=0x55585C, flat=True)
    for s in (-1, 1):
        m.hull([[s * x, y, z] for x, y, z in ((0.05, 0.03, 0.02), (0.05, -0.03, -0.02), (0.4, 0.07, 0.03), (0.4, -0.06, -0.03), (0.85, 0.05, 0.01), (0.85, -0.04, -0.015), (0.4, 0.0, 0.03), (0.92, 0.0, 0))], WOOD[1])
        m.box([s * 0.84, 0.0, 0.0], [0.10, 0.10, 0.045], 0xD9A640)
    o["propeller"] = m
    m = Mesh(1).tube([[0, 0, -0.05], [0, 0, 0.05]], 0.08, 10, 0x55585C, caps=0x74787E, flat=True)
    m.tube([[math.cos(a) * 0.42, math.sin(a) * 0.42, 0] for a in np.linspace(0, 6.283, 21)], 0.045, 6, W2, flat=True)
    m.tube([[math.cos(a) * 0.465, math.sin(a) * 0.465, 0] for a in np.linspace(0, 6.283, 21)], 0.022, 4, 0x55585C, flat=True)
    for q in range(8):
        a = q * 0.785
        m.tube([[math.cos(a) * 0.06, math.sin(a) * 0.06, 0], [math.cos(a) * 0.40, math.sin(a) * 0.40, 0]], 0.024, 6, W1, flat=True)
    o["wheel"] = m
    m = Mesh(1).tube([[0, 0, -0.5], [0, 0, 0.5]], 0.06, 8, 0x55585C, caps=0x74787E, flat=True)
    for q in range(8):
        a = q * 0.785
        for z in (-0.4, 0.4):
            m.tube([[0, 0, z], [math.cos(a) * 0.72, math.sin(a) * 0.72, z]], 0.025, 5, W0, flat=True)
        m.box([math.cos(a) * 0.72, math.sin(a) * 0.72, 0], [0.30, 0.035, 0.95], W1, R=rot([0, 0, 1], math.degrees(a)))
    o["paddlewheel"] = m
    m = Mesh(1)
    n = 9
    V, C = [], []
    for j in range(n):
        for i in range(n):
            x, y = i / (n - 1) - 0.5, j / (n - 1) - 0.5
            V.append([x, y, -0.16 * math.cos(x * 3.0) * math.cos(y * 2.6)])
            C.append(hx(0xF1E8D2) * (0.94 if j % 3 == 0 else 1))
    F = [[a, a + 1, a + n + 1] for j in range(n - 1) for i in range(n - 1) for a in (j * n + i,)] + [[a, a + n + 1, a + n] for j in range(n - 1) for i in range(n - 1) for a in (j * n + i,)]
    F = np.array(F)
    V = np.array(V) * [3.2, 3.0, 2.0] + [0, 2.75, -0.12]
    m.add(V, F, np.array(C)).add(V, F[:, ::-1], np.array(C) * 0.9)
    m.tube([[0, 0, 0], [0, 4.5, 0]], [0.085, 0.055], 9, wood, caps=CUT, flat=True)
    for y in (1.24, 4.26):
        m.tube([[-1.72, y, -0.08], [1.72, y, -0.08]], 0.045, 7, wood, caps=CUT, flat=True)
        lash(m, [0, y, -0.04], [1, 0, 0], 0.07, 0.10, 3)
    o["sail"] = m
    m = Mesh(1).tube([[0, 0.55, 0], [0, 0.0, 0]], 0.035, 8, 0x55585C, flat=True).tube([[-0.18, 0.46, 0], [0.18, 0.46, 0]], 0.025, 7, wood, caps=CUT, flat=True)
    m.tube([[math.cos(a) * 0.26, 0.24 + math.sin(a) * 0.26, 0] for a in np.linspace(math.pi * 1.08, math.pi * 1.92, 11)], [0.01] + [0.03] * 9 + [0.01], 6, 0x55585C, flat=True).tube([[0.05 * math.cos(a), 0.60 + 0.05 * math.sin(a), 0] for a in np.linspace(0, 6.283, 11)], 0.012, 5, 0x55585C)
    o["anchor"] = m
    # Корабельная пушка: чугунный ствол на станке с уступами, четыре деревянных катка. Ствол закрыт с обоих концов.
    iron, band, y = 0x3A3D42, 0x4A4E54, 0.62
    m = Mesh(1).tube([[0, y, 0.62], [0, y, 0.52], [0, y, 0.10], [0, y, -0.10], [0, y, -0.60], [0, y, -0.84], [0, y, -0.90], [0, y, -0.95]], [0.10, 0.165, 0.155, 0.135, 0.105, 0.095, 0.125, 0.105], 16, iron, caps=iron, flat=True)
    for z, r in ((0.50, 0.178), (0.12, 0.166), (-0.12, 0.146), (-0.62, 0.115)):
        m.tube([[0, y, z + 0.025], [0, y, z - 0.025]], r, 16, band, caps=band, flat=True)
    m.tube([[0, y, -0.945], [0, y, -0.955]], 0.062, 12, 0x121314, caps=0x121314, flat=True)
    m.tube([[0, y, 0.60], [0, y, 0.70]], 0.045, 8, iron, caps=iron, flat=True).ball([0, y, 0.73], 0.065, iron, k=1)
    m.tube([[-0.29, y - 0.02, 0.0], [0.29, y - 0.02, 0.0]], 0.055, 10, band, caps=band, flat=True)
    for s in (-1, 1):
        for z, l, h in ((-0.17, 0.52, 0.42), (0.17, 0.20, 0.32), (0.36, 0.20, 0.22), (0.55, 0.18, 0.12)):
            m.box([s * 0.235, 0.18 + h * 0.5, z], [0.10, h, l], W1, bev=0.02)
        m.box([s * 0.235, 0.655, 0.0], [0.07, 0.025, 0.24], band, bev=0.0)
        for z, r in ((-0.27, 0.165), (0.44, 0.145)):
            m.tube([[s * 0.30, r, z], [s * 0.40, r, z]], r, 16, W2, caps=W1, flat=True)
            m.tube([[s * 0.39, r, z], [s * 0.435, r, z]], 0.045, 8, band, caps=band, flat=True)
        m.tube([[s * 0.29, 0.30, 0.10], [s * 0.315, 0.30, 0.10]], 0.05, 10, band, caps=band, flat=True)
    for z, r in ((-0.27, 0.165), (0.44, 0.145)):
        m.box([0, r + 0.02, z], [0.62, 0.11, 0.13], W0, bev=0.02)
    m.box([0, 0.24, 0.10], [0.38, 0.05, 0.86], W0, bev=0.02)
    m.hull([[x, yy, z] for x in (-0.09, 0.09) for yy, z in ((0.27, 0.26), (0.27, 0.58), (0.46, 0.58), (0.36, 0.26))], W2)
    o["cannon"] = m
    m = Mesh(1).tube([[0, 0, 0], [0, 0.9, 0]], 0.05, 8, 0x55585C, caps=0x55585C, flat=True).tube([[0, 0.75, 0], [0, 0.72, -0.28], [0, 0.62, -0.32]], 0.03, 7, 0x55585C, caps=DARK, flat=True).tube([[0, 0.9, 0.02], [0, 1.0, 0.35], [0, 0.8, 0.52]], 0.022, 6, 0x74787E, caps=0x74787E, flat=True).box([0, 0.03, 0], [0.4, 0.06, 0.4], 0x74787E)
    o["pump"] = m
    m = Mesh(1).box([0, 0.0, 0], [1, 1, 1], 0xB9DDE4, bev=0.02)
    o["pane"] = m
    o["lantern_post"] = Mesh(1).tube([[0, 0, 0], [0, 2.1, 0]], [0.06, 0.045], 8, bark, caps=CUT, flat=True).tube([[0, 1.95, 0], [0, 2.05, -0.38]], 0.028, 6, wood, caps=CUT, flat=True).put(lantern(), t=[0, 1.78, -0.36])
    o["lantern_wall"] = Mesh(1).box([0, 0.0, 0.02], [0.09, 0.22, 0.04], W0).tube([[0, 0.08, 0.02], [0, 0.12, -0.16]], 0.012, 6, 0x55585C, flat=True).put(lantern(), t=[0, -0.15, -0.16])
    m = Mesh(1)
    disc(m, 0, 0.55, WOOD[0], 16, 0.10)
    m.box([0, 0.55, 0], [0.16, 1.0, 0.16], 0x8F877D).ball([0, 1.15, 0], 0.18, 0xC29A4E, k=2)
    o["idol"] = m
    m = Mesh(1)
    for z in (-0.5, 0.5):
        m.tube([[-0.9, 0.35, z], [0.9, 0.35, z]], 0.05, 7, W0, caps=CUT, flat=True)
    m.box([0, 0.42, 0], [1.7, 0.05, 1.0], W1)
    for x in (-0.85, 0.85):
        m.box([x, 0.62, 0], [0.05, 0.40, 1.0], W0)
    for z in (-0.5, 0.5):
        m.box([0, 0.62, z], [1.7, 0.34, 0.05], W0)
    o["cart"] = m
    return {k: v.bake(18, 0.5, 0.7) if k not in ("coals",) else v for k, v in o.items()}


def unit_of(m, size):
    """Модель в метрах привести к кубу 1x1x1: в игре её растянут обратно до размера детали."""
    for q in m.P:
        q /= np.asarray(size, float)
    return m


ROCKS = (0x9A9087, 0xA79D92, 0x8C8279, 0xB0A599)


def masonry(m, size, hole=None, y0=0.0, step=0.19, deep=0.14):
    """Кладка из дикого камня вокруг коробки. hole = (x, ширина, низ, высота) - топка в передней стенке (-z)."""
    W, H, D = size
    n = max(2, round(H / step))
    h = H / n
    g = m.rng
    for r in range(n):
        y = y0 + (r + 0.5) * h
        for side, L in (("f", W), ("b", W), ("l", D), ("r", D)):
            k = max(2, round(L / 0.30))
            cut = np.linspace(-L / 2, L / 2, k + 1)
            if r % 2:
                cut[1:-1] += L / k * 0.45
                cut = np.clip(cut, -L / 2, L / 2)
            for a, b in zip(cut[:-1], cut[1:]):
                if b - a < 0.05:
                    continue
                c, w = (a + b) / 2, b - a - 0.018
                if hole and side == "f" and abs(c - hole[0]) < (hole[1] + w) / 2 - 0.02 and hole[2] < y - y0 + h * 0.4 and y - y0 - h * 0.4 < hole[2] + hole[3]:
                    # Камни у топки укорачиваются до её края.
                    lo, hi = hole[0] - hole[1] / 2, hole[0] + hole[1] / 2
                    for p0, p1 in ((a, min(b, lo)), (max(a, hi), b)):
                        if p1 - p0 > 0.05:
                            m.box([(p0 + p1) / 2, y, -D / 2 + deep / 2], [p1 - p0 - 0.018, h - 0.016, deep], ROCKS[int(g.integers(4))], bev=0.16, kind=13)
                    continue
                e = g.uniform(-0.012, 0.012)
                pos = {"f": [c, y, -D / 2 + deep / 2 + e], "b": [c, y, D / 2 - deep / 2 + e], "l": [-W / 2 + deep / 2 + e, y, c], "r": [W / 2 - deep / 2 + e, y, c]}[side]
                m.box(pos, [w, h - 0.016, deep] if side in "fb" else [deep, h - 0.016, w], ROCKS[int(g.integers(4))], bev=0.16, kind=13)
    m.box([0, y0 + H / 2, 0], [W - deep * 0.9, H - 0.02, D - deep * 0.9], 0x5E554E, bev=0.02)
    if hole:
        m.box([hole[0], y0 + hole[2] + hole[3] / 2, -D / 2 + deep * 0.62], [hole[1], hole[3], 0.02], 0x1C1412, bev=0)
        m.box([hole[0], y0 + hole[2] + hole[3] + 0.05, -D / 2 + 0.02], [hole[1] + 0.20, 0.10, 0.14], 0xB8ADA0, bev=0.15, kind=13)
        m.box([hole[0], y0 + hole[2] - 0.02, -D / 2 - 0.05], [hole[1] + 0.14, 0.05, 0.20], 0xB8ADA0, bev=0.15, kind=13)
    return m


def ovens():
    o = {}
    IRON, IR2 = 0x3C3E42, 0x4C4F54
    m = masonry(Mesh(11), [0.80, 0.62, 0.80], (0, 0.32, 0.06, 0.34))
    m.box([0, 0.66, 0], [0.86, 0.08, 0.86], 0xB4A99C, bev=0.14, kind=13)
    o["oven_small"] = m
    m = masonry(Mesh(12), [1.10, 0.84, 0.95], (-0.12, 0.36, 0.08, 0.40))
    m.box([0, 0.875, 0], [1.16, 0.08, 1.01], 0xB4A99C, bev=0.14, kind=13)
    m.box([-0.16, 0.918, -0.08], [0.66, 0.02, 0.66], IRON, bev=0.1)
    for x, z in ((-0.30, -0.22), (0.0, -0.22), (-0.30, 0.10), (0.0, 0.10)):
        m.tube([[x, 0.925, z], [x, 0.934, z]], 0.12, 12, IR2, caps=0x5A5E64, flat=True)
    o["oven_range"] = m
    m = masonry(Mesh(13), [1.70, 1.17, 1.50], (-0.28, 0.56, 0.30, 0.46))
    m.box([0, 1.205, 0], [1.76, 0.09, 1.56], 0xB4A99C, bev=0.12, kind=13)
    m.box([-0.28, 0.14, -0.73], [0.44, 0.20, 0.06], 0x1C1412, bev=0)
    m.box([-0.10, 1.265, -0.06], [1.40, 0.05, 1.30], 0x8A6440, bev=0.3).box([-0.62, 1.31, -0.10], [0.30, 0.09, 0.60], 0xE9DFC8, bev=0.4)
    m.box([0.08, 1.295, -0.10], [1.02, 0.04, 1.0], 0x9A3E34, bev=0.35)
    o["oven_big"] = m
    m = masonry(Mesh(14), [1.15, 0.80, 1.15], (0, 0.34, 0.08, 0.44))
    for r in range(3):
        k = 1.0 - 0.13 * (r + 1)
        masonry(m, [1.15 * k, 0.21, 1.15 * k], None, 0.80 + r * 0.21, 0.21)
    m.box([0, 1.43, 0], [0.74, 0.05, 0.74], 0xB4A99C, bev=0.14, kind=13)
    for x in (-0.59, 0.59):
        m.box([x, 0.30, 0.0], [0.05, 0.12, 0.12], 0x1C1412, bev=0)
    m.box([0, 0.72, 0], [1.19, 0.05, 1.19], 0x5C6066, bev=0.1)
    o["oven_smelt"] = m
    # Колодец: круглая кладка, два столба, вал с ручкой и ведром, двускатная крыша.
    m = Mesh(15)
    W0, W1, W2 = WOOD
    for r in range(4):
        n = 13
        for q in range(n):
            a = (q + 0.5 * (r % 2)) * 2 * math.pi / n
            R = rot([0, 1, 0], -math.degrees(a))
            m.box([math.cos(a) * 0.86, 0.10 + r * 0.19, math.sin(a) * 0.86], [0.22, 0.178, 0.405], ROCKS[(q * 7 + r * 3) % 4], R=R, bev=0.18, kind=13)
    for q in range(8):
        a = q * math.pi / 4
        m.box([math.cos(a) * 0.86, 0.80, math.sin(a) * 0.86], [0.28, 0.06, 0.70], W1 if q % 2 else W0, R=rot([0, 1, 0], -math.degrees(a)), bev=0.1, kind=19)
    for x in (-0.86, 0.86):
        m.tube([[x, 0.0, 0], [x, 2.02, 0]], 0.075, 8, bark, caps=CUT, flat=True, kind=10)
    m.tube([[-0.98, 1.42, 0], [1.02, 1.42, 0]], 0.075, 9, W1, caps=CUT, flat=True)
    m.tube([[-0.16, 1.42, 0], [0.16, 1.42, 0]], 0.105, 9, 0xCDB681, flat=True, caps=0xB59A62)
    m.box([1.04, 1.32, 0], [0.05, 0.26, 0.05], W2).tube([[1.05, 1.21, 0], [1.24, 1.21, 0]], 0.028, 7, W0, caps=CUT, flat=True)
    m.tube([[0.10, 1.40, 0], [0.10, 1.02, 0]], 0.014, 5, 0xCDB681)
    coop(m, [(0, 0.122), (0.13, 0.140), (0.26, 0.158)], 11, 0.018, (0.06, 0.20), at=[0.10, 0.74, 0])
    pond(m, [0, 0.42, 0], 0.76, 24, WATER, 27)
    for sz in (-1, 1):
        R = rot([1, 0, 0], 38 * sz)
        for q in range(7):
            m.box([-0.93 + q * 0.31, 2.22, sz * 0.40], [0.295, 0.05, 1.02], WOOD[(q * 2 + (sz > 0)) % 3], R=R, bev=0.1, kind=19)
    m.tube([[-1.02, 2.50, 0], [1.02, 2.50, 0]], 0.06, 8, bark, caps=CUT, flat=True, kind=10)
    o["well"] = m
    return o


def camp():
    """Козелки и ветки для шалаша, приведённые к кубу."""
    o = {}
    S = [1.0, 1.1, 0.14]
    m = Mesh(3)
    for s in (-1, 1):
        m.tube([[s * 0.48, -0.55, 0.018 * s], [s * 0.20, -0.02, 0.022 * s], [-s * 0.13, 0.55, 0.018 * s]], [0.042, 0.038, 0.030], 7, bark, caps=CUT, flat=True, kind=10)
        m.tube([[s * 0.32, -0.25, 0.0], [s * 0.42, -0.10, 0.0]], [0.020, 0.012], 5, bark, caps=CUT, flat=True, kind=10)
    for q in range(4):
        m.tube([[-0.055, 0.33 + q * 0.016, 0], [0.055, 0.35 + q * 0.016, 0]], 0.050, 7, 0xC9B07A, flat=True, sq=1.1)
    o["p_trestle"] = unit_of(m, S)
    for name, kind, cols in (("p_bough", 1, (0x6F9A34, 0x86AC3A, 0x5E8A30)), ("p_bough_fir", 2, (0x2F7A5C, 0x3C8A66, 0x276A50))):
        S = [0.95, 0.12, 1.0]
        m = Mesh(7)
        g = m.rng
        m.tube([[0, 0, -0.46], [0.02, 0.01, 0.1], [0, 0, 0.42]], [0.020, 0.016, 0.006], 5, bark, caps=CUT, flat=True)
        for layer in range(2):
            for q in range(6):
                for s in (-1, 1):
                    z = -0.40 + q * 0.15 + layer * 0.06
                    L = (0.50 - 0.035 * q) * (0.92 + 0.12 * g.uniform())
                    x1, z1 = s * L, z + 0.20 + 0.05 * q
                    y = 0.035 + 0.022 * layer - 0.004 * q
                    w = 0.115 if kind == 1 else 0.085
                    a, b = np.array([s * 0.01, y, z]), np.array([x1, y - 0.045, z1])
                    d = (b - a) / np.linalg.norm(b - a)
                    n = np.cross(d, [0, 1, 0])
                    mid = a + (b - a) * 0.55
                    P = [a, mid + n * w, b, mid - n * w, mid + np.array([0, 0.030, 0]), mid - np.array([0, 0.028, 0])]
                    c = hx(cols[(q + layer + (s > 0)) % 3]) * (1.06 if layer else 0.94)
                    F = [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4], [1, 0, 5], [2, 1, 5], [3, 2, 5], [0, 3, 5]]
                    if np.cross(P[1] - P[0], P[4] - P[0])[1] < 0:
                        F = [f[::-1] for f in F]
                    m.add(P, F, c, flat=False, kind=kind, sway=0.0)
        P = np.concatenate(m.P)
        o[name] = unit_of(m, S)
    return o


def parts():
    """Детали построек, приведённые к кубу 1x1x1."""
    PE = (WOOD[0], WOOD[1], WOOD[2])
    o = {"p_log": log_mesh(BARK), "p_log1": log_mesh(BARK, lod=1), "p_peeled": log_mesh(PE, peeled=True), "p_peeled1": log_mesh(PE, peeled=True, lod=1), "p_birch": log_mesh((0xE6DFD2, 0xF2EDE2, 0xD8D0C2))}
    grained(o["p_birch"], 20)
    o["p_beam"] = slab([2.0, 0.2, 0.2], WOOD[1])
    o["p_plank"], o["p_plank2"] = slab([2.0, 0.05, 0.25], WOOD[1], 2), slab([2.0, 0.05, 0.25], WOOD[0], 5)
    o["p_plank_dark"] = slab([2.0, 0.05, 0.25], 0x7A5638, 5)
    o["p_stick"] = Mesh(1).tube([[-0.5, 0, 0], [0, 0.03, 0.02], [0.5, 0, 0]], 0.5, 6, bark, caps=CUT, flat=True)
    o["p_bamboo"] = Mesh(1).tube([[-0.5 + i / 8, 0, 0] for i in range(9)], [0.5 if i % 2 else 0.44 for i in range(9)], 8, lambda k, i: hx(0xB9A45A) if i % 2 else hx(0xC9B66C), caps=0xE0D090)
    for v in range(3):
        m = Mesh(v).rock([0, 0, 0], [0.62, 0.62, 0.62], (0x8F877D, 0x9A9288, 0x847C73)[v], k=2, cuts=0, seed=v + 21)
        for P in m.P:
            P[:] = np.clip(P * 1.28 + 0.03 * np.sin(P * 9 + v), -0.5, 0.5)
        P, _, C, _, F = m.arrays()
        o[f"p_stone{v}"] = Mesh(1).add(P, F, C, flat=True, kind=13)
    o["p_block"] = grained(slab([0.5, 0.3, 0.3], 0xA59D92, bev=0.07), 13)
    o["p_brick"], o["p_brick2"] = slab([0.4, 0.2, 0.2], 0xB5583A, 1, 0.05), slab([0.4, 0.2, 0.2], 0xA34C32, 2, 0.05)
    o["p_adobe"] = slab([0.4, 0.2, 0.2], 0xC79A64, 1, 0.10)
    o["p_ice"] = slab([0.5, 0.3, 0.3], 0xC6E2EE, bev=0.08)
    m = Mesh(4)
    g = m.rng
    m.box([0, 0, 0], [1, 0.8, 1], 0xC9A24C, bev=0.1)
    for q in range(60):
        x, y = g.uniform(-0.48, 0.48), g.uniform(0.36, 0.5)
        a = g.uniform(-0.2, 0.2)
        m.add([[x - 0.015, y, -0.5], [x + 0.015, y, -0.5], [x + a * 0.2, y - 0.02, g.uniform(0.1, 0.56)]], [[0, 2, 1]], hx((0xE6C878, 0xD9B45A, 0xB48E3E)[q % 3]), np.tile([0, 1.0, 0], (3, 1)))
    o["p_thatch"] = m
    m = Mesh(5)
    for j in range(3):
        for i in range(4):
            x, z = -0.375 + i * 0.25, -0.33 + j * 0.33
            m.tube([[x, 0.30 - j * 0.12, z - 0.17], [x, 0.22 - j * 0.12, z + 0.19]], 0.128, 8, (0xB4553A, 0xC4623F, 0xA34A32)[(i + j) % 3], caps=0x8A3A26, sq=1.6)
    m.box([0, -0.25, 0], [1, 0.4, 1], 0x8A4630, bev=0.05)
    o["p_tiles"] = m
    m = Mesh(3)
    for i in range(6):
        for j in range(2):
            m.box([-0.417 + i * 0.167, 0.12 - j * 0.24, -0.24 + j * 0.48], [0.155, 0.35, 0.56], WOOD[(i + j) % 3], bev=0.06)
    o["p_shingle"] = m
    o["p_cloth"] = slab([1, 0.03, 1], 0xEFE5CC, bev=0.3)
    o["p_metal"] = slab([1, 0.04, 1], 0x8A8F95, bev=0.3)
    o["p_glass"] = slab([1, 1, 0.03], 0xB9DDE4, bev=0.1)
    return {k: v.bake(12, 0.3, 0.35) for k, v in o.items()}


# Чем покрыт предмет: 22 холст и верёвка, 23 глина, 24 кожа, тесто, плоды. Дерево узнаём по цвету.
CLOTHY = "rope thread cloth rag bandage shirt sack seeds wool cotton line ropeladder bale sandbag hat p_cloth f_rug f_hammock f_bedroll f_bed fiber flax"
CLAYEY = "clay bowl bowl_raw pot pot_raw soup stew porridge tea_cup milk jam water_bowl lamp f_vase p_brick p_adobe p_tiles brick_raw tile_raw brick adobe tile tiles"
SOFT = "leather hide waterskin boots coat_leather coat_fur hat_fur saddle bread dough cheese potato pumpkin melon orange coconut apple mushroom cabbage meat poultry fat wax book book_red sap f_beehive pie meat_pie"
OF = {k: n for n, line in ((22, CLOTHY), (23, CLAYEY), (24, SOFT)) for k in line.split()}


def dress(o):
    """У предмета без рисунка появляется свой: по названию или, для дерева, по цвету и длинной стороне детали."""
    wood = np.array([hx(c) for c in (*WOOD, *BARK, 0xD09A5E, 0xC08A50)])
    for k, m in o.items():
        own = OF.get(k, next((n for key, n in OF.items() if len(key) > 3 and k.startswith(key + "_")), 0))
        for P, C, U in zip(m.P, m.C, m.U):
            if U[:, 0].any() or not len(P):
                continue
            near = np.abs(C[:, None] - wood[None]).max(2).min(1)
            if (own == 0 or k.startswith("f_")) and np.median(near) < 0.035:
                U[:, 0] = (12, 25, 19)[int(np.argmax(np.ptp(P, axis=0)))] if np.ptp(P, axis=0).max() < 0.9 else (12, 18, 19)[int(np.argmax(np.ptp(P, axis=0)))]
            elif own and not (own == 23 and C.mean() > 0.80):
                U[:, 0] = own
    return o


def build():
    return dress({**items(), **{f"f_{k}": v for k, v in {**furniture(), **ovens()}.items()}, **parts(), **camp(), "sandbag": sandbag()})
