"""Одежда 17-18 века: моряки, ремесленники, горожане. Человек разнят на части: наряд, лицо, волосы и шляпа; игра складывает их в одну сетку (см. dress.gd).

Виды краски те же, что в human.py, и ещё: 11 шляпа, 12 штаны в полоску. Крой - по музейным вещам и описаниям эпохи:
просмолённая шляпа с плоской тульёй, штаны до щиколотки, короткая куртка на пуговицах, шейный платок; у офицера синий кафтан
с золотым галуном поверх белого камзола и белых кюлотов, у морской пехоты - красный кафтан и белые ремни крест-накрест.
"""

import math

import numpy as np

from human import BELT, BOOT, CREAM, GOLD, HEAD, HIP, IRIS, KINDS, SIDES, SKIN, WHITE, S, Man, bend, cut, drape, face, on
from lib import hx, ss
from soft import buried

BLACK, STOCK, PEWTER, REDCLOTH, ROPE, LINEN = 0x2B2A2E, 0xEFE8DA, 0xB9BEC4, 0xA8382E, 0xC9A668, 0xF3EDDF
NAVY = 0x2F3A4A
FAT = {"m": 1.04, "w": 0.86}


def skirt(V):
    """Полы кафтана: выше пояса гнутся с грудью, ниже идут каждая за своей ногой."""
    t = ss(-0.10, 0.02, V[:, 1] - HIP)
    x = np.clip(V[:, 0] * 2.5, -0.5, 0.5)
    return {**{k: v * t for k, v in bend(V).items()}, "legL": (1 - t) * (0.5 - x), "legR": (1 - t) * (0.5 + x)}


class Hand(Man):
    """Моряк в наряде. fat - фигура."""

    def __init__(self, fat, far, seed):
        super().__init__(far, seed)
        self.fat, self.lace = fat, GOLD

    def add(self, V, N, F, col, kind, bone, rib=None, group=None):
        if self.tag.startswith("t_"):
            # Шляпы красятся своим цветом, какие бы они ни были у других людей.
            if kind == 6:
                kind = 11
            elif isinstance(col, int) and col == NAVY:
                col, kind = WHITE, 11
            elif isinstance(col, int) and col == GOLD:
                col = self.lace
        return super().add(V, N, F, col, kind, bone, rib, group)

    def at(self, y, a, g):
        """Точка на туловище: высота над тазом, угол от груди вправо, на g наружу."""
        x, z, o = cut(max(y, -0.02), self.fat)
        g += max(0.0, -0.02 - y) * 0.20
        return [math.sin(a) * (x + g), HIP + y, -math.cos(a) * (z + g) + o]

    def torso(self, col, kind, ribs=0):
        n = 8 if self.far else 24
        ys = [0.500, 0.420, 0.28, 0.06, -0.10] if self.far else [0.500, 0.480, 0.455, 0.430, 0.405, 0.375, 0.33, 0.27, 0.20, 0.13, 0.06, 0.0, -0.05, -0.09]
        th = np.arange(n) * 2 * np.pi / n
        rows = [np.tile([0, HIP + 0.505, 0], (n, 1))]
        for y in ys:
            a, b, c = cut(y, self.fat)
            if self.far:
                a, b = a * 0.89, b * 0.89  # издали граней мало: иначе углы рубахи торчат сквозь куртку
            rows.append(np.stack([-np.sin(th) * a, np.full(n, HIP + y), -np.cos(th) * b + c], 1))
        self.grid(rows, col, kind, bend, ribs=0 if self.far else ribs)
        if not self.far:
            self.tube([[0, HIP + 0.43, 0], [0, HIP + 0.55, 0]], [0.062, 0.070], SKIN, 8, "head", 14, ends=(0, 0))

    def hipwear(self, col, kind, ribs=0):
        self.shell(-0.100, 0.035, 0.007, self.fat, col, kind, "hips", 8 if self.far else 24, 1 if self.far else 5, ribs=0 if self.far else ribs)

    def shoe(self, s, q, x, col, buckle=None):
        b, far = "leg" + q, self.far
        toe = np.array([s * 0.05, 0, -1.0])
        toe /= np.linalg.norm(toe)
        R = np.stack([np.cross(toe, [0, 1.0, 0]), [0, 1.0, 0], -toe], 1)
        self.ball([x + s * 0.012, 0.062, -0.048], [0.080, 0.062, 0.134], col, 0, b, 5 if far else 16, 3 if far else 10, R)
        if buckle is not None and not far:
            self.ball([x + s * 0.010, 0.116, -0.096], [0.034, 0.012, 0.022], buckle, 0, b, 10, 6)

    def trousers(self, cut_, col=WHITE, kind=7, stock=STOCK, shoe=BLACK, buckle=None, spats=BLACK):
        """Штаны: slops - широкие, long - прямые, knee - кюлоты и чулки, bag - голландские мешком, gaiter - кюлоты и чёрные гетры, boots - в ботфорты."""
        far = self.far
        n = 5 if far else 16
        k_ = 0.5 + self.fat / 2
        ribs = 0 if far else 11 if kind == 12 else 0
        for s, q in SIDES:
            b = "leg" + q
            x = s * 0.098 * k_
            hip, knee, low = np.array([x, HIP - 0.015, -0.006]), np.array([x + s * 0.008, HIP - 0.285, -0.004]), np.array([x + s * 0.010, 0.10, 0])
            mid = lambda t: knee + (low - knee) * t
            if cut_ in ("slops", "long"):
                w = (0.112, 0.122, 0.128) if cut_ == "slops" else (0.102, 0.099, 0.103)
                e = mid(0.62 if cut_ == "slops" else 0.86)
                self.tube([mid(0.5), low + [0, -0.02, 0]], [0.066, 0.064], stock, 0, b, 4 if far else 12, ends=(0, 0))
                self.tube([hip, (hip + knee) / 2, knee, e], [0.114 * self.fat, w[0], w[1], w[2]], col, kind, b, n, fine=0 if far else 1, ribs=ribs, ends=(0, 0) if far else (1, 0))
                if not far:
                    self.tube([e + [0, 0.022, 0], e + [0, -0.004, 0]], [w[2] + 0.005, w[2] + 0.006], [0.90] * 3, 7 if kind == 12 else kind, b, n, ends=(1, 2))
            elif cut_ == "bag":
                e = mid(0.10)
                self.tube([mid(0.0), mid(0.5), low + [0, -0.02, 0]], [0.080, 0.078, 0.066], stock, 0, b, 4 if far else 14, fine=0 if far else 1, ends=(0, 0))
                self.tube([hip, (hip + knee) / 2, knee + [0, 0.03, 0], e], [0.118 * self.fat, 0.138, 0.146, 0.100], col, kind, b, n, fine=0 if far else 2, ends=(0, 0) if far else (1, 1))
                if not far:
                    for i in range(9):  # складки: ткань собрана под коленом
                        a = 2 * math.pi * (i + 0.5) / 9
                        d = np.array([math.cos(a), 0, math.sin(a)])
                        self.tube([knee + d * 0.128 + [0, 0.10, 0], knee + d * 0.143 + [0, 0.03, 0], e + d * 0.088], [0.006, 0.013, 0.006], [0.92] * 3, kind, b, 6, fine=1, ends=(1, 1))
                    self.tube([e + [0, 0.012, 0], e + [0, -0.014, 0]], [0.094, 0.092], [0.84] * 3, kind, b, n, ends=(1, 1))
            else:
                e = mid(0.12)
                self.tube([hip, (hip + knee) / 2, knee, e], [0.114 * self.fat, 0.103, 0.092, 0.086], col, kind, b, n, fine=0 if far else 1, ribs=ribs, ends=(0, 0) if far else (1, 1))
                if cut_ == "boots":
                    self.tube([mid(0.20), mid(0.55), low + [0, -0.02, 0]], [0.100, 0.096, 0.092], shoe, 0, b, n, ends=(0, 0) if far else (1, 0))
                    self.tube([mid(0.02), mid(0.22)], [0.128, 0.112], np.clip(hx(shoe) * 1.30, 0, 1), 0, b, n, ends=(0, 0) if far else (2, 1))
                else:
                    c = spats if cut_ == "gaiter" else stock
                    self.tube([mid(0.10), mid(0.45), low + [0, -0.02, 0]], [0.081, 0.083, 0.066], c, 0, b, 4 if far else 14, fine=0 if far else 1, ends=(0, 0) if far else (1, 0))
                    if not far:
                        self.tube([e + [0, 0.014, 0], e + [0, -0.012, 0]], [0.091, 0.090], [0.88] * 3 if cut_ == "knee" else 0x4A3428, kind if cut_ == "knee" else 0, b, n, ends=(1, 1))
                        for i in range(5 if cut_ == "gaiter" else 1):
                            p = mid(0.30 + i * 0.14 if cut_ == "gaiter" else 0.12)
                            self.ball(p + [s * (0.083 if cut_ == "gaiter" else 0.091), 0, -0.012], 0.0105, PEWTER if cut_ == "gaiter" else GOLD, 0, b, 8, 5)
            self.shoe(s, q, x, BOOT if cut_ == "boots" else shoe, buckle)

    def sleeve(self, col, kind, cuff=None, ck=0, wide=0.0, ribs=0, rolled=False, buttons=None):
        """Рукава. wide - обшлаг раструбом, rolled - закатаны до локтя."""
        far = self.far
        if rolled and not far:
            return self.arms(col, kind, None, ribs=ribs, bare=True)
        for s, q in SIDES:
            b = "arm" + q
            a, k, e = np.array([s * 0.146, HIP + 0.352, 0]), np.array([s * 0.246, HIP + 0.170, 0.012]), np.array([s * 0.268, HIP - 0.012, -0.030])
            t = (e - k) / np.linalg.norm(e - k)
            if far:
                self.tube([a, k], [0.088, 0.074], col, kind, b, 4, ends=(0, 0))
                self.tube([k, e], [0.074, 0.066], SKIN if rolled else col, 8 if rolled else kind, b, 4, ends=(0, 0))
                self.ball(e + t * 0.06, [0.058, 0.074, 0.058], SKIN, 8, b, 5, 3)
                continue
            self.tube([a, a + (k - a) * 0.55, k, (k + e) / 2, e], [0.088, 0.082, 0.073, 0.071, 0.068], col, kind, b, 14, fine=1, ribs=ribs, ends=(2, 0))
            c = cuff if cuff is not None else [0.88] * 3
            ck_ = ck if cuff is not None else kind
            if wide:
                self.tube([e - t * 0.074, e - t * 0.006], [0.080 + wide * 0.5, 0.084 + wide], c, ck_, b, 16, ends=(1, 1))
                if buttons is not None:
                    for i in range(3):
                        g = -0.45 + i * 0.45
                        d = np.array([s * math.cos(g), 0, -math.sin(g)])
                        d -= t * (d @ t)
                        self.ball(e - t * 0.040 + d / np.linalg.norm(d) * (0.084 + wide * 0.8), 0.0115, buttons, 0, b, 8, 5)
            else:
                self.tube([e - t * 0.018, e + t * 0.010], [0.077, 0.076], c, ck_, b, 14, ends=(1, 1))
            self.hand(e, t, b)

    def vest(self, col, kind=0, low=-0.075, buttons=GOLD, arc=1.45):
        """Камзол или жилет: виден в распахе куртки."""
        far = self.far
        self.shell(low, 0.425, 0.015, self.fat, col, kind, skirt, 6 if far else 17, 2 if far else 8, 0.08, arc=arc)
        if not far:
            self.tube([self.at(y, 0.0, 0.020) for y in np.linspace(0.40, low + 0.01, 7)], [0.0045] * 7, hx(col) * 0.72, kind, bend, 6, ends=(1, 1))
            for i in range(6):
                self.ball(self.at(0.385 - i * 0.078, 0.07, 0.027), [0.0125, 0.0125, 0.009], buttons, 0, bend, 9, 6)

    def jacket(self, low, col=WHITE, kind=6, gap=0.42, edge=None, ek=0, lapel=None, lk=0, buttons=GOLD, row=5, flare=0.20, collar=True, both=True, tails=False):
        """Распашная куртка или кафтан: low - где кончаются полы, gap - полуугол распаха, edge - кант, lapel - отвороты."""
        far = self.far
        self.shell(low, 0.44, 0.036 if far else 0.027, self.fat, col, kind, skirt, 8 if far else 23, 3 if far else (10 if low < -0.2 else 8), flare, arc=math.pi - gap, back=True)
        ys = np.linspace(0.452, low, 4 if far else 9)
        for s in (-1, 1):
            c, k = (edge, ek) if edge is not None else ([0.86] * 3, kind)
            if not far or edge is not None:
                self.tube([self.at(y, s * (gap + 0.03), 0.031 if y < 0.44 else 0.026) for y in ys], [0.0125 if edge is not None else 0.0095] * len(ys), c, k, skirt, 3 if far else 8, flat=0.75, ends=(0, 0) if far else (1, 1))
            if lapel is not None:
                # Отвороты: лист от ворота до пояса, шире кверху.
                rows = []
                for y in np.linspace(0.425, 0.045, 4 if far else 9):
                    w = 0.36 * (0.62 + 0.38 * ss(0.05, 0.36, y))
                    rows.append([self.at(y, s * (gap + w * j), 0.036 + 0.010 * math.sin(j * math.pi)) for j in np.linspace(0, 1, 3 if far else 5)])
                R = np.array(rows)
                self.grid(R[:, ::-1] if s > 0 else R, lapel, lk, bend, close=False)
            if far:
                continue
            if both or s > 0:
                for i in range(row):
                    self.ball(self.at(0.375 - i * (0.33 / max(1, row - 1)), s * (gap + (0.25 if lapel is not None else 0.14)), 0.046 if lapel is not None else 0.034), [0.0145, 0.0145, 0.011], buttons, 0, bend, 10, 6)
        if tails and not far:
            # Складки пол и пуговицы над ними сзади.
            for s in (-1, 1):
                self.ball(self.at(0.03, s * 2.75, 0.036), 0.0145, buttons, 0, bend, 9, 6)
                self.tube([self.at(y, s * 2.78, 0.032) for y in np.linspace(0.0, low + 0.02, 5)], [0.007] * 5, [0.74] * 3, kind, skirt, 6, ends=(1, 1))
        if collar:
            ring = [[math.sin(a) * 0.098, HIP + 0.450 + 0.016 * math.cos(a), -math.cos(a) * 0.090] for a in np.linspace(0.62, 2 * math.pi - 0.62, 5 if far else 19)]
            self.tube(ring, [0.024] * len(ring), lapel if lapel is not None else [0.92] * 3, lk if lapel is not None else kind, "chest", 4 if far else 9, ends=(0, 0) if far else (1, 1))

    def scarf(self, col, long=1.0):
        """Шейный платок: валик, узел на груди, два конца и уголок на спине."""
        far, col = self.far, hx(col)
        ring = [[math.sin(a) * 0.092, HIP + 0.470 - 0.014 * max(0.0, math.cos(a)), -math.cos(a) * 0.088] for a in np.linspace(0, 2 * math.pi, 6 if far else 23)]
        self.tube(ring, [0.026] * len(ring), col, 0, "chest", 3 if far else 9, ends=(0, 0))
        z = self.at(0.40, 0, 0.040)
        if far:
            self.ball([0, HIP + 0.395, z[2]], [0.045, 0.060, 0.022], col, 0, "chest", 4, 2)
            return
        k = np.array([0, HIP + 0.425, z[2] + 0.012])
        self.ball(k, [0.027, 0.024, 0.022], col * 0.92, 0, "chest", 12, 8)
        for s in (-1, 1):
            d = 0.10 * long
            self.tube([k, k + [s * 0.026, -d * 0.5, -0.016], k + [s * 0.040, -d, -0.018]], [0.013, 0.026, 0.009], self.vary(col, 0.05), 0, bend, 9, fine=2, flat=0.5, ends=(1, 1))
        rows = []
        for g in np.linspace(0, 1, 6):
            w = 0.98 * (1 - g) ** 0.8 + 0.03
            rows.append([self.at(0.455 - 0.150 * g, math.pi + w * t, 0.040) for t in np.linspace(1, -1, 11)])
        self.grid(np.array(rows), col * 0.97, 0, "chest", close=False)

    def neckcloth(self, col, lace=True):
        """Галстук валиком, у офицера ещё и кружево."""
        n = 6 if self.far else 21
        self.tube([[math.sin(a) * 0.082, HIP + 0.482, -math.cos(a) * 0.080] for a in np.linspace(0, 2 * math.pi, n)], [0.026] * n, col, 0, "chest", 3 if self.far else 9, ends=(0, 0))
        if self.far or not lace:
            return
        z = self.at(0.40, 0, 0.026)[2]
        for i in range(4):
            y = HIP + 0.440 - i * 0.030
            self.tube([[-0.034 + i * 0.004, y - 0.008, z - 0.004], [0, y, z - 0.014], [0.034 - i * 0.004, y - 0.008, z - 0.004]], [0.010, 0.019, 0.010], hx(col) * (1 - 0.04 * (i % 2)), 0, bend, 8, fine=2, ends=(1, 1))

    def belt(self, col=BELT, buckle=GOLD, grow=0.024):
        far = self.far
        self.shell(0.008, 0.070, grow, self.fat, col, 0, "hips", 8 if far else 24, 1 if far else 5, tuck=0.0 if far else 0.030)
        if not far:
            self.ball(self.at(0.040, 0, grow + 0.004), [0.032, 0.027, 0.014], buckle, 0, "hips", 12, 7)

    def sash(self, col, side=1):
        """Кушак: складки ткани в три валика, узел на боку и два конца."""
        col = hx(col)
        if self.far:
            self.shell(-0.02, 0.095, 0.026, self.fat, col, 0, "hips", 8, 1)
            return
        n = 25
        for i, y in enumerate((-0.006, 0.030, 0.066)):
            self.tube([self.at(y + 0.012 * math.sin(a + i), a, 0.014) for a in np.linspace(0, 2 * math.pi, n)], [0.0235] * n, col * (1 - 0.05 * (i % 2)), 0, "hips", 8, ends=(0, 0))
        k = np.array(self.at(0.030, side * 1.05, 0.040))
        self.ball(k, [0.032, 0.030, 0.030], col * 0.94, 0, "hips", 12, 8)
        leg = lambda V: {"hips": 1 - ss(0.0, 0.25, HIP - V[:, 1]), ("legR" if side > 0 else "legL"): ss(0.0, 0.25, HIP - V[:, 1])}
        for q, d in ((-1, 0.20), (1, 0.25)):
            self.tube([k, k + [side * 0.024 + q * 0.012, -d * 0.45, -0.010 + q * 0.012], k + [side * 0.030 + q * 0.026, -d, -0.004 + q * 0.018]], [0.016, 0.031, 0.026], self.vary(col, 0.05), 0, leg, 10, fine=2, flat=0.42, ends=(1, 1))

    def cross(self, col=LINEN):
        """Белые ремни крест-накрест с медной бляхой, сзади патронная сума."""
        far = self.far
        for s in (-1, 1):
            pts = [self.at(y, a * s, 0.044 + 0.012 * max(0.0, math.cos(a))) for y, a in ((0.02, -0.98), (0.12, -0.52), (0.20, -0.06), (0.30, 0.40), (0.38, 0.74), (0.432, 1.15), (0.437, 1.85), (0.38, 2.45), (0.26, 2.85), (0.14, 3.20), (0.04, 3.70))]
            if far:
                pts = pts[::2]
            self.tube(pts, [0.026] * len(pts), hx(col) * (1.0 if s > 0 else 0.96), 0, bend, 3 if far else 9, fine=0 if far else 2, flat=0.34, ends=(0, 0), up=[0, 1, 0])
        if far:
            return
        self.ball(self.at(0.205, 0, 0.066), [0.030, 0.036, 0.012], GOLD, 0, bend, 13, 8)
        p = np.array(self.at(0.02, 2.55, 0.055))
        self.ball(p, [0.066, 0.052, 0.036], BLACK, 0, "hips", 14, 9)
        self.ball(p + [0, 0.004, 0.032], [0.018, 0.018, 0.010], GOLD, 0, "hips", 9, 6)

    def apron(self, col=LINEN):
        far = self.far
        self.shell(-0.30, 0.060, 0.044 if far else 0.034, self.fat, col, 0, drape, 5 if far else 16, 2 if far else 8, 0.10, arc=1.20)
        self.shell(0.03, 0.33, 0.024, self.fat, col, 0, bend, 5 if far else 12, 2 if far else 6, arc=0.62)
        if far:
            return
        c = hx(col)
        self.tube([self.at(0.052, a, 0.030) for a in np.linspace(1.1, 2 * math.pi - 1.1, 17)], [0.013] * 17, c * 0.92, 0, "hips", 8, ends=(1, 1))
        for s in (-1, 1):
            self.tube([self.at(y, s * a, g) for y, a, g in ((0.32, 0.50, 0.024), (0.38, 0.62, 0.022), (0.43, 1.0, 0.018), (0.45, 1.8, 0.016), (0.452, math.pi, 0.018))], [0.012] * 5, c * 0.92, 0, "chest", 7, fine=1, flat=0.8, ends=(1, 0))
            k = np.array(self.at(0.050, math.pi, 0.042))
            self.tube([k, k + [s * 0.040, -0.050, 0.010], k + [s * 0.055, -0.120, 0.006]], [0.010, 0.017, 0.010], c * 0.94, 0, "hips", 8, fine=1, flat=0.5, ends=(1, 1))
            self.tube([k, k + [s * 0.045, 0.020, 0.010], k + [s * 0.050, -0.016, 0.012], k + [s * 0.004, 0, 0]], [0.009, 0.014, 0.014, 0.009], c * 0.96, 0, "hips", 7, fine=1, flat=0.6, ends=(0, 0))
        self.tube([self.at(-0.10, a, 0.056) for a in np.linspace(-0.42, 0.42, 7)], [0.010] * 7, c * 0.86, 0, drape, 7, ends=(1, 1))  # карман

    def pipe(self):
        """Боцманская дудка на плетёном шнуре и линёк у пояса."""
        if self.far:
            return
        pts = [self.at(y, s * a, g) for s, y, a, g in ((-1, 0.43, 0.95, 0.050), (-1, 0.34, 0.46, 0.058), (-1, 0.24, 0.16, 0.060), (1, 0.20, 0.02, 0.060), (1, 0.24, 0.16, 0.060), (1, 0.34, 0.46, 0.058), (1, 0.43, 0.95, 0.050))]
        self.tube(pts, [0.0095] * 7, 0xF1E3C6, 0, bend, 7, fine=2, ends=(1, 1))
        k = np.array(self.at(0.175, 0.02, 0.066))
        self.tube([k + [0, 0.026, 0], k + [0, -0.020, -0.004], k + [0.006, -0.050, -0.010]], [0.009, 0.010, 0.008], PEWTER, 0, bend, 9, fine=1, ends=(1, 1))
        self.ball(k + [0.004, -0.058, -0.012], 0.0185, PEWTER, 0, bend, 11, 8)
        o = np.array(self.at(-0.045, -1.25, 0.062))
        for i in range(3):
            self.tube([o + [0.012 * i - 0.006, 0.058 * math.cos(a) - 0.004 * i, 0.050 * math.sin(a)] for a in np.linspace(0, 2 * math.pi, 15)], [0.0125] * 15, hx(ROPE) * (1 - 0.06 * i), 0, "hips", 7, ends=(0, 0))

    def gown(self, low, over=False, trim=None):
        """Платье: шнурованный лиф, юбка складками; over - верхняя юбка распахнута на нижней, trim - кайма."""
        far = self.far
        n, m = (8, 3) if far else (36, 9)
        self.shell(low, 0.035, 0.014, self.fat, WHITE, 7, drape, n, m, 0.24 if over else 0.26, lining=not far, fold=0.0 if far or over else 0.16)
        if over:
            self.shell(low + 0.02, 0.045, 0.050 if far else 0.034, self.fat, WHITE, 6, drape, 6 if far else 23, m, 0.32, arc=math.pi - 0.62, back=True)
            for s in (-1, 1):
                self.tube([self.at(y, s * 0.64, 0.038 + max(0.0, -0.02 - y) * 0.12) for y in np.linspace(0.03, low + 0.02, 4 if far else 9)], [0.013] * (4 if far else 9), trim if trim is not None else [0.86] * 3, 0 if trim is not None else 6, drape, 3 if far else 8, flat=0.8, ends=(0, 0) if far else (1, 1))
        self.shell(-0.02, 0.375, 0.017, self.fat, WHITE, 6, bend, 8 if far else 24, 2 if far else 8)
        if far:
            return
        if over:
            self.shell(0.0, 0.36, 0.024, self.fat, LINEN if trim is None else 0xF6F0E2, 0, bend, 11, 7, arc=0.40)
            for i in range(4):
                y = 0.30 - i * 0.075
                self.tube([self.at(y, a, 0.036) for a in (-0.26, -0.08, 0.08, 0.26)], [0.006, 0.014, 0.014, 0.006], trim if trim is not None else REDCLOTH, 0, bend, 8, fine=1, flat=0.7, ends=(1, 1))
        else:
            for i in range(5):  # шнуровка
                y = 0.32 - i * 0.060
                for s in (-1, 1):
                    self.tube([self.at(y, -s * 0.13, 0.024), self.at(y - 0.030, 0, 0.026), self.at(y - 0.060, s * 0.13, 0.024)], [0.006] * 3, 0xF1E3C6, 0, bend, 6, ends=(1, 1))

    def fichu(self, col=LINEN):
        """Косынка на плечах, концы сходятся на груди."""
        far, c = self.far, hx(col)
        for s in (-1, 1):
            self.tube([self.at(y, s * a, g) for y, a, g in ((0.450, math.pi, 0.010), (0.450, 2.2, 0.016), (0.440, 1.45, 0.018), (0.40, 0.85, 0.028), (0.32, 0.34, 0.034), (0.26, 0.05, 0.036))], [0.036, 0.040, 0.042, 0.040, 0.032, 0.014], c * (1.0 if s > 0 else 0.97), 0, bend, 3 if far else 11, fine=0 if far else 2, flat=0.55, ends=(0, 0) if far else (1, 1))

    def smock(self, col=LINEN):
        """Женский передник на поясе."""
        far = self.far
        self.shell(-0.36, 0.050, 0.052 if far else 0.036, self.fat, col, 0, drape, 5 if far else 14, 3 if far else 9, 0.27, arc=1.05)
        if not far:
            self.tube([self.at(0.040, a, 0.030) for a in np.linspace(0, 2 * math.pi, 25)], [0.013] * 25, hx(col) * 0.92, 0, "hips", 8, ends=(0, 0))

    def horn(self, side=1):
        """Пороховой рог на ремне через плечо."""
        if self.far:
            return
        pts = [self.at(y, a * side, 0.042) for y, a in ((0.05, 1.00), (0.15, 0.55), (0.25, 0.0), (0.34, -0.50), (0.41, -0.95), (0.44, -1.6), (0.37, -2.4), (0.22, -2.9), (0.09, -3.4), (0.05, -4.2), (0.05, -5.28))]
        self.tube(pts, [0.017] * 11, 0x6B4630, 0, bend, 8, fine=2, flat=0.4, ends=(0, 0), up=[0, 1, 0])
        o = np.array(self.at(0.030, 1.15 * side, 0.062))
        self.tube([o + [0, 0.050, 0.040], o, o + [0.006 * side, -0.042, -0.050], o + [0.010 * side, -0.030, -0.110]], [0.036, 0.034, 0.024, 0.010], 0xE8D9B4, 0, "hips", 11, fine=2, ends=(1, 1))
        self.ball(o + [0, 0.054, 0.046], [0.034, 0.020, 0.030], 0x6B4630, 0, "hips", 11, 7)

    # --- шляпы

    def coif(self):
        """Женский чепец: пышный верх и сборка вокруг лица."""
        c, far = HEAD, self.far
        self.ball(c + [0, 0.105, 0.018], [0.246, 0.156, 0.238], WHITE, 6, "head", 8 if far else 26, 3 if far else 9, np.array([[1, 0, 0], [0, 0.955, -0.296], [0, 0.296, 0.955]]), cut=-0.28)
        n = 8 if far else 27
        ring = [c + [math.sin(a) * 0.246, 0.140 - 0.115 * (0.5 + 0.5 * math.cos(a)), 0.014 + math.cos(a) * 0.232] for a in np.linspace(0, 2 * math.pi, n)]
        self.tube(ring, [0.026] * n if far else [0.021 + 0.011 * (i % 2) for i in range(n)], [0.96] * 3, 6, "head", 3 if far else 8, fine=0 if far else 1, ends=(0, 0))
        if not far:
            self.tube([p + [0, 0.030, 0.004] for p in ring], [0.012] * n, 0x8FA6BE, 0, "head", 7, ends=(0, 0))

    def wig(self):
        """Пудреный парик: валики над ушами, косица с чёрным бантом."""
        c, far, w = HEAD, self.far, hx(0xEFEBE2)
        rows = []
        su, m = (8, 3) if far else (20, 6)
        ph = np.arange(su) * 2 * np.pi / su
        front = ss(0.35, 0.85, np.sin(ph))
        for i in range(m + 1):
            g = i / m
            side = math.sin(min(g * 1.6, 1) * math.pi / 2)
            y = 0.222 + (-0.150 * (1 - front) + 0.150 * front - 0.222) * g
            rows.append(on(np.stack([np.cos(ph) * side * 0.2 + 1e-4, y, -np.sin(ph) * side * 0.2], 1)) * 1.055 + c)
        self.grid(rows, w * 0.94, 0, "head")
        for s in (-1, 1):
            for i in range(1 if far else 3):
                y = 0.010 - i * 0.062
                self.tube([c + [s * 0.222, y, -0.085], c + [s * 0.240, y - 0.004, 0.0], c + [s * 0.205, y - 0.006, 0.110]], [0.036 if not far else 0.070] * 3, self.vary(w, 0.03), 0, "head", 4 if far else 11, fine=0 if far else 2, ends=(0, 0) if far else (1, 1))
                if not far:
                    self.ball(c + [s * 0.223, y, -0.112], [0.020, 0.020, 0.010], w * 0.78, 0, "head", 9, 5)
        if far:
            return
        for i in range(11):
            a = -1.15 + 2.3 * i / 10
            d = np.array([math.sin(a) * 0.2, 0, math.cos(a) * 0.2])
            self.tube([c + on(d + [0, 0.17, 0]) * 1.05, c + on(d + [0, 0.04, 0]) * 1.09, c + on(d * [0.8, 1, 1] + [0, -0.09, 0]) * 1.08, c + [math.sin(a) * 0.05, -0.150, 0.205]], [0.022, 0.034, 0.030, 0.014], self.vary(w, 0.04), 0, "head", 8, fine=1, flat=0.7, ends=(1, 1))
        for i in range(9):  # валик надо лбом
            x = -0.150 + 0.0375 * i
            self.tube([c + face(x, 0.128, 0.006), c + face(x * 0.96, 0.172, 0.022), c + on([x, 0.215, -0.05]) * 1.06], [0.016, 0.028, 0.020], self.vary(w, 0.04), 0, "head", 8, fine=1, ends=(1, 1))
        k = c + [0, -0.155, 0.215]
        self.tube([k, k + [0, -0.10, 0.030], k + [0, -0.215, 0.012]], [0.032, 0.036, 0.012], w * 0.95, 0, "head", 10, fine=2, ends=(1, 1))
        self.bow(k, BLACK)

    def bow(self, k, col):
        for s in (-1, 1):
            self.tube([k, k + [s * 0.045, 0.024, 0.014], k + [s * 0.052, -0.016, 0.016], k + [s * 0.006, -0.004, 0.006]], [0.010, 0.019, 0.017, 0.010], col, 0, "head", 8, fine=1, flat=0.6, ends=(0, 0))
            self.tube([k, k + [s * 0.018, -0.045, 0.024], k + [s * 0.030, -0.085, 0.020]], [0.009, 0.015, 0.011], col, 0, "head", 8, fine=1, flat=0.5, ends=(1, 1))
        self.ball(k + [0, 0, 0.012], 0.020, col, 0, "head", 10, 7)

    def hair(self, woman, hat=False):
        """Издали волосы - шапочка чуть больше головы: у затылка кожа сквозь них не проглядывает."""
        if not self.far:
            return super().hair(woman, hat)
        m, su = 4, 8
        ph = np.arange(su) * 2 * np.pi / su
        front = ss(0.35, 0.85, np.sin(ph))
        rows = []
        for i in range(m + 1):
            g = i / m
            top = 0.15 if hat else 0.215
            y = top + ((-0.15 if woman else -0.09) * (1 - front) + (0.13 if hat else 0.14) * front - top) * g
            side = math.sin(min(g * 1.6, 1) * math.pi / 2) if not hat else 1.0
            rows.append(on(np.stack([np.cos(ph) * side * 0.2 + 1e-4, y, -np.sin(ph) * side * 0.2], 1)) * (1.03 + 0.08 * (1 - front) * math.sin(0.4 + g * 2.3))[:, None] + HEAD)
        self.grid(rows, [0.93] * 3, 9, "head")

    def queue(self):
        """Волосы собраны на затылке в косицу, как носили моряки и горожане."""
        if self.far:
            self.ball(HEAD + [0, -0.080, 0.190], [0.150, 0.080, 0.050], [0.9] * 3, 9, "head", 6, 3)
            return
        c = HEAD
        for i in range(11):
            a = -1.25 + 2.5 * i / 10
            d = np.array([math.sin(a) * 0.2, 0, math.cos(a) * 0.2])
            self.tube([c + on(d + [0, 0.02, 0]) * 1.045, c + on(d * [0.9, 1, 1] + [0, -0.06, 0]) * 1.065, c + [math.sin(a) * 0.045, -0.140, 0.200]], [0.028, 0.032, 0.014], self.vary([0.92] * 3, 0.10), 9, "head", 8, fine=1, flat=0.7, ends=(1, 1))
        k = c + [0, -0.145, 0.208]
        self.tube([k, k + [0, -0.090, 0.026], k + [0, -0.190, 0.006]], [0.028, 0.031, 0.009], [0.92] * 3, 9, "head", 10, fine=2, ends=(1, 1))
        self.bow(k, BLACK)

    def cap(self, tail=0.05, pom=False):
        """Вязаная шапка с отворотом; tail - насколько свисает верх."""
        o, far = HEAD + [0, 0.122, 0.010], self.far
        n, m = (8, 3) if far else (30, 9)
        th = np.arange(n) * 2 * np.pi / n
        rows = []
        for i in range(m + 1):
            g = i / m
            r = math.cos(g * math.pi / 2) ** 0.75 if i < m else 0.0
            lean = g ** 1.6
            rows.append(np.stack([np.cos(th) * 0.225 * r + tail * lean, np.full(n, 0.02 + 0.150 * math.sin(g * math.pi / 2) - tail * 0.25 * lean ** 2), -np.sin(th) * 0.213 * r + 0.030 * lean], 1) + o)
        self.grid(rows[::-1], WHITE, 6, "head", ribs=0 if far else 34)
        if far:
            self.lathe(o, [[0.215, -0.030], [0.243, -0.005], [0.226, 0.036]], [0.90] * 3, 6, "head", n)
        else:
            self.lathe(o, [[0.205, -0.034], [0.232, -0.034], [0.247, -0.020], [0.250, 0.004], [0.245, 0.026], [0.230, 0.038], [0.210, 0.036]], [0.92] * 3, 6, "head", n)
        if pom:
            e = rows[-1][0]
            self.tube([o + [tail * 0.4, 0.110, 0.012], e + [0.055, -0.030, 0.012], e + [0.090, -0.115, 0.020], e + [0.088, -0.165, 0.018]], [0.105, 0.078, 0.048, 0.030], WHITE, 6, "head", 5 if far else 16, fine=0 if far else 2, ribs=0 if far else 16, ends=(0, 0) if far else (0, 2))
            if not far:
                self.ball(e + [0.088, -0.190, 0.018], 0.036, [0.86] * 3, 6, "head", 14, 9)

    def brim(self, wide, crown, top, ribbon, tails=False, cockade=None):
        """Круглая шляпа: плоская тулья, жёсткие поля, лента."""
        far = self.far
        a = -0.06
        R = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
        o = HEAD + [0, 0.140, 0.010]
        if far:
            self.lathe(o, [[0.215, -0.012], [wide, -0.004], [0.232, 0.010], [top, crown], [0.0, crown + 0.006]], WHITE, 6, "head", 9, R=R)
            self.lathe(o, [[0.240, 0.006], [0.236, 0.055]], ribbon, 0, "head", 9, R=R)
            return
        self.lathe(o, [[0.212, -0.014], [0.30, -0.014], [wide - 0.010, -0.004], [wide, 0.004], [wide - 0.010, 0.012], [0.30, 0.004], [0.240, 0.006], [0.229, 0.016], [0.222, 0.060], [(0.222 + top) / 2, crown * 0.7], [top, crown - 0.014], [top - 0.014, crown], [top * 0.5, crown + 0.004], [0.0, crown + 0.005]], WHITE, 6, "head", 32, R=R)
        self.lathe(o, [[0.224, 0.008], [0.238, 0.014], [0.236, 0.048], [0.224, 0.054]], ribbon, 0, "head", 32, R=R)
        if tails:
            k = o + R @ np.array([0.150, 0.030, 0.186])
            for s in (-1, 1):
                self.tube([k, k + [s * 0.022 + 0.014, -0.055, 0.045], k + [s * 0.040 + 0.020, -0.150, 0.040]], [0.013, 0.022, 0.016], ribbon, 0, "head", 8, fine=2, flat=0.4, ends=(1, 1))
            self.ball(k, [0.024, 0.020, 0.020], ribbon, 0, "head", 10, 7)
        if cockade is not None:
            k = o + R @ np.array([-0.205, 0.062, -0.110])
            self.ball(k, [0.020, 0.036, 0.036], cockade, 0, "head", 12, 8)
            self.ball(k + [-0.014, 0, -0.008], [0.010, 0.016, 0.016], 0xF0C95A, 0, "head", 10, 7)

    def fur(self):
        """Меховая шапка: суконный верх и лохматый околыш."""
        c, far = HEAD, self.far
        self.ball(c + [0, 0.130, 0.008], [0.222, 0.125, 0.210], [0.80] * 3, 6, "head", 8 if far else 26, 3 if far else 8, cut=-0.10)
        if far:
            self.lathe(c + [0, 0.128, 0.008], [[0.205, -0.030], [0.262, 0.006], [0.215, 0.050]], WHITE, 6, "head", 8)
            return
        n = 15
        for ring in range(2):
            for i in range(n):
                a = 2 * math.pi * (i + ring * 0.5) / n
                p = c + [math.cos(a) * 0.232, 0.110 + ring * 0.036, 0.008 + math.sin(a) * 0.220]
                self.ball(p, [0.050, 0.040, 0.048], self.vary([0.95] * 3, 0.07), 6, "head", 8, 5)


# --- наряды: каким цветом красится верх, низ и шляпа - в dress.gd


def sailor(f):
    """Простой матрос: полосатая рубаха, жилет, широкие штаны, платок."""
    f.torso(CREAM, 10, 24)
    f.sleeve(CREAM, 10, ribs=12)
    f.trousers("slops")
    f.hipwear(WHITE, 7)
    f.jacket(-0.03, gap=0.70, buttons=PEWTER, row=4, collar=False, flare=0.06)
    f.belt(ROPE, ROPE, 0.030)
    f.scarf(REDCLOTH)


def british(f):
    """Британский флот: синяя куртка с белым кантом, белый камзол, полосатые штаны, чёрный платок."""
    f.torso(LINEN, 0)
    f.trousers("long", kind=12, shoe=BLACK, buckle=PEWTER)
    f.hipwear(WHITE, 12, ribs=26)
    f.vest(LINEN, buttons=GOLD)
    f.jacket(-0.075, gap=0.40, buttons=GOLD, row=6, edge=LINEN)
    f.sleeve(WHITE, 6, cuff=[0.88] * 3, ck=6, wide=0.006, buttons=GOLD)
    f.scarf(BLACK)


def french(f):
    """Французский: синяя куртка, красный камзол, белые широкие штаны."""
    f.torso(LINEN, 0)
    f.trousers("slops", shoe=0x3A2A24)
    f.hipwear(WHITE, 7)
    f.vest(REDCLOTH, buttons=GOLD)
    f.jacket(-0.085, gap=0.62, buttons=GOLD, row=5)
    f.sleeve(WHITE, 6, cuff=REDCLOTH, wide=0.008, buttons=GOLD)
    f.belt(0x3A2A24, GOLD, 0.030)
    f.scarf(LINEN)


def dutch(f):
    """Голландский: бурая куртка на оловянных пуговицах, штаны мешком, чулки."""
    f.torso(LINEN, 0)
    f.trousers("bag", stock=0x8A8F98, shoe=0x3A2A24, buckle=PEWTER)
    f.hipwear(WHITE, 7)
    f.jacket(-0.03, gap=0.10, buttons=PEWTER, row=8, both=False, flare=0.10)
    f.sleeve(WHITE, 6)
    f.belt(0x3A2A24, PEWTER, 0.036)
    f.scarf(0xB9502F, 0.8)


def spanish(f):
    """Испанский: синяя куртка с красными отворотами, красный кушак, белые штаны."""
    f.torso(LINEN, 0)
    f.trousers("long", shoe=0x3A2A24)
    f.hipwear(WHITE, 7)
    f.vest(LINEN, buttons=PEWTER)
    f.jacket(0.02, gap=0.46, buttons=GOLD, row=4, lapel=REDCLOTH, flare=0.05)
    f.sleeve(WHITE, 6, cuff=REDCLOTH, wide=0.006, buttons=GOLD)
    f.sash(REDCLOTH)
    f.scarf(BLACK, 0.8)


def marine(f):
    """Морская пехота: красный кафтан с белыми отворотами, белые ремни, чёрные гетры."""
    f.torso(LINEN, 0)
    f.trousers("gaiter", shoe=BLACK)
    f.hipwear(WHITE, 7)
    f.vest(LINEN, buttons=PEWTER)
    f.jacket(-0.27, gap=0.44, buttons=PEWTER, row=6, lapel=LINEN, edge=LINEN, flare=0.20, tails=True)
    f.sleeve(WHITE, 6, cuff=LINEN, wide=0.014, buttons=PEWTER)
    f.cross()
    f.neckcloth(BLACK, lace=False)


def officer(f):
    """Офицер: синий кафтан с золотым галуном, белый камзол, белые кюлоты и чулки."""
    f.torso(LINEN, 0)
    f.trousers("knee", shoe=BLACK, buckle=GOLD)
    f.hipwear(WHITE, 7)
    f.vest(0xF6F0E2, low=-0.12)
    f.jacket(-0.31, gap=0.50, buttons=GOLD, row=6, lapel=0xF6F0E2, edge=GOLD, flare=0.22, tails=True)
    f.sleeve(WHITE, 6, cuff=0xF6F0E2, wide=0.020, buttons=GOLD)
    f.neckcloth(0xFBF7EC)
    if f.far:
        return
    for s, q in SIDES:  # галун по обшлагу
        e, k = np.array([s * 0.268, HIP - 0.012, -0.030]), np.array([s * 0.246, HIP + 0.170, 0.012])
        t = (e - k) / np.linalg.norm(e - k)
        f.tube([e - t * 0.086, e - t * 0.070], [0.092, 0.093], GOLD, 0, "arm" + q, 16, ends=(1, 1))


def bosun(f):
    """Боцман: куртка с отворотами, красный камзол, дудка на шнуре, линёк."""
    f.torso(LINEN, 0)
    f.trousers("long", shoe=BLACK, buckle=PEWTER)
    f.hipwear(WHITE, 7)
    f.vest(REDCLOTH, buttons=GOLD)
    f.jacket(-0.13, gap=0.52, buttons=GOLD, row=6, lapel=[0.80] * 3, lk=6, flare=0.16)
    f.sleeve(WHITE, 6, cuff=[0.80] * 3, ck=6, wide=0.012, buttons=GOLD)
    f.belt(BLACK, GOLD, 0.032)
    f.scarf(BLACK, 0.7)
    f.pipe()


def cook(f):
    """Кок: рукава закатаны, белый передник с карманом."""
    f.torso(WHITE, 6, 38)
    f.sleeve(WHITE, 6, rolled=True, ribs=16)
    f.trousers("slops", kind=12)
    f.hipwear(WHITE, 12, ribs=26)
    f.apron()
    f.scarf(REDCLOTH, 0.7)


def corsair(f):
    """Корсар: рубаха с закатанными рукавами, жилет, кушак, ремень через плечо, ботфорты."""
    f.torso(LINEN, 0)
    f.sleeve(LINEN, 0, rolled=True)
    f.trousers("boots", kind=12, shoe=0x5A3A28)
    f.hipwear(WHITE, 12, ribs=26)
    f.jacket(-0.04, gap=0.62, buttons=GOLD, row=4, flare=0.10, collar=False, edge=GOLD)
    f.sash(0xB9502F, -1)
    if f.far:
        return
    pts = [f.at(y, a, 0.042) for y, a in ((0.05, -1.00), (0.15, -0.55), (0.25, 0.0), (0.34, 0.50), (0.41, 0.95), (0.44, 1.6), (0.37, 2.4), (0.22, 2.9), (0.09, 3.4), (0.05, 4.2), (0.05, 5.28))]
    f.tube(pts, [0.024] * 11, 0x6B4630, 0, bend, 9, fine=2, flat=0.36, ends=(0, 0), up=[0, 1, 0])
    f.ball(f.at(0.25, 0.0, 0.056), [0.030, 0.026, 0.011], GOLD, 0, bend, 12, 7)
    g = [[math.sin(a) * 0.105, HIP + 0.440 - 0.060 * max(0.0, math.cos(a)) ** 2, -math.cos(a) * 0.100 - 0.045 * max(0.0, math.cos(a))] for a in np.linspace(0, 2 * math.pi, 25)]
    f.tube(g, [0.0075] * 25, GOLD, 0, "chest", 7, ends=(0, 0))


def gunner(f):
    """Пушкарь: полосатая рубаха с закатанными рукавами, жилет, пороховой рог."""
    f.torso(CREAM, 10, 24)
    f.sleeve(CREAM, 10, rolled=True, ribs=12)
    f.trousers("slops", shoe=0x3A2A24)
    f.hipwear(WHITE, 7)
    f.jacket(-0.03, gap=0.55, buttons=GOLD, row=5, collar=False, flare=0.06)
    f.belt(BLACK, GOLD, 0.032)
    f.scarf(0xB9502F, 0.7)
    f.horn()


def peasant(f):
    """Крестьянин: холщовая рубаха, жилет, штаны под колено, чулки, деревянные башмаки."""
    f.torso(LINEN, 0)
    f.sleeve(LINEN, 0)
    f.trousers("knee", stock=0xB4B0A8, shoe=0xC49A62)
    f.hipwear(WHITE, 7)
    f.jacket(-0.06, gap=0.24, buttons=0x7A5A3A, row=6, collar=False, flare=0.10)
    f.belt(BELT, PEWTER, 0.032)
    f.scarf(0xD9C08A, 0.6)


def craft(f):
    """Мастеровой: рубаха с закатанными рукавами, кожаный фартук, чулки."""
    f.torso(WHITE, 6, 38)
    f.sleeve(WHITE, 6, rolled=True, ribs=16)
    f.trousers("knee", stock=0x85827D, shoe=0x4B3328, buckle=PEWTER)
    f.hipwear(WHITE, 7)
    f.apron(0x8A5A38)
    f.scarf(LINEN, 0.5)


def hunter(f):
    """Охотник и лесник: суконная куртка до бёдер, ремень, рог, кожаные гетры."""
    f.torso(LINEN, 0)
    f.trousers("gaiter", shoe=0x4B3328, spats=0x7A5538)
    f.hipwear(WHITE, 7)
    f.jacket(-0.17, gap=0.16, buttons=0xC9A668, row=6, both=False, flare=0.18, lapel=None)
    f.sleeve(WHITE, 6, cuff=0x7A5538, wide=0.010)
    f.belt(BELT, GOLD, 0.040)
    f.horn(-1)
    f.scarf(LINEN, 0.6)


def coat(f):
    """Горожанин, купец, лекарь: кафтан до колен, камзол, кюлоты, чулки и башмаки с пряжками."""
    f.torso(LINEN, 0)
    f.trousers("knee", shoe=BLACK, buckle=PEWTER)
    f.hipwear(WHITE, 7)
    f.vest(0xD9C49A, low=-0.13, buttons=PEWTER)
    f.jacket(-0.30, gap=0.54, buttons=PEWTER, row=7, flare=0.22, tails=True)
    f.sleeve(WHITE, 6, cuff=[0.84] * 3, ck=6, wide=0.020, buttons=PEWTER)
    f.neckcloth(0xFBF7EC)


def governor(f):
    """Губернатор и староста: бархатный кафтан в широком золотом шитье, шёлковый камзол, кружево на вороте и манжетах."""
    f.torso(LINEN, 0)
    f.trousers("knee", stock=0xFBF7EC, shoe=BLACK, buckle=GOLD)
    f.hipwear(WHITE, 7)
    f.vest(0xF6EBCF, low=-0.14)
    f.jacket(-0.32, gap=0.56, buttons=GOLD, row=7, edge=GOLD, flare=0.24, tails=True)
    f.sleeve(WHITE, 6, cuff=GOLD, wide=0.022, buttons=0xFBF7EC)
    f.neckcloth(0xFBF7EC)
    if f.far:
        return
    for s in (-1, 1):
        f.tube([f.at(y, s * 0.74, 0.034) for y in np.linspace(0.42, -0.30, 11)], [0.0075] * 11, GOLD, 0, skirt, 7, ends=(1, 1))
        for i in range(9):  # завитки шитья
            f.ball(f.at(0.40 - i * 0.084, s * 0.70, 0.036), [0.013, 0.020, 0.008], 0xF0C95A, 0, skirt, 8, 5)
        f.tube([f.at(-0.06, s * a, 0.046) for a in (0.95, 1.2, 1.5, 1.75)], [0.012] * 4, GOLD, 0, skirt, 8, fine=1, ends=(1, 1))
    for s, q in SIDES:  # кружево из-под обшлага
        e, k = np.array([s * 0.268, HIP - 0.012, -0.030]), np.array([s * 0.246, HIP + 0.170, 0.012])
        t = (e - k) / np.linalg.norm(e - k)
        f.tube([e - t * 0.004, e + t * 0.018], [0.082, 0.094], 0xFBF7EC, 0, "arm" + q, 16, ends=(1, 1))


def priest(f):
    """Священник: чёрная сутана на пуговицах, белые язычки ворота."""
    f.torso(WHITE, 6)
    f.trousers("knee", 0x3A373C, 0, stock=0x2B2A2E, shoe=BLACK)
    n, m = (8, 3) if f.far else (30, 10)
    f.shell(-0.50, 0.40, 0.020, f.fat, WHITE, 6, lambda V: {**{k: v * ss(-0.10, 0.02, V[:, 1] - HIP) for k, v in bend(V).items()}, "legL": (1 - ss(-0.10, 0.02, V[:, 1] - HIP)) * (0.5 - 0.5 * np.clip(V[:, 0] / 0.20, -1, 1)), "legR": (1 - ss(-0.10, 0.02, V[:, 1] - HIP)) * (0.5 + 0.5 * np.clip(V[:, 0] / 0.20, -1, 1))}, n, m, 0.16, lining=not f.far, fold=0.0 if f.far else 0.10)
    f.sleeve(WHITE, 6, cuff=[0.80] * 3, ck=6, wide=0.004)
    f.sash(0x3A373C, -1)
    f.neckcloth(0xFBF7EC, lace=False)
    if f.far:
        return
    for s in (-1, 1):
        f.tube([f.at(0.43, s * 0.10, 0.030), f.at(0.36, s * 0.13, 0.036), f.at(0.29, s * 0.15, 0.036)], [0.014, 0.022, 0.024], 0xFBF7EC, 0, bend, 9, fine=1, flat=0.35, ends=(1, 1))
    for i in range(9):
        y = 0.26 - i * 0.080
        f.ball(f.at(y, 0, 0.024 if y > -0.02 else 0.024 - max(0.0, -0.02 - y) * 0.04), 0.0115, 0x5A565E, 0, drape if y < 0 else bend, 8, 5)


def maid(f):
    """Крестьянка: белая сорочка, шнурованный лиф, юбка, передник, косынка, деревянные башмаки."""
    f.torso(LINEN, 0)
    f.sleeve(LINEN, 0, rolled=True)
    f.trousers("knee", LINEN, 0, stock=0xB4B0A8, shoe=0xC49A62)
    f.gown(-0.44)
    f.smock()
    f.fichu()


def gown(f):
    """Горожанка: платье с распашной юбкой, вставка на груди с бантиками, кружевные манжеты."""
    f.torso(LINEN, 0)
    f.sleeve(WHITE, 6, cuff=0xFBF7EC, wide=0.016)
    f.trousers("knee", LINEN, 0, shoe=BLACK, buckle=PEWTER)
    f.gown(-0.50, over=True)
    f.fichu(0xFBF7EC)


def lady(f):
    """Знатная дама и старостиха: то же платье в золотой кайме."""
    f.torso(LINEN, 0)
    f.sleeve(WHITE, 6, cuff=0xFBF7EC, wide=0.020)
    f.trousers("knee", LINEN, 0, shoe=BLACK, buckle=GOLD)
    f.gown(-0.52, over=True, trim=GOLD)
    f.fichu(0xFBF7EC)
    if not f.far:
        f.tube([[math.sin(a) * 0.090, HIP + 0.470, -math.cos(a) * 0.086] for a in np.linspace(0, 2 * math.pi, 21)], [0.010] * 21, GOLD, 0, "chest", 7, ends=(0, 0))


SEX = {**{k: "m" for k in ("coat", "governor", "priest", "hunter")}, **{k: "w" for k in ("maid", "gown", "lady")}}
SETS = {"sailor": sailor, "british": british, "french": french, "dutch": dutch, "spanish": spanish, "marine": marine, "officer": officer, "bosun": bosun, "cook": cook, "corsair": corsair, "gunner": gunner, "peasant": peasant, "craft": craft, "hunter": hunter, "coat": coat, "governor": governor, "priest": priest, "maid": maid, "gown": gown, "lady": lady}
HATS = {
    "cap": lambda f: f.cap(),
    "stocking": lambda f: f.cap(0.13, True),
    "tar": lambda f: f.brim(0.315, 0.105, 0.212, 0x4A3A34),
    "round": lambda f: f.brim(0.345, 0.150, 0.205, 0xEFE8DA, tails=True),
    "cockade": lambda f: f.brim(0.355, 0.140, 0.205, 0x4A3A34, cockade=REDCLOTH),
    "fur": lambda f: f.fur(),
    "laced": lambda f: f.tricorn(),
    "white": lambda f: f.tricorn(),
    "plain": lambda f: f.tricorn(),
    "bandana": lambda f: f.bandana(),
    "straw": lambda f: f.straw(),
    "coif": lambda f: f.coif(),
    "hood": lambda f: f.brim(0.375, 0.095, 0.200, 0x3A373C),
}
FACES = ("man0", "man1", "man2", "woman0", "woman1", "smith", "sailor", "boy", "girl")


def piece(f, tag, data):
    """Одна часть из целого человека."""
    V, N, C, K, F, W, J = data
    F = F[f.T[F[:, 0]] == tag]
    if f.far and tag == "body":
        # Издали выкидываем то, что спрятано под кафтаном. Руки не в счёт: они отходят от боков.
        arm = W[:, [i for i, b in enumerate(f.bones) if b[:3] in ("arm", "for", "han")]].sum(1) > 0.01
        torso = ~arm[F].any(1)
        gone = np.zeros(len(F), bool)
        gone[torso] = buried(V, F[torso])
        F = F[~gone]
    used, inv = np.unique(F, return_inverse=True)
    # Числа округлены до долей, которых не видно: пакет сжимается вдвое лучше.
    q = lambda x, k: np.round(x * k) / k
    return q(V[used] * S, 8192), q(N[used], 256), q(C[used], 256), q(K[used], 64), inv.reshape(-1, 3), q(W[used], 256), J * S


def whole(cloth, sex, face, hat, hair, far, seed=5, bury=False):
    """Человек целиком: тени в углах считаются по нему, а не по частям."""
    f = Hand(FAT[sex], far, seed)
    f.lace = {"white": 0xF1ECDD, "plain": 0x4A4648}.get(hat, GOLD)
    f.tag = "body"
    SETS[cloth](f)
    k = KINDS[face]
    f.tag = "face"
    f.head(k.get("woman", False), k.get("beard", 0) > 0, k.get("stache", False) or k.get("beard", 0) > 0, k.get("mood", 0.5), True, IRIS[k.get("iris", 0)], k.get("openm", False), k.get("stubble", False))
    if k.get("beard"):
        f.beard(k["beard"])
    f.tag = "hair"
    if hair == "crown":
        f.crown()
    elif hair == "wig":
        f.wig()
    else:
        f.hair(hair[0] in "wb", hair.endswith("hat"))
    if hair == "mhat":
        f.queue()
    elif hair == "braid":
        f.braid()
    if hat:
        f.tag = "t_" + hat
        HATS[hat](f)
    f.joint(hips=[0, HIP - 0.02, 0], spine=[0, HIP + 0.06, 0], chest=[0, HIP + 0.13, 0], head=[0, HIP + 0.50, 0])
    for s, q in SIDES:
        f.joint(**{"leg" + q: [s * 0.098, HIP - 0.03, 0], "shin" + q: [s * 0.10, 0.31, 0], "foot" + q: [s * 0.10, 0.08, 0], "arm" + q: [s * 0.165, HIP + 0.345, 0], "fore" + q: [s * 0.246, HIP + 0.170, 0.012], "hand" + q: [s * 0.272, HIP - 0.080, -0.045]})
    return f, f.build(shade=0.85, bury=("head",) if bury and not far else ())


def cane():
    """Трость старосты: в правой руке, до земли."""
    out = {}
    for far, z in ((False, ""), (True, "_far")):
        f = Hand(1.0, far, 5)
        f.tag = "x"
        o = np.array([0.290, 0, -0.075])
        n = 4 if far else 10
        f.tube([o + [0, 0.02, -0.045], o + [0, HIP - 0.02, 0]], [0.014, 0.018], 0x4A2E1E, 0, "armR", n, ends=(1, 1))
        f.ball(o + [0, HIP + 0.010, 0.002], [0.034, 0.030, 0.034], GOLD, 0, "armR", n, 3 if far else 8)
        f.joint(hips=[0, HIP - 0.02, 0])
        out["x_cane" + z] = piece(f, "x", f.build(shade=0.85))
    return out


def rigs(only=()):
    """Части: d_ наряд, f_ лицо, r_ волосы, t_ шляпа. only - какие наряды, без остального."""
    out = {}
    for far, z in ((False, ""), (True, "_far")):
        for name in only or SETS:
            for sex in SEX.get(name, "mw"):
                f, d = whole(name, sex, "man1" if sex == "m" else "woman0", "", "mhat", far)
                out[f"d_{name}_{sex}{z}"] = piece(f, "body", d)
        if only:
            continue
        for name in FACES:
            # Лицо берём из-под самых коротких волос: такое годится ко всяким.
            f, d = whole("sailor", "m", name, "", "crown" if name == "smith" else "m", far, bury=True)
            out[f"f_{name}{z}"] = piece(f, "face", d)
        for h in ("m", "w", "mhat", "what", "crown", "braid", "wig"):
            f, d = whole("sailor", "m", "smith" if h == "crown" else "man1", "", h, far, bury=True)
            out[f"r_{h}{z}"] = piece(f, "hair", d)
        for h in HATS:
            f, d = whole("sailor", "m", "man1", h, "mhat", far)
            out[f"t_{h}{z}"] = piece(f, "t_" + h, d)
    return out if only else {**out, **cane()}
