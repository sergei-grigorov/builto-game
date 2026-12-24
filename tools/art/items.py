"""Предметы, инструменты, детали построек, мебель, машины."""

import math

import numpy as np
from scipy.spatial import ConvexHull

from rig import turn
from sdf import Shape
from lib import TIMBER, Mesh, hx, ico, n3, rot, ss

WOOD = (0xC98A4B, 0xD9A062, 0xA9683A)
BARK = (0xB0713F, 0xB87846, 0xA3683A)
CUT = 0xECC68C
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


def sheen(N, c):
    """Металл и глазурь: ровная краска и мягкий широкий блик сверху-спереди. Лежит в цвете вершин, на точку ничего не стоит."""
    d = np.array([-0.45, 0.78, 0.43])
    k = np.clip(np.asarray(N, float) @ d, 0, 1)[:, None]
    c = np.asarray(c, float)
    return np.clip(c * (0.92 + 0.10 * k) + (1 - c) * (0.42 * k ** 6), 0, 1)


def steel(q, m, tris, res, c, lines=()):
    """Железо: пухлое, гладкое, с мягким бликом. lines - дополнительные заливки: (функция от точек, цвет там, где она больше нуля)."""
    t = Mesh(1)
    V, F, N = q.mesh(t, tris, res)
    V, N = np.asarray(V, float), np.asarray(N, float)
    for f, _ in lines:
        V, N, F = split(V, N, F, f(V))
    who = np.zeros(len(F), int)
    for i, (f, _) in enumerate(lines):
        # Знак берём по вершинам: средняя точка у кривой границы может соврать.
        v = f(V)[F]
        who[v[np.arange(len(F)), np.abs(v).argmax(1)] > 0] = i + 1
    for i, col in enumerate([c, *[x for _, x in lines]]):
        G = F[who == i]
        if len(G):
            u, w = np.unique(G, return_inverse=True)
            M = N[u] / (np.linalg.norm(N[u], axis=1, keepdims=True) + 1e-12)
            m.add(V[u], w.reshape(-1, 3), sheen(M, col), M)
            if hasattr(m, "dark"):
                m.dark(len(m.P) - 1, 0.80)


METAL = {"stone": 0xB4AFA6, "copper": 0xE28A50, "bronze": 0xDDAC48, "iron": 0xA2AEBC, "steel": 0xCDDAE6}
DARK = 0x4A3526


def wood(k, i):
    return hx(WOOD[(k * 7 + i) % 3])


def bark(k, i):
    return hx(BARK[(k * 5 + i * 3) % 2]) * (0.86 if k % 2 else 1)


def handle(m, a, b, r=0.021, n=8, col=wood):
    a, b = np.asarray(a, float), np.asarray(b, float)
    m.tube([a, a + (b - a) * 0.33 + [0.004, 0, 0], a + (b - a) * 0.7, b], [r * 1.1, r, r * 0.95, r], n, col, caps=CUT, flat=True)


def lash(m, c, ax, r, w=0.05, turns=5):
    """Обвязка верёвкой: витков меньше, зато толстые."""
    turns = max(2, turns * 3 // 4)
    c, ax = np.asarray(c, float), np.asarray(ax, float)
    _ = [m.tube([c + ax * (w * (q / (turns - 1) - 0.5)) + rot(ax, a) @ (np.array([1, 0, 0]) if abs(ax[0]) < 0.9 else np.array([0, 1, 0])) * r for a in range(0, 361, 45)], 0.0062, 5, ROPE[q % 2]) for q in range(turns)]


def tool(kind, metal):
    """Рукоять вдоль y, хват у нуля, рабочая часть сверху; лезвие смотрит в -z. Железо пухлое, со светлой кромкой, закрашено ровно."""
    m = Plump(3)
    c = hx(METAL[metal])
    lt = np.clip(c * 1.06 + 0.10, 0, 1)  # заточка светлее
    dk = c * 0.84
    st = metal == "stone"
    L = {"axe": 0.34, "pick": 0.38, "shovel": 0.46, "hoe": 0.52, "hammer": 0.30, "knife": 0.04, "saw": 0.05, "spear": 0.9, "sickle": 0.10}[kind]
    long = {"axe": 0.30, "shovel": 0.34, "pick": 0.30, "hoe": 0.34, "hammer": 0.13, "spear": 0.62}.get(kind, 0.14)
    if kind not in ("knife", "saw", "sickle"):
        r = 0.0205 if kind != "spear" else 0.0175
        m.tube([[0, -long, 0], [0, -long * 0.4, 0], [0, L * 0.5, 0], [0, L - 0.005, 0], [0, L, 0]], [r * 1.10, r * 1.04, r, r * 0.95, r * 0.7], 9, 0xC98A4B, caps=0xECC68C)
        m.tube([[0, -long - 0.010, 0], [0, -long + 0.002, 0], [0, -long + 0.022, 0], [0, -long + 0.036, 0]], [r * 1.05, r * 1.34, r * 1.30, r * 1.0], 9, 0xB0713F, caps=0xB0713F)

    def rope(y, n=3, r=0.0250):
        for i in range(n):
            t = turn("z", 8 if i % 2 else -7)
            a = np.linspace(0, 2 * np.pi, 13)
            m.tube((np.stack([np.cos(a) * r, a * 0, np.sin(a) * r], 1) @ t.T) + [0, y + i * 0.0165, 0], 0.0098, 6, 0xE9D6A4 if i % 2 else 0xD2BC86)

    q = Shape(0.026)
    if kind == "axe":
        y = L - 0.055
        q.box([0, y, 0.004], [0.031, 0.038, 0.041], 0.018, c).box([0, y, -0.045], [0.0205, 0.036, 0.035], 0.017, c).ell([0, y - 0.006, -0.098], [0.0185, 0.088, 0.050], c)
        steel(q, m, 700, 0.0070, c, [(lambda P: -0.114 - P[:, 2] + 1.2 * (P[:, 1] - y) ** 2, lt)])
        rope(y - 0.085)
    elif kind == "pick":
        y = L - 0.035
        q.box([0, y, 0], [0.034, 0.034, 0.044], 0.018, c)
        for s in (-1, 1):
            P = [[0, y + 0.002, s * 0.03], [0, y + 0.004, s * 0.10], [0, y - 0.022, s * 0.165], [0, y - 0.062, s * 0.215]]
            for a, b, r0, r1 in zip(P, P[1:], (0.031, 0.028, 0.022), (0.028, 0.022, 0.010)):
                q.cap(a, b, r0, r1, c)
        steel(q, m, 700, 0.0080, c, [(lambda P: np.abs(P[:, 2]) - 0.180, lt)])
        rope(y - 0.080)
    elif kind == "shovel":
        y = L
        q.box([0, y + 0.075, 0.004], [0.084, 0.085, 0.0125], 0.012, c, 0.0).ell([0, y + 0.140, 0.0], [0.082, 0.094, 0.0145], c, 0.02)
        q.cap([0, y - 0.07, 0], [0, y + 0.03, -0.004], 0.028, 0.021, dk, 0.014).cap([0, y + 0.02, -0.012], [0, y + 0.13, -0.006], 0.013, 0.008, dk, 0.014)
        steel(q, m, 900, 0.0070, c, [(lambda P: P[:, 1] - y - 0.190, lt)])
        rope(y - 0.115)
    elif kind == "hoe":
        y = L - 0.02
        q.cap([0, y, 0.03], [0, y, -0.035], 0.030, 0.025, dk).box([0, y - 0.030, -0.085], [0.082, 0.015, 0.056], 0.013, c, 0.02, turn("x", -32))
        steel(q, m, 560, 0.0080, c, [(lambda P: -0.114 - P[:, 2], lt)])
        rope(y - 0.078)
    elif kind == "hammer":
        y = L - 0.03
        q.box([0, y, 0], [0.036, 0.036, 0.048], 0.018, c).box([0, y, -0.054], [0.046, 0.046, 0.023], 0.019, lt, 0.012).box([0, y, 0.056], [0.040, 0.040, 0.018], 0.016, dk, 0.012)
        steel(q, m, 480, 0.0080, c)
        rope(y - 0.080)
    elif kind == "knife":
        m.tube([[0, -0.105, 0], [0, -0.09, 0], [0, 0.0, 0], [0, 0.018, 0]], [0.017, 0.0225, 0.0195, 0.0200], 9, 0xC98A4B, caps=0xB0713F)
        q.box([0, 0.024, 0], [0.018, 0.013, 0.032], 0.011, dk).ell([0, 0.115, 0.004], [0.0115, 0.102, 0.028], c, 0.008)
        steel(q, m, 420, 0.0055, c, [(lambda P: np.minimum(-0.008 - P[:, 2], P[:, 1] - 0.038), lt)])
    elif kind == "saw":
        q.box([0, -0.03, 0], [0.021, 0.070, 0.032], 0.019, 0xC98A4B)
        q.mesh(m, 150, 0.008)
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
        # Полотно с мягкими краями: нормали к кромке отгибаются наружу.
        for x, G, col in ((-0.003, F, c), (0.008, F[:, ::-1], lt)):
            Q = P + [x, 0, 0]
            Q[1::2, 2] -= 0.004
            M = np.array([[-1.0 if x < 0 else 1.0, 0, 0.8 if i % 2 == 0 else -0.8] for i in range(len(P))])
            m.add(Q, G, sheen(M / np.linalg.norm(M, axis=1, keepdims=True), col), M)
        m.tube([[0.0015, 0.03, 0.048], [0.0015, 0.49, 0.028]], 0.0085, 6, dk, caps=dk)
    elif kind == "spear":
        q.ell([0, L + 0.075, 0], [0.034, 0.108, 0.0170], c).cap([0, L - 0.03, 0], [0, L + 0.02, 0], 0.022, 0.019, dk)
        steel(q, m, 460, 0.0065, c, [(lambda P: np.minimum(np.abs(P[:, 0]) - 0.016, P[:, 1] - L - 0.02), lt)])
        rope(L - 0.065)
    elif kind == "sickle":
        m.tube([[0, -0.12, 0], [0, -0.04, 0], [0, 0.03, 0]], [0.024, 0.020, 0.021], 9, 0xC98A4B, caps=0xB0713F)
        P = [[0, 0.03 + 0.17 * math.sin(a), 0.11 * (math.cos(a) - 1) * 1.1 + 0.02] for a in np.linspace(0, 2.7, 9)]
        m.tube(P, [0.017, 0.021, 0.022, 0.022, 0.021, 0.019, 0.016, 0.011, 0.004], 8, [c, c, lt, lt, lt, lt, lt, lt, lt], sq=0.50)
    return m


def disc(m, y, r, col, n=12, h=0.012, c=(0, 0)):
    m.tube([[c[0], y, c[1]], [c[0], y + h * 0.35, c[1]], [c[0], y + h * 0.65, c[1]], [c[0], y + h, c[1]]], [r * 0.90, r, r, r * 0.90], n, col, caps=np.clip(hx(col) * 1.06, 0, 1))


def lathe(m, prof, n, kind=0):
    """Тело вращения одной сеткой: prof - (y, r, цвет) от середины дна наружу, через край и внутрь. Нормали гладкие."""
    th = np.arange(n) * 2 * np.pi / n
    V = np.concatenate([np.stack([np.cos(th) * r, np.full(n, y), -np.sin(th) * r], 1) for y, r, _ in prof])
    C = np.concatenate([np.tile(hx(c), (n, 1)) for _, _, c in prof])
    F = []
    for i in range(len(prof) - 1):
        for q in range(n):
            a, b = i * n + q, i * n + (q + 1) % n
            if prof[i + 1][1] > 0.0015:
                F.append([a, b + n, a + n])
            if prof[i][1] > 0.0015:
                F.append([a, b, b + n])
    return m.add(V, F, C, kind=kind)


def vessel(prof, col, n=14, rim=None, inner=0.86, fill=None, fill_y=0.88):
    """Посуда вращением: prof - (y, r). Стенка, пухлый ободок и нутро - одно тело."""
    m = Plump(2)
    c = 0x5A4A3A if callable(col) else col
    c1 = rim or c
    ci = hx(c) * inner if isinstance(inner, float) else inner
    y0, y1, r1 = prof[0][0], *prof[-1]
    out = [(y0, 0.0, c), (y0, prof[0][1] * 0.94, c)] + [(y + (0.003 if i == 0 else 0), r, c) for i, (y, r) in enumerate(prof[:-1])]
    edge = [(y1 - 0.004, r1 * 0.99, c1), (y1 + 0.004, r1 * 1.04, c1), (y1 + 0.009, r1 * 0.97, c1), (y1 - 0.002, r1 * 0.90, c1)]
    inn = [(y + 0.012, min(r * 0.88, 0.88 * float(np.interp(y + 0.012, [p[0] for p in prof], [p[1] for p in prof]))), ci) for y, r in reversed(prof[:-1])] + [(y0 + 0.012, 0.0, ci)]
    lathe(m, out + edge + inn, n)
    if fill is not None:
        y = y0 + (y1 - y0) * fill_y
        r = np.interp(y, [p[0] for p in prof], [p[1] for p in prof]) * 0.92
        f = np.clip(hx(fill) * 1.18 + 0.03, 0, 1)
        lathe(m, [(y - 0.006, r, f), (y - 0.001, r * 0.82, f), (y, 0.0, f)], n)
    return m


def bottle(prof, col, fill, level):
    """Стеклянная склянка: до уровня level сквозь стекло видно, что налито."""
    m = vessel(prof, col)
    for P, C in zip(m.P, m.C):
        C[:] = C + (np.clip(hx(fill) * 1.1, 0, 1) - C) * 0.80 * ss(level + 0.004, level - 0.004, P[:, 1])[:, None]
    return m


def coop(m, prof, n=12, thick=0.03, hoops=(), at=(0, 0, 0), fill=None, fill_y=0.8, big=False):
    """Бочка или ведро из клёпок: у каждой свой тон, между ними щель, стянуто обручами из лозы. prof - (y, r)."""
    at = np.asarray(at, float)
    for q in range(n):
        a0, a1 = (q + 0.02) * 2 * math.pi / n, (q + 0.98) * 2 * math.pi / n
        am = (a0 + a1) / 2
        col = np.array(hx((0xD09A5E, 0xBE8450, 0xDDAE6E, 0xC68F54)[(q * 7) % 4]))
        kd = 18 if big else 25
        # Клёпка пухлая: нормали у краёв отогнуты вбок, поэтому свет скругляет её без лишних граней.
        for rr, d, k in ((0.0, 1.0, 1.0), (-thick, -1.0, 0.72)):
            V, N = [], []
            for i, (y, r) in enumerate(prof):
                up = -0.35 if i == 0 else 0.45 if i == len(prof) - 1 else 0.0
                for a, e in ((a0, -0.75), (a1, 0.75)):
                    V.append(at + [math.cos(a) * (r + rr), y, math.sin(a) * (r + rr)])
                    N.append([d * math.cos(am) - math.sin(am) * e, up, d * math.sin(am) + math.cos(am) * e])
            F = []
            for i in range(len(prof) - 1):
                b = i * 2
                F += [[b, b + 2, b + 3], [b, b + 3, b + 1]] if d > 0 else [[b, b + 3, b + 2], [b, b + 1, b + 3]]
            m.add(V, F, col * k, N, kind=kd)
        y, r = prof[-1]
        V = [at + [math.cos(a) * x, y, math.sin(a) * x] for x in (r, r - thick) for a in (a0, a1)]
        N = [[math.cos(a) * d, 1.3, math.sin(a) * d] for d in (0.8, -0.8) for a in (a0, a1)]
        m.add(V, [[0, 2, 3], [0, 3, 1]], np.clip(col * 1.10, 0, 1), N, kind=kd)
    y0, r0 = prof[0]
    m.tube([at + [0, y0, 0], at + [0, y0 + thick * 0.8, 0]], r0 - thick * 0.3, n, 0xA06C3E, caps=(0x8A5A34, 0xA06C3E), kind=25, flat=True)
    # Чтобы сквозь щели не было видно насквозь: тонкая тёмная стенка за клёпками.
    m.tube([at + [0, y, 0] for y, _ in prof[:-1]] + [at + [0, prof[-1][0] - thick * 0.6, 0]], [r - thick * 0.5 for _, r in prof], n, 0x6E4628)
    m.tube([at + [0, y, 0] for y, _ in prof[:-1]] + [at + [0, prof[-1][0] - thick * 0.6, 0]], [r - thick * 0.6 for _, r in prof], n, 0x5C3A22, inside=True)
    for y in hoops:
        r = float(np.interp(y, [p[0] for p in prof], [p[1] for p in prof]))
        w = 0.35 * thick + 0.004
        m.tube([at + [0, y + k * w, 0] for k in (-1.9, -1.1, 1.1, 1.9)], [r, r + thick * 0.46, r + thick * 0.46, r], n + 4, 0x9A6A3A)
        m.box(at + [0, y, r + thick * 0.42], [w * 3.6, w * 4.8, thick * 0.6], 0xDCC08A, bev=0.3)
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
    m = Plump(seed).rock([0, s[1], 0], s, col, k=k, cuts=cuts, seed=seed)
    if spots is not None:
        # Вкрапления: гладкие камешки наполовину торчат из породы.
        spots = spots if isinstance(spots, (list, tuple)) else (spots,)
        for q in range(3):
            a, h = q * 2.2 + 0.5, -0.10 + q * 0.38
            r = math.sqrt(max(0.05, 1 - h * h)) * 0.86
            e = 0.50 - 0.05 * (q % 2)
            m.rock([math.cos(a) * r * s[0], s[1] * (1 + h * 0.86), math.sin(a) * r * s[2]], np.array(s) * e, spots[q % len(spots)], k=1, cuts=4, seed=q, gloss=True)
    return m


def pile(col, r=0.20, h=0.15, bits=16, seed=1, bit=None):
    """Горка: округлый холмик и крупные зёрна по бокам."""
    m = Plump(seed)
    m.tube([[0, 0, 0], [0, h * 0.30, 0], [0, h * 0.66, 0], [0, h * 0.90, 0], [0, h, 0]], [r * 1.02, r * 0.95, r * 0.66, r * 0.34, 0.001], 12, lambda k, i: hx(col) * (0.95 + 0.05 * i / 2), ridge=0.03)
    g = m.rng
    for _ in range(bits // 2):
        a, d = g.uniform(0, 6.28), g.uniform(0.25, 1.08)
        e = g.uniform(0.022, 0.040)
        m.rock([math.cos(a) * r * d, max(0.012, h * (1 - d * d)) - 0.002, math.sin(a) * r * d], [e * 1.2, e * 0.8, e], bit or col, k=0, cuts=0)
    return m


def ingot(col):
    m = Plump(1)
    m.hull([[sx * (0.090 if y == 0 else 0.072), y, sz * (0.047 if y == 0 else 0.032)] for sx in (-1, 1) for sz in (-1, 1) for y in (0, 0.052)], col, r=0.015, gloss=True)
    return m


def meat(col, fat=0xF0DCC4, bone=False):
    m = Plump(4)
    m.ball([0, 0.038, 0], [0.12, 0.040, 0.085], col, k=2, bump=0.16, f=1.6)
    m.ball([0.035, 0.040, -0.01], [0.085, 0.034, 0.055], np.clip(hx(col) * 1.14, 0, 1), k=2, bump=0.12)
    m.tube([[math.cos(a) * 0.117, 0.036, math.sin(a) * 0.084] for a in np.linspace(-1.2, 1.8, 9)], [0.006, 0.015, 0.019, 0.020, 0.020, 0.020, 0.019, 0.015, 0.006], 7, fat)
    if bone:
        m.tube([[-0.10, 0.04, 0], [-0.21, 0.055, 0.01]], 0.018, 7, 0xF4EAD6)
        m.ball([-0.222, 0.056, 0.026], 0.025, 0xF4EAD6, k=1)
        m.ball([-0.222, 0.058, -0.008], 0.025, 0xF4EAD6, k=1)
    return m


def fish_mesh(back, belly, fin, s=1.0, tall=1.0, long=1.0):
    """Рыба головой в -z."""
    m = Plump(5)
    prof = [(-0.166, 0.004), (-0.155, 0.022), (-0.12, 0.040), (-0.05, 0.054), (0.02, 0.052), (0.08, 0.034), (0.13, 0.017), (0.16, 0.013)]
    b, c = hx(back), hx(belly)
    m.tube([[0, 0, z * long] for z, _ in prof], [r for _, r in prof], 10, lambda k, i: b + (c - b) * ss(0.2, 0.9, 0.5 - 0.5 * math.sin(k * 0.628 + 1.57 * (1 if True else 0))), sq=1.0)
    P, N, C, U, F = m.arrays()
    P[:, 0] *= 0.64
    P[:, 1] *= 1.15 * tall
    C[:] = b + (c - b) * ss(0.012, -0.022, P[:, 1])[:, None]
    m = Plump(5).add(P, F, C)
    f = hx(fin)
    for q in ([[0, 0.0, 0.15 * long], [0, 0.065 * tall, 0.23 * long], [0, 0.0, 0.195 * long], [0, -0.065 * tall, 0.23 * long]],):
        m.add(q, [[0, 1, 2], [0, 2, 3], [2, 1, 0], [3, 2, 0]], f, np.tile([1.0, 0.2, 0], (4, 1)), kind=0, sway=1)
    m.add([[0, 0.05 * tall, -0.03 * long], [0, 0.095 * tall, 0.03 * long], [0, 0.04 * tall, 0.07 * long]], [[0, 1, 2], [2, 1, 0]], f, np.tile([1.0, 0.2, 0], (3, 1)))
    for s_ in (-1, 1):
        m.add([[s_ * 0.022, -0.008, -0.055 * long], [s_ * 0.06, -0.035, -0.01], [s_ * 0.022, -0.02, -0.02]], [[0, 1, 2], [2, 1, 0]], f, np.tile([0, 1.0, 0], (3, 1)))
        m.ball([s_ * 0.018, 0.013, -0.118 * long], 0.0135, 0xFBF7EC, k=1)
        m.ball([s_ * 0.026, 0.013, -0.121 * long], 0.0080, 0x1F1A1A, k=1)
    out = Plump(5)
    out.put(m, s=s)
    return out


def book(col, open_=False):
    m = Plump(1)
    m.box([0, 0.022, 0], [0.15, 0.036, 0.20], 0xEFE3C4, bev=0.05)
    for y in (0.002, 0.042):
        m.box([0.003, y, 0], [0.165, 0.007, 0.215], col, bev=0.2)
    m.box([-0.078, 0.022, 0], [0.010, 0.046, 0.215], np.array(hx(col)) * 0.85, bev=0.2)
    m.box([0.02, 0.046, 0], [0.07, 0.002, 0.09], 0xD9B45A)
    return m


def gear(col, r=0.07, t=0.026, teeth=8):
    """Шестерня: зубья и кромки со снятой фаской, свет скругляет их сам."""
    m = Plump(1)
    n = teeth * 4
    a = 2 * np.pi * np.arange(n) / n
    d = np.stack([np.cos(a), 0 * a, np.sin(a)], 1)
    R = np.where(np.arange(n) % 4 < 2, 1.0, 0.76) * r
    e = t * 0.24
    V, N = [], []
    for y, k, up in ((0, 0.90, -1.0), (e, 1.0, -0.35), (t - e, 1.0, 0.35), (t, 0.90, 1.0)):
        V.append(d * (R * k)[:, None] + [0, y, 0]), N.append(d * (1 - abs(up) * 0.75) + [0, up, 0])
    V.append([[0, 0, 0], [0, t, 0]]), N.append([[0, -1, 0], [0, 1, 0]])
    F = []
    for i in range(n):
        q = (i + 1) % n
        F += [[k * n + i, k * n + n + i, k * n + n + q] for k in range(3)] + [[k * n + i, k * n + n + q, k * n + q] for k in range(3)]
        F += [[3 * n + i, 4 * n + 1, 3 * n + q], [i, q, 4 * n]]
    V, N = np.concatenate(V), np.concatenate(N).astype(float)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    m.add(V, F, sheen(N, hx(col)), N)
    m.tube([[0, -0.008, 0], [0, t + 0.008, 0]], r * 0.30, 9, np.clip(hx(col) * 1.12, 0, 1), caps=DARK)
    return m


def lantern(lit=True):
    m = Plump(1)
    br = 0xB98A3E
    m.tube([[0, 0, 0], [0, 0.010, 0], [0, 0.024, 0], [0, 0.034, 0]], [0.058, 0.070, 0.070, 0.050], 9, br, caps=br)
    m.tube([[0, 0.152, 0], [0, 0.160, 0], [0, 0.176, 0], [0, 0.204, 0], [0, 0.216, 0]], [0.050, 0.066, 0.062, 0.030, 0.014], 9, br, caps=br)
    for q in range(4):
        a = q * 1.571 + 0.78
        c, s = math.cos(a), math.sin(a)
        m.tube([[c * 0.056, 0.028, s * 0.056], [c * 0.064, 0.092, s * 0.064], [c * 0.056, 0.158, s * 0.056]], 0.0078, 4, 0x8F6A32)
    m.tube([[0, 0.030, 0], [0, 0.055, 0], [0, 0.090, 0], [0, 0.130, 0], [0, 0.156, 0]], [0.030, 0.046, 0.050, 0.042, 0.026], 8, 0xFFE0A0 if lit else 0xC9D8D8, kind=5 if lit else 0)
    m.tube([[0.044 * math.cos(a), 0.206 + 0.054 * math.sin(a), 0] for a in np.linspace(0, math.pi, 6)], 0.0070, 5, 0x8F6A32)
    return m


def torch():
    m = Plump(1)
    handle(m, [0, -0.18, 0], [0, 0.24, 0], 0.021)
    m.tube([[0, 0.20, 0], [0, 0.225, 0], [0, 0.27, 0], [0, 0.315, 0], [0, 0.345, 0]], [0.026, 0.043, 0.047, 0.041, 0.022], 8, 0x6B4A33, caps=0x3A2A20)
    lash(m, [0, 0.235, 0], [0, 1, 0], 0.046, 0.020, 2)
    return m


HOT, GLOW, HEART = 0xFF9A2E, 0xFFBE45, 0xFFF0A8


def tongue(m, x, z, h, w, col, tip=(0.0, 0.0), y=0.0, n=9):
    """Язычок пламени: пухлая капля, у макушки сходится в мягкий кончик и чуть клонится."""
    q = np.array([(0.0, 0.0), (0.60, 0.02), (0.95, 0.13), (1.0, 0.27), (0.80, 0.49), (0.48, 0.71), (0.25, 0.88), (0.13, 0.97), (0.0, 1.0)])
    i = len(m.P)
    m.turned([0, 0, 0], np.c_[q[:, 0] * w, q[:, 1] * h], col, n, 5)
    P = m.P[i]
    k = (P[:, 1] / h) ** 2
    m.P[i] = np.c_[P[:, 0] + x + tip[0] * k, P[:, 1] + y, P[:, 2] + z + tip[1] * k]
    return m


def flame(rows, seed=1, s=1.0):
    """Пламя: пучок отдельных пухлых язычков разной высоты. rows - (сколько, радиус круга, высота, толщина, цвет)."""
    g = np.random.default_rng(seed)
    m = Kit(seed)
    for k, (count, r, h, w, col) in enumerate(rows):
        for i in range(count):
            a = (i + g.uniform(-0.15, 0.15)) * 2 * np.pi / count + k * 0.7
            c, d = math.cos(a), math.sin(a)
            hh = h * g.uniform(0.82, 1.14) if count > 1 else h
            out = g.uniform(0.01, 0.05) * h / 0.5
            tongue(m, c * r, d * r, hh, w * g.uniform(0.92, 1.08), col, (c * out - d * out * 0.6, d * out + c * out * 0.6), 0.0, 9 if hh > 0.3 else 8)
    top = max(P[:, 1].max() for P in m.P)
    for P, U in zip(m.P, m.U):
        P *= s
        U[:, 1] = np.clip(P[:, 1] / s / top * 1.08, 0, 1.2)
    return m


def arrow(col=0xB4BEC8):
    m = Plump(1)
    m.tube([[0, 0, 0.36], [0, 0, -0.36]], 0.0085, 6, WOOD[1])
    m.hull([[0, 0, -0.455], [0.024, 0, -0.372], [-0.024, 0, -0.372], [0, 0.011, -0.355], [0, -0.011, -0.355]], col, r=0.004, gloss=True)
    for q in range(3):
        d = rot([0, 0, 1], q * 120) @ np.array([0, 1.0, 0])
        a = [d * 0.006 + [0, 0, 0.24], d * 0.036 + [0, 0, 0.30], d * 0.038 + [0, 0, 0.355], d * 0.006 + [0, 0, 0.345]]
        m.add(a, [[0, 1, 2], [0, 2, 3], [2, 1, 0], [3, 2, 0]], hx((0xF4EAD6, 0xD95F43)[q % 2]), np.tile(d, (4, 1)))
    return m


def bow():
    m = Plump(1)
    P = [[0, y, 0.10 * math.cos(y / 0.62 * 1.25) - 0.10 - (0.03 if abs(y) > 0.55 else 0)] for y in np.linspace(-0.62, 0.62, 13)]
    m.tube([[p[0], p[1], -p[2] - 0.0] for p in P], [0.010 + 0.013 * (1 - abs(i - 6) / 6) for i in range(13)], 7, lambda k, i: hx(0xA9683A) * (1 + 0.05 * ((k + i) % 2)), caps=CUT)
    lash(m, [0, 0, 0], [0, 1, 0], 0.022, 0.10, 8)
    m.tube([[0, -0.61, 0.095], [0, 0.61, 0.095]], 0.0034, 4, 0xF3EAD2)
    return m


def musket():
    m = Plump(1)
    iron, gold = 0x8A949F, 0xD9AE48
    m.tube([[0, 0.024, 0.10], [0, 0.024, -0.35], [0, 0.024, -0.795], [0, 0.024, -0.80]], [0.023, 0.020, 0.018, 0.013], 8, iron, caps=(iron, 0x2A2624))
    m.tube([[0, 0.024, -0.765], [0, 0.024, -0.775], [0, 0.024, -0.792], [0, 0.024, -0.802]], [0.019, 0.026, 0.026, 0.019], 7, gold)
    m.box([0, -0.002, -0.22], [0.046, 0.042, 0.78], 0x9C6236, bev=0.25)
    m.hull([[s * x, y, z] for s in (-1, 1) for x, y, z in ((0.021, 0.018, 0.12), (0.021, -0.034, 0.12), (0.028, -0.045, 0.46), (0.028, -0.172, 0.475), (0.023, -0.078, 0.22))], 0xA9683A, r=0.014)
    m.box([0, -0.107, 0.478], [0.050, 0.120, 0.022], gold, bev=0.3)
    m.box([0.026, 0.016, 0.06], [0.014, 0.040, 0.10], gold, bev=0.3)
    m.tube([[0.030, 0.03, 0.08], [0.032, 0.068, 0.10], [0.032, 0.078, 0.068]], [0.008, 0.009, 0.007], 6, iron, caps=iron)
    m.tube([[0, -0.024 - 0.034 * math.sin(a), 0.11 + 0.046 * math.cos(a)] for a in np.linspace(0, math.pi, 5)], 0.0070, 5, gold)
    for z in (-0.33, -0.58):
        m.tube([[0, 0.008, z + 0.004], [0, 0.008, z - 0.004], [0, 0.008, z - 0.022], [0, 0.008, z - 0.030]], [0.027, 0.033, 0.033, 0.027], 7, gold)
    return m


def rod():
    m = Plump(1)
    m.tube([[0, -0.25, 0], [0, 0.35, 0], [0, 0.95, -0.03], [0, 1.45, -0.12]], [0.019, 0.016, 0.011, 0.005], 7, wood, caps=CUT)
    lash(m, [0, 0.0, 0], [0, 1, 0], 0.016, 0.14, 8)
    m.tube([[0.02, 0.17, 0.02], [0.05, 0.17, 0.02]], 0.034, 10, WOOD[2], caps=WOOD[0])
    return m


def cloth_item(kind, c, d):
    m = Plump(3)
    if kind == "hat":
        m.tube([[0, 0, 0], [0, 0.02, 0], [0, 0.03, 0], [0, 0.10, 0], [0, 0.13, 0]], [0.165, 0.172, 0.097, 0.090, 0.001], 16, [c, c, d, c, c], caps=(c, c))
    elif kind == "furhat":
        m.tube([[0, 0, 0], [0, 0.06, 0], [0, 0.065, 0], [0, 0.13, 0], [0, 0.15, 0]], [0.108, 0.126, 0.098, 0.084, 0.001], 14, [c, c, d, d, d], ridge=0.05)
    elif kind == "coat":
        m.hull([[s * x, y, z] for s in (-1, 1) for z in (-0.05, 0.05) for x, y in ((0.135, 0), (0.125, 0.18), (0.145, 0.32), (0.05, 0.36))], c, r=0.030)
        for s in (-1, 1):
            m.tube([[s * 0.13, 0.31, 0], [s * 0.21, 0.18, 0.02], [s * 0.22, 0.06, 0.03]], [0.050, 0.047, 0.044], 9, c, caps=d)
        m.box([0, 0.17, -0.055], [0.022, 0.33, 0.014], d, bev=0.3)
        m.tube([[0.07 * math.cos(a), 0.355, 0.05 * math.sin(a)] for a in np.linspace(0, 6.28, 11)], 0.028, 7, d)
    elif kind == "boots":
        for s in (-1, 1):
            m.tube([[s * 0.06, 0.0, 0.02], [s * 0.06, 0.05, 0.02], [s * 0.06, 0.16, 0.03]], [0.040, 0.040, 0.046], 9, c, caps=(d, d))
            m.ball([s * 0.06, 0.028, -0.04], [0.038, 0.032, 0.065], c, k=2)
            m.ball([s * 0.06, 0.008, -0.025], [0.044, 0.014, 0.088], d, k=1)
    return m


def sandbag():
    m = Plump(4)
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
    # Палка набора: гладкая пластилиновая сосиска с сучком.
    m = Plump(1)
    m.tube([[-0.45, 0.03, 0], [-0.44, 0.03, 0], [-0.42, 0.03, 0], [-0.15, 0.034, 0.02], [0.15, 0.030, -0.01], [0.42, 0.032, 0.03], [0.44, 0.032, 0.03], [0.448, 0.032, 0.03]], [0.004, 0.020, 0.028, 0.029, 0.027, 0.023, 0.016, 0.003], 7, 0x9A6A42)
    m.tube([[0.10, 0.03, 0], [0.22, 0.07, 0.10], [0.232, 0.074, 0.110]], [0.016, 0.013, 0.003], 6, 0x9A6A42)
    o["stick"] = m
    m = Plump(2)
    for q in range(5):
        x = -0.09 + q * 0.045
        m.tube([[x, 0.03 + 0.03 * (q % 2), -0.30], [x * 0.8, 0.045 + 0.03 * (q % 2), 0.0], [x * 1.1, 0.03, 0.30]], [0.020, 0.019, 0.013], 6, bark, caps=CUT, flat=True)
    lash(m, [0, 0.04, 0], [0, 0, 1], 0.115, 0.05, 3)
    o["firewood"] = m
    o["stone"] = grained(lump(STONE, (0.13, 0.10, 0.115), 5, k=2, cuts=12), 13)
    o["pebble"] = Plump(6).rock([0, 0.03, 0], [0.055, 0.035, 0.045], 0x9A9288, k=1).rock([0.08, 0.02, 0.05], [0.035, 0.025, 0.03], 0x857D74, k=1)
    o["flint"] = lump(0x4E5257, (0.075, 0.05, 0.055), 8, k=1, cuts=12).rock([0.09, 0.03, 0.04], [0.045, 0.028, 0.03], 0x676C72, k=1, cuts=9)
    o["pyrite"] = Plump(3)
    for q in range(6):
        a = q * 1.05
        o["pyrite"].box([math.cos(a) * 0.035, 0.035 + 0.012 * q, math.sin(a) * 0.035], 0.045 - 0.003 * q, 0xCDB45C, R=rot([1, q, 0.5], q * 31), bev=0.09)
    for k, c in (("copper", (0xE2824A, 0x5FAE94, 0xE2824A)), ("tin", 0xCFD2E0), ("iron", 0xC06A48), ("gold", 0xF4C23C), ("coal", 0x3B3840), ("sulfur", 0xECDF55), ("saltpeter", 0xF6F0E2)):
        o[f"ore_{k}"] = lump(STONE if k != "coal" else 0x8A8490, (0.10, 0.08, 0.09), 11, c, k=1, cuts=3)
    o["crystal"] = Plump(3)
    for q in range(6):
        d = np.array([math.cos(q * 1.1) * 0.6, 1.2, math.sin(q * 1.1) * 0.6]) * (0.09 + 0.012 * q)
        o["crystal"].tube([[0, 0, 0], d * 0.8, d], [0.026, 0.030, 0.008], 6, [0x8F6FE0, 0xB39AF0, 0xEDE2FF])
    o["charcoal"] = lump(0x2B2927, (0.075, 0.05, 0.06), 13, k=1).rock([0.08, 0.03, 0.05], 0.035, 0x33302E, k=1).rock([-0.06, 0.03, 0.07], 0.032, 0x242220, k=1)
    for k, c, b in (("dirt", 0x7E5A39, 0x9A7148), ("sand", 0xDCC18A, 0xE8D3A2), ("gravel", 0x8E867B, 0xA49C92), ("snow", 0xEEF3F8, 0xFFFFFF), ("ash", 0x8E8A86, 0xA8A4A0), ("lime", 0xE6E0D2, 0xF4F0E6), ("flour", 0xF1E8D6, 0xFAF5EA), ("gunpowder", 0x35332F, 0x4A4742), ("salt", 0xF3F1EC, 0xFFFFFF), ("mortar", 0xA9A296, 0xBDB6AA), ("grain", 0xDDB65C, 0xEBCB7C), ("mud", 0x5E4A32, 0x6E583C)):
        o[k] = pile(c, bit=b)
    for k, c in (("clay", 0xB0714A), ("dough", 0xEBDDBE), ("cheese", 0xEFC85A), ("wax", 0xE8CE86), ("resin", 0xD08A2C), ("ice", 0xB9DCEB), ("fat", 0xF1E7CF)):
        o[k] = Plump(4).ball([0, 0.06, 0], [0.10, 0.062, 0.085], c, k=2, bump=0.18, f=1.4)
    for k, c in (("copper", METAL["copper"]), ("tin", 0xBFC3CB), ("bronze", METAL["bronze"]), ("iron", METAL["iron"]), ("steel", METAL["steel"]), ("gold", 0xEBC04A)):
        o[f"ingot_{k}"] = ingot(c)
    for k, c in (("brick", 0xB5583A), ("brick_raw", 0x9A6B4C), ("adobe", 0xC79A64), ("tile", 0xB4553A)):
        o[k] = Plump(1).box([0, 0.05, 0], [0.22, 0.10, 0.11], c, bev=0.06) if k != "tile" else Plump(1)
    o["tile"].tube([[-0.11, 0.0, 0], [0.11, 0.0, 0]], 0.09, 10, 0xB4553A)
    o["glass"] = Plump(1).box([0, 0.10, 0], [0.18, 0.20, 0.012], 0xBFE0E4, bev=0.2)
    o["fiber"] = Plump(2)
    for q in range(12):
        o["fiber"].tube([[-0.13, 0.02 + 0.004 * q, 0.02 * math.sin(q)], [0, 0.03 + 0.003 * q, 0.025 * math.cos(q * 2)], [0.13, 0.015 + 0.004 * q, 0.03 * math.sin(q * 3)]], 0.005, 4, (0xA9B46A, 0xC6C98A)[q % 2])
    lash(o["fiber"], [0, 0.035, 0], [1, 0, 0], 0.036, 0.03, 3)

    def coil(c, r=0.08, w=0.012, t=4):
        m = Plump(1)
        m.tube([[r * math.cos(a) * (1 + 0.04 * math.sin(a * 0.7)), 0.015 + a * w * 0.19 * 1.6, r * math.sin(a)] for a in np.linspace(0, 6.283 * t, 12 * t + 1)], w, 5, c)
        return m

    o["rope"], o["thread"], o["wire"] = coil(ROPE[0]), coil(0xF0E8D8, 0.045, 0.006, 6), coil(0xC77B4A, 0.05, 0.006, 5)
    o["leather"] = Plump(1).tube([[-0.14, 0.05, 0], [0.14, 0.05, 0]], 0.05, 10, 0x9A6236, caps=0x7E4E2A)
    lash(o["leather"], [0, 0.05, 0], [1, 0, 0], 0.054, 0.12, 2)
    o["cloth"] = Plump(1).tube([[-0.14, 0.05, 0], [0.14, 0.05, 0]], 0.05, 10, 0xE9DFC8, caps=0xCDC2A8)
    m = Plump(9)
    V = [[math.cos(a) * r, 0.012, math.sin(a) * r * 0.75] for a, r in zip(np.linspace(0, 6.28, 17)[:-1], (0.30, 0.22, 0.18, 0.30, 0.24, 0.18, 0.18, 0.30, 0.32, 0.22, 0.18, 0.30, 0.24, 0.18, 0.18, 0.30))]
    m.add(V + [[0, 0.03, 0]], [[(i + 1) % 16, i, 16] for i in range(16)], hx(0x8A6440), kind=0)
    m.add([[x, 0.004, z] for x, _, z in V] + [[0, 0.004, 0]], [[i, (i + 1) % 16, 16] for i in range(16)], hx(0xE6CDB0))
    o["hide"] = m
    o["wool"] = Plump(3).ball([0, 0.07, 0], [0.11, 0.075, 0.09], 0xF1EBDD, k=2, bump=0.45, f=4)
    o["feather"] = Plump(1)
    o["feather"].blade([-0.10, 0.01, 0], [0.12, 0.03, 0.02], 0.045, 0xE9E3D6, 0x8A7E6C, kind=0, seg=4)
    o["feather"].blade([-0.10, 0.008, 0], [0.12, 0.028, 0.02], 0.045, 0xD9D3C6, 0x7A6E5C, kind=0, seg=4, up=[0, -1, 0])
    o["bone"] = Plump(1).tube([[-0.10, 0.025, 0], [0, 0.02, 0], [0.10, 0.025, 0]], [0.013, 0.010, 0.013], 7, 0xEFE7D6)
    for s in (-1, 1):
        for z in (-0.014, 0.014):
            o["bone"].ball([s * 0.11, 0.026, z], 0.020, 0xEFE7D6, k=1)
    o["nails"] = Plump(1)
    for q in range(6):
        a = q * 1.1
        p = np.array([math.cos(a) * 0.03, 0.008, math.sin(a) * 0.03])
        d = np.array([math.cos(a * 2), 0, math.sin(a * 2)]) * 0.05
        o["nails"].tube([p - d, p + d], [0.005, 0.002], 4, METAL["iron"])
        o["nails"].tube([p - d * 1.04, p - d], 0.011, 6, METAL["iron"], caps=METAL["iron"])
    o["wedge"] = Plump(1).hull([[x, y, z] for z in (-0.03, 0.03) for x, y in ((-0.09, 0), (0.09, 0), (-0.09, 0.05), (0.09, 0.006))], WOOD[1])
    o["gear"] = gear(METAL["iron"])
    o["pipe"] = Plump(1).tube([[-0.15, 0.04, 0], [0.15, 0.04, 0]], 0.035, 10, METAL["copper"], caps=0x2A1E16)
    m = Plump(1).tube([[0, 0, 0], [0, 0.16, 0]], 0.065, 12, METAL["iron"], caps=0x2A2A2C)
    for q in range(4):
        m.tube([[0, 0.03 + q * 0.032, 0], [0, 0.042 + q * 0.032, 0]], 0.082, 12, 0x7C8186, caps=0x7C8186, flat=True)
    o["cylinder"] = m
    m = Plump(1).tube([[0, 0.10, 0], [0, 0.17, 0]], 0.055, 12, METAL["steel"], caps=METAL["steel"])
    m.tube([[0, 0.10, 0], [0, 0.0, 0]], 0.013, 6, METAL["iron"])
    m.tube([[-0.02, 0.0, 0], [0.02, 0.0, 0]], 0.028, 8, METAL["iron"], caps=METAL["iron"])
    o["piston"] = m
    m = Plump(1)
    P = [[-0.18, 0.05, 0], [-0.08, 0.05, 0], [-0.08, 0.11, 0], [-0.02, 0.11, 0], [-0.02, 0.05, 0], [0.04, 0.05, 0], [0.04, -0.01, 0], [0.10, -0.01, 0], [0.10, 0.05, 0], [0.18, 0.05, 0]]
    for a, b in zip(P[:-1], P[1:]):
        m.tube([a, b], 0.016, 7, METAL["steel"], caps=METAL["steel"])
    o["crank"] = m
    m = Plump(1).tube([[-0.20, 0.13, 0], [-0.17, 0.13, 0], [0.17, 0.13, 0], [0.20, 0.13, 0]], [0.08, 0.12, 0.12, 0.08], 14, METAL["copper"], caps=METAL["copper"])
    for x in (-0.12, 0, 0.12):
        m.tube([[x - 0.01, 0.13, 0], [x + 0.01, 0.13, 0]], 0.127, 14, 0x9A5C36, flat=True)
    m.tube([[0.08, 0.24, 0], [0.08, 0.33, 0]], 0.025, 8, 0x9A5C36, caps=0x9A5C36)
    o["boiler"] = m
    o["bullet"] = Plump(1)
    for q in range(5):
        o["bullet"].ball([math.cos(q * 1.26) * 0.025, 0.014 + (0.02 if q == 4 else 0), math.sin(q * 1.26) * 0.025], 0.015, 0x7A7F86, k=1)
    # еда
    o["meat"], o["meat_cooked"], o["meat_burnt"] = meat(0xB8453C, bone=True), meat(0x8A4E2C, 0xD9A860, True), meat(0x2E2622, 0x3E342E, True)
    o["poultry"] = Plump(2).ball([0, 0.06, 0], [0.075, 0.058, 0.10], 0xE9C3A4, k=2, bump=0.08)
    for s in (-1, 1):
        o["poultry"].ball([s * 0.055, 0.055, 0.06], [0.03, 0.03, 0.05], 0xE3B898, k=2).tube([[s * 0.06, 0.055, 0.10], [s * 0.065, 0.06, 0.16]], 0.009, 5, 0xF0E8DA)
    for k, (a, b, c) in {"fish_perch": (0x5E7A46, 0xE6DDB8, 0xD0623A), "fish_salmon": (0x6E7E8C, 0xF0D2C4, 0x5A6A78), "fish_cod": (0x7E7258, 0xEFE6D0, 0x6A5E48), "fish_tropic": (0x2E7FC0, 0xF4D84E, 0xF0A030)}.items():
        o[k] = Plump(1).put(fish_mesh(a, b, c, tall=1.35 if k == "fish_tropic" else 1), R=rot([0, 0, 1], 90) @ np.eye(3), t=[0, 0.03, 0])
    o["egg"] = Plump(1).ball([0, 0.035, 0], [0.028, 0.035, 0.028], 0xF3E6D0, k=2).ball([0.055, 0.03, 0.02], [0.028, 0.028, 0.034], 0xE9D3B4, k=2)
    o["bread"] = Plump(2).ball([0, 0.052, 0], [0.145, 0.060, 0.080], 0xC07A3A, k=2, top=0xDB9C54)
    for x in (-0.06, 0, 0.06):
        o["bread"].tube([[x - 0.02, 0.094, -0.04], [x + 0.01, 0.106, 0], [x + 0.03, 0.094, 0.04]], [0.007, 0.015, 0.007], 7, 0xF2D49C)
    o["pie"] = Plump(1).tube([[0, 0, 0], [0, 0.04, 0], [0, 0.055, 0], [0, 0.065, 0]], [0.10, 0.13, 0.125, 0.001], 16, [0xB9763A, 0xCE8E48, 0xE0AA62, 0xE6B870], ridge=0.02)
    o["berries"] = Plump(3)
    for q in range(12):
        a = q * 2.4
        o["berries"].ball([math.cos(a) * 0.012 * q ** 0.8, 0.018 + 0.022 * (q % 3), math.sin(a) * 0.012 * q ** 0.8], 0.021, (0xC0344A, 0xA82A40)[q % 2], k=1)
    for k, c, l in (("apple", 0xC8402E, True), ("tomato", 0xD84A30, True), ("orange", 0xEE932E, False)):
        o[k] = Plump(1).tube([[0, y, 0] for y in (0.001, 0.0, 0.018, 0.046, 0.074, 0.086, 0.083, 0.074)], [0.002, 0.022, 0.045, 0.052, 0.042, 0.022, 0.009, 0.001], 14, lambda k_, i, c=c: np.clip(hx(c) * (0.94 + 0.02 * i), 0, 1)).tube([[0, 0.074, 0], [0.008, 0.112, 0]], [0.0052, 0.0068], 6, 0x6B4A2C, caps=0x8A6440)
        if l:
            o[k].blade([0.004, 0.095, 0], [0.05, 0.105, 0.01], 0.034, 0x7FB449, kind=0, seg=3)
    m = Plump(1)
    for q in range(4):
        a = -0.5 + q * 0.33
        m.tube([[0.02 * math.sin(a), 0.10, 0.02 * math.cos(a)], [0.07 * math.sin(a), 0.055, 0.07 * math.cos(a)], [0.11 * math.sin(a), 0.03, 0.15 * math.cos(a)]], [0.012, 0.020, 0.007], 6, [0x7A6A2C, 0xEDCB45, 0xD9B43A], flat=True)
    o["banana"] = m
    o["coconut"] = Plump(1).ball([0, 0.075, 0], 0.075, 0x6B4A2E, k=2, bump=0.08, f=5)
    o["mushroom_item"] = Plump(1).tube([[0, 0, 0], [0, 0.05, 0]], [0.018, 0.014], 7, 0xEFE6D4, caps=0xEFE6D4).tube([[0, 0.045, 0], [0, 0.055, 0], [0, 0.085, 0], [0, 0.098, 0]], [0.014, 0.056, 0.042, 0.001], 12, 0xC4562E)
    o["carrot"] = Plump(1).tube([[-0.09, 0.02, 0], [0.02, 0.025, 0], [0.09, 0.028, 0], [0.10, 0.028, 0]], [0.003, 0.018, 0.026, 0.012], 8, 0xE07B2E)
    for q in range(5):
        o["carrot"].blade([0.095, 0.028, 0], [0.19, 0.04 + 0.02 * (q % 2), -0.05 + q * 0.025], 0.018, 0x5F9A3C, kind=0, seg=2)
    o["potato"] = Plump(2).ball([0, 0.035, 0], [0.055, 0.036, 0.04], 0xC39A60, k=2, bump=0.12).ball([0.07, 0.03, 0.04], [0.042, 0.03, 0.034], 0xB58C54, k=2, bump=0.12)
    o["corn"] = Plump(1).tube([[-0.10, 0.03, 0], [-0.06, 0.03, 0], [0.05, 0.03, 0], [0.11, 0.03, 0]], [0.018, 0.030, 0.028, 0.006], 9, 0xF0C545, ridge=0.06)
    for s in (-1, 1):
        o["corn"].blade([-0.10, 0.03, 0], [0.03, 0.045, s * 0.055], 0.05, 0x7FA548, 0xB5C96A, kind=0, seg=3)
    o["cabbage"] = Plump(1).ball([0, 0.08, 0], 0.085, 0xA9CC74, k=2, bump=0.14, f=2.6, top=0xC9DF9A)
    o["pumpkin"] = Plump(1).tube([[0, 0, 0], [0, 0.04, 0], [0, 0.11, 0], [0, 0.17, 0], [0, 0.19, 0]], [0.05, 0.13, 0.15, 0.10, 0.02], 14, lambda k, i: hx(0xEE9A3E) if k % 2 else hx(0xD8782B), ridge=0.05).tube([[0, 0.18, 0], [0.01, 0.24, 0]], [0.018, 0.012], 5, 0x6B7A3C, caps=0x8A9A50)
    o["melon"] = Plump(1).ball([0, 0.12, 0], [0.12, 0.12, 0.15], 0x4E8A3E, k=2, top=0x8DB85A)
    o["herb"] = Plump(1)
    for q in range(7):
        a = -0.6 + q * 0.2
        o["herb"].tube([[0, 0.012, 0.08], [math.sin(a) * 0.12, 0.03, -0.12]], 0.003, 3, 0x6FA05A).ball([math.sin(a) * 0.12, 0.032, -0.13], 0.014, 0xB79AD8, k=1)
    o["tea"] = pile(0x4E6B34, 0.10, 0.07, 14, 2, 0x6E8A46)
    o["seeds"] = Plump(1).ball([0, 0.045, 0], [0.055, 0.050, 0.05], 0xB99A6A, k=2, bump=0.1).tube([[0, 0.085, 0], [0, 0.105, 0], [0, 0.125, 0]], [0.028, 0.018, 0.034], 8, 0xA8885A)
    lash(o["seeds"], [0, 0.10, 0], [0, 1, 0], 0.021, 0.012, 2)
    # посуда
    clay = 0xC47A4E
    o["bowl"] = vessel([(0, 0.035), (0.02, 0.065), (0.055, 0.085)], clay)
    for k, c in (("soup", 0xD98A3C), ("stew", 0x8A4E2C), ("porridge", 0xEAD9AE), ("tea_cup", 0x9A6B2E), ("milk", 0xF6F2EA), ("jam", 0x9A2A44), ("water_bowl", 0x7FB4C4)):
        o[k] = vessel([(0, 0.035), (0.02, 0.065), (0.055, 0.085)], clay, fill=c)
    o["pot"] = vessel([(0, 0.07), (0.03, 0.11), (0.10, 0.12), (0.16, 0.09), (0.175, 0.10)], clay)
    o["pot_raw"] = vessel([(0, 0.07), (0.03, 0.11), (0.10, 0.12), (0.16, 0.09), (0.175, 0.10)], 0x9A6B4C)
    m = vessel([(0, 0.09), (0.03, 0.14), (0.12, 0.15), (0.17, 0.14)], 0x59606B)
    m.tube([[0.14 * math.cos(a), 0.17 + 0.13 * math.sin(a), 0] for a in np.linspace(0, math.pi, 9)], 0.0095, 7, 0x8D97A2)
    o["cauldron"] = m
    m = vessel([(0, 0.12), (0.035, 0.14)], 0x59606B)
    m.tube([[0.13, 0.03, 0], [0.34, 0.05, 0]], [0.016, 0.020], 8, wood, caps=CUT)
    o["pan"] = m
    for k, f in (("bucket", None), ("bucket_water", WATER), ("bucket_milk", 0xF6F2EA)):
        m = coop(Plump(2), [(0, 0.092), (0.10, 0.106), (0.205, 0.122)], 11, 0.014, (0.045, 0.155), fill=f)
        for x in (-1, 1):
            m.box([x * 0.122, 0.222, 0], [0.026, 0.078, 0.046], WOOD[2], bev=0.2)
        m.tube([[0.122 * math.cos(a), 0.235 + 0.105 * math.sin(a), 0] for a in np.linspace(0, math.pi, 11)], 0.0105, 7, lambda k, i: hx(ROPE[(k + i) % 2]), kind=22)
        o[k] = m
    m = Plump(3).ball([0, 0.09, 0], [0.075, 0.095, 0.05], 0x8A5A34, k=2, bump=0.1).tube([[0.03, 0.17, 0], [0.045, 0.215, 0]], [0.018, 0.015], 7, 0xE6D8BC, caps=0x6A4428)
    m.tube([[-0.05, 0.15, 0], [-0.02, 0.24, 0], [0.03, 0.20, 0]], 0.005, 4, ROPE[0])
    o["waterskin"] = m
    o["flask"] = bottle([(0, 0.035), (0.02, 0.046), (0.038, 0.047), (0.044, 0.046), (0.07, 0.040), (0.10, 0.017), (0.13, 0.019)], 0xCDEAEA, 0xE0A93C, 0.041)
    # снаряжение
    o["torch"], o["lantern"], o["bow"], o["arrow"], o["musket"], o["rod"] = torch(), lantern(), bow(), arrow(), musket(), rod()
    o["candle"] = Plump(1).tube([[0, 0, 0], [0, 0.11, 0]], 0.022, 8, 0xF1E6C6, caps=0xF6EED6).tube([[0, 0.11, 0], [0, 0.125, 0]], 0.003, 4, DARK)
    m = vessel([(0, 0.05), (0.02, 0.075), (0.045, 0.06)], clay, fill=0xD9A640, fill_y=0.9)
    m.tube([[0.06, 0.035, 0], [0.105, 0.052, 0]], [0.018, 0.010], 6, clay, caps=DARK)
    o["lamp"] = m
    o["fishhook"] = Plump(1).tube([[0, 0.10, 0], [0, 0.04, 0], [0.012, 0.015, 0], [0.035, 0.015, 0], [0.045, 0.04, 0]], [0.004, 0.004, 0.004, 0.0035, 0.001], 5, METAL["iron"])
    o["map"] = Plump(1).tube([[-0.13, 0.03, 0], [0.13, 0.03, 0]], 0.028, 10, 0xE9D9AE, caps=0xC9B586)
    lash(o["map"], [0, 0.03, 0], [1, 0, 0], 0.031, 0.02, 2)
    o["book"], o["book_red"] = book(0x3F6A8A), book(0x9A3A30)
    o["paper"] = Plump(1).box([0, 0.004, 0], [0.15, 0.006, 0.20], 0xF1E7CB, bev=0.1).box([0.01, 0.010, 0.005], [0.15, 0.005, 0.20], 0xF7EFD9, R=rot([0, 1, 0], 6), bev=0.1)
    m = Plump(1).tube([[0, 0, 0], [0, 0.02, 0]], 0.05, 14, 0xC29A4E, caps=0xF3EBD6)
    m.hull([[0, 0.024, -0.036], [0.008, 0.024, 0], [-0.008, 0.024, 0], [0, 0.028, 0]], 0xC23A2E).hull([[0, 0.024, 0.036], [0.008, 0.024, 0], [-0.008, 0.024, 0], [0, 0.028, 0]], 0x3A4A5A)
    o["compass"] = m
    m = Plump(1)
    for q, (a, b, r) in enumerate(((-0.16, -0.04, 0.022), (-0.05, 0.06, 0.027), (0.05, 0.16, 0.033))):
        m.tube([[0, 0.034, a], [0, 0.034, b]], r, 10, (0xC29A4E, 0x7A4F2E, 0xC29A4E)[q], caps=0xBFE0E4 if q != 1 else 0x7A4F2E, flat=True)
    o["spyglass"] = m
    o["bandage"] = Plump(1).tube([[-0.035, 0.035, 0], [0.035, 0.035, 0]], 0.035, 10, 0xF6F1E6, caps=0xE0D8C8)
    m = Plump(1).hull([[x, y, z] for z in (-0.02, 0.02) for x, y in ((-0.10, 0), (0.10, 0), (0, 0.17))], 0x8A5A34).box([0, 0.02, 0], [0.24, 0.02, 0.05], WOOD[1])
    m.tube([[0, 0.16, 0], [0, 0.23, 0]], [0.012, 0.008], 6, METAL["iron"], caps=DARK)
    o["bellows"] = m
    m = Plump(1)
    handle(m, [0, -0.35, 0], [0, 0.55, 0], 0.017)
    m.hull([[s * 0.07, y, z] for s in (-1, 1) for z in (-0.008, 0.008) for y in (0.62, 0.92)] + [[0, 0.52, 0.012], [0, 0.98, 0]], WOOD[1])
    o["paddle"] = m
    o["coin"] = Plump(1)
    for q in range(6):
        disc(o["coin"], q * 0.008, 0.024, 0xEBC04A, 10, 0.007, (0.012 * math.sin(q), 0.012 * math.cos(q * 2)))
    o["hat"], o["hat_fur"], o["coat_fur"], o["coat_leather"], o["shirt"], o["boots"] = cloth_item("hat", 0xD9BE78, 0x9A6236), cloth_item("furhat", 0x8A6440, 0x6A4A30), cloth_item("coat", 0x7E5A3C, 0xE6DCC8), cloth_item("coat", 0x9A6236, 0x6A4022), cloth_item("coat", 0xDCD2B8, 0xB8A888), cloth_item("boots", 0x7A4C2A, 0x4A3020)
    o["saddle"] = Plump(1).ball([0, 0.08, 0], [0.13, 0.05, 0.17], 0x8A5230, k=2).ball([0, 0.13, -0.13], [0.06, 0.05, 0.04], 0x6A3E22, k=2).ball([0, 0.13, 0.14], [0.10, 0.05, 0.04], 0x6A3E22, k=2)
    o["thatch"] = Plump(2)
    for q in range(16):
        o["thatch"].tube([[-0.24, 0.03 + 0.012 * (q % 5), -0.08 + 0.011 * q], [0.24, 0.035 + 0.011 * (q % 4), -0.075 + 0.010 * q]], 0.009, 4, (0xD9B45A, 0xC9A24C, 0xE6C878)[q % 3])
    lash(o["thatch"], [0, 0.055, 0], [1, 0, 0], 0.075, 0.03, 3)
    o["flame"] = flame(((1, 0.0, 0.56, 0.078, HEART), (3, 0.070, 0.46, 0.070, HEART), (5, 0.135, 0.34, 0.064, GLOW), (3, 0.180, 0.20, 0.048, HOT)), 3)
    o["flame_small"] = flame(((1, 0.0, 0.52, 0.100, HEART), (2, 0.085, 0.33, 0.085, GLOW)), 5, 0.38)  # факел
    o["flame_drop"] = flame(((1, 0.0, 0.50, 0.105, HEART),), 7, 0.13)  # свеча, лампа
    o["float"] = Plump(1).ball([0, 0.0, 0], [0.028, 0.03, 0.028], 0xD8432E, k=2, top=0xF6F0E4).tube([[0, 0.02, 0], [0, 0.075, 0]], 0.003, 4, 0xF6F0E4)
    o["sack"] = Plump(3).ball([0, 0.17, 0], [0.17, 0.18, 0.14], 0xB99A6A, k=2, bump=0.1).tube([[0, 0.32, 0], [0, 0.36, 0], [0, 0.40, 0]], [0.08, 0.05, 0.09], 9, 0xA8885A)
    o["medicine"] = bottle([(0, 0.03), (0.02, 0.041), (0.044, 0.041), (0.050, 0.040), (0.06, 0.036), (0.085, 0.016), (0.11, 0.018)], 0xCDEAEA, 0x6FA05A, 0.047)
    return o


class Soft(Mesh):
    """Те же тела, но пухлые: у бруска фаска шире, а нормали с граней плавно перетекают через неё; у круглого края мягкие.

    Треугольников столько же, вершин меньше: скругление делает свет, а не лишние грани.
    """

    ROUND = 0.74

    def __init__(self, *a):
        super().__init__(*a)
        self.deep = {}  # номер части -> во сколько раз гуще тень: круглые тела набора темнее брусков, поэтому и сочнее

    def dark(self, first, k=None):
        for i in range(first, len(self.P)):
            self.deep[i] = (self.ROUND if k is None else k) ** 0.4  # степень: в тени круглое не должно чернеть
        return self

    def shade(self, P, N, U):
        return np.concatenate([np.broadcast_to(np.asarray(self.deep.get(i, 1.0), float), (len(p),)) for i, p in enumerate(self.P)]) if self.P else np.ones(0)

    def put(self, m, *a, **k):
        super().put(m, *a, **k)
        if hasattr(m, "shade") and m.P:
            self.deep[len(self.P) - 1] = m.shade(*m.arrays()[:2], None)
        return self

    def ball(self, *a, **k):
        i = len(self.P)
        super().ball(*a, **k)
        return self.dark(i)

    def pad(self, c, size, col, r, R=None, kind=0, k=0.18, var=0.03):
        """Брусок со скруглением r в метрах, как box() набора: печь, полка, крышка сундука."""
        size = np.asarray(size, float)
        if size.min() > 0.3:
            return self.rbox(c, size, col, r, R=R, kind=kind, k=k, var=var)  # у крупного скошенный угол виден, поэтому в две ступени
        i = len(self.P)
        self.puff(c, size, col, R=R, bev=0.2, k=k, kind=kind, var=var)
        h = size / 2
        V, N = [], []
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    q = np.array([sx, sy, sz], float)
                    V += [q * (h - [0, r, r]), q * (h - [r, 0, r]), q * (h - [r, r, 0])]
        R = np.eye(3) if R is None else R
        self.P[i] = np.asarray(c, float) + np.array(V) @ R.T
        return self

    def rbox(self, c, size, col, r, R=None, kind=0, k=0.10, var=0.03, skip=()):
        """Брусок набора со скруглением r в две ступени: 108 граней. Для того, что видно вблизи."""
        h = np.asarray(size, float) / 2
        r = min(r, h.min() * 0.98)
        t = [np.array([-q, r - q, q - r, q]) for q in h]
        V, F = [], []
        for ax in range(3):
            u, w = (ax + 1) % 3, (ax + 2) % 3
            for s in (-1, 1):
                if (ax, s) in skip or (ax, s) == skip:
                    continue
                b = len(V)
                for i in range(4):
                    for j in range(4):
                        p = np.zeros(3)
                        p[ax], p[u], p[w] = s * h[ax], t[u][i], t[w][j]
                        V.append(p)
                for i in range(3):
                    for j in range(3):
                        q = [b + i * 4 + j, b + (i + 1) * 4 + j, b + (i + 1) * 4 + j + 1, b + i * 4 + j + 1][::s]
                        F += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
        V = np.array(V)
        core = np.clip(V, r - h, h - r)
        N = V - core
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
        V = core + N * r
        N = N + V / h * k
        R = np.eye(3) if R is None else R
        return self.add(np.asarray(c, float) + V @ R.T, F, (hx(col) if isinstance(col, int) else np.asarray(col, float)) * (1 + self.rng.uniform(-var, var)), N @ R.T, kind=kind)

    def turned(self, at, prof, col, n=12, kind=0, R=None):
        """Точёное тело: prof - (радиус, высота) снизу вверх, нормали гладкие."""
        q = np.asarray(prof, float)
        n = round(n * self.FINE)
        th = np.arange(n) * 2 * np.pi / n
        V = np.concatenate([np.stack([np.cos(th) * r, np.full(n, y), -np.sin(th) * r], 1) for r, y in q])
        F = [f for i in range(len(q) - 1) for j in range(n) for f in ([i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n], [i * n + j, (i + 1) * n + (j + 1) % n, (i + 1) * n + j])]
        F = np.array([f for f in F if len({tuple(np.round(V[a], 6)) for a in f}) == 3])
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        N = np.zeros_like(V)
        for a in range(3):
            np.add.at(N, F[:, a], fn)
        for i, (r, _) in enumerate(q):
            if r < 1e-5:
                N[i * n:(i + 1) * n] = N[i * n:(i + 1) * n].sum(0)
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
        R = np.eye(3) if R is None else R
        i = len(self.P)
        self.add(np.asarray(at, float) + V @ R.T, F, hx(col) * (1 + self.rng.uniform(-0.03, 0.03)), N @ R.T, kind=kind)
        return self.dark(i)

    def limb(self, a, b, ra, rb, col, n=8, kind=0):
        """Сосиска: гладкий валик со скруглёнными концами."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = (b - a) / np.linalg.norm(b - a)
        i = len(self.P)
        super().tube([a - d * ra * 0.75, a - d * ra * 0.35, a, b, b + d * rb * 0.35, b + d * rb * 0.75], [ra * 0.30, ra * 0.85, ra, rb, rb * 0.85, rb * 0.30], n, col, None, kind)
        P = self.P[-1]
        for ring, sign in ((P[:n], -1), (P[-n:], 1)):
            self.add(np.vstack([ring, ring.mean(0) + d * sign * ra * 0.10]), [[k, (k + 1) % n, n] if sign > 0 else [(k + 1) % n, k, n] for k in range(n)], hx(col), np.tile(d * sign, (n + 1, 1)), kind=kind)
        return self.dark(i)

    def box(self, c, size, col, R=None, bev=0.10, kind=0, var=0.03, taper=1.0, sway=0.0):
        if bev == 0:
            return super().box(c, size, col, R=R, bev=0, kind=kind, var=var, taper=taper, sway=sway)
        h = np.asarray(size, float) * np.ones(3) / 2
        m = min(h) * 2 * (bev * 1.7 if bev < 0.06 else float(np.clip(bev * 2.0, 0.20, 0.42)))
        V, N = [], []
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    s = np.array([sx, sy, sz], float)
                    k = np.array([taper if sy > 0 else 1, 1, taper if sy > 0 else 1])
                    V += [s * (h - [0, m, m]) * k, s * (h - [m, 0, m]) * k, s * (h - [m, m, 0]) * k]
                    N += [[sx, 0, 0], [0, sy, 0], [0, 0, sz]]
        V, N = np.array(V), np.array(N, float)
        if m == 0:
            m = 1e-4
        R = np.eye(3) if R is None else R
        base = hx(col) if isinstance(col, int) else np.asarray(col, float)
        if kind == 0 and isinstance(col, int) and col in TIMBER:
            kind = (12, 18, 19)[int(np.argmax(h))]  # волокна идут вдоль длинной стороны
        return self.add(np.asarray(c, float) + V @ R.T, _faces(), base * (1 + self.rng.uniform(-var, var)), N @ R.T, kind=kind, sway=sway)

    def puff(self, c, size, col, R=None, bev=0.2, k=0.45, kind=0, var=0.04, sway=0.0):
        """Подушка: тот же брусок, но нормали грани расходятся к рёбрам - камень, дранка, черепица. k - насколько пухло."""
        self.box([0, 0, 0], size, col, bev=bev, kind=kind, var=var, sway=sway)
        P, N = self.P[-1], self.N[-1]
        N += np.sign(P) * k
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        R = np.eye(3) if R is None else R
        self.P[-1], self.N[-1] = np.asarray(c, float) + P @ R.T, N @ R.T
        return self

    def tube(self, pts, rad, n=8, col=0x808080, caps=None, kind=0, sway=0.0, flat=False, **k):
        i = len(self.P)
        super().tube(pts, rad, n, col, None, kind, sway, False, **k)
        self.dark(i)
        if caps is None:
            return self
        pts = np.asarray(pts, float)
        P, N = self.P[-1], self.N[-1]
        sw = np.broadcast_to(np.asarray(sway, float), (len(pts),))
        for ring, d, end in ((slice(0, n), pts[0] - pts[1], 0), (slice(len(P) - n, len(P)), pts[-1] - pts[-2], len(pts) - 1)):
            cc = caps[0 if end == 0 else -1] if isinstance(caps, (list, tuple)) else caps
            d = d / (np.linalg.norm(d) + 1e-12)
            if cc is None:
                continue
            out = P[ring] - pts[end]
            out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-12
            N[ring] = N[ring] + d * 0.55
            N[ring] /= np.linalg.norm(N[ring], axis=1, keepdims=True)
            F = [[a, (a + 1) % n, n] if end else [(a + 1) % n, a, n] for a in range(n)]
            self.add(np.vstack([P[ring], pts[end]]), F, hx(cc) if isinstance(cc, int) else cc, np.vstack([d + out * 0.75, d]), kind=kind, sway=sw[end])
        return self


_FACES = []


def _faces():
    """Грани бруска со снятой фаской: 6 сторон, 12 рёбер, 8 углов - 44 треугольника. Порядок вершин - как в Soft.box."""
    if not _FACES:
        at = lambda s, a: (((s[0] > 0) * 4 + (s[1] > 0) * 2 + (s[2] > 0)) * 3 + a)  # noqa: E731
        P = np.array([[s[a] * 1.0 if a == b else s[b] * 0.8 for b in range(3)] for s in [(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)] for a in range(3)])

        def tri(q):
            a, b, c = q
            if np.cross(P[b] - P[a], P[c] - P[a]) @ (P[a] + P[b] + P[c]) < 0:
                q = (a, c, b)
            _FACES.append(q)

        for a in range(3):
            u, v = (a + 1) % 3, (a + 2) % 3
            for s in (-1, 1):
                k = []
                for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    t = [0, 0, 0]
                    t[a], t[u], t[v] = s, x, y
                    k.append(at(t, a))
                tri((k[0], k[1], k[2])), tri((k[0], k[2], k[3]))
            for x in (-1, 1):
                for y in (-1, 1):
                    k = []
                    for z in (-1, 1):
                        t = [0, 0, 0]
                        t[a], t[u], t[v] = z, x, y
                        k.append((at(t, u), at(t, v)))
                    tri((k[0][0], k[0][1], k[1][1])), tri((k[0][0], k[1][1], k[1][0]))
        for x in (-1, 1):
            for y in (-1, 1):
                for z in (-1, 1):
                    tri(tuple(at((x, y, z), a) for a in range(3)))
    return np.array(_FACES)


class Plump(Soft):
    """Мелкие вещи: к пухлым брускам и трубам добавлены мягкие камешки и выпуклые тела со скруглёнными рёбрами."""

    def tube(self, pts, rad, n=8, col=0x808080, caps=None, kind=0, sway=0.0, flat=False, **k):
        pts = np.asarray(pts, float)
        r = np.broadcast_to(np.asarray(rad, float), (len(pts),)).copy()
        s = np.broadcast_to(np.asarray(sway, float), (len(pts),)).copy()
        if caps is not None and not callable(col):
            # Толстый торец заваливаем: ещё одно кольцо у края.
            C = list(col) if isinstance(col, (list, tuple)) else [col] * len(pts)
            for e in (0, -1):
                q = 1 if e == 0 else -2
                cc = caps[e] if isinstance(caps, (list, tuple)) else caps
                l = np.linalg.norm(pts[q] - pts[e])
                if cc is None or r[e] < 0.013 or r[e] < r[q] * 0.86 or l < r[e] * 0.5:
                    continue
                p = pts[e] + (pts[q] - pts[e]) / l * min(r[e] * 0.30, l * 0.4)
                i = 1 if e == 0 else len(pts) - 1
                pts, r, s = np.insert(pts, i, p, 0), np.insert(r, i, r[e]), np.insert(s, i, s[e])
                C.insert(i, C[e])
                r[e] *= 0.80
            col = C
        return super().tube(pts, r, n, col, caps, kind, s, False, **k)

    def rock(self, c, s, col=0x8F877D, k=1, cuts=9, seed=None, kind=0, gloss=False):
        """Камешек: шар с мягко стёсанными боками."""
        r = np.random.default_rng(seed if seed is not None else int(self.rng.integers(1 << 30)))
        V, F = ico(k)
        V = V.copy()
        n = r.normal(size=(cuts, 3))
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        for q in n:
            x = V @ q - r.uniform(0.62, 0.86)
            V = V - np.outer(np.where(x > 0.12, x, np.where(x > -0.12, (x + 0.12) ** 2 / 0.48, 0)), q)
        V = V * np.asarray(s, float)
        T = V[F]
        N = np.zeros_like(V)
        for i in range(3):
            np.add.at(N, F[:, i], np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]))
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
        base = (hx(col) if isinstance(col, int) else np.asarray(col, float)) * r.uniform(0.94, 1.06)
        i = len(self.P)
        self.add(np.asarray(c, float) + V, F, sheen(N, base) if gloss else base * (1 + 0.05 * N[:, 1:2]), N, kind=kind)
        return self.dark(i, 0.80)

    def hull(self, V, col, flat=True, var=0.02, kind=0, sway=0.0, edge=1.0, r=0.006, gloss=False):
        """Выпуклое тело по точкам, рёбра скруглены на r: у каждой вершины по точке на сторону, нормали - со сторон."""
        V = np.asarray(V, float)
        h = ConvexHull(V)
        E = np.unique(np.round(h.equations, 5), axis=0)
        P, N = [], []
        for i in h.vertices:
            n = E[np.abs(E[:, :3] @ V[i] + E[:, 3]) < 1e-4, :3]
            v = V[i] + np.linalg.lstsq(n, -np.full(len(n), r), rcond=None)[0]
            P += [v + q * r for q in n]
            N += list(n)
        P, N = np.array(P), np.array(N)
        h = ConvexHull(P, qhull_options="QJ")
        F = h.simplices.copy()
        for k, f in enumerate(F):
            if np.cross(P[f[1]] - P[f[0]], P[f[2]] - P[f[0]]) @ h.equations[k, :3] < 0:
                F[k] = f[::-1]
        c = (hx(col) if isinstance(col, int) else np.asarray(col, float)) * (1 + self.rng.uniform(-var, var))
        return self.add(P, F, sheen(N, c) if gloss else c, N, kind=kind, sway=sway)


def log_mesh(cols, r=0.5, peeled=False, lod=0):
    """Бревно единичного размера: длина 1 по x, диаметр 1. Тянется под нужную длину. Край у спила завален, кольца рисует лист."""
    m = Soft(3)
    n = (12, 6)[lod]
    a, b, c = (hx(q) for q in cols)
    X, R = ((-0.5, -0.4965, -0.488, 0.488, 0.4965, 0.5), (0.80, 0.94, 1.0, 1.0, 0.94, 0.80)) if lod == 0 else ((-0.5, 0.5), (1.0, 1.0))

    def col(k, i):
        v = ss(-0.5, 0.5, n3((k * 0.6, i * 1.7, 2), 1))
        q = a + (b - a) * v
        return q if peeled else q + (c - q) * 0.22 * ss(0.0, 0.6, n3((k * 1.3, i * 0.9, 5), 1))

    m.tube([[x, 0, 0] for x in X], [r * q for q in R], n, col, kind=12 if peeled else 17)
    N = m.N[0]
    N[:, 0] = 0
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    if lod == 0:
        for q, k in ((0, -1.1), (1, -0.45), (len(X) - 2, 0.45), (len(X) - 1, 1.1)):
            N[q * n:(q + 1) * n, 0] = k
        N /= np.linalg.norm(N, axis=1, keepdims=True)
    m.dark(0, 0.98)
    for s in (-1, 1):
        V = np.vstack([m.P[0][:n] if s < 0 else m.P[0][-n:], [[s * 0.5, 0, 0]]])
        F = [[q, (q + 1) % n, n] if s > 0 else [(q + 1) % n, q, n] for q in range(n)]
        m.add(V, F, hx(CUT), np.tile([float(s), 0, 0], (n + 1, 1)), kind=12 if peeled else 17)
    # Венцы лежат внахлёст: иначе между круглыми брёвнами видно небо. У шестигранника вдали ещё и верх плоский.
    for P in m.P:
        P[:, 1] *= 1.05 if lod == 0 else 1.05 / 0.866
    return m


def unit(col, seed=1, bev=0.05, stripes=False):
    """Кубик 1x1x1 с фаской - для брусьев и досок фаска задаётся по короткой стороне при вставке."""
    return Soft(seed).box([0, 0, 0], [1, 1, 1], col, bev=bev)


def grained(m, kind):
    for U in m.U:
        U[:, 0] = kind
    return m


def slab(size, col, seed=1, bev=0.10, var=0.03):
    """Деталь с фаской, приведённая к единичному кубу: растянется до size без искажений."""
    m = Soft(seed).box([0, 0, 0], size, col, bev=bev, var=var)
    for P in m.P:
        P /= np.asarray(size, float)
    return m


def furniture():
    o = {}
    W0, W1, W2 = WOOD
    m = Soft(1).box([0, 0.80, 0], [1.4, 0.09, 0.7], W1)
    for x in (-0.6, 0.6):
        for z in (-0.27, 0.27):
            m.box([x, 0.38, z], [0.10, 0.76, 0.10], W0)
    m.box([0, 0.25, 0], [1.2, 0.05, 0.5], W2).box([0.45, 0.88, -0.2], [0.22, 0.07, 0.14], METAL["iron"]).box([-0.35, 0.87, 0.1], [0.30, 0.03, 0.05], 0xE3B878)
    o["workbench"] = m
    m = Soft(1).box([0, 0.24, 0], [0.9, 0.44, 0.52], W0, bev=0.05).tube([[-0.45, 0.46, 0], [0.45, 0.46, 0]], 0.26, 14, 0xA97848, caps=W2, sq=0.65)
    for x in (-0.3, 0.3):
        m.tube([[x - 0.03, 0.46, 0], [x + 0.03, 0.46, 0]], 0.272, 14, 0x6E6A60, sq=0.65, flat=True)
        m.box([x, 0.24, -0.265], [0.06, 0.44, 0.012], 0x6E6A60)
    m.box([0, 0.42, -0.275], [0.10, 0.12, 0.03], 0xC29A4E)
    o["chest"] = m
    m = Soft(1).box([0, 0.24, 0], [0.95, 0.10, 2.0], W0)
    for x in (-0.42, 0.42):
        for z in (-0.92, 0.92):
            m.box([x, 0.22 + (0.18 if z < 0 else 0), z], [0.10, 0.44 + (0.36 if z < 0 else 0), 0.10], W2)
    m.box([0, 0.62, -0.95], [0.9, 0.34, 0.05], W1).box([0, 0.35, 0.02], [0.86, 0.14, 1.84], 0xE9DFC8, bev=0.3).box([0, 0.44, 0.30], [0.90, 0.07, 1.25], 0x9A3E34, bev=0.35).box([0, 0.47, -0.70], [0.62, 0.13, 0.34], 0xF6F0E4, bev=0.4)
    o["bed"] = m
    m = Soft(1).box([0, 0.03, 0], [0.8, 0.06, 1.8], 0x8A6440, bev=0.4).box([0, 0.07, -0.7], [0.5, 0.08, 0.28], 0xC9A24C, bev=0.4)
    o["bedroll"] = m
    m = Soft(1).box([0, 0.72, 0], [1.3, 0.07, 0.8], W1)
    for x in (-0.55, 0.55):
        for z in (-0.3, 0.3):
            m.box([x, 0.34, z], [0.08, 0.68, 0.08], W0)
    o["table"] = m
    m = Soft(1).box([0, 0.44, 0], [0.44, 0.05, 0.44], W1).box([0, 0.78, 0.20], [0.42, 0.22, 0.04], W0)
    for x in (-0.18, 0.18):
        m.box([x, 0.21, -0.18], [0.05, 0.42, 0.05], W0).box([x, 0.44, 0.20], [0.05, 0.88, 0.05], W0)
    o["chair"] = m
    m = Soft(1).box([0, 0.42, 0], [1.4, 0.07, 0.34], W1)
    for x in (-0.55, 0.55):
        m.box([x, 0.2, 0], [0.09, 0.4, 0.28], W0)
    o["bench"] = m
    # Бочка из отдельных клёпок, крышка из трёх досок, обручи из лозы.
    prof = [(0.0, 0.258), (0.16, 0.302), (0.45, 0.332), (0.74, 0.302), (0.90, 0.258)]
    m = coop(Soft(1), prof, 13, 0.030, (0.09, 0.27, 0.63, 0.81), big=True)
    for q, x in enumerate((-0.155, 0.0, 0.155)):
        L = 2 * math.sqrt(0.232 ** 2 - (abs(x) + 0.05 if x else 0.0) ** 2)
        m.box([x, 0.862, 0], [0.147, 0.028, L], (0xCF9A60, 0xC08A50, 0xD9A869)[q], bev=0.1, kind=19)
    m.tube([[0.03, 0.872, 0.11], [0.03, 0.902, 0.11]], [0.026, 0.021], 8, 0x9A6A3A, caps=CUT, flat=True)
    o["barrel"] = m
    # Печь: кирпичный куб с топкой, плитой и трубой сквозь крышу.
    m = Soft(4)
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
    m = Soft(3)
    for k in range(3):
        m.box([-0.10 - k * 0.19, 0.9 - 0.06 * k, 0], [0.185, 1.7 - 0.16 * k, 0.09], WOOD[k], bev=0.12)
    m.box([0.0, 1.05, 0], [0.12, 2.1, 0.12], WOOD[0], bev=0.12)
    for y in (0.45, 1.35):
        m.box([-0.22, y, 0], [0.56, 0.08, 0.12], 0x5C6066, bev=0.1)
    o["rudder"] = m
    # Полка с посудой и припасами.
    m = Soft(5).box([0, 0, 0], [1.2, 0.045, 0.26], W1).box([0, 0.38, 0], [1.2, 0.045, 0.26], W0)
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
    m = Soft(6)
    for q in range(9):
        m.box([-0.72 + q * 0.18, 0.012, 0], [0.176, 0.024, 1.0], (0xA8483A, 0xD9B06A, 0x5E7F78, 0xD9B06A)[q % 4], bev=0)
    for q in range(10):
        for z in (-0.52, 0.52):
            m.box([-0.72 + q * 0.16, 0.010, z], [0.02, 0.014, 0.07], 0xE4D4B0, bev=0)
    o["rug"] = m
    # Колодезный ворот: вал с ручкой, верёвка, ведро над водой. Ноль - ось вала.
    m = Soft(7).tube([[-1.06, 0, 0], [1.06, 0, 0]], 0.085, 10, W1, caps=CUT, flat=True)
    m.tube([[1.10, 0, 0], [1.24, 0, 0]], 0.024, 6, 0x55585C, flat=True).tube([[1.24, 0.012, 0], [1.24, -0.30, 0.06]], 0.024, 6, 0x55585C, flat=True).tube([[1.22, -0.30, 0.06], [1.42, -0.30, 0.06]], 0.030, 8, W0, caps=CUT, flat=True)
    for q in range(7):
        m.tube([[-0.16 + q * 0.045, 0, 0], [-0.125 + q * 0.045, 0, 0]], 0.102, 10, (0xCDB681, 0xB99F68)[q % 2], flat=True)
    m.tube([[0, -0.08, 0.09], [0, -0.72, 0.09]], 0.014, 5, 0xCDB681)
    coop(m, [(0, 0.135), (0.13, 0.155), (0.27, 0.178)], 12, 0.018, (0.06, 0.20), at=[0, -1.12, 0.09])
    m.tube([[-0.17, -0.86, 0.09], [-0.10, -0.73, 0.09], [0.10, -0.73, 0.09], [0.17, -0.86, 0.09]], 0.010, 5, 0x55585C)
    pond(m, [0, -1.02, 0], 0.80, 24, WATER, 27)
    o["wellhead"] = m
    m = Soft(1).box([0, 0.24, 0], [0.42, 0.48, 0.42], W2).box([0, 0.52, 0], [0.24, 0.10, 0.20], 0x55585C).box([0, 0.66, 0], [0.52, 0.16, 0.18], 0x74787E, bev=0.06)
    m.tube([[-0.25, 0.70, 0], [-0.46, 0.725, 0]], [0.075, 0.01], 8, 0x74787E, flat=True)
    o["anvil"] = m
    m = Soft(1)
    for x in (-0.55, 0.55):
        m.box([x, 0.75, 0], [0.09, 1.5, 0.09], W0).box([x, 0.04, 0], [0.10, 0.08, 0.6], W2)
    for y in (0.35, 1.45):
        m.tube([[-0.6, y, 0], [0.6, y, 0]], 0.045, 8, W2, caps=CUT, flat=True)
    for q in range(16):
        m.box([-0.42 + q * 0.056, 0.9, 0.0], [0.008, 1.08, 0.008], 0xEDE3CC)
    m.box([0, 0.65, 0.012], [0.88, 0.5, 0.012], 0xB5533C)
    o["loom"] = m
    m = Soft(1)
    for x in (-0.7, 0.7):
        m.tube([[x, 0, -0.25], [x, 1.5, 0]], 0.035, 7, bark, caps=CUT, flat=True).tube([[x, 0, 0.25], [x, 1.5, 0]], 0.035, 7, bark, caps=CUT, flat=True)
    for y in (0.85, 1.42):
        m.tube([[-0.8, y, 0], [0.8, y, 0]], 0.028, 7, bark, caps=CUT, flat=True)
    o["rack"] = m
    m = Soft(1).tube([[0, 0, 0], [0, 0.34, 0]], [0.40, 0.42], 16, STONE, caps=0x9C948A, flat=True).tube([[0, 0.34, 0], [0, 0.48, 0]], [0.36, 0.35], 16, 0xA49C92, caps=0xB0A89E, flat=True).tube([[0.24, 0.48, 0], [0.24, 0.66, 0]], 0.025, 7, wood, caps=CUT, flat=True).tube([[0, 0.482, 0], [0, 0.484, 0]], 0.06, 10, DARK, caps=DARK)
    o["quern"] = m
    m = Soft(1).tube([[0, 0, 0], [0, 1.25, 0]], 0.045, 8, bark, caps=CUT, flat=True).box([0.05, 1.05, -0.05], [0.8, 0.42, 0.05], W1)
    o["sign"] = m
    m = Soft(1)
    for x in (-0.24, 0.24):
        m.tube([[x, -0.5, 0], [x, 0.5, 0]], 0.032, 7, W0, caps=CUT, flat=True)
    for q in range(5):
        m.tube([[-0.27, -0.40 + q * 0.2, 0], [0.27, -0.40 + q * 0.2, 0]], 0.024, 6, W1, caps=CUT, flat=True)
    o["ladder"] = m
    m = Soft(1)
    for q in range(10):
        a = q * 0.628
        m.rock([math.cos(a) * 0.40, 0.05, math.sin(a) * 0.40], [0.11, 0.10, 0.085], 0x7F786F, k=1, cuts=8)
    o["hearth"] = m
    m = Soft(2)
    for q in range(8):
        a = q * 0.785 + 0.2
        m.tube([[math.cos(a) * 0.32, 0.02, math.sin(a) * 0.32], [-math.cos(a) * 0.05, 0.40, -math.sin(a) * 0.05]], [0.030, 0.021], 6, lambda k, i: hx((0x5E4433, 0x7A5A44)[k % 2]), caps=(CUT, DARK), flat=True)
    o["fire_wood"] = m
    # Поленья, которые подкинули сверху, и угли под ними.
    m = Soft(3)
    for q in range(5):
        a, y = q * 1.256 + 0.5, 0.07 + 0.05 * (q % 3)
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.tube([d * 0.36 + [0, y - 0.03, 0], -d * 0.22 + [0, y + 0.13, 0]], [0.050, 0.044], 7, lambda k, i: hx((0x6B4A34, 0x835C42)[k % 2]), caps=(CUT, DARK), flat=True)
    o["fire_more"] = m
    m = Soft(4)
    g = np.random.default_rng(4)
    for q in range(22):
        a, r = q * 2.4, 0.055 * math.sqrt(q + 0.4)
        s = g.uniform(0.030, 0.052)
        m.rock([math.cos(a) * r, 0.018 + s * 0.35, math.sin(a) * r], [s * 1.2, s * 0.75, s], 0xFFFFFF, k=0, cuts=3, seed=q + 5)
    o["coals"] = m
    m = Soft(1)
    for x in (-0.62, 0.62):
        m.tube([[x, -0.1, 0], [x * 0.98, 1.14, 0]], 0.026, 6, bark, caps=CUT, flat=True).tube([[x * 0.98, 1.07, 0], [x * 1.12, 1.25, 0]], 0.017, 5, bark, caps=CUT, flat=True)
    m.tube([[-0.8, 1.14, 0], [0.8, 1.14, 0]], 0.018, 6, bark, caps=CUT, flat=True)
    o["spit"] = m
    m = Soft(1)
    for x in (-0.45, 0.45):
        for z in (-0.45, 0.45):
            m.tube([[x, 0, z], [x * 0.25, 1.35, z * 0.25]], 0.025, 6, bark, caps=CUT, flat=True)
    lash(m, [0, 1.28, 0], [0, 1, 0], 0.14, 0.05, 4)
    m.tube([[0, 1.25, 0], [0, 0.72, 0]], 0.007, 4, 0x55585C)
    m.put(vessel([(0, 0.11), (0.04, 0.17), (0.15, 0.18), (0.22, 0.17)], 0x4A4C50), t=[0, 0.46, 0])
    o["tripod"] = m
    m = Soft(1).box([0, 0.55, 0], [0.16, 0.04, 1.1], W0)
    for s in (-1, 1):
        for z in (-0.35, 0.35):
            m.tube([[s * 0.22, 0, z], [0, 0.55, z]], 0.03, 6, W0, caps=CUT, flat=True)
    o["sawhorse"] = m
    m = Soft(1).box([0, 0.13, 0], [1.3, 0.05, 0.42], W0)
    for z in (-0.21, 0.21):
        m.box([0, 0.24, z], [1.3, 0.26, 0.05], W1)
    for x in (-0.63, 0.63):
        m.box([x, 0.22, 0], [0.05, 0.32, 0.40], W2)
    o["trough"] = m
    o["trough_full"] = Soft(1).put(m).box([0, 0.26, 0], [1.2, 0.10, 0.36], 0xD9B45A, bev=0.3)
    m = Soft(1).tube([[0, 0, 0], [0, 1.6, 0]], 0.045, 8, bark, caps=CUT, flat=True).tube([[-0.55, 1.25, 0], [0.55, 1.25, 0]], 0.035, 7, bark, caps=CUT, flat=True)
    m.hull([[s * x, y, z] for s in (-1, 1) for z in (-0.12, 0.12) for x, y in ((0.20, 0.75), (0.24, 1.32), (0.10, 1.38))], 0xB5533C).ball([0, 1.58, 0], 0.15, 0xE0C98A, k=2, bump=0.06).put(cloth_item("hat", 0xC9A24C, 0x7A5230), t=[0, 1.66, 0], s=1.2)
    o["scarecrow"] = m
    m = Soft(1).tube([[0, 0, 0], [0, 0.15, 0], [0, 0.38, 0], [0, 0.52, 0], [0, 0.58, 0]], [0.22, 0.27, 0.25, 0.14, 0.03], 14, [0xC9A24C, 0xD9B45A, 0xC9A24C, 0xD9B45A, 0xC9A24C]).ball([0, 0.10, -0.24], 0.04, DARK, k=1)
    for y in (0.10, 0.22, 0.34, 0.45):
        m.tube([[0.262 * math.cos(a) * (1 - max(0, y - 0.3) * 1.6), y, 0.262 * math.sin(a) * (1 - max(0, y - 0.3) * 1.6)] for a in np.linspace(0, 6.283, 17)], 0.016, 5, 0xB08C40)
    o["beehive"] = m
    # судно и техника
    m = Soft(1).tube([[0, 0, 0], [0, 0.85, 0]], [0.09, 0.06], 8, W0, caps=W0, flat=True)
    m.tube([[math.cos(a) * 0.34, 1.0 + math.sin(a) * 0.34, -0.10] for a in np.linspace(0, 6.283, 21)], 0.034, 7, W2)
    for q in range(8):
        a = q * 0.785
        m.tube([[math.cos(a) * d, 1.0 + math.sin(a) * d, -0.10] for d in (0.0, 0.36, 0.43, 0.49)], [0.020, 0.018, 0.029, 0.020], 6, W1, caps=W1)
    m.tube([[0, 1.0, 0.04], [0, 1.0, -0.15]], 0.045, 8, 0xC29A4E, caps=0xC29A4E, flat=True).box([0, 0.92, 0.02], [0.12, 0.26, 0.10], W0)
    o["helm"] = m
    m = Soft(1).tube([[-0.5, 0.36, 0], [-0.45, 0.36, 0], [0.40, 0.36, 0], [0.45, 0.36, 0]], [0.20, 0.27, 0.27, 0.20], 16, 0xB5683C, caps=0xB5683C)
    for x in (-0.3, 0, 0.3):
        m.tube([[x - 0.02, 0.36, 0], [x + 0.02, 0.36, 0]], 0.285, 16, 0x55585C, flat=True)
    m.box([0, 0.06, 0], [1.0, 0.12, 0.44], 0x55585C).tube([[-0.32, 0.6, 0], [-0.32, 1.25, 0], [-0.32, 1.28, 0], [-0.32, 1.38, 0]], [0.07, 0.07, 0.10, 0.10], 10, 0x3E4044, caps=0x1A1A1A).tube([[0.2, 0.72, 0], [0.55, 0.72, 0]], 0.09, 12, 0x9BA0A5, caps=0x9BA0A5, flat=True).tube([[0.66, 0.36, -0.03], [0.66, 0.36, 0.03]], 0.30, 18, 0x3E4044, caps=0x55585C, flat=True)
    m.box([-0.52, 0.30, 0], [0.04, 0.2, 0.22], DARK)
    o["engine_steam"] = m
    m = Soft(1).tube([[0, 0, 0.05], [0, 0, -0.08], [0, 0, -0.14]], [0.07, 0.07, 0.01], 10, 0x55585C, caps=0x55585C, flat=True)
    for s in (-1, 1):
        m.hull([[s * x, y, z] for x, y, z in ((0.05, 0.03, 0.02), (0.05, -0.03, -0.02), (0.4, 0.07, 0.03), (0.4, -0.06, -0.03), (0.85, 0.05, 0.01), (0.85, -0.04, -0.015), (0.4, 0.0, 0.03), (0.92, 0.0, 0))], WOOD[1])
        m.box([s * 0.84, 0.0, 0.0], [0.10, 0.10, 0.045], 0xD9A640)
    o["propeller"] = m
    m = Soft(1).tube([[0, 0, -0.05], [0, 0, 0.05]], 0.08, 10, 0x55585C, caps=0x74787E, flat=True)
    m.tube([[math.cos(a) * 0.42, math.sin(a) * 0.42, 0] for a in np.linspace(0, 6.283, 21)], 0.045, 6, W2, flat=True)
    m.tube([[math.cos(a) * 0.465, math.sin(a) * 0.465, 0] for a in np.linspace(0, 6.283, 21)], 0.022, 4, 0x55585C, flat=True)
    for q in range(8):
        a = q * 0.785
        m.tube([[math.cos(a) * 0.06, math.sin(a) * 0.06, 0], [math.cos(a) * 0.40, math.sin(a) * 0.40, 0]], 0.024, 6, W1, flat=True)
    o["wheel"] = m
    m = Soft(1).tube([[0, 0, -0.5], [0, 0, 0.5]], 0.06, 8, 0x55585C, caps=0x74787E, flat=True)
    for q in range(8):
        a = q * 0.785
        for z in (-0.4, 0.4):
            m.tube([[0, 0, z], [math.cos(a) * 0.72, math.sin(a) * 0.72, z]], 0.025, 5, W0, flat=True)
        m.box([math.cos(a) * 0.72, math.sin(a) * 0.72, 0], [0.30, 0.035, 0.95], W1, R=rot([0, 0, 1], math.degrees(a)))
    o["paddlewheel"] = m
    m = Soft(1)
    # Полотнище из пяти сшитых полос: каждая чуть выпуклая, край обшит верёвкой.
    n, w = 7, 11

    def cloth(x, y):
        return np.array([x * 3.2 * (1 - 0.05 * math.sin((y + 0.5) * math.pi)), y * 3.0 + 2.75 + 0.16 * math.cos(x * math.pi) * float(ss(-0.2, -0.5, y)), -0.44 * math.cos(x * 3.0) * math.cos(y * 2.6 + 0.25) - 0.12])

    V = [cloth(i / (w - 1) - 0.5, j / (n - 1) - 0.5) - [0, 0, 0.035 * (i % 2)] for j in range(n) for i in range(w)]
    C = [hx(0xF4ECD8) * (1.0 if i % 2 else 0.93) for j in range(n) for i in range(w)]
    F = np.array([f for j in range(n - 1) for i in range(w - 1) for a in (j * w + i,) for f in ([a, a + 1, a + w + 1], [a, a + w + 1, a + w])])
    m.add(np.array(V), F, np.array(C)).add(np.array(V), F[:, ::-1], np.array(C) * 0.93)
    for e in ([cloth(-0.5, t) for t in np.linspace(-0.5, 0.5, 6)], [cloth(0.5, t) for t in np.linspace(-0.5, 0.5, 6)], [cloth(t, -0.5) for t in np.linspace(-0.5, 0.5, 7)]):
        m.tube(e, 0.032, 5, 0xE0D2B0)
    m.tube([[0, 0, 0], [0, 4.5, 0]], [0.085, 0.055], 9, wood, caps=CUT, flat=True)
    for y in (1.24, 4.26):
        m.tube([[-1.72, y, -0.08], [1.72, y, -0.08]], 0.045, 7, wood, caps=CUT, flat=True)
        lash(m, [0, y, -0.04], [1, 0, 0], 0.07, 0.10, 3)
    o["sail"] = m
    iron = 0x565C66
    m = Soft(1).tube([[0, 0.55, 0], [0, 0.25, 0], [0, -0.03, 0]], [0.036, 0.040, 0.052], 9, iron, caps=iron)
    m.tube([[-0.21, 0.46, 0], [-0.10, 0.46, 0], [0.10, 0.46, 0], [0.21, 0.46, 0]], [0.026, 0.037, 0.037, 0.026], 8, wood, caps=CUT)
    A = np.linspace(math.pi * 1.06, math.pi * 1.94, 9)
    m.tube([[math.cos(a) * 0.27, 0.24 + math.sin(a) * 0.27, 0] for a in A], [0.016, 0.032, 0.040, 0.045, 0.048, 0.045, 0.040, 0.032, 0.016], 8, iron)
    for q in (-1, 1):
        m.box([q * 0.215, 0.115, 0], [0.035, 0.115, 0.125], iron, R=rot([0, 0, 1], q * -38), bev=0.2)
    m.tube([[0.058 * math.cos(a), 0.60 + 0.058 * math.sin(a), 0] for a in np.linspace(0, 6.283, 11)], 0.017, 6, iron)
    o["anchor"] = m
    # Корабельная пушка: чугунный ствол на станке с уступами, четыре деревянных катка. Ствол закрыт с обоих концов.
    iron, band, y = 0x3A3D42, 0x4A4E54, 0.62
    m = Soft(1).tube([[0, y, 0.62], [0, y, 0.52], [0, y, 0.10], [0, y, -0.10], [0, y, -0.60], [0, y, -0.84], [0, y, -0.90], [0, y, -0.95]], [0.10, 0.165, 0.155, 0.135, 0.105, 0.095, 0.125, 0.105], 16, iron, caps=iron, flat=True)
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
    m = Soft(1).tube([[0, 0, 0], [0, 0.9, 0]], 0.05, 8, 0x55585C, caps=0x55585C, flat=True).tube([[0, 0.75, 0], [0, 0.72, -0.28], [0, 0.62, -0.32]], 0.03, 7, 0x55585C, caps=DARK, flat=True).tube([[0, 0.9, 0.02], [0, 1.0, 0.35], [0, 0.8, 0.52]], 0.022, 6, 0x74787E, caps=0x74787E, flat=True).box([0, 0.03, 0], [0.4, 0.06, 0.4], 0x74787E)
    o["pump"] = m
    m = Soft(1).box([0, 0.0, 0], [1, 1, 1], 0xB9DDE4, bev=0.02)
    o["pane"] = m
    o["lantern_post"] = Soft(1).tube([[0, 0, 0], [0, 2.1, 0]], [0.06, 0.045], 8, bark, caps=CUT, flat=True).tube([[0, 1.95, 0], [0, 2.05, -0.38]], 0.028, 6, wood, caps=CUT, flat=True).put(lantern(), t=[0, 1.78, -0.36])
    o["lantern_wall"] = Soft(1).box([0, 0.0, 0.02], [0.09, 0.22, 0.04], W0).tube([[0, 0.08, 0.02], [0, 0.12, -0.16]], 0.012, 6, 0x55585C, flat=True).put(lantern(), t=[0, -0.15, -0.16])
    m = Soft(1)
    disc(m, 0, 0.55, WOOD[0], 16, 0.10)
    m.box([0, 0.55, 0], [0.16, 1.0, 0.16], 0x8F877D).ball([0, 1.15, 0], 0.18, 0xC29A4E, k=2)
    o["idol"] = m
    m = Soft(1)
    for z in (-0.5, 0.5):
        m.tube([[-0.9, 0.35, z], [0.9, 0.35, z]], 0.05, 7, W0, caps=CUT, flat=True)
    m.box([0, 0.42, 0], [1.7, 0.05, 1.0], W1)
    for x in (-0.85, 0.85):
        m.box([x, 0.62, 0], [0.05, 0.40, 1.0], W0)
    for z in (-0.5, 0.5):
        m.box([0, 0.62, z], [1.7, 0.34, 0.05], W0)
    o["cart"] = m
    return o


def unit_of(m, size):
    """Модель в метрах привести к кубу 1x1x1: в игре её растянут обратно до размера детали."""
    for q in m.P:
        q /= np.asarray(size, float)
    return m


ROCKS = (0xB9B2A6, 0xC4BCAF, 0xADA599, 0xCBC3B6)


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
                            m.puff([(p0 + p1) / 2, y, -D / 2 + deep / 2], [p1 - p0 - 0.018, h - 0.016, deep], ROCKS[int(g.integers(4))], bev=0.19, kind=13)
                    continue
                e = g.uniform(-0.012, 0.012)
                pos = {"f": [c, y, -D / 2 + deep / 2 + e], "b": [c, y, D / 2 - deep / 2 + e], "l": [-W / 2 + deep / 2 + e, y, c], "r": [W / 2 - deep / 2 + e, y, c]}[side]
                m.puff(pos, [w, h - 0.016, deep] if side in "fb" else [deep, h - 0.016, w], ROCKS[int(g.integers(4))], bev=0.19, kind=13)
    m.box([0, y0 + H / 2, 0], [W - deep * 0.9, H - 0.02, D - deep * 0.9], 0x5E554E, bev=0.02)
    if hole:
        m.box([hole[0], y0 + hole[2] + hole[3] / 2, -D / 2 + deep * 0.62], [hole[1], hole[3], 0.02], 0x1C1412, bev=0)
        m.box([hole[0], y0 + hole[2] + hole[3] + 0.05, -D / 2 + 0.02], [hole[1] + 0.20, 0.10, 0.14], 0xC9C0B2, bev=0.18, kind=13)
        m.box([hole[0], y0 + hole[2] - 0.02, -D / 2 - 0.05], [hole[1] + 0.14, 0.05, 0.20], 0xC9C0B2, bev=0.18, kind=13)
    return m


def coat(cols, pitch, step, thick, kind, seed, across=4, rows=2):
    """Лоскут кровли в метрах: rows рядов пухлых дощечек вразбежку, вниз по скату +z. Каждая - восемнадцать граней:
    круглые бока и завальцованный в две ступени нижний край, снизу её подпирает сама деталь крыши."""
    m = Soft(seed)
    g = m.rng
    W, D = pitch * across, step * rows
    for r in range(rows):
        cut = [-W / 2 + pitch * i for i in range(across + 1)] if r % 2 == 0 else [-W / 2] + [-W / 2 + pitch * (i + 0.5) for i in range(across)] + [W / 2]
        for x0, x1 in zip(cut[:-1], cut[1:]):
            a, b = x0 + 0.007, x1 - 0.007
            e = min(0.055, (b - a) * 0.3)
            z0, z1 = -D / 2 + r * step - 0.01, -D / 2 + (r + 1) * step + 0.085 + g.uniform(-0.018, 0.018)
            up = g.uniform(-0.006, 0.010)
            V, N = [], []
            for z, lift, k, (ny, nz) in ((z0, -0.030, 1.0, (1.0, 0.0)), (z1 - 0.060, 0.030, 1.0, (1.0, 0.18)), (z1 - 0.014, 0.024, 0.80, (0.80, 0.75)), (z1, 0.012, 0.10, (0.18, 1.0))):
                for x, h, nx in ((a, 0.16, -0.95), (a + e, 1.0, -0.34), (b - e, 1.0, 0.34), (b, 0.16, 0.95)):
                    # Бока и нижний край уходят в саму крышу: иначе у торца и свеса под дощечкой просвечивает небо.
                    V.append([x + (0.014 if k < 0.5 else 0) * np.sign(-nx) * (abs(nx) > 0.5), up + lift + thick * h * k if h > 0.5 and k > 0.5 else -0.02, z])
                    N.append([nx * (0.6 if k < 0.5 else 1), ny * (0.5 if abs(nx) > 0.5 else 1), nz])
            F = [f for i in range(3) for j in range(3) for f in ([i * 4 + j, i * 4 + j + 5, i * 4 + j + 1], [i * 4 + j, i * 4 + j + 4, i * 4 + j + 5])]
            N = np.array(N) / np.linalg.norm(N, axis=1, keepdims=True)
            m.add(V, F, hx(cols[int(g.integers(len(cols)))]) * g.uniform(0.92, 1.08), N, kind=kind)
    eave(m, W, D, 0.085, hx(cols[0]) * 0.80, kind)
    m.open = 0.9  # скат смотрит в небо: в щелях тень есть, а сами дощечки светлые
    return m


def eave(m, W, D, out, c, kind):
    """Низ свеса: нижний ряд выступает за край крыши, и снизу без этой полоски в него было бы видно небо."""
    a, b = D / 2 - 0.03, D / 2 + out
    m.add([[-W / 2, -0.019, a], [W / 2, -0.019, a], [W / 2, -0.019, b], [-W / 2, -0.019, b]], [[0, 1, 2], [0, 2, 3]], c, np.tile([0, -1.0, 0], (4, 1)), kind=kind)


def coat_low(cols, pitch, step, thick, seed, across=4, rows=2, whole=False):
    """Тот же лоскут кровли для дали: у дощечки только верх и торец, а при whole весь ряд - одна доска."""
    m = Soft(seed)
    g = m.rng
    W, D = pitch * across, step * rows
    for r in range(rows):
        cut = [-W / 2, W / 2] if whole else [-W / 2 + pitch * i for i in range(across + 1)] if r % 2 == 0 else [-W / 2] + [-W / 2 + pitch * (i + 0.5) for i in range(across)] + [W / 2]
        z0, z1 = -D / 2 + r * step - 0.01, -D / 2 + (r + 1) * step + 0.07
        for x0, x1 in zip(cut[:-1], cut[1:]):
            up, e = g.uniform(-0.006, 0.010), 0 if whole else 0.012
            a, b = x0 + e, x1 - e
            V = [[a, up - 0.03 + thick, z0], [b, up - 0.03 + thick, z0], [b, up + 0.03 + thick, z1], [a, up + 0.03 + thick, z1], [a, up + 0.03 + thick, z1], [b, up + 0.03 + thick, z1], [b, -0.02, z1 + 0.01], [a, -0.02, z1 + 0.01]]
            k = 0.0 if whole else 0.22
            N = np.array([[-k, 1, 0], [k, 1, 0], [k, 1, 0.25], [-k, 1, 0.25], [-k, 0.35, 1], [k, 0.35, 1], [k, -0.1, 1], [-k, -0.1, 1]], float)
            c = hx(cols[int(g.integers(len(cols)))]) * g.uniform(0.92, 1.08)
            m.add(V, [[0, 2, 1], [0, 3, 2], [4, 6, 5], [4, 7, 6]], np.vstack([np.tile(c, (6, 1)), np.tile(c * 0.72, (2, 1))]), N, kind=0.3)  # 0,3 - плоское издали: блик слабее
    eave(m, W, D, 0.08, hx(cols[0]) * 0.72, 0.3)
    # Бока лоскута закрыты: иначе с торца крыши под каждым рядом просвечивает небо, и край выходит гребёнкой.
    c, y = hx(cols[0]) * 0.86, thick - 0.012
    for x, k in ((-W / 2, -1), (W / 2, 1)):
        m.add([[x, -0.02, -D / 2], [x, -0.02, D / 2 + 0.07], [x, y, D / 2 + 0.07], [x, y, -D / 2]], [[0, 1, 2], [0, 2, 3]] if k < 0 else [[0, 2, 1], [0, 3, 2]], c, np.tile([k, 0.3, 0.0], (4, 1)), kind=0.3)
    m.open = 0.9
    return m


def arc():
    """Выпуклая облицовка грани маяка: восьмая часть круга радиусом 1 наверху и 1,08 внизу, высотой 1, лицом в +z. Начало - на оси башни."""
    m = Soft(1)
    a = np.linspace(-1, 1, 7) * np.pi / 8
    V = np.vstack([np.stack([np.sin(a) * r, np.full(7, y), np.cos(a) * r], 1) for r, y in ((1.08, -0.5), (1.0, 0.5))])
    N = np.tile(np.stack([np.sin(a), np.full(7, 0.05), np.cos(a)], 1), (2, 1))
    m.add(V, [f for i in range(6) for f in ([i, i + 1, i + 8], [i, i + 8, i + 7])], hx(0xF3E6CC), N, kind=30)
    m.open = 1.0
    return m


def wares(no, wide=2.5, many=3):
    """Прилавок торговой палатки: доски спереди и корзины с товаром. Начало - середина верха прилавка wide на 0,7 м, покупатель с -z."""
    m = Soft(31 + no)
    g = m.rng
    n = round(wide / 0.357)
    for i in range(n):
        m.box([(i - (n - 1) / 2) * wide / n, -0.40, -0.385], [wide / n + 0.012, 0.86, 0.055], (0xCB935A, 0xD6A067, 0xC0874F)[(i * 2 + no) % 3], bev=0.2, kind=18)
    m.box([0, 0.012, -0.372], [wide + 0.08, 0.085, 0.11], 0xB87C46, bev=0.3, kind=12)
    rows = ((0x8CC04B, 0xF0913A, 0xE0483A), (0xF2CB3F, 0x8A5BA8, 0xA9C94E), (0xC99A5C, 0xEB8A2E, 0x74AE57))[no]
    for b in range(many):
        x = (b - (many - 1) / 2) * 0.80 + g.uniform(-0.03, 0.03)
        m.turned([x, 0.03, 0.02], [(0.0, 0.012), (0.20, 0.0), (0.275, 0.055), (0.315, 0.135), (0.300, 0.158), (0.275, 0.135), (0.0, 0.115)], 0xC08546, 14)
        m.turned([x, 0.03, 0.02], [(0.300, 0.085), (0.318, 0.100), (0.312, 0.118)], 0x9C6733, 14)
        for r, y, n, a0 in ((0.185, 0.185, 7, 0.0), (0.0, 0.200, 1, 0.0), (0.095, 0.290, 3, 0.5)):
            for i in range(n):
                a, q = a0 + i * 2 * np.pi / n, 0.078 * g.uniform(0.94, 1.08)
                m.turned([x + math.cos(a) * r, y - q * 0.9, 0.02 + math.sin(a) * r], [(0.0, 0.0), (q * 0.75, q * 0.30), (q, q * 0.92), (q * 0.72, q * 1.58), (0.0, q * 1.78)], rows[b], 7)
    m.open = 0.5
    return m


def awning(cols):
    """Полосатый навес набора, 2,2 на 1,9 м: полосы вниз по скату +z чуть провисают, по краю - фестоны."""
    m = Kit(3)
    n, W, D = 8, 2.2, 1.9
    w = W / n
    for i in range(n):
        a, b, c = -W / 2 + i * w, -W / 2 + (i + 1) * w, hx(cols[i % 2])
        V, N = [], []
        for z, y in ((-D / 2, 0.03), (-D / 6, 0.012), (D / 6, 0.012), (D / 2 - 0.06, 0.03), (D / 2, 0.01)):
            for x, e, nx in ((a, 0.0, -0.45), (a + w / 2, 0.022, 0.0), (b, 0.0, 0.45)):
                V.append([x, y + e, z])
                N.append([nx, 1.0, 0.9 if z == D / 2 else 0.0])
        F = [f for r in range(4) for j in range(2) for f in ([r * 3 + j, r * 3 + 3 + j, r * 3 + 4 + j], [r * 3 + j, r * 3 + 4 + j, r * 3 + 1 + j])]
        m.add(V, F, c, np.array(N))
        t = np.linspace(0, np.pi, 7)
        rim = np.c_[a + w / 2 - np.cos(t) * w / 2, 0.035 - np.sin(t) * 0.20, np.full(7, D / 2 + 0.012)]
        V = np.vstack([rim, [[a + w / 2, -0.05, D / 2 + 0.045]]])
        N = np.vstack([np.c_[-np.cos(t) * 0.7, -np.sin(t) * 0.5, np.ones(7)], [[0, 0.1, 1]]])
        m.add(np.vstack([V, V - [0, 0, 0.02]]), [[j, j + 1, 7] for j in range(6)] + [[0, 7, 6]] + [[j + 9, j + 8, 15] for j in range(6)] + [[14, 15, 8]], c, np.vstack([N, N * [1, 1, -1]]))
    m.open = 0.8
    return m


def gore():
    """Полотнище чума: клин от земли к макушке, между жердями выпирает, края подвёрнуты толстым валиком. Верх - к +x."""
    m, S = Soft(4), np.array([2.7, 0.05, 1.32])
    skin, hem = hx(0xE6CFA2), hx(0xB98350)
    T = np.linspace(0, 1, 8)
    wide = lambda t: 0.985 + (0.105 - 0.985) * t
    at = lambda t, v: [-1.40 + 2.74 * t, 0.02 + 0.10 * math.sin(math.pi * min(t * 1.15 + 0.05, 1)) * (1 - v * v), v * wide(t)]
    V = np.array([at(t, v) for t in T for v in (-1, -0.55, 0, 0.55, 1)])
    N = np.array([[0.10 * (0.5 - t), 1.0, 0.42 * v * math.sin(math.pi * min(t + 0.1, 1))] for t in T for v in (-1, -0.55, 0, 0.55, 1)])
    F = [f for i in range(7) for j in range(4) for f in ([i * 5 + j, i * 5 + j + 1, i * 5 + j + 6], [i * 5 + j, i * 5 + j + 6, i * 5 + j + 5])]
    C = np.array([skin * (0.90 + 0.10 * (1 - abs(v)) + 0.05 * math.sin(t * 9)) for t in T for v in (-1, -0.55, 0, 0.55, 1)])
    m.add(V, F, C, N)
    m.add(V - [0, 0.03, 0], [f[::-1] for f in F], C * 0.80, -N)
    for v in (-1, 1):
        m.tube([at(t, v) for t in (0, 0.35, 0.7, 1)], [0.045, 0.042, 0.036, 0.026], 6, hem)
    m.tube([np.array(at(0, v)) + [0, 0.005, 0] for v in (-1, -0.5, 0, 0.5, 1)], 0.052, 6, hem)
    for i, (P, U) in enumerate(zip(m.P, m.N)):
        m.P[i] = P / S
        U = U / S
        m.N[i] = U / np.linalg.norm(U, axis=1, keepdims=True)
    return m


def curb_low(seed=1):
    """Камни цоколя для дали: верх, лицо и бока."""
    m = Soft(seed)
    x = -0.72
    for w in (0.50, 0.45, 0.49):
        a, b, y, z = x + 0.02, x + w - 0.02, 0.0, 0.07
        V = [[a, y, -0.30], [b, y, -0.30], [b, y, z - 0.05], [a, y, z - 0.05], [a, y - 0.10, z], [b, y - 0.10, z], [b, y - 0.42, z], [a, y - 0.42, z]]
        N = np.array([[-0.3, 1, 0], [0.3, 1, 0], [0.4, 1, 0.7], [-0.4, 1, 0.7], [-0.5, 0.5, 1], [0.5, 0.5, 1], [0.5, -0.2, 1], [-0.5, -0.2, 1]], float)
        m.add(V, [[0, 2, 1], [0, 3, 2], [3, 5, 2], [3, 4, 5], [4, 6, 5], [4, 7, 6]], hx(ROCKS[int(m.rng.integers(4))]) * m.rng.uniform(0.95, 1.05), N, kind=13)
        x += w
    return m


def course(seed):
    """Ряд кладки в метрах: 1,2 вдоль x, 0,35 вверх, лицом в +z. У каждого камня только лицо и скруглённые края - четырнадцать граней."""
    m = Soft(seed)
    x = -0.6
    for w in ((0.62, 0.58), (0.34, 0.56, 0.30))[seed % 2]:
        a, b, h, g = x + 0.012, x + w - 0.012, 0.175 - 0.012, 0.062
        z = 0.060 + m.rng.uniform(-0.008, 0.010)
        V, N = [], []
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            V.append([(a + g if sx < 0 else b - g), sy * (h - g), z])
            N.append([sx * 0.34, sy * 0.42, 1.0])
        e = 0.050
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            for dx, dy in (((0, e), (e, 0)) if sx == sy else ((e, 0), (0, e))):
                V.append([(a + dx if sx < 0 else b - dx), sy * (h - dy), 0.0])
                N.append([sx * (0.5 if dx else 1.0), sy * (0.5 if dy else 1.0), 0.30])
        # У угла два внешних ряда точек: он скошен, поэтому камень выглядит окатанным.
        F = [[0, 1, 2], [0, 2, 3]] + [[i, 4 + i * 2, 5 + i * 2] for i in range(4)] + [f for i in range(4) for f in ([i, 5 + i * 2, 4 + (i * 2 + 2) % 8], [i, 4 + (i * 2 + 2) % 8, (i + 1) % 4])]
        N = np.array(N) / np.linalg.norm(N, axis=1, keepdims=True)
        m.add(V, F, np.where(np.arange(12)[:, None] < 4, 1.0, 0.86) * hx(ROCKS[int(m.rng.integers(4))]) * m.rng.uniform(0.95, 1.05), N, kind=13)
        x += w
    m.add([[-0.6, -0.175, 0.004], [0.6, -0.175, 0.004], [0.6, 0.175, 0.004], [-0.6, 0.175, 0.004]], [[0, 1, 2], [0, 2, 3]], hx(0xA39884), np.tile([0, 0, 1.0], (4, 1)), kind=13)
    m.fade = (2, 0.02, 0.60)  # у стены - густая тень шва
    return m


GROUT = 0x94877A  # земля между булыжниками


def cobble(fine=True, seed=1):
    """Булыжная мостовая: 1,8 на 1,8 м, пухлые камни вразбежку, верх в +y. Вблизи камень окатанный, тридцать граней, дальше - четырнадцать."""
    m = Soft(seed)
    n, L = 4, 1.8
    c = L / n
    for i in range(n):
        for j in range(n):
            x, z = -L / 2 + (j + 0.5 + 0.5 * (i % 2)) * c, -L / 2 + (i + 0.5) * c
            x = x - L if x > L / 2 - 0.02 else x
            x, z = x + m.rng.uniform(-0.015, 0.015), z + m.rng.uniform(-0.012, 0.012)
            h, w, d, g, e = 0.082 + m.rng.uniform(-0.010, 0.014), c * m.rng.uniform(0.500, 0.520), c * 0.510, c * 0.25, c * 0.24
            if fine:
                K = 10
                a = (np.arange(K) + 0.5) * 2 * np.pi / K
                X, Z = np.sign(np.cos(a)) * np.abs(np.cos(a)) ** 0.78, np.sign(np.sin(a)) * np.abs(np.sin(a)) ** 0.78  # между кругом и квадратом
                O = np.stack([X / w, np.zeros(K), Z / d], 1)
                O /= np.linalg.norm(O, axis=1, keepdims=True)
                V = np.vstack([[[x, h, z]], np.stack([x + X * w * 0.70, np.full(K, h * 0.80), z + Z * d * 0.70], 1), np.stack([x + X * w * 1.02, np.zeros(K), z + Z * d * 1.02], 1)])
                N = np.vstack([[[0, 1, 0]], O * 0.62 + [0, 1, 0], O + [0, 0.35, 0]])
                F = [f for k in range(K) for f in ([0, 1 + (k + 1) % K, 1 + k], [1 + k, 1 + (k + 1) % K, 1 + K + (k + 1) % K], [1 + k, 1 + K + (k + 1) % K, 1 + K + k])]
                tone = np.r_[[1.0], np.full(K, 1.0), np.full(K, 0.86)][:, None]
            else:
                V, N = [], []
                for sx, sz in ((-1, 1), (1, 1), (1, -1), (-1, -1)):
                    V.append([x + sx * (w - g), h, z + sz * (d - g)])
                    N.append([sx * 0.62, 1.0, sz * 0.62])
                for sx, sz in ((-1, 1), (1, 1), (1, -1), (-1, -1)):
                    for dx, dz in (((0, e), (e, 0)) if sx != sz else ((e, 0), (0, e))):
                        V.append([x + sx * (w - dx), 0.0, z + sz * (d - dz)])
                        N.append([sx * (0.6 if dx else 1.0), 0.42, sz * (0.6 if dz else 1.0)])
                F = [[0, 1, 2], [0, 2, 3]] + [[k, 4 + k * 2, 5 + k * 2] for k in range(4)] + [f for k in range(4) for f in ([k, 5 + k * 2, 4 + (k * 2 + 2) % 8], [k, 4 + (k * 2 + 2) % 8, (k + 1) % 4])]
                tone = np.where(np.arange(12)[:, None] < 4, 1.0, 0.86)
            N = np.array(N)
            m.add(V, F, tone * hx(ROCKS[int(m.rng.integers(4))]) * m.rng.uniform(0.94, 1.06), N / np.linalg.norm(N, axis=1, keepdims=True), kind=13)
    q = L / 2
    m.add([[-q, 0.006, q], [q, 0.006, q], [q, 0.006, -q], [-q, 0.006, -q]], [[0, 1, 2], [0, 2, 3]], hx(GROUT), np.tile([0, 1.0, 0], (4, 1)), kind=13)
    m.fade = (1, 0.010, 0.62)
    return m


def cobble_flat():
    """Та же мостовая для дали: один лист с рисунком камней (ground.py, cobbles), камни стоят на тех же местах."""
    m = Soft(1)
    q = 0.9
    m.add([[-q, 0.05, q], [q, 0.05, q], [q, 0.05, -q], [-q, 0.05, -q]], [[0, 1, 2], [0, 2, 3]], np.mean([hx(c) for c in ROCKS], 0), np.tile([0, 1.0, 0], (4, 1)), kind=31)
    m.open = 1.0
    return m


def boards():
    """Настил в метрах: 2,0 вдоль x на 1,2, четыре доски со стыком вразбежку, края круглые, в щелях тень. Шесть граней на кусок."""
    m = Soft(7)
    for i, cut in enumerate((0.35, -0.55, 0.62, -0.20)):
        z0, z1 = -0.6 + i * 0.3 + 0.007, -0.3 + i * 0.3 - 0.007
        for a, b in ((-1.0, cut - 0.006), (cut + 0.006, 1.0)):
            V, N = [], []
            for z, y, n in ((z0, 0.0, (0.35, -1.0)), (z0 + 0.026, 0.024, (1.0, -0.30)), (z1 - 0.026, 0.024, (1.0, 0.30)), (z1, 0.0, (0.35, 1.0))):
                for x, e in ((a, -1), (b, 1)):
                    V.append([x, y, z])
                    N.append([0.12 * e, n[0], n[1]])
            F = [f for k in range(3) for f in ([k * 2, k * 2 + 3, k * 2 + 1], [k * 2, k * 2 + 2, k * 2 + 3])]
            N = np.array(N) / np.linalg.norm(N, axis=1, keepdims=True)
            m.add(V, F, hx((0xD6A366, 0xCC985A, 0xDFAE72, 0xC69052)[int(m.rng.integers(4))]) * m.rng.uniform(0.96, 1.04), N, kind=12.3)
    m.fade = (1, 0.012, 0.50)
    return m


def curb(seed):
    """Три камня цоколя в метрах, как у набора: кубы по 0,45 м со скруглением 0,12, вдоль x, лицом в +z. Верх на нуле."""
    m = Soft(seed)
    g = m.rng
    x = -0.72
    for w in ((0.50, 0.45, 0.49), (0.46, 0.52, 0.46))[seed % 2]:
        h, d = 0.42 + g.uniform(-0.03, 0.03), 0.46 + g.uniform(-0.03, 0.04)
        m.rbox([x + w / 2, -0.21 + g.uniform(-0.01, 0.02), -0.16], [w - 0.006, h, d], ROCKS[int(g.integers(4))], 0.125, R=rot([0, 1, 0], g.uniform(-5, 5)), k=0.22, var=0.05, kind=13, skip=((1, -1), (2, -1)))
        x += w
    return m


def ovens():
    o = {}
    IRON, IR2 = 0x3C3E42, 0x4C4F54
    m = masonry(Soft(11), [0.80, 0.62, 0.80], (0, 0.32, 0.06, 0.34))
    m.box([0, 0.66, 0], [0.86, 0.08, 0.86], 0xC4BBAD, bev=0.14, kind=13)
    o["oven_small"] = m
    m = masonry(Soft(12), [1.10, 0.84, 0.95], (-0.12, 0.36, 0.08, 0.40))
    m.box([0, 0.875, 0], [1.16, 0.08, 1.01], 0xC4BBAD, bev=0.14, kind=13)
    m.box([-0.16, 0.918, -0.08], [0.66, 0.02, 0.66], IRON, bev=0.1)
    for x, z in ((-0.30, -0.22), (0.0, -0.22), (-0.30, 0.10), (0.0, 0.10)):
        m.tube([[x, 0.925, z], [x, 0.934, z]], 0.12, 12, IR2, caps=0x5A5E64, flat=True)
    o["oven_range"] = m
    m = masonry(Soft(13), [1.70, 1.17, 1.50], (-0.28, 0.56, 0.30, 0.46))
    m.box([0, 1.205, 0], [1.76, 0.09, 1.56], 0xC4BBAD, bev=0.12, kind=13)
    m.box([-0.28, 0.14, -0.73], [0.44, 0.20, 0.06], 0x1C1412, bev=0)
    m.box([-0.10, 1.265, -0.06], [1.40, 0.05, 1.30], 0x8A6440, bev=0.3).box([-0.62, 1.31, -0.10], [0.30, 0.09, 0.60], 0xE9DFC8, bev=0.4)
    m.box([0.08, 1.295, -0.10], [1.02, 0.04, 1.0], 0x9A3E34, bev=0.35)
    o["oven_big"] = m
    m = masonry(Soft(14), [1.15, 0.80, 1.15], (0, 0.34, 0.08, 0.44))
    for r in range(3):
        k = 1.0 - 0.13 * (r + 1)
        masonry(m, [1.15 * k, 0.21, 1.15 * k], None, 0.80 + r * 0.21, 0.21)
    m.box([0, 1.43, 0], [0.74, 0.05, 0.74], 0xC4BBAD, bev=0.14, kind=13)
    for x in (-0.59, 0.59):
        m.box([x, 0.30, 0.0], [0.05, 0.12, 0.12], 0x1C1412, bev=0)
    m.box([0, 0.72, 0], [1.19, 0.05, 1.19], 0x5C6066, bev=0.1)
    o["oven_smelt"] = m
    # Колодец: круглая кладка, два столба, вал с ручкой и ведром, двускатная крыша.
    m = Soft(15)
    W0, W1, W2 = WOOD
    for r in range(4):
        n = 13
        for q in range(n):
            a = (q + 0.5 * (r % 2)) * 2 * math.pi / n
            R = rot([0, 1, 0], -math.degrees(a))
            m.rbox([math.cos(a) * 0.86, 0.10 + r * 0.19, math.sin(a) * 0.86], [0.27, 0.196, 0.415], ROCKS[(q * 7 + r * 3) % 4], 0.078, R=R, k=0.18, var=0.06, kind=13, skip=(0, -1))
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
        q = coat((0xD9A24A, 0xE4B25C, 0xCC9440, 0xDDAA50), 0.52, 0.26, 0.060, 19, 31 + sz, 4, 4)
        R = rot([1, 0, 0], 38) @ np.eye(3) if sz > 0 else rot([0, 1, 0], 180) @ rot([1, 0, 0], 38)
        for P, N, C, U, F in zip(q.P, q.N, q.C, q.U, q.F):
            i = len(m.P)
            m.add(np.array([0, 2.235, sz * 0.40]) + P @ R.T, F - F.min(), C, N @ R.T, kind=19)
        m.box([0, 2.215, sz * 0.40], [2.04, 0.04, 1.02], 0x9C6236, R=rot([1, 0, 0], 38 * sz), bev=0)
    m.tube([[-1.02, 2.50, 0], [1.02, 2.50, 0]], 0.06, 8, bark, caps=CUT, flat=True, kind=10)
    o["well"] = m
    return o


def camp():
    """Козелки и ветки для шалаша, приведённые к кубу."""
    o = {}
    S = [1.0, 1.1, 0.14]
    m = Soft(3)
    for s in (-1, 1):
        m.tube([[s * 0.48, -0.55, 0.018 * s], [s * 0.20, -0.02, 0.022 * s], [-s * 0.13, 0.55, 0.018 * s]], [0.042, 0.038, 0.030], 7, bark, caps=CUT, flat=True, kind=10)
        m.tube([[s * 0.32, -0.25, 0.0], [s * 0.42, -0.10, 0.0]], [0.020, 0.012], 5, bark, caps=CUT, flat=True, kind=10)
    for q in range(4):
        m.tube([[-0.055, 0.33 + q * 0.016, 0], [0.055, 0.35 + q * 0.016, 0]], 0.050, 7, 0xC9B07A, flat=True, sq=1.1)
    o["p_trestle"] = unit_of(m, S)
    for name, kind, cols in (("p_bough", 1, (0x6F9A34, 0x86AC3A, 0x5E8A30)), ("p_bough_fir", 2, (0x2F7A5C, 0x3C8A66, 0x276A50))):
        S = [0.95, 0.12, 1.0]
        m = Soft(7)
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
    # Палка и жердь: гладкая сосиска со скруглёнными концами.
    m = Soft(1)
    X, R = (-0.5, -0.494, -0.478, -0.18, 0.16, 0.478, 0.494, 0.5), (0.14, 0.38, 0.52, 0.50, 0.49, 0.46, 0.33, 0.12)
    m.tube([[x, y, z] for x, y, z in zip(X, (-0.10, -0.10, -0.10, 0.13, -0.05, 0.11, 0.11, 0.11), (0.0, 0.0, 0.0, -0.07, 0.09, -0.04, -0.04, -0.04))], R, 9, 0xC98A4B)
    N = m.N[0]
    N[:, 0] = np.repeat([-0.9, -0.22, -0.02, 0.0, 0.0, 0.02, 0.22, 0.9], 9)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    for sg in (-1, 1):
        V = np.vstack([m.P[0][:9] if sg < 0 else m.P[0][-9:], [[sg * 0.5, 0, 0]]])
        m.add(V, [[q, (q + 1) % 9, 9] if sg > 0 else [(q + 1) % 9, q, 9] for q in range(9)], hx(0xC98A4B), np.tile([float(sg), 0, 0], (10, 1)))
    o["p_stick"] = m
    o["p_bamboo"] = Soft(1).tube([[-0.5 + i / 8, 0, 0] for i in range(9)], [0.5 if i % 2 else 0.44 for i in range(9)], 8, lambda k, i: hx(0xB9A45A) if i % 2 else hx(0xC9B66C), caps=0xE0D090)
    for v in range(3):
        # Обкатанный валун: шар, прижатый к кубу, без единого ребра.
        V, F = ico(2)
        P = V / (np.abs(V) ** 4).sum(1, keepdims=True) ** 0.25
        P = P * (1 + 0.05 * np.sin(V @ [[5.0], [3.1], [4.2]] + v * 2)) * 0.5
        o[f"p_stone{v}"] = Soft(1).add(np.clip(P, -0.5, 0.5), F, hx((0xA59C91, 0xB0A79B, 0x999086)[v]) * (1 + 0.05 * V[:, 1:2]), kind=13)
    # Камень кладки: окатанный брусок, растёт почти без искажений - в стене и колодце он примерно такой.
    m = Soft(1).rbox([0, 0, 0], [0.80, 0.33, 0.32], 0xB9B2A6, 0.075, k=0.16, var=0, kind=13)
    m.P[0] /= [0.80, 0.33, 0.32]
    N = m.N[0] / [0.80, 0.33, 0.32]  # в шейдере нормаль тянется вместе с деталью
    m.N[0] = N / np.linalg.norm(N, axis=1, keepdims=True)
    o["p_block"] = m
    o["p_brick"], o["p_brick2"] = slab([0.4, 0.2, 0.2], 0xC4643F, 1, 0.11), slab([0.4, 0.2, 0.2], 0xB3563A, 2, 0.11)
    o["p_adobe"] = slab([0.4, 0.2, 0.2], 0xD0A46C, 1, 0.13)
    o["p_ice"] = slab([0.5, 0.3, 0.3], 0xC6E2EE, bev=0.08)
    o["p_ashlar"] = grained(slab([1.2, 0.6, 0.4], 0xC2B9AB, bev=0.05), 28)
    o["p_plaster"] = grained(slab([1.2, 0.6, 0.3], 0xF3E6CC, bev=0, var=0.0), 30)  # без фаски: соседние куски стены сходятся без щели
    # Кровля сама по себе - ровная плита с рисунком рядов; вблизи поверх неё ложатся лоскуты (coat), см. Build.coat.
    o["p_thatch"] = grained(slab([1, 0.14, 1], 0xDDA94E, bev=0.16, var=0.02), 29)
    o["p_tiles"] = grained(slab([1, 0.12, 1], 0xD0603A, bev=0.16, var=0.02), 29)
    o["p_shake"] = coat((0xD9A24A, 0xE8B95F, 0xC98F3C, 0xE0AC50, 0xD59A42), 0.43, 0.42, 0.095, 19, 21)
    o["p_shake_brown"] = coat((0xC98A4B, 0xDA9C5C, 0xB5763B, 0xD09250), 0.43, 0.42, 0.095, 19, 22)
    o["p_tile"] = coat((0xD0603A, 0xDC7048, 0xC25432, 0xD5683F), 0.45, 0.45, 0.115, 0, 23)
    for k, c, a, b in (("p_shake", (0xD9A24A, 0xE8B95F, 0xC98F3C, 0xE0AC50, 0xD59A42), 0.42, 0.095), ("p_shake_brown", (0xC98A4B, 0xDA9C5C, 0xB5763B, 0xD09250), 0.42, 0.095), ("p_tile", (0xD0603A, 0xDC7048, 0xC25432, 0xD5683F), 0.45, 0.115)):
        w = 0.45 if k == "p_tile" else 0.43
        o[k + "_l"], o[k + "_r"] = coat_low(c, w, a, b, 21), coat_low(c, w, a, b, 5, whole=True)
    o["p_arc"] = arc()
    o["p_wares0"], o["p_wares1"], o["p_wares2"] = wares(0), wares(1), wares(2)
    o["p_wares3"], o["p_wares4"], o["p_wares5"] = wares(0, 1.75, 2), wares(1, 1.75, 2), wares(2, 1.75, 2)
    o["p_awn0"], o["p_awn1"], o["p_awn2"] = awning((0xC94F3A, 0xF1E3C6)), awning((0x4F8F8A, 0xF1E3C6)), awning((0xE0A93C, 0xF1E3C6))
    o["p_curb0"], o["p_curb1"], o["p_curb_l"] = curb(0), curb(1), curb_low()
    o["p_course0"], o["p_course1"], o["p_cobble"], o["p_cobble_l"], o["p_cobble_r"], o["p_boards"] = course(0), course(1), cobble(), cobble(False), cobble_flat(), boards()
    o["p_shingle"] = grained(slab([1, 0.10, 1], 0xC98A4B, bev=0.16, var=0.02), 29)
    o["p_gore"] = gore()
    o["p_cloth"] = slab([1, 0.03, 1], 0xEFE5CC, bev=0.3)
    o["p_metal"] = slab([1, 0.04, 1], 0x8A8F95, bev=0.3)
    o["p_glass"] = slab([1, 1, 0.03], 0xB9DDE4, bev=0.1)
    return o


# Чем покрыт предмет: 22 холст и верёвка, 23 глина, 24 кожа, тесто, плоды. Дерево узнаём по цвету.
CLOTHY = "rope thread cloth rag bandage shirt sack seeds wool cotton line ropeladder bale sandbag hat p_cloth f_rug f_hammock f_bedroll f_bed fiber flax"
CLAYEY = "clay bowl bowl_raw pot pot_raw soup stew porridge tea_cup milk jam water_bowl lamp f_vase p_brick p_adobe brick_raw tile_raw brick adobe tile tiles"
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


def cosy():
    """Обстановка один в один с рендерами: стол, лавка, стул, кровать, сундук, верстак, бочка, половик, русская печь."""
    PLANK, TOP, DARK, RED, TEAL, CREAM, IRON = 0xC98A4B, 0xD9A062, 0x9C6236, 0xC94F3A, 0x4F8F8A, 0xF1E3C6, 0x6D6A70
    o = {}

    def legs(m, l, w, h, r=1.0):
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.turned([sx * (l / 2 - 0.14), 0, sz * (w / 2 - 0.12)], [(0.055 * r, 0.0), (0.062 * r, 0.06), (0.050 * r, 0.13), (0.068 * r, h * 0.52), (0.050 * r, h * 0.76), (0.064 * r, h - 0.04)], DARK, 9)

    m = Soft(1)
    for i in range(4):
        m.puff([0, 0.71, (i + 0.5) / 4 * 0.8 - 0.4], [1.3, 0.09, 0.8 / 4 - 0.008], TOP, bev=0.2, k=0.15, kind=12, var=0.05)
    legs(m, 1.3, 0.8, 0.70)
    m.limb([-0.50, 0.22, 0], [0.50, 0.22, 0], 0.035, 0.035, DARK, 7)
    o["table"] = m
    m = Soft(2).puff([0, 0.405, 0], [1.4, 0.10, 0.34], PLANK, bev=0.21, k=0.2, kind=12)
    for sx in (-1, 1):
        for z in (-0.10, 0.10):
            m.limb([sx * 0.52, 0.36, z], [sx * 0.58, 0.035, z * 1.35], 0.043, 0.048, DARK, 8)
    o["bench"] = m
    m = Soft(3).puff([0, 0.44, 0], [0.44, 0.08, 0.42], PLANK, bev=0.21, k=0.2, kind=12)
    for sx in (-1, 1):
        m.limb([sx * 0.15, 0.41, -0.14], [sx * 0.18, 0.03, -0.17], 0.031, 0.034, DARK, 7)
        m.limb([sx * 0.18, 0.03, 0.18], [sx * 0.17, 0.86, 0.21], 0.034, 0.029, DARK, 7)
    for y in (0.62, 0.78):
        m.puff([0, y, 0.205], [0.36, 0.095, 0.045], TOP, bev=0.21, k=0.3, kind=12)
    o["chair"] = m
    m = Soft(4)
    for z, h in ((-0.95, 0.82), (0.95, 0.52)):
        m.puff([0, h * 0.5 + 0.06, z], [0.90, h - 0.16, 0.07], PLANK, bev=0.2, k=0.15, kind=12)
        for sx in (-1, 1):
            m.turned([sx * 0.44, 0, z], [(0.045, 0.0), (0.055, 0.05), (0.050, h - 0.06), (0.064, h - 0.01), (0.050, h + 0.04), (0.0, h + 0.055)], DARK, 9)
    for sx in (-1, 1):
        m.puff([sx * 0.44, 0.27, 0], [0.07, 0.16, 1.86], PLANK, bev=0.2, k=0.15, kind=19)
    m.puff([0, 0.36, 0], [0.84, 0.16, 1.80], 0xFBF3E2, bev=0.21, k=0.35).puff([0, 0.45, 0.24], [0.90, 0.13, 1.30], RED, bev=0.21, k=0.4)
    m.puff([0, 0.50, -0.40], [0.90, 0.06, 0.16], CREAM, bev=0.21, k=0.4).puff([0, 0.50, -0.70], [0.62, 0.17, 0.34], 0xFBF3E2, bev=0.21, k=0.6)
    o["bed"] = m
    m = Soft(5).pad([0, 0.215, 0], [0.90, 0.42, 0.50], TEAL, 0.05, kind=12)
    m.puff([0, 0.50, 0], [0.94, 0.20, 0.54], 0x589F9A, bev=0.21, k=0.5, kind=12)
    for x in (-0.31, 0.0, 0.31):
        m.puff([x, 0.31, 0], [0.065, 0.61, 0.565], IRON, bev=0.2, k=0.2, kind=16)
    m.puff([0, 0.42, -0.295], [0.13, 0.14, 0.05], 0xE0B13E, bev=0.21, k=0.4, kind=16)
    o["chest"] = m
    m = Soft(6)
    for i in range(3):
        m.puff([0, 0.80, (i - 1) * 0.235], [1.4, 0.085, 0.228], 0xDBA463, bev=0.2, k=0.15, kind=12, var=0.05)
    m.box([0, 0.70, 0], [1.16, 0.12, 0.56], 0xB0713F, bev=0.10)
    for x in (-0.56, 0.56):
        for z in (-0.25, 0.25):
            m.box([x, 0.38, z], [0.12, 0.76, 0.12], 0xB0713F, bev=0.16)
        m.box([x, 0.24, 0], [0.07, 0.09, 0.50], 0xA9683A, bev=0.16)
    m.puff([0.47, 0.90, -0.24], [0.20, 0.12, 0.10], 0x9AA7B5, bev=0.21, k=0.3, kind=16).limb([0.47, 0.90, -0.30], [0.47, 0.90, -0.42], 0.018, 0.018, 0x9AA7B5, 7, 16).limb([0.40, 0.90, -0.40], [0.54, 0.90, -0.40], 0.013, 0.013, 0x9AA7B5, 6, 16)
    m.limb([-0.52, 0.875, 0.10], [-0.22, 0.875, 0.02], 0.024, 0.022, PLANK, 7).puff([-0.50, 0.89, 0.09], [0.08, 0.08, 0.15], 0x9AA7B5, bev=0.21, k=0.3, kind=16, R=rot([0, 1, 0], 14))
    o["workbench"] = m
    # Бочка: тело вращения с пухлыми клёпками, в стыках ложбинки, четыре обруча.
    m = Soft(7)
    n, h, r0 = 13, 0.88, 0.272
    prof = [(0.80, 0.94), (0.90, 1.0), (0.985, 0.985), (1.05, 0.88), (1.20, 0.50), (1.05, 0.12), (0.985, 0.0)]
    seg = n * 3
    th = np.arange(seg) * 2 * np.pi / seg
    k = np.tile([0.935, 1.0, 1.0], n)
    V = np.concatenate([np.stack([np.cos(th) * r0 * q * (k if i > 1 else 1), np.full(seg, y * h), -np.sin(th) * r0 * q * (k if i > 1 else 1)], 1) for i, (q, y) in enumerate(prof)])
    F = [f for i in range(len(prof) - 1) for j in range(seg) for f in ([i * seg + j, (i + 1) * seg + j, (i + 1) * seg + (j + 1) % seg], [i * seg + j, (i + 1) * seg + (j + 1) % seg, i * seg + (j + 1) % seg])]
    T = V[np.array(F)]
    N, fn = np.zeros_like(V), np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    for a in range(3):
        np.add.at(N, np.array(F)[:, a], fn)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
    tone = [hx(0xC58449) * m.rng.uniform(0.90, 1.10) for _ in range(n)]
    ring = np.array([tone[((j + 1) // 3) % n] * (1.0 if j % 3 else [0.72, 0.68, 0.68]) for j in range(seg)])
    m.add(V, F, np.tile(ring, (len(prof), 1)), N, kind=18)
    m.dark(0, 0.9)
    for y in (0.13, 0.31, 0.69, 0.87):
        q = r0 * (1.0 + 0.20 * math.sin(y * math.pi)) * 1.02
        m.turned([0, y * h, 0], [(q * 0.95, -0.030), (q * 1.012, -0.020), (q * 1.012, 0.020), (q * 0.95, 0.030)], 0x8A878E, 20, 16)
    m.dark(1, 0.75)
    m.turned([0, h * 0.925, 0], [(r0 * 0.90, 0.0), (r0 * 0.88, 0.014), (0.0, 0.016)], 0xDCAE70, 13, 12)
    o["barrel"] = m
    m = Soft(8)
    for q in range(9):
        m.box([-0.72 + q * 0.18, 0.014, 0], [0.184, 0.034, 1.0], (TEAL, TEAL, CREAM, RED, CREAM)[q % 5], bev=0.2)
    for q in range(8):
        for sx in (-1, 1):
            m.box([sx * 0.855, 0.010, -0.42 + q * 0.12], [0.10, 0.018, 0.022], CREAM, bev=0)
    o["rug"] = m
    # Русская печь: белёная, устье аркой из кирпича, пояс изразцов, лежанка наверху.
    W = 0xF4EAD6
    m = Soft(9)
    m.pad([0, 0.46, 0.0], [1.70, 0.92, 1.46], W, 0.12, k=0.10, kind=30)
    m.pad([0.02, 0.98, 0.14], [1.60, 0.56, 1.16], W, 0.12, k=0.10, kind=30)
    m.pad([0, 0.925, -0.44], [1.76, 0.09, 0.66], 0xD9CBB2, 0.04, k=0.2, kind=13)
    cx, cy = -0.28, 0.98
    for i in range(8):
        a = math.pi * i / 7
        m.puff([cx + math.cos(a) * 0.29, cy + math.sin(a) * 0.21, -0.45], [0.145, 0.115, 0.10], 0xC9694A, R=rot([0, 0, 1], math.degrees(a)), bev=0.21, k=0.4, var=0.09)
    m.turned([cx, cy, -0.437], [(0.225, 0.0), (0.0, 0.004)], 0x3A2420, 16, R=rot([1, 0, 0], -90) @ np.diag([1.0, 1.0, 0.75]))
    for i in range(7):
        x = -0.69 + i * 0.23
        m.puff([x, 0.73, -0.735], [0.19, 0.19, 0.035], 0xFBF5E6, bev=0.2, k=0.15)
        m.turned([x, 0.73, -0.752], [(0.062, 0.0), (0.040, 0.012), (0.0, 0.014)], TEAL if i % 2 else 0x35557F, 8, R=rot([1, 0, 0], -90))
    m.box([cx, 0.30, -0.725], [0.60, 0.42, 0.03], 0x4A322A, bev=0.1)
    for i in range(6):
        x, y = cx - 0.18 + (i % 3) * 0.18, 0.19 + (i // 3) * 0.16
        m.tube([[x, y, -0.78], [x, y, -0.60]], 0.075, 8, 0x9A633C, caps=CUT)
    m.puff([0.10, 1.29, 0.14], [1.30, 0.10, 1.06], RED, bev=0.21, k=0.4).puff([-0.60, 1.31, 0.14], [0.32, 0.16, 0.62], 0xFBF3E2, bev=0.21, k=0.6)
    o["oven_big"] = m
    return o


def rom(p, sub=3):
    """Плавный замкнутый контур по точкам, как smooth() у набора."""
    p = np.asarray(p, float)
    a, b, c, d = np.roll(p, 1, 0), p, np.roll(p, -1, 0), np.roll(p, -2, 0)
    out = [b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a))) for t in np.arange(sub) / sub]
    return np.stack(out, 1).reshape(-1, 2)


def ears(p):
    """Треугольники плоского контура против часовой стрелки."""
    i, out = list(range(len(p))), []
    side = lambda a, b, c: (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    while len(i) > 3:
        best = None
        for k in range(len(i)):
            a, b, c = i[k - 1], i[k], i[(k + 1) % len(i)]
            if side(p[a], p[b], p[c]) <= 1e-12 or any(min(side(p[a], p[b], p[q]), side(p[b], p[c], p[q]), side(p[c], p[a], p[q])) >= -1e-12 for q in i if q not in (a, b, c)):
                continue
            w = np.linalg.norm(p[a] - p[c])
            if best is None or w < best[0]:
                best = (w, k)
        k = best[1] if best else 0
        out.append([i[k - 1], i[k], i[(k + 1) % len(i)]])
        i.pop(k)
    return out + [i]


class Kit(Plump):
    """Построители набора рендеров (soft/kit.gd, stuff.gd) теми же размерами и цветами, но с меньшим числом граней."""

    HAFT, IRON, EDGE, GOLD, ROPE = 0xC98A4B, 0x9AA7B5, 0xCFDBE6, 0xF0BF45, 0xE2C88E

    def plate(self, line, th, col, kind=0, bev=0.35, R=None, t=(0, 0, 0)):
        """Пластина по контуру в плоскости xy, край пухлый, толщина th по z."""
        p = np.asarray(line, float)
        if np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]) < 0:
            p = p[::-1]
        a, c = p - np.roll(p, 1, 0), np.roll(p, -1, 0) - p
        a, c = a / np.linalg.norm(a, axis=1, keepdims=True), c / np.linalg.norm(c, axis=1, keepdims=True)
        d = np.stack([a[:, 1] + c[:, 1], -a[:, 0] - c[:, 0]], 1)
        d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
        b, n = th * bev, len(p)
        # У острия фаска не шире самого острия: иначе края перехлёстываются и кончик выходит обрубком.
        away = np.where(d @ d.T < -0.2, np.linalg.norm(p[:, None] - p[None], axis=2), np.inf).min(1)
        ins = p - d * np.minimum(b, away * 0.42)[:, None]
        V = np.vstack([np.c_[ins, np.full(n, th / 2)], np.c_[p, np.full(n, th / 2 - b)], np.c_[p, np.full(n, b - th / 2)], np.c_[ins, np.full(n, -th / 2)]])
        N = np.vstack([np.c_[d * 0.45, np.ones(n)], np.c_[d, np.full(n, 0.35)], np.c_[d, np.full(n, -0.35)], np.c_[d * 0.45, -np.ones(n)]])
        F = [f for r in range(3) for i in range(n) for f in ([r * n + i, (r + 1) * n + i, (r + 1) * n + (i + 1) % n], [r * n + i, (r + 1) * n + (i + 1) % n, r * n + (i + 1) % n])]
        T = ears(ins)
        F += T + [[3 * n + q for q in f[::-1]] for f in T]
        R = np.eye(3) if R is None else R
        k = len(self.P)
        self.add(np.asarray(t, float) + V @ R.T, F, hx(col) if isinstance(col, int) else col, N @ R.T, kind=kind)
        return self.dark(k, 0.8)

    def haft(self, a, b, r=0.026, n=9):
        """Рукоять вдоль y: гладкая толстая сосиска с утолщением и скруглёнными концами."""
        l = b - a
        return self.limbs([[0, a, 0], [0, a + r * 0.25, 0], [0.002, a + r * 0.9, 0], [0.006, a + l * 0.14, 0], [-0.004, a + l * 0.5, 0], [0, b - r * 0.4, 0], [0, b, 0]], [r * 0.55, r * 1.12, r * 1.36, r * 1.05, r, r * 0.95, r * 0.55], self.HAFT, n, 25)

    def limbs(self, pts, rad, col, n=8, kind=0, k=None, sq=1.0):
        """Гладкая кишка по точкам, концы закрыты куполом: последнее кольцо сходится в точку."""
        n = round(n * self.FINE) if n > 7 else n
        pts, rad = np.asarray(pts, float), list(np.broadcast_to(np.asarray(rad, float), (len(pts),)))
        a, b = pts[0] - pts[1], pts[-1] - pts[-2]
        pts = np.vstack([pts[0] + a / (np.linalg.norm(a) + 1e-9) * rad[0] * 0.35, pts, pts[-1] + b / (np.linalg.norm(b) + 1e-9) * rad[-1] * 0.35])
        i = len(self.P)
        cols = [col[0], *col, col[-1]] if isinstance(col, (list, tuple)) else col
        Mesh.tube(self, pts, [rad[0] * 0.02, *rad, rad[-1] * 0.02], n, cols, None, kind, 0.0, False, sq=sq)
        return self.dark(i, k)

    def ring(self, c, r, th, col, n=12, m=5, R=None, k=None, kind=0):
        """Бублик вокруг y: виток обвязки, край, обруч."""
        n = round(n * self.FINE)
        a, b = np.arange(n) * 2 * np.pi / n, np.arange(m) * 2 * np.pi / m
        O = np.stack([np.cos(a), a * 0, -np.sin(a)], 1)
        N = (O[:, None] * np.cos(b)[None, :, None] + np.array([0, 1.0, 0]) * np.sin(b)[None, :, None]).reshape(-1, 3)
        V = np.repeat(O * r, m, 0) + N * th
        F = [f for i in range(n) for j in range(m) for f in ([i * m + j, ((i + 1) % n) * m + j, ((i + 1) % n) * m + (j + 1) % m], [i * m + j, ((i + 1) % n) * m + (j + 1) % m, i * m + (j + 1) % m])]
        R = np.eye(3) if R is None else R
        i = len(self.P)
        self.add(np.asarray(c, float) + V @ R.T, F, (hx(col) if isinstance(col, int) else col) * self.rng.uniform(0.96, 1.04), N @ R.T, kind=kind)
        return self.dark(i, k)

    def wrap(self, y, n=4, r=0.031, th=0.011, col=None, x=0.0):
        for i in range(n):
            self.ring([x, y + i * th * 1.7, 0], r, th, col or self.ROPE, 10, 5, R=turn("z", 5 if i % 2 else -4), k=0.6)
        return self

    def turn(self, R, s=1.0, t=(0, 0, 0)):
        for i in range(len(self.P)):
            self.P[i], self.N[i] = self.P[i] @ R.T * s + np.asarray(t, float), self.N[i] @ R.T
        return self

    def fit(self, old, keep="xyz", s=None):
        """Встать на место прежней модели: тот же наибольший размер, та же середина, тот же низ."""
        a, b = self.arrays()[0], old.arrays()[0]
        lo, hi, l2, h2 = a.min(0), a.max(0), b.min(0), b.max(0)
        s = s or float((h2 - l2).max() / (hi - lo).max())
        t = (l2 + h2) / 2 - (lo + hi) / 2 * s
        t[1] = l2[1] - lo[1] * s
        for i, c in enumerate("xyz"):
            if c not in keep:
                t[i] = 0.0
        return self.turn(np.eye(3), s, t)


def path(pts, fine=4):
    """Плавная линия через точки."""
    p = np.asarray(pts, float)
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1 : i + 3]
        for t in np.arange(fine) / fine:
            out.append(b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a))))
    return np.array([*out, p[-1]])


def craft(kind, metal, old):
    """Инструмент набора: рукоять-сосиска, пухлое железо с ясной заточкой, верёвка. Кладётся на место прежнего, хват у нуля."""
    k = Kit(3)
    c = METAL[metal] if metal != "iron" else Kit.IRON
    e = np.clip(hx(c) * 1.05 + 0.16, 0, 1) if metal != "iron" else hx(Kit.EDGE)
    g, c = 0 if metal == "stone" else 16, hx(c)
    box = lambda p, size, col: k.rbox(p, size, col, 0.026, kind=g, var=0)
    if kind == "axe":
        k.haft(-0.34, 0.36)
        y = 0.27
        box([0.01, y, 0], [0.105, 0.105, 0.078], c)
        k.plate(rom([[0.03, 0.046], [0.12, 0.06], [0.20, 0.125], [0.235, 0.0], [0.20, -0.135], [0.115, -0.062], [0.03, -0.046]], 2), 0.044, c, g, t=[0, y, 0])
        a = np.linspace(-1, 1, 7)
        k.plate(np.vstack([np.c_[0.252 - 0.045 * a * a, a * 0.128], np.c_[0.205 - 0.040 * a * a, a * 0.120][::-1]]), 0.050, e, g, 0.42, t=[0, y, 0])
        k.wrap(0.12)
    elif kind == "pick":
        k.haft(-0.36, 0.36)
        y = 0.315
        box([0, y, 0], [0.12, 0.09, 0.085], c)
        for s in (-1, 1):
            k.limbs([[s * 0.04, y, 0], [s * 0.14, y - 0.004, 0], [s * 0.23, y - 0.040, 0], [s * 0.262, y - 0.066, 0]], [0.040, 0.036, 0.027, 0.0215], c, 9, g, 0.6)
            k.limbs([[s * 0.255, y - 0.060, 0], [s * 0.280, y - 0.084, 0], [s * 0.305, y - 0.112, 0]], [0.0235, 0.0185, 0.011], e, 9, g, 0.75)
        k.wrap(0.16)
    elif kind in ("shovel", "hoe"):
        k.haft(-0.45, 0.42, 0.025)
        if kind == "shovel":
            k.limbs([[-0.085, -0.455, 0], [-0.078, -0.455, 0], [0.078, -0.455, 0], [0.085, -0.455, 0]], [0.018, 0.028, 0.028, 0.018], Kit.HAFT, 9, 25)
            k.plate(rom([[-0.125, 0.44], [-0.135, 0.62], [-0.075, 0.75], [0, 0.79], [0.075, 0.75], [0.135, 0.62], [0.125, 0.44], [0.0, 0.415]], 2), 0.040, c, g, 0.4)
            k.limbs([[0, 0.33, 0], [0, 0.46, 0.010], [0, 0.62, 0.016]], [0.038, 0.034, 0.012], c * 0.88, 9, g, 0.6)
        else:
            k.limbs([[-0.03, 0.40, 0], [0.045, 0.40, 0], [0.09, 0.385, 0]], [0.036, 0.034, 0.024], c * 0.88, 9, g, 0.6)
            k.plate(rom([[0.055, 0.090], [0.17, 0.112], [0.19, 0.0], [0.17, -0.112], [0.055, -0.090]], 2), 0.034, c, g, 0.4, R=turn("z", -38) @ turn("x", 90), t=[0.03, 0.42, 0])
        k.wrap(0.24, 3)
    elif kind == "hammer":
        k.haft(-0.24, 0.24, 0.024)
        box([0, 0.20, 0], [0.13, 0.090, 0.088], c)
        k.turned([0.055, 0.20, 0], [(0.0, 0.0), (0.046, 0.0), (0.056, 0.012), (0.056, 0.044), (0.044, 0.056), (0.0, 0.058)], e, 12, g, R=turn("z", -90)).dark(len(k.P) - 1, 0.75)
        box([-0.10, 0.20, 0], [0.10, 0.080, 0.042], c * 0.92)
        k.wrap(0.05, 3)
    elif kind == "knife":
        k.limbs([[0, -0.13, 0], [0, -0.122, 0], [0, -0.06, 0], [0, 0.01, 0]], [0.017, 0.026, 0.023, 0.025], Kit.HAFT, 9, 25)
        k.puff([0, 0.018, 0], [0.075, 0.026, 0.040], Kit.GOLD if metal != "stone" else Kit.ROPE, bev=0.24, k=0.3, kind=g)
        k.plate(rom([[-0.027, 0.03], [-0.030, 0.14], [-0.018, 0.235], [0.012, 0.275], [0.030, 0.19], [0.028, 0.03]], 3), 0.022, e if metal != "stone" else c, g, 0.42)
    elif kind == "saw":
        x = np.linspace(0.74, 0.10, 17)
        k.plate([[0.10, 0.075], [0.74, 0.030], [0.755, -0.028], *[[q, -0.035 - 0.055 * i / 16 - (0.020 if i % 2 else 0)] for i, q in enumerate(x)]], 0.018, e, g, 0.3)
        k.ring([0.02, 0, 0], 0.078, 0.026, Kit.HAFT, 12, 7, R=turn("x", 90), kind=25)
        k.puff([0.115, 0, 0], [0.07, 0.17, 0.040], Kit.HAFT, bev=0.22, k=0.3, kind=25)
        for y in (-0.045, 0.045):
            k.ball([0.12, y, 0.021], [0.012, 0.012, 0.007], Kit.GOLD, k=1, kind=16)
        k.turn(turn("z", 90))  # полотно вдоль y, зубья в -x
        k.turn(turn("y", -90))
    elif kind == "spear":
        k.haft(-0.62, 0.92, 0.021, 8)
        k.plate(rom([[0.0, 1.11], [0.036, 1.0], [0.030, 0.935], [0.0, 0.905], [-0.030, 0.935], [-0.036, 1.0]], 3), 0.036, e if metal != "stone" else c, g, 0.45)
        k.limbs([[0, 0.84, 0], [0, 0.90, 0], [0, 0.98, 0]], [0.026, 0.024, 0.010], c * 0.88, 8, g, 0.6)
        k.wrap(0.79, 3, 0.026, 0.010)
    elif kind == "sickle":
        k.limbs([[0, -0.13, 0], [0, -0.122, 0], [0, -0.06, 0], [0, 0.03, 0]], [0.017, 0.027, 0.023, 0.025], Kit.HAFT, 9, 25)
        a = np.linspace(-0.15, 2.75, 13)
        w = np.interp(np.linspace(0, 1, 13), np.linspace(0, 1, 9), [0.014, 0.019, 0.022, 0.024, 0.024, 0.021, 0.017, 0.011, 0.002])
        O = np.c_[0.115 - 0.125 * np.cos(a), 0.05 + 0.155 * np.sin(a)]
        d = np.c_[-np.cos(a), np.sin(a)]
        k.plate(np.vstack([O + d * w[:, None] * 0.3, (O - d * w[:, None] * 1.7)[::-1]]), 0.022, e if metal != "stone" else c, g, 0.4)
        k.wrap(0.03, 2, 0.026, 0.009)
    if kind != "saw":
        k.turn(turn("y", 90))  # у набора лезвие в +x, в игре - вперёд, в -z
    return k.fit(old, "xy" if kind in ("shovel", "spear", "saw") else "y")


def boulder(m, c, r, col, seed=1, n=10, rows=6, cuts=7, k=0.55, kind=0):
    """Валун набора: шар с мягко срезанными боками, гладкий."""
    if n > 8:
        n, rows = round(n * m.FINE), round(rows * m.FINE)
    g = np.random.default_rng(seed)
    D = g.normal(size=(cuts, 3))
    D /= np.linalg.norm(D, axis=1, keepdims=True)
    h = g.uniform(0.72, 0.94, cuts)
    a, b = np.arange(1, rows) * np.pi / rows, np.arange(n) * 2 * np.pi / n
    V = np.vstack([[[0, 1, 0]], np.stack([np.outer(np.sin(a), np.cos(b)), np.repeat(np.cos(a)[:, None], n, 1), -np.outer(np.sin(a), np.sin(b))], -1).reshape(-1, 3), [[0, -1, 0]]])
    for d, q in zip(D, h):
        x = V @ d - q
        V = V - np.outer(np.where(x > 0.16, x, np.where(x > -0.16, (x + 0.16) ** 2 / 0.64, 0)), d)
    e = len(V) - 1
    F = [[0, 1 + j, 1 + (j + 1) % n] for j in range(n)] + [[e, e - n + (j + 1) % n, e - n + j] for j in range(n)]
    F += [f for i in range(rows - 2) for j in range(n) for f in ([1 + i * n + j, 1 + (i + 1) * n + j, 1 + (i + 1) * n + (j + 1) % n], [1 + i * n + j, 1 + (i + 1) * n + (j + 1) % n, 1 + i * n + (j + 1) % n])]
    i = len(m.P)
    m.add(np.asarray(c, float) + V * np.asarray(r, float), F, (hx(col) if isinstance(col, int) else col) * m.rng.uniform(0.95, 1.05), kind=kind)
    return m.dark(i, k)


def heap(cols, r=0.19, h=0.15, n=11, seed=1, size=(0.36, 0.46), kind=0):
    """Горка мягких круглых комьев: внизу кольцо, на нём кольцо поменьше, сверху один-два. Каждый ком своего тона."""
    m = Kit(seed)
    g = np.random.default_rng(seed)
    cols = cols if isinstance(cols, (list, tuple)) else (cols,)
    low, mid = round(n * 0.55), round(n * 0.30)
    spot = [(0, 0, 0.10, 1.35)]  # середина горки, чтобы не было дыры
    for k, count, rad, y, s in ((0, low, 0.66, 0.0, 1.0), (1, mid, 0.34, 0.42, 0.95), (2, n - low - mid, 0.09, 0.78, 0.86)):
        for i in range(count):
            a = (i + g.uniform(-0.18, 0.18)) * 2 * np.pi / count + k * 0.9
            spot.append((np.cos(a) * rad * g.uniform(0.92, 1.08), np.sin(a) * rad * g.uniform(0.92, 1.08), y, s))
    for i, (x, z, y, s) in enumerate(spot):
        e = r * g.uniform(*size) * s
        c = hx(cols[int(g.integers(len(cols)))]) * g.uniform(0.90, 1.10)
        boulder(m, [x * r, y * h + e * 0.78, z * r], [e * g.uniform(1.0, 1.14), e * g.uniform(0.80, 0.90), e * g.uniform(0.98, 1.10)], c, seed * 31 + i, 8, 5, 2, 0.8, kind)
    return m


def mound(col, r=0.19, h=0.13, seed=1):
    """Мука, соль, порох: мягкий холмик с парой комочков."""
    m = Kit(seed).turned([0, 0, 0], [(r * 1.0, 0.0), (r * 0.98, h * 0.10), (r * 0.80, h * 0.40), (r * 0.50, h * 0.76), (r * 0.20, h * 0.97), (0.0, h)], col, 14)
    m.dark(0, 0.9)
    for x, z, e in ((0.86, 0.35, 0.20), (-0.55, 0.80, 0.16), (-0.80, -0.45, 0.13)):
        boulder(m, [x * r, e * r * 0.7, z * r], [e * r * 1.1, e * r * 0.85, e * r], col, 3, 8, 5, 1, 0.85)
    return m


def stuff(o):
    """Мелкие вещи один в один с рендерами набора; место и размер - от прежних моделей."""
    n = {}
    for k in ("axe", "pick", "shovel", "hoe", "hammer", "knife", "saw", "spear", "sickle"):
        for mt in METAL:
            if f"{k}_{mt}" in o:
                n[f"{k}_{mt}"] = craft(k, mt, o[f"{k}_{mt}"])
    BACK, FWD = turn("y", 90), turn("y", -90)
    HAFT, IRON, EDGE, GOLD, ROPE_ = Kit.HAFT, Kit.IRON, Kit.EDGE, Kit.GOLD, Kit.ROPE
    # Лук: дуга с красной обмоткой, тетива к себе.
    m = Kit(1)
    y = np.linspace(-0.62, 0.62, 13)
    a = np.abs(y) / 0.62
    m.limbs(np.c_[-0.17 * (1 - a * a) + 0.045 * ss(0.82, 1.0, a), y, y * 0], 0.026 - 0.014 * a, 0xA9683A, 8, 25)
    m.wrap(-0.055, 7, 0.026, 0.010, 0xB5452F, x=-0.168)
    m.tube([[0.028, -0.59, 0], [0.028, 0.59, 0]], 0.0055, 4, 0xF3EAD2)
    n["bow"] = m.turn(FWD, 1.0, [0, 0, 0.17])
    # Стрела.
    m = Kit(1)
    m.tube([[0, -0.36, 0], [0, 0.34, 0]], 0.010, 6, HAFT)
    m.plate(rom([[-0.030, 0.33], [0, 0.44], [0.030, 0.33], [0, 0.35]], 2), 0.018, EDGE, 16)
    for s in (-1, 1):
        m.plate([[s * 0.006, -0.20], [s * 0.040, -0.26], [s * 0.040, -0.35], [s * 0.006, -0.33]], 0.010, 0xD95F43)
    n["arrow"] = m.turn(turn("x", -90)).fit(o["arrow"], "z")
    # Мушкет: пухлое ложе с прикладом, латунь.
    m = Kit(1)
    m.plate(rom([[-0.57, 0.025], [-0.36, 0.050], [0.05, 0.045], [0.42, 0.040], [0.45, 0.0], [0.42, -0.035], [0.05, -0.042], [-0.18, -0.050], [-0.36, -0.098], [-0.57, -0.150]], 2), 0.074, 0xA9683A, 12, 0.30)
    m.limbs([[-0.12, 0.052, 0], [0.30, 0.052, 0], [0.70, 0.052, 0]], [0.034, 0.029, 0.026], 0x7E8894, 9, 16)
    m.turned([0.70, 0.052, 0], [(0.026, -0.02), (0.036, -0.012), (0.038, 0.012), (0.030, 0.034), (0.017, 0.036), (0.013, 0.012), (0.0, 0.012)], 0xE4B541, 10, 16, R=turn("z", -90))
    for x in (0.12, 0.36):
        m.puff([x, 0.022, 0], [0.042, 0.112, 0.086], GOLD, bev=0.2, k=0.2, kind=16)
    m.puff([-0.10, 0.035, 0.036], [0.15, 0.060, 0.018], GOLD, bev=0.3, k=0.3, kind=16)
    m.limbs([[-0.13, 0.055, 0.045], [-0.155, 0.105, 0.045], [-0.115, 0.125, 0.045]], [0.012, 0.014, 0.012], IRON, 6, 16)
    a = np.linspace(0, np.pi, 6)
    m.tube(np.c_[-0.17 + 0.062 * np.cos(a), -0.045 - 0.050 * np.sin(a), a * 0], 0.009, 5, GOLD, kind=16)
    m.puff([-0.572, -0.062, 0], [0.034, 0.185, 0.082], GOLD, bev=0.2, k=0.2, kind=16)
    n["musket"] = m.turn(BACK).fit(o["musket"], "yz")
    # Факел: светлая рукоять, тёмная пакля под обвязкой.
    m = Kit(1).haft(-0.25, 0.22)
    m.turned([0, 0.19, 0], path([(0.026, 0.0), (0.052, 0.012), (0.058, 0.06), (0.054, 0.108), (0.032, 0.134), (0.0, 0.140)], 2), 0x6B4A33, 13)
    m.wrap(0.205, 3, 0.056, 0.012, 0x8A6A48)
    n["torch"] = m.fit(o["torch"], "y")
    # Рулон ткани, бухта, слитки, монеты, кирпич, камни.
    for k, c, t in (("cloth", 0xC94F3A, 0xF1DDB0), ("leather", 0x9A6236, 0xE2C88E)):
        m = Kit(2)
        for i in range(3):
            R = turn("y", 1.7 * (i - 1))
            m.rbox([0.006 * i, 0.030 + i * 0.050, 0.004 * (i % 2)], [0.30, 0.054, 0.22], c, 0.026, R=R)
            for x in (-0.10, 0.10):
                m.puff(np.array([0.006 * i, 0.030 + i * 0.050, 0.004 * (i % 2)]) + R @ np.array([x, 0, 0]), [0.030, 0.0590, 0.2270], t, R=R, bev=0.12, k=0.1, var=0.0)
        n[k] = m.fit(o[k])
    m = Kit(2)
    for i in range(4):
        m.ring([0.004 * (i % 2), 0.020 + i * 0.034, 0], 0.13, 0.021, hx(ROPE_) * (1 - 0.06 * (i % 2)), 14, 6)
    m.limbs([[0.13, 0.13, 0], [0.18, 0.075, 0.05], [0.22, 0.02, 0.10], [0.23, 0.018, 0.17]], 0.019, ROPE_, 6)
    n["rope"] = m.fit(o["rope"])
    m = Kit(2)
    for x, z, h in ((-0.022, 0.0, 4), (0.022, 0.018, 2), (0.012, -0.034, 1)):
        for i in range(h):
            m.turned([x + 0.003 * (i % 2), i * 0.0135, z], [(0.031, 0.0), (0.034, 0.004), (0.034, 0.010), (0.031, 0.0135), (0.0, 0.0125)], hx(GOLD) * (1 - 0.05 * (i % 2)), 10, 16)
            m.dark(len(m.P) - 1, 0.7)
    n["coin"] = m.fit(o["coin"])
    for k in ("copper", "tin", "bronze", "iron", "steel", "gold"):
        c = {"copper": 0xE08A52, "gold": GOLD, "iron": IRON, "steel": EDGE, "bronze": 0xDDAC48, "tin": 0xC9CCD8}[k]
        m = Kit(1).rbox([0, 0, 0], [0.24, 0.075, 0.12], c, 0.020, kind=16, var=0)
        P = m.P[0]
        f = 1 - 0.20 * (P[:, 1] / 0.075 + 0.5)
        P[:, 0] *= 0.5 + 0.5 * f
        P[:, 2] *= f
        n[f"ingot_{k}"] = m.fit(o[f"ingot_{k}"])
    for k, c in (("brick", 0xC9583C), ("brick_raw", 0xA8744F), ("adobe", 0xD0A46C)):
        n[k] = Kit(1).rbox([0, 0, 0], [0.25, 0.105, 0.125], c, 0.026).fit(o[k])
    n["stone"] = boulder(Kit(5), [0, 0, 0], [0.13, 0.10, 0.115], 0xB9B2A6, 3, 14, 9, 5, 0.85, 13).fit(o["stone"])
    m = boulder(Kit(6), [0, 0.03, 0], [0.055, 0.037, 0.045], 0xB9B2A6, 3, 8, 5)
    n["pebble"] = boulder(m, [0.08, 0.022, 0.05], [0.035, 0.025, 0.03], 0xA9A39A, 4, 7, 5)
    n["flint"] = boulder(boulder(Kit(6), [0, 0.05, 0], [0.075, 0.05, 0.055], 0x5A5F66, 8, 9, 6), [0.09, 0.03, 0.04], [0.045, 0.028, 0.03], 0x70767E, 9, 7, 5)
    n["charcoal"] = boulder(boulder(boulder(Kit(6), [0, 0.05, 0], [0.075, 0.05, 0.06], 0x34313A, 8, 9, 6), [0.08, 0.03, 0.05], 0.035, 0x3B3840, 9, 7, 5), [-0.06, 0.03, 0.07], 0.032, 0x2E2B33, 2, 7, 5)
    for k, c in (("copper", (0xE08A52, 0x5FAE94, 0xE08A52)), ("tin", (0xC9CCD8,) * 3), ("iron", (0xC06A48, 0x9AA7B5, 0xC06A48)), ("gold", (GOLD,) * 3), ("coal", (0x3B3840, 0x2E2B33, 0x3B3840)), ("sulfur", (0xECDF55,) * 3), ("saltpeter", (0xF6F0E2,) * 3)):
        m = boulder(Kit(11), [0, 0, 0], [0.115, 0.092, 0.10], 0xB9B2A6 if k != "coal" else 0x8A8490, 11, 12, 7, 8, kind=13)
        for q, (d, e) in enumerate((((0.55, 0.62, 0.42), 0.052), ((-0.62, 0.40, 0.55), 0.044), ((0.05, 0.50, -0.80), 0.048), ((-0.25, 0.92, -0.05), 0.040), ((0.90, -0.05, -0.30), 0.040))):
            boulder(m, np.array(d) * [0.108, 0.086, 0.094], [e, e * 0.86, e], c[q % 3], q + 2, 8, 5, 4, 0.7, 16 if k in ("copper", "gold", "tin") else 0)
        n[f"ore_{k}"] = m.fit(o[f"ore_{k}"])
    # Россыпи: комья пластилина, у каждого свой тон.
    for k, c in (("dirt", (0x8F5E3D, 0x9A6844, 0x855636)), ("mud", (0x6E4B34, 0x7A553B, 0x644430)), ("clay", (0xB9744C, 0xC58058, 0xAE6A44)), ("sand", (0xE2C487, 0xEBCF97, 0xD9B977)), ("snow", (0xF2F6FB, 0xFFFFFF, 0xE8EFF8)), ("mortar", (0xB4ADA0, 0xBFB8AB))):
        n[k] = heap(c, seed=len(k) + ord(k[0]) % 7).fit(o[k])
    n["gravel"] = heap(ROCKS + (0x9A938A,), n=17, size=(0.22, 0.34), seed=4, kind=13).fit(o["gravel"])
    for k, c in (("ash", 0x9C9893), ("lime", 0xF0EADC), ("flour", 0xF8F1E2), ("gunpowder", 0x46423F), ("salt", 0xFAF8F4), ("grain", 0xE2BA5E), ("tea", 0x5E7F3E)):
        n[k] = mound(c, seed=len(k)).fit(o[k])
    # Кристаллы: пухлые шестигранники с белёсой макушкой.
    m = Kit(3)
    for q, (d, h, r) in enumerate((((0, 1, 0), 0.19, 0.032), ((0.55, 1, 0.1), 0.15, 0.027), ((-0.5, 1, 0.3), 0.14, 0.026), ((-0.1, 1, -0.6), 0.135, 0.025), ((0.15, 1, 0.65), 0.11, 0.023))):
        i = len(m.P)
        w = hx(0x9B7BEA)
        rows = [(-0.03, 0.80), (0.40 * h, 1.0), (0.74 * h, 0.95), (0.80 * h, 0.80), (0.99 * h, 0.12), (h, 0.0)]
        Mesh.tube(m, [[0, y, 0] for y, _ in rows], [r * v for _, v in rows], 6, [w + (1 - w) * 0.45 * float(ss(0.2, 1.0, y / h)) for y, _ in rows], None, 16)
        d = np.array(d, float) / np.linalg.norm(d)
        u = np.cross([0, 1.0, 0], d)
        R = rot(u, math.degrees(math.acos(d[1]))) if np.linalg.norm(u) > 1e-6 else np.eye(3)
        m.P[i], m.N[i] = m.P[i] @ R.T + d * [0.05, 0.0, 0.05], m.N[i] @ R.T
        m.dark(i, 0.75)
    n["crystal"] = m.fit(o["crystal"])
    # Еда.
    for k, c in (("apple", 0xD8483A), ("tomato", 0xE0502F), ("orange", 0xF09A35)):
        r = 0.052
        m = Kit(2).turned([0, 0, 0], [(0.0, -r * 0.78), (r * 0.45, -r * 0.92), (r * 0.90, -r * 0.42), (r * 1.02, r * 0.12), (r * 0.82, r * 0.66), (r * 0.38, r * 0.88), (r * 0.12, r * 0.74), (0.0, r * 0.62)], c, 14)
        m.dark(0, 0.8)
        if k != "orange":
            m.limbs([[0, r * 0.62, 0], [r * 0.12, r * 1.28, 0]], [0.006, 0.0075], 0x6B4A2C, 6)
        else:
            m.turned([0, r * 0.68, 0], [(0.010, 0.0), (0.006, 0.006), (0.0, 0.006)], 0x7FA548, 6)
        m.plate(rom([[-r * 0.4, 0], [0, r * 0.24], [r * 0.5, 0], [0, -r * 0.24]], 2), 0.012, 0x7FB449, R=turn("x", 69), t=[r * 0.45, r * (1.12 if k != "orange" else 0.9), 0])
        n[k] = m.fit(o[k], s=1.0)
    m = Kit(2)
    boulder(m, [0, 0.068, 0], [0.21, 0.085, 0.115], 0xC9813F, 1, 14, 8, 0, 0.6)
    for i in range(4):
        x = -0.115 + i * 0.076
        m.limbs([[x - 0.018, 0.125, -0.062], [x + 0.004, 0.152, 0], [x + 0.026, 0.125, 0.062]], [0.012, 0.021, 0.012], 0xF0CF95, 7, k=0.8, sq=0.7)
    n["bread"] = m.fit(o["bread"])
    for k, (a, b, c) in {"fish_perch": (0x6E8F56, 0xEFE3CD, 0xE08A52), "fish_salmon": (0x5F8FA6, 0xEFE3CD, 0xE08A52), "fish_cod": (0x8F8265, 0xF2E8D2, 0xC9925A), "fish_tropic": (0x3C8FD0, 0xF6DC58, 0xF0A030)}.items():
        n[k] = fishy(a, b, c, 1.3 if k == "fish_tropic" else 1.0).turn(FWD).fit(o[k], "yz")
    for k, c, f in (("meat", 0xC4473D, 0xF6E2CD), ("meat_cooked", 0x9A5830, 0xE0B06A), ("meat_burnt", 0x3A302C, 0x4A3E38)):
        m = boulder(Kit(4), [0, 0.055, 0], [0.165, 0.062, 0.115], c, 4, 14, 7, 5, 0.6)
        a = np.linspace(-1.5, 1.7, 9)
        m.limbs(np.c_[np.cos(a) * 0.150, 0.066 + 0.012 * np.sin(a * 3), np.sin(a) * 0.105], [0.010, 0.024, 0.027, 0.028, 0.028, 0.028, 0.027, 0.022, 0.010], f, 7)
        m.limbs([[-0.04, 0.085, 0.02], [0.02, 0.108, -0.01], [0.07, 0.098, -0.05]], [0.006, 0.010, 0.005], np.clip(hx(c) * 1.2 + 0.08, 0, 1), 5, sq=0.7)
        m.limbs([[-0.10, 0.065, 0], [-0.27, 0.075, 0.015]], [0.027, 0.024], 0xF4EAD6, 8)
        for s in (-1, 1):
            boulder(m, [-0.285, 0.076, 0.015 + s * 0.022], [0.031, 0.029, 0.029], 0xF4EAD6, 1, 8, 5, 0)
        n[k] = m.fit(o[k])
    # Котёл: пухлый, на трёх ножках, дужка.
    m = Kit(2)
    C = 0x59606B
    m.turned([0, 0, 0], [(0.0, 0.055), (0.13, 0.06), (0.205, 0.12), (0.228, 0.20), (0.205, 0.285), (0.182, 0.32), (0.208, 0.340), (0.205, 0.362), (0.182, 0.362), (0.168, 0.335), (0.165, 0.30)], C, 16, 16)
    m.turned([0, 0, 0], [(0.172, 0.302), (0.0, 0.312)], 0x3A3F47, 14, 0)
    for i in range(3):
        a = 2 * math.pi * i / 3 + 0.5
        m.limbs([[math.cos(a) * 0.14, 0.09, math.sin(a) * 0.14], [math.cos(a) * 0.175, 0.018, math.sin(a) * 0.175]], [0.030, 0.021], C, 7, 16)
    a = np.linspace(0, np.pi, 9)
    m.tube(np.c_[np.cos(a) * 0.213, 0.33 + np.sin(a) * 0.19, a * 0], 0.0125, 6, IRON, kind=16)
    n["cauldron"] = m.fit(o["cauldron"])
    # Фонарь: латунь и тёплое стекло.
    for k, glow in (("lantern", 0xFFDF93),):
        m = Kit(2)
        BR = 0xB98A3E
        m.turned([0, 0, 0], [(0.105, 0.0), (0.118, 0.012), (0.118, 0.034), (0.085, 0.052), (0.0, 0.052)], BR, 14, 16)
        m.turned([0, 0, 0], path([(0.045, 0.05), (0.088, 0.075), (0.100, 0.135), (0.088, 0.20), (0.050, 0.225)], 2), glow, 14, 0)
        m.dark(len(m.P) - 1, 1.0)
        m.turned([0, 0, 0], [(0.095, 0.215), (0.112, 0.220), (0.114, 0.232), (0.105, 0.249), (0.084, 0.271), (0.056, 0.288), (0.028, 0.298), (0.0, 0.301)], BR, 14, 16)
        for i in range(4):
            a = math.pi * 0.25 + i * math.pi * 0.5
            q = [0.104 + 0.010 * math.sin((y - 0.03) / 0.20 * math.pi) for y in (0.03, 0.13, 0.23)]
            m.tube([[math.cos(a) * r, y, math.sin(a) * r] for r, y in zip(q, (0.03, 0.13, 0.23))], 0.010, 7, BR, kind=16)
        a = np.linspace(0, np.pi, 11)
        m.tube(np.c_[np.cos(a) * 0.070, 0.285 + np.sin(a) * 0.085, a * 0], 0.009, 7, IRON, kind=16)
        n[k] = m.fit(o[k])
    return n


def fishy(back, belly, fin, tall=1.0):
    """Рыба набора: вдоль x, голова слева, лежит на боку."""
    m = Kit(5)
    prof = [(0.030, -0.225), (0.062, -0.17), (0.086, -0.08), (0.082, 0.02), (0.055, 0.11), (0.028, 0.17), (0.022, 0.20)]
    prof, n = path(prof, 2), 16
    b, c = hx(back), hx(belly)
    j = np.arange(n) * 2 * np.pi / n
    V = np.vstack([[[-0.235, 0, 0]], *[np.c_[np.full(n, x), np.cos(j) * r * 0.62, np.sin(j) * r * tall] for r, x in prof], [[0.205, 0, 0]]])
    e = len(V) - 1
    F = [[0, 1 + q, 1 + (q + 1) % n] for q in range(n)] + [[e, e - n + (q + 1) % n, e - n + q] for q in range(n)]
    F += [f for i in range(len(prof) - 1) for q in range(n) for f in ([1 + i * n + q, 1 + n + i * n + q, 1 + n + i * n + (q + 1) % n], [1 + i * n + q, 1 + n + i * n + (q + 1) % n, 1 + i * n + (q + 1) % n])]
    T = V[np.array(F[20])]
    if np.cross(T[1] - T[0], T[2] - T[0]) @ (T.mean(0) - [T.mean(0)[0], 0, 0]) < 0:
        F = [f[::-1] for f in F]
    m.add(V, F, b + (c - b) * ss(0.05, 0.55, np.r_[0, np.tile(np.sin(j), len(prof)), 0])[:, None], kind=16)
    m.dark(0, 0.8)
    R = turn("x", 90)
    m.plate(rom([[0.18, 0.0], [0.245, 0.085], [0.315, 0.095], [0.262, 0.0], [0.315, -0.095], [0.245, -0.085]], 2), 0.020, fin, R=R)
    m.plate(np.array(rom([[-0.09, -0.075], [-0.02, -0.135], [0.07, -0.115], [0.06, -0.06]], 2)) * [1, tall], 0.020, fin, R=R)
    m.plate(rom([[-0.03, 0.0], [0.03, 0.030], [0.075, 0.0], [0.03, -0.022]], 2), 0.016, fin, R=R, t=[-0.055, 0.052, 0.012])
    m.ball([-0.178, 0.030, -0.012], [0.020, 0.012, 0.020], 0xFDFAF2, k=1)
    m.ball([-0.180, 0.039, -0.012], [0.0115, 0.007, 0.0115], 0x1F1A1A, k=1)
    a = np.linspace(-1.1, 1.1, 5)
    m.tube(np.c_[-0.118 + 0.022 * np.cos(a), 0.050 - 0.010 * np.abs(a), np.sin(a) * 0.060], 0.0065, 4, b * 0.78)
    return m


def homely(o, n):
    """Очаг, тренога, наковальня, пугало, фонари, ведро - тем же пластилином. n - мелочи, готовые в stuff()."""
    W0, W1, W2 = WOOD
    IRON, DK = 0x8A94A0, 0x59606B
    f = {}
    m = Kit(1)
    for q in range(10):
        a = q * 0.628
        boulder(m, [math.cos(a) * 0.40, 0.045, math.sin(a) * 0.40], [0.125, 0.10, 0.10], ROCKS[q % 4], q + 1, 9, 6, 5, kind=13)
    f["hearth"] = m
    m = Kit(4)
    g = np.random.default_rng(4)
    for q in range(16):
        a, d = q * 2.4, 0.062 * math.sqrt(q + 0.4)
        e = g.uniform(0.036, 0.058)
        boulder(m, [math.cos(a) * d, 0.014 + e * 0.35, math.sin(a) * d], [e * 1.2, e * 0.8, e], 0xFFFFFF, q, 6, 4, 2, 1.0)
    f["coals"] = m
    m = Kit(2)
    for q in range(8):
        a = q * 0.785 + 0.2
        m.limb([math.cos(a) * 0.33, 0.045, math.sin(a) * 0.33], [-math.cos(a) * 0.05, 0.40, -math.sin(a) * 0.05], 0.042, 0.030, (0x8A5A38, 0x9A6842)[q % 2], 6)
    f["fire_wood"] = m
    m = Kit(3)
    for q in range(5):
        a, y = q * 1.256 + 0.5, 0.07 + 0.05 * (q % 3)
        d = np.array([math.cos(a), 0, math.sin(a)])
        m.limb(d * 0.36 + [0, y - 0.03, 0], -d * 0.22 + [0, y + 0.13, 0], 0.055, 0.048, (0x8A5A38, 0x9A6842)[q % 2], 6)
    f["fire_more"] = m
    m = Kit(1)
    for x in (-0.62, 0.62):
        m.limb([x, -0.1, 0], [x * 0.98, 1.14, 0], 0.036, 0.032, W0, 8).limb([x * 0.98, 1.05, 0], [x * 1.12, 1.25, 0], 0.024, 0.020, W0, 7)
    m.limb([-0.8, 1.15, 0], [0.8, 1.15, 0], 0.025, 0.025, W1, 8)
    f["spit"] = m
    m = Kit(1)
    for q, (x, z) in enumerate(((-0.45, -0.45), (0.45, -0.45), (0.45, 0.45), (-0.45, 0.45))):
        m.limb([x, 0.02, z], [-x * 0.10, 1.44, -z * 0.10], 0.040, 0.032, (W0, W2)[q % 2], 8)
    m.wrap(1.225, 4, 0.082, 0.017)
    m.tube([[0, 1.25, 0], [0, 0.80, 0]], 0.009, 5, IRON, kind=16)
    m.put(n["cauldron"], t=[0, 0.44, 0], s=1.22)
    f["tripod"] = m
    m = Kit(1)
    m.turned([0, 0, 0], [(0.245, 0.0), (0.262, 0.04), (0.250, 0.24), (0.255, 0.43), (0.235, 0.475)], 0xB0713F, 12, 18)
    m.turned([0, 0, 0], [(0.235, 0.475), (0.0, 0.480)], CUT, 12)
    m.dark(1, 1.0)
    for y in (0.10, 0.37):
        m.ring([0, y, 0], 0.255, 0.020, IRON, 12, 5, kind=16, k=0.7)
    m.rbox([0, 0.515, 0], [0.30, 0.08, 0.22], DK, 0.03, kind=16).rbox([0, 0.57, 0], [0.17, 0.10, 0.13], DK, 0.03, kind=16)
    m.rbox([0.02, 0.675, 0], [0.50, 0.15, 0.20], IRON, 0.04, kind=16)
    m.limbs([[-0.20, 0.700, 0], [-0.30, 0.705, 0], [-0.40, 0.725, 0], [-0.455, 0.740, 0]], [0.072, 0.062, 0.035, 0.012], IRON, 9, 16, 0.7)
    f["anvil"] = m
    m = Kit(1).limb([0, 0, 0], [0, 1.6, 0], 0.052, 0.045, W0, 8).limb([-0.55, 1.25, 0], [0.55, 1.25, 0], 0.042, 0.042, W1, 8)
    m.turned([0, 0, 0], [(0.0, 0.74), (0.225, 0.745), (0.245, 0.80), (0.215, 1.05), (0.20, 1.26), (0.12, 1.36), (0.05, 1.38)], 0xC94F3A, 12)
    m.P[-1][:, 2] *= 0.72
    for s in (-1, 1):
        m.limbs([[s * 0.15, 1.27, 0], [s * 0.27, 1.25, 0], [s * 0.38, 1.24, 0]], [0.085, 0.082, 0.095], 0xC94F3A, 8)
        for q in range(0, 4, 2):
            m.limb([s * 0.37, 1.25, 0], [s * 0.49, 1.20 + 0.03 * q, -0.04 + 0.03 * q], 0.012, 0.010, 0xE6C05A, 5)
    m.puff([0.06, 0.93, -0.165], [0.13, 0.13, 0.02], 0x4F8F8A, bev=0.2, k=0.3)
    boulder(m, [0, 1.57, 0], [0.155, 0.165, 0.15], 0xE8CF8E, 1, 12, 8, 0, 0.7)
    m.wrap(1.40, 2, 0.085, 0.016)
    for s in (-1, 1):
        m.ball([s * 0.055, 1.60, -0.135], [0.022, 0.026, 0.014], 0x3A2A22, k=1)
    m.put(cloth_item("hat", 0xE2BE62, 0xC94F3A), t=[0, 1.67, 0], s=1.2)
    f["scarecrow"] = m
    # Печь: пухлый кирпич, плита, труба из серых камней вперевязку с крышкой, как у домов набора.
    m = Kit(4)
    BR = (0xC9694A, 0xBC5E42, 0xD67A58)
    m.box([0, 0.44, 0], [0.80, 0.86, 0.80], 0x9A8E7E, bev=0.02, kind=13).box([0, 0.33, -0.405], [0.30, 0.44, 0.02], 0x2A1C18, bev=0)
    for q in range(4):
        for i in range(12):
            side, k = i // 3, i % 3
            if side == 0 and k == 1 and q < 3:
                continue
            u = -0.31 + k * 0.31 + (0.05 if q % 2 else -0.05)
            c = {0: [u, 0, -0.42], 1: [0.42, 0, u], 2: [u, 0, 0.42], 3: [-0.42, 0, u]}[side]
            c[1] = 0.12 + q * 0.215
            m.pad(c, [0.30, 0.205, 0.12] if side % 2 == 0 else [0.12, 0.205, 0.30], BR[(i * 5 + q * 3) % 3], 0.040, k=0.25, var=0.05)
    m.pad([0, 0.60, -0.46], [0.46, 0.09, 0.12], ROCKS[1], 0.035, k=0.2, kind=13).pad([0, 0.03, -0.52], [0.48, 0.07, 0.24], ROCKS[0], 0.030, k=0.2, kind=13)
    m.rbox([0, 0.905, 0], [1.0, 0.09, 1.0], ROCKS[3], 0.040, kind=13)
    m.turned([-0.14, 0.948, -0.12], [(0.16, 0.0), (0.155, 0.010), (0.0, 0.012)], 0x4C5058, 14, 16)
    for q in range(11):
        for e in (-1, 1):
            c = [0.18 + (0 if q % 2 else e * 0.098), 1.06 + q * 0.25, 0.20 + (e * 0.098 if q % 2 else 0)]
            m.pad(c, [0.39 if q % 2 else 0.192, 0.246, 0.192 if q % 2 else 0.39], ROCKS[(q * 3 + e) % 4], 0.055, R=turn("y", (q * 37 % 7) - 3), k=0.28, var=0.06, kind=13)
    m.rbox([0.18, 3.71, 0.20], [0.54, 0.11, 0.54], ROCKS[1], 0.045, kind=13)
    f["stove"] = m
    L = n["lantern"]
    f["lantern_post"] = Kit(1).limb([0, 0.02, 0], [0, 2.1, 0], 0.075, 0.058, W0, 10).limb([0, 1.93, 0], [0, 2.07, -0.38], 0.034, 0.030, W2, 8).put(L, t=[0, 1.78, -0.36], s=1.0)
    f["lantern_wall"] = Kit(1).puff([0, 0.0, 0.02], [0.10, 0.24, 0.045], W0, bev=0.2, k=0.2).limb([0, 0.08, 0.02], [0, 0.12, -0.16], 0.016, 0.014, IRON, 6).put(L, t=[0, -0.15, -0.16])
    # Ведро: клёпки и два железных обруча, дужка с деревянной хваткой.
    for k, c in (("bucket", None), ("bucket_water", 0x5FC0CF), ("bucket_milk", 0xF6F2EA)):
        m = Kit(2)
        staves(m, [(0.150, 0.0), (0.176, 0.24), (0.190, 0.34)], 11, 0xC98A4B, 0.016)
        for y, r in ((0.075, 0.163), (0.265, 0.185)):
            m.turned([0, y, 0], [(r * 0.95, -0.026), (r * 1.03, -0.016), (r * 1.03, 0.016), (r * 0.95, 0.026)], IRON, 14, 16)
            m.dark(len(m.P) - 1, 0.7)
        y, r = (0.275, 0.178) if c else (0.03, 0.150)
        m.turned([0, y, 0], [(r, 0.0), (0.0, 0.002)], c or 0xB0713F, 12, 26 if c and k == "bucket_water" else 0)
        m.dark(len(m.P) - 1, 1.0 if c else 0.6)
        a = np.linspace(0, np.pi, 9)
        m.tube(np.c_[np.cos(a) * 0.195, 0.31 + np.sin(a) * 0.20, a * 0], 0.012, 6, IRON, kind=16)
        m.limb([-0.055, 0.505, 0], [0.055, 0.505, 0], 0.025, 0.025, 0xC98A4B, 8)
        f[k] = m.fit(o[k])
    # Шкура, шерсть, вязанка.
    m = Kit(9)
    ang = np.linspace(0, 2 * np.pi, 17)[:-1]
    m.plate(rom(np.c_[np.cos(ang), np.sin(ang)] * np.array([0.30, 0.22, 0.18, 0.30, 0.24, 0.18, 0.18, 0.30, 0.32, 0.22, 0.18, 0.30, 0.24, 0.18, 0.18, 0.30])[:, None] * [1, 0.78], 1), 0.030, 0xB0713F, bev=0.42, R=turn("x", -90), t=[0, 0.016, 0])
    m.plate(np.c_[np.cos(ang) * 0.11, np.sin(ang) * 0.075], 0.036, 0x8A5530, bev=0.4, R=turn("x", -90), t=[0.02, 0.016, 0.01])
    f["hide"] = m
    m = Kit(3)
    for x, y, z, r in ((0, 0.065, 0, 0.075), (0.065, 0.055, 0.02, 0.055), (-0.06, 0.055, 0.03, 0.055), (0.02, 0.055, -0.055, 0.055), (-0.03, 0.06, 0.055, 0.052), (0.02, 0.105, 0.01, 0.055), (-0.04, 0.095, -0.03, 0.048)):
        boulder(m, [x, y, z], r, 0xF6F0E2, 1, 8, 5, 0, 0.65)
    f["wool"] = m
    m = Kit(2)
    for q, (x, y) in enumerate(((-0.055, 0.035), (0.0, 0.033), (0.055, 0.035), (-0.03, 0.085), (0.03, 0.085))):
        m.limb([x, y, -0.29], [x * 1.05, y, 0.29], 0.031, 0.028, (0xB0713F, 0xC98A4B)[q % 2], 7)
    for z in (-0.13, 0.13):
        m.ring([0, 0.060, z], 0.088, 0.015, Kit.ROPE, 12, 5, R=turn("x", 90), k=0.6)
        m.P[-1][:, 1] = 0.060 + (m.P[-1][:, 1] - 0.060) * 0.76
    f["firewood"] = m
    return f


def staves(m, prof, n, col, thick):
    """Клёпки по кругу: пухлые дощечки с ложбинками между ними, край завален внутрь."""
    seg = n * 3
    th = np.arange(seg) * 2 * np.pi / seg
    k = np.tile([0.93, 1.0, 1.0], n)
    prof = [(prof[0][0] * 0.90, prof[0][1]), *prof, (prof[-1][0] * 0.97, prof[-1][1] + 0.012), (prof[-1][0] - thick * 1.9, prof[-1][1]), (prof[0][0] - thick, prof[0][1] + 0.02)]
    V = np.concatenate([np.stack([np.cos(th) * r * k, np.full(seg, y), -np.sin(th) * r * k], 1) for r, y in prof])
    F = [f for i in range(len(prof) - 1) for j in range(seg) for f in ([i * seg + j, (i + 1) * seg + (j + 1) % seg, (i + 1) * seg + j], [i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + (j + 1) % seg])]
    tone = [hx(col) * m.rng.uniform(0.92, 1.10) for _ in range(n)]
    ring = np.array([tone[((j + 1) // 3) % n] * (1.0 if j % 3 else 0.72) for j in range(seg)])
    m.add(V, F, np.tile(ring, (len(prof), 1)), kind=18)
    return m.dark(len(m.P) - 1, 0.88)


def build():
    o = items()
    Kit.FINE = 1.3  # инструмент и вещи в руке - у самых глаз
    n = stuff(o)
    Kit.FINE = 1.0
    h = homely(o, n)
    o.update(n)
    o.update({k: h.pop(k) for k in list(h) if k in o})
    o.update({f"f_{k}": v for k, v in {**furniture(), **ovens(), **cosy()}.items()})
    o.update(parts())
    o.update(camp())
    o["sandbag"] = sandbag()
    o.update({f"f_{k}": v for k, v in h.items()})
    import house  # берут отсюда построители, поэтому подключаются последними
    import loot

    o.update(loot.build(o))
    o.update(house.build(o))
    return dress(o)
