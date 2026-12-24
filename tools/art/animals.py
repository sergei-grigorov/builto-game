"""Звери, птицы и рыбы: бруски со скруглёнными рёбрами, как у людей. Кости те же, двигает creature.gd.

Рисуем боком: x - вперёд, y - вверх, z - вбок, размеры в метрах.
"""

import math

import numpy as np


import plush
from lib import Mesh, nooks
from rig import BEAST, Fig, turn
from soft import Body

META = {}
EYE, WHITE, NOSE, PINK = 0x2A1A14, 0xFFFFFF, 0x2A1C18, 0xF3B7A8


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


def quad(L, y, r, w, col, cr, t, foot, z=None, fy=None, hoof=0.06, paw=0.0, low=None):
    """Туловище из двух брусков и четыре ноги. L - от середины до ног, y - середина спины, r и w - полувысота и
    полуширина, t - полутолщина ноги. paw - насколько лапа длиннее ноги."""
    f = Beast()
    f.rear = -L * 1.28  # где кончается круп
    z = w - t * 0.98 if z is None else z
    t = t * 1.20
    fy = y if fy is None else fy
    f.b([-L * 0.42, y, 0], [L * 0.88, r * 1.08, w * 1.10], col, "root")
    f.b([L * 0.52, fy, 0], [L * 0.78, r * 1.14, w * 1.14], col, "chest")
    f.soft.e([-L * 0.05, y - r * 0.10, 0], [L * 1.12, r * 1.20, w * 1.24], col, "root", 0.06)
    f.soft.spot([0, y - r * 1.02, 0], [L * 1.35, r * 0.52, w * 0.86], cr, 0.10)
    f.joint(root=[-L * 0.55, y, 0], chest=[L * 0.35, fy, 0])
    low = col if low is None else low
    for s, q in ((-1, "l"), (1, "r")):
        for x, b, k, top in ((L * 0.95, "f" + q, 1.0, fy - r * 0.35), (-L * 0.98, "b" + q, 1.12, y - r * 0.25)):
            kn = (top + hoof) * 0.52
            f.b([x, (top + kn) / 2 + t * 0.2, z * s], [t * 1.18 * k, (top - kn) / 2 + t * 0.4, t * 1.10], col, b + "1")
            f.b([x, (kn + hoof) / 2, z * s], [t * 0.96, (kn - hoof) / 2 + t * 0.35, t * 0.96], low, b + "2")
            f.b([x + paw * 0.5, hoof / 2, z * s], [t * 1.10 + paw * 0.5, hoof / 2, t * 1.10], foot, b + "2")
            f.joint(**{b + "1": [x, top, z * s], b + "2": [x, kn, z * s]})
    return f


def neck(f, a, h, t, col, front=None):
    f.seg(a, h, t, col, "neck", over=t[0] * 0.5)
    if front is not None:
        a, h = np.asarray(a, float), np.asarray(h, float)
        d = (h - a) / np.linalg.norm(h - a)
        o = np.array([d[1], -d[0], 0]) * t[0]
        f.soft.spot((a + h) / 2 + o * 1.05, [np.linalg.norm(h - a) * 0.75, t[0] * 0.62, t[1] * 0.80], front, 0.12, np.stack([d, [-d[1], d[0], 0], [0, 0, 1.0]], 1))
    f.joint(neck=a, head=h)


def tail(f, pts, ts, cols):
    """Хвост растёт от крупа: точки сдвигаются к нему все вместе."""
    pts = np.asarray(pts, float)
    pts = pts + [f.rear + 0.03 - pts[0][0], 0, 0]
    n = len(pts) - 1
    for i in range(n):
        f.seg(pts[i], pts[i + 1], ts[i], cols[min(i, len(cols) - 1)], "tail" if i < n / 2 else "tail2", over=min(np.min(ts[i]) * 0.5, 0.02))
    f.joint(tail=pts[0], tail2=pts[(n + 1) // 2])


def ears(f, o, h, col, inner, tilt=0.0, lean=0.0):
    """Уши-плашки; tilt - наклон вбок, lean - назад."""
    R = lambda s: turn("x", tilt * s) @ turn("z", lean)
    f.both(o, h, col, "head", R=R)
    for s in (-1, 1):
        M = R(s)
        c = np.array([o[0], o[1], o[2] * s]) + M @ np.array([h[0], -h[1] * 0.10, 0])
        f.b(c, [0.006, h[1] * 0.66, h[2] * 0.58], inner, "head", 0, True, M)


def deer(antlers):
    a, cr, dk, an = 0xC98849, 0xF6E2BE, 0x6A4226, 0xE4CDA4
    f = quad(0.33, 0.90, 0.190, 0.165, a, cr, 0.050, dk, hoof=0.075)
    h, k = np.array([0.66, 1.46, 0]), (0.135, 0.125, 0.115)
    neck(f, [0.44, 1.00, 0], h - [0.08, 0.06, 0], (0.090, 0.080), a, cr)
    f.b(h, k, a, "head")
    f.b(h + [0.205, -0.045, 0], [0.090, 0.066, 0.070], cr, "head").b(h + [0.285, -0.010, 0], [0.022, 0.026, 0.044], NOSE, "head")
    f.look(h, k, 0.035, 0.036, True, a)
    ears(f, h + [-0.075, 0.115, 0.165], [0.020, 0.045, 0.085], a, 0xF3C9A4, -24)
    if antlers:
        for s in (-1, 1):
            r0, r1, r2 = h + [-0.03, 0.11, 0.060 * s], h + [-0.12, 0.30, 0.15 * s], h + [-0.05, 0.50, 0.22 * s]
            f.seg(r0, r1, 0.019, an, "head", over=0.01).seg(r1, r2, 0.016, an, "head", over=0.01)
            f.seg(r0 * 0.45 + r1 * 0.55, h + [0.09, 0.30, 0.13 * s], 0.014, an, "head", True).seg(r1 * 0.6 + r2 * 0.4, h + [0.10, 0.45, 0.20 * s], 0.012, an, "head", True)
    for s in (-1, 1):
        for i in range(5):
            f.b([-0.40 + 0.125 * i, 0.975 + 0.045 * (1 if i % 2 else -1), 0.166 * s], [0.026, 0.021, 0.006], cr, "root", 0, True)
    tail(f, [[-0.60, 1.02, 0], [-0.67, 0.98, 0], [-0.70, 0.90, 0]], [0.045, 0.038], [cr])
    return f, 1.0


def boar():
    a, cr, dk = 0x8E6145, 0xAC7B5A, 0x523628
    f = quad(0.31, 0.58, 0.200, 0.175, a, cr, 0.060, dk, fy=0.61, hoof=0.06)
    h, k = np.array([0.62, 0.60, 0]), (0.150, 0.150, 0.140)
    neck(f, [0.42, 0.62, 0], h - [0.05, 0, 0], (0.165, 0.150), a)
    f.b(h, k, a, "head").b(h + [0.225, -0.055, 0], [0.095, 0.082, 0.080], cr, "head").b(h + [0.325, -0.055, 0], [0.018, 0.070, 0.072], 0xE8A08C, "head")
    f.both(h + [0.344, -0.050, 0.030], [0.006, 0.020, 0.013], 0x5A2E26, "head", True)
    f.look(h, k, 0.050, 0.030, True, a)
    for s in (-1, 1):
        f.seg(h + [0.25, -0.12, 0.085 * s], h + [0.27, -0.03, 0.105 * s], 0.014, 0xFFF6E2, "head", True)
    ears(f, h + [-0.05, 0.185, 0.095], [0.020, 0.060, 0.045], a, 0xE8A08C, 14, 10)
    for i in range(6):
        x = 0.50 - 0.150 * i
        f.b([x, 0.835 - 0.012 * i, 0], [0.050, 0.045, 0.030], dk, "chest" if x > 0.10 else "root", R=turn("z", 24))
    tail(f, [[-0.57, 0.68, 0], [-0.64, 0.62, 0], [-0.655, 0.52, 0]], [0.016, 0.022], [a, dk])
    return f, 1.0


def rabbit():
    g, w = 0xBC9E80, 0xFAF0E1
    f = Beast(1100, 220, 0.7)
    f.b([-0.065, 0.19, 0], [0.145, 0.120, 0.115], g, "root").b([0.075, 0.18, 0], [0.080, 0.095, 0.095], g, "chest").b([0.150, 0.165, 0], [0.014, 0.070, 0.070], w, "chest", near=True)
    h, k = np.array([0.155, 0.345, 0]), (0.100, 0.090, 0.092)
    f.b([0.105, 0.27, 0], [0.055, 0.050, 0.060], g, "neck").b(h, k, g, "head").b(h + [0.105, -0.035, 0], [0.020, 0.036, 0.050], w, "head").b(h + [0.124, -0.010, 0], [0.008, 0.012, 0.018], 0xE88F8F, "head", 0)
    f.look(h, k, 0.020, 0.024, False, g, 0.75)
    ears(f, h + [-0.055, 0.205, 0.048], [0.015, 0.125, 0.034], g, PINK, 5, 10)
    f.b([-0.235, 0.215, 0], [0.042, 0.046, 0.046], w, "tail")
    f.joint(root=[-0.10, 0.15, 0], chest=[0.05, 0.19, 0], neck=[0.07, 0.24, 0], head=[0.10, 0.30, 0], tail=[-0.21, 0.21, 0], tail2=[-0.25, 0.21, 0])
    for s, q in ((-1, "l"), (1, "r")):
        f.b([0.105, 0.085, 0.060 * s], [0.026, 0.060, 0.026], g, f"f{q}1").b([0.120, 0.018, 0.060 * s], [0.045, 0.018, 0.030], w, f"f{q}2")
        f.b([-0.100, 0.115, 0.112 * s], [0.080, 0.075, 0.030], g, f"b{q}1").b([-0.070, 0.022, 0.112 * s], [0.095, 0.022, 0.034], w, f"b{q}2")
        f.joint(**{f"f{q}1": [0.09, 0.15, 0.065 * s], f"f{q}2": [0.095, 0.05, 0.07 * s], f"b{q}1": [-0.09, 0.15, 0.10 * s], f"b{q}2": [-0.15, 0.05, 0.115 * s]})
    return f, 1.0


def canine(a, cr, dk, tip, s, ear=0.075, fat=1.0, flop=False):
    f = quad(0.27, 0.60, 0.130 * fat, 0.115 * fat, a, cr, 0.040, cr, fy=0.62, hoof=0.045, paw=0.035)
    h, k = np.array([0.52, 0.86, 0]), (0.115, 0.110, 0.120)
    neck(f, [0.34, 0.68, 0], h - [0.06, 0.05, 0], (0.090 * fat, 0.090 * fat), a, cr)
    f.b(h, k, a, "head").both(h + [0.030, -0.062, 0.104], [0.062, 0.044, 0.020], cr, "head", True)
    f.b(h + [0.185, -0.045, 0], [0.085, 0.046, 0.052], cr, "head").b(h + [0.272, -0.018, 0], [0.016, 0.020, 0.026], NOSE, "head")
    f.look(h, k, 0.030, 0.028, True, a)
    if flop:
        # Висячие уши лопухами по бокам головы.
        for s_ in (-1, 1):
            f.b([h[0] - 0.030, h[1] + 0.016, 0.140 * s_], [0.044, 0.080, 0.024], dk, "head", R=turn("x", -13 * s_) @ turn("z", 8), melt=0.012)
    else:
        ears(f, h + [-0.045, 0.100 + ear * 0.8, 0.078], [0.020, ear, 0.036], dk, PINK, 6, 6)
    tail(f, [[-0.48, 0.67, 0], [-0.60, 0.61, 0], [-0.76, 0.50, 0], [-0.86, 0.43, 0]], [0.036, 0.066, 0.056], [a, a, tip])
    return f, s


def bear(a, cr, dk):
    f = quad(0.42, 0.84, 0.300, 0.280, a, cr, 0.115, a, fy=0.90, hoof=0.09, paw=0.05)
    h, k = np.array([0.88, 1.08, 0]), (0.190, 0.185, 0.205)
    neck(f, [0.60, 1.00, 0], h - [0.08, 0.02, 0], (0.215, 0.210), a)
    f.b(h, k, a, "head").b(h + [0.255, -0.065, 0], [0.090, 0.085, 0.100], cr, "head").b(h + [0.345, -0.010, 0], [0.020, 0.032, 0.048], NOSE, "head")
    f.look(h, k, 0.045, 0.038, True, a)
    ears(f, h + [-0.06, 0.225, 0.145], [0.030, 0.055, 0.058], a, cr)
    f.b([f.rear - 0.02, 0.98, 0], [0.045, 0.060, 0.070], a, "tail")
    f.joint(tail=[f.rear, 0.98, 0], tail2=[f.rear - 0.04, 0.98, 0])
    for s in (-1, 1):
        for x, b in ((0.40, "f"), (-0.41, "b")):
            for q in (-1, 0, 1):
                f.b([x + 0.185, 0.026, 0.163 * s + 0.070 * q], [0.026, 0.018, 0.016], dk, f"{b}{'l' if s < 0 else 'r'}2", 0, True)
    return f, 1.0


def tiger():
    a, cr, dk = 0xE8963C, 0xFBEEDA, 0x3E2A24
    f = quad(0.36, 0.66, 0.165, 0.155, a, cr, 0.062, cr, fy=0.68, hoof=0.06, paw=0.045)
    h, k = np.array([0.68, 0.92, 0]), (0.140, 0.140, 0.155)
    neck(f, [0.46, 0.76, 0], h - [0.06, 0.05, 0], (0.125, 0.125), a, cr)
    f.b(h, k, a, "head").b(h + [0.180, -0.060, 0], [0.055, 0.062, 0.080], cr, "head").b(h + [0.238, -0.018, 0], [0.012, 0.018, 0.030], 0xD9776E, "head")
    f.both(h + [0.04, -0.075, 0.150], [0.075, 0.052, 0.014], cr, "head", True)
    f.look(h, k, 0.040, 0.032, True, a)
    ears(f, h + [-0.05, 0.175, 0.105], [0.022, 0.044, 0.046], a, cr)
    for x in (-0.50, -0.38, -0.26, -0.14):
        f.arc(x, 0.66, 0.170, 0.160, dk, "root", False)
    for x in (0.04, 0.18, 0.32, 0.46):
        f.arc(x, 0.68, 0.178, 0.168, dk, "chest", False)
    for x in (-0.07, 0.0, 0.07):
        f.arc(h[0] + x, h[1], 0.146, 0.150, dk, "head", True, 0.55, 0.010)
    tail(f, [[-0.65, 0.74, 0], [-0.78, 0.66, 0], [-0.88, 0.52, 0], [-0.98, 0.52, 0], [-1.06, 0.62, 0]], [0.032, 0.030, 0.030, 0.034], [a, dk, a, dk])
    return f, 1.05


def cow():
    a, dk, cr = 0xFBF2E4, 0x7E5038, 0xF0C2AE
    f = quad(0.43, 0.90, 0.265, 0.235, a, cr, 0.078, 0x5A4238, hoof=0.085)
    f.tris = 2100
    h, k = np.array([0.90, 1.12, 0]), (0.150, 0.155, 0.140)
    neck(f, [0.62, 1.02, 0], h - [0.08, 0.03, 0], (0.150, 0.125), a)
    f.b(h, k, a, "head").b(h + [0.215, -0.075, 0], [0.080, 0.088, 0.115], cr, "head")
    f.both(h + [0.297, -0.060, 0.050], [0.006, 0.022, 0.016], 0x8A4A44, "head", True)
    f.look(h, k, 0.035, 0.036, True, a)
    ears(f, h + [-0.05, 0.070, 0.205], [0.018, 0.040, 0.070], dk, cr)
    for s in (-1, 1):
        f.seg(h + [-0.02, 0.14, 0.095 * s], h + [0.0, 0.20, 0.165 * s], 0.024, 0xEFE0BC, "head").seg(h + [0.0, 0.19, 0.165 * s], h + [0.02, 0.285, 0.175 * s], 0.018, 0xEFE0BC, "head", over=0.01)
    for o, q in (([0.34, 1.03, 0.22], [0.21, 0.19, 0.12]), ([-0.26, 1.00, 0.20], [0.20, 0.21, 0.14]), ([0.10, 1.09, -0.20], [0.20, 0.16, 0.13]), ([-0.44, 0.95, -0.18], [0.18, 0.18, 0.13])):
        f.soft.spot(o, q, dk, 0.10)
    f.soft.spot(h + [0.02, 0.05, 0.14], [0.15, 0.13, 0.10], dk, 0.10)
    f.b([-0.20, 0.610, 0], [0.12, 0.050, 0.10], cr, "root")
    tail(f, [[-0.82, 1.08, 0], [-0.87, 0.86, 0], [-0.875, 0.64, 0], [-0.875, 0.52, 0]], [0.022, 0.020, 0.036], [a, a, dk])
    return f, 1.05


def sheep():
    w, d_ = 0xF8F0E0, 0x66503F
    f = Beast(2200, 330)
    f.b([-0.13, 0.60, 0], [0.31, 0.230, 0.245], w, "root", 0.07).b([0.17, 0.61, 0], [0.26, 0.245, 0.260], w, "chest", 0.07)
    for x, y, z, r, b in ((-0.30, 0.80, 0.10, 0.10, "root"), (-0.08, 0.82, -0.11, 0.11, "root"), (0.20, 0.84, 0.10, 0.11, "chest"), (0.02, 0.62, 0.225, 0.12, "root"), (-0.26, 0.58, -0.215, 0.12, "root"), (0.24, 0.60, -0.23, 0.12, "chest"), (0.27, 0.66, 0.215, 0.10, "chest"), (-0.40, 0.68, 0.0, 0.11, "root")):
        pass
    for i in range(58):
        y = 1 - (i + 0.5) / 58 * 1.62
        a, q = i * 2.399963, math.sqrt(max(0, 1 - y * y))
        p = np.array([-0.02 + math.sin(a) * q * 0.40, 0.62 + y * 0.225, math.cos(a) * q * 0.245])
        f.soft.e(p, 0.082 + 0.012 * math.sin(i * 1.7), w, "chest" if p[0] > 0.02 else "root", 0.022)
    h, k = np.array([0.50, 0.74, 0]), (0.115, 0.120, 0.105)
    f.joint(root=[-0.15, 0.55, 0], chest=[0.15, 0.55, 0], neck=[0.30, 0.64, 0], head=[0.38, 0.68, 0], tail=[-0.42, 0.62, 0], tail2=[-0.46, 0.58, 0])
    f.b([0.40, 0.70, 0], [0.080, 0.085, 0.085], d_, "neck").b(h, k, d_, "head").b(h + [0.135, -0.040, 0], [0.040, 0.066, 0.078], d_, "head")
    f.both(h + [0.177, -0.022, 0.026], [0.005, 0.012, 0.010], NOSE, "head", True)
    f.look(h, k, 0.020, 0.028, True, d_)
    ears(f, h + [-0.03, 0.030, 0.150], [0.016, 0.030, 0.058], d_, 0xD9A08C, -14)
    for i in range(9):
        a, q = i * 2.4, math.sqrt(i / 9) * 0.085
        f.soft.e(h + [-0.030 + math.sin(a) * q, 0.112 - q * 0.3, math.cos(a) * q], 0.046, w, "head", 0.014)
    for s, q in ((-1, "l"), (1, "r")):
        for x, b in ((0.22, f"f{q}"), (-0.24, f"b{q}")):
            f.b([x, 0.32, 0.140 * s], [0.050, 0.110, 0.050], d_, b + "1").b([x, 0.125, 0.140 * s], [0.044, 0.105, 0.044], d_, b + "2").b([x, 0.022, 0.140 * s], [0.052, 0.022, 0.052], 0x3E3028, b + "2")
            f.joint(**{b + "1": [x, 0.44, 0.140 * s], b + "2": [x, 0.21, 0.140 * s]})
    f.b([-0.47, 0.62, 0], [0.045, 0.070, 0.050], w, "tail")
    return f, 1.0


def goat():
    a, cr, dk = 0xDFCDB0, 0xFBF2E2, 0x8A6A4C
    f = quad(0.25, 0.57, 0.145, 0.130, a, cr, 0.040, 0x4A382E, hoof=0.05)
    h, k = np.array([0.51, 0.88, 0]), (0.100, 0.095, 0.090)
    neck(f, [0.33, 0.66, 0], h - [0.06, 0.05, 0], (0.075, 0.068), a, cr)
    f.b(h, k, a, "head").b(h + [0.150, -0.040, 0], [0.066, 0.052, 0.055], cr, "head").b(h + [0.216, -0.022, 0], [0.008, 0.016, 0.026], 0xD98A7E, "head", 0)
    f.look(h, k, 0.026, 0.026, True, a)
    ears(f, h + [-0.04, 0.030, 0.135], [0.013, 0.026, 0.058], a, PINK, 14)
    for s in (-1, 1):
        q = [h + [0.0, 0.085, 0.045 * s], h + [-0.05, 0.19, 0.060 * s], h + [-0.14, 0.235, 0.075 * s], h + [-0.21, 0.20, 0.085 * s]]
        for i, r in enumerate((0.021, 0.018, 0.014)):
            f.seg(q[i], q[i + 1], r, dk, "head", over=0.008)
    f.b(h + [0.125, -0.140, 0], [0.018, 0.055, 0.018], cr, "head")
    tail(f, [[-0.46, 0.67, 0], [-0.51, 0.71, 0], [-0.55, 0.77, 0]], [0.026, 0.022], [a])
    return f, 1.0


def horse():
    a, cr, dk = 0xA9683F, 0xC68A5C, 0x4E3226
    f = quad(0.48, 1.10, 0.225, 0.200, a, cr, 0.066, 0x3A2C28, hoof=0.09)
    h, k = np.array([1.00, 1.74, 0]), (0.130, 0.130, 0.115)
    neck(f, [0.66, 1.24, 0], h - [0.12, 0.08, 0], (0.135, 0.095), a)
    f.b(h, k, a, "head")
    R = turn("z", -28)
    f.b(h + [0.205, -0.115, 0], [0.150, 0.090, 0.088], a, "head", R=R).b(h + [0.330, -0.185, 0], [0.050, 0.080, 0.084], 0x7E5440, "head", R=R)
    f.b(h + [0.185, -0.028, 0], [0.115, 0.010, 0.030], 0xFBEEDA, "head", 0, True, R)
    for s in (-1, 1):
        f.b(h + [0.383, -0.185, 0.045 * s], [0.010, 0.020, 0.014], NOSE, "head", 0, True, R)
    f.look(h, k, 0.020, 0.033, True, a)
    ears(f, h + [-0.065, 0.185, 0.066], [0.018, 0.068, 0.030], a, PINK, 4)
    A, B = np.array([0.50, 1.36, 0]), h + [-0.17, 0.08, 0]
    for i in range(6):
        t = i / 5
        f.b(A + (B - A) * t + [-0.02, 0.03, 0], [0.060, 0.085, 0.040], dk, "neck" if t < 0.75 else "head", R=turn("z", -38))
    f.b(h + [0.04, 0.145, 0], [0.095, 0.030, 0.045], dk, "head")
    tail(f, [[-0.90, 1.22, 0], [-0.99, 1.10, 0], [-1.03, 0.84, 0], [-1.03, 0.56, 0]], [0.050, 0.070, 0.060], [dk])
    return f, 1.04


def camel():
    a, cr, dk = 0xD8AA68, 0xEBC78C, 0x9A6E40
    f = quad(0.47, 1.20, 0.240, 0.215, a, cr, 0.070, 0x7A5632, hoof=0.08, paw=0.03)
    for x, b in ((0.26, "chest"), (-0.32, "root")):
        f.b([x, 1.52, 0], [0.155, 0.130, 0.120], a, b).b([x, 1.68, 0], [0.095, 0.060, 0.080], dk, b)
    h, k = np.array([1.16, 1.84, 0]), (0.120, 0.105, 0.100)
    f.b([0.80, 1.24, 0], [0.150, 0.120, 0.105], a, "chest")
    neck(f, [0.90, 1.26, 0], h - [0.12, 0.06, 0], (0.090, 0.082), a)
    f.b(h, k, a, "head").b(h + [0.190, -0.050, 0], [0.090, 0.066, 0.078], cr, "head")
    f.both(h + [0.282, -0.030, 0.034], [0.006, 0.014, 0.012], 0x5A382A, "head", True)
    f.look(h, k, 0.028, 0.030, True, a)
    ears(f, h + [-0.07, 0.135, 0.074], [0.016, 0.042, 0.026], a, PINK, 8)
    f.b(h + [-0.01, 0.118, 0], [0.080, 0.030, 0.055], dk, "head")
    tail(f, [[-0.88, 1.28, 0], [-0.94, 1.06, 0], [-0.95, 0.84, 0], [-0.95, 0.72, 0]], [0.020, 0.018, 0.034], [a, a, dk])
    return f, 1.05


def chicken():
    w, sh, rd, ye = 0xFBF4E6, 0xE9D8B6, 0xD84C42, 0xEFA53C
    f = Beast(700, 160, 0.6)
    f.b([-0.005, 0.225, 0], [0.115, 0.085, 0.082], w, "root").b([0.060, 0.228, 0], [0.060, 0.078, 0.076], w, "chest")
    h, k = np.array([0.120, 0.375, 0]), (0.046, 0.050, 0.044)
    f.b([0.095, 0.310, 0], [0.036, 0.055, 0.036], w, "neck").b(h, k, w, "head").b(h + [0.062, -0.010, 0], [0.024, 0.014, 0.020], ye, "head").b(h + [0.052, -0.038, 0], [0.010, 0.020, 0.012], rd, "head")
    f.b(h + [0.000, 0.062, 0], [0.034, 0.018, 0.010], rd, "head", 0).b(h + [-0.012, 0.080, 0], [0.014, 0.014, 0.009], rd, "head", 0, True)
    f.b([-0.130, 0.305, 0], [0.030, 0.060, 0.050], sh, "tail", R=turn("z", 24))
    f.joint(root=[0, 0.20, 0], chest=[0.03, 0.22, 0], neck=[0.075, 0.26, 0], head=[0.105, 0.345, 0], tail=[-0.09, 0.26, 0], tail2=[-0.14, 0.30, 0])
    f.both([-0.015, 0.235, 0.088], [0.078, 0.052, 0.014], sh, "root")
    f.look(h, k, 0.010, 0.0125, False, None, 0.95)
    for s, q in ((-1, "l"), (1, "r")):
        f.b([0.005, 0.105, 0.042 * s], [0.012, 0.040, 0.012], ye, f"b{q}1").b([0.0, 0.040, 0.042 * s], [0.010, 0.032, 0.010], ye, f"b{q}2").b([0.018, 0.008, 0.042 * s], [0.032, 0.008, 0.026], ye, f"b{q}2", 0)
        f.joint(**{f"b{q}1": [0.005, 0.15, 0.045 * s], f"b{q}2": [0.0, 0.07, 0.045 * s]})
    return f, 1.0


def monkey():
    a, cr, dk = 0x9A6A46, 0xEFCDA4, 0x6A4A30
    f = quad(0.17, 0.41, 0.095, 0.090, a, cr, 0.034, cr, fy=0.45, hoof=0.035, paw=0.03)
    h, k = np.array([0.28, 0.63, 0]), (0.095, 0.100, 0.105)
    neck(f, [0.21, 0.50, 0], h - [0.03, 0.05, 0], (0.055, 0.055), a)
    f.b(h, k, a, "head").b(h + [0.090, 0.010, 0], [0.014, 0.062, 0.082], cr, "head").b(h + [0.115, -0.045, 0], [0.036, 0.036, 0.058], cr, "head").b(h + [0.152, -0.024, 0], [0.006, 0.009, 0.018], dk, "head", 0, True)
    f.both(h + [0.106, 0.024, 0.040], [0.008, 0.024, 0.017], EYE, "head", r=0).both(h + [0.113, 0.034, 0.044], [0.005, 0.008, 0.006], WHITE, "head", True, r=0)
    ears(f, h + [-0.01, 0.010, 0.120], [0.016, 0.042, 0.020], cr, PINK)
    tail(f, [[-0.28, 0.45, 0], [-0.42, 0.43, 0], [-0.52, 0.52, 0], [-0.52, 0.68, 0], [-0.43, 0.75, 0], [-0.36, 0.69, 0]], [0.020, 0.019, 0.018, 0.017, 0.016], [dk])
    return f, 1.0


def croc():
    a, cr, dk = 0x749A50, 0xE3DEA6, 0x52773C
    f = quad(0.42, 0.25, 0.105, 0.190, a, cr, 0.054, a, z=0.205, hoof=0.035, paw=0.04)
    h, k = np.array([0.80, 0.31, 0]), (0.130, 0.075, 0.125)
    neck(f, [0.58, 0.27, 0], h - [0.08, 0, 0], (0.090, 0.110), a)
    f.b(h, k, a, "head").b(h + [0.330, -0.008, 0], [0.230, 0.034, 0.085], a, "head").b(h + [0.310, -0.058, 0], [0.240, 0.020, 0.078], cr, "head")
    f.both(h + [0.03, 0.090, 0.075], [0.048, 0.034, 0.036], a, "head").both(h + [0.53, 0.034, 0.040], [0.026, 0.016, 0.022], a, "head")
    f.both(h + [0.072, 0.096, 0.084], [0.012, 0.022, 0.032], 0xFDF8EE, "head", r=0).both(h + [0.078, 0.096, 0.090], [0.011, 0.018, 0.014], EYE, "head", r=0)
    for i in range(6):
        f.both(h + [0.14 + 0.072 * i, -0.040, 0.086], [0.011, 0.016, 0.006], 0xFFFBEA, "head", True, r=0)
    tail(f, [[-0.78, 0.25, 0], [-1.00, 0.21, 0], [-1.24, 0.17, 0], [-1.48, 0.13, 0]], [(0.090, 0.130), (0.070, 0.090), (0.045, 0.050)], [a])
    for i in range(12):
        x = 0.46 - 0.130 * i
        y = 0.375 if x > -0.54 else 0.345 + (x + 0.54) * 0.19
        for s in ((-1, 1) if x > -0.54 else (0,)):
            f.b([x, y, 0.075 * s], [0.030, 0.024, 0.016], dk, "chest" if x > 0.15 else "root" if x > -0.54 else "tail" if x > -0.78 else "tail2", near=i % 2 == 1, R=turn("z", 20))
    return f, 1.0


BEASTS = {
    "deer": (lambda: deer(True), 1.75), "doe": (lambda: deer(False), 1.75), "boar": (boar, 0.7), "rabbit": (rabbit, 0.9),
    "wolf": (lambda: canine(0x90959E, 0xE6E4DE, 0x666B75, 0x666B75, 1.22, fat=1.12), 1.2), "fox": (lambda: canine(0xDB7A3A, 0xFBF0DE, 0x5E3C2E, 0xFBF0DE, 0.74, 0.095), 1.2), "dog": (lambda: canine(0xD0A062, 0xFAEED6, 0xA2703E, 0xFAEED6, 0.92, flop=True), 1.2),
    "bear": (lambda: bear(0x8A6042, 0xC99E72, 0x3A2620), 0.9), "polar": (lambda: bear(0xF6F3EB, 0xFFFFFF, 0x4A4A52), 0.9), "tiger": (tiger, 0.9),
    "cow": (cow, 1.15), "sheep": (sheep, 0.9), "goat": (goat, 1.3), "horse": (horse, 1.35), "camel": (camel, 1.3), "chicken": (chicken, 1.3), "monkey": (monkey, 0.9), "croc": (croc, 0.0),
}


BIG = {"croc": 1.0, "horse": 1.14, "camel": 1.16, "rabbit": 1.10, "chicken": 1.10, "monkey": 1.12, "sheep": 1.16, "tiger": 1.16, "bear": 1.14, "polar": 1.14}


def rigs(only=None):
    out = {}
    for name, (make, graze) in BEASTS.items():
        if only and name not in only or name in plush.PLUSH:
            continue
        f, s = make()
        f.big = BIG.get(name, 1.20)
        f.joint(**{b: f.J["root"] for b in BEAST if b not in f.J})
        out["a_" + name] = f.build(1.0, s)
        out["a_" + name + "_far"] = f.build(0.34, s)
        J = f.J
        fr = J["fl1"] if name != "chicken" else J["bl1"]
        META[name] = {"h": float(max(fr[1], J["bl1"][1])) * s, "len": float(abs(fr[0] - J["bl1"][0])) * s if name != "chicken" else 0.2, "graze": graze}
    return {**out, **plush.rigs(META)}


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
