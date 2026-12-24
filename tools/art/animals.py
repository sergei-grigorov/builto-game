"""Птицы и общий пухлый кузов Beast; звери с костями - в plush.py.

Рисуем боком: x - вперёд, y - вверх, z - вбок, размеры в метрах.
"""

import math

import numpy as np

import plush
from lib import Mesh, nooks
from rig import BEAST, Fig, turn
from soft import Body

META = {}
EYE, WHITE = 0x2A1A14, 0xFFFFFF


class Beast(Fig):
    """Пухлый зверь: бруски описания сливаются в одну гладкую оболочку, мелочь (уши, глаза, рога) остаётся отдельно."""

    def __init__(self, tris=1500, far=300, k=1.0):
        super().__init__(BEAST)
        self.soft, self.tris, self.far, self.melt = self.part(tris, 0.04, 0, 0.010), tris, far, k
        self.eyes_, self.bits, self.big = [], [], 1.20

    def b(self, o, h, col, bone, r=None, near=False, R=None, melt=None):
        """Брусок: o - середина, h - полуразмеры. near - мелочь, вдали не нужна."""
        o, h = np.asarray(o, float), np.asarray(h, float) * np.ones(3)
        if h.min() < 0.0225:
            self.bits.append(("ball", o, np.maximum(h * 1.22, 0.004), col, bone, near, R))
        else:
            k = min(0.075, h.min() * 0.75) * self.melt if melt is None else melt
            self.soft.b(o, h * 1.03, h.min() * 0.92, col, bone, k, R)
        return self

    def seg(self, a, b, t, col, bone, near=False, over=0.0):
        """Валик от точки до точки; t - полутолщины вдоль подъёма и вбок."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = b - a
        L = np.linalg.norm(d)
        d /= L
        side = np.cross(d, [0, 0, 1.0]) if abs(d[2]) < 0.9 else np.array([1.0, 0, 0])
        side /= np.linalg.norm(side)
        t = np.asarray(t, float) * np.ones(2)
        if t.min() < 0.0225:
            self.bits.append(("tube", [a - d * over, (a + b) / 2, b + d * over], [t.mean() * 1.2] * 3, col, bone, near, None))
            return self
        return self.b((a + b) / 2, [L / 2 + over + t.min() * 0.4, t[0], t[1]], col, bone, near=near, R=np.stack([d, side, np.cross(d, side)], 1))

    def both(self, o, h, col, bone, near=False, R=None, r=None):
        for s in (-1, 1):
            M = None if R is None else R(s)
            self.b([o[0], o[1], o[2] * s], h, col, bone, r, near, M)
        return self

    def arc(self, x, y, r, w, col, bone, near=True, span=1.35, t=0.014):
        """Полоса поперёк спины: дуга по телу полувысотой r и полушириной w."""
        q = np.linspace(-span, span, 9)
        self.bits.append(("arc", [np.array([x, y, 0.0]), np.stack([0 * q, np.cos(q) * r, np.sin(q) * w], 1)], [t * k for k in (0.2, 0.8, 1.1, 1.25, 1.3, 1.25, 1.1, 0.8, 0.2)], col, bone, near, None))
        return self

    def skin(self, c, d, reach=0.8):
        """Где луч из c вдоль d выходит из тела."""
        t = np.linspace(reach, 0, 401)
        g = self.soft.dist(np.asarray(c, float) + t[:, None] * np.asarray(d, float))
        return np.asarray(c, float) + np.asarray(d, float) * t[np.argmax(g < 0)]

    def swell(self):
        """Голова крупнее, чем в жизни: растёт вся вместе с ушами, рогами и глазами от места, где держится на шее."""
        k, c = self.big, self.J.get("head")
        if k == 1.0 or c is None:
            return
        self.big = 1.0
        for i, (f, lo, hi, col, bone, m, thin) in enumerate(self.soft.q):
            if bone == "head":
                self.soft.q[i] = ((lambda f: lambda p: f((p - c) / k + c) * k)(f), (lo - c) * k + c, (hi - c) * k + c, col, bone, m * k, thin * k)
        for i, (o, h, col, soft, R) in enumerate(self.soft.spots):
            if np.linalg.norm(o - c) < 0.30 and o[0] > c[0] - 0.02 and o[1] > c[1] - 0.05:
                self.soft.spots[i] = ((o - c) * k + c, h * k, col, soft, R)
        for i, (kind, o, h, col, bone, near, R) in enumerate(self.bits):
            if bone == "head" and kind != "arc":
                self.bits[i] = (kind, [(np.asarray(q) - c) * k + c for q in o] if kind == "tube" else (o - c) * k + c, [q * k for q in h] if kind == "tube" else h * k, col, bone, near, R)
            elif bone == "head":
                self.bits[i] = (kind, [(o[0] - c) * k + c, o[1]], h, col, bone, near, R)
        self.eyes_ = [((o - c) * k + c, y * k, e * k * 1.05, w, l, t) for o, y, e, w, l, t in self.eyes_]

    def look(self, c, h, y, k, white=True, lid=None, turn=0.60):
        """Глаза садятся на готовую форму головы: видны и спереди, и сбоку. k - размер."""
        self.eyes_.append((np.asarray(c, float), y, k, white, lid, turn))

    def _eyes(self, f, far):
        for c, y, k, white, lid, turn_ in self.eyes_:
            for s in (-1, 1):
                d = np.array([math.cos(turn_), 0, math.sin(turn_) * s])
                t = np.linspace(0.45, 0, 226)
                g = self.soft.dist(c + [0, y, 0] + t[:, None] * d)
                at = c + [0, y, 0] + d * t[np.argmax(g < 0)]
                # Смотрят чуть вперёд от поверхности: так взгляд живой, а не рыбий.
                e = d + [0.35, 0, 0]
                e /= np.linalg.norm(e)
                R = np.stack([np.cross([0, 1.0, 0], -e), [0, 1.0, 0], -e], 1)
                on = lambda x, yy, z: at + R @ np.array([x, yy, z], float)
                if far:
                    f.dome(at - e * k * 0.3, [k * 0.95, k * 1.1, k * 0.65], EYE, 0, "head", 5, 1, R, 0.1)
                    continue
                if white:
                    f.dome(on(0, 0, k * 0.16), [k * 1.10, k * 1.20, k * 0.62], 0xFDFAF2, 0, "head", 10, 2, R, -0.1)
                    f.dome(on(0, 0, -k * 0.16), [k * 0.72, k * 0.82, k * 0.40], EYE, 0, "head", 9, 2, R, 0.1)
                else:
                    f.dome(on(0, 0, k * 0.10), [k * 0.95, k * 1.10, k * 0.66], EYE, 0, "head", 9, 2, R, -0.1)
                f.dome(on(k * 0.24, k * 0.34, -k * (0.44 if white else 0.40)), [k * 0.20, k * 0.22, k * 0.12], WHITE, 0, "head", 5, 1, R, 0.1)
                if lid is not None:
                    f.ball(on(0, 0, k * 0.16), [k * 1.22, k * 1.32, k * 0.72], lid, 0, "head", 8, 2, R, cut=0.66)

    def build(self, ratio=1.0, scale=1.0):
        far = ratio < 0.9
        self.swell()
        V, N, C, K, F, W = self.soft.build((self.far if far else self.tris) / self.tris, self.bones, self.soft_w) if self.soft.q else (np.zeros((0, 3)), np.zeros((0, 3)), np.zeros((0, 3)), np.zeros(0), np.zeros((0, 3), int), np.zeros((0, len(self.bones))))
        f = Body(BEAST)
        for kind, o, h, col, bone, near, R in self.bits:
            if near and far:
                continue
            if kind == "arc":
                o = [self.skin(o[0], d / np.linalg.norm(d)) + d * 0.004 / np.linalg.norm(d) for d in (o[1][::2] if far else o[1])]
                h = h[::2] if far else h
            if kind == "ball" and bone in ("root", "chest") and min(h) < 0.009:
                # Пятнышко сидит на самой шкуре.
                o = self.skin([o[0], o[1], 0], [0, 0, np.sign(o[2])])
            if kind == "ball":
                big = max(h) > 0.05
                f.ball(o, h, col, 0, bone, (5 if big else 4) if far else 10 if big else 7 if max(h) > 0.034 else 6, (3 if big else 2) if far else 6 if big else 4 if max(h) > 0.034 else 3, R)
            else:
                f.tube(o, h, col, 0, bone, (3 if kind == "arc" else 4) if far else 7 if kind == "tube" else 4, flat=1.0 if kind == "tube" else 0.6, up=[1.0, 0, 0] if kind == "arc" else None, ends=(0, 0) if far or kind == "arc" else (1, 1))
        self._eyes(f, far)
        n = len(V)
        if f.q:
            bits = [(v, nn, c, k, ff, w) for v, nn, c, k, ff, w, _, _ in f.q]
            for v, nn, c, k, ff, w in bits:
                V, N, C, K, F, W = np.concatenate([V, v]), np.concatenate([N, nn]), np.concatenate([C, c]), np.concatenate([K, k]), np.concatenate([F, ff + n]), np.concatenate([W, w])
                n += len(v)
        g = lambda p: np.stack([p[:, 2], p[:, 1], -p[:, 0]], 1)
        J = np.array([self.J.get(b, self.J.get("root", [0, 0, 0])) for b in self.bones], float)
        V, N = g(V) * scale, g(N)
        ao = 0.42 * (1 - (1 - nooks(V, N, F, 0.25)) * 0.85)
        return V, N, np.concatenate([np.clip(C, 0, 1), ao[:, None]], 1), K, F, W, g(J) * scale

    def mesh(self, ratio=1.0, scale=1.0):
        V, N, C, _, F, _, _ = self.build(ratio, scale)
        return Mesh(1).add(V, F, C[:, :3], N, kind=0)


def rigs():
    """Звери с костями лежат в plush.py: они из отдельных лепных деталей."""
    return plush.rigs(META)


# --- птицы и рыбы: простые модели


def bird(c, w, tip, head, beak, s, belly=None):
    f = Beast(420, 420, 0.6)
    f.b([0, 0, 0], [0.130, 0.056, 0.056], c, "root").b([0.015, -0.050, 0], [0.100, 0.014, 0.044], belly if belly else c, "root")
    f.b([0.155, 0.040, 0], [0.052, 0.048, 0.046], head, "root").b([0.228, 0.030, 0], [0.028, 0.014, 0.018], beak, "root")
    f.b([-0.185, 0.008, 0], [0.070, 0.011, 0.046], tip, "root")
    for z in (-1, 1):
        f.b([0.188, 0.052, 0.040 * z], [0.010, 0.013, 0.010], EYE, "root", 0)
    g = Beast(200, 200)
    g.b([0.0, 0.004, 0.13], [0.066, 0.012, 0.135], c, "root").b([-0.018, 0.003, 0.345], [0.056, 0.011, 0.090], w, "root", R=turn("y", 10)).b([-0.040, 0.002, 0.475], [0.044, 0.010, 0.056], tip, "root", R=turn("y", 18))
    return f.mesh(1.0, s), g.mesh(1.0, s)


def build():
    o = {}
    for name, a in {"gull": (0xFFFFFF, 0xC3D0DC, 0x4A525E, 0xFFFFFF, 0xF0A544, 1.0), "crow": (0x3A3C48, 0x2C2E38, 0x22242C, 0x3A3C48, 0x5A5A64, 0.9), "eagle": (0x8A6040, 0x6E482E, 0x4A3020, 0xFBF4E6, 0xF0A544, 2.0), "parrot": (0xD8504A, 0x3F8FD0, 0xF2C44A, 0xD8504A, 0x4A4048, 0.75)}.items():
        o[f"a_{name}_body"], o[f"a_{name}_wing"] = bird(*a)
    return o
