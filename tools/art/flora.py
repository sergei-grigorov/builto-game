"""Деревья, кусты, трава, камни, посевы."""

import math

import numpy as np

from lib import Mesh, hx, n3, ss

BARK = {
    "oak": (0x7A5A40, 0x9A7654, 0x553C2A), "birch": (0xE6DFD2, 0xF2EDE2, 0x5A5048), "fir": (0x6B4E38, 0x85644A, 0x4A3527),
    "pine": (0x8C5B3C, 0xA9714A, 0x5E3C28), "palm": (0x9A7B55, 0xB6966C, 0x6F5638), "jungle": (0x6F6048, 0x8C7B5C, 0x4C4230),
    "acacia": (0x7E6347, 0x99795A, 0x584330), "willow": (0x6E6349, 0x877A5C, 0x4C442F), "dead": (0x8E8273, 0xA79B8A, 0x655B4F),
}
LEAF = {
    "oak": (0x3A6A2E, 0x5D8A38, 0x93AE4C), "birch": (0x5E8234, 0x86A444, 0xB6C462), "apple": (0x47762F, 0x6B983A, 0x9DB850),
    "con": (0x24523A, 0x37694A, 0x5A8A58), "pine": (0x34613C, 0x4D7F49, 0x7A9F5A), "palm": (0x3E7A34, 0x5E9A3E, 0x94BC55),
    "jungle": (0x23602F, 0x3A7F38, 0x6AA548), "acacia": (0x55762F, 0x7A9438, 0xA9B352), "willow": (0x5B7A3C, 0x7F9A4C, 0xAAB968),
    "bush": (0x3F6A2F, 0x5F8737, 0x8DA54B),
}


def bark_col(kind, seed):
    a, b, c = (hx(q) for q in BARK[kind])
    if kind == "birch":
        def f(k, i):
            v = n3((k * 1.7, i * 2.9, seed), 1.0)
            return c if v > 0.28 else a + (b - a) * (0.5 + v)
    else:
        def f(k, i):
            v = ss(-0.5, 0.5, n3((k * 0.9, i * 0.8, seed), 1.0))
            col = a + (b - a) * v
            return col + (c - col) * 0.55 * (k % 2)
    return f


def trunk(m, kind, h, r0, r1, lean, lod, seed, flare=0.55):
    n, seg = ((11, 7), (7, 4), (4, 2))[lod]
    ys = np.linspace(0, 1, seg + 1) ** 1.25
    pts = [[lean[0] * t * t, -0.25 + (h + 0.25) * t, lean[1] * t * t] for t in ys]
    rad = [(r0 + (r1 - r0) * t) * (1 + flare * math.exp(-t * h * 2.6)) for t in ys]
    m.tube(pts, rad, n, bark_col(kind, seed), ridge=0.05 if lod < 2 and kind != "birch" else 0)
    return np.array(pts[-1])


def crown_round(m, top, s, kind, lod, wide=1.55, tall=1.0, n=(17, 11, 4), size=0.68, rise=1.1, leafkind=1):
    g = m.rng
    cc = np.asarray(top) + np.array([0, rise, 0]) * s
    cnt = n[lod]
    ph = g.uniform(0, 6)
    for q in range(cnt):
        a = q * 2.4 + ph
        h = (q + 0.5) / cnt
        w = wide * math.sin(math.acos(np.clip(1 - 1.72 * h - 0.05, -1, 1))) ** 0.8 if h < 0.98 else 0
        p = cc + np.array([math.cos(a) * w * 0.82, (-0.75 + 1.9 * h) * tall, math.sin(a) * w * 0.82]) * s
        m.clump(p, size * s * g.uniform(0.80, 1.2) * (1, 1.12, 1.55)[lod], LEAF[kind], cc, k=(1, 1, 0)[lod], fl=(46, 12, 0)[lod], top=1.6 * s, kind=leafkind)
    return cc


def limbs(m, kind, top, s, r, n, spread, up, lod, seed):
    if lod > 1:
        return
    for q in range(n):
        a = q * 6.283 / n + seed
        d = np.array([math.cos(a) * spread, up, math.sin(a) * spread]) * s
        m.tube([top - [0, 0.35 * s, 0], top - [0, 0.1 * s, 0] + d * 0.5, top + d], [r * 0.6, r * 0.45, r * 0.22], (6, 4)[lod], bark_col(kind, q))


def oak(seed, lod, wood=True, leaves=True, s=1.0, kind="oak", bark="oak", h=2.7, r=0.25):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.15, 0.15, 2)
    top = np.array([lean[0], h, lean[1]])
    if wood:
        top = trunk(m, bark, h, r, r * 0.62, lean, lod, seed)
        limbs(m, bark, top, s, r, 4, 0.9, 0.7, lod, seed)
    if leaves:
        crown_round(m, top, s, kind, lod)
    return m


def birch(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.2, 0.2, 2)
    top = np.array([lean[0], 3.6, lean[1]])
    if wood:
        top = trunk(m, "birch", 3.6, 0.15, 0.09, lean, lod, seed, 0.3)
        limbs(m, "birch", top - [0, 0.6, 0], 1, 0.11, 3, 0.6, 0.9, lod, seed)
    if leaves:
        crown_round(m, top - [0, 0.9, 0], 1, "birch", lod, wide=0.95, tall=1.5, n=(14, 9, 4), size=0.52, rise=1.5)
    return m


def fir(seed, lod, wood=True, leaves=True, pine=False):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    H = 6.6 if not pine else 7.4
    if wood:
        trunk(m, "pine" if pine else "fir", H * (0.62 if not pine else 0.9), 0.21, 0.07, g.uniform(-0.08, 0.08, 2), lod, seed, 0.4)
    if not leaves:
        return m
    if pine:
        for q in range((12, 8, 4)[lod]):
            t = q / (12, 8, 4)[lod]
            a = q * 2.4 + seed
            w = 1.35 * (1 - 0.75 * t)
            p = np.array([math.cos(a) * w * 0.62, H * (0.58 + 0.44 * t), math.sin(a) * w * 0.62])
            m.clump(p, 0.62 * (1.15 - 0.4 * t) * (1, 1.1, 1.5)[lod], LEAF["pine"], [0, H * 0.75, 0], k=(1, 1, 0)[lod], fl=(40, 10, 0)[lod], sq=0.55, kind=2, top=2, sway=0.7)
        return m
    T, k = ((8, 13), (6, 8), (3, 6))[lod]
    c0, c1, c2 = (hx(q) for q in LEAF["con"])
    for q in range(T):
        t = q / (T - 1)
        y = H * (0.13 + 0.71 * t)
        R = 1.55 * (1 - t * 0.86) * g.uniform(0.92, 1.08)
        ht = H * ((0.26, 0.30, 0.42)[lod] - 0.10 * t)
        M = k * 2
        a = np.arange(M) * np.pi / k + g.uniform(0, 6)
        o = np.arange(M) % 2
        rr = R * (np.where(o == 0, 1, 0.70) + g.uniform(-0.08, 0.08, M))
        ring = np.stack([np.cos(a) * rr, y - np.where(o == 0, 0.16 * R, 0), np.sin(a) * rr], 1)
        mid = np.stack([np.cos(a) * rr * 0.45, np.full(M, y + ht * 0.42), np.sin(a) * rr * 0.45], 1)
        inn = np.stack([np.cos(a) * rr * 0.2, np.full(M, y + ht * 0.18), np.sin(a) * rr * 0.2], 1)
        P = np.vstack([ring, mid, [[0, y + ht, 0]], inn])
        i = np.arange(M)
        j = (i + 1) % M
        F = [np.stack([i, j + M, j], 1), np.stack([i, i + M, j + M], 1), np.stack([i + M, np.full(M, 2 * M), j + M], 1)]
        if lod < 2:
            F += [np.stack([j, i + 2 * M + 1, i], 1), np.stack([j, j + 2 * M + 1, i + 2 * M + 1], 1)]
        tn = 1 + g.uniform(-0.12, 0.12)
        C = np.vstack([np.where(o[:, None] == 0, c2, c1) * tn, np.tile(c1 * tn * 0.92, (M, 1)), [c1], np.tile(c0 * 0.6, (M, 1))])
        N = np.vstack([np.stack([np.cos(a) * 0.85, np.full(M, 0.5), np.sin(a) * 0.85], 1), np.stack([np.cos(a) * 0.7, np.full(M, 0.7), np.sin(a) * 0.7], 1), [[0, 1, 0]], np.stack([np.cos(a) * 0.3, np.full(M, -0.9), np.sin(a) * 0.3], 1)])
        m.add(P, np.concatenate(F), C, N, kind=2, sway=np.concatenate([np.full(M, 0.8), np.full(M, 0.4), [0.2], np.zeros(M)]) * (0.4 + t * 0.6))
    return m


def palm(seed, lod, wood=True, leaves=True, banana=False):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    H = 4.6 if not banana else 1.7
    bend = g.uniform(0.5, 1.2) if not banana else 0.1
    n = (9, 6, 2)[lod]
    pts = [[bend * (i / n) ** 2, -0.25 + (H + 0.25) * i / n, 0.2 * math.sin(i)] for i in range(n + 1)]
    if wood:
        a, b, c = (hx(q) for q in BARK["palm"])
        m.tube(pts, [0.20 * (1 - 0.35 * i / n) * (1.12 if i % 2 else 0.94) for i in range(n + 1)], (9, 6, 4)[lod], lambda k, i: (a if i % 2 else b) * (0.9 + 0.1 * (k % 2)))
    if leaves:
        top = np.array(pts[-1])
        cnt = (11, 9, 6)[lod]
        c0, c1, c2 = (hx(q) for q in LEAF["palm"])
        for q in range(cnt):
            a = q * 6.283 / cnt + g.uniform(-0.2, 0.2)
            L = g.uniform(1.7, 2.2) * (0.85 if banana else 1)
            up = g.uniform(0.35, 0.75)
            seg = (6, 4, 2)[lod]
            d, sd = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
            V, C, S = [], [], []
            for i in range(seg + 1):
                t = i / seg
                p = top + d * L * t + np.array([0, up * math.sin(t * 2.2) - 1.3 * t * t, 0])
                w = (0.42 if banana else 0.36) * math.sin(math.pi * min(1, 0.12 + t * 0.88)) * (1 if banana or i % 2 else 0.72)
                V += [p - sd * w - [0, w * 0.55, 0], p, p + sd * w - [0, w * 0.55, 0]]
                C += [c1 * (0.9 + 0.2 * (i % 2)), c2, c1 * (0.9 + 0.2 * (i % 2))]
                S += [t, t, t]
            F = []
            for i in range(seg):
                b = i * 3
                F += [[b, b + 1, b + 4], [b, b + 4, b + 3], [b + 1, b + 2, b + 5], [b + 1, b + 5, b + 4]]
            F = np.array(F)
            m.add(V, F[:, ::-1], np.array(C), kind=3, sway=np.array(S))
            if lod < 2:
                m.add(V, F, np.array(C) * 0.72, kind=3, sway=np.array(S))
        if lod < 2 and not banana:
            for q in range(4):
                a = q * 1.57 + 0.4
                m.ball(top + [math.cos(a) * 0.20, -0.20, math.sin(a) * 0.20], 0.13, 0x7A5A36, k=1)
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
    lean = g.uniform(-0.3, 0.3, 2)
    top = np.array([lean[0], H, lean[1]])
    if wood:
        top = trunk(m, "jungle", H, 0.32, 0.17, lean, lod, seed, 0.9)
        limbs(m, "jungle", top, 1.2, 0.26, 5, 1.2, 0.55, lod, seed)
        if lod < 2:
            for q in range(5):
                a = q * 1.257 + seed
                d = np.array([math.cos(a), 0, math.sin(a)])
                P = [d * 0.22 + [0, 1.15, 0], d * 0.95 + [0, -0.15, 0], d * 0.2 + [0, -0.15, 0]]
                m.add(P, [[0, 1, 2], [2, 1, 0]], hx(0x6F6048), np.tile(np.cross(d, [0, 1, 0]), (3, 1)))
            for q in range(4):
                a = q * 1.7 + seed
                x, z = math.cos(a) * 1.2 + lean[0], math.sin(a) * 1.2 + lean[1]
                m.tube([[x, H + 0.4, z], [x * 1.05, H - 1.6, z * 1.02], [x, H - 3.1, z]], [0.02, 0.018, 0.014], 4, 0x4E6B34, kind=3, sway=[0, 0.5, 1])
    if leaves:
        crown_round(m, top, 1.35, "jungle", lod, wide=1.75, tall=0.62, n=(15, 10, 4), size=0.72, rise=0.6, leafkind=3)
    return m


def acacia(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.4, 0.4, 2)
    top = np.array([lean[0], 2.6, lean[1]])
    if wood:
        top = trunk(m, "acacia", 2.6, 0.20, 0.13, lean, lod, seed)
        limbs(m, "acacia", top, 1.3, 0.19, 5, 1.1, 0.75, lod, seed)
    if leaves:
        crown_round(m, top, 1.25, "acacia", lod, wide=1.9, tall=0.28, n=(14, 9, 4), size=0.60, rise=0.95, leafkind=3)
    return m


def willow(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.3, 0.3, 2)
    top = np.array([lean[0], 2.7, lean[1]])
    if wood:
        top = trunk(m, "willow", 2.7, 0.31, 0.2, lean, lod, seed, 0.7)
        limbs(m, "willow", top, 1.1, 0.27, 5, 1.0, 0.8, lod, seed)
    if leaves:
        cc = crown_round(m, top, 1.15, "willow", lod, wide=1.6, tall=0.7, n=(12, 8, 4), size=0.62, rise=0.95)
        for q in range((46, 22, 0)[lod]):
            a = q * 2.4
            w = g.uniform(1.1, 1.9)
            p = cc + np.array([math.cos(a) * w, g.uniform(-0.35, 0.25), math.sin(a) * w])
            L = g.uniform(1.0, 2.0)
            c = LEAF["willow"][int(g.integers(3))]
            d = np.array([math.cos(a) * 0.12, -L, math.sin(a) * 0.12])
            m.blade(p, p + d, 0.17, c, c, kind=1, seg=2, up=[math.cos(a), 0, math.sin(a)])
            m.blade(p + d * 0.01, p + d, 0.17, c, c, kind=1, seg=2, up=[-math.cos(a), 0, -math.sin(a)])
    return m


def dead(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    if not wood:
        return m
    top = trunk(m, "dead", 2.2, 0.17, 0.10, g.uniform(-0.2, 0.2, 2), lod, seed)

    def br(a, d, l, r, dep):
        b = a + d * l
        m.tube([a, b], [r, r * 0.55], (5, 4, 3)[lod], 0x978B7B)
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
    for q in range((5, 4, 2)[lod]):
        a = q * 2.4
        p = [math.cos(a) * 0.32, 0.32 + g.uniform(-0.05, 0.14), math.sin(a) * 0.32]
        m.clump(p, g.uniform(0.34, 0.46) * (1, 1.05, 1.3)[lod], LEAF["bush"], [0, 0.1, 0], k=(1, 1, 0)[lod], fl=(26, 8, 0)[lod], kind=1, sway=0.5)
    if berries and lod == 0:
        for q in range(22):
            a, h = g.uniform(0, 6.28), g.uniform(0.15, 0.95)
            r = 0.60 * math.sqrt(1 - (h - 0.4) ** 2 * 1.7)
            m.ball([math.cos(a) * r, h * 0.72, math.sin(a) * r], 0.038, berries, k=0)
    return m


def fern(seed):
    m = Mesh(seed)
    g = m.rng
    for q in range(11):
        a = q * 0.571 + g.uniform(-0.2, 0.2)
        L = g.uniform(0.45, 0.72)
        d = np.array([math.cos(a), 0, math.sin(a)])
        b = d * L + [0, 0.30, 0]
        c = (0x3E6B33, 0x567F3A, 0x6D9443)[q % 3]
        m.blade([0, 0.02, 0], b, 0.17, c, 0x93B154, kind=3, seg=4, bend=0.26)
        m.blade([0, 0.015, 0], b - [0, 0.005, 0], 0.17, c, 0x7E9C49, kind=3, seg=4, bend=0.26, up=[0, -1, 0])
    return m


def tuft(seed, n=7, h=0.30, w=0.030, spread=0.15):
    """Пучок травы: цвет белый, настоящий даёт земля под ним."""
    m = Mesh(seed)
    g = m.rng
    for q in range(n):
        a, r = g.uniform(0, 6.28), g.uniform(0, spread)
        p = np.array([math.cos(a) * r, 0, math.sin(a) * r])
        la = g.uniform(0, 6.28)
        hh = h * g.uniform(0.6, 1.15)
        side = np.array([math.cos(la + 1.57), 0, math.sin(la + 1.57)]) * w * g.uniform(0.7, 1.2)
        tip = p + np.array([math.cos(la) * hh * 0.42, hh, math.sin(la) * hh * 0.42])
        k = g.uniform(1.0, 1.35)
        m.add([p - side - [0, 0.03, 0], p + side - [0, 0.03, 0], tip], [[0, 1, 2]], np.array([[0.62] * 3, [0.62] * 3, [0.72 * k] * 3]), np.tile([0, 1.0, 0], (3, 1)), kind=4, sway=np.array([0, 0, 1.0]))
    return m


def reed(seed):
    m = Mesh(seed)
    g = m.rng
    for q in range(9):
        a, r = g.uniform(0, 6.28), g.uniform(0, 0.22)
        p = np.array([math.cos(a) * r, -0.1, math.sin(a) * r])
        h = g.uniform(0.9, 1.5)
        t = p + [g.uniform(-0.1, 0.1), h, g.uniform(-0.1, 0.1)]
        m.tube([p, t], [0.012, 0.008], 3, 0x7F9A4B, kind=4, sway=[0, 1])
        if q % 2 == 0:
            m.tube([t - [0, 0.02, 0], t + [0, 0.02, 0], t + [0, 0.18, 0], t + [0, 0.2, 0]], [0.008, 0.028, 0.026, 0.004], 6, 0x7A5230, kind=0, sway=1)
        else:
            m.blade(p, t + [g.uniform(-0.3, 0.3), -0.2, g.uniform(-0.3, 0.3)], 0.04, 0x66853C, 0xA3B25C, seg=2, bend=0.1)
    return m


def crop(kind, stage, seed=1):
    """Посевы: stage 0..3, на третьей - урожай."""
    m = Mesh(seed + stage)
    g = m.rng
    t = (0.22, 0.5, 0.8, 1.0)[stage]
    if kind == "wheat":
        for q in range(16):
            p = np.array([g.uniform(-0.2, 0.2), 0, g.uniform(-0.2, 0.2)])
            h = g.uniform(0.6, 0.85) * t
            top = p + [g.uniform(-0.08, 0.08), h, g.uniform(-0.08, 0.08)]
            m.tube([p, top], [0.007, 0.005], 3, (0x7C9A45, 0x8BA548, 0xA9AC50, 0xD9B45A)[stage], kind=4, sway=[0, 1])
            if stage > 1:
                m.tube([top, top + [0, 0.05, 0], top + [0.01, 0.13, 0]], [0.008, 0.02, 0.003], 4, (0, 0, 0xA9AC50, 0xE6BE62)[stage], kind=4, sway=1)
    elif kind in ("carrot", "potato", "herb", "cabbage", "tea"):
        c = {"carrot": 0x5F9A3C, "potato": 0x4F7F38, "herb": 0x6FA05A, "cabbage": 0x86B25C, "tea": 0x4E7A3A}[kind]
        for q in range(13):
            a = q * 2.4
            L = g.uniform(0.18, 0.30) * t + 0.03
            r = 0.10 if kind == "carrot" else 0.18
            m.blade([0, 0, 0], [math.cos(a) * r * (0.6 + t), L * (1.2 if kind != "cabbage" else 0.8), math.sin(a) * r * (0.6 + t)], (0.05, 0.10)[kind != "carrot"] * (0.6 + t), c, 0x9CC05A, seg=2, bend=0.03)
            m.blade([0, 0.002, 0], [math.cos(a) * r * (0.6 + t), L * (1.2 if kind != "cabbage" else 0.8), math.sin(a) * r * (0.6 + t)], (0.05, 0.10)[kind != "carrot"] * (0.6 + t), c, 0x86AC4E, seg=2, bend=0.03, up=[0, -1, 0])
        if stage == 3:
            if kind == "carrot":
                m.ball([0, 0.02, 0], [0.035, 0.03, 0.035], 0xE07B2E, k=1)
            if kind == "potato":
                for q in range(3):
                    m.ball([math.cos(q * 2.1) * 0.12, 0.02, math.sin(q * 2.1) * 0.12], [0.05, 0.035, 0.04], 0xC39A60, k=1)
            if kind == "herb":
                for q in range(6):
                    m.ball([math.cos(q) * 0.1, 0.33 + 0.02 * (q % 2), math.sin(q) * 0.1], 0.028, 0xB79AD8, k=0, kind=4, sway=1)
            if kind == "cabbage":
                m.ball([0, 0.13, 0], 0.13, 0xA9CC74, k=1, bump=0.1)
    elif kind in ("corn", "cotton", "flax", "rice"):
        h = {"corn": 1.6, "cotton": 0.8, "flax": 0.7, "rice": 0.6}[kind] * t
        for q in range({"corn": 1, "cotton": 3, "flax": 11, "rice": 12}[kind]):
            p = np.array([g.uniform(-0.12, 0.12), 0, g.uniform(-0.12, 0.12)]) if kind != "corn" else np.zeros(3)
            top = p + [g.uniform(-0.05, 0.05), h * g.uniform(0.85, 1), g.uniform(-0.05, 0.05)]
            m.tube([p, top], [0.022 if kind == "corn" else 0.008, 0.008 if kind == "corn" else 0.004], 5 if kind == "corn" else 3, 0x6F9A45 if kind != "rice" or stage < 3 else 0xCDB25A, kind=4, sway=[0, 1])
            if kind == "corn":
                for j in range(7):
                    a, y = j * 2.4, h * (0.15 + 0.11 * j)
                    m.blade([0, y, 0], [math.cos(a) * 0.45 * t, y + 0.25 * t, math.sin(a) * 0.45 * t], 0.08, 0x5E8F3C, 0x93B552, seg=3, bend=0.18)
                    m.blade([0, y - 0.002, 0], [math.cos(a) * 0.45 * t, y + 0.25 * t, math.sin(a) * 0.45 * t], 0.08, 0x5E8F3C, 0x86A84C, seg=3, bend=0.18, up=[0, -1, 0])
                if stage == 3:
                    for s in (-1, 1):
                        m.tube([[s * 0.05, h * 0.5, 0], [s * 0.09, h * 0.5 + 0.10, 0], [s * 0.11, h * 0.5 + 0.22, 0]], [0.02, 0.042, 0.012], 7, 0xF0C545, kind=4, sway=0.5)
            elif stage == 3 and kind == "cotton":
                for j in range(4):
                    m.ball(top - [g.uniform(-0.1, 0.1), j * 0.13, g.uniform(-0.1, 0.1)], 0.045, 0xF4F1EA, k=1, bump=0.2, kind=4, sway=0.8)
            elif stage == 3 and kind == "flax":
                m.ball(top, 0.022, 0x7F9BE0, k=0, kind=4, sway=1)
            elif stage > 1 and kind == "rice":
                m.tube([top, top + [0.05, -0.02, 0], top + [0.09, -0.1, 0]], [0.004, 0.012, 0.004], 3, 0xE0C470, kind=4, sway=1)
    elif kind in ("pumpkin", "melon"):
        for q in range(8):
            a = q * 0.785
            r = 0.38 * t + 0.05
            m.blade([math.cos(a) * r * 0.3, 0.03, math.sin(a) * r * 0.3], [math.cos(a) * r, 0.13, math.sin(a) * r], 0.17 * t + 0.03, 0x4F7F38, 0x82A84A, seg=2, bend=0.04)
        if stage > 1:
            R = 0.12 if stage == 2 else 0.21
            c, d = (hx(0xD8782B), hx(0xEE9A3E)) if kind == "pumpkin" else (hx(0x4E8A3E), hx(0x8DB85A))
            m.tube([[0, 0, 0], [0, R * 0.25, 0], [0, R * 0.8, 0], [0, R * 1.35, 0], [0, R * 1.5, 0]], [R * 0.4, R * 0.95, R * 1.1, R * 0.8, R * 0.2], 12, lambda k, i: d if k % 2 else c, ridge=0.05)
            m.tube([[0, R * 1.45, 0], [0.02, R * 1.45 + 0.07, 0]], [0.022, 0.014], 5, 0x6B7A3C, caps=0x8A9A50)
    return m


def flower(seed):
    m = Mesh(seed)
    g = m.rng
    c = (0xF3EFE2, 0xF0C64A, 0xB98AD0, 0xE0607A)[seed % 4]
    for q in range(5):
        p = np.array([g.uniform(-0.16, 0.16), 0, g.uniform(-0.16, 0.16)])
        h = g.uniform(0.16, 0.30)
        t = p + [g.uniform(-0.03, 0.03), h, g.uniform(-0.03, 0.03)]
        m.blade(p, t, 0.012, 0x5C8238, kind=4)
        a = np.arange(6) * np.pi / 3
        R = 0.030
        m.add(np.vstack([[t + [0, 0.006, 0]], t + np.stack([np.cos(a) * R, 0 * a, np.sin(a) * R], 1)]), [[0, (i + 1) % 6 + 1, i + 1] for i in range(6)], np.vstack([[hx(0xE8B23C)], np.tile(hx(c), (6, 1))]), np.tile([0, 1.0, 0], (7, 1)), kind=4, sway=1)
    return m


def mushroom(seed):
    m = Mesh(seed)
    for q, (x, z, s) in enumerate(((0, 0, 1), (0.10, 0.05, 0.65), (-0.06, 0.09, 0.5))):
        m.tube([[x, -0.02, z], [x, 0.09 * s, z]], [0.022 * s, 0.017 * s], 6, 0xEDE3D0)
        c = (0xB5532E, 0xC98A4A)[seed % 2]
        m.tube([[x, 0.07 * s, z], [x, 0.085 * s, z], [x, 0.12 * s, z], [x, 0.14 * s, z]], [0.02 * s, 0.062 * s, 0.045 * s, 0.006], 9, c)
    return m


def coral(seed):
    m = Mesh(seed)
    g = m.rng
    c = (0xE8785A, 0xD85A8A, 0xE8B04A)[seed % 3]

    def br(a, d, l, r, k):
        b = a + d * l
        m.tube([a, b], [r, r * 0.8], 5, c, caps=(None, 0xF6D0B8))
        if k:
            for _ in range(3):
                q = d + g.normal(0, 0.55, 3)
                q[1] = abs(q[1]) + 0.2
                br(b, q / np.linalg.norm(q), l * 0.72, r * 0.75, k - 1)

    br(np.array([0, -0.05, 0.0]), np.array([0, 1.0, 0]), 0.16, 0.05, 2)
    return m


def kelp(seed):
    m = Mesh(seed)
    g = m.rng
    for q in range(4):
        x, z = g.uniform(-0.25, 0.25, 2)
        h = g.uniform(1.2, 2.4)
        P = [np.array([x + 0.12 * math.sin(i * 1.3 + q), h * i / 6, z + 0.12 * math.cos(i * 1.1)]) for i in range(7)]
        for a, b in zip(P[:-1], P[1:]):
            m.blade(a, b, 0.12, 0x4E6B2E, 0x6F8A3A, kind=4, seg=1, up=[0, 0, 1])
        for i, p in enumerate(P[1:]):
            for s in (-1, 1):
                m.blade(p, p + [s * 0.32, 0.12, 0.05], 0.09, 0x5C7A34, 0x8AA548, kind=4, seg=2)
                m.blade(p, p + [s * 0.32, 0.12, 0.05], 0.09, 0x5C7A34, 0x8AA548, kind=4, seg=2, up=[0, -1, 0])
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


def build():
    out = {}
    trees = {"oak": oak, "birch": birch, "fir": fir, "pine": lambda s, l, **k: fir(s, l, pine=True, **k), "palm": palm, "jungle": jungle, "acacia": acacia, "cactus": cactus, "willow": willow, "dead": dead,
             "apple": lambda s, l, **k: oak(s, l, kind="apple", h=1.7, r=0.16, s=0.72, **k), "banana": lambda s, l, **k: palm(s, l, banana=True, **k)}
    for name, fn in trees.items():
        for v in range(2 if name in ("oak", "birch", "fir", "jungle") else 1):
            sd = 11 + v * 7 + len(name)
            for lod in range(3):
                m = fn(sd, lod)
                if name == "apple" and lod == 0:
                    for q in range(16):
                        a = q * 2.4
                        w = 0.98 * math.sin(0.5 + (q % 5) * 0.5)
                        m.ball([math.cos(a) * w, 2.05 + 0.13 * (q % 6), math.sin(a) * w], 0.055, 0xC8402E, k=1, kind=1)
                out[f"{name}{v}_l{lod}"] = m.bake(12, 1.4, 0.6) if lod < 2 else m
            if name not in ("cactus", "dead"):
                out[f"{name}{v}_crown"] = fn(sd, 0, wood=False).bake(12, 1.4, 0.6)
    for lod in range(3):
        out[f"bush0_l{lod}"] = bush(3, lod).bake(12, 0.8, 0.6)
        out[f"bamboo0_l{lod}"] = bamboo(5, lod)
        for v in range(2):
            out[f"rock{v}_l{lod}"] = Mesh(v).rock([0, 0.12, 0], [0.55, 0.42, 0.48], seed=v + 3, k=(2, 1, 0)[lod], cuts=(13, 9, 4)[lod])
        out[f"rock_big0_l{lod}"] = Mesh(4).rock([0, 0.55, 0], [1.7, 1.35, 1.45], seed=9, k=(3, 2, 1)[lod], cuts=(18, 12, 7)[lod]).rock([1.3, 0.2, 0.7], [0.8, 0.6, 0.7], seed=10, k=(2, 1, 0)[lod])
    out["berry0_l0"] = bush(4, 0, 0xC0344A).bake(12, 0.8, 0.6)
    out["berry0_l1"] = bush(4, 1)
    out["berry0_l2"] = bush(4, 2)
    out["bush_bare"] = bush(4, 0).bake(12, 0.8, 0.6)
    out["fern"] = fern(2).bake(8, 0.4, 0.5)
    out["reed"] = reed(2)
    out["tuft0"], out["tuft1"], out["tuft2"] = tuft(1), tuft(2, 6, 0.42, 0.034, 0.12), tuft(3, 3, 0.36, 0.05, 0.16)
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
    return out
