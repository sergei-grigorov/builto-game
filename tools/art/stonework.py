"""Тёсаный камень: плиты террас, угловые камни и пояса на фасадах, кольцо колодца. У каждого камня своя форма, а не рисунок."""

import numpy as np

from items import GROUT, ROCKS, Soft
from lib import hx

PALE = (0xCBC2B2, 0xD6CDBD, 0xBFB6A7, 0xDDD5C6)  # углы и пояса светлее самой кладки


def _ring(x0, x1, z0, z1, inset, cut, y):
    """Восемь точек прямоугольника со срезанными углами, против часовой стрелки сверху."""
    a, b, c, d = x0 + inset, x1 - inset, z0 + inset, z1 - inset
    return np.array([[a, y, c + cut], [a, y, d - cut], [a + cut, y, d], [b - cut, y, d], [b, y, d - cut], [b, y, c + cut], [b - cut, y, c], [a + cut, y, c]])


def flag(fine=True, seed=4):
    """Ряд плит террасы: 1,5 м вдоль x на 0,45, верх на 0,046 - вровень с тем, на чём стоят, шов на нуле. Плита пухлая, углы круглые."""
    m = Soft(seed)
    g = m.rng
    x = -0.75
    for w in (0.42, 0.62, 0.46):
        a, b = x + 0.008, x + w - 0.008
        z0, z1 = -0.225 + 0.008, 0.225 - 0.008
        top = 0.046 + g.uniform(-0.007, 0.004)
        if fine:
            V, N = [[(a + b) / 2, top + 0.005, 0]], [[0, 1, 0]]
            out = np.array([[-1, 0, -0.45], [-1, 0, 0.45], [-0.45, 0, 1], [0.45, 0, 1], [1, 0, 0.45], [1, 0, -0.45], [0.45, 0, -1], [-0.45, 0, -1]])
            for inset, cut, y, lean in ((0.075, 0.050, top, 0.42), (0.004, 0.055, 0.0, 2.4)):
                V += _ring(a, b, z0, z1, inset, cut, y).tolist()
                N += (out * lean + [0, 1, 0]).tolist()
            F = [[0, 1 + k, 1 + (k + 1) % 8] for k in range(8)] + [f for k in range(8) for f in ([1 + k, 9 + k, 9 + (k + 1) % 8], [1 + k, 9 + (k + 1) % 8, 1 + (k + 1) % 8])]
            tone = np.r_[[1.03], np.full(8, 1.0), np.full(8, 0.80)][:, None]
        else:
            V, N = [[(a + b) / 2, top + 0.005, 0]], [[0, 1, 0]]
            for inset, y, lean in ((0.060, top, 0.45), (0.004, 0.0, 1.8)):
                for sx, sz in ((-1, -1), (-1, 1), (1, 1), (1, -1)):
                    V.append([(a + b) / 2 + sx * ((b - a) / 2 - inset), y, sz * (z1 - inset)])
                    N.append([sx * lean, 1.0, sz * lean])
            F = [[0, 1 + k, 1 + (k + 1) % 4] for k in range(4)] + [f for k in range(4) for f in ([1 + k, 5 + k, 5 + (k + 1) % 4], [1 + k, 5 + (k + 1) % 4, 1 + (k + 1) % 4])]
            tone = np.r_[np.full(5, 1.0), np.full(4, 0.80)][:, None]
        N = np.array(N, float)
        m.add(V, F, tone * hx(ROCKS[int(g.integers(4))]) * g.uniform(0.95, 1.06), N / np.linalg.norm(N, axis=1, keepdims=True), kind=13)
        x += w
    m.add([[-0.75, 0.002, 0.225], [0.75, 0.002, 0.225], [0.75, 0.002, -0.225], [-0.75, 0.002, -0.225]], [[0, 1, 2], [0, 2, 3]], hx(GROUT), np.tile([0, 1.0, 0], (4, 1)), kind=13)
    m.fade = (1, 0.004, 0.62)
    return m


def quoin(fine=True):
    """Угол дома из камней вперевязку: 1,6 м вверх от нуля, четыре камня. Начало - ось столбика 0,34 м, улица в +x и в +z."""
    m = Soft(5)
    H = 0.17 + 0.030  # насколько лицо камня дальше от оси; стена - на 0,14
    # Кольца от середины лица к шву: [отступ от края, вглубь, наклон нормали, отступ и глубина у общего ребра].
    rings = ((0.100, 0.0, 0.20, 0.090, 0.0), (0.036, 0.014, 0.75, 0.045, 0.004), (0.0, 0.062, 1.6, 0.018, 0.018)) if fine else ((0.060, 0.0, 0.40, 0.050, 0.0), (0.0, 0.062, 1.4, 0.018, 0.018))
    for i in range(4):
        long, short = 0.60, 0.40
        lx, lz = (long, short) if i % 2 else (short, long)
        y, e = (i + 0.5) * 0.4, m.rng.uniform(-0.006, 0.010)
        col = hx(PALE[int(m.rng.integers(4))]) * m.rng.uniform(0.96, 1.05)
        for ax, l in ((0, lz), (2, lx)):
            o, V, N = 2 - ax, [], []
            for inset, deep, lean, edge, sunk in rings:
                for su, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p, n = np.zeros(3), np.zeros(3)
                    p[ax] = H + e - (sunk if su > 0 else deep)
                    p[o] = H + e - edge if su > 0 else H + e - l + inset
                    p[1] = y + sy * (0.1985 - inset)
                    if su > 0 and inset < 0.01:
                        p[ax], p[o] = H + e - sunk, H + e - sunk
                    n[ax], n[o], n[1] = 1.0, 1.0 if su > 0 and inset < 0.01 else su * lean, sy * lean
                    V.append(p), N.append(n / np.linalg.norm(n))
            F = [[0, 1, 2], [0, 2, 3]] + [f for q in range(len(rings) - 1) for k in range(4) for f in ([q * 4 + k, q * 4 + 4 + k, q * 4 + 4 + (k + 1) % 4], [q * 4 + k, q * 4 + 4 + (k + 1) % 4, q * 4 + (k + 1) % 4])]
            m.add(V, [f[::-1] for f in F] if ax == 0 else F, np.repeat([1.02, 1.0, 0.80] if fine else [1.0, 0.82], 4)[:, None] * col, N, kind=13)
    m.open = 0.95
    return m


def belt(fine=True):
    """Каменный пояс по фасаду: 1,4 м вдоль x, два камня круглым носом в +z. Начало - середина бруска 0,24 на 0,22, стена на z = -0,06."""
    m = Soft(9)
    x = -0.7
    prof = ((-0.10, 0.118, 0.2, 1.0), (0.055, 0.112, 0.7, 1.0), (0.125, 0.055, 1.0, 0.35), (0.120, -0.030, 1.0, -0.35), (0.050, -0.095, 0.45, -1.0), (-0.10, -0.115, 0.0, -1.0)) if fine else ((-0.10, 0.115, 0.3, 1.0), (0.095, 0.095, 0.8, 0.8), (0.100, -0.060, 0.8, -0.7), (-0.10, -0.115, 0.0, -1.0))
    n = len(prof)
    for w in (0.74, 0.66):
        a, b = x, x + w  # соседние камни сходятся в одной ложбинке, насквозь не видно
        V, N = [], []
        cuts = ((a, 0.80, -1.0), (a + 0.045, 1.0, -0.22), (b - 0.045, 1.0, 0.22), (b, 0.80, 1.0)) if fine else ((a, 0.92, -0.6), (b, 0.92, 0.6))
        for q, k, lean in cuts:
            for z, y, nz, ny in prof:
                V.append([q, y * k, -0.10 + (z + 0.10) * (0.5 + 0.5 * k)])
                N.append([lean, ny, nz])
        F = [f for i in range(len(cuts) - 1) for k in range(n - 1) for f in ([i * n + k, (i + 1) * n + k + 1, (i + 1) * n + k], [i * n + k, i * n + k + 1, (i + 1) * n + k + 1])]
        N = np.array(N) / np.linalg.norm(N, axis=1, keepdims=True)
        m.add(V, F, hx(PALE[int(m.rng.integers(4))]) * m.rng.uniform(0.96, 1.05), N, kind=13)
        x += w
    return m


def ring():
    """Дуга колодца в восьмую круга: два гнутых камня радиусом 0,81-1,09 м. Начало - середина дуги, улица в +z, ось колодца на z = -0,95."""
    m = Soft(12)
    lo, hi, h, r = 0.80, 1.10, 0.137, 0.062
    prof = np.array([[lo, -h + r, -1, -0.45], [lo, h - r, -1, 0.45], [lo + r, h, -0.45, 1], [hi - r, h, 0.45, 1], [hi, h - r, 1, 0.45], [hi, -h + r, 1, -0.45], [hi - r, -h, 0.45, -1], [lo + r, -h, -0.45, -1]])
    mid, n = (lo + hi) / 2, len(prof)
    for w0, w1 in ((-0.5, -0.03), (-0.03, 0.5)):
        a, b = w0 * np.pi / 4, w1 * np.pi / 4
        V, N = [], []
        for t, k, e in ((a, 0.72, -1.1), (a + 0.045, 1.0, -0.25), (b - 0.045, 1.0, 0.25), (b, 0.72, 1.1)):
            out, along = np.array([np.sin(t), 0, np.cos(t)]), np.array([np.cos(t), 0, -np.sin(t)])
            for q, y, nq, ny in prof:
                V.append(out * (mid + (q - mid) * k) + [0, y * (0.5 + 0.5 * k), -0.95])
                N.append(out * nq + along * e + [0, ny, 0])
        F = [f for i in range(3) for k in range(n) for f in ([i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n], [i * n + k, (i + 1) * n + (k + 1) % n, (i + 1) * n + k])]
        N = np.array(N)
        m.add(V, F, hx(ROCKS[int(m.rng.integers(4))]) * m.rng.uniform(0.96, 1.05), N / np.linalg.norm(N, axis=1, keepdims=True), kind=13)
    return m


def build():
    return {"p_belt": belt(), "p_belt_l": belt(False), "p_quoin": quoin(), "p_quoin_l": quoin(False), "p_flag": flag(), "p_flag_l": flag(False), "p_ring": ring()}
