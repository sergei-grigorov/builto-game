"""Кирпичики для моделей: всё в вершинах - цвет, вид (kind) и качание на ветру.

kind: 0 обычное, 1 листва (желтеет и опадает), 2 хвоя, 3 вечнозелёное, 4 трава и посевы, 5 огонь,
6-9 одежда, кожа и волосы, 10 кора, 11 береста, 12 древесина, 13 камень.
Оси как в Godot: x вправо, y вверх, z на зрителя.
"""

import math

import numpy as np
import bpy  # noqa: F401 - вместе с ним приходит mathutils
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree
from scipy.spatial import ConvexHull


def hx(h):
    if not isinstance(h, (int, np.integer)):
        return np.asarray(h, float)
    return np.array([(h >> 16) & 255, (h >> 8) & 255, h & 255]) / 255.0


def ss(a, b, v):
    t = np.clip((np.asarray(v, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def n3(p, f=1.0, s=0.0):
    return noise.noise(Vector((p[0] * f + s, p[1] * f + s * 1.7, p[2] * f - s)))


def frame(d):
    d = np.asarray(d, float)
    d = d / (np.linalg.norm(d) + 1e-12)
    u = np.cross(d, [0, 1, 0]) if abs(d[1]) < 0.95 else np.cross(d, [1, 0, 0])
    u /= np.linalg.norm(u)
    return d, u, np.cross(d, u)


def rot(ax, deg):
    ax = np.asarray(ax, float) / np.linalg.norm(ax)
    a = math.radians(deg)
    k = np.array([[0, -ax[2], ax[1]], [ax[2], 0, -ax[0]], [-ax[1], ax[0], 0]])
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * k @ k


_ico = {}


def ico(k):
    """Икосфера без Blender-операторов."""
    if k not in _ico:
        t = (1 + 5 ** 0.5) / 2
        v = [np.array(p, float) for p in [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]]
        v = [p / np.linalg.norm(p) for p in v]
        f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
        for _ in range(k):
            mid, nf = {}, []

            def m(a, b):
                q = (min(a, b), max(a, b))
                if q not in mid:
                    p = v[a] + v[b]
                    v.append(p / np.linalg.norm(p))
                    mid[q] = len(v) - 1
                return mid[q]

            for a, b, c in f:
                x, y, z = m(a, b), m(b, c), m(c, a)
                nf += [(a, x, z), (b, y, x), (c, z, y), (x, y, z)]
            f = nf
        _ico[k] = (np.array(v), np.array(f))
    return _ico[k]


TIMBER = set()  # цвета дерева: у брусков такого цвета проступают волокна


class Mesh:
    FINE = 1.0  # во сколько раз гуще грани у точёных и круглых тел: для мелочи, которую подносят к глазам

    def __init__(self, seed=1):
        self.P, self.N, self.C, self.U, self.F, self.n = [], [], [], [], [], 0
        self.rng = np.random.default_rng(seed)

    def add(self, P, F, C, N=None, flat=False, kind=0, sway=0.0):
        P, F, C = np.asarray(P, float), np.asarray(F, int), np.asarray(C, float)
        if len(F) == 0:
            return self
        T = P[F]
        fn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
        sw = np.broadcast_to(np.asarray(sway, float), (len(P),))
        if flat:
            n = fn / (np.linalg.norm(fn, axis=1, keepdims=True) + 1e-12)
            c = np.tile(C, (len(F) * 3, 1)) if C.ndim == 1 else np.repeat(C, 3, 0) if len(C) == len(F) and len(C) != len(P) else C[F].reshape(-1, 3)
            sw = sw[F].reshape(-1)
            P, N, C, F = T.reshape(-1, 3), np.repeat(n, 3, 0), c, np.arange(len(F) * 3).reshape(-1, 3)
        else:
            if C.ndim == 1:
                C = np.tile(C, (len(P), 1))
            if N is None:
                N = np.zeros_like(P)
                for i in range(3):
                    np.add.at(N, F[:, i], fn)
            N = np.asarray(N, float)
            N = N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-12)
        self.P.append(P); self.N.append(N); self.C.append(np.clip(C, 0, 1)); self.F.append(F + self.n)
        self.U.append(np.stack([np.full(len(P), float(kind)), sw], 1))
        self.n += len(P)
        return self

    def put(self, m, R=None, t=(0, 0, 0), s=1.0):
        """Вставить другую модель с поворотом, сдвигом и размером."""
        P, N, C, U, F = m.arrays()
        R = np.eye(3) if R is None else R
        s = np.asarray(s, float) * np.ones(3)
        self.P.append((P * s) @ R.T + np.asarray(t, float))
        nn = (N / s) @ R.T
        self.N.append(nn / (np.linalg.norm(nn, axis=1, keepdims=True) + 1e-12))
        self.C.append(C); self.U.append(U); self.F.append(F + self.n)
        self.n += len(P)
        return self

    def arrays(self):
        if not self.P:
            z = np.zeros((0, 3))
            return z, z, z, np.zeros((0, 2)), np.zeros((0, 3), int)
        return tuple(np.concatenate(x) for x in (self.P, self.N, self.C, self.U, self.F))

    # --- тела
    def tube(self, pts, rad, n=8, col=0x808080, caps=None, kind=0, sway=0.0, flat=False, sq=1.0, ridge=0.0, twist=0.0, inside=False):
        """Труба по точкам; col - цвет, список цветов по кольцам или функция (угол, кольцо) -> цвет."""
        pts = np.asarray(pts, float)
        m = len(pts)
        rad = np.broadcast_to(np.asarray(rad, float), (m,)) if np.ndim(rad) < 1 or len(np.atleast_1d(rad)) != m else np.asarray(rad, float)
        th = np.arange(n) * 2 * np.pi / n
        V, C = [], []
        _, u, v = frame(pts[1] - pts[0])
        for i in range(m):
            d = pts[min(i + 1, m - 1)] - pts[max(i - 1, 0)]
            d = d / (np.linalg.norm(d) + 1e-12)
            u = u - d * (u @ d)
            u /= np.linalg.norm(u) + 1e-12
            v = np.cross(d, u)
            r = rad[i] * (1 + ridge * ((np.arange(n) % 2) * 2 - 1))
            a = th + twist * i
            V.append(pts[i] + np.outer(np.cos(a) * r, u) + np.outer(np.sin(a) * r * sq, v))
            if callable(col):
                C.append(np.array([col(k, i) for k in range(n)]))
            else:
                c = col[i] if isinstance(col, (list, tuple)) else col
                C.append(np.tile(hx(c) if isinstance(c, int) else c, (n, 1)))
        V, C = np.concatenate(V), np.concatenate(C)
        i, q = np.arange(m - 1)[:, None] * n, np.arange(n)[None]
        q2 = (q + 1) % n
        F = np.concatenate([np.stack([i + q, i + q2, i + n + q2], -1).reshape(-1, 3), np.stack([i + q, i + n + q2, i + n + q], -1).reshape(-1, 3)])
        if inside:
            F = F[:, ::-1]
        sw = np.repeat(np.broadcast_to(np.asarray(sway, float), (m,)), n)
        self.add(V, F, C, flat=flat, kind=kind, sway=sw)
        if caps is not None:
            for ring, c, s, k in ((V[:n], pts[0], -1, 0), (V[-n:], pts[-1], 1, m - 1)):
                cc = caps[0 if s < 0 else -1] if isinstance(caps, (list, tuple)) else caps
                if cc is None:
                    continue
                f = [[a, (a + 1) % n, n] if s > 0 else [(a + 1) % n, a, n] for a in range(n)]
                self.add(np.vstack([ring, c]), f, hx(cc) if isinstance(cc, int) else cc, flat=True, kind=kind, sway=sw[k * n])
        return self

    def rings(self, c, d, r, n=12, cols=(0xE3B878, 0xCF9B5A), k=4):
        """Торец бревна с годовыми кольцами."""
        d, u, v = frame(d)
        th = np.arange(n) * 2 * np.pi / n
        c = np.asarray(c, float)
        V, C = [], []
        for i in range(k + 1):
            f = 1 - i / k
            V.append(c + d * 0.002 + np.outer(np.cos(th) * r * f, u) + np.outer(np.sin(th) * r * f, v))
            C.append(np.tile(hx(cols[i % 2]), (n, 1)))
        i, q = np.arange(k)[:, None] * n, np.arange(n)[None]
        q2 = (q + 1) % n
        F = np.concatenate([np.stack([i + q, i + q2, i + n + q2], -1).reshape(-1, 3), np.stack([i + q, i + n + q2, i + n + q], -1).reshape(-1, 3)])
        return self.add(np.concatenate(V), F, np.concatenate(C), np.tile(d, (n * (k + 1), 1)))

    def hull(self, V, col, flat=True, var=0.04, kind=0, sway=0.0, edge=1.18):
        V = np.asarray(V, float)
        h = ConvexHull(V)
        F = h.simplices.copy()
        for k, f in enumerate(F):
            if np.cross(V[f[1]] - V[f[0]], V[f[2]] - V[f[0]]) @ h.equations[k, :3] < 0:
                F[k] = f[::-1]
        c = hx(col) if isinstance(col, int) else np.asarray(col, float)
        cc = np.tile(c, (len(F), 1)) * (1 + self.rng.uniform(-var, var, (len(F), 1)))
        if edge != 1:
            nn = np.abs(h.equations[:, :3])
            cc[nn.max(1) < 0.94] *= edge
        return self.add(V, F, cc, flat=flat, kind=kind, sway=sway)

    def box(self, c, size, col, R=None, bev=0.10, kind=0, var=0.03, taper=1.0, sway=0.0):
        """Брусок со снятой фаской; светлая кромка читается без обводки."""
        h = np.asarray(size, float) * np.ones(3) / 2
        m = min(h) * bev * 2
        V = []
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    s = np.array([sx, sy, sz], float)
                    k = np.array([taper if sy > 0 else 1, 1, taper if sy > 0 else 1])
                    V += [s * (h - [0, m, m]) * k, s * (h - [m, 0, m]) * k, s * (h - [m, m, 0]) * k]
        V = np.array(V)
        R = np.eye(3) if R is None else R
        c = np.asarray(c, float)
        hl = ConvexHull(V)
        F = hl.simplices.copy()
        for k, f in enumerate(F):
            if np.cross(V[f[1]] - V[f[0]], V[f[2]] - V[f[0]]) @ hl.equations[k, :3] < 0:
                F[k] = f[::-1]
        base = hx(col) if isinstance(col, int) else np.asarray(col, float)
        if kind == 0 and isinstance(col, int) and col in TIMBER:
            kind = (12, 18, 19)[int(np.argmax(h))]  # волокна идут вдоль длинной стороны
        cc = np.tile(base, (len(F), 1)) * (1 + self.rng.uniform(-var, var))
        cc[np.abs(hl.equations[:, :3]).max(1) < 0.95] *= 1.16
        return self.add(c + V @ R.T, F, cc, flat=True, kind=kind, sway=sway)

    def ball(self, c, r, col, k=2, bump=0.0, f=2.0, flat=False, kind=0, sway=0.0, top=None, R=None):
        V, F = ico(k)
        s = self.rng.uniform(0, 99)
        d = 1 + (np.array([n3(v, f, s) for v in V]) * bump if bump else np.zeros(len(V)))
        P = V * d[:, None] * np.asarray(r, float) * np.ones(3)
        if R is not None:
            P = P @ R.T
        a = hx(col) if isinstance(col, int) else np.asarray(col, float)
        C = np.tile(a, (len(V), 1))
        if top is not None:
            C = C + (hx(top) - C) * ss(-0.4, 0.8, V[:, 1])[:, None]
        return self.add(np.asarray(c, float) + P, F, C, flat=flat, kind=kind, sway=sway)

    def rock(self, c, s, col=0x8F877D, k=2, cuts=11, seed=None, kind=0):
        r = np.random.default_rng(seed if seed is not None else int(self.rng.integers(1 << 30)))
        V, F = ico(k)
        V = V.copy()
        n = r.normal(size=(cuts, 3))
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        for q in n:
            V = V - np.outer(np.maximum(0, V @ q - r.uniform(0.55, 0.85)), q)
        V = V * np.asarray(s, float)
        T = V[F]
        nn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
        nn /= np.linalg.norm(nn, axis=1, keepdims=True) + 1e-9
        base = (hx(col) if isinstance(col, int) else np.asarray(col, float)) * r.uniform(0.93, 1.07)
        return self.add(np.asarray(c, float) + V, F, base * (1 + 0.12 * nn[:, 1:2]), flat=True, kind=kind)

    def clump(self, c, r, cols, center, k=1, fl=30, sq=0.82, top=1.0, kind=1, sway=1.0):
        """Шапка листвы: плотный шар с неровным краем и отдельными листьями."""
        g = self.rng
        V, F = ico(k)
        c, center = np.asarray(c, float), np.asarray(center, float)
        sd = g.uniform(0, 99)
        n = np.array([n3(v, 1.9, sd) * 0.34 + n3(v, 4.6, -sd) * 0.20 for v in V])
        P = c + V * (1 + n)[:, None] * r * np.array([1, sq, 1])
        out = P - center
        out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-9
        tone = g.uniform(-0.16, 0.16)
        cols = [hx(q) for q in cols]

        def cg(t):
            t = np.clip(np.asarray(t), 0, 1)[:, None]
            return np.where(t < 0.5, cols[0] + (cols[1] - cols[0]) * t * 2, cols[1] + (cols[2] - cols[1]) * (t * 2 - 1))

        self.add(P, F, cg(0.46 + 0.40 * V[:, 1] + 0.9 * n + tone + 0.12 * (P[:, 1] - center[1]) / top), V * 0.55 + out * 0.75, kind=kind, sway=sway)
        if fl:
            i = g.integers(0, len(V), fl)
            d = V[i] + g.normal(0, 0.35, (fl, 3))
            d /= np.linalg.norm(d, axis=1, keepdims=True)
            p = c + d * np.array([1, sq, 1]) * r * g.uniform(0.95, 1.18, fl)[:, None]
            a = np.cross(d, g.normal(size=(fl, 3)))
            a /= np.linalg.norm(a, axis=1, keepdims=True)
            b = np.cross(d, a) * 0.6 + d * 0.55
            s = r * g.uniform(0.09, 0.17, fl)[:, None]
            PP = np.stack([p - a * s * 0.55, p + b * s * 0.9, p + a * s * 0.55, p - b * s * 0.9], 1).reshape(-1, 3)
            f = np.arange(fl)[:, None] * 4
            FF = np.concatenate([f + [0, 1, 2], f + [0, 2, 3]])
            nn = np.repeat(d * 0.5 + (p - center) / (np.linalg.norm(p - center, axis=1, keepdims=True) + 1e-9) * 0.7, 4, 0)
            self.add(PP, FF, np.repeat(cg(0.55 + 0.4 * d[:, 1] + g.uniform(-0.15, 0.25, fl)), 4, 0), nn, kind=kind, sway=sway)
        return self

    def blade(self, a, b, w, col, tip=None, kind=4, bend=0.0, seg=1, up=None):
        """Травинка или лист: лента от a к b."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = b - a
        side = np.cross(d, [0, 1, 0]) if up is None else np.cross(d, up)
        side = side / (np.linalg.norm(side) + 1e-9)
        c0, c1 = hx(col), hx(tip if tip is not None else col)
        V, C, S = [], [], []
        for i in range(seg + 1):
            t = i / seg
            p = a + d * t + np.array([0, -1, 0]) * bend * t * t
            ww = w * (math.sin(math.pi * min(1, t * 0.75 + 0.25)) if seg > 1 else 1 - t)
            V += [p - side * ww / 2, p + side * ww / 2]
            C += [c0 + (c1 - c0) * t] * 2
            S += [t, t]
        F = []
        for i in range(seg):
            q = i * 2
            F += [[q, q + 1, q + 3], [q, q + 3, q + 2]]
        n = np.tile([0, 1.0, 0], (len(V), 1)) + np.random.default_rng(1).normal(0, 0.05, (len(V), 3))
        return self.add(V, F, np.array(C), n, kind=kind, sway=np.array(S))

    def bake(self, rays=20, dist=0.6, power=0.75, floor=False):
        """Мягкие тени в углах прямо в цвет."""
        P, N, C, U, F = self.arrays()
        if len(P) == 0:
            return self
        tri = F.tolist()
        V = P.tolist()
        if floor:
            y, k = P[:, 1].min(), len(V)
            V += [[-9, y, -9], [9, y, -9], [9, y, 9], [-9, y, 9]]
            tri += [[k, k + 2, k + 1], [k, k + 3, k + 2]]
        bv = BVHTree.FromPolygons(V, tri)
        r = np.random.default_rng(1)
        D = r.normal(size=(rays, 3))
        D /= np.linalg.norm(D, axis=1, keepdims=True)
        out = np.ones(len(P))
        memo = {}
        for i in range(len(P)):
            key = (round(P[i, 0], 3), round(P[i, 1], 3), round(P[i, 2], 3), round(N[i, 0], 1), round(N[i, 1], 1), round(N[i, 2], 1))
            if key not in memo:
                o = Vector(P[i] + N[i] * dist * 0.02)
                h = 0.0
                for d in D + N[i] * 1.05:
                    q = bv.ray_cast(o, Vector(d / (np.linalg.norm(d) + 1e-9)), dist)
                    if q[0] is not None:
                        h += 1 - (q[3] / dist) ** 0.7
                memo[key] = 1 - h / rays
            out[i] = memo[key]
        k = (1 - power + power * out)[:, None]
        k = np.where(U[:, :1] > 0.5, 0.55 + 0.45 * k, k)
        k = np.where(U[:, :1] == 5, 1, k)
        C = np.clip(C * np.power(k, np.array([0.92, 1.0, 1.05])), 0, 1)
        self.P, self.N, self.C, self.U, self.F = [P], [N], [C], [U], [F]
        return self


def outline_normals(P, N):
    """Нормаль для контура: у граней с общей точкой она общая, иначе контур рвётся на рёбрах."""
    _, w = np.unique(np.round(P, 4), axis=0, return_inverse=True)
    w = w.ravel()
    S = np.zeros((w.max() + 1, 3)) if len(w) else np.zeros((0, 3))
    np.add.at(S, w, N)
    S = S[w]
    n = np.linalg.norm(S, axis=1, keepdims=True)
    return np.where(n > 0.15, S / np.maximum(n, 1e-9), N)


def octa(N):
    """Единичный вектор двумя числами 0..1."""
    q = N / (np.abs(N).sum(1, keepdims=True) + 1e-9)
    a = np.where(q[:, 1:2] >= 0, q[:, [0, 2]], (1 - np.abs(q[:, [2, 0]])) * np.where(q[:, [0, 2]] >= 0, 1, -1))
    return a * 0.5 + 0.5


_dome = []
for _i in range(18):
    _y = (_i + 0.5) / 18
    _a = _i * 2.399963
    _dome.append((math.cos(_a) * math.sqrt(1 - _y), math.sqrt(_y), math.sin(_a) * math.sqrt(1 - _y)))


def nooks(P, N, F, reach=0.35, eps=0.004):
    """Мягкие тени в углах: сколько неба видно из каждой вершины, 0.15..1. Ложатся в альфу цвета."""
    size = float((P.max(0) - P.min(0)).max()) if len(P) else 0
    if len(F) < 20 or size <= 0:
        return np.ones(len(P))
    reach = max(reach, size * 0.16)
    tree = BVHTree.FromPolygons([tuple(p) for p in P], [tuple(int(i) for i in f) for f in F])
    out, seen = np.ones(len(P)), {}
    for i in range(len(P)):
        key = (round(P[i][0], 3), round(P[i][1], 3), round(P[i][2], 3), round(N[i][0], 1), round(N[i][1], 1), round(N[i][2], 1))
        if key in seen:
            out[i] = seen[key]
            continue
        n, u, w = frame(N[i])
        o = Vector(P[i] + n * max(eps, size * 0.004))
        s = 0.0
        for a, b, c in _dome:
            hit = tree.ray_cast(o, Vector(u * a + n * b + w * c), reach)
            s += 1.0 if hit[0] is None else 0.55 * hit[3] / reach
        out[i] = seen[key] = max(0.15, min(1.0, (s / len(_dome)) * 1.12))
    return out


def write(path, meshes):
    """Простой двоичный пакет; Godot-скрипт import_models.gd превращает его в MeshLibrary."""
    with open(path, "wb") as f:
        np.array([len(meshes)], np.int32).tofile(f)
        for name, m in meshes.items():
            P, N, C, U, F = m.arrays()
            b = name.encode()
            np.array([len(b), len(P), len(F)], np.int32).tofile(f)
            f.write(b)
            P.astype(np.float32).tofile(f)
            N.astype(np.float32).tofile(f)
            ao = nooks(P, N, F, getattr(m, "reach", 0.35))
            ao = ao + (1 - ao) * getattr(m, "open", 0.0)  # на открытом месте углы светлее
            # dim: вид -> во сколько раз гуще тень. Круглое на рендерах набора лежит в густой тени, поэтому и цвета там сочные.
            for k, q in getattr(m, "dim", {}).items():
                ao[U[:, 0] == k] *= q
            if hasattr(m, "fade"):  # (ось, где кончается шов, насколько темно)
                ao = np.where(P[:, m.fade[0]] < m.fade[1], m.fade[2], 1.0)
            if hasattr(m, "shade"):  # своя правка: (точки, нормали, виды) -> множитель
                q = m.shade(P, N, U)
                ao = np.where(q < 1, q * (0.45 + 0.55 * ao), ao * q)  # у круглого тень почти ровная, как у набора
            np.concatenate([C, ao[:, None]], 1).astype(np.float32).tofile(f)
            U.astype(np.float32).tofile(f)
            octa(outline_normals(P, N)).astype(np.float32).tofile(f)
            F[:, ::-1].astype(np.int32).tofile(f)
