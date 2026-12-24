"""Люди и руки игрока в мягком стиле: голова-подушка, вязаные рукава, лепные пряди и борода завитками.

Двигает их person.gd: кости и суставы те же, что были у брусков, рост 1,74. Оси игры: x вправо, y вверх, лицом в -z.
Виды: 0 своя краска, 6 рубаха, 7 штаны или юбка, 8 кожа, 9 волосы (белое в вершине красится в игре), 10 матросская полоса;
UV.y - рубчик вязки. Формы, цвета и лица - из рендеров-образцов.
"""

import math

import numpy as np

from lib import Mesh, hx, ss
from soft import Body

RIG = ["hips", "spine", "chest", "head", "armL", "foreL", "handL", "armR", "foreR", "handR", "legL", "shinL", "footL", "legR", "shinR", "footR"]
PARENT = {"hips": "", "spine": "hips", "chest": "spine", "head": "chest", "armL": "chest", "foreL": "armL", "handL": "foreL", "armR": "chest", "foreR": "armR", "handR": "foreR", "legL": "hips", "shinL": "legL", "footL": "shinL", "legR": "hips", "shinR": "legR", "footR": "shinR"}
SKIN, WHITE, BOOT, BELT, GOLD, CREAM, STRAW, RED = 0xF4C6A0, 0xFFFFFF, 0x4B3328, 0x5A3C28, 0xE0B13E, 0xF3EAD8, 0xE4BD62, 0xC94F3A
WOOL, LINEN, LEATHER, STEEL = 0xE9D9B8, 0xE9DCC2, 0x7A4A30, 0x9AA3AD
IRIS = (0x4C7A8C, 0x6B4A2C, 0x5F8A4A)
S = 1.10  # рендер стиля чуть ниже ростом, чем житель игры
HIP = 0.64
SIDES = ((-1, "L"), (1, "R"))
# Туловище: высота над тазом, полуширина, полуглубина, вынос вперёд.
BODY = np.array([[-0.125, 0, 0, 0], [-0.105, 0.115, 0.095, 0], [-0.065, 0.178, 0.146, -0.005], [0.0, 0.200, 0.165, -0.012], [0.10, 0.208, 0.175, -0.020], [0.20, 0.200, 0.165, -0.014], [0.30, 0.186, 0.142, -0.004], [0.375, 0.160, 0.118, 0], [0.430, 0.105, 0.086, 0], [0.465, 0.066, 0.062, 0], [0.500, 0.058, 0.056, 0]])
HX, HY, HZ, HE = 0.205, 0.215, 0.190, 3.2
HEAD = np.array([0, HIP + 0.705, -0.005])  # середина головы


def cut(y, fat=1.0):
    a, b, c = (np.interp(y, BODY[:, 0], BODY[:, k]) for k in (1, 2, 3))
    w = 1 + (fat - 1) * np.clip(1 - abs(y - 0.08) / 0.40, 0, 1)
    return a * w, b * w, c * w


def on(d):
    """Точка на подушке головы по направлению."""
    d = np.asarray(d, float) + [0, 0, 1e-5]
    d = d / np.linalg.norm(d, axis=-1, keepdims=True)
    r = (np.abs(d[..., 0]) / HX) ** HE + (np.abs(d[..., 1]) / HY) ** HE + (np.abs(d[..., 2]) / HZ) ** HE
    return d * (r ** (-1 / HE))[..., None]


def face(x, y, out=0.0):
    """Точка лица прямо перед (x, y), на out выступающая вперёд."""
    q = max(0.0, 1 - (abs(x) / HX) ** HE - (abs(y) / HY) ** HE)
    return np.array([x, y, -HZ * q ** (1 / HE) - out])


class Man(Body):
    def __init__(self, far=False, seed=1):
        super().__init__(RIG, seed)
        self.far = far

    def shell(self, y0, y1, grow, fat, col, kind, bone, n=14, steps=4, flare=0.0, arc=None, back=False, ribs=0, tuck=0.009, lining=False, fold=0.0):
        """Оболочка по туловищу: пояс, штаны, юбка (flare), нагрудник (arc - полуугол спереди)."""
        rows = []
        ys = np.linspace(y1, y0, steps + 1)
        if not self.far and steps > 3:
            # У кромок кольца чаще: край мягкий, скруглённый.
            ys = np.concatenate([[y1], [y1 - 0.007], np.linspace(y1, y0, steps - 1)[1:-1], [y0 + 0.007], [y0]])
        for i, y in enumerate(ys):
            a, b, c = cut(max(y, -0.02) if flare else y, fat)
            down = max(0.0, -0.02 - y)
            e = tuck if i in (0, steps) else 0.0
            g = grow + down * flare
            if arc is None:
                th = np.arange(n) * 2 * np.pi / n
                w = 1 + fold * down * (0.5 + 0.5 * np.cos(th * 9)) * 1.6
                x, z = (a + g - e) * w, (b + g - e) * w
            elif self.far:
                th = np.linspace(-arc, arc, n) + (np.pi if back else 0)
                x, z = a + g - e, b + g - e
            else:
                # Лист с толщиной: наружная сторона, загнутая кромка и изнанка одним кольцом.
                t = np.concatenate([np.linspace(0, 1, n), np.linspace(1, 0, n)])
                th = arc * (2 * t - 1) + (np.pi if back else 0)
                ed = 0.009 * ss(0.86, 1.0, np.abs(2 * t - 1))
                r = g + np.where(np.arange(2 * n) < n, 1, -1) * (0.009 - min(e, 0.009) - ed)
                x, z = a + r, b + r
            rows.append(np.stack([-np.sin(th) * x, np.full(len(th), HIP + y), -np.cos(th) * z + c], 1))
        if lining:
            # Подол закрыт изнутри: у сидящей юбка смотрит вперёд, и в неё видно насквозь.
            mid = rows[-1].mean(0)
            self.grid([rows[-1], np.tile(mid + [0, 0.03, 0], (n, 1))], np.array([0.80, 0.76, 0.80]) * (hx(col) if isinstance(col, int) else np.asarray(col, float)), kind, bone)
        return self.grid(rows, col, kind, bone, close=arc is None or not self.far, ribs=ribs)

    def legs(self, fat, kind, col, boots=BOOT, tall=False):
        n = 4 if self.far else 14
        for s, q in SIDES:
            b = "leg" + q
            x = s * 0.098 * (0.5 + fat / 2)
            a, k, e = np.array([x, HIP - 0.015, -0.006]), np.array([x + s * 0.008, HIP - 0.285, -0.004]), np.array([x + s * 0.010, 0.10, 0])
            if self.far:
                self.tube([a, k, e], [0.112 * fat, 0.095, 0.090], col, kind, b, n, ends=(0, 0))
            else:
                self.tube([a, (a + k) / 2, k, e], [0.116 * fat, 0.107 * (0.4 + 0.6 * fat), 0.093, 0.091], col, kind, b, n, fine=1, ends=(1, 0))
                if tall:
                    self.tube([e + [0, 0.18, 0], e + [0, 0.10, 0], e + [0, -0.02, 0]], [0.106, 0.099, 0.094], boots, 0, b, n, ends=(1, 0))
                    self.tube([e + [0, 0.185, 0], e + [0, 0.155, 0]], [0.113, 0.111], np.clip(hx(boots) * 1.25, 0, 1), 0, b, n, ends=(1, 1))
                else:
                    self.tube([e + [0, 0.045, 0], e + [0, -0.02, 0]], [0.099, 0.092], boots, 0, b, n, ends=(1, 0))
            toe = np.array([s * 0.05, 0, -1.0])
            toe /= np.linalg.norm(toe)
            R = np.stack([np.cross(toe, [0, 1.0, 0]), [0, 1.0, 0], -toe], 1)
            self.ball([x + s * 0.012, 0.070, -0.050], [0.084, 0.070, 0.138], boots, 0, b, 5 if self.far else 16, 3 if self.far else 10, R)

    def arms(self, col, kind, cuff, ribs=0, bare=False):
        """Руки висят чуть согнутыми, ладонь внутрь - в ней держат инструмент."""
        for s, q in SIDES:
            b = "arm" + q
            a, k, e = np.array([s * 0.146, HIP + 0.352, 0]), np.array([s * 0.246, HIP + 0.170, 0.012]), np.array([s * 0.268, HIP - 0.012, -0.030])
            t = (e - k) / np.linalg.norm(e - k)
            if self.far:
                self.tube([a, k, e], [0.086, 0.072, 0.064], col, kind, b, 4, ends=(0, 0))
                self.ball(e + t * 0.05, [0.050, 0.064, 0.042], SKIN, 8, b, 4, 2)
                continue
            if bare:
                self.tube([k + (a - k) * 0.2, (k + e) / 2, e], [0.052, 0.054, 0.042], SKIN, 8, b, 12, fine=2, ends=(0, 0))
                self.tube([a, (a + k) / 2, k + (a - k) * 0.12], [0.082, 0.078, 0.072], col, kind, b, 14, fine=1, ribs=ribs, ends=(2, 1))
                self.tube([k + (a - k) * 0.16, k + (a - k) * 0.04], [0.079, 0.079], [0.93] * 3, kind, b, 14, ends=(1, 1))
            else:
                self.tube([a, a + (k - a) * 0.55, k, (k + e) / 2, e], [0.084, 0.078, 0.068, 0.066, 0.063], col, kind, b, 14, fine=1, ribs=ribs, ends=(2, 0))
                self.tube([e - t * 0.018, e + t * 0.010], [0.074, 0.073], cuff if cuff is not None else [0.86] * 3, kind if cuff is None else 0, b, 14, ends=(1, 1))
            self.hand(e, t, s, b)

    def hand(self, e, t, s, b, grip=0.55):
        p = np.array([-s, 0, -0.25])
        p -= t * (p @ t)
        p /= np.linalg.norm(p)
        x = np.cross(t, p)
        h = e + t * 0.058
        R = np.stack([x, t, p], 1)
        # Ладонь-подушка, четыре гладкие сосиски и большой палец отдельно.
        self.ball(h + t * 0.008, [0.052, 0.054, 0.036], SKIN, 8, b, 14, 9, R)
        for i in range(4):
            o = h + x * (i - 1.5) * 0.0262 + t * (0.038 - abs(i - 1.4) * 0.004)
            d1, d2 = t * math.cos(grip) + p * math.sin(grip), t * math.cos(grip * 2.6) + p * math.sin(grip * 2.6)
            self.tube([o - t * 0.012, o + d1 * 0.022, o + d1 * 0.026 + d2 * 0.022], [0.0165, 0.0165, 0.0155], SKIN, 8, b, 7, fine=1, ends=(0, 2))
        th = x if x[2] < 0 else -x
        self.tube([h + th * 0.030, h + th * 0.055 + t * 0.018 + p * 0.010, h + th * 0.057 + t * 0.042 + p * 0.026], [0.0195, 0.0190, 0.0175], SKIN, 8, b, 7, fine=1, ends=(0, 2))

    def head(self, woman, beard, stache, mood=0.5, hair=True, iris=IRIS[0], openm=False, stubble=False):
        c, far = HEAD, self.far
        su, sv = (8, 6) if far else (30, 18)
        th, ph = np.linspace(0, np.pi, sv + 1), np.arange(su) * 2 * np.pi / su
        P = np.stack([np.sin(th)[:, None] * np.cos(ph), np.repeat(np.cos(th)[:, None], su, 1), -np.sin(th)[:, None] * np.sin(ph)], -1)
        P = on(P)
        C = np.tile(hx(SKIN), (P.shape[0] * su, 1))
        q = P.reshape(-1, 3)
        d = np.hypot((np.abs(q[:, 0]) - 0.120) / 0.060, (q[:, 1] + 0.052) / 0.046)
        C += (hx(0xF08F74) - C) * (0.42 * (1 - ss(0.2, 1.15, d)) * (q[:, 2] < -0.06))[:, None]
        if stubble:
            C *= 1 - 0.16 * (1 - ss(-0.13, -0.03, q[:, 1]))[:, None]  # щетина
        self.grid(P + c, C, 8, "head")
        if far:
            # Вдали хватает глаз, бровей и рта плашками.
            for s in (-1, 1):
                self.ball(c + face(s * 0.078, 0.044, 0.004), [0.026, 0.036, 0.010], 0x3A2C28, 0, "head", 5, 2)
            self.ball(c + [0, -0.018, -0.200], [0.030, 0.034, 0.034], hx(SKIN) * [0.96, 0.84, 0.80], 8, "head", 4, 2)
            return
        for s in (-1, 1):
            if hair != "kerchief":
                self.ball(c + [s * 0.205, -0.012, 0.015], [0.026, 0.046, 0.034], hx(SKIN) * 0.97, 8, "head", 10, 7)
                self.ball(c + [s * 0.221, -0.012, 0.007], [0.013, 0.027, 0.018], hx(SKIN) * [0.94, 0.86, 0.85], 8, "head", 8, 5)
            a = -s * 0.15
            R = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
            e = c + face(s * 0.078, 0.046, -0.014)
            at = lambda x, y, z: e + R @ np.array([x, y, z], float)
            self.dome(e, [0.040, 0.043, 0.024], 0xFDFAF2, 0, "head", 18, 5, R)
            self.dome(at(-s * 0.004, -0.001, -0.0165), [0.0235, 0.0250, 0.0110], iris, 0, "head", 14, 3, R, 0.2)
            self.dome(at(-s * 0.004, -0.001, -0.0225), [0.0132, 0.0146, 0.0075], 0x1F1A1A, 0, "head", 12, 3, R, 0.2)
            self.dome(at(-s * 0.004 + 0.008, 0.009, -0.0285), [0.0055, 0.0055, 0.0030], 0xFFFFFF, 0, "head", 7, 2, R, 0.1)
            for q in self.q[-3:-1]:
                q[6][:] = -1  # радужку и зрачок широкий блик не застилает
            lid = 0.60 + min(mood, 0.0) * 0.12
            self.ball(e, [0.0440, 0.0470, 0.0275], hx(SKIN) * 0.95, 8, "head", 16, 5, R, cut=lid)
            if woman:
                rr = math.sqrt(1 - lid * lid)
                self.tube([at(x * 0.043 * rr, lid * 0.047, -0.0290 * rr * math.sqrt(max(0.0, 1 - x * x * 0.8))) for x in (-1, -0.5, 0, 0.5, 1)], [0.0035, 0.0045, 0.0050, 0.0045, 0.0035], 0x3A2A24, 0, "head", 5, fine=1, ends=(0, 0))
            arch, tilt, by = 0.012 + 0.004 * mood, 0.016 * mood, 0.113
            pts = [(0.034, by - 0.004 + tilt * 0.6), (0.058, by + arch * 0.7 + tilt * 0.3), (0.084, by + arch), (0.108, by + arch * 0.6 - tilt * 0.2), (0.126, by - 0.010 - tilt * 0.3)]
            k = 0.62 if woman else 1.0
            self.tube([c + face(s * x, y, 0.006) for x, y in pts], [q * k for q in (0.0085, 0.0145, 0.0155, 0.0125, 0.006)], [0.82] * 3, 9, "head", 8, fine=1, flat=0.8, ends=(1, 1))
        self.ball(c + [0, -0.018, -0.200], [0.030, 0.034, 0.036], hx(SKIN) * [0.98, 0.87, 0.82], 8, "head", 14, 9)
        my, sm = -0.092 if beard else -0.098, 0.018 * mood
        if openm:
            self.dome(c + face(0, my - 0.006, -0.006), [0.046, 0.030, 0.016], 0x7A2F2F, 0, "head", 16, 4, None, 0.05)
            self.dome(c + face(0, my - 0.020, 0.002), [0.027, 0.014, 0.012], 0xD9736A, 0, "head", 11, 3, None, 0.1)
            self.dome(c + face(0, my + 0.012, 0.004), [0.028, 0.0075, 0.010], 0xFBF6EA, 0, "head", 11, 3, None, 0.1)
        else:
            self.tube([c + face(x, my + y, -0.001) for x, y in ((-0.050, sm), (-0.030, sm * 0.25), (0, -0.003), (0.030, sm * 0.25), (0.050, sm))], [0.0035, 0.0065, 0.0078, 0.0065, 0.0035], 0xB9604E if not woman else 0xCC5A55, 0, "head", 7, fine=2, ends=(1, 1))
        if stache:
            for s in (-1, 1):
                for i in range(3):
                    y = -0.062 - i * 0.006
                    self.tube([c + face(s * x, y + dy, 0.012 - i * 0.004) for x, dy in ((0.006, 0), (0.030 + i * 0.004, -0.003), (0.056 + i * 0.006, -0.014), (0.072 + i * 0.004, -0.032))], [0.011, 0.0150, 0.0125, 0.005], self.vary([0.92] * 3, 0.08), 9, "head", 8, fine=1, ends=(1, 1))

    def hair(self, woman, hat=False):
        c, far = HEAD, self.far
        top = 0.215 if not hat else 0.14
        long = woman
        if not far:
            return self.strands(long, hat)
        m, su = 3, 8
        rows = []
        ph = np.arange(su) * 2 * np.pi / su
        front = ss(0.35, 0.85, np.sin(ph))
        for i in range(m + 1):
            g = i / m
            y = top + ((-0.13 if long else -0.045) * (1 - front) + 0.145 * front - top) * g
            side = math.sin(min(g * 1.6, 1) * math.pi / 2) if not hat else 1.0
            rows.append(on(np.stack([np.cos(ph) * side * 0.2, y, -np.sin(ph) * side * 0.2], 1)) * (1.05 - 0.03 * (i == m)) + c)
        self.grid(rows, [0.93] * 3, 9, "head")

    def strands(self, long, hat):
        """Волосы прядями внахлёст: подложка и ряды пухлых колбасок с мягким острым кончиком."""
        c, m, su = HEAD, 6, 20
        top = 0.14 if hat else 0.215
        ph = np.arange(su) * 2 * np.pi / su
        front = ss(0.35, 0.85, np.sin(ph))
        rows = []
        for i in range(m + 1):
            g = i / m
            side = math.sin(min(g * 1.6, 1) * math.pi / 2)
            y = top + ((-0.13 if long else -0.045) * (1 - front) + 0.145 * front - top) * g
            rows.append(on(np.stack([np.cos(ph) * side * 0.2 + 1e-4, y, -np.sin(ph) * side * 0.2], 1)) * (1.022 - 0.04 * (i == m)) + c)
        self.grid(rows, [0.80] * 3, 9, "head")
        if hat:
            for ring in range(2):
                for i in range(17):
                    a = -2.35 + 4.70 * (i + ring * 0.5) / 16.5
                    d = np.array([math.sin(a), 0, math.cos(a)])
                    low = (-0.15 if long else -0.055) + 0.075 * float(ss(1.7, 2.3, abs(a))) + self.rng.uniform(-0.016, 0.016) + ring * 0.028
                    pts = [c + on([d[0] * 0.2, 0.108 + (low - 0.108) * g, d[2] * 0.2]) * (1.025 + 0.020 * ring + 0.018 * math.sin(g * math.pi)) for g in (0, 1 / 3, 2 / 3, 1)]
                    self.tube(pts, [0.026, 0.034, 0.031, 0.010], self.vary([0.92] * 3, 0.10), 9, "head", 7, flat=0.62, up=[-d[2], 0, d[0]], ends=(1, 2))
            return
        for ring in range(3):
            cnt = 13 + ring * 3
            for i in range(cnt):
                a = 2 * math.pi * (i + ring * 0.37) / cnt
                d = np.array([math.cos(a), 0, math.sin(a)])
                f = float(ss(0.40, 0.90, -d[2]))
                low = (-0.15 if long else -0.045) * (1 - f) + 0.138 * f + self.rng.uniform(-0.018, 0.018) + ring * 0.020
                pts = []
                for j in range(5):
                    g = j / 4
                    sd = math.sin(g * math.pi / 2)
                    p = on([d[0] * sd * 0.2 + 1e-4, 0.215 + (low - 0.215) * g ** 1.7, d[2] * sd * 0.2])
                    pts.append(c + p * (1.040 + 0.016 * ring * (1 - g)) + [0.030 * f * g + math.sin(g * 4 + i) * 0.005, 0, math.cos(g * 3 + i) * 0.005])
                self.tube(pts, [0.026, 0.034, 0.036, 0.030, 0.010], self.vary([0.92] * 3, 0.10), 9, "head", 7, flat=0.62, ends=(1, 2))

    def braid(self, s=1):
        c, far = HEAD, self.far
        N = 3 if far else 9
        for i in range(N):
            g = i / (N - 1)
            p = c + [s * (0.135 + 0.05 * math.sin(g * 2.2)) + (0.010 if i % 2 else -0.010), -0.10 - g * (0.33 if far else 0.36), 0.10 - 0.230 * float(ss(0, 0.45, g))]
            r = (0.043 - 0.017 * g) * (1.6 if far else 1)
            q = 0.5 if i % 2 else -0.5
            R = np.array([[math.cos(q), -math.sin(q), 0], [math.sin(q), math.cos(q), 0], [0, 0, 1]])
            self.ball(p, [r * 1.12, r, r * 0.95], self.vary([0.92] * 3), 9, "head", 4 if far else 12, 3 if far else 8, R)
        if not far:
            e = c + [s * 0.175, -0.485, -0.130]
            self.ball(e, [0.026, 0.018, 0.026], RED, 0, "head", 12, 7)
            self.tube([e, e + [0, -0.05, 0], e + [s * 0.008, -0.085, 0]], [0.020, 0.028, 0.006], [0.92] * 3, 9, "head", 9, fine=1, ends=(1, 1))

    def beard(self, k=0.7):
        c = HEAD
        if self.far:
            rows = [[on([math.sin(a) * 0.2, (-0.055 - 0.050 * math.exp(-a * a * 7)) * (1 - g) - 0.205 * g, -math.cos(a) * 0.2]) * (1.004 + 0.13 * math.sin(g * math.pi) + 0.05 * g) + c for a in np.linspace(1.50, -1.50, 7)] for g in (0, 0.5, 1)]
            self.grid(np.array(rows), [0.93] * 3, 9, "head", close=False)
            return
        # Основа - подушечка по подбородку, сверху завитки в четыре ряда.
        rows = []
        for i in range(6):
            g = i / 5
            row = []
            for a in np.linspace(1.50, -1.50, 17):
                y = (-0.055 - 0.050 * math.exp(-a * a * 7)) * (1 - g) - 0.205 * g
                row.append(on([math.sin(a) * 0.2, y, -math.cos(a) * 0.2]) * (1.004 + 0.055 * math.sin(g * math.pi)) + c)
            rows.append(row)
        self.grid(np.array(rows), [0.80] * 3, 9, "head", close=False)
        for ring in range(4):
            cnt = 15 - ring
            for i in range(cnt):
                a = -1.46 + 2.92 * i / (cnt - 1)
                if abs(a) < 0.40 and ring < 2:
                    continue
                p = on([math.sin(a) * 0.2, -0.040 - ring * 0.044, -math.cos(a) * 0.2]) * 1.02
                drop = 0.050 + 0.075 * k * (1 - abs(a) * 0.42) * (0.6 + ring * 0.2)
                q = p + [p[0] * 0.06, -drop, p[2] * 0.09]
                o = np.array([p[0], 0, p[2]]) / np.hypot(p[0], p[2])
                self.tube([c + p, c + (p + q) / 2 + o * 0.014, c + q], [0.022, 0.026, 0.008], self.vary([0.92] * 3, 0.09), 9, "head", 7, fine=1, ends=(1, 1))

    def straw(self):
        a = -0.07
        R = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
        o = HEAD + [0, 0.140, 0.012]
        n = 8 if self.far else 30
        if self.far:
            self.lathe(o, [[0.215, -0.012], [0.370, -0.028], [0.29, 0.0], [0.232, 0.012], [0.214, 0.10], [0.13, 0.158], [0.0, 0.163]], STRAW, 0, "head", n, R=R, cols=[STRAW, STRAW, STRAW, RED, STRAW, STRAW, STRAW])
            return
        self.lathe(o, [[0.215, -0.012], [0.30, -0.022], [0.362, -0.030], [0.374, -0.022], [0.362, -0.012], [0.29, -0.002], [0.232, 0.010], [0.226, 0.05], [0.216, 0.10], [0.190, 0.142], [0.13, 0.158], [0.06, 0.162], [0.0, 0.163]], STRAW, 0, "head", n, R=R)
        self.lathe(o, [[0.222, 0.008], [0.238, 0.018], [0.235, 0.050], [0.220, 0.058]], RED, 0, "head", n, R=R)

    def crown(self):
        """Венчик волос у лысого: по бокам и сзади."""
        c, n = HEAD, 7 if self.far else 27
        for i in range(n):
            a = -1.90 + 3.80 * i / (n - 1)
            d = np.array([math.sin(a), 0, math.cos(a)]) * 0.2
            pts = [c + on(d + [0, y, 0]) * k for y, k in ((0.055, 1.015), (0.005, 1.075), (-0.055, 1.05))]
            self.tube(pts, [0.022, 0.031, 0.014] if not self.far else [0.05, 0.06, 0.04], self.vary([0.92] * 3, 0.10), 9, "head", 3 if self.far else 8, fine=0 if self.far else 1, flat=0.8, ends=(0, 0) if self.far else (1, 1))

    def bandana(self):
        c, far = HEAD, self.far
        self.ball(c + [0, 0.128, 0.008], [0.226, 0.118, 0.214], WHITE, 6, "head", 8 if far else 26, 3 if far else 8, cut=-0.15)
        if far:
            return
        self.lathe(c + [0, 0.128, 0.008], [[0.205, -0.028], [0.228, -0.022], [0.232, 0.002], [0.226, 0.022], [0.205, 0.026]], [0.90] * 3, 6, "head", 28)
        self.ball(c + [0.05, 0.112, 0.225], [0.030, 0.026, 0.026], [0.95] * 3, 6, "head", 12, 8)
        for q in (-1, 1):
            self.tube([c + [0.05, 0.112, 0.228], c + [0.05 + q * 0.030, 0.06, 0.250], c + [0.05 + q * 0.050, -0.02, 0.246]], [0.015, 0.028, 0.008], [0.95] * 3, 6, "head", 9, fine=1, flat=0.5, ends=(1, 1))

    def kettle(self):
        """Железная шляпа стражника с ремешком под подбородком."""
        o, n, far = HEAD + [0, 0.130, 0.004], 8 if self.far else 30, self.far
        self.lathe(o, [[0.214, -0.020], [0.324, -0.050], [0.26, -0.008], [0.230, 0.02], [0.198, 0.11], [0.06, 0.168], [0.0, 0.170]] if far else [[0.214, -0.020], [0.27, -0.040], [0.318, -0.052], [0.328, -0.044], [0.316, -0.032], [0.26, -0.010], [0.235, 0.004], [0.228, 0.05], [0.198, 0.11], [0.135, 0.152], [0.06, 0.168], [0.0, 0.170]], STEEL, 0, "head", n)
        if far:
            return
        self.lathe(o, [[0.228, 0.004], [0.242, 0.012], [0.240, 0.030], [0.224, 0.036]], hx(STEEL) * 0.82, 0, "head", n)
        self.ball(o + [0, 0.172, 0], [0.022, 0.018, 0.022], GOLD, 0, "head", 12, 7)
        c = HEAD
        self.tube([c + p for p in ([-0.215, 0.10, -0.02], [-0.225, -0.05, -0.04], [-0.12, -0.200, -0.10], [0, -0.226, -0.115], [0.12, -0.200, -0.10], [0.225, -0.05, -0.04], [0.215, 0.10, -0.02])], [0.013] * 7, 0x6B4630, 0, "head", 7, fine=2, flat=0.7, ends=(0, 0))

    def tricorn(self):
        """Треуголка: три загнутых поля с золотым кантом."""
        far, navy = self.far, 0x2F3A4A
        a = -0.05
        R = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
        o = HEAD + [0, 0.148, 0.004]
        self.lathe(o, [[0.215, -0.02], [0.226, 0.0], [0.222, 0.05], [0.205, 0.10], [0.16, 0.135], [0.08, 0.150], [0.0, 0.152]] if not far else [[0.22, 0.0], [0.205, 0.10], [0.0, 0.150]], navy, 0, "head", 8 if far else 28, R=R)
        n = 12 if far else 36
        th = np.arange(n) * 2 * np.pi / n
        u = 0.5 - 0.5 * np.cos(3 * th)
        er, eh = 0.385 + (0.262 - 0.385) * u, 0.135 * u
        rows = []
        for g, y in ((0.0, 0.004), (0.35, 0.010), (0.7, 0.012), (1.0, 0.010), (1.03, 0.0), (1.0, -0.010), (0.7, -0.012), (0.0, -0.014)) if not far else ((0.0, 0.01), (1.0, 0.006), (1.0, -0.006), (0.0, -0.01)):
            q = 0.215 + (er - 0.215) * g
            rows.append(np.stack([-np.sin(th) * q, y + eh * g * g, -np.cos(th) * q], 1) @ R.T + o)
        self.grid(rows, navy, 0, "head")
        ring = np.stack([-np.sin(th) * er * 1.01, eh + 0.002, -np.cos(th) * er * 1.01], 1) @ R.T + o
        self.tube(np.concatenate([ring, ring[:1]]), [0.0135 if far else 0.0115] * (n + 1), GOLD, 0, "head", 3 if far else 6, ends=(0, 0))

    def kerchief(self):
        c, far = HEAD, self.far
        m, n = (4, 9) if far else (10, 25)
        rows = []
        for i in range(m + 1):
            g = i / m
            am = math.pi + (2.20 - math.pi) * float(ss(0.20, 0.50 if far else 0.36, g))
            row = []
            for t in np.linspace(-1, 1, n):
                a = t * am
                y = 0.222 + (-0.155 - 0.045 * float(ss(1.3, 2.2, abs(a))) - 0.222) * g
                sd = math.sin(min(g * 1.9, 1) * math.pi / 2)
                row.append(on([math.sin(a) * sd * 0.2, y, math.cos(a) * sd * 0.2]) * 1.10 + c)
            rows.append(row)
        rows = np.array(rows)
        if not far:
            # Надо лбом ткань кончается по валику: клинья к вискам не свисают.
            for q in rows.reshape(-1, 3):
                x, lim = q[0] - c[0], 0.190 - 0.026 * ((q[0] - c[0]) / 0.15) ** 2
                if q[2] < -0.05 and abs(x) < 0.152 and q[1] - c[1] < lim:
                    q[:] = c + face(x, lim, 0.012)
        self.grid(rows, [0.94] * 3, 6, "head", close=False)
        if far:
            return
        j = 3
        band = [rows[i][0] for i in range(m, j, -1)] + [c + face(x * 0.150, 0.190 - 0.026 * x * x, 0.012) for x in np.linspace(-1, 1, 9)] + [rows[i][-1] for i in range(j + 1, m + 1)]
        self.tube(band, [0.022] * len(band), [1.0] * 3, 6, "head", 9, fine=1, flat=0.8, ends=(1, 1))
        k = c + [0, -0.215, -0.135]
        self.ball(k, [0.034, 0.028, 0.028], [0.90] * 3, 6, "head", 13, 8)
        for s, e in ((-1, rows[m][0]), (1, rows[m][-1])):
            self.tube([e, k + [s * 0.08, 0.030, 0.028], k], [0.022, 0.024, 0.022], [0.94] * 3, 6, "head", 9, fine=2, flat=0.8, ends=(0, 0))
            self.tube([k, k + [s * 0.035, -0.040, -0.012], k + [s * 0.055, -0.090, -0.006]], [0.014, 0.026, 0.008], [0.94] * 3, 6, "head", 9, fine=2, flat=0.6, ends=(1, 1))
        for i in range(6):
            x = (i - 2.5) * 0.034
            self.tube([c + face(x * 0.6, 0.172, 0.004), c + face(x, 0.158, 0.004), c + face(x * 1.35 + 0.012, 0.136, 0.004)], [0.018, 0.021, 0.009], self.vary([0.92] * 3, 0.09), 9, "head", 8, fine=1, flat=0.7, ends=(1, 1))


def bend(V):
    """Наклон груди гнёт бока плавно, а не ломает по поясу."""
    t = ss(0.02, 0.20, V[:, 1] - HIP)
    return {"hips": 1 - t, "chest": t}


def drape(V):
    """Юбка: у пояса держится таза, к подолу идёт за своей ногой."""
    t = ss(0.0, 0.42, HIP - V[:, 1])
    s = np.clip(V[:, 0] / 0.20, -1, 1)
    return {"hips": 1 - t, "legL": t * (0.5 - 0.5 * s), "legR": t * (0.5 + 0.5 * s)}


def person(woman=False, beard=0.0, stache=False, hat="", wear="", fat=1.0, mood=0.5, tall=False, short=False, bald=False, openm=False, stubble=False, iris=0, legs=None, kid=False, far=False, seed=1):
    """wear: dress - блуза, юбка и передник; granny - вязаная кофта, юбка и передник; overalls - комбинезон; smith - кожаный фартук;
    sailor - полосатая рубаха; guard - кираса и накидка; captain - кафтан."""
    f = Man(far, seed)
    n = 8 if far else 24
    skirt = wear in ("dress", "granny", "girl")
    # Рубаха: чем красится и с рубчиком ли.
    top, kind, ribs, arm = {"dress": (CREAM, 0, 0, 0), "girl": (CREAM, 0, 0, 0), "granny": (WOOL, 0, 38, 16), "sailor": (CREAM, 10, 24, 12), "guard": (0x8D9299, 0, 0, 0), "captain": (0xF7EFE0, 0, 0, 0), "smith": (WHITE, 6, 0, 0)}.get(wear, (WHITE, 6, 38, 16))
    if far:
        ribs = arm = 0
    ys = [0.500, 0.420, 0.28, 0.06, -0.10] if far else [0.500, 0.480, 0.455, 0.430, 0.405, 0.375, 0.33, 0.27, 0.20, 0.13, 0.06, 0.0, -0.05, -0.09]
    rows = []
    th = np.arange(n) * 2 * np.pi / n
    for y in ys:
        a, b, c = cut(y, fat)
        rows.append(np.stack([-np.sin(th) * a, np.full(n, HIP + y), -np.cos(th) * b + c], 1))
    rows = [np.tile([0, HIP + 0.505, 0], (n, 1))] + rows
    f.grid(rows, top, kind, bend, ribs=ribs)
    f.legs(fat, 0 if legs is not None or skirt else 7, LINEN if skirt else legs if legs is not None else WHITE, boots=0x3A2A24 if wear == "captain" else BOOT, tall=tall)
    shade = lambda c, k: hx(c) * k
    if wear == "captain":
        f.arms(WHITE, 6, GOLD)
    else:
        f.arms(top, kind, shade(top, 0.93) if kind != 6 else None, ribs=arm, bare=short and not far)
    if not far:
        f.tube([[0, HIP + 0.43, 0], [0, HIP + 0.55, 0]], [0.062, 0.070], SKIN, 8, "head", 14, ends=(0, 0))
    if skirt:
        low = {"dress": -0.44, "girl": -0.38}.get(wear, -0.50)
        f.shell(low, 0.035, 0.014, fat, WHITE, 7 if wear == "granny" else 6, drape, 8 if far else 36, 3 if far else 9, 0.26, lining=not far, fold=0.0 if far else 0.16)
        if wear != "girl":
            f.shell(low + 0.10, 0.045, 0.036, fat, 0xF1E3C6 if wear == "dress" else CREAM, 0, drape, 5 if far else 14, 3 if far else 9, 0.27, arc=1.15)
    else:
        f.shell(-0.100, 0.035, 0.007, fat, WHITE if legs is None else legs, 7 if legs is None else 0, "hips", n, 1 if far else 5)
    if wear in ("overalls", "smith"):
        col, k = (WHITE, 7) if wear == "overalls" else (LEATHER, 0)
        ink = lambda q: [q] * 3 if k else hx(LEATHER) * q
        f.shell(-0.20 if wear == "smith" else -0.17, 0.045, 0.034, fat, col, k, drape if wear == "smith" else "hips", 5 if far else 14, 2 if far else 6, 0.05, arc=1.15)
        f.shell(0.02, 0.30, 0.024, fat, col, k, bend, 5 if far else 11, 2 if far else 6, arc=0.62)
        if not far:
            for s in (-1, 1):
                pts = []
                for y, a, g in ((0.29, 0.50, 0.024), (0.36, 0.70, 0.022), (0.415, 1.05, 0.020), (0.435, 1.6, 0.020), (0.40, 2.3, 0.020), (0.30, 2.75, 0.020), (0.06, 2.90, 0.018)):
                    x, z, o = cut(y, fat)
                    pts.append([s * math.sin(a) * (x + g), HIP + y, -math.cos(a) * (z + g) + o])
                f.tube(pts, [0.016] * 7, ink(0.92), k, "chest", 8, fine=1, flat=0.8, ends=(1, 0))
    if wear == "guard":
        f.shell(0.09, 0.385, 0.030, fat, 0xA7AFB8, 0, bend, n, 2 if far else 8, tuck=0.0 if far else 0.020)
        for back in (False, True):
            f.shell(-0.26, 0.40, 0.050, fat, WHITE, 6, lambda V: {**{k: v * ss(-0.02, 0.05, V[:, 1] - HIP) for k, v in bend(V).items()}, "legL": (1 - ss(-0.02, 0.05, V[:, 1] - HIP)) * 0.5, "legR": (1 - ss(-0.02, 0.05, V[:, 1] - HIP)) * 0.5}, 4 if far else 9, 3 if far else 8, 0.12, arc=0.72, back=back)
    if wear == "captain":
        # Кафтан: распашной спереди, полы до колен, золотой борт и пуговицы.
        f.shell(-0.30, 0.44, 0.026, fat, WHITE, 6, lambda V: {**{k: v * ss(-0.10, 0.02, V[:, 1] - HIP) for k, v in bend(V).items()}, "legL": (1 - ss(-0.10, 0.02, V[:, 1] - HIP)) * np.clip(0.5 - V[:, 0] * 2.5, 0, 1), "legR": (1 - ss(-0.10, 0.02, V[:, 1] - HIP)) * np.clip(0.5 + V[:, 0] * 2.5, 0, 1)}, 6 if far else 19, 3 if far else 10, 0.20, arc=2.68, back=True)
        for s in (-1, 1):
            pts = []
            for y, a, g in ((0.455, 0.62, 0.030), (0.38, 0.56, 0.036), (0.28, 0.52, 0.036), (0.12, 0.50, 0.036), (-0.02, 0.50, 0.036)):
                x, z, o = cut(y, fat)
                pts.append([s * math.sin(a) * (x + g), HIP + y, -math.cos(a) * (z + g) + o])
            f.tube(pts, [0.020, 0.030, 0.026, 0.018, 0.016], GOLD, 0, bend, 3 if far else 9, fine=0 if far else 2, flat=0.6, ends=(0, 0) if far else (1, 1))
            for i in range(0 if far else 4):
                x, z, o = cut(0.30 - i * 0.085, fat)
                f.ball([s * math.sin(0.72) * (x + 0.044), HIP + 0.30 - i * 0.085, -math.cos(0.72) * (z + 0.044) + o], 0.015, 0xF0C95A, 0, bend, 10, 6)
    elif wear != "overalls":
        cover = wear in ("dress", "granny", "smith")
        f.shell(0.008, 0.074, 0.053 if cover else 0.024, fat, WHITE if wear == "sailor" else BELT, 6 if wear == "sailor" else 0, "hips", n, 1 if far else 5, tuck=0.0 if far else 0.030)
        if not far and not cover and wear != "guard":
            _, b, o = cut(0.043, fat)
            f.ball([0, HIP + 0.042, -(b + 0.026) + o], [0.032, 0.027, 0.014], GOLD, 0, "hips", 12, 7)
    if not far and wear != "captain":
        ring = [[math.sin(a) * 0.082, HIP + 0.462 + 0.010 * math.cos(a), -math.cos(a) * 0.076] for a in np.linspace(0, 2 * math.pi, 23)]
        f.tube(ring, [0.019] * 23, [0.93] * 3 if kind == 6 else shade(top, 0.93), 6 if kind == 6 else 0, "chest", 8, ends=(0, 0))
    f.head(woman, beard > 0, stache or beard > 0, mood, "kerchief" if hat == "kerchief" else True, IRIS[iris], openm, stubble)
    if bald:
        f.crown()
    elif hat != "kerchief":
        f.hair(woman or wear == "captain", hat != "")
    if hat:
        getattr(f, hat)()
    if wear in ("dress", "girl"):
        f.braid()
    if beard:
        f.beard(beard)
    # Суставы - где были: на них завязаны инструменты и позы.
    f.joint(hips=[0, HIP - 0.02, 0], spine=[0, HIP + 0.06, 0], chest=[0, HIP + 0.13, 0], head=[0, HIP + 0.50, 0])
    for s, q in SIDES:
        f.joint(**{"leg" + q: [s * 0.098, HIP - 0.03, 0], "shin" + q: [s * 0.10, 0.31, 0], "foot" + q: [s * 0.10, 0.08, 0], "arm" + q: [s * 0.165, HIP + 0.345, 0], "fore" + q: [s * 0.246, HIP + 0.170, 0.012], "hand" + q: [s * 0.272, HIP - 0.080, -0.045]})
    V, N, C, K, F, W, J = f.build(shade=0.85, bury=() if far else ("head",))
    if kid:
        # Детям - голова почти взрослая, а тело пошире и пониже: рост убавляет сама игра.
        w, o = W[:, RIG.index("head")][:, None], np.array([0, HIP + 0.50, 0])
        V = V * [1.10, 1, 1.10] * (1 - w) + (o + (V - o) * 1.34) * w
    return V * S, N, C, K, F, W, J * S


KINDS = {
    "man0": {"beard": 0.7, "fat": 1.06, "mood": 0.4, "iris": 1},
    "man1": {"stache": True, "mood": 0.3, "iris": 0},
    "man2": {"beard": 0.7, "hat": "straw", "wear": "overalls", "mood": 0.6, "iris": 1},
    "woman0": {"woman": True, "wear": "dress", "fat": 0.88, "mood": 1.0, "iris": 0},
    "woman1": {"woman": True, "wear": "granny", "hat": "kerchief", "fat": 1.1, "mood": 0.8, "iris": 1},
    "boy": {"mood": 1.0, "openm": True, "iris": 2, "kid": True},
    "girl": {"woman": True, "wear": "girl", "mood": 0.8, "iris": 1, "kid": True},
    "smith": {"bald": True, "stache": True, "wear": "smith", "fat": 1.18, "short": True, "mood": -0.2, "stubble": True, "iris": 1},
    "sailor": {"wear": "sailor", "hat": "bandana", "openm": True, "stubble": True, "mood": 0.9, "iris": 0},
    "guard": {"wear": "guard", "hat": "kettle", "stache": True, "tall": True, "mood": -0.6, "iris": 0},
    "captain": {"wear": "captain", "hat": "tricorn", "beard": 0.35, "tall": True, "legs": 0xE9DCC2, "mood": 0.2, "iris": 1},
}


def rigs():
    out = {}
    for i, (name, k) in enumerate(KINDS.items()):
        out[name] = person(**k, seed=i + 3)
        out[name + "_far"] = person(**k, far=True, seed=i + 3)
    return out


def player_arm(side):
    """Рука от первого лица: рукав с рубчиком, манжета и кулак. Ноль - место, где в нём зажато древко; само древко идёт вдоль y."""
    f = Man()
    d = np.array([-0.62, -0.62, 0.40 * side])
    d /= np.linalg.norm(d)
    x = np.cross(d, [0, 1.0, 0])
    x /= np.linalg.norm(x)
    # В осях старой модели (x - вперёд) сустав смотрел так; переводим в оси игры.
    g = lambda p: np.array([p[2], p[1], -p[0]])
    d = g(d)
    # Кулак: пальцы лежат вокруг древка столбиком, большой палец накрывает их сверху.
    up = np.array([0, 1.0, 0])
    fw = -(d - up * (d @ up))
    fw /= np.linalg.norm(fw)
    rt = np.cross(fw, up) * -side  # к середине экрана
    M = np.stack([np.cross(up, fw), up, fw], 1)
    f.ball(d * 0.050 - rt * 0.010 + up * 0.002, [0.058, 0.078, 0.052], SKIN, 8, "handR", 22, 14, M)
    for i in range(4):
        # Гладкая сосиска дугой вокруг древка: от ладони вперёд, к середине экрана и назад, круглым кончиком к ладони.
        y = 0.0555 - i * 0.0370
        k = [0.96, 1.0, 1.0, 0.92][i]
        arc = [up * y + (-rt * math.cos(q) + fw * math.sin(q)) * 0.0415 for q in np.radians([-15, 25, 65, 105, 145, 180])]
        f.tube(arc, [0.0215 * k] * 6, SKIN, 8, "handR", 14, fine=2, ends=(1, 2))
    f.tube([-fw * 0.034 + rt * 0.018 + up * 0.030, -fw * 0.006 + rt * 0.050 + up * 0.068, fw * 0.030 + rt * 0.038 + up * 0.084], [0.0265, 0.0255, 0.0235], SKIN, 8, "handR", 14, fine=3, ends=(1, 2))
    f.tube([up * -0.058, up * 0.060], [0.026, 0.026], SKIN, 8, "handR", 10, ends=(1, 1))  # пустой кулак сомкнут, без дырки
    f.tube([d * 0.05, d * 0.11, d * 0.18, d * 0.30], [0.046, 0.041, 0.042, 0.048], SKIN, 8, "handR", 20, fine=1, ends=(1, 0))
    f.tube([d * 0.262, d * 0.274, d * 0.300], [0.068, 0.072, 0.070], [0.88] * 3, 6, "handR", 24, ribs=16, ends=(2, 2))
    f.tube([d * 0.29, d * 0.42, d * 0.62, d * 0.85, d * 1.24], [0.061, 0.064, 0.068, 0.074, 0.082], WHITE, 6, "handR", 24, fine=0, ribs=16, ends=(0, 1))
    V, N, C, K, F, _, _ = f.build(0.10, 0.8)
    m = Mesh(1)
    m.dim = {6: 0.42, 8: 0.42}  # тень та же, что у тел
    m.P, m.N, m.C, m.U, m.F, m.n = [V], [N], [C[:, :3]], [K], [F], len(V)
    return m


def arms():
    return {"arm_r": player_arm(1), "arm_l": player_arm(-1)}


__all__ = ["RIG", "PARENT", "rigs", "arms"]
