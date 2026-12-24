"""Живые модели с костями: гладкие части из sdf.py, каждая вершина знает свои кости.

Рисуем боком: x - вперёд, y - вверх, z - вбок. При записи тело разворачивается лицом в -z, как всё в игре.
"""

import numpy as np

from lib import Mesh, hx, rot
from sdf import box, cap, ell, smin, surface

BEAST = ["root", "chest", "neck", "head", "tail", "tail2", "fl1", "fl2", "fr1", "fr2", "bl1", "bl2", "br1", "br2"]
BEAST_PARENT = {"root": "", "chest": "root", "neck": "chest", "head": "neck", "tail": "root", "tail2": "tail", "fl1": "chest", "fl2": "fl1", "fr1": "chest", "fr2": "fr1", "bl1": "root", "bl2": "bl1", "br1": "root", "br2": "br1"}


def turn(axis, deg):
    return rot({"x": [1, 0, 0], "y": [0, 1, 0], "z": [0, 0, 1]}[axis], deg)


def rounded(h, r, near=True, fine=False):
    """Брусок со скруглёнными рёбрами: полуразмеры h, радиус r. Вдали - без скругления."""
    h = np.asarray(h, float)
    r = min(r, h.min() * 0.98)
    P, F, N, n = [], [], [], 0
    for ax in range(3):
        for sg in (-1, 1):
            u, v = (ax + 1) % 3, (ax + 2) % 3
            tick = lambda k: np.array([-h[k], -h[k] + r * 0.36, -h[k] + r * 0.68, -h[k] + r, h[k] - r, h[k] - r * 0.68, h[k] - r * 0.36, h[k]]) if fine else np.array([-h[k], -h[k] + r, h[k] - r, h[k]]) if near else np.array([-h[k], h[k]])
            tu, tv = tick(u), tick(v)
            q = np.zeros((len(tu) * len(tv), 3))
            q[:, u], q[:, v], q[:, ax] = np.repeat(tu, len(tv)), np.tile(tv, len(tu)), sg * h[ax]
            c = np.clip(q, -(h - r), h - r)
            if near:
                nn = q - c
                nn /= np.linalg.norm(nn, axis=1, keepdims=True)
                q = c + nn * r
            else:
                nn = np.zeros_like(q)
                nn[:, ax] = sg
            m = len(tv)
            for i in range(len(tu) - 1):
                for j in range(m - 1):
                    a = n + i * m + j
                    f = [(a, a + m, a + m + 1), (a, a + m + 1, a + 1)]
                    F += f if sg > 0 else [(x, z, y) for x, y, z in f]
            P.append(q)
            N.append(nn)
            n += len(q)
    return np.concatenate(P), np.array(F), np.concatenate(N)


class Part:
    """Одна гладкая оболочка. Детали сливаются, цвет и кость берутся от ближайшей."""

    def __init__(self, tris, k, kind, soft, res):
        self.q, self.spots = [], []
        self.tris, self.k, self.kind, self.soft, self.res = tris, k, kind, soft, res
        self.paint = None

    def _put(self, f, lo, hi, col, bone, k, thin):
        self.q.append((f, lo, hi, hx(col) if isinstance(col, int) else np.asarray(col, float), bone, self.k if k is None else k, thin))
        return self

    def c(self, a, b, ra, rb, col, bone, k=None):
        a, b, r = np.asarray(a, float), np.asarray(b, float), max(ra, rb)
        return self._put(lambda p: cap(p, a, b, ra, rb), np.minimum(a, b) - r, np.maximum(a, b) + r, col, bone, k, min(ra, rb))

    def e(self, o, h, col, bone, k=None, R=None):
        o, h = np.asarray(o, float), np.asarray(h, float) * np.ones(3)
        m = np.ones(3) * max(h) if R is not None else h
        return self._put(lambda p: ell(p, o, h, R), o - m, o + m, col, bone, k, min(h))

    def b(self, o, h, r, col, bone, k=None, R=None):
        o, h = np.asarray(o, float), np.asarray(h, float) * np.ones(3)
        m = np.ones(3) * np.linalg.norm(h) if R is not None else h
        return self._put(lambda p: box(p, o, h, r, R), o - m, o + m, col, bone, k, min(h))

    def spot(self, o, h, col, soft=0.15, R=None):
        """Пятно краски: форму не меняет."""
        o, h = np.asarray(o, float), np.asarray(h, float) * np.ones(3)
        self.spots.append((o, h, hx(col), soft, R))
        return self

    def dist(self, p):
        d = None
        for f, _, _, _, _, k, _ in self.q:
            e = f(p)
            d = e if d is None else smin(d, e, k)
        return d

    def build(self, ratio, bones, soft_w):
        lo, hi = np.min([q[1] for q in self.q], 0), np.max([q[2] for q in self.q], 0)
        res = self.res or float(np.clip(max(hi - lo) / 40, 0.005, 0.02))
        res = min(res, max(0.0045, min(q[6] for q in self.q) * 0.8))
        # Сетка чуть сбита с оси симметрии: иначе на ней рождаются вырожденные грани и прореживание рвёт форму.
        V, F, N = surface(self.dist, lo - res * np.array([0.137, 0.211, 0.173]), hi, res, max(24, int(self.tris * ratio)))
        E = np.stack([q[0](V) for q in self.q], 1)
        E = E - E.min(1, keepdims=True)
        w = np.exp(-E / self.soft)
        w /= w.sum(1, keepdims=True)
        C = w @ np.array([q[3] for q in self.q])
        for o, h, col, soft, R in self.spots:
            q = V - o
            if R is not None:
                q = q @ R
            d = np.linalg.norm(q / h, axis=1)
            t = np.clip((1 + soft - d) / (2 * soft), 0, 1)[:, None]
            C = C + (col - C) * t
        if self.paint is not None:
            C = self.paint(V, N, C)
        w = np.exp(-np.maximum(E, 0) / soft_w)
        W = np.zeros((len(V), len(bones)))
        for i, q in enumerate(self.q):
            W[:, bones.index(q[4])] += w[:, i]
        W /= W.sum(1, keepdims=True)
        return V, N, C, np.full(len(V), self.kind), F, W


class Fig:
    def __init__(self, bones, soft_w=0.03, k=0.05):
        self.bones, self.J, self.parts, self.balls, self.bars = bones, {}, [], [], []
        self.soft_w, self.k = soft_w, k

    def part(self, tris, k=None, kind=0, soft=0.012, res=None):
        p = Part(tris, self.k if k is None else k, kind, soft, res)
        self.parts.append(p)
        return p

    def joint(self, **kw):
        self.J |= {k: np.asarray(v, float) for k, v in kw.items()}

    def ball(self, o, h, col, bone, near=True, k=1, kind=0):
        self.balls.append((np.asarray(o, float), np.asarray(h, float) * np.ones(3), col, bone, near, k, kind))

    def rbox(self, o, h, r, col, bone, kind=0, near=False, R=None, fine=False):
        """Брусок; near - мелкая деталь, вдали не нужна; fine - рёбра круглее."""
        self.bars.append((np.asarray(o, float), h, r, hx(col) if isinstance(col, int) else np.asarray(col, float), bone, kind, near, R, fine))

    def eyes(self, o, r, bone="head", white=False):
        """Тёмные бусины с бликом; o - левая, правая зеркально."""
        for s in (-1, 1):
            p = np.array([o[0], o[1], o[2] * s])
            if white:
                self.ball(p - [r * 0.18, 0, 0], [r * 0.6, r * 1.45, r * 1.2], 0xFDF8EE, bone)
            self.ball(p, [r * 0.62, r * 1.15, r * 0.88], 0x2A1A14, bone, k=1)
            self.ball(p + [r * 0.46, r * 0.42, r * 0.16 * s], [r * 0.26, r * 0.36, r * 0.32], 0xFFFFFF, bone, near=False, k=0)

    def build(self, ratio=1.0, scale=1.0):
        out = [p.build(ratio, self.bones, self.soft_w) for p in self.parts]
        for o, h, col, bone, far, k, kind in self.balls:
            if ratio < 0.9 and not far:
                continue
            V, N, C, _, F = Mesh(1).ball(o, h, col, k=k if ratio > 0.9 else 0).arrays()
            W = np.zeros((len(V), len(self.bones)))
            W[:, self.bones.index(bone)] = 1
            out.append((V, N, C, np.full(len(V), kind), F, W))
        for o, h, r, col, bone, kind, near, R, fine in self.bars:
            if near and ratio < 0.9:
                continue
            P, F, N = rounded(h, r, ratio > 0.9 and r > 0, fine and ratio > 0.9)
            if R is not None:
                P, N = P @ R.T, N @ R.T
            W = np.zeros((len(P), len(self.bones)))
            W[:, self.bones.index(bone)] = 1
            # Чуть темнее книзу: у больших брусков грани читаются мягко.
            C = col * (0.93 + 0.07 * np.clip((P[:, 1:2] / max(np.max(h), 1e-6)) + 0.4, 0, 1))
            out.append((P + o, N, C, np.full(len(P), kind), F, W))
        n, q = 0, [[], [], [], [], [], []]
        for V, N, C, K, F, W in out:
            for a, b in zip(q, (V, N, C, K, F + n, W)):
                a.append(b)
            n += len(V)
        V, N, C, K, F, W = (np.concatenate(a) for a in q)
        g = lambda p: np.stack([p[:, 2], p[:, 1], -p[:, 0]], 1)
        J = np.array([self.J.get(b, self.J.get("root", [0, 0, 0])) for b in self.bones], float)
        return g(V) * scale, g(N), C, K, F, W, g(J) * scale

    def mesh(self, ratio=1.0, scale=1.0):
        """То же без костей - обычной моделью."""
        V, N, C, K, F, _, _ = self.build(ratio, scale)
        m = Mesh(1)
        for k in np.unique(K):
            f = F[K[F[:, 0]] == k]
            used, inv = np.unique(f, return_inverse=True)
            m.add(V[used], inv.reshape(-1, 3), C[used], N[used], kind=int(k))
        return m


def write_rigs(path, rigs):
    """rigs: имя -> (V, N, C, K, F, W, J)."""
    from lib import octa
    with open(path, "wb") as f:
        np.array([len(rigs)], np.int32).tofile(f)
        for name, (V, N, C, K, F, W, J) in rigs.items():
            nm = name.encode()
            top = np.argsort(-W, 1)[:, :4]
            w = np.take_along_axis(W, top, 1)
            w /= w.sum(1, keepdims=True) + 1e-9
            np.array([len(nm), len(V), len(F), len(J)], np.int32).tofile(f)
            f.write(nm)
            V.astype(np.float32).tofile(f)
            N.astype(np.float32).tofile(f)
            (C if C.shape[1] == 4 else np.concatenate([np.clip(C, 0, 1), np.ones((len(C), 1))], 1)).astype(np.float32).tofile(f)
            (K if K.ndim == 2 else np.stack([K, np.zeros(len(K))], 1)).astype(np.float32).tofile(f)
            octa(N).astype(np.float32).tofile(f)
            top.astype(np.int32).tofile(f)
            w.astype(np.float32).tofile(f)
            F[:, ::-1].astype(np.int32).tofile(f)
            J.astype(np.float32).tofile(f)
