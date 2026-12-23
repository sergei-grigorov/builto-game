"""Деревья, кусты, трава, камни, посевы."""

import math

import numpy as np

from scipy.spatial import ConvexHull

from lib import Mesh, hx, n3, ss
from sdf import Shape, cells, ell, smax, smin, surface

BARK = {
    "oak": 0xB47955, "birch": 0xF9F5EC, "fir": 0x9D694D, "pine": 0xC68861, "palm": 0xD1835A, "jungle": 0x8D7657,
    "acacia": 0x9F7E59, "willow": 0x89774F, "dead": 0xACA090,
}
# Средний тон листвы; тень и свет из него делает шейдер.
LEAF = {
    "oak": 0x79A34C, "birch": 0x9BB352, "apple": 0x85AB4F, "con": 0x4A8661, "pine": 0x5A925F, "palm": 0x66AD4C,
    "jungle": 0x57985C, "acacia": 0x9BAB51, "willow": 0x9BB159, "bush": 0x78A14D,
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
    n, seg = ((15, 9), (9, 5), (5, 2))[lod]
    ys = np.concatenate([[-0.30], (np.linspace(0, 1, seg) ** 1.55) * h])
    a = np.arange(n) * 2 * np.pi / n
    V = []
    for y in ys:
        t = max(0.0, y / h)
        R = trunk_radius(r, h, a, max(y, 0))
        V.append(np.stack([np.cos(a) * R + lean[0] * t * t, np.full(n, y), np.sin(a) * R + lean[1] * t * t], 1))
    V = np.concatenate(V)
    q, i = np.arange(n)[None], np.arange(len(ys) - 1)[:, None] * n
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
        m.tube([a, b, e], [r * 0.55, r * 0.40, r * 0.16], (7, 5)[lod], BARK[kind], kind=bark_kind(kind))
        if lod == 0:
            for _ in range(2):
                d = (e - b) + g.normal(0, 0.35, 3)
                m.tube([b, b + d * 0.8], [r * 0.24, r * 0.06], 4, BARK[kind], kind=bark_kind(kind))


def crown(m, balls, col, kind, lod, seed, tris=(1100, 380, 120), cell=0.5, lump=0.20, squash=1.0, sway=1.0, res=0.10):
    """Крона из гладких крупных шапок. Рисунка листьев нет: светлый верх и тёмный низ каждой шапки кладёт шейдер."""
    C, R = np.array([b[0] for b in balls], float), np.array([b[1] for b in balls], float) * 1.06

    def f(p):
        d = None
        for c, r in zip(C, R):
            e = np.linalg.norm((p - c) * [1, 1 / squash, 1], axis=1) - r
            d = e if d is None else smin(d, e, 0.07)
        return d * 0.8

    pad = 0.2
    V, F, N = surface(f, (C - R[:, None] - pad).min(0), (C + R[:, None] + pad).max(0), res * (1, 1.3, 2.0)[lod], min(tris[lod], (1100, 380, 120)[lod]))
    cc = np.average(C, axis=0, weights=R ** 3)
    out = V - cc
    out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-9
    m.add(V, F, hx(col), N * 0.8 + out * 0.3, kind=kind, sway=sway * np.clip((V[:, 1] - C[:, 1].min() + 1) / 3, 0.2, 1))
    return cc


def oak_balls(g, c, s=1.0):
    B = [((0, 0.35, 0), 1.05)]
    ph = g.uniform(0, 6.28)
    for i in range(6):
        a, w = ph + i * 1.047, g.uniform(1.0, 1.25)
        B.append(((math.cos(a) * w, g.uniform(-0.45, 0.0), math.sin(a) * w), g.uniform(0.70, 0.88)))
    for i in range(3):
        a = ph + 0.5 + i * 2.09
        B.append(((math.cos(a) * 0.62, 0.95 + g.uniform(-0.1, 0.15), math.sin(a) * 0.62), g.uniform(0.62, 0.75)))
    return [(np.asarray(c) + np.array(p) * s, r * s) for p, r in B]


def oak(seed, lod, wood=True, leaves=True, s=1.0, kind="oak", bark="oak", h=2.7, r=0.27):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.12, 0.12, 2)
    top = np.array([lean[0], h, lean[1]])
    B = oak_balls(g, top + [0, 0.92 * s, 0], s)
    if wood:
        trunk(m, bark, h + 0.5 * s, r, lean, lod)
        limbs(m, bark, top + [0, 0.35 * s, 0], [b[0] for b in B[1:7:2 if lod else 1]], r, lod)
    if leaves:
        crown(m, B, LEAF[kind], 1, lod, seed, cell=0.5 * s, res=0.10 * s)
    return m


def birch(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lean = g.uniform(-0.12, 0.12, 2)
    ph = g.uniform(0, 6.28)
    B = [((0, 3.3, 0), 0.75), ((0, 4.3, 0), 0.68), ((0.05, 5.1, 0), 0.46)]
    for i in range(5):
        a = ph + i * 1.257
        B.append(((math.cos(a) * 0.58, 2.75 + g.uniform(0, 0.5), math.sin(a) * 0.58), g.uniform(0.42, 0.55)))
    for i in range(4):
        a = ph + 0.4 + i * 1.571
        B.append(((math.cos(a) * 0.45, 3.9 + g.uniform(0, 0.4), math.sin(a) * 0.45), g.uniform(0.40, 0.50)))
    B = [(np.array(p) + [lean[0], 0.25, lean[1]], r) for p, r in B]
    if wood:
        trunk(m, "birch", 4.3, 0.155, lean, lod)
        limbs(m, "birch", np.array([lean[0], 3.2, lean[1]]), [b[0] for b in B[3:9:2 if lod else 1]], 0.12, lod)
    if leaves:
        crown(m, B, LEAF["birch"], 1, lod, seed, tris=(1500, 460, 130), cell=0.40, lump=0.17)
    return m


def fir(seed, lod, wood=True, leaves=True, pine=False):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    if pine:
        H = 6.0
        B = []
        for q in range(7):
            t, a = q / 6, q * 2.4 + seed
            w = 0.95 * (1 - 0.8 * t)
            B.append((np.array([math.cos(a) * w, 4.4 + 2.9 * t, math.sin(a) * w]), 0.86 - 0.32 * t))
        if wood:
            trunk(m, "pine", H + 0.8, 0.22, g.uniform(-0.08, 0.08, 2), lod)
            limbs(m, "pine", np.array([0, 4.9, 0]), [b[0] for b in B[:5]], 0.13, lod)
        if leaves:
            crown(m, B, LEAF["pine"], 2, lod, seed, tris=(1500, 460, 130), cell=0.46, lump=0.18, squash=0.62, sway=0.7)
        return m
    H = 5.6
    if wood:
        trunk(m, "fir", 3.6, 0.21, g.uniform(-0.05, 0.05, 2), lod)
    if not leaves:
        return m
    T, k = ((6, 9), (6, 7), (4, 5))[lod]
    col = hx(LEAF["con"])
    for q in range(T):
        u = q / (T - 1)
        yb, ht = H * (0.15 + 0.66 * u), H * (0.38 - 0.13 * u)
        R = 1.62 * (1 - 0.80 * u)
        n = (k - q if lod < 2 else k)
        n = max(4, n)
        M = n * (4 if lod == 0 else 2)
        a = np.arange(M) * 2 * np.pi / M + q * 0.9 + seed
        w = np.abs(np.sin((a - a[0]) * n / 2)) if lod == 0 else (np.arange(M) % 2).astype(float)
        rim = R * (0.93 + 0.13 * w)
        # Юбка лапника: верх, перегиб, волнистый край и подворот.
        rows = [(0.02, np.full(M, yb + ht)), (0.42 * R, np.full(M, yb + ht * 0.50)), (0.80 * R, np.full(M, yb + ht * 0.13)), (rim, yb - 0.02 - 0.13 * R * w), (rim * 0.90, yb + 0.03 - 0.10 * R * w), (0.35 * R, np.full(M, yb + ht * 0.10))]
        if lod == 2:
            rows = [rows[0], rows[3], rows[5]]
        P = np.concatenate([np.stack([np.cos(a) * rr, y, np.sin(a) * rr], 1) for rr, y in rows])
        i, j = np.arange(len(rows) - 1)[:, None] * M, np.arange(M)[None]
        j2 = (j + 1) % M
        F = np.concatenate([np.stack([i + j, i + j2, i + M + j2], -1).reshape(-1, 3), np.stack([i + j, i + M + j2, i + M + j], -1).reshape(-1, 3)])
        sl = [0.9, 0.55, 0.45, 0.25, -0.8, -1.0] if lod < 2 else [0.9, 0.3, -1.0]
        N = np.concatenate([np.stack([np.cos(a) * math.sqrt(1 - min(1, abs(e)) ** 2 + 0.05), np.full(M, e), np.sin(a) * math.sqrt(1 - min(1, abs(e)) ** 2 + 0.05)], 1) for e in sl])
        tone = [1.0, 1.0, 1.02, 1.12, 0.72, 0.55] if lod < 2 else [1.0, 1.06, 0.6]
        C = np.concatenate([np.tile(col * t * (0.97 + 0.06 * (q % 2)), (M, 1)) for t in tone])
        sw = np.concatenate([np.full(M, v) for v in ([0, 0.2, 0.5, 0.8, 0.8, 0.2] if lod < 2 else [0, 0.8, 0.2])]) * (0.4 + 0.6 * u)
        m.add(P, F, C, N, kind=2, sway=sw)
    return m


def frond(m, top, a, L, up, drop, W, cuts, lod):
    """Лист пальмы: дуга, с которой по обе стороны свисает полотно. Вдоль хребта светлая полоса, край разрезан на острые зубцы, все смотрят к концу листа."""
    d, sd = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
    hi, mid, lo, tip = (np.array(hx(c)) for c in (0xC6C740, 0x7FA03C, 0x1C565F, 0xA3B23E))
    rib = lambda t: top + d * L * (t - 0.16 * t * t) + np.array([0, up * math.sin(min(1.0, t * 1.15) * math.pi * 0.62) - drop * t ** 2.4, 0])
    wide = lambda t: W * math.sin(math.pi * min(1, 0.10 + 0.90 * min(t, 1))) ** 0.62 if t < 0.999 else 0.0
    top_c = lambda t: hi + (tip - hi) * t
    low_c = lambda t: lo + (tip - lo) * max(0.0, min(1.0, t) * 1.4 - 0.80)
    step = (5, 3, 1)[lod]
    n = max(1, cuts)
    # Последний зубец и есть кончик листа, иначе по бокам торчат усики.
    edge = [(q / n) ** 0.92 for q in range(n)] + [1.0]
    inner = 0.40
    for s in (-1, 1):
        side = sd * s * 0.62 - np.array([0, 0.78, 0]) + d * 0.18
        V, F, C, S = [], [], [], []

        def quad(rows):
            """rows: столбцы вдоль листа, в каждом одинаковое число точек (место, цвет, t)."""
            k, b0 = len(rows[0]), len(V)
            for row in rows:
                for p, c, t in row:
                    V.append(p), C.append(c), S.append(min(t, 1.0))
            for x in range(len(rows) - 1):
                for y in range(k - 1):
                    b = b0 + x * k + y
                    F.extend([[b, b + 1, b + k + 1], [b, b + k + 1, b + k]])

        for q in range(len(edge) - 1):
            t0, t1 = edge[q], edge[q + 1]
            last = q == len(edge) - 2
            m_ = step * (1 if cuts else 4)
            strip, tooth = [], []
            for x in range(m_ + 1):
                u = x / m_
                t = t0 + (t1 - t0) * u
                w = wide(t)
                p = rib(t)
                strip.append([(p, top_c(t), t), (p + side * w * inner * 0.86, top_c(t) * 0.8 + mid * 0.2, t), (p + side * w * inner * 1.08, mid * 0.25 + low_c(t) * 0.75, t)])
                # Внешний край зубца уходит вперёд, к концу листа.
                te = t if last or not cuts else t + 0.075 * (1.0 - 0.6 * t1) * u ** 1.6
                we = wide(min(te, 0.97)) * (1.0 if not cuts else 0.50 + 0.54 * math.sin(u * 1.5708) if not last else 0.50 + 0.50 * math.sin(min(1.0, u * 1.8) * 1.5708)) if t < 0.999 else 0.0
                tooth.append([(p + side * w * inner * 1.08, mid * 0.25 + low_c(t) * 0.75, t), (rib(te) + side * we, low_c(te), te)])
            quad(strip)
            quad(tooth)
        F, V, C = np.array(F), np.array(V), np.clip(np.array(C), 0, 1)
        if s > 0:
            F = F[:, ::-1]
        m.add(V, F, C, kind=15, sway=np.array(S))
        m.add(V, F[:, ::-1], C * [0.70, 0.84, 0.94], kind=15, sway=np.array(S))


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
        m.tube(pts, trunk_radius(r0, H, 1.2, np.maximum(0, a * H)), (14, 8, 5)[lod], BARK["palm"], kind=14)
    if leaves:
        top = np.array(pts[-1]) + [0, 0.05, 0]
        cnt = 8 if not banana else 7
        for q in range(cnt):
            a = q * 6.283 / cnt + g.uniform(-0.15, 0.15)
            high = q % 2 == 0
            frond(m, top, a, g.uniform(2.5, 2.9) * (0.72 if banana else 1), g.uniform(0.95, 1.25) if high else g.uniform(0.35, 0.55), g.uniform(1.7, 2.1) if high else g.uniform(2.3, 2.7), 0.60 if banana else 0.78, 0 if banana else 5, lod)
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
        crown(m, B, LEAF["jungle"], 3, lod, seed, tris=(1900, 560, 170), cell=0.62, lump=0.22, squash=0.80, res=0.12)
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
        crown(m, B, LEAF["acacia"], 3, lod, seed, tris=(1400, 460, 140), cell=0.5, lump=0.16, squash=0.42)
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
        crown(m, B, LEAF["willow"], 1, lod, seed, tris=(1900, 620, 170), cell=0.42, lump=0.16)
    return m


def dead(seed, lod, wood=True, leaves=True):
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    if not wood:
        return m
    top = trunk(m, "dead", 2.2, 0.17, g.uniform(-0.2, 0.2, 2), lod)

    def br(a, d, l, r, dep):
        b = a + d * l
        m.tube([a, b], [r, r * 0.55], (6, 5, 4)[lod], BARK["dead"], kind=10)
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
    B = [(np.array([0, 0.34, 0]), 0.40)]
    for q in range(5):
        a = q * 1.257 + seed
        B.append((np.array([math.cos(a) * 0.36, 0.24 + g.uniform(-0.03, 0.10), math.sin(a) * 0.36]), g.uniform(0.26, 0.33)))
    crown(m, B, LEAF["bush"], 1, lod, seed, tris=(620, 220, 80), cell=0.26, lump=0.16, sway=0.5, res=0.045)
    if berries and lod == 0:
        # Ягоды сажаем на саму крону: берём её вершину в нужную сторону.
        P, N = m.arrays()[:2]
        o = np.array([0, 0.28, 0])
        U = (P - o) / (np.linalg.norm(P - o, axis=1, keepdims=True) + 1e-9)
        for q in range(20):
            a, y = q * 2.4, 0.05 + 0.80 * ((q * 0.618) % 1)
            w = math.sqrt(1 - y * y)
            i = int((U @ np.array([math.cos(a) * w, y, math.sin(a) * w])).argmax())
            m.ball(P[i] + N[i] * 0.012, 0.038, berries, k=1)
    return m


def leafy(seed, n, h, w, spread, lo=0x1C5A56, hi=0xA9B638, seg=4, kind=4):
    """Кустик заострённых листьев: у земли тёмно-бирюзовые, к кончику жёлто-зелёные."""
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    lo, hi = np.array(hx(lo)), np.array(hx(hi))
    for q in range(n):
        a = q * 2.4 + g.uniform(-0.2, 0.2)
        k = (q + 0.5) / n
        p = np.array([math.cos(a), 0, math.sin(a)]) * spread * math.sqrt(k)
        H = h * (1.15 - 0.55 * k) * g.uniform(0.85, 1.12)
        out = np.array([math.cos(a), 0, math.sin(a)]) * (0.10 + 0.75 * k)
        f = a + g.uniform(-0.6, 0.6)
        sd = np.array([-math.sin(f), 0, math.cos(f)])
        V, C, S = [], [], []
        for i in range(seg + 1):
            t = i / seg
            c = p + np.array([0, H * t - 0.03, 0]) + out * H * t * t
            ww = w * (h and H / h) * math.sin(math.pi * min(1.0, 0.16 + t * 0.84)) ** 0.8 if i < seg else 0.0
            col = lo + (hi - lo) * ss(0.05, 0.95, t)
            V += [c - sd * ww, c + sd * ww]
            C += [col * 0.93, col]
            S += [t, t]
        F = []
        for i in range(seg):
            b = i * 2
            F += [[b, b + 1, b + 3], [b, b + 3, b + 2]]
        F = np.array(F)
        m.add(V, F, np.array(C), kind=kind, sway=np.array(S))
        m.add(V, F[:, ::-1], np.array(C) * 0.92, kind=kind, sway=np.array(S))
    return m


def fern(seed):
    return leafy(seed, 15, 0.86, 0.125, 0.30, 0x174F55, 0xA9B638)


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


def tuft(seed, n=6, h=0.30, w=0.045, spread=0.10):
    return leafy(seed, n, h, w, spread, 0x3F7A4C, 0xC2CC52, 3)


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
    m = leafy(seed, 9, 1.05, 0.060, 0.13, 0x2C6B4E, 0xB4C452, 4, 15)
    g = m.rng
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


def flower(seed):
    m = Mesh(seed)
    g = m.rng
    c, mid = ((0xFFFFFF, 0xFFC93A), (0xFFD23C, 0xF09A1C), (0xBE92F4, 0xFFC93A), (0xFF8FA8, 0xFFE27A))[seed % 4]
    for q in range(3):
        a = q * 2.1 + seed
        p = np.array([math.cos(a) * 0.10, 0, math.sin(a) * 0.10])
        h = g.uniform(0.20, 0.32)
        t = p + [math.cos(a) * 0.05, h, math.sin(a) * 0.05]
        m.tube([p - [0, 0.03, 0], t], [0.0075, 0.006], 4, 0x6FAE34, kind=4, sway=[0, 1])
        R = g.uniform(0.050, 0.062)
        ang = np.arange(10) * np.pi / 5
        rr = np.where(np.arange(10) % 2 == 0, R, R * 0.52)
        V = np.vstack([[t + [0, 0.004, 0]], t + np.stack([np.cos(ang) * rr, np.where(np.arange(10) % 2 == 0, 0.010, 0), np.sin(ang) * rr], 1)])
        m.add(V, [[0, (i + 1) % 10 + 1, i + 1] for i in range(10)], np.tile(hx(c), (11, 1)), np.tile([0, 1.0, 0], (11, 1)), kind=4, sway=1)
        m.ball(t + [0, 0.008, 0], [0.019, 0.013, 0.019], mid, k=1, kind=4, sway=1)
    for q in range(5):
        leaf_blade(m, [0, -0.02, 0], q * 1.257 + 0.4, g.uniform(0.12, 0.20), 0.020, 0.7, hx(0x79BC2C), hx(0xB6E458), seg=2)
    return m


def mushroom(seed):
    m = Mesh(seed)
    c = (0xE4572E, 0xC98A4A)[seed % 2]
    for q, (x, z, s) in enumerate(((0, 0, 1.25), (0.13, 0.06, 0.75), (-0.08, 0.11, 0.55))):
        m.tube([[x, -0.02, z], [x + 0.006, 0.05 * s, z], [x + 0.012 * s, 0.105 * s, z]], [0.030 * s, 0.024 * s, 0.022 * s], 9, 0xFDF0DC)
        y = 0.10 * s
        m.tube([[x + 0.012 * s, y + 0.004, z], [x + 0.012 * s, y, z], [x + 0.012 * s, y + 0.022 * s, z], [x + 0.012 * s, y + 0.048 * s, z], [x + 0.012 * s, y + 0.058 * s, z]], [0.02 * s, 0.076 * s, 0.078 * s, 0.045 * s, 0.006], 14, [0xF3DEC0, c, c, c, c])
        if seed % 2 == 0 and q < 2:
            for k in range(6):
                a, r = k * 1.05, (0.050 if k else 0.004) * s
                m.ball([x + 0.012 * s + math.cos(a) * r, y + (0.044 if k else 0.058) * s, z + math.sin(a) * r], [0.013 * s, 0.007 * s, 0.013 * s], 0xFFF6E8, k=1)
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


def reef(seed):
    """Кораллы рифа: 0 - трубки, 1 - веер, 2 - бугристый шар."""
    m = Mesh(seed)
    g = m.rng
    if seed == 0:
        for q in range(8):
            a, d = q * 2.4, 0.075 * math.sqrt(q)
            p = np.array([math.cos(a) * d, -0.04, math.sin(a) * d])
            h, r = g.uniform(0.22, 0.52) * (1.15 - 0.10 * math.sqrt(q)), g.uniform(0.032, 0.050)
            t = p + [p[0] * 0.9, h, p[2] * 0.9]
            c = (0xE2A24E, 0xD98A5A)[q % 2]
            m.tube([p, p * 0.5 + t * 0.5, t], [r * 0.85, r, r * 1.25], 7, c)
            m.tube([t, t - [0, 0.03, 0]], [r * 1.25, r * 0.75], 7, 0xF6DDA8)
            m.tube([t - [0, 0.03, 0], t - [0, 0.032, 0]], [r * 0.75, 0.002], 7, 0x8A4E3C)
    elif seed == 1:
        c0, c1 = np.array(hx(0xA85A9A)), np.array(hx(0xE79AC4))
        for q in range(3):
            f = q * 1.05 + 0.3
            u = np.array([math.cos(f), 0, math.sin(f)])
            R, n = g.uniform(0.34, 0.50), 9
            V, C = [[0, -0.03, 0]], [c0]
            for i in range(n):
                a = math.radians(28 + 124 * i / (n - 1))
                r = R * (0.86 + 0.14 * (i % 2)) * (0.85 + 0.3 * math.sin(a) ** 2)
                V.append(u * math.cos(a) * r + [0, math.sin(a) * r, 0] + np.array([-u[2], 0, u[0]]) * 0.03 * math.sin(i * 1.3))
                C.append(c1 if i % 2 else c1 * 0.88)
            F = [[0, i + 1, i + 2] for i in range(n - 1)]
            N = np.tile([-u[2], 0.3, u[0]], (len(V), 1))
            m.add(V, F, np.array(C), N, kind=15, sway=[0] + [0.5] * n)
            m.add(V, [x[::-1] for x in F], np.array(C) * 0.86, -N, kind=15, sway=[0] + [0.5] * n)
            for i in range(1, n - 1, 2):
                m.tube([[0, 0, 0], np.array(V[i + 1]) * 0.94], [0.012, 0.005], 4, 0x8E4683)
    else:
        for q, (x, z, r) in enumerate(((0, 0, 0.24), (0.24, 0.10, 0.15), (-0.12, 0.22, 0.13))):
            m.ball([x, r * 0.45, z], [r, r * 0.86, r], (0x8DB06A, 0x7AA58A, 0xC9A65A)[q], k=2, bump=0.16, f=7.0 / (r * 6))
    return m


def seagrass(seed):
    """Трава на дне: широкие ленты кустом, те же листья, что на берегу, только в тон воде."""
    return leafy(seed + 60, (13, 10)[seed], (0.62, 0.86)[seed], (0.058, 0.075)[seed], (0.17, 0.13)[seed], (0x1F5F58, 0x25566A)[seed], (0xA6CC62, 0x86C49A)[seed], 5, 15)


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
    """Морская капуста: пучок длинных волнистых лент с заострёнными концами."""
    m = Mesh(seed)
    g = m.rng
    lo, hi = np.array(hx(0x1F5F5C)), np.array(hx(0x9BB347))
    for q in range(7):
        a = q * 2.4 + g.uniform(-0.3, 0.3)
        x, z = math.cos(a) * 0.09 * math.sqrt(q), math.sin(a) * 0.09 * math.sqrt(q)
        h, w, f = g.uniform(1.1, 2.3), g.uniform(0.07, 0.10), a + g.uniform(-0.7, 0.7)
        sd, d = np.array([-math.sin(f), 0, math.cos(f)]), np.array([math.cos(f), 0, math.sin(f)])
        V, C, S, seg = [], [], [], 9
        for i in range(seg + 1):
            t = i / seg
            c = np.array([x, h * t - 0.03, z]) + d * (0.13 * math.sin(t * 7.0 + q) * t + 0.18 * t * t) + sd * 0.05 * math.sin(t * 5.0 + q * 2)
            ww = w * (0.55 + 0.45 * math.sin(math.pi * min(1.0, 0.1 + t))) * (1.0 if i < seg else 0.0)
            col = lo + (hi - lo) * ss(0.0, 0.95, t)
            V += [c - sd * ww, c, c + sd * ww]
            C += [col * 0.92, col * 1.08, col * 0.92]
            S += [t, t, t]
        F = []
        for i in range(seg):
            for k in range(2):
                b = i * 3 + k
                F += [[b, b + 1, b + 4], [b, b + 4, b + 3]]
        F = np.array(F)
        m.add(V, F, np.array(C), kind=4, sway=np.array(S))
        m.add(V, F[:, ::-1], np.array(C) * 0.92, kind=4, sway=np.array(S))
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


def planes(m, P, light=0xCDB9B2, mid=0xA8969B, dark=0x6A6680):
    """Камень из нескольких ровных граней: каждая своего тона, книзу чуть темнее."""
    P = np.asarray(P, float)
    h = ConvexHull(P)
    n = h.equations[:, :3]
    # Соседние треугольники почти одной грани красим одинаково.
    k = n @ np.array([-0.45, 0.80, 0.40])
    a, b, c = (np.array(hx(q)) for q in (dark, mid, light))
    F = h.simplices.copy()
    T = P[F]
    fn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    bad = np.einsum("ij,ij->i", fn, n) < 0
    F[bad] = F[bad][:, ::-1]
    y0, y1 = P[:, 1].min(), P[:, 1].max()
    for i, f in enumerate(F):
        t = round(float(k[i]) * 4) / 4
        col = a + (b - a) * ss(-0.75, 0.05, t) if t < 0.05 else b + (c - b) * ss(0.05, 0.85, t)
        C = np.array([col * (0.88 + 0.16 * (P[v][1] - y0) / (y1 - y0 + 1e-6)) for v in f])
        m.add(P[f], [[0, 1, 2]], np.clip(C, 0, 1), np.tile(n[i], (3, 1)), kind=13)
    return m


def stone(seed, c, r, tris, cell=0.62):
    """Валун: полтора десятка точек, плоское дно."""
    g = np.random.default_rng(seed)
    cnt = 13 if tris > 200 else 10 if tris > 70 else 7
    P = []
    for q in range(cnt):
        y = 1 - 1.55 * (q + 0.5) / cnt
        a, w = q * 2.4 + g.uniform(-0.3, 0.3), math.sqrt(max(0.05, 1 - y * y))
        P.append(np.array([math.cos(a) * w, y, math.sin(a) * w]) * g.uniform(0.90, 1.06) * np.asarray(r) + np.asarray(c))
    return planes(Mesh(seed), P)


def stack(seed, lod):
    """Морская скала: широкая наклонная плита в несколько ровных граней, у подножия валуны."""
    m = Mesh(seed)
    g = np.random.default_rng(seed)
    sd = 1 if seed % 2 else -1
    lean, top = g.uniform(0.10, 0.17) * sd, g.uniform(8.5, 10.5)
    n = 7 if lod < 2 else 6
    jit = g.uniform(0.94, 1.06, n)
    ang = np.array([q * 6.283 / n + 0.35 + seed for q in range(n)]) + g.uniform(-0.12, 0.12, n)
    ring = lambda y, w, cut=0.0: [[math.cos(a) * 2.7 * w * k + lean * max(0, y), y + cut * math.cos(a) * sd, math.sin(a) * 1.6 * w * k] for a, k in zip(ang, jit)]
    # Одна цельная плита: пласты на ней нарисованы мазками, а не вырезаны.
    planes(m, ring(-2.5, 1.12) + ring(top * 0.45, 0.97) + ring(top * 0.94, 0.70, 0.7) + ring(top, 0.58, 0.9))
    for q in range(4):
        a = g.uniform(0, 6.28)
        m.put(stone(seed + 5 + q, [math.cos(a) * 3.0, g.uniform(-0.6, 0.1), math.sin(a) * 2.2], [g.uniform(0.9, 1.6), g.uniform(0.7, 1.1), g.uniform(0.8, 1.2)], (220, 80, 30)[lod]))
    return m


def grove(kind, seed):
    """Роща на горизонте: одни силуэты крон, стволов издали не видно. Граней - чем меньше, тем лучше."""
    m = Mesh(seed + 300)
    g = m.rng
    spots = [(0, 0)] if kind == 3 else [(math.cos(q * 2.4) * (4.4 if kind == 1 else 5.2) * math.sqrt(q), math.sin(q * 2.4) * (4.4 if kind == 1 else 5.2) * math.sqrt(q)) for q in range(9 if kind == 1 else 5)]
    for q, (x, z) in enumerate(spots):
        x, z, s, a0 = x + g.uniform(-1.2, 1.2), z + g.uniform(-1.2, 1.2), g.uniform(0.8, 1.2), g.uniform(0, 6.28)
        rings = {0: ((1.0, 2.4), (3.9, 3.0)), 1: ((0.6, 2.2),), 2: ((3.0, 2.2), (6.8, 3.7)), 3: ((1.7, 1.5), (3.0, 2.6), (4.2, 1.6))}[kind]
        top = {0: 5.9, 1: 8.6, 2: 9.0, 3: 4.7}[kind]
        c = np.array(hx({0: (0x79A34C, 0x6F9A4A, 0x8AAC52)[q % 3], 1: 0x4A8661, 2: 0x57985C, 3: 0x86A44E}[kind]))
        V, C = [], []
        for y, r in rings:
            for i in range(5):
                a = a0 + i * 1.2566 + y
                V.append([x + math.cos(a) * r * s, y * s, z + math.sin(a) * r * s])
                C.append(c * (0.80 + 0.22 * y / top))
        V.append([x, top * s, z])
        C.append(c * 1.06)
        F = []
        for k in range(len(rings) - 1):
            for i in range(5):
                b, j = k * 5, (i + 1) % 5
                F += [[b + i, b + 5 + i, b + 5 + j], [b + i, b + 5 + j, b + j]]
        b, t = (len(rings) - 1) * 5, len(V) - 1
        F += [[b + i, t, b + (i + 1) % 5] for i in range(5)]
        m.add(V, F, np.array(C), kind=2 if kind == 1 else 1)
    return m


def tree_far(kind):
    """Дерево за сто шагов: ствол-треугольник и крона в три десятка граней, размеры как у настоящего."""
    m = Mesh(7)
    rings, top, wood = {
        "oak": (((2.3, 1.1), (3.1, 2.3), (4.3, 2.0)), 5.3, 0.27), "apple": (((1.4, 0.8), (1.9, 1.5), (2.7, 1.3)), 3.3, 0.17), "birch": (((2.6, 0.7), (3.9, 1.35), (5.4, 1.0)), 6.6, 0.16),
        "willow": (((1.2, 1.7), (2.8, 2.4), (4.0, 1.7)), 4.8, 0.32), "jungle": (((5.4, 2.0), (6.6, 3.4), (7.8, 2.4)), 8.9, 0.34), "pine": (((4.4, 1.6), (5.9, 1.9), (7.3, 1.1)), 8.8, 0.22),
        "fir": (((0.9, 1.75), (2.9, 1.0), (3.0, 1.35), (4.9, 0.62), (5.0, 0.85)), 7.2, 0.22)}[kind]
    c = np.array(hx(LEAF["con" if kind == "fir" else kind]))
    V, C, n = [], [], 6
    for q, (y, r) in enumerate(rings):
        for i in range(n):
            a = i * 6.2832 / n + (q * 0.5 if kind != "fir" else 0)
            V.append([math.cos(a) * r * (1 + 0.10 * math.sin(i * 2.6 + q)), y, math.sin(a) * r * (1 + 0.10 * math.cos(i * 1.9 + q))])
            C.append(c * (0.84 + 0.18 * y / top))
    V.append([0, top, 0])
    C.append(c * 1.05)
    F = []
    for k in range(len(rings) - 1):
        for i in range(n):
            b, j = k * n, (i + 1) % n
            F += [[b + i, b + n + i, b + n + j], [b + i, b + n + j, b + j]]
    b = (len(rings) - 1) * n
    F += [[b + i, len(V) - 1, b + (i + 1) % n] for i in range(n)]
    m.add(V, F, np.array(C), kind=2 if kind in ("fir", "pine") else 1)
    m.tube([[0, -0.3, 0], [0, rings[0][0] + 0.5, 0]], [wood * 1.35, wood], 4, BARK[kind if kind in BARK else "oak"])
    return m


def hamlet():
    """Изба издали: коробка с двускатной крышей и трубой. Стены серые - цвет даёт деревня."""
    m = Mesh(400)
    m.box([0, 1.2, 0], [5.0, 2.5, 4.4], 0xA8784C)
    V = [[-3.1, 2.3, -2.9], [3.1, 2.3, -2.9], [3.1, 2.3, 2.9], [-3.1, 2.3, 2.9], [0, 4.9, -2.9], [0, 4.9, 2.9]]
    m.add(V, [[0, 5, 4], [0, 3, 5], [1, 4, 5], [1, 5, 2], [0, 4, 1], [3, 2, 5]], hx(0xC9A158), flat=True)
    puff = Mesh(401)
    for q in range(6):
        puff.ball([0.5 * q * q * 0.16, 5.6 + q * 2.0, 0.2 * q], 0.42 + 0.20 * q, 0xD5DBD8, k=0, bump=0.1)
    return m, puff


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
            out["boulder"] = stone(3, [0, 0.14, 0], [0.34, 0.25, 0.29], 420)
            out[f"rock{v}_l{lod}"] = stone(v + 3, [0, 0.12, 0], ([0.60, 0.42, 0.50], [0.52, 0.38, 0.58])[v], (420, 150, 50)[lod])
        out[f"rock_big0_l{lod}"] = stone(9, [0, 0.55, 0], [1.75, 1.35, 1.45], (900, 320, 90)[lod], 0.55).put(stone(10, [1.35, 0.2, 0.7], [0.85, 0.62, 0.72], (300, 120, 40)[lod]))
        for v in range(2):
            out[f"stack{v}_l{lod}"] = stack(21 + v * 3, lod)
    out["berry0_l0"] = bush(4, 0, 0xE0344A)
    out["berry0_l1"] = bush(4, 1)
    out["berry0_l2"] = bush(4, 2)
    out["bush_bare"] = bush(4, 0)
    out["fern"] = fern(2)
    out["reed"] = reed(2)
    out["tuft0"], out["tuft1"], out["tuft2"] = tuft(1), tuft(2, 8, 0.38), tuft(3, 5, 0.24)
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
    for k in ("oak", "birch", "fir", "pine", "jungle", "apple", "willow"):
        out[f"{k}_l3"] = tree_far(k)
    for v in range(4):
        out[f"grove{v}"] = grove(v, v)
    out["hamlet"], out["hamlet_smoke"] = hamlet()
    return out
