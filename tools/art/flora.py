"""Деревья, кусты, трава, камни, посевы."""

import math

import numpy as np

from scipy.spatial import ConvexHull

from lib import BVHTree, Mesh, Vector, frame, hx, n3, ss
from sdf import Shape, cells, ell, smax, smin, surface

BARK = {
    "oak": 0x8F5E3C, "birch": 0xF3ECE0, "fir": 0x85573A, "pine": 0xC07A4A, "palm": 0xB98A58, "jungle": 0x8A6A48,
    "acacia": 0x9A7450, "willow": 0x86704A, "dead": 0xACA090,
}
# Средний тон листвы; тень и свет из него делает шейдер.
LEAF = {
    "oak": 0x76AD43, "birch": 0xA6C04F, "apple": 0x80B14A, "con": 0x4F9464, "pine": 0x5D9D5C, "palm": 0x66AD4C,
    "jungle": 0x57A050, "acacia": 0x9BB84E, "willow": 0x98BC52, "bush": 0x6FA845,
}


def bark_kind(kind):
    return 11 if kind == "birch" else 10


def trunk_radius(r, h, a, y):
    """Радиус ствола; та же формула - в flora.gd, по ней строится зарубка."""
    y = np.asarray(y, float)
    root = np.exp(-np.maximum(y, 0) / max(r * 1.25, 0.12))
    return r * (1 - 0.40 * np.clip(y / h, 0, 1)) + r * 0.72 * root * (1 + 0.26 * np.cos(a * 5 + 1.0))


TRUNKS = {}  # имя модели -> как построен ствол: по этим числам игра рисует зарубку
_now = ""


def trunk(m, kind, h, r, lean, lod):
    if lod == 0:
        TRUNKS[_now] = {"h": float(h), "r": float(r), "lean": [float(lean[0]), float(lean[1])], "kind": bark_kind(kind), "col": hx(BARK[kind]).round(3).tolist()}
    n, seg = ((15, 9), (9, 5), (6, 3))[lod]
    ys = np.concatenate([[-0.30], (np.linspace(0, 1, seg) ** 1.55) * h])
    a = np.arange(n) * 2 * np.pi / n
    V = []
    for y in ys:
        t = max(0.0, y / h)
        R = trunk_radius(r, h, a, max(y, 0))
        V.append(np.stack([np.cos(a) * R + lean[0] * t * t, np.full(n, y), np.sin(a) * R + lean[1] * t * t], 1))
    if lod < 2:
        # Верхушка круглая: сучья выходят из купола, а не из спила.
        for up, k in ((0.45, 0.84), (0.75, 0.52), (0.90, 0.04)):
            V.append((V[len(ys) - 1] - [lean[0], h, lean[1]]) * [k, 0, k] + [lean[0], h + up * R.mean(), lean[1]])
    rows = len(V)
    V = np.concatenate(V)
    q, i = np.arange(n)[None], np.arange(rows - 1)[:, None] * n
    q2 = (q + 1) % n
    F = np.concatenate([np.stack([i + q, i + n + q2, i + q2], -1).reshape(-1, 3), np.stack([i + q, i + n + q, i + n + q2], -1).reshape(-1, 3)])
    m.add(V, F, hx(BARK[kind]), kind=bark_kind(kind))
    return np.array([lean[0], h, lean[1]])


def limbs(m, kind, top, ends, r, lod):
    """Сучья от ствола к шапкам кроны; осенью видны и без листьев."""
    if lod > 1:
        return
    g = m.rng
    for e in ends:
        a = top - [0, 0.45 * (1 + 0.6 * g.uniform()), 0]
        e = np.asarray(e, float)
        b = a + (e - a) * 0.5 + [0, -0.10, 0]
        if lod == 0:
            # Сук расширяется к стволу и отходит от него плавно, без ступеньки.
            m.tube([a - [0, 0.34, 0] - (e - a) * [0.02, 0, 0.02], a + (e - a) * [0.10, 0.02, 0.10], a + (e - a) * [0.27, 0.20, 0.27], b, e], [r * 0.60, r * 0.62, r * 0.50, r * 0.38, r * 0.16], 9, BARK[kind], kind=bark_kind(kind))
        else:
            m.tube([a, b, e], [r * 0.55, r * 0.40, r * 0.16], 5, BARK[kind], kind=bark_kind(kind))
        if lod == 0:
            for _ in range(2):
                d = (e - b) + g.normal(0, 0.35, 3)
                m.tube([b, b + d * 0.8], [r * 0.24, r * 0.06], 4, BARK[kind], kind=bark_kind(kind))


def knob(c, r, su, sv, seed, amp=0.15, freq=2.5):
    """Пухлая шапка: шар с пологими буграми. Возвращает точки и грани, полюса - по одной точке."""
    c, r = np.asarray(c, float), np.asarray(r, float) * np.ones(3)
    ph = seed * 7.31
    V = [[0, 1.0, 0]]
    for i in range(1, sv):
        a = math.pi * i / sv
        for j in range(su):
            b = 2 * math.pi * (j + 0.5 * (i % 2)) / su + seed
            V.append([math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b)])
    V.append([0, -1.0, 0])
    V = np.array(V)
    V = V * (1 + amp * np.array([n3(v, freq, ph) for v in V]))[:, None] if amp else V
    F, last = [], len(V) - 1
    ring = lambda i, j: 1 + (i - 1) * su + j % su
    for j in range(su):
        F += [[0, ring(1, j + 1), ring(1, j)], [last, ring(sv - 1, j), ring(sv - 1, j + 1)]]
        for i in range(1, sv - 1):
            a, b, d, e = ring(i, j), ring(i, j + 1), ring(i + 1, j), ring(i + 1, j + 1)
            F += [[a, b, e], [a, e, d]] if i % 2 else [[a, b, d], [b, e, d]]
    return c + V * r, np.array(F)


def crown(m, balls, col, kind, lod, seed, squash=0.88, sway=1.0, fine=1.0, amp=0.15, tone=0.045):
    """Крона из отдельных пухлых шапок, как в наборе soft/nature.gd: шапки не слиты, в складках между ними лежит запечённая тень.
    То, что спрятано внутри соседних шапок, выброшено. fine - подробность."""
    C, R = np.array([b[0] for b in balls], float), np.array([b[1] for b in balls], float)
    mid, g = C.mean(0), np.random.default_rng(seed + 50)
    low = C[:, 1].min()
    m.reach = 0.30 * float((C + R[:, None]).max() - (C - R[:, None]).min()) if lod < 2 else 0.5
    for q, (c, r) in enumerate(zip(C, R)):
        big = math.sqrt(r / R.max())
        # Вблизи край шапки гладкий, проще её делает import_models._steps - по размеру на экране.
        su = max((18, 12, 7)[lod], round((24, 16, 9)[lod] * big * fine))
        sv = max((10, 7, 4)[lod], round((14, 9, 5)[lod] * big * fine))
        V, F = knob(c, np.array([1.0, squash, 1.0]) * r, su, sv, seed * 3 + q, amp * (0.9, 0.8, 0.8)[lod])
        # Шапка внутри соседей не видна. Грань прячется, только когда вся лежит в одном соседе: если углы утонули в разных,
        # середина торчит наружу, и без неё в кроне дыра.
        hid = np.zeros(len(F), bool)
        for k in range(len(C)):
            if k != q:
                hid |= (np.linalg.norm((V - C[k]) / [1.0, squash, 1.0], axis=1) < R[k] * (0.90, 0.90, 0.88)[lod])[F].all(1)
        F = F[~hid]
        if not len(F):
            continue
        N = np.zeros_like(V)
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        for k in range(3):
            np.add.at(N, F[:, k], fn)
        lone = np.linalg.norm(N, axis=1) < 1e-12
        N[lone] = (V - c)[lone]
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        out = V - mid
        out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-9
        used = np.unique(F)
        to = np.full(len(V), -1)
        to[used] = np.arange(len(used))
        m.add(V[used], to[F], np.clip(hx(col) * g.uniform(1 - tone, 1 + tone), 0, 1), (N * 0.78 + out * 0.30)[used], kind=kind, sway=(sway * np.clip((V[:, 1] - low + 1) / 3, 0.2, 1))[used])
    return mid


def oak_balls(g, c, s=1.0):
    ph = g.uniform(0, 6.28)
    B = [((0, 1.55, 0), 1.18)]
    for i in range(6):
        a, w = ph + i * 1.047, g.uniform(1.05, 1.35)
        B.append(((math.cos(a) * w, g.uniform(0.35, 0.85), math.sin(a) * w), g.uniform(0.74, 0.95)))
    for i in range(3):
        a = ph + 0.5 + i * 2.09
        B.append(((math.cos(a) * 0.62, 2.05 + g.uniform(-0.1, 0.2), math.sin(a) * 0.62), g.uniform(0.66, 0.82)))
    return [(np.asarray(c) + np.array(p) * s, r * s) for p, r in B]


def oak(seed, lod, wood=True, leaves=True, s=1.0, kind="oak", bark="oak", h=2.7, r=0.27):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.12, 0.12, 2)
    top = np.array([lean[0], h, lean[1]])
    B = oak_balls(g, top, s)
    if wood:
        trunk(m, bark, h + 0.5 * s, r, lean, lod)
        limbs(m, bark, top + [0, 0.35 * s, 0], [b[0] for b in B[1:7:2 if lod else 1]], r, lod)
    if leaves:
        crown(m, B, LEAF[kind], 1, lod, seed)
    return m


def birch(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.12, 0.12, 2)
    ph = g.uniform(0, 6.28)
    B = [((0, 3.45, 0), 0.82), ((0, 4.4, 0), 0.76), ((0.05, 5.25, 0), 0.52)]
    for i in range(5):
        a = ph + i * 1.257
        B.append(((math.cos(a) * 0.66, 2.80 + g.uniform(0, 0.5), math.sin(a) * 0.66), g.uniform(0.46, 0.60)))
    for i in range(4):
        a = ph + 0.4 + i * 1.571
        B.append(((math.cos(a) * 0.50, 4.0 + g.uniform(0, 0.4), math.sin(a) * 0.50), g.uniform(0.42, 0.54)))
    B = [(np.array(p) + [lean[0], 0.25, lean[1]], r) for p, r in B]
    if wood:
        trunk(m, "birch", 4.3, 0.155, lean, lod)
        limbs(m, "birch", np.array([lean[0], 3.2, lean[1]]), [b[0] for b in B[3:9:2 if lod else 1]], 0.12, lod)
    if leaves:
        crown(m, B, LEAF["birch"], 1, lod, seed, squash=1.0, fine=0.86)
    return m


def fir(seed, lod, wood=True, leaves=True, pine=False):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    if pine:
        H = 6.0
        B = []
        for q in range(7):
            t, a = q / 6, q * 2.4 + seed
            w = 1.15 * (1 - 0.75 * t)
            B.append((np.array([math.cos(a) * w, 4.6 + 2.7 * t, math.sin(a) * w]), 0.98 - 0.30 * t))
        if wood:
            trunk(m, "pine", H + 0.8, 0.22, g.uniform(-0.08, 0.08, 2), lod)
            limbs(m, "pine", np.array([0, 4.9, 0]), [b[0] for b in B[:5]], 0.13, lod)
        if leaves:
            crown(m, B, LEAF["pine"], 2, lod, seed, squash=0.60, sway=0.7, amp=0.18)
        return m
    H = 5.6
    if wood:
        trunk(m, "fir", 3.6, 0.21, g.uniform(-0.05, 0.05, 2), lod)
    if not leaves:
        return m
    # Пять пухлых юбок, профиль из набора: крутой колокол, толстый край с подворотом, под ним тень следующего яруса.
    col, g = hx(LEAF["con"]), np.random.default_rng(seed + 9)
    prof = [(0.02, 1.0, 0), (0.16, 0.93, 0), (0.42, 0.60, 0.2), (0.72, 0.28, 0.6), (0.95, 0.06, 1), (1.0, -0.05, 1), (0.93, -0.13, 1), (0.70, -0.08, 0.7), (0.28, 0.10, 0.2)]
    keep = ((0, 1, 2, 3, 4, 5, 6, 8), (0, 2, 3, 4, 5, 6, 8), (0, 3, 5, 8))[lod]
    m.reach = 1.2
    for q in range(5):
        u = q / 4
        yb, ht, R = 0.75 + 3.45 * u, 2.05 - 0.60 * u, 1.55 - 1.03 * u
        n = 9 - q
        M = (n * 4, n * 3, n * 2)[lod]
        ph = g.uniform(0, 6.28)
        a = np.arange(M) * 2 * np.pi / M + ph
        w = np.abs(np.sin((a - ph) * n / 2)) ** 0.6 if lod == 0 else np.where(np.arange(M) % 3 == 0, 0.0, 0.93) if lod == 1 else np.arange(M) % 2 * 0.90
        P = []
        for i in keep:
            r, y, h = prof[i]
            rr = R * r * (1 + h * (0.17 * w - 0.13))
            P.append(np.stack([np.cos(a) * rr, yb + ht * y - R * 0.16 * h * w, np.sin(a) * rr], 1))
        k = len(P)
        P = np.concatenate(P)
        i, j = np.arange(k - 1)[:, None] * M, np.arange(M)[None]
        j2 = (j + 1) % M
        F = np.concatenate([np.stack([i + j, i + j2, i + M + j2], -1).reshape(-1, 3), np.stack([i + j, i + M + j2, i + M + j], -1).reshape(-1, 3)])
        N = np.zeros_like(P)
        fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
        for c in range(3):
            np.add.at(N, F[:, c], fn)
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
        N[:M] = [0, 1, 0]
        N += np.clip(N[:, 1:2], 0, 1) * [0, 0.55, 0]  # склон чуть раскрыт к небу: светлее, и снег ложится до макушки
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
        sw = np.repeat([(0, 0.1, 0.3, 0.6, 0.8, 0.8, 0.7, 0.4, 0.1)[z] for z in keep], M) * (0.4 + 0.6 * u)
        m.add(P, F, np.clip(col * g.uniform(0.95, 1.05), 0, 1), N, kind=2, sway=sw)
    return m


def frond(m, top, a, L, up, W, col, lod):
    """Вайя набора: широкая мягкая лодка дугой, края чуть волной, снизу своя тёмная сторона."""
    d, sd = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
    rows, span = ((8, (-1, -0.5, 0.5, 1)), (5, (-1, 0, 1)), (3, (-1, 0, 1)))[lod]
    V, U, S, w4 = [], [], [], len(span)
    for q in range(rows):
        t = q / (rows - 1)
        c = top + d * L * t + np.array([0, up * t * 1.25 - (up + 1.35) * t * t, 0])
        w = W * math.sin(min(1.0, t * 0.94 + 0.06) * math.pi) ** 0.75 * (1 + 0.10 * (q % 2)) if q < rows - 1 else 0.05
        for e in span:
            V.append(c + sd * w * e + np.array([0, -0.60 * w * abs(e) + 0.05 * (1 - abs(e)), 0]))
            U.append(V[-1] - [0, 0.05, 0]), S.append(t)
    F = []
    for q in range(rows - 1):
        for k in range(w4 - 1):
            b = q * w4 + k
            F += [[b, b + 1, b + w4 + 1], [b, b + w4 + 1, b + w4]]
    F = np.array(F)
    V = np.array(V)
    if np.cross(V[F[0, 1]] - V[F[0, 0]], V[F[0, 2]] - V[F[0, 0]])[1] < 0:
        F = F[:, ::-1]
    m.add(V, F, hx(col), kind=15, sway=np.array(S))
    m.add(np.array(U), F[:, ::-1], hx(0x4F8A3A), kind=15, sway=np.array(S))


def palm(seed, lod, wood=True, leaves=True, banana=False):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    H = 4.8 if not banana else 1.7
    bend = g.uniform(1.5, 2.3) if not banana else 0.12
    n = (16, 7, 3)[lod]
    r0 = 0.17 if not banana else 0.13
    pts = [[bend * (i / n) ** 2, -0.25 + (H + 0.25) * i / n, 0] for i in range(n + 1)]
    if lod == 0:
        TRUNKS[_now] = {"h": H, "r": r0, "lean": [float(bend), 0.0], "kind": 14, "col": hx(BARK["palm"]).round(3).tolist()}
    if wood:
        a = np.linspace(0, 1, n + 1)
        if lod == 0:
            # Ствол из пухлых звеньев, одно вставлено в другое.
            P, R = [], []
            N = 9 if not banana else 4
            at = lambda t: np.array([bend * t * t, -0.25 + (H + 0.25) * t, 0])
            for i in range(N):
                r = trunk_radius(r0, H, 1.2, max(0.22, i / N * H))
                for f, k in ((0.0, 0.90), (0.30, 1.10), (0.78, 1.12), (0.99, 0.88)):
                    P.append(at((i + f) / N)), R.append(float(r) * k)
            m.tube(P, R, 11, BARK["palm"], kind=14)
        else:
            m.tube(pts, trunk_radius(r0, H, 1.2, np.maximum(0, a * H)), (14, 8, 5)[lod], BARK["palm"], kind=14)
    if leaves:
        top = np.array(pts[-1]) + [0, 0.05, 0]
        for ring in range(2):
            n = (7, 6, 5)[lod]
            for q in range(n):
                a = (q + ring * 0.5) * 2 * math.pi / n + 0.2 + g.uniform(-0.08, 0.08)
                frond(m, top, a, (2.9 - ring * 0.7) * (0.78 if banana else 1), 0.85 + ring * 0.75, 0.46 if not banana else 0.40, 0x6FAE3F if ring else 0x5A9A3C, lod)
        if lod < 2 and not banana:
            for q in range(4):
                a = q * 1.57 + 0.4
                m.ball(top + [math.cos(a) * 0.24, -0.16, math.sin(a) * 0.24], [0.17, 0.19, 0.17], 0x7A4A2C, k=1)
        if banana and lod < 2:
            for q in range(7):
                a = q * 0.9
                b = top + np.array([0.28 + 0.05 * math.cos(a), -0.35 - q * 0.035, 0.07 * math.sin(a)])
                m.tube([b, b + [0.05, 0.05, 0], b + [0.07, 0.13, 0]], [0.022, 0.026, 0.010], 5, 0xE8C53E)
    return m


def jungle(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    H = 6.2
    lean = g.uniform(-0.25, 0.25, 2)
    top = np.array([lean[0], H, lean[1]])
    ph = g.uniform(0, 6.28)
    B = [(top + [0, 1.1, 0], 1.35)]
    for i in range(8):
        a, w = ph + i * 0.785, g.uniform(1.5, 2.1)
        B.append((top + [math.cos(a) * w, g.uniform(0.25, 0.85), math.sin(a) * w], g.uniform(0.80, 1.05)))
    if wood:
        trunk(m, "jungle", H + 0.6, 0.34, lean, lod)
        limbs(m, "jungle", top + [0, 0.3, 0], [b[0] for b in B[1::2 if lod else 1]], 0.30, lod)
        if lod < 2:
            for q in range(4):
                a = q * 1.7 + seed
                x, z = math.cos(a) * 1.3 + lean[0], math.sin(a) * 1.3 + lean[1]
                m.tube([[x, H + 0.4, z], [x * 1.05, H - 1.6, z * 1.02], [x, H - 3.1, z]], [0.035, 0.030, 0.022], 5, 0x5C8A34, kind=3, sway=[0, 0.5, 1])
    if leaves:
        crown(m, B, LEAF["jungle"], 3, lod, seed, squash=0.80)
    return m


def acacia(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.3, 0.3, 2)
    top = np.array([lean[0], 2.6, lean[1]])
    B = [(top + [0, 1.45, 0], 1.05)]
    for i in range(7):
        a = i * 0.898 + seed
        w = g.uniform(1.4, 1.9)
        B.append((top + [math.cos(a) * w, g.uniform(1.15, 1.4), math.sin(a) * w], g.uniform(0.70, 0.90)))
    if wood:
        trunk(m, "acacia", 3.0, 0.21, lean, lod)
        limbs(m, "acacia", top + [0, 0.2, 0], [b[0] for b in B[1::2 if lod else 1]], 0.22, lod)
    if leaves:
        crown(m, B, LEAF["acacia"], 3, lod, seed, squash=0.42)
    return m


def willow(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.2, 0.2, 2)
    top = np.array([lean[0], 2.7, lean[1]])
    B = [(top + [0, 1.25, 0], 1.25)]
    for i in range(9):
        a = i * 0.698 + seed
        w = g.uniform(1.15, 1.55)
        # Косы: шар и длинный хвост вниз.
        for t in range(4 if i % 2 else 3):
            B.append((top + [math.cos(a) * (w + 0.06 * t), 0.75 - 0.42 * t, math.sin(a) * (w + 0.06 * t)], 0.62 - 0.12 * t))
    if wood:
        trunk(m, "willow", 3.2, 0.32, lean, lod)
        limbs(m, "willow", top + [0, 0.4, 0], [top + [math.cos(i * 1.257) * 1.0, 1.0, math.sin(i * 1.257) * 1.0] for i in range(5)], 0.30, lod)
    if leaves:
        crown(m, B, LEAF["willow"], 1, lod, seed, fine=0.80)
    return m


def dead(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    if not wood:
        return m
    top = trunk(m, "dead", 2.2, 0.17, g.uniform(-0.2, 0.2, 2), lod)

    def br(a, d, l, r, dep):
        b = a + d * l
        side = np.array([-d[2], 0.35, d[0]]) * l * 0.10
        if lod < 2:
            # Сук чуть изогнут, конец круглый.
            m.tube([a, (a + b) / 2 + side, b, b + d * r * 0.60], [r * 1.12, r * 0.90, r * 0.66, r * 0.12], (7, 5)[lod] if dep else (5, 4)[lod], BARK["dead"], kind=10)
        else:
            m.tube([a, b], [r, r * 0.55], 4, BARK["dead"], kind=10)
        if dep > 0:
            for _ in range(2):
                q = d + g.normal(0, 0.6, 3)
                q[1] = abs(q[1]) * 0.6 + 0.2
                br(b, q / np.linalg.norm(q), l * 0.7, r * 0.55, dep - 1)

    for q in range(4):
        a = q * 1.57 + seed
        d = np.array([math.cos(a), 0.8, math.sin(a)])
        br(top - [0, 0.3 * q, 0], d / np.linalg.norm(d), 0.9, 0.08, 1 if lod else 2)
    return m


def cactus(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    n = (12, 8, 6)[lod]
    a, b = hx(0x4E7F45), hx(0x7BA25A)
    col = lambda k, i: b if k % 2 else a
    H = 2.4
    m.tube([[0, -0.2, 0], [0, H * 0.5, 0], [0, H * 0.92, 0], [0, H, 0]], [0.21, 0.23, 0.18, 0.05], n, col, ridge=0.09)
    for s in (-1, 1):
        y = g.uniform(0.8, 1.3)
        L = g.uniform(0.6, 1.0)
        m.tube([[s * 0.15, y, 0], [s * 0.45, y + 0.02, 0], [s * 0.56, y + 0.22, 0], [s * 0.56, y + L, 0], [s * 0.56, y + L + 0.07, 0]], [0.10, 0.12, 0.13, 0.11, 0.03], n, col, ridge=0.09)
    if lod < 2:
        for q in range(4):
            m.ball([math.cos(q * 1.6) * 0.1, H + 0.02, math.sin(q * 1.6) * 0.1], 0.05, 0xE0607A, k=0)
    return m


def bush(seed, lod, berries=None):
    m = Mesh(seed)
    g = m.rng
    B = [(np.array([0, 0.42, 0]), 0.46)]
    for q in range(5):
        a = q * 1.257 + seed
        B.append((np.array([math.cos(a) * 0.42, 0.28 + g.uniform(-0.02, 0.10), math.sin(a) * 0.42]), g.uniform(0.29, 0.37)))
    crown(m, B, LEAF["bush"], 1, lod, seed, sway=0.5, fine=0.92)
    if berries and lod == 0:
        # Ягоды сажаем на саму крону: луч из середины куста до листвы.
        P, N, _, _, F = m.arrays()
        o = np.array([0, 0.22, 0])
        tree = BVHTree.FromPolygons([tuple(p) for p in P], [tuple(int(i) for i in f) for f in F])
        for q in range(20):
            a, y = q * 2.4, 0.05 + 0.80 * ((q * 0.618) % 1)
            w = math.sqrt(1 - y * y)
            d = np.array([math.cos(a) * w, y, math.sin(a) * w])
            hit = tree.ray_cast(Vector(o + d * 1.5), Vector(-d))[0]
            if hit is not None:
                m.ball(np.array(hit) + d * 0.012, 0.047, berries, k=1)
    return m


def blade(m, p, a, H, w, curl, lo, hi, rows=(0.0, 0.55), kind=4, width=(1.0, 0.92), keel=0.75, drop=0.0, flat=False):
    """Толстая изогнутая травинка: в разрезе треугольник с килем снизу, кончик тупой. rows - где лежат кольца (0..1), дальше кончик.
    curl - насколько уводит вбок, drop - насколько конец свисает; flat - два треугольника для самой дали."""
    lo, hi, p = np.array(hx(lo)), np.array(hx(hi)), np.asarray(p, float)
    d, sd = np.array([math.cos(a), 0, math.sin(a)]), np.array([math.sin(a), 0, -math.cos(a)])
    at = lambda t: p + d * H * curl * t ** 1.7 + np.array([0, H * (t - drop * t ** 2.4), 0])
    V, N, C, S = [], [], [], []
    for t, k in zip(rows, width):
        c, e = at(t), at(t + 0.02) - at(max(t - 0.02, 0.0))
        n = np.cross(e / np.linalg.norm(e), sd)
        ww, col = w * k, lo + (hi - lo) * ss(0.0, 0.9, t)
        V += [c + sd * ww, c - sd * ww, c - n * ww * keel]
        N += [n * 0.55 + sd, n * 0.55 - sd, -n]
        C += [col, col, col * 0.90]
        S += [t] * 3
    e = at(1.0) - at(0.94)
    V.append(at(1.0)), N.append(np.cross(e / np.linalg.norm(e), sd) + e / np.linalg.norm(e)), C.append(hi), S.append(1.0)
    k = len(rows)
    if flat:
        F = [[3 * k - 3, 3 * k - 2, 3 * k], [3 * k - 2, 3 * k - 3, 3 * k]]
        for i in range(0, 3 * k - 3, 3):
            for x, y in ((0, 1), (1, 0)):
                F += [[i + x, i + y, i + 3 + y], [i + x, i + 3 + y, i + 3 + x]]
    else:
        F = []
        for i in range(k - 1):
            for x, y in ((0, 1), (1, 2), (2, 0)):
                F += [[i * 3 + x, i * 3 + y, i * 3 + 3 + y], [i * 3 + x, i * 3 + 3 + y, i * 3 + 3 + x]]
        F += [[3 * k - 3 + x, 3 * k - 3 + y, 3 * k] for x, y in ((0, 1), (1, 2), (2, 0))]
    m.add(np.array(V), F, np.array(C), np.array(N), kind=kind, sway=np.array(S))


def fern(seed):
    """Папоротник: вайи фонтаном, по бокам пухлые листочки внахлёст."""
    m = Mesh(seed)
    g = m.rng
    for q in range(6):
        a = q * 1.047 + g.uniform(-0.2, 0.2)
        d, sd = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
        l = g.uniform(0.70, 0.95)
        rib = lambda t: d * l * t * (0.55 + 0.45 * t) + np.array([0, l * (1.25 * t - 0.95 * t * t) - 0.02, 0])
        col = hx(0x4F9A48) * g.uniform(0.90, 1.06)
        m.tube([rib(0), rib(0.45), rib(1.0)], [0.017, 0.014, 0.004], 3, col, kind=15, sway=[0, 0.4, 1])
        V, F, C, S = [], [], [], []
        for i in range(6):
            t = 0.20 + i * 0.148
            w = 0.25 * l * math.sin(math.pi * min(1.0, 0.26 + t * 0.70))
            for e in (-1, 1):
                p, b = rib(t), len(V)
                out = sd * e + d * 0.40 - np.array([0, 0.28, 0])
                x = (rib(t + 0.02) - rib(t - 0.02)) / np.linalg.norm(rib(t + 0.02) - rib(t - 0.02)) * (0.052 + 0.10 * w)
                # Листочек овальный, середина приподнята.
                V += [p, p + out * w * 0.34 + x * 0.95, p + out * w * 0.76 + x * 0.72, p + out * w * 1.02, p + out * w * 0.70 - x * 0.72, p + out * w * 0.30 - x * 0.95, p + out * w * 0.50 + np.array([0, 0.034, 0])]
                C += [col * 0.78, col, col * 1.05, col * 1.12, col * 1.02, col * 0.96, col * 1.10]
                S += [t] * 7
                f = [[k, (k + 1) % 6, 6] for k in range(6)] + [[0, 5, 1], [1, 5, 4], [1, 4, 2], [2, 4, 3]]
                F += [[b + z for z in (k[::-1] if e > 0 else k)] for k in f]
        # Нормаль верха: от грани и вверх. Низ того же листочка светится чуть слабее - он в тени кроны.
        m.add(np.array(V), F, np.clip(np.array(C), 0, 1), fern_normals(np.array(V), F), kind=15, sway=np.array(S))
    return m


def fern_normals(V, F):
    N = np.zeros_like(V)
    for f in F:
        n = np.cross(V[f[1]] - V[f[0]], V[f[2]] - V[f[0]])
        n = n if n[1] > 0 else -n
        for i in f:
            N[i] += n / (np.linalg.norm(n) + 1e-9)
    # Края отогнуты наружу: листочек выглядит подушечкой.
    for b in range(0, len(V), 7):
        c = V[b + 6]
        for i in range(6):
            o = V[b + i] - c
            N[b + i] = N[b + i] / (np.linalg.norm(N[b + i]) + 1e-9) + o / (np.linalg.norm(o) + 1e-9) * 0.7
    return N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-9)


def leaf_blade(m, p, la, h, w, bend, c0, c1, kind=4, seg=3):
    """Широкая травинка с изгибом: у земли в цвет дёрна, к концу светлее."""
    d, side = np.array([math.cos(la), 0, math.sin(la)]), np.array([-math.sin(la), 0, math.cos(la)])
    V, C, S = [], [], []
    for i in range(seg + 1):
        t = i / seg
        q = np.asarray(p) + d * bend * h * t * t + np.array([0, h * (t - 0.22 * bend * t * t), 0])
        ww = w * (1 - t ** 1.7) * (1 if i else 0.86)
        V += [q - side * ww, q + side * ww] if i < seg else [q]
        C += [c0 + (c1 - c0) * t] * (2 if i < seg else 1)
        S += [t] * (2 if i < seg else 1)
    F = []
    for i in range(seg - 1):
        b = i * 2
        F += [[b, b + 1, b + 3], [b, b + 3, b + 2]]
    b = (seg - 1) * 2
    F.append([b, b + 1, b + 2])
    m.add(V, F, np.array(C), np.tile([0, 1.0, 0], (len(V), 1)), kind=kind, sway=np.array(S))


def tuft(seed, n=6, h=0.40, w=0.032, lod=0):
    """Кустик травы: несколько толстых изогнутых травинок. Вдали те же травинки проще."""
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    for q in range(n):
        a, k = q * 2.4 + g.uniform(-0.25, 0.25), (q + 0.5) / n
        H, turn = h * (1.18 - 0.50 * k) * g.uniform(0.88, 1.12), 0.22 + 0.62 * k
        if lod and q >= 6 - lod:
            continue
        p = [math.cos(a) * 0.035 * (1 + k), -0.03, math.sin(a) * 0.035 * (1 + k)]
        rows, width = (((0.0, 0.34, 0.70), (0.86, 1.0, 0.72)), ((0.0, 0.50), (0.95, 0.95)), ((0.0,), (1.0,)))[lod]
        blade(m, p, a, H, w * (1.0, 1.15, 1.5)[lod], turn, 0x5F9638, 0x98D257, rows, 4, width, 0.8, 0.14, lod > 0)
    return m


def leaf(m, p, la, L, w, rise, droop, lo, hi, cup=0.25, seg=4, wave=0.0, tip=0.25, kind=15, vein=True):
    """Толстый мясистый лист лодочкой: две половинки по обе стороны жилки, видны обе стороны.
    rise - насколько поднимается, droop - насколько свисает конец, tip - ширина у кончика (0 - острый)."""
    lo, hi = np.array(hx(lo)), np.array(hx(hi))
    d, sd = np.array([math.cos(la), 0, math.sin(la)]), np.array([-math.sin(la), 0, math.cos(la)])
    V, C, S = [], [], []
    for i in range(seg + 1):
        t = i / seg
        c = np.asarray(p) + d * L * t + np.array([0, rise * math.sin(t * math.pi * 0.5) - droop * t * t, 0])
        ww = w * max(math.sin(math.pi * min(1.0, 0.12 + t * 0.88)) ** 0.7, tip if i else 0.3)
        up = np.array([0, cup * ww + wave * math.sin(i * 2.6 + la * 3), 0])
        col = lo + (hi - lo) * ss(0.0, 0.9, t)
        V += [c - sd * ww + up, c, c + sd * ww + up] if vein else [c - sd * ww, c + sd * ww]
        C += [col * 1.04, col * 0.86, col] if vein else [col * 1.04, col * 0.94]
        S += [t * 0.6] * (3 if vein else 2)
    F, w3 = [], 3 if vein else 2
    for i in range(seg):
        for k in range(w3 - 1):
            b = i * w3 + k
            F += [[b, b + 1, b + w3 + 1], [b, b + w3 + 1, b + w3]]
    F = np.array(F)
    m.add(V, F, np.array(C), kind=kind, sway=np.array(S))
    m.add(V, F[:, ::-1], np.array(C) * 0.86, kind=kind, sway=np.array(S))


def ear(m, a, d, L, r, col, tip, n=5, lean=0.0):
    """Пухлый колос: зёрна рядами, у каждого ряда свой выступ, поэтому силуэт зубчатый."""
    d = np.asarray(d, float) / np.linalg.norm(d)
    P, R, K = [], [], []
    lo, hi = np.array(hx(col)), np.array(hx(tip))
    for i in range(n):
        for t, k in ((i / n, 0.62), ((i + 0.62) / n, 1.0)):
            b = math.sin(math.pi * (0.16 + 0.74 * t)) ** 0.7
            P.append(np.asarray(a) + d * L * t + np.array([lean * t * t, -abs(lean) * 0.9 * t * t, 0]))
            R.append(r * b * k)
            K.append(tuple(lo * (0.86 if k < 1 else 1.0) + (hi - lo) * t))
    P.append(np.asarray(a) + d * L * 1.12 + np.array([lean * 1.2, -abs(lean) * 1.1, 0]))
    R.append(r * 0.10)
    K.append(tuple(hi))
    m.tube(P, R, 6, K, sway=1.0)


def reed(seed):
    """Рогоз: широкие листья фонтаном, между ними толстые початки на стеблях."""
    m = Mesh(seed)
    g = m.rng
    for q in range(8):
        a, k = q * 2.4 + g.uniform(-0.2, 0.2), (q + 0.5) / 8
        blade(m, [math.cos(a) * 0.11 * k, -0.08, math.sin(a) * 0.11 * k], a, 1.16 * (1.15 - 0.45 * k), 0.046, 0.10 + 0.50 * k, 0x4F9350, 0xA9CF62, (0.0, 0.34, 0.68), 15, (0.80, 1.0, 0.86), 0.7, 0.14 * k)
    for q in range(4):
        a, r = q * 1.75 + 0.4, 0.05 + 0.045 * q
        p = np.array([math.cos(a) * r, -0.1, math.sin(a) * r])
        h = 0.98 + 0.17 * ((q * 2) % 5)
        t = p + [math.cos(a) * 0.07, h, math.sin(a) * 0.07]
        m.tube([p, t], [0.021, 0.016], 5, [0x4F8A48, 0x8DAE4C], kind=15, sway=[0, 1])
        L = 0.24 + 0.03 * (q % 2)
        m.tube([t - [0, 0.02, 0], t + [0, 0.02, 0], t + [0, L * 0.5, 0], t + [0, L - 0.02, 0], t + [0, L + 0.02, 0]], [0.018, 0.052, 0.058, 0.050, 0.016], 7, [0x6E4029, 0x7C4A2E, 0x935C38, 0xA06A42, 0x8A5735], sway=1)
        m.tube([t + [0, L, 0], t + [0, L + 0.11, 0]], [0.013, 0.004], 4, 0xB99A5A, sway=1)
    return m


def crop(kind, stage, seed=1):
    """Посевы: stage 0..3, на третьей - урожай. Крупные простые формы: немного толстых стеблей и листьев, а не щетина."""
    m = Mesh(seed + stage)
    g = m.rng
    t = (0.24, 0.52, 0.82, 1.0)[stage]
    ripe = (0.0, 0.0, 0.35, 1.0)[stage]

    def tint(a, b, k=ripe):
        return tuple(np.array(hx(a)) * (1 - k) + np.array(hx(b)) * k)

    if kind in ("wheat", "rice"):
        H = 0.80 if kind == "wheat" else 0.66
        for q in range(9 if stage > 1 else 6):
            a, r = q * 2.4, 0.085 * math.sqrt(q + 0.3)
            p = np.array([math.cos(a) * r, -0.03, math.sin(a) * r])
            h = H * t * (0.88 + 0.05 * (q % 4))
            out = 0.05 * r / 0.2
            top = p + [math.cos(a) * out, h, math.sin(a) * out]
            m.tube([p, top], [0.014, 0.010], 4, [tint(0x4F8A45, 0xB08A3C), tint(0x9DBB4E, 0xE3BC5C)], kind=15, sway=[0, 1])
            if stage < 3 or q % 2 == 0:
                leaf(m, p + [0, h * 0.18, 0], a + 0.8, 0.22 * t + 0.03, 0.030, 0.26 * t, 0.06 * t, tint(0x4F8A45, 0xA88A3E), tint(0xB4C856, 0xE6C566), cup=0.3, seg=3, tip=0.0)
            if stage > 1:
                k = 0.75 if stage == 2 else 1.0
                ear(m, top - [0, 0.01, 0], [math.cos(a) * 0.25, 1, math.sin(a) * 0.25], 0.24 * k, 0.044 * k, tint(0x9FB650, 0xD79A3C), tint(0xC9CF66, 0xF6D77C), n=4, lean=0.0 if kind == "wheat" else 0.10 * math.cos(a))
    elif kind == "cabbage":
        R = 0.10 + 0.22 * t
        for ring, (n, k, rise) in enumerate(((6, 1.0, 0.10), (5, 0.74, 0.20))):
            if stage < 1 and ring:
                break
            for q in range(n):
                a = q * 6.2832 / n + ring * 0.6
                leaf(m, [math.cos(a) * 0.02, 0.01 + ring * 0.02, math.sin(a) * 0.02], a, R * k, R * 0.50 * k, rise * t + 0.03, 0.05 * t * (1 - ring), 0x5B9A56 if ring == 0 else 0x7FB661, 0xB9D878 if ring == 0 else 0xCDE490, cup=0.42, seg=4, wave=0.012 * t, tip=0.62)
        if stage > 1:
            r = 0.085 if stage == 2 else 0.135
            m.ball([0, r * 0.92, 0], [r, r * 0.90, r], 0xBBDD86, k=2, bump=0.05, top=0xE2F0B0)
            for q in range(4):
                a = q * 1.571 + 0.3
                leaf(m, [math.cos(a) * r * 0.80, r * 0.35, math.sin(a) * r * 0.80], a + 2.6, r * 1.15, r * 0.62, r * 1.30, 0.0, 0x9CCB72, 0xD9EDA2, cup=-0.35, seg=4, tip=0.5)
    elif kind in ("carrot", "potato", "herb", "tea"):
        n, L, w, rise, lo, hi = {"carrot": (8, 0.20, 0.050, 0.34, 0x3F8A48, 0xA9CB56), "potato": (9, 0.24, 0.085, 0.24, 0x3A7A48, 0x92BE58), "herb": (8, 0.19, 0.060, 0.24, 0x4A8F62, 0xA8CF7C), "tea": (12, 0.20, 0.080, 0.40, 0x2F6E48, 0x9CC85A)}[kind]
        for q in range(n):
            a, up = q * 2.4, 1.0 - 0.55 * (q / n)
            leaf(m, [0, 0.0 if kind != "tea" else 0.10 * t * (q % 3), 0], a, (L * (0.55 + 0.5 * q / n)) * (0.45 + 0.55 * t), w * (0.5 + 0.5 * t), rise * up * t + 0.03, 0.06 * t, lo, hi, cup=0.35, seg=4, tip=0.0 if kind == "carrot" else 0.2)
        if stage == 3:
            if kind == "carrot":
                m.tube([[0, -0.06, 0], [0, 0.03, 0], [0, 0.065, 0]], [0.050, 0.056, 0.022], 8, [0xD96A26, 0xEE8A3A, 0xE07B2E])
            if kind == "potato":
                for q in range(3):
                    m.ball([math.cos(q * 2.1) * 0.15, 0.025, math.sin(q * 2.1) * 0.15], [0.068, 0.050, 0.055], 0xC9A06A, k=1, bump=0.12, top=0xE0BC86)
                for q in range(3):
                    m.ball([math.cos(q * 2.1 + 1) * 0.07, 0.29, math.sin(q * 2.1 + 1) * 0.07], 0.030, 0xF3EEF4, k=1, sway=1)
            if kind == "herb":
                for q in range(5):
                    a = q * 1.257
                    p = np.array([math.cos(a) * 0.08, 0.02, math.sin(a) * 0.08])
                    top = p + [math.cos(a) * 0.04, 0.34 + 0.05 * (q % 2), math.sin(a) * 0.04]
                    m.tube([p, top], [0.012, 0.009], 4, 0x6FA05A, kind=15, sway=[0, 1])
                    ear(m, top - [0, 0.02, 0], [0, 1, 0], 0.13, 0.034, 0x8E6CC4, 0xCDB4F0, n=3)
    elif kind == "corn":
        h = 1.6 * t
        m.tube([[0, -0.03, 0], [0.02, h, 0.01]], [0.036, 0.018], 6, [0x4F8A45, 0x93B552], kind=15, sway=[0, 1])
        for j in range(7):
            a, y = j * 2.4, h * (0.10 + 0.115 * j)
            leaf(m, [0, y, 0], a, 0.46 * t * (1 - 0.05 * j), 0.062 * (0.5 + 0.5 * t), 0.30 * t, 0.26 * t, 0x4A8A48, 0xA9C858, cup=0.35, seg=5, tip=0.0)
        if stage == 3:
            for s in (-1, 1):
                a = np.array([s * 0.045, h * (0.44 + 0.07 * s), 0.0])
                ear(m, a, [s * 0.55, 1, 0.1], 0.27, 0.058, 0xE8AE34, 0xFFDC6A, n=5)
                for q in (0, 1):
                    leaf(m, a, (0 if s > 0 else math.pi) + (q - 0.5) * 2.2, 0.10, 0.050, 0.20, 0.0, 0x6FA84E, 0xBCD870, cup=0.5, seg=3, tip=0.0)
            for q in range(5):
                leaf(m, [0.02, h - 0.02, 0.01], q * 1.257, 0.12, 0.016, 0.20, 0.05, 0xB99A4A, 0xEBCF80, seg=3, tip=0.0)
    elif kind == "cotton":
        for q in range(3):
            a = q * 2.1
            p = np.array([math.cos(a) * 0.07, -0.02, math.sin(a) * 0.07])
            top = p + [math.cos(a) * 0.14 * t, 0.78 * t * (0.85 + 0.1 * q), math.sin(a) * 0.14 * t]
            m.tube([p, top], [0.022, 0.012], 5, [0x7A5A3C, 0x7E9A4C], kind=15, sway=[0, 1])
            for j in range(4):
                b = a + j * 2.4
                leaf(m, p + (top - p) * (0.25 + 0.2 * j), b, 0.17 * t + 0.02, 0.070 * t + 0.01, 0.07, 0.05, 0x477F48, 0x9CC25A, seg=3, tip=0.3)
            if stage == 3:
                for j in range(3):
                    b = a + j * 2.1 + 0.5
                    c = p + (top - p) * (0.62 + 0.19 * j) + [math.cos(b) * 0.06, 0.02, math.sin(b) * 0.06]
                    m.ball(c, [0.068, 0.058, 0.068], 0xE9E4EA, k=1, bump=0.22, top=0xFFFFFF, sway=0.8)
    elif kind == "flax":
        for q in range(7):
            a, r = q * 2.4, 0.07 * math.sqrt(q)
            p = np.array([math.cos(a) * r, -0.03, math.sin(a) * r])
            h = 0.68 * t * (0.85 + 0.06 * (q % 4))
            top = p + [math.cos(a) * 0.07, h, math.sin(a) * 0.07]
            m.tube([p, top], [0.015, 0.011], 4, [0x3F8058, 0x93BE6A], kind=15, sway=[0, 1])
            for j in range(2):
                leaf(m, p + (top - p) * (0.3 + 0.3 * j), a + 1.5 + j * 2.6, 0.13 * t + 0.02, 0.024, 0.11 * t, 0.0, 0x4A8F62, 0xA8CF7C, seg=3, tip=0.0)
            if stage == 3:
                for j in range(5):
                    leaf(m, top, j * 1.257 + a, 0.062, 0.036, 0.030, 0.012, 0x5F7FD6, 0xA9BEF6, cup=0.2, seg=2, tip=0.7)
                m.ball(top + [0, 0.018, 0], 0.018, 0xF4D86A, k=0, sway=1)
    elif kind in ("pumpkin", "melon"):
        for q in range(6):
            a = q * 1.047 + 0.2
            r = 0.30 * t + 0.05
            p = np.array([math.cos(a) * r * 0.35, 0.0, math.sin(a) * r * 0.35])
            m.tube([p, p + [math.cos(a) * r * 0.3, 0.12 * t, math.sin(a) * r * 0.3]], [0.014, 0.012], 4, 0x5F9348, kind=15, sway=[0, 0.4])
            leaf(m, p + [math.cos(a) * r * 0.3, 0.12 * t, math.sin(a) * r * 0.3], a, 0.26 * t + 0.03, 0.15 * t + 0.02, 0.05 * t, 0.07 * t, 0x3F7F48, 0x9CC25A, cup=0.30, seg=4, wave=0.012 * t, tip=0.45)
        if stage > 1:
            R = 0.12 if stage == 2 else 0.21
            c, d = (hx(0xD8782B), hx(0xEE9A3E)) if kind == "pumpkin" else (hx(0x3F8A48), hx(0xB4D97C))
            m.tube([[0, 0, 0], [0, R * 0.25, 0], [0, R * 0.8, 0], [0, R * 1.35, 0], [0, R * 1.5, 0]], [R * 0.4, R * 0.95, R * 1.1, R * 0.8, R * 0.2], 12, lambda k, i: d if k % 2 else c, ridge=0.05)
            m.tube([[0, R * 1.45, 0], [0.02, R * 1.45 + 0.07, 0]], [0.026, 0.017], 5, 0x6B7A3C, caps=0x8A9A50)
    return m


def pill(m, c, x, y, z, col, n=7):
    """Лепёшка по трём полуосям: лепесток, бугорок."""
    th = np.arange(n) * 2 * np.pi / n
    rows = [(0.80, 0.60), (0.80, -0.60)]
    U = np.vstack([[[0, 0, 1.0]], *[np.c_[np.cos(th) * r, np.sin(th) * r, np.full(n, h)] for r, h in rows], [[0, 0, -1.0]]])
    A = np.stack([x, y, z])
    e = 2 * n + 1
    F = [f for i in range(n) for f in ([0, 1 + i, 1 + (i + 1) % n], [1 + i, 1 + i + n, 1 + (i + 1) % n + n], [1 + i, 1 + (i + 1) % n + n, 1 + (i + 1) % n], [e, 1 + (i + 1) % n + n, 1 + i + n])]
    N = U @ np.linalg.inv(A).T
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    if np.linalg.det(A) < 0:
        F = [f[::-1] for f in F]
    m.add(np.asarray(c, float) + U @ A, F, col, N, kind=4, sway=1)


def flower(seed):
    m = Mesh(seed)
    g = m.rng
    c, mid = ((0xFDF8EE, 0xF2B632), (0xF6CF45, 0xE59A2C), (0x9C8FDC, 0xF3E6A0), (0xF29AA8, 0xFFE27A))[seed % 4]
    for q in range(3):
        a = q * 2.1 + seed
        p = np.array([math.cos(a) * 0.10, 0, math.sin(a) * 0.10])
        h = g.uniform(0.20, 0.32)
        t = p + [math.cos(a) * 0.05, h, math.sin(a) * 0.05]
        m.tube([p - [0, 0.03, 0], t], [0.0095, 0.0075], 4, 0x6FA845, kind=4, sway=[0, 1])
        # Каждый лепесток - своя пухлая лепёшка, серединка бугорком, головка чуть наклонена.
        n, L, W = (8, 0.040, 0.0225) if seed % 4 == 0 else (5, 0.036, 0.029)
        tip = np.array([math.cos(a) * 0.40, 1.0, math.sin(a) * 0.40])
        _, ux, uz = frame(tip)
        up = tip / np.linalg.norm(tip)
        for i in range(n):
            b = i * 2 * np.pi / n + q
            d = ux * math.cos(b) + uz * math.sin(b)
            pill(m, t + d * (L + 0.010) + up * 0.004, d * L + up * 0.007, np.cross(up, d) * W, up * 0.0095, np.clip(hx(c) * g.uniform(0.95, 1.03), 0, 1))
        pill(m, t + up * 0.009, ux * 0.026, uz * 0.026, up * 0.018, hx(mid), 10)
    for q in range(5):
        blade(m, [0, -0.02, 0], q * 1.257 + 0.4, g.uniform(0.12, 0.20), 0.018, 0.75, 0x74AE46, 0xB0D862)
    return m


def mushroom(seed):
    """Мухомор и боровик набора: толстая ножка, шляпка подушкой."""
    m = Mesh(seed)
    g = m.rng
    cap = (0xC9422F, 0xA9683A)[seed % 2]
    for q, (x, z, s) in enumerate(((0, 0, 0.92), (0.15, 0.06, 0.58), (-0.10, 0.13, 0.40))):
        n = (12, 9, 8)[q]
        tilt = np.array([g.uniform(-0.12, 0.12), 1, g.uniform(-0.12, 0.12)])
        at = lambda y: np.array([x, 0, z]) + tilt * y * s
        m.tube([at(-0.03), at(0.02), at(0.10), at(0.19)], [0.055 * s, 0.060 * s, 0.044 * s, 0.040 * s], n - 3, 0xF4E9D2)
        m.tube([at(0.19), at(0.17), at(0.18), at(0.202), at(0.245), at(0.288), at(0.312)], [0.01 * s, 0.09 * s, 0.150 * s, 0.158 * s, 0.142 * s, 0.095 * s, 0.006], n, [0xE9DCC4, 0xE9DCC4, cap, cap, cap, cap, cap])
        if seed % 2 == 0 and q < 2:
            for k in range(6):
                a, r = k * 2.4, 0.03 + 0.105 * math.sqrt((k + 0.3) / 6)
                m.ball(at(0.17 + 0.145 - 0.118 * (r / 0.150) ** 2) + [math.cos(a) * r * s, 0, math.sin(a) * r * s], [0.021 * s, 0.015 * s, 0.021 * s], 0xFDF6E8, k=0)
    return m


def coral(seed):
    """Ветвистый коралл набора: толстые отростки с круглыми концами."""
    m = Mesh(seed)
    g = m.rng
    c, s = (0xE0705A, 0xD85A8A, 0xE8A04A)[seed % 3], 0.52
    for i in range(6):
        a = 2 * math.pi * i / 6 + g.uniform(0, 1)
        d = np.array([math.cos(a), 0, math.sin(a)])
        mid = d * s * 0.30 + [0, s * 0.45, 0]
        e = d * s * 0.42 + [0, s * g.uniform(0.7, 1.15), 0]
        col = hx(c) * g.uniform(0.94, 1.06)
        up = (e - mid) / np.linalg.norm(e - mid)
        m.tube([[0, -0.05, 0], mid, e, e + up * s * 0.06, e + up * s * 0.085], [s * 0.13, s * 0.10, s * 0.085, s * 0.062, 0.004], 7, col)
        f = mid + (d * 0.45 + np.array([-d[2], 0, d[0]]) * 0.4) * s * 0.6 + [0, s * 0.38, 0]
        up = (f - mid) / np.linalg.norm(f - mid)
        m.tube([mid, f, f + up * s * 0.05, f + up * s * 0.07], [s * 0.085, s * 0.07, s * 0.05, 0.004], 6, col)
    return m


def reef(seed):
    """Кораллы рифа: 0 - трубки, 1 - веер, 2 - мозговик."""
    m = Mesh(seed)
    g = m.rng
    if seed == 0:
        s = 0.55
        for i in range(6):
            a = 2 * math.pi * i / 6
            o = np.array([math.cos(a), 0, math.sin(a)]) * s * 0.24
            h, col = s * g.uniform(0.5, 1.1), hx(0xD9A03E) * g.uniform(0.94, 1.06)
            up = np.array([0.12 * math.cos(a), 1, 0.12 * math.sin(a)])
            m.tube([o - [0, 0.04, 0], o + up * h * 0.6, o + up * h * 0.95, o + up * h, o + up * h * 0.97, o + up * h * 0.70, o + up * h * 0.68], [s * 0.10, s * 0.12, s * 0.15, s * 0.145, s * 0.10, s * 0.08, 0.002], 8, [col, col, col, col, col * 0.9, col * 0.55, col * 0.5])
    elif seed == 1:
        s, c = 0.50, hx(0x9A6FC0)
        for i in range(9):
            a = -1.05 + 2.1 * i / 8
            e = np.array([math.sin(a) * s, math.cos(a) * s * 1.15, 0.10 * math.sin(i * 2.0)])
            m.tube([[0, -0.04, 0], e * 0.5 + [math.sin(a) * s * 0.10, 0, 0], e, e * 1.06], [s * 0.07, s * 0.075, s * 0.10, s * 0.02], 5, c * g.uniform(0.95, 1.05), kind=15, sway=[0, 0.2, 0.5, 0.5])
        for q in (0.45, 0.72, 0.95):
            m.tube([[math.sin(a) * s * q, math.cos(a) * s * 1.15 * q, 0.03] for a in np.linspace(-1.02, 1.02, 9)], s * 0.045, 4, c, kind=15, sway=0.4 * q)
    else:
        for q, (x, z, r) in enumerate(((0, 0, 0.34), (0.36, 0.14, 0.20), (-0.16, 0.32, 0.17))):
            V, F = knob([x, r * 0.35, z], [r, r * 0.75, r], (16, 11, 10)[q], (10, 7, 6)[q], q + 3, 0.12, 5.0)
            m.add(V, F, hx((0xD87A9A, 0xE8A04A, 0x5AA8A0)[q]))
    return m


def seagrass(seed):
    """Трава на дне: широкие ленты кустом, те же листья, что на берегу, только в тон воде."""
    m = Mesh(seed + 60)
    g = m.rng
    n, h = (11, 9)[seed], (0.62, 0.86)[seed]
    for q in range(n):
        a, k = q * 2.4 + g.uniform(-0.2, 0.2), (q + 0.5) / n
        r = (0.17, 0.13)[seed] * math.sqrt(k)
        blade(m, [math.cos(a) * r, -0.04, math.sin(a) * r], a, h * (1.15 - 0.45 * k) * g.uniform(0.88, 1.1), (0.045, 0.058)[seed], 0.10 + 0.55 * k, (0x3F9A78, 0x479AA4)[seed], (0xB6DA74, 0x98D4AC)[seed], (0.0, 0.36, 0.72), 15, (0.75, 1.0, 0.80), 0.6, 0.12 * k)
    return m


def pondweed(seed):
    """Рдест: гибкие стебли до самой поверхности, на них парами круглые листья."""
    m = Mesh(seed + 90)
    g = m.rng
    for q in range(5):
        a, r = q * 2.4, 0.10 * math.sqrt(q)
        p = np.array([math.cos(a) * r, -0.05, math.sin(a) * r])
        h = 1.0 + 0.22 * ((q * 3) % 5)
        P = [p + [0.10 * math.sin(i * 1.3 + q) * i / 5, h * i / 5, 0.10 * math.cos(i * 1.1 + q) * i / 5] for i in range(6)]
        m.tube(P, [0.020 - 0.0016 * i for i in range(6)], 3, [0x2F6A50, 0x3D7A54, 0x4D8A58, 0x5F985A, 0x74A65C, 0x8AB45E], kind=15, sway=[i / 5 for i in range(6)])
        for i in range(1, 6):
            for k in range(2):
                leaf(m, P[i], a + i * 1.4 + k * 3.14, 0.20 - 0.012 * i, 0.062, 0.07, 0.03, (0x2F7A58, 0x7A5A3E)[(q + i) % 4 == 0], (0xA8CF6A, 0xC98A54)[(q + i) % 4 == 0], cup=0.25, seg=2, tip=0.35, vein=False)
    return m


def lily(seed):
    """Кувшинка: круглые листья с вырезом лежат на воде, на одном цветок. Ноль - уровень воды."""
    m = Mesh(seed + 95)
    for q, (x, z, r) in enumerate(((0.0, 0.0, 0.36), (0.52, 0.22, 0.27), (-0.22, 0.50, 0.30), (0.30, -0.46, 0.22))[: 4 - seed]):
        n, cut = 14, q * 1.9 + 0.5
        lo, hi = np.array(hx(0x4E9152)), np.array(hx(0x93C062))
        V, C = [[x, 0.012, z]], [lo * 0.9]
        for i in range(n + 1):
            a = cut + 0.28 + (6.2832 - 0.56) * i / n
            V += [[x + math.cos(a) * r * 0.86, 0.016, z + math.sin(a) * r * 0.86], [x + math.cos(a) * r, 0.040, z + math.sin(a) * r]]
            C += [hi if i % 2 else hi * 0.94, lo]
        F = []
        for i in range(n):
            b = 1 + i * 2
            F += [[0, b + 2, b], [b, b + 2, b + 3], [b, b + 3, b + 1]]
        F = np.array(F)
        m.add(V, F, np.array(C))
        m.add(V, F[:, ::-1], np.array(C) * 0.7)
    for ring, (n, L, up, lo, hi) in enumerate(((8, 0.15, 0.05, 0xE58FB4, 0xFFE6F0), (6, 0.11, 0.11, 0xF0A8C6, 0xFFF4F8))):
        for q in range(n):
            leaf(m, [0.06, 0.03, 0.04], q * 6.2832 / n + ring * 0.5, L, 0.045, up, 0.0, lo, hi, cup=0.3, seg=3, tip=0.0, kind=0)
    m.ball([0.06, 0.08, 0.04], 0.034, 0xF6CF52, k=1)
    return m


def starfish(seed):
    m = Mesh(seed + 80)
    c, e = ((0xE07A4A, 0xF6B878), (0xB8567E, 0xE8A0B4))[seed]
    V, C = [[0, 0.045, 0]], [hx(e)]
    for i in range(10):
        a, r = i * math.pi / 5, 0.17 if i % 2 == 0 else 0.062
        V.append([math.cos(a) * r, 0.012 if i % 2 == 0 else 0.022, math.sin(a) * r])
        C.append(hx(c))
    m.add(V, [[0, (i + 1) % 10 + 1, i + 1] for i in range(10)], np.array(C), flat=True)
    for i in range(5):
        a = i * 2 * math.pi / 5
        for t in (0.045, 0.085, 0.12):
            m.ball([math.cos(a) * t, 0.046 - t * 0.20, math.sin(a) * t], 0.0085, e, k=0)
    return m


def kelp(seed):
    """Морская капуста набора: четыре-пять пухлых волнистых лент."""
    m = Mesh(seed)
    g = m.rng
    for i in range(5):
        ph, h = i * 1.7 + seed, 2.3 * (0.55 + 0.45 * ((i * 0.37 + seed * 0.21) % 1.0))
        o = np.array([math.cos(i * 1.9) * 0.18, -0.04, math.sin(i * 1.9) * 0.18])
        V, S, seg, col = [], [], 9, hx(0x6FAE3F if i % 2 else 0x4F9A5A) * g.uniform(0.93, 1.07)
        for q in range(seg):
            t = q / (seg - 1)
            c = o + [math.sin(t * 4.2 + ph) * 0.28 * t * h * 0.35, h * t, math.cos(t * 3.4 + ph) * 0.12]
            w = 0.15 * math.sin(min(1.0, t * 0.93 + 0.05) * math.pi) ** 0.6
            d = np.array([math.cos(t * 2.0 + ph), 0, math.sin(t * 2.0 + ph)])
            n = np.cross(d, [0, 1, 0])
            V += [c + d * w, c + n * 0.035, c - d * w, c - n * 0.035]
            S += [t] * 4
        F = []
        for q in range(seg - 1):
            for k in range(4):
                a, b = q * 4 + k, q * 4 + (k + 1) % 4
                F += [[a, b, b + 4], [a, b + 4, a + 4]]
        V, F = np.array(V), np.array(F)
        f0 = np.cross(V[F[0, 1]] - V[F[0, 0]], V[F[0, 2]] - V[F[0, 0]])
        if f0 @ (V[F[0]].mean(0) - V[:4].mean(0)) < 0:
            F = F[:, ::-1]
        m.add(V, F, np.clip(col, 0, 1), kind=4, sway=np.array(S))
    return m


def bamboo(seed, lod):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    for q in range((7, 5, 3)[lod]):
        x, z = g.uniform(-0.45, 0.45, 2)
        h = g.uniform(3.4, 5.2)
        n = (8, 5, 2)[lod]
        lean = g.uniform(-0.4, 0.4, 2)
        P = [[x + lean[0] * (i / n) ** 2, -0.1 + h * i / n, z + lean[1] * (i / n) ** 2] for i in range(n + 1)]
        m.tube(P, [0.045 * (1.12 if i % 2 else 0.95) for i in range(n + 1)], (7, 5, 3)[lod], lambda k, i: hx(0x8FA84A) if i % 2 else hx(0x6F8E3C))
        for j in range((9, 5, 2)[lod]):
            t = g.uniform(0.45, 1)
            i = min(n, int(t * n))
            a = g.uniform(0, 6.28)
            m.blade(P[i], np.array(P[i]) + [math.cos(a) * 0.5, 0.05, math.sin(a) * 0.5], 0.13 * (1, 1.3, 2.2)[lod], 0x55833A, 0x93B552, kind=3, seg=2, bend=0.15)
            m.blade(P[i], np.array(P[i]) + [math.cos(a) * 0.5, 0.05, math.sin(a) * 0.5], 0.13 * (1, 1.3, 2.2)[lod], 0x55833A, 0x86A84C, kind=3, seg=2, bend=0.15, up=[0, -1, 0])
    return m


def lumps(m, P, tris, r=0.09, light=0xC2BCB2, mid=0xAAA49B, dark=0x8E8A86, moss=0.0):
    """Камень-голыш: тот же многогранник, но с толстыми скруглениями, книзу чуть темнее. r - скругление в долях размера."""
    P = np.asarray(P, float)
    h = ConvexHull(P)
    n, d = h.equations[:, :3], h.equations[:, 3]
    size = float(np.ptp(P, axis=0).min())
    k = r * size

    def f(p):
        # Сглаженный максимум расстояний до граней - многогранник с пухлыми рёбрами.
        q = p @ n.T + d
        top = q.max(1)
        return top + k * np.log(np.exp((q - top[:, None]) / k).sum(1)) - k * 1.1

    lo, hi = P.min(0) - k * 0.4, P.max(0) + k * 0.4
    V, F, N = surface(f, lo, hi, max(size / 11, float((hi - lo).max()) / 34), tris)
    a, b, c = (np.array(hx(q)) for q in (dark, mid, light))
    t = N @ np.array([-0.45, 0.80, 0.40])
    y = (V[:, 1] - lo[1]) / (hi[1] - lo[1])
    col = np.where((t < 0.05)[:, None], a + (b - a) * ss(-0.85, 0.05, t)[:, None], b + (c - b) * ss(0.05, 0.95, t)[:, None]) * (0.86 + 0.16 * y)[:, None]
    if moss:
        w = np.array([n3(q, 2.2 / size, 3.0) for q in V])
        col += (np.array(hx(0x8FAE58)) - col) * (ss(0.55, 0.85, N[:, 1] + w * 0.35) * moss)[:, None]
    m.add(V, F, np.clip(col, 0, 1), N, kind=13)
    return m


def stone(seed, c, r, tris, moss=0.0):
    """Валун набора: пухлый голыш с пологими буграми; сверху может лежать мох."""
    m = Mesh(seed)
    sv = max(3, round(math.sqrt(tris / 3.4)))
    V, F = knob(c, r, max(5, round(tris / 2 / max(1, sv - 1))), sv, seed, 0.24 if tris > 30 else 0.10, 0.95)
    V[:, 1] = np.maximum(V[:, 1], c[1] - r[1] * 0.80)
    m.add(V, F, hx(0xAAA49B) * m.rng.uniform(0.95, 1.05), kind=13)
    if moss:
        N = m.N[0]
        k = ss(0.72, 0.95, N[:, 1] + 0.18 * np.sin(V[:, 0] * 7.0 + V[:, 2] * 5.0)) * moss
        m.C[0] = m.C[0] + (hx(0x86AB4C) - m.C[0]) * k[:, None]
    return m


def stack(seed, lod):
    """Морская скала: широкая наклонная глыба, у подножия валуны."""
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    sd = 1 if seed % 2 else -1
    lean, top = g.uniform(0.10, 0.17) * sd, g.uniform(8.5, 10.5)
    n = 7 if lod < 2 else 6
    jit = g.uniform(0.94, 1.06, n)
    ang = np.array([q * 6.283 / n + 0.35 + seed for q in range(n)]) + g.uniform(-0.12, 0.12, n)
    ring = lambda y, w, cut=0.0: [[math.cos(a) * 2.7 * w * k + lean * max(0, y), y + cut * math.cos(a) * sd, math.sin(a) * 1.6 * w * k] for a, k in zip(ang, jit)]
    # Одна цельная глыба с пухлыми рёбрами.
    lumps(m, ring(-2.5, 1.12) + ring(top * 0.45, 0.97) + ring(top * 0.94, 0.70, 0.7) + ring(top, 0.58, 0.9), (260, 100, 44)[lod], 0.10)
    for q in range(4):
        a = g.uniform(0, 6.28)
        m.put(stone(seed + 5 + q, [math.cos(a) * 3.0, g.uniform(-0.6, 0.1), math.sin(a) * 2.2], [g.uniform(0.9, 1.6), g.uniform(0.7, 1.1), g.uniform(0.8, 1.2)], (90, 36, 16)[lod]))
    return m


def build():
    out = {}
    trees = {"oak": oak, "birch": birch, "fir": fir, "pine": lambda s, l, **k: fir(s, l, pine=True, **k), "palm": palm, "jungle": jungle, "acacia": acacia, "cactus": cactus, "willow": willow, "dead": dead,
             "apple": lambda s, l, **k: oak(s, l, kind="apple", h=1.7, r=0.17, s=0.66, **k), "banana": lambda s, l, **k: palm(s, l, banana=True, **k)}
    for name, fn in trees.items():
        for v in range(2 if name in ("oak", "birch", "fir", "jungle") else 1):
            sd = 11 + v * 7 + len(name)
            globals()["_now"] = f"{name}{v}"
            for lod in range(3):
                m = fn(sd, lod)
                if name == "apple" and lod == 0:
                    for q in range(16):
                        a = q * 2.4
                        w = 0.98 * math.sin(0.5 + (q % 5) * 0.5)
                        m.ball([math.cos(a) * w * 1.12, 1.95 + 0.17 * (q % 6), math.sin(a) * w * 1.12], 0.075, 0xD8503A, k=1, kind=21)
                out[f"{name}{v}_l{lod}"] = m
            if name not in ("cactus", "dead"):
                out[f"{name}{v}_crown"] = fn(sd, 0, wood=False)
    for lod in range(3):
        out[f"bush0_l{lod}"] = bush(3, lod)
        out[f"bamboo0_l{lod}"] = bamboo(5, lod)
        for v in range(2):
            out["boulder"] = stone(3, [0, 0.14, 0], [0.34, 0.25, 0.29], 230)
            out[f"rock{v}_l{lod}"] = stone(v + 3, [0, 0.12, 0], ([0.60, 0.42, 0.50], [0.52, 0.38, 0.58])[v], (260, 220, 24)[lod])
        out[f"rock_big0_l{lod}"] = stone(9, [0, 0.55, 0], [1.75, 1.35, 1.45], (1000, 420, 40)[lod], 0.85).put(stone(10, [1.35, 0.2, 0.7], [0.85, 0.62, 0.72], (420, 180, 18)[lod]))
        for v in range(2):
            out[f"stack{v}_l{lod}"] = stack(21 + v * 3, lod)
    out["berry0_l0"] = bush(4, 0, 0xD8402F)
    out["berry0_l1"] = bush(4, 1)
    out["berry0_l2"] = bush(4, 2)
    out["bush_bare"] = bush(4, 0)
    out["fern"] = fern(2)
    out["reed"] = reed(2)
    out["tuft0"], out["tuft0_1"], out["tuft0_2"] = tuft(1), tuft(1, lod=1), tuft(1, lod=2)
    out["mushroom"], out["mushroom2"] = mushroom(0).bake(12, 0.2), mushroom(1).bake(12, 0.2)
    for v in range(4):
        out[f"flower{v}"] = flower(v)
    for k in ("wheat", "carrot", "potato", "corn", "pumpkin", "melon", "cotton", "flax", "herb", "cabbage", "rice", "tea"):
        for s in range(4):
            out[f"crop_{k}{s}"] = crop(k, s)
    out["agave"] = Mesh(6)
    for q in range(16):
        a = q * 2.4
        L = 0.62 - 0.02 * q
        out["agave"].hull([[math.cos(a + 1.57) * 0.05, 0.02, math.sin(a + 1.57) * 0.05], [-math.cos(a + 1.57) * 0.05, 0.02, -math.sin(a + 1.57) * 0.05], [math.cos(a) * 0.2, 0.10 + q * 0.012, math.sin(a) * 0.2], [math.cos(a) * L, 0.18 + q * 0.03, math.sin(a) * L], [0, 0.10, 0], [math.cos(a) * 0.24, 0.05 + q * 0.012, math.sin(a) * 0.24]], (0x5F8F72, 0x74A583)[q % 2])
    out["coral0"], out["coral1"], out["kelp"] = coral(1), coral(2), kelp(3)
    sh = Mesh(7)
    sh.tube([[-0.06, 0.03, 0], [-0.03, 0.035, 0], [0.02, 0.045, 0], [0.06, 0.03, 0]], [0.006, 0.03, 0.042, 0.012], 9, [0xE6B89C, 0xF0D4C0, 0xE6B89C, 0xF6E6DA], ridge=0.08)
    out["shell"] = sh
    for v in range(3):
        out[f"reef{v}"] = reef(v)
    for v in range(2):
        out[f"seagrass{v}"], out[f"starfish{v}"], out[f"lily{v}"] = seagrass(v), starfish(v), lily(v)
    out["pondweed"] = pondweed(1)
    for name, m in out.items():
        # Густота теней как у моделей набора: кроны, хвоя, кора, камень, грибы.
        m.dim = {1: 0.90, 2: 0.76, 3: 0.86, 10: 0.45, 11: 0.55, 13: 0.60, 14: 0.55, 15: 0.82} | ({0: 0.45} if name.startswith("mushroom") else {})
        if name.startswith("stack"):
            m.dim[13] = 0.95
    return out
