"""Мелочь под ногами, в руках и на значках: палки, волокно, еда, посуда, одежда. Всё словно слеплено из пластилина:
толстые колбаски, круглые комки, мягкие края, тёплые цвета набора. Модели перекрывают прежние из items.py."""

import math

import numpy as np
from items import CUT, Kit, boulder, path, rom, unit_of
from lib import hx
from rig import turn

BARK_, HAFT, ROPE, GOLD, IRON = 0xA4703F, Kit.HAFT, Kit.ROPE, Kit.GOLD, Kit.IRON
CLAY, STRAW, CREAM = 0xC9764A, 0xE6C463, 0xF4EAD6


def roll(m, pts, r, col, n=9, fine=3, wob=0.07, kind=0, seed=1, ends=None, sq=1.0, k=None):
    """Колбаска, раскатанная руками: толщина чуть гуляет, концы круглые. ends - цвет срезов на концах."""
    p = path(pts, fine) if len(pts) > 2 else np.asarray(pts, float)
    t = np.linspace(0, 1, len(p))
    rr = np.interp(t, np.linspace(0, 1, len(np.atleast_1d(r))), np.atleast_1d(r).astype(float))
    g = np.random.default_rng(seed)
    rr = rr * (1 + wob * np.sin(t * g.uniform(9, 15) + g.uniform(0, 6)) + wob * 0.6 * np.sin(t * g.uniform(21, 30) + g.uniform(0, 6)))
    # Круглые концы: два кольца сходятся куполом.
    a, b = p[0] - p[1], p[-1] - p[-2]
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    ra, rb = rr[0], rr[-1]
    P = np.vstack([p[0] + a * ra * 0.62, p[0] + a * ra * 0.42, p, p[-1] + b * rb * 0.42, p[-1] + b * rb * 0.62])
    R = np.r_[ra * 0.42, ra * 0.80, rr, rb * 0.80, rb * 0.42]
    c = hx(col) if isinstance(col, int) else np.asarray(col, float)
    C = [c * g.uniform(0.97, 1.03) for _ in P]
    if ends is not None:
        C[0] = C[-1] = hx(ends)
    return m.limbs(P, R, C, n, kind, k=k, sq=sq)


def leaf(m, at, l, w, col, yaw=0.0, lift=0.0, th=0.014, bend=0.0):
    """Пухлый листок: лежит вдоль x от черешка."""
    line = rom([[0, 0], [l * 0.35, w * 0.5], [l * 0.78, w * 0.36], [l, 0], [l * 0.78, -w * 0.36], [l * 0.35, -w * 0.5]], 2)
    R = turn("y", yaw) @ turn("z", lift) @ turn("x", -90)
    m.plate(line, th, col, bev=0.45, R=R, t=at)
    if bend:
        P = m.P[-1]
        d = np.linalg.norm(P[:, [0, 2]] - np.asarray(at, float)[[0, 2]], axis=1) / l
        P[:, 1] -= bend * d * d
    return m


def stalk(m, pts, r, col, n=5):
    """Стебелёк или листик подешевле: кольца только в точках пути, концы сведены."""
    return m.limbs(pts, r, col, n)


SANDBAG = (0.75, 0.34, 0.40)  # та же коробка, что у вещи в game/src/defs/items.gd
NEW = ("sandbag", "p_sandbag")  # их в items.py нет: лепятся только здесь


def sandbag(size):
    """Холщовый мешок с песком лежит на боку: осел, снизу плоский, глухой край зашит плоским швом с ушками, по бокам швы. К горлу ткань
    идёт складками, горло коротко перетянуто верёвкой, а хвост за ней мягкий и неровный. Коробка заполнена, середина её - в нуле."""
    m = Kit(4)
    m.FINE = 1.0
    L, H, W = size
    N = 24
    th = np.arange(N) * 2 * np.pi / N  # 0 и пол-оборота - боковые швы, четверть - верх
    # (место, доля ширины, доля высоты, складки, подъём середины, увод вбок, насколько угловатое сечение)
    rows = [(-0.372, 0.74, 0.07, 0.00, -0.050, 0.012, 0.0), (-0.354, 0.84, 0.26, 0.00, -0.044, 0.010, 0.2), (-0.322, 0.92, 0.68, 0.00, -0.024, 0.008, 0.6), (-0.255, 0.98, 0.94, 0.00, -0.005, 0.004, 1.0), (-0.140, 1.00, 1.00, 0.00, 0.000, 0.000, 1.3),
            (0.000, 0.99, 0.985, 0.02, 0.000, -0.004, 1.3), (0.115, 0.97, 0.94, 0.07, -0.003, -0.004, 1.1), (0.195, 0.89, 0.83, 0.17, -0.010, 0.002, 0.8), (0.247, 0.66, 0.62, 0.27, -0.022, 0.010, 0.3), (0.276, 0.38, 0.38, 0.26, -0.034, 0.016, 0.0),
            (0.294, 0.23, 0.26, 0.10, -0.038, 0.020, 0.0), (0.310, 0.25, 0.27, 0.14, -0.042, 0.023, 0.0), (0.335, 0.40, 0.38, 0.30, -0.055, 0.028, 0.0), (0.362, 0.52, 0.42, 0.42, -0.074, 0.036, 0.0), (0.345, 0.26, 0.20, 0.30, -0.066, 0.032, 0.0), (0.318, 0.04, 0.04, 0.0, -0.050, 0.025, 0.0)]
    pleat = 0.5 + 0.5 * np.cos(th * 6 + 0.5 * np.sin(th * 2 + 1.0))  # 1 - ложбина
    uneven = 0.65 + 0.35 * np.sin(th * 3 + 0.8)
    V, C = [], []
    base = hx(0xC9A468)
    for i, (x, w, h, fold, up, off, box) in enumerate(rows):
        e = 2 / (2 + 1.3 * box)
        c, s = np.sign(np.cos(th)) * np.abs(np.cos(th)) ** e, np.sign(np.sin(th)) * np.abs(np.sin(th)) ** e
        full = np.clip(1 - abs(x + 0.09) / 0.30, 0, 1)
        lump = 1 + full * (0.030 * np.sin(th * 2 + x * 13) + 0.025 * np.sin(th * 3 - x * 21 + 2))  # песок осел комом
        r = lump * (1 - fold * pleat * uneven)
        z, y = c * w * W / 2 * r + off, s * h * H / 2 * r + up
        z += np.where(np.abs(np.cos(th)) > 0.999, np.sign(np.cos(th)) * 0.012 * (x < 0.25), 0)  # боковой шов чуть торчит
        y = np.where((y < -0.118) & (x < 0.27), -0.118 + (y + 0.118) * 0.35, y)  # лежит всем низом
        xx = np.full(N, x)
        if i < 2:
            xx = xx - 0.014 * np.abs(np.cos(th)) ** 3 + 0.010 * (1 - np.abs(np.cos(th)))  # ушки по углам
        if i in (12, 13, 14):
            xx = xx + (0.020 * np.sin(th * 2 + 0.6) + 0.013 * np.sin(th * 5)) * (0.4 if i == 12 else 1.0)  # край хвоста рваный
        V.append(np.stack([xx, y, z], 1))
        shade = 1 - 1.15 * fold * pleat * uneven - (0.20 if i < 2 else 0.0) - np.where(np.abs(np.cos(th)) > 0.999, 0.22 * (x < 0.25), 0)
        shade = shade * (1.04 if i in (12, 13) else 0.62 if i > 13 else 1.0) * (1 + 0.035 * np.sin(th * 2 + i * 1.7))
        C.append(base[None] * shade[:, None])
    V, C = np.concatenate(V), np.clip(np.concatenate(C), 0, 1)
    F = [f for i in range(len(rows) - 1) for j in range(N) for f in ([i * N + j, i * N + (j + 1) % N, (i + 1) * N + (j + 1) % N], [i * N + j, (i + 1) * N + (j + 1) % N, (i + 1) * N + j])]
    F += [[0, j + 1, j] for j in range(1, N - 1)]  # зашитый край
    e = (len(rows) - 1) * N
    F += [[e, e + j, e + j + 1] for j in range(1, N - 1)]  # и дно хвоста
    F = np.array(F)
    lo, hi = V.min(0), V.max(0)
    V = (V - (lo + hi) / 2) / (hi - lo) * [L, H, W]
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    if (fn * (V[F].mean(1) - [0, 0, 0]))[N * 6:N * 12].sum() < 0:
        F = F[:, ::-1]
    m.add(V, F, C, kind=33)
    ring = V[10 * N:11 * N]
    at, r = ring.mean(0), np.ptp(ring, axis=0)[1:].mean() / 2
    for q, tilt in ((-0.004, 84), (0.011, 95)):
        m.ring(at + [q, 0, 0], r + 0.004, 0.0105, 0x8E5F36, 11, 4, R=turn("z", tilt), k=0.8, kind=22)
    m.limbs([at + [0.004, r * 0.7, r * 0.6], at + [0.012, r * 0.5, r + 0.022], at + [0.020, -r * 0.6, r + 0.030]], [0.008, 0.008, 0.007], 0x8E5F36, 5, 22)
    return m


def heap2(cols, r=0.19, h=0.15, n=11, seed=1, size=(0.36, 0.46), su=9, sv=6):
    """Горка мягких круглых комьев: внизу кольцо, на нём кольцо поменьше, сверху один-два. Каждый ком своего тона."""
    m = Kit(seed)
    g = np.random.default_rng(seed)
    low, mid = round(n * 0.55), round(n * 0.30)
    spot = [(0, 0, 0.10, 1.35)]
    for k, count, rad, y, s in ((0, low, 0.66, 0.0, 1.0), (1, mid, 0.34, 0.42, 0.95), (2, n - low - mid, 0.09, 0.78, 0.86)):
        for i in range(count):
            a = (i + g.uniform(-0.18, 0.18)) * 2 * np.pi / max(count, 1) + k * 0.9
            spot.append((np.cos(a) * rad * g.uniform(0.92, 1.08), np.sin(a) * rad * g.uniform(0.92, 1.08), y, s))
    for i, (x, z, y, s) in enumerate(spot):
        e = r * g.uniform(*size) * s
        c = hx(cols[int(g.integers(len(cols)))]) * g.uniform(0.93, 1.08)
        fine = i > low  # нижние комья видны только боком
        boulder(m, [x * r, y * h + e * 0.78, z * r], [e * g.uniform(1.0, 1.16), e * g.uniform(0.80, 0.92), e * g.uniform(0.98, 1.10)], c, seed * 31 + i, su, sv if fine else sv - 1, 3, 0.8)
    for i in range(4):
        a, e = g.uniform(0, 6.28), r * g.uniform(0.09, 0.15)
        boulder(m, [np.cos(a) * r * 1.12, e * 0.7, np.sin(a) * r * 1.12], [e * 1.1, e * 0.85, e], cols[i % len(cols)], i, 7, 5, 1, 0.9)
    return m


def chunk(m, c, r, col, seed=1, n=18, rows=11, cuts=11, kind=0):
    """Камень из пластилина: шар, примятый с разных сторон ладонью, края сколов мягкие."""
    g = np.random.default_rng(seed)
    D = g.normal(size=(cuts, 3))
    D /= np.linalg.norm(D, axis=1, keepdims=True)
    i = len(m.P)
    boulder(m, [0, 0, 0], 1.0, col, seed, n, rows, 0, None, kind)
    V = m.P[i]
    for d, q in zip(D, g.uniform(0.66, 0.86, cuts)):
        x = V @ d - q
        V = V - np.outer(np.where(x > 0.09, x, np.where(x > -0.09, (x + 0.09) ** 2 / 0.36, 0)), d)
    F = np.asarray(m.F[i])
    F = F - F.min()
    N = np.zeros_like(V)
    P = V * np.asarray(r, float)
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    for a in range(3):
        np.add.at(N, F[:, a], fn)
    m.N[i] = N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-12)
    m.P[i] = np.asarray(c, float) + P
    return m.dark(i, 0.62)


def dots(m, spots, r, col, sq=0.6):
    for q, p in enumerate(spots):
        boulder(m, p, [r, r * sq, r], col, q + 1, 6, 4, 0, 0.9)
    return m


def powder(col, r=0.20, h=0.145, seed=1, grain=None):
    """Порошок: оплывшая горка в три мягких яруса и крупинки вокруг."""
    m = Kit(seed)
    n = 26
    a = np.arange(n) * 2 * np.pi / n
    rows = [(0.96, 0.0), (1.03, 0.07), (1.02, 0.18), (0.90, 0.31), (0.74, 0.38), (0.72, 0.52), (0.60, 0.64), (0.44, 0.70), (0.40, 0.84), (0.26, 0.97), (0.0, 1.02)]
    g = np.random.default_rng(seed)
    w = [g.uniform(0, 6.28) for _ in range(3)]
    V = [np.stack([np.cos(a) * r * q * (1 + 0.045 * np.sin(3 * a + w[0] + y * 3) + 0.022 * np.sin(5 * a + w[1])), np.full(n, y * h), -np.sin(a) * r * q * (1 + 0.045 * np.sin(3 * a + w[0] + y * 3) + 0.022 * np.sin(5 * a + w[1]))], 1) for q, y in rows]
    F = [f for i in range(len(rows) - 1) for j in range(n) for f in ([i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n], [i * n + j, (i + 1) * n + (j + 1) % n, (i + 1) * n + j])]
    F = [f for f in F if len({tuple(np.round(np.vstack(V)[q], 6)) for q in f}) == 3]
    m.add(np.vstack(V), F, hx(col))
    m.dark(0, 0.9)
    for q in range(9):
        b, d, e = g.uniform(0, 6.28), g.uniform(0.95, 1.18), g.uniform(0.055, 0.10)
        boulder(m, [math.cos(b) * r * d, e * r * 0.55, math.sin(b) * r * d], e * r, grain or col, q, 6, 4, 0, 0.9)
    return m


def bun(m, c, s, col, seed=1, n=14, rows=8, cuts=2, k=0.8, kind=0):
    return boulder(m, c, s, col, seed, n, rows, cuts, k, kind)


def dish(m, prof, col=CLAY, n=18, fill=None, y=0.0, r=0.0, kind=0):
    m.turned([0, 0, 0], prof, col, n, 23)
    if fill is not None:
        m.turned([0, y, 0], [(r, 0.0), (r * 0.55, 0.004), (0.0, 0.005)], fill, 14, kind)
        m.dark(len(m.P) - 1, 0.95)
    return m


BOWL = [(0.0, 0.0), (0.050, 0.0), (0.058, 0.008), (0.090, 0.034), (0.108, 0.062), (0.110, 0.074), (0.100, 0.079), (0.090, 0.070), (0.080, 0.044), (0.052, 0.018), (0.0, 0.012)]


def woods(o):
    n = {}
    # Палка: толстая кривоватая колбаска с сучком и светлыми срезами.
    m = Kit(1)
    roll(m, [[-0.43, 0.040, 0.012], [-0.20, 0.046, -0.022], [0.05, 0.040, 0.016], [0.26, 0.046, -0.010], [0.43, 0.040, 0.020]], [0.040, 0.037, 0.040, 0.034, 0.031], BARK_, 10, 4, 0.08, 12, 3, CUT)
    roll(m, [[0.08, 0.045, 0.01], [0.15, 0.062, 0.060], [0.20, 0.066, 0.105]], [0.026, 0.023, 0.020], BARK_, 8, 2, 0.05, 12, 5, CUT)
    for x, z in ((-0.29, 0.030), (0.30, 0.022)):
        m.ring([x, 0.044, 0], 0.036, 0.009, hx(BARK_) * 0.88, 9, 5, R=turn("z", 90), kind=12)
    n["stick"] = m
    # Хворост: пять разных палок, перехваченных дважды.
    m = Kit(2)
    for q, (x, y, r) in enumerate(((-0.062, 0.036, 0.034), (0.002, 0.036, 0.036), (0.064, 0.034, 0.032), (-0.032, 0.092, 0.033), (0.034, 0.093, 0.034))):
        s = (-1) ** q * 0.010
        roll(m, [[x + s, y, -0.27 - 0.02 * (q % 3)], [x - s, y + 0.003, 0], [x + s, y, 0.27 + 0.02 * ((q + 1) % 3)]], [r, r * 1.04, r * 0.92], (BARK_, 0xB98148, 0x94623A)[q % 3], 9, 3, 0.05, 19, q + 1, CUT)
    for z in (-0.13, 0.13):
        for e in (0, 0.022):
            m.ring([0, 0.064, z + e], 0.100, 0.013, ROPE, 16, 6, R=turn("x", 90), k=0.6)
            m.P[-1][:, 1] = 0.064 + (m.P[-1][:, 1] - 0.064) * 0.80
    n["firewood"] = m
    # Клин.
    m = Kit(1).rbox([0, 0.029, 0], [0.190, 0.058, 0.070], 0xD9A05C, 0.013, kind=12, k=0.2)
    P = m.P[0]
    P[:, 1] *= np.interp(P[:, 0], [-0.095, -0.05, 0.095], [1.0, 0.96, 0.26])
    P[:, 2] *= np.interp(P[:, 0], [-0.095, 0.095], [1.04, 0.90])
    n["wedge"] = m
    # Ветка с листвой и лапник: толстый стебель, по бокам пухлые листья-колбаски, приведено к кубу.
    S = np.array([0.95, 0.12, 1.0])
    for k, kind, cols in (("p_bough", 1, (0x7FB13C, 0x8FC246, 0x6DA034)), ("p_bough_fir", 2, (0x3F9468, 0x4CA576, 0x348259))):
        m = Kit(3)
        m.limbs([[0, 0, -0.485], [0.012, 0.004, -0.10], [0, 0, 0.36]], [0.028, 0.024, 0.012], BARK_, 7, 10)
        rows = 6 if kind == 1 else 9
        for q in range(rows):
            t = q / (rows - 1)
            z = -0.36 + 0.68 * t
            l = (0.44 if kind == 1 else 0.50) * (1 - 0.48 * t)
            w = (0.088 if kind == 1 else 0.056) * (1 - 0.30 * t)
            for e in (-1, 1):
                a = np.array([e * 0.012, 0.012 + 0.012 * ((q + (e > 0)) % 2), z + 0.02 * e])
                d = np.array([e * 0.90, -0.05, 0.52])
                d /= np.linalg.norm(d)
                m.limbs([a + d * l * 0.05, a + d * l * 0.36, a + d * l * 0.72, a + d * l * 0.97], [w * (0.30 if kind == 1 else 0.50), w * 1.02, w * 0.98, w * (0.42 if kind == 1 else 0.62)], cols[(q * 2 + (e > 0)) % 3], 5 if kind == 2 else 6, kind, k=0.9, sq=1.0 if kind == 2 else 0.5)
        # Изнанка: ряд потемнее в промежутках, чтобы скат из веток не просвечивал.
        for q in range(rows - 1):
            t = (q + 0.5) / (rows - 1)
            l = (0.47 if kind == 1 else 0.50) * (1 - 0.48 * t)
            w = (0.094 if kind == 1 else 0.056) * (1 - 0.30 * t)
            for e in (-1, 1):
                a = np.array([e * 0.010, -0.020, -0.36 + 0.68 * t])
                d = np.array([e * 0.94, -0.03, 0.42])
                d /= np.linalg.norm(d)
                m.limbs([a + d * l * 0.05, a + d * l * 0.40, a + d * l * 0.96], [w * 0.40, w * 1.05, w * 0.55], hx(cols[(q + (e > 0)) % 3]) * 0.86, 5, kind, k=0.8, sq=0.5)
        m.limbs([[0, 0.008, 0.30], [0, 0.004, 0.38], [0, 0, 0.475]], [0.020, 0.052 if kind == 1 else 0.034, 0.016], cols[1], 6, kind, k=0.9)
        for i in range(len(m.P)):
            P, N = m.P[i], m.N[i]
            P[:, 1] = np.clip(P[:, 1], -0.060, 0.060)
            m.P[i] = P / S
            N = N / S
            m.N[i] = N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-9)
        n[k] = m
    return n


def earths(o):
    n = {}
    for k, c, q in (
        ("dirt", (0x9A6440, 0xAD744B, 0x885536), 11),
        ("mud", (0x6E4C36, 0x7E5940, 0x5F402D), 10),
        ("clay", (0xC9764A, 0xD6875A, 0xBC6A40), 9),
        ("sand", (0xF0D79C, 0xE6C984, 0xF7E2B0), 11),
        ("snow", (0xF6F9FD, 0xE6EEF8, 0xFFFFFF), 10),
        ("gravel", (0xB4ADA2, 0xC9C2B6, 0x9D978E, 0xBDB3A3), 15),
        ("mortar", (0xC9C4BA, 0xD6D1C7), 9),
    ):
        n[k] = heap2(c, n=q, seed=len(k) + q, size=(0.36, 0.46) if q < 15 else (0.27, 0.37), su=9, sv=6 if q < 15 else 5).fit(o[k])
    # Булыжник: окатанный, но с ясными мягкими сколами.
    n["stone"] = chunk(Kit(5), [0, 0, 0], [0.130, 0.100, 0.115], 0xBDB6AA, 21).fit(o["stone"])
    for k, c, base in (("copper", (0xE08A52, 0x5FAE94), 0xBDB6AA), ("tin", (0xC9CCD8, 0xDADDE6), 0xA9A39A), ("iron", (0xC06A48, 0x9AA7B5), 0xBDB6AA), ("gold", (GOLD, 0xF8D265), 0xBDB6AA), ("coal", (0x3B3840, 0x2E2B33), 0x8A8490), ("sulfur", (0xECDF55, 0xF4EA7C), 0xBDB6AA), ("saltpeter", (0xFAF5EA, 0xEFE7D6), 0xA9A39A)):
        m = chunk(Kit(11), [0, 0, 0], [0.115, 0.092, 0.100], base, 13)
        for q, (d, e) in enumerate((((0.55, 0.62, 0.42), 0.050), ((-0.62, 0.40, 0.55), 0.042), ((0.05, 0.50, -0.80), 0.046), ((-0.25, 0.92, -0.05), 0.038), ((0.90, -0.05, -0.30), 0.038), ((0.10, 0.15, 0.95), 0.036), ((-0.90, 0.10, -0.25), 0.034))):
            chunk(m, np.array(d) * [0.100, 0.080, 0.088], [e, e * 0.84, e], c[q % 2], q + 2, 10, 7, 5, 16 if k in ("copper", "gold", "tin") else 0)
        n[f"ore_{k}"] = m.fit(o[f"ore_{k}"])
    m = Kit(3)
    for q, (x, y, z, e, a) in enumerate(((-0.030, 0.030, 0.006, 0.058, 14), (0.036, 0.024, 0.022, 0.046, 50), (0.010, 0.022, -0.040, 0.042, 30), (0.004, 0.072, 0.0, 0.044, 65), (-0.046, 0.016, 0.048, 0.030, 20), (0.062, 0.014, -0.026, 0.026, 75))):
        m.rbox([x, y, z], [e, e, e], hx(0xE4C255) * (0.94 + 0.05 * (q % 3)), e * 0.17, R=turn("y", a) @ turn("x", 8 * (q % 3) - 6), kind=16, k=0.2)
    n["pyrite"] = m.fit(o["pyrite"])
    for k, parts in (
        ("pebble", (([0, 0.030, 0], [0.058, 0.037, 0.047], 0xBDB6AA, 3), ([0.084, 0.022, 0.050], [0.038, 0.026, 0.033], 0xA9A39A, 4), ([-0.030, 0.016, 0.068], [0.024, 0.017, 0.022], 0xCFC8BB, 5))),
        ("flint", (([0, 0.05, 0], [0.076, 0.050, 0.056], 0x5F6570, 8), ([0.092, 0.030, 0.040], [0.047, 0.030, 0.034], 0x767D88, 9))),
        ("charcoal", (([0, 0.048, 0], [0.074, 0.050, 0.060], 0x3A3742, 8), ([0.082, 0.032, 0.050], [0.042, 0.034, 0.038], 0x46424E, 9), ([-0.060, 0.030, 0.070], [0.038, 0.030, 0.034], 0x322F39, 2))),
    ):
        m = Kit(6)
        for q, (c, s, col, sd) in enumerate(parts):
            boulder(m, c, s, col, sd, 14 if q == 0 else 11, 9 if q == 0 else 7, 5, 0.65)
        n[k] = m.fit(o[k])
    for k, c, g in (("ash", 0x9C9894, 0xB4B0AB), ("lime", 0xF1ECE0, None), ("salt", 0xF8F7F3, None), ("flour", 0xF7EEDC, None), ("gunpowder", 0x413E45, 0x57535C), ("grain", 0xE6BE5E, 0xF0CE78)):
        n[k] = powder(c, seed=len(k), grain=g).fit(o[k])
    # Зерно: сверху видны сами зёрнышки.
    g = np.random.default_rng(5)
    m = n["grain"]
    lo, hi = m.arrays()[0].min(0), m.arrays()[0].max(0)
    c, r, h = (lo + hi) / 2, (hi[0] - lo[0]) / 2 * 0.86, hi[1] - lo[1]
    for q in range(26):
        a, d = g.uniform(0, 6.28), math.sqrt(g.uniform(0.0, 0.85))
        y = lo[1] + h * float(np.interp(d, [0, 0.25, 0.45, 0.70, 0.95, 1.0], [1.0, 0.92, 0.74, 0.48, 0.20, 0.0]))
        boulder(m, [c[0] + math.cos(a) * r * d, y, c[2] + math.sin(a) * r * d], np.roll([0.020, 0.012, 0.012], 0 if q % 2 else 2), (0xF3D582, 0xD9AC48, 0xEBC767)[q % 3], q, 5, 4, 0, 0.9)
    m = heap2((0x5F8A3E, 0x6E9A48, 0x4F7A34), 0.10, 0.07, 14, 7, (0.28, 0.36), 8, 5)
    n["tea"] = m.fit(o["tea"])
    return n


def soft_goods(o):
    n = {}
    # Волокно: сноп толстых стеблей, туго стянутый посередине.
    m = Kit(2)
    g = np.random.default_rng(4)
    for q in range(17):
        a, d = q * 2.4, 0.030 * math.sqrt(q / 17 + 0.04)
        y, z = math.cos(a) * d, math.sin(a) * d
        e = g.uniform(0.92, 1.08)
        stalk(m, [[-0.150 * e, y * 2.0 + g.uniform(-0.004, 0.004), z * 2.1], [-0.05, y * 1.05, z * 1.05], [0.05, y * 1.05, z * 1.05], [0.150 * e, y * 2.0, z * 2.1 + g.uniform(-0.004, 0.004)]], [0.0074, 0.0088, 0.0088, 0.0068], (0xC2C878, 0xD6D691, 0xAFBA66)[q % 3], 6)
    for x in (-0.014, 0.0, 0.014):
        m.ring([x, 0, 0], 0.036, 0.0088, 0xB5452F, 12, 5, R=turn("z", 90), k=0.7)
    n["fiber"] = m.fit(o["fiber"], s=1.15)
    # Катушка ниток.
    m = Kit(1)
    for y in (0.0, 0.072):
        m.turned([0, y, 0], [(0.0, 0.0), (0.036, 0.0), (0.041, 0.006), (0.036, 0.012), (0.0, 0.012)], HAFT, 14, 25)
    m.turned([0, 0, 0], [(0.027, 0.012), (0.036, 0.018), (0.037, 0.042), (0.036, 0.066), (0.027, 0.072)], 0xF1E8D4, 14, 22)
    for q in range(5):
        m.ring([0, 0.019 + q * 0.0115, 0], 0.0345, 0.0062, hx(0xF6EEDC) * (1 - 0.05 * (q % 2)), 14, 5, R=turn("z", 3), k=0.7, kind=22)
    roll(m, [[0.036, 0.060, 0.010], [0.050, 0.030, 0.030], [0.062, 0.006, 0.048], [0.088, 0.005, 0.050]], 0.0050, 0xF1E8D4, 5, 2, 0.0, 22)
    n["thread"] = m
    # Моток проволоки.
    m = Kit(1)
    for q in range(5):
        m.ring([0.002 * (q % 2), 0.010 + q * 0.014, 0], 0.054, 0.0088, hx(0xE08A52) * (1 - 0.07 * (q % 2)), 16, 6, R=turn("z", 2 if q % 2 else -2), kind=16, k=0.75)
    for a in (0.6, 2.7, 4.8):
        c, s = math.cos(a) * 0.054, math.sin(a) * 0.054
        m.ring([c, 0.038, s], 0.040, 0.0050, 0xB5633A, 10, 4, R=turn("y", -math.degrees(a)) @ turn("x", 90), kind=16)
        d = m.P[-1] - [c, 0, s]
        out = d @ [math.cos(a), 0, math.sin(a)]
        m.P[-1] -= np.outer(out * 0.62, [math.cos(a), 0, math.sin(a)])
    n["wire"] = m.fit(o["wire"])
    # Перо: пухлая пластинка с толстым стержнем и зубцами.
    m = Kit(1)
    m.plate(rom([[-0.050, 0.0], [-0.034, 0.024], [0.010, 0.030], [0.022, 0.022], [0.034, 0.030], [0.080, 0.024], [0.120, 0.004], [0.084, -0.018], [0.040, -0.024], [0.030, -0.017], [0.016, -0.025], [-0.030, -0.021]], 2), 0.012, 0xF4EEE0, bev=0.45, R=turn("x", -90), t=[0, 0.012, 0])
    m.plate(rom([[0.072, 0.017], [0.122, 0.004], [0.078, -0.013], [0.060, 0.002]], 2), 0.0135, 0x8FA3B5, bev=0.45, R=turn("x", -90), t=[0, 0.012, 0])
    roll(m, [[-0.110, 0.010, 0.002], [-0.02, 0.019, 0.0], [0.095, 0.018, -0.002]], [0.0062, 0.0055, 0.0030], 0xD9CDB2, 5, 2, 0.0)
    n["feather"] = m
    # Гвозди.
    m = Kit(1)
    for q, (x, z, a) in enumerate(((-0.030, 0.020, 18), (0.020, -0.026, 74), (0.034, 0.030, -40), (-0.012, -0.004, 128))):
        R = turn("y", a)
        y = 0.012 + 0.012 * (q > 1)
        c = np.array([x, y, z])
        d = R @ np.array([1.0, 0, 0])
        m.limbs([c - d * 0.060, c + d * 0.030, c + d * 0.066], [0.0086, 0.0080, 0.0024], 0xA9B4C0, 7, 16)
        m.turned(c - d * 0.062, [(0.0, -0.006), (0.015, -0.006), (0.018, 0.0), (0.015, 0.006), (0.0, 0.006)], 0xB9C4CF, 9, 16, R=R @ turn("z", -90))
    n["nails"] = m
    # Кость.
    m = Kit(1)
    roll(m, [[-0.105, 0.028, 0], [0, 0.023, 0.006], [0.105, 0.028, 0]], [0.021, 0.016, 0.021], 0xF6ECD6, 9, 3, 0.02, 0)
    for s in (-1, 1):
        for z in (-1, 1):
            boulder(m, [s * 0.122, 0.028, z * 0.020], [0.024, 0.023, 0.023], 0xF6ECD6, 1, 9, 6, 0, 0.9)
    n["bone"] = m
    # Шкура: пухлая, с лапами и тёмной полосой по хребту.
    m = Kit(9)
    line = rom([[0.30, 0.055], [0.33, 0.0], [0.30, -0.055], [0.17, -0.075], [0.20, -0.20], [0.13, -0.225], [0.07, -0.125], [-0.08, -0.125], [-0.15, -0.225], [-0.22, -0.195], [-0.18, -0.075], [-0.27, -0.03], [-0.33, 0.0], [-0.27, 0.03], [-0.18, 0.075], [-0.22, 0.195], [-0.15, 0.225], [-0.08, 0.125], [0.07, 0.125], [0.13, 0.225], [0.20, 0.20], [0.17, 0.075]], 2)
    m.plate(line, 0.040, 0xB9794A, bev=0.45, R=turn("x", -90), t=[0, 0.020, 0])
    m.plate(rom([[0.22, 0.0], [0.10, 0.045], [-0.12, 0.048], [-0.24, 0.0], [-0.12, -0.048], [0.10, -0.045]], 2), 0.018, 0x8F5832, bev=0.45, R=turn("x", -90), t=[0, 0.040, 0])
    n["hide"] = m
    m = Kit(3)
    for q, (x, y, z, r) in enumerate(((0, 0.065, 0, 0.075), (0.068, 0.052, 0.022, 0.054), (-0.064, 0.052, 0.030, 0.054), (0.024, 0.050, -0.060, 0.052), (-0.036, 0.055, -0.044, 0.050), (-0.010, 0.050, 0.068, 0.050), (0.026, 0.108, 0.012, 0.052), (-0.034, 0.104, -0.010, 0.048), (0.082, 0.040, -0.034, 0.038))):
        boulder(m, [x, y, z], r, (0xFBF6EA, 0xF3ECDC)[q % 2], q, 10, 6, 0, 0.9)
    n["wool"] = m.fit(o["wool"])
    # Мешочек семян.
    m = Kit(3)
    m.turned([0, 0, 0], [(0.0, 0.0), (0.036, 0.0), (0.056, 0.014), (0.062, 0.040), (0.050, 0.070), (0.026, 0.088), (0.021, 0.094), (0.030, 0.106), (0.036, 0.122), (0.024, 0.120), (0.0, 0.110)], 0xD0AE78, 14, 22)
    for y in (0.088, 0.096):
        m.ring([0, y, 0], 0.024, 0.0062, 0xB5452F, 11, 5, k=0.7)
    roll(m, [[0.026, 0.092, 0.004], [0.044, 0.080, 0.020], [0.052, 0.056, 0.036]], 0.0050, 0xB5452F, 5, 2, 0.0)
    n["seeds"] = m
    # Мешок с песком - вещью в руках и деталью: одна лепка, деталь приведена к кубу 1x1x1.
    n["sandbag"] = sandbag(SANDBAG).turn(np.eye(3), 1.0, (0, SANDBAG[1] / 2, 0))
    n["p_sandbag"] = unit_of(sandbag(SANDBAG), SANDBAG)
    # Сноп соломы на крышу.
    m = Kit(2)
    for q in range(19):
        a, d = q * 2.4, 0.062 * math.sqrt(q / 19 + 0.03)
        y, z = math.cos(a) * d, math.sin(a) * d
        e = 0.92 + 0.10 * ((q * 7) % 5) / 4
        stalk(m, [[-0.25 * e, y * 1.35, z * 1.45], [-0.06, y * 0.95, z * 0.95], [0.06, y * 0.95, z * 0.95], [0.25 * e, y * 1.35, z * 1.45]], [0.0110, 0.0128, 0.0128, 0.0105], (0xEBC667, 0xDDB252, 0xF3D582)[q % 3])
    for x in (-0.022, 0.0, 0.022):
        m.ring([x, 0, 0], 0.068, 0.0125, 0xB5452F, 14, 5, R=turn("z", 90), k=0.7)
    n["thatch"] = m.fit(o["thatch"])
    return n


def food(o):
    n = {}
    for k, c, r in (("apple", 0xDC4B3B, 0.052), ("tomato", 0xE5552F, 0.052), ("orange", 0xF39C35, 0.052)):
        if k not in o:
            continue
        m = Kit(2).turned([0, 0, 0], path([(0.0, -r * 0.80), (r * 0.30, -r * 0.92), (r * 0.62, -r * 0.82), (r * 0.90, -r * 0.46), (r * 1.01, -r * 0.05), (r * 1.00, r * 0.32), (r * 0.84, r * 0.66), (r * 0.56, r * 0.86), (r * 0.30, r * 0.86), (r * 0.12, r * 0.74), (0.0, r * 0.64)], 2).clip([0, -1]), c, 20)
        m.dark(0, 0.8)
        if k == "apple":
            roll(m, [[0, r * 0.62, 0], [r * 0.06, r * 0.95, 0], [r * 0.20, r * 1.28, 0]], [0.0062, 0.0062, 0.0082], 0x7A5230, 7, 2, 0.0)
            leaf(m, [r * 0.08, r * 1.02, 0], r * 0.95, r * 0.52, 0x7FB449, 0, 16, 0.010, 0.006)
        elif k == "tomato":
            for q in range(5):
                leaf(m, [0, r * 0.80, 0], r * 0.66, r * 0.26, 0x7FB449, q * 72, 10, 0.008, 0.012)
            roll(m, [[0, r * 0.72, 0], [r * 0.05, r * 1.12, 0]], [0.0062, 0.0070], 0x6E9A48, 7)
        else:
            m.turned([0, r * 0.68, 0], [(0.012, 0.0), (0.008, 0.007), (0.0, 0.008)], 0x7FA548, 7)
        n[k] = m.fit(o[k], s=1.0)
    # Тесто, сыр, воск, смола, лёд, жир - каждому своя форма.
    m = bun(Kit(4), [0, 0.056, 0], [0.105, 0.060, 0.090], 0xF3E6C8, 3, 16, 9, 0)
    m.limbs(path([[-0.070, 0.098, -0.030], [0.0, 0.120, 0.004], [0.070, 0.098, 0.034]], 2), [0.010, 0.014, 0.015, 0.014, 0.010], 0xF9EFD8, 7, 0, sq=0.55)
    boulder(m, [0.098, 0.022, 0.066], [0.034, 0.024, 0.032], 0xF3E6C8, 1, 9, 5, 0, 0.9)
    n["dough"] = m
    m = Kit(4).plate(rom([[-0.105, -0.075], [0.085, -0.070], [0.105, -0.050], [-0.060, 0.085], [-0.105, 0.080]], 2), 0.088, 0xF6CF58, bev=0.20, R=turn("x", -90), t=[0, 0.044, 0])
    m.plate(rom([[-0.115, -0.082], [-0.092, -0.084], [-0.092, 0.088], [-0.115, 0.088]], 1), 0.094, 0xE2A63A, bev=0.2, R=turn("x", -90), t=[0, 0.044, 0])
    for q, (x, y, z, r) in enumerate(((-0.030, 0.088, 0.020, 0.018), (0.020, 0.088, 0.048, 0.013), (-0.066, 0.088, -0.024, 0.012), (-0.010, 0.030, 0.070, 0.014), (0.040, 0.056, 0.070, 0.016), (-0.05, 0.062, 0.073, 0.010))):
        R = np.eye(3) if y > 0.08 else turn("x", 90)
        m.turned([x, y, z], [(r * 1.15, -0.002), (r, 0.0018), (r * 0.5, 0.0005), (0.0, 0.0)], 0xD9A234, 9, 0, R=R)
    n["cheese"] = m.fit(o["cheese"])
    m = Kit(4).rbox([0, 0.030, 0], [0.190, 0.060, 0.150], 0xE9B23C, 0.018)
    for i in range(5):
        for j in range(4):
            x, z = -0.072 + i * 0.036, -0.047 + j * 0.031 + 0.0155 * (i % 2)
            if z < 0.062:
                m.turned([x, 0.058, z], [(0.0185, 0.0), (0.0185, 0.007), (0.0140, 0.0105), (0.0110, 0.003), (0.0, 0.002)], 0xF6CB57, 6, 0, R=turn("y", 0))
    boulder(m, [0.090, 0.012, 0.074], [0.026, 0.013, 0.022], 0xF0A92E, 1, 9, 5, 0, 0.9, 16)
    n["wax"] = m.fit(o["wax"])
    m = Kit(4)
    for q, (x, z, r) in enumerate(((0, 0, 0.064), (0.074, 0.030, 0.040), (-0.058, 0.044, 0.034), (0.026, -0.066, 0.026))):
        m.turned([x, 0, z], [(0.0, 0.0), (r * 0.92, 0.0), (r * 1.02, r * 0.30), (r * 0.86, r * 0.78), (r * 0.46, r * 1.22), (r * 0.14, r * 1.52), (0.0, r * 1.60)], (0xE8962C, 0xF0A838)[q % 2], 13, 16)
    n["resin"] = m.fit(o["resin"], s=1.0)
    m = Kit(4).rbox([-0.020, 0.052, 0.004], [0.118, 0.100, 0.110], 0xC4E6F4, 0.026, R=turn("y", 14) @ turn("z", 5), kind=16)
    m.rbox([0.070, 0.034, 0.034], [0.072, 0.064, 0.070], 0xD9F0F9, 0.020, R=turn("y", -24), kind=16).rbox([0.026, 0.022, -0.068], [0.050, 0.044, 0.050], 0xB6DDEF, 0.015, R=turn("y", 38), kind=16)
    n["ice"] = m.fit(o["ice"])
    m = Kit(4)
    for q, (y, s) in enumerate(((0.030, 1.0), (0.078, 0.86))):
        m.rbox([0.006 * q, y, 0.004 * q], [0.190 * s, 0.054, 0.140 * s], (0xF6EBD2, 0xFBF3E0)[q], 0.025, R=turn("y", 7 * q))
    m.rbox([0, 0.055, 0.0], [0.176, 0.016, 0.128], 0xE9A892, 0.007)
    n["fat"] = m.fit(o["fat"])
    # Ягоды горкой с листиками.
    m = Kit(3)
    for q in range(13):
        k = 0 if q < 7 else 1 if q < 11 else 2
        a = (q * 0.898 if k == 0 else (q - 7) * 1.57 + 0.5 if k == 1 else (q - 11) * 3.14 + 0.3)
        d = ((0.060, 0.034, 0.012)[k]) * (1.0 if q else 0.0)
        r = 0.0235
        boulder(m, [math.cos(a) * d, r * 0.92 + (0, 0.034, 0.066)[k], math.sin(a) * d], r, (0xD23550, 0xB82844, 0xDF4A60)[q % 3], q, 9, 6, 0, 0.95)
    dots(m, [[math.cos(q * 1.57 + 0.5) * 0.036, 0.083 + 0.002, math.sin(q * 1.57 + 0.5) * 0.036] for q in range(4)], 0.0058, 0x5E8A3A)
    for a in (20, 150, 265):
        c = math.radians(a)
        leaf(m, [math.cos(c) * 0.050, 0.012, -math.sin(c) * 0.050], 0.062, 0.038, 0x7FB449, a, 8, 0.010, 0.006)
    n["berries"] = m
    # Грибы-боровички.
    m = Kit(1)
    for x, z, s, t in ((0, 0, 1.0, 0), (0.066, 0.034, 0.62, 12)):
        R = turn("z", -t)
        c = np.array([x, 0, z])
        m.turned(c, [(0.0, 0.0), (0.020 * s, 0.0), (0.027 * s, 0.010 * s), (0.025 * s, 0.034 * s), (0.018 * s, 0.058 * s), (0.018 * s, 0.072 * s)], 0xF4E6C6, 12, 0, R=R)
        m.turned(c, [(0.018 * s, 0.062 * s), (0.044 * s, 0.058 * s), (0.056 * s, 0.064 * s), (0.060 * s, 0.076 * s), (0.050 * s, 0.098 * s), (0.028 * s, 0.113 * s), (0.0, 0.117 * s)], 0xB5713F, 15, 0, R=R)
        m.turned(c + R @ np.array([0, 0.0585 * s, 0]), [(0.050 * s, 0.002), (0.018 * s, 0.0)], 0xEED9A8, 15, 0, R=R @ turn("x", 180))
    n["mushroom_item"] = m
    # Морковь.
    m = Kit(1)
    x = np.linspace(-0.10, 0.075, 10)
    r = np.interp(x, [-0.10, -0.04, 0.03, 0.062, 0.075], [0.006, 0.017, 0.0275, 0.029, 0.020]) * (1 + 0.05 * np.cos(np.arange(10) * math.pi))
    m.limbs(np.c_[x, np.full(10, 0.029), 0.006 * np.sin(x * 14)], r, 0xF08A35, 12)
    for q, (h, z, l) in enumerate(((0.030, 0.0, 0.080), (0.006, 0.026, 0.070), (0.010, -0.026, 0.072), (0.050, 0.014, 0.056))):
        roll(m, [[0.076, 0.029, 0], [0.076 + l * 0.5, 0.029 + h * 0.8, z * 0.7], [0.076 + l, 0.029 + h, z * 1.5]], [0.0060, 0.0105, 0.0085], (0x7FB449, 0x8FC457)[q % 2], 6, 2, 0.12, 0, q)
    n["carrot"] = m
    m = Kit(2)
    for q, (c, s) in enumerate((([0, 0.036, 0], [0.060, 0.038, 0.044]), ([0.072, 0.029, 0.042], [0.044, 0.030, 0.036]), ([-0.012, 0.024, 0.070], [0.034, 0.025, 0.028]))):
        boulder(m, c, s, (0xD0A668, 0xC79B5C, 0xDAB277)[q], q + 3, 13, 8, 3, 0.75)
        dots(m, [np.array(c) + np.array(d) * s for d in ((0.45, 0.82, 0.30), (-0.50, 0.74, -0.35), (-0.15, 0.70, 0.66))], 0.0052, 0x9A7038, 0.5)
    n["potato"] = m
    # Кукуруза: зёрна рядами, листья отогнуты.
    m = Kit(1)
    N, R_ = 20, 23
    a = np.arange(N) * 2 * math.pi / N
    x = np.linspace(-0.075, 0.110, R_)
    r0 = np.interp(x, [-0.075, -0.05, 0.02, 0.085, 0.110], [0.018, 0.029, 0.031, 0.020, 0.004])
    V = np.concatenate([np.stack([np.full(N, q), np.cos(a) * w, np.sin(a) * w], 1) for q, w in zip(x, [r0[i] * (1.0 + 0.10 * (np.arange(N) % 2) * (i % 2) - 0.05) for i in range(R_)])])
    F = [f for i in range(R_ - 1) for j in range(N) for f in ([i * N + j, (i + 1) * N + j, (i + 1) * N + (j + 1) % N], [i * N + j, (i + 1) * N + (j + 1) % N, i * N + (j + 1) % N])]
    c = np.array([hx(0xF9D24A) if (i % 2 and j % 2) else hx(0xE3AE2C) for i in range(R_) for j in range(N)])
    T = V[np.array(F[N * 16])]
    if np.cross(T[1] - T[0], T[2] - T[0]) @ (T.mean(0) * [0, 1, 1]) < 0:
        F = [f[::-1] for f in F]
    m.add(V + [0, 0.034, 0], F, c)
    for q, s in ((0x9CC257, -1), (0x86B048, 1), (0x92BA50, 0)):
        roll(m, [[-0.090, 0.030, s * 0.010], [-0.030, 0.026 - 0.008 * (s == 0), s * 0.034], [0.040, 0.016, s * 0.050]], [0.014, 0.026, 0.007], q, 7, 2, 0.02, 0, 3, sq=0.42)
    roll(m, [[-0.085, 0.032, 0], [-0.125, 0.034, 0.002]], [0.012, 0.010], 0x9CC257, 7)
    n["corn"] = m
    # Капуста: кочан и отогнутые листья.
    m = Kit(1)
    boulder(m, [0, 0.082, 0], [0.074, 0.076, 0.074], 0xCFE39C, 2, 14, 9, 0, 0.8)
    for q in range(7):
        b = q * 2 * math.pi / 7 + 0.3
        low = q % 2
        R = turn("y", 90 - math.degrees(b)) @ turn("x", 26 if low else 8)
        i = len(m.P)
        boulder(m, [0, 0, 0], [0.052, 0.062, 0.017], (0x94BE5A, 0xA6CC6A)[low], 1, 12, 8, 0, 0.9)
        P = m.P[i]
        P[:, 2] -= 0.55 * (P[:, 0] ** 2 / 0.052 + 0.5 * P[:, 1] ** 2 / 0.062) - 0.006 * (P[:, 1] > 0.045)
        m.P[i], m.N[i] = P @ R.T + [math.cos(b) * (0.076 + 0.012 * low), 0.062 - 0.012 * low, math.sin(b) * (0.076 + 0.012 * low)], m.N[i] @ R.T
    n["cabbage"] = m
    # Тыква: восемь пухлых долек.
    m = Kit(1)
    N = 32
    a = np.arange(N) * 2 * math.pi / N
    prof = [(0.018, 0.012), (0.075, 0.000), (0.120, 0.022), (0.145, 0.065), (0.148, 0.105), (0.128, 0.150), (0.085, 0.180), (0.040, 0.183), (0.012, 0.172)]
    g = 1 - 0.105 * (1 - np.abs(np.sin(a * 4))) ** 1.6
    V = np.concatenate([np.stack([np.cos(a) * r * (g if r > 0.05 else 1), np.full(N, y), -np.sin(a) * r * (g if r > 0.05 else 1)], 1) for r, y in prof])
    F = [f for i in range(len(prof) - 1) for j in range(N) for f in ([i * N + j, i * N + (j + 1) % N, (i + 1) * N + (j + 1) % N], [i * N + j, (i + 1) * N + (j + 1) % N, (i + 1) * N + j])]
    lo, hi = hx(0xD9742A), hx(0xF6A03C)
    m.add(V, F, np.tile(lo + (hi - lo) * np.clip((g[:, None] - 0.90) * 10, 0, 1), (len(prof), 1)))
    m.dark(0, 0.8)
    roll(m, [[0, 0.170, 0], [0.006, 0.205, 0.002], [0.030, 0.232, 0.006]], [0.024, 0.017, 0.015], 0x7C8F45, 8, 2, 0.04, ends=0xB9C47A)
    n["pumpkin"] = m
    # Арбуз полосатый.
    m = Kit(1)
    N, R_ = 36, 17
    a, b = np.arange(N) * 2 * math.pi / N, np.linspace(0, math.pi, R_)
    V = np.concatenate([np.stack([np.sin(q) * np.cos(a) * 0.118, 0.118 + np.sin(q) * np.sin(a) * 0.118, np.full(N, math.cos(q) * 0.150)], 1) for q in b])
    F = [f for i in range(R_ - 1) for j in range(N) for f in ([i * N + j, (i + 1) * N + j, (i + 1) * N + (j + 1) % N], [i * N + j, (i + 1) * N + (j + 1) % N, i * N + (j + 1) % N]) if len({tuple(np.round(V[q], 6)) for q in f}) == 3]
    T = V[np.array(F[N * 6])]
    if np.cross(T[1] - T[0], T[2] - T[0]) @ (T.mean(0) - [0, 0.118, 0]) < 0:
        F = [f[::-1] for f in F]
    m.add(V, F, np.array([hx(0x3F7D3A) if (j + (i % 4 == 1)) % 6 < 3 else hx(0x8FC257) for i in range(R_) for j in range(N)]))
    m.dark(0, 0.85)
    roll(m, [[0, 0.120, 0.146], [0.010, 0.135, 0.170], [0.024, 0.136, 0.182]], [0.008, 0.0075, 0.007], 0x8A9A4C, 6)
    n["melon"] = m
    # Бананы гроздью.
    m = Kit(1)
    for q in range(4):
        s = (q - 1.5) * 0.030
        roll(m, [[s * 0.55, 0.066, 0.064], [s * 1.0, 0.058, 0.026], [s * 1.35, 0.032, -0.022], [s * 1.55, 0.020, -0.066]], [0.0090, 0.0185, 0.0190, 0.0085], (0xF6D046, 0xEFC23A)[q % 2], 8, 3, 0.02, 0, q, 0x7A5A2C)
    m.rbox([0, 0.070, 0.070], [0.056, 0.022, 0.024], 0xA9A244, 0.010)
    n["banana"] = m
    m = Kit(1)
    boulder(m, [0, 0.075, 0], [0.075, 0.075, 0.078], 0x7C5434, 2, 16, 10, 0, 0.8)
    for q in range(3):
        b = q * 2.094 + 0.5
        boulder(m, [math.cos(b) * 0.022, 0.132 + 0.006 * math.sin(b), 0.026 + math.sin(b) * 0.020], [0.0092, 0.0062, 0.0092], 0x3F2A1C, 1, 7, 4, 0, 0.9)
    for q in range(5):
        b = q * 1.256
        roll(m, [[math.cos(b) * 0.052, 0.118, math.sin(b) * 0.052], [math.cos(b) * 0.074, 0.080, math.sin(b) * 0.074], [math.cos(b + 0.2) * 0.068, 0.044, math.sin(b + 0.2) * 0.068]], [0.0045, 0.0070, 0.0045], 0x94683F, 5, 2, 0.05, 0, q)
    n["coconut"] = m
    # Тушка птицы.
    m = Kit(2)
    col = 0xF0C9A8
    boulder(m, [0, 0.062, 0.010], [0.078, 0.060, 0.100], col, 2, 16, 9, 0, 0.8)
    for s in (-1, 1):
        boulder(m, [s * 0.066, 0.052, 0.062], [0.032, 0.036, 0.054], hx(col) * 0.98, 1, 11, 7, 0, 0.8)
        m.limbs([[s * 0.066, 0.052, 0.110], [s * 0.060, 0.056, 0.145]], [0.014, 0.0125], CREAM, 8)
        boulder(m, [s * 0.060, 0.057, 0.152], [0.0185, 0.0165, 0.0165], CREAM, 1, 8, 5, 0, 0.9)
        roll(m, [[s * 0.066, 0.074, -0.040], [s * 0.092, 0.060, -0.010], [s * 0.078, 0.056, 0.022]], [0.020, 0.019, 0.012], hx(col) * 1.02, 8, 2, 0.0)
    n["poultry"] = m.fit(o["poultry"])
    m = Kit(1)
    for q, (x, z, a, t) in enumerate(((0, 0, 0, 74), (0.062, 0.020, 50, 80))):
        R = turn("y", a) @ turn("x", t)
        m.turned([x, 0.0285, z], path([(0.0, -0.034), (0.010, -0.0328), (0.0195, -0.0275), (0.0262, -0.0165), (0.0285, 0.0), (0.0258, 0.0155), (0.0190, 0.0285), (0.0100, 0.0372), (0.0, 0.040)], 2), (0xF8EBD6, 0xEFD4B2)[q], 15, 0, R=R)
    n["egg"] = m
    # Пирог: корзинка с защипами, начинка и решётка сверху.
    m = Kit(1)
    m.turned([0, 0, 0], [(0.0, 0.0), (0.088, 0.0), (0.098, 0.006), (0.118, 0.044), (0.106, 0.050), (0.0, 0.050)], 0xD9974E, 20)
    m.turned([0, 0.050, 0], [(0.104, 0.0), (0.060, 0.010), (0.0, 0.012)], 0xC4473D, 16, 16)
    for q in range(14):
        b = q * 2 * math.pi / 14
        boulder(m, [math.cos(b) * 0.112, 0.050, math.sin(b) * 0.112], [0.0245, 0.0150, 0.0200], hx(0xEDB667) * (0.97 + 0.05 * (q % 2)), 1, 7, 5, 0, 0.9)
        P = m.P[-1]
    for q in (-1, 0, 1):
        l = 0.100 if q == 0 else 0.084
        roll(m, [[-l, 0.060, q * 0.046], [0, 0.071, q * 0.046], [l, 0.060, q * 0.046]], 0.0125, 0xF0BF74, 6, 2, 0.0, sq=0.6)
        roll(m, [[q * 0.046, 0.066, -l], [q * 0.046, 0.079, 0], [q * 0.046, 0.066, l]], 0.0125, 0xE8B265, 6, 2, 0.0, sq=0.6)
    n["pie"] = m.fit(o["pie"], s=1.0)
    # Лечебная трава: пучок с сиреневыми колосками.
    m = Kit(1)
    for q in range(6):
        t = -0.42 + q * 0.168
        e = [math.sin(t) * 0.125, 0.034 + 0.010 * (q % 2), -0.085 - 0.020 * math.cos(t * 2)]
        stalk(m, [[math.sin(t) * 0.030, 0.020 + 0.010 * (q % 2), 0.085], [math.sin(t) * 0.040, 0.022 + 0.010 * (q % 2), 0.010], e], [0.0068, 0.0070, 0.0056], 0x7FAE58, 6)
        d = np.array([math.sin(t) * 0.9, 0.05, -1.0])
        for j in range(4):
            boulder(m, np.array(e) + d * (0.006 + j * 0.0145), [0.0128 - 0.0018 * j, 0.0118 - 0.0016 * j, 0.0118 - 0.0016 * j], (0xB58FE0, 0xC6A6EC)[j % 2], j, 6, 4, 0, 0.9)
        if q % 2:
            leaf(m, [math.sin(t) * 0.055, 0.030, -0.030], 0.050, 0.026, 0x8FC05F, 90 - math.degrees(t) * 1.8 + (30 if q > 2 else -30), 10, 0.009, 0.004)
    for z in (0.040, 0.052):
        m.ring([0, 0.024, z], 0.024, 0.0062, ROPE, 11, 5, R=turn("x", 90), k=0.7)
    n["herb"] = m
    # Посуда с едой.
    fills = {"bowl": None, "water_bowl": 0x6FC3D2, "soup": 0xE89A3E, "stew": 0x9A5830, "porridge": 0xF3E3B4, "tea_cup": 0xB5752E, "milk": 0xFBF7EE}
    for k, c in fills.items():
        m = dish(Kit(1), BOWL, fill=c, y=0.062, r=0.088, kind=26 if k == "water_bowl" else 0)
        bits = {"soup": ((0xF08A35, 0.016), (0x8FC457, 0.012), (0xF6E2B4, 0.015), (0xF08A35, 0.013), (0x8FC457, 0.010)), "stew": ((0xC4683C, 0.019), (0xF08A35, 0.015), (0xE2C27A, 0.018), (0xB5523A, 0.017), (0x8FC457, 0.011)), "porridge": ((0xF9D65E, 0.020), (0xC4304C, 0.011), (0xC4304C, 0.010), (0xB82844, 0.010))}.get(k, ())
        for q, (e, r) in enumerate(bits):
            b, d = q * 2.4 + 0.4, 0.050 if (k != "porridge" or q) else 0.0
            boulder(m, [math.cos(b) * d, 0.0665, math.sin(b) * d], [r * 1.1, r * 0.72, r], e, q, 8, 5, 3, 0.8)
        if k == "tea_cup":
            a = np.linspace(-1.25, 1.25, 7)
            m.limbs(np.c_[0.100 + np.cos(a) * 0.034, 0.044 + np.sin(a) * 0.026, a * 0], 0.0095, CLAY, 7, 23)
            leaf(m, [-0.020, 0.068, 0.0], 0.044, 0.026, 0x7FB449, 30, 0, 0.007)
        n[k] = m.fit(o[k], s=float(np.ptp(o["bowl"].arrays()[0][:, 0]) / 0.22))
    m = Kit(1)
    m.turned([0, 0, 0], [(0.0, 0.0), (0.046, 0.0), (0.056, 0.008), (0.060, 0.040), (0.056, 0.074), (0.044, 0.086)], 0xC42F4E, 15, 16)
    m.turned([0, 0, 0], [(0.044, 0.084), (0.056, 0.080), (0.066, 0.088), (0.060, 0.100), (0.034, 0.108), (0.0, 0.110)], 0xF1DDB0, 15, 22)
    for q in range(9):
        b = q * 2 * math.pi / 9
        boulder(m, [math.cos(b) * 0.060, 0.078, math.sin(b) * 0.060], [0.017, 0.013, 0.017], 0xEAD3A0, 1, 7, 4, 0, 0.9)
    m.ring([0, 0.086, 0], 0.056, 0.0072, 0xB5452F, 14, 5, k=0.7)
    n["jam"] = m
    for k, c in (("pot", CLAY), ("pot_raw", 0xAD8060)):
        m = Kit(1).turned([0, 0, 0], [(0.0, 0.0), (0.066, 0.0), (0.078, 0.010), (0.112, 0.045), (0.124, 0.090), (0.112, 0.132), (0.088, 0.156), (0.086, 0.164), (0.100, 0.176), (0.104, 0.186), (0.094, 0.192), (0.082, 0.182), (0.076, 0.150), (0.090, 0.100), (0.072, 0.030), (0.0, 0.018)], c, 18, 23)
        m.ring([0, 0.122, 0], 0.1155, 0.0072, hx(c) * 1.12, 18, 5, k=0.85, kind=23)
        n[k] = m.fit(o[k])
    return n


def gear_(o):
    n = {}
    m = Kit(1).rbox([0, 0.105, 0], [0.190, 0.210, 0.022], 0xCDE9F0, 0.0105, kind=16)
    m.plate(rom([[-0.055, 0.12], [-0.035, 0.165], [0.010, 0.185], [-0.010, 0.150], [-0.040, 0.105]], 2), 0.0245, 0xEAF7FA, bev=0.1, kind=16)
    n["glass"] = m.fit(o["glass"], s=1.0)
    m = Kit(1)
    for q, a in enumerate((-4, 7)):
        i = len(m.P)
        m.rbox([0.004 * q, 0.006 + 0.012 * q, 0.003 * q], [0.158, 0.011, 0.206], (0xEBDDB4, 0xF7EFD6)[q], 0.0050, R=turn("y", a), var=0.0)
        P = m.P[i]
        P[:, 1] += 0.020 * np.clip((P[:, 0] * 0.6 + P[:, 2] * 0.8 - 0.075) / 0.06, 0, 1) ** 2
    for q in range(5):
        l = (0.052, 0.056, 0.044, 0.056, 0.030)[q]
        roll(m, [[-0.056 + 0.004, 0.0265, -0.066 + q * 0.028], [-0.056 + l * 2, 0.0265, -0.066 + q * 0.028]], 0.0036, 0x8A6A4C, 5, 1, 0.0, sq=0.5)
    n["paper"] = m
    m = Kit(1)
    for q, (x, y, z) in enumerate(((0, 0.0175, 0), (0.036, 0.0175, 0.010), (-0.010, 0.0175, 0.036), (-0.033, 0.0175, -0.014), (0.012, 0.0175, -0.034), (0.004, 0.045, 0.004))):
        boulder(m, [x, y, z], 0.0178, (0x7C8794, 0x8D98A5)[q % 2], q, 9, 6, 0, 0.95, 16)
    n["bullet"] = m
    # Свеча с натёками на блюдце, лампа-носик.
    m = Kit(1).turned([0, 0, 0], [(0.0, 0.0), (0.024, 0.0), (0.0265, 0.010), (0.0235, 0.030), (0.0235, 0.094), (0.026, 0.104), (0.020, 0.110), (0.013, 0.106), (0.0, 0.103)], 0xF9EFD2, 13)
    for a, l in ((0.4, 0.045), (2.6, 0.030), (4.6, 0.060)):
        c = np.array([math.cos(a), 0, math.sin(a)]) * 0.0235
        roll(m, [c + [0, 0.103, 0], c * 1.06 + [0, 0.103 - l * 0.5, 0], c * 1.10 + [0, 0.103 - l, 0]], [0.0055, 0.0050, 0.0080], 0xFDF6E2, 6, 2, 0.0)
    roll(m, [[0, 0.102, 0], [0.001, 0.115, 0], [0.004, 0.124, 0]], [0.0040, 0.0038, 0.0034], 0x3F3228, 5)
    n["candle"] = m
    m = dish(Kit(1), [(0.0, 0.0), (0.050, 0.0), (0.060, 0.008), (0.078, 0.026), (0.076, 0.042), (0.062, 0.052), (0.052, 0.048), (0.050, 0.040)], fill=0xF0B440, y=0.043, r=0.053)
    roll(m, [[0.060, 0.028, 0], [0.090, 0.038, 0], [0.114, 0.050, 0]], [0.024, 0.019, 0.0145], CLAY, 9, 2, 0.0, 23)
    roll(m, [[0.112, 0.052, 0], [0.122, 0.066, 0]], [0.0075, 0.0045], 0x3F3228, 6)
    a = np.linspace(-1.3, 1.3, 6)
    m.limbs(np.c_[-0.066 - np.cos(a) * 0.030, 0.030 + np.sin(a) * 0.020, a * 0], 0.0085, CLAY, 7, 23)
    n["lamp"] = m
    m = Kit(1)
    roll(m, [[0, 0.092, 0], [0, 0.050, 0], [0.004, 0.022, 0], [0.024, 0.008, 0], [0.046, 0.018, 0], [0.050, 0.042, 0]], [0.0068, 0.0068, 0.0070, 0.0070, 0.0062, 0.0022], 0xA9B4C0, 8, 3, 0.0, 16)
    m.ring([0, 0.104, 0], 0.0105, 0.0052, 0xA9B4C0, 10, 5, R=turn("x", 90), kind=16)
    m.plate(rom([[0.050, 0.046], [0.036, 0.026], [0.050, 0.030]], 1), 0.0085, 0xA9B4C0, 16)
    n["fishhook"] = m
    # Бурдюк.
    m = Kit(3)
    boulder(m, [0, 0.080, 0], [0.076, 0.084, 0.052], 0x9A6236, 3, 16, 10, 2, 0.75, 24)
    m.limbs([[0.026, 0.145, 0], [0.036, 0.175, 0], [0.044, 0.200, 0]], [0.026, 0.0175, 0.0165], 0x9A6236, 10, 24)
    m.limbs([[0.045, 0.200, 0], [0.051, 0.222, 0]], [0.0150, 0.0135], CREAM, 10)
    m.ring([0.040, 0.186, 0], 0.0185, 0.0062, ROPE, 11, 5, R=turn("z", -14), k=0.7)
    roll(m, [[-0.046, 0.140, 0], [-0.052, 0.205, 0.004], [0.0, 0.232, 0.006], [0.036, 0.192, 0.010]], 0.0078, 0x6E4326, 7, 3, 0.03, 24)
    for q in range(7):
        a = -0.9 + q * 0.3
        boulder(m, [-math.cos(a) * 0.078, 0.080 + math.sin(a) * 0.082, 0], [0.0062, 0.0068, 0.0088], 0xE2C88E, 1, 6, 4, 0, 0.9)
    n["waterskin"] = m.fit(o["waterskin"], s=1.0)
    # Склянки.
    for k, liq in (("medicine", 0x7FC05F), ("flask", 0xF0B440)):
        m = Kit(1)
        m.turned([0, 0, 0], [(0.0, 0.0), (0.030, 0.0), (0.042, 0.008), (0.047, 0.026), (0.044, 0.044)], liq, 15, 16)
        m.turned([0, 0, 0], [(0.044, 0.044), (0.036, 0.062), (0.022, 0.076), (0.0165, 0.086), (0.0165, 0.104), (0.0215, 0.108), (0.0215, 0.114), (0.0145, 0.116)], 0xD9F1F1, 15, 16)
        m.turned([0, 0, 0], [(0.0145, 0.106), (0.0150, 0.124), (0.0120, 0.131), (0.0, 0.132)], 0xC79B63, 11)
        m.ring([0, 0.092, 0], 0.0175, 0.0045, ROPE, 11, 5, k=0.7)
        n[k] = m
    # Бинт.
    m = Kit(1)
    R = turn("z", -90)
    m.turned([0, 0.037, 0], [(0.0, -0.034), (0.008, -0.036), (0.012, -0.031), (0.018, -0.031), (0.021, -0.036), (0.025, -0.036), (0.028, -0.031), (0.033, -0.035), (0.0375, -0.030), (0.0375, 0.030), (0.033, 0.035), (0.028, 0.031), (0.025, 0.036), (0.021, 0.036), (0.018, 0.031), (0.012, 0.031), (0.008, 0.036), (0.0, 0.034)], 0xFBF7EC, 16, 22, R=R)
    i = len(m.P)
    m.rbox([0, 0.006, 0.050], [0.066, 0.010, 0.086], 0xF1EADA, 0.0045, kind=22)
    m.P[i][:, 1] += 0.006 * np.sin((m.P[i][:, 2]) * 60)
    m.rbox([0, 0.076, 0], [0.028, 0.006, 0.010], 0xD8483A, 0.003).rbox([0, 0.0762, 0], [0.010, 0.006, 0.028], 0xD8483A, 0.003)
    n["bandage"] = m
    # Карта-свиток.
    m = Kit(1)
    R = turn("z", -90)
    m.turned([0, 0.032, 0], [(0.0, -0.126), (0.010, -0.126), (0.013, -0.132), (0.019, -0.132), (0.022, -0.126), (0.026, -0.133), (0.0315, -0.128), (0.0300, -0.05), (0.0285, 0.0), (0.0300, 0.05), (0.0315, 0.128), (0.026, 0.133), (0.022, 0.126), (0.019, 0.132), (0.013, 0.132), (0.010, 0.126), (0.0, 0.126)], 0xF1DFB0, 14, 0, R=R)
    for x in (-0.008, 0.008):
        m.ring([x, 0.032, 0], 0.0305, 0.0068, 0xC94F3A, 14, 5, R=turn("z", 90), k=0.75)
    boulder(m, [0, 0.064, 0.004], [0.014, 0.008, 0.014], 0xD9604A, 1, 9, 5, 0, 0.9)
    n["map"] = m
    for k, c in (("book", 0x4F8F8A), ("book_red", 0xC94F3A)):
        m = Kit(1)
        m.rbox([0, 0.010, 0], [0.170, 0.018, 0.225], c, 0.008).rbox([0, 0.060, 0], [0.170, 0.018, 0.225], c, 0.008)
        m.rbox([-0.076, 0.035, 0], [0.024, 0.066, 0.225], hx(c) * 0.92, 0.011)
        m.rbox([0.004, 0.035, 0], [0.150, 0.036, 0.205], 0xF7EFD9, 0.006)
        for z in (-0.070, 0.070):
            m.rbox([-0.076, 0.035, z], [0.028, 0.070, 0.016], GOLD, 0.006, kind=16)
        m.puff([0.010, 0.070, 0], [0.060, 0.006, 0.060], GOLD, R=turn("y", 45), bev=0.2, k=0.3, kind=16)
        n[k] = m.fit(o[k])
    m = Kit(1).turned([0, 0, 0], [(0.0, 0.0), (0.044, 0.0), (0.053, 0.006), (0.055, 0.016), (0.052, 0.028), (0.045, 0.030), (0.043, 0.023), (0.0, 0.023)], 0xE4B541, 18, 16)
    m.turned([0, 0.0232, 0], [(0.0425, 0.0), (0.0, 0.0015)], 0xFBF4E0, 16)
    m.plate([[-0.0085, 0], [0, 0.036], [0.0085, 0]], 0.0075, 0xD8483A, bev=0.35, R=turn("y", 25) @ turn("x", -90), t=[0, 0.029, 0])
    m.plate([[-0.0085, 0], [0.0085, 0], [0, -0.036]], 0.0075, 0x4A5F7A, bev=0.35, R=turn("y", 25) @ turn("x", -90), t=[0, 0.029, 0])
    boulder(m, [0, 0.032, 0], [0.0062, 0.0045, 0.0062], GOLD, 1, 7, 4, 0, 0.9, 16)
    m.ring([0, 0.015, -0.063], 0.0105, 0.0045, 0xE4B541, 10, 5, R=turn("x", 0), kind=16)
    n["compass"] = m
    m = Kit(1)
    R = turn("x", 90)
    for a, b, r, c, kd in ((-0.165, -0.045, 0.0235, 0xE4B541, 16), (-0.050, 0.062, 0.0285, 0x9A6236, 24), (0.056, 0.166, 0.0345, 0xE4B541, 16)):
        m.turned([0, 0.036, 0], [(0.0, a), (r * 0.80, a), (r * 1.12, a + 0.004), (r * 1.12, a + 0.014), (r, a + 0.019), (r, b - 0.019), (r * 1.12, b - 0.014), (r * 1.12, b - 0.004), (r * 0.80, b), (0.0, b)], c, 14, kd, R=R)
    m.turned([0, 0.036, 0.1655], [(0.026, 0.0), (0.014, 0.004), (0.0, 0.006)], 0xCDE9F0, 13, 16, R=R)
    n["spyglass"] = m
    # Седло.
    m = Kit(1)
    boulder(m, [0, 0.080, 0], [0.128, 0.044, 0.170], 0xB0713F, 2, 18, 9, 0, 0.8, 24)
    P = m.P[-1]
    P[:, 1] += 0.050 * (P[:, 2] / 0.17) ** 2 - 0.030 * (P[:, 0] / 0.128) ** 2
    a = np.linspace(-1.1, 1.1, 7)
    m.limbs(np.c_[np.sin(a) * 0.092, 0.120 + np.cos(a) * 0.026, 0.146 - 0 * a], [0.018, 0.027, 0.031, 0.032, 0.031, 0.027, 0.018], 0x8A5230, 9, 24)
    m.limbs([[0, 0.110, -0.140], [0, 0.150, -0.155], [0, 0.178, -0.160]], [0.030, 0.022, 0.028], 0x8A5230, 10, 24)
    for s in (-1, 1):
        roll(m, [[s * 0.112, 0.070, 0.0], [s * 0.140, 0.040, 0.004], [s * 0.146, 0.018, 0.006]], [0.014, 0.012, 0.012], 0x7A4C2A, 7, 2, 0.0, 24)
        m.ring([s * 0.148, 0.004, 0.006], 0.022, 0.0068, GOLD, 12, 5, R=turn("z", 90), kind=16)
        dots(m, [[s * 0.080, 0.112, 0.070], [s * 0.084, 0.106, -0.060]], 0.0085, GOLD)
    n["saddle"] = m.fit(o["saddle"])
    # Одежда. Шляпа соломенная с красной лентой, шапка меховая.
    m = Kit(1)
    m.turned([0, 0, 0], [(0.070, 0.010), (0.168, 0.0), (0.180, 0.008), (0.168, 0.018), (0.104, 0.026), (0.096, 0.040)], STRAW, 22)
    m.turned([0, 0, 0], [(0.0965, 0.034), (0.092, 0.085), (0.080, 0.118), (0.045, 0.136), (0.0, 0.140)], 0xEFD07A, 20)
    m.turned([0, 0, 0], [(0.096, 0.026), (0.1025, 0.030), (0.1005, 0.058), (0.094, 0.062)], 0xC94F3A, 20, 22)
    for r in (0.128, 0.152):
        m.ring([0, 0.0225 - (r - 0.128) * 0.1, 0], r, 0.0042, 0xD9B04E, 22, 4, k=0.9)
    P = np.concatenate([p for p in m.P])
    for p in m.P:
        d = np.hypot(p[:, 0], p[:, 2])
        p[:, 1] += 0.020 * np.clip((d - 0.10) / 0.08, 0, 1) ** 2 * np.cos(2 * np.arctan2(p[:, 2], p[:, 0]))
    n["hat"] = m.fit(o["hat"])
    m = Kit(3)
    m.turned([0, 0, 0], [(0.092, 0.050), (0.098, 0.090), (0.082, 0.135), (0.045, 0.158), (0.0, 0.164)], 0x9A6236, 18, 24)
    for q in range(12):
        b = q * math.pi / 6
        boulder(m, [math.cos(b) * 0.098, 0.036, math.sin(b) * 0.098], [0.036, 0.034, 0.036], (0xF3E8D2, 0xE8DAC0)[q % 2], q, 9, 6, 0, 0.9)
    boulder(m, [0, 0.176, 0], 0.026, 0xF3E8D2, 1, 10, 6, 0, 0.9)
    n["hat_fur"] = m.fit(o["hat_fur"])
    for k, c, d, fur in (("shirt", 0xF1E7D0, 0xC94F3A, False), ("coat_leather", 0xA9683A, 0x7A4C2A, False), ("coat_fur", 0x8A5A38, 0xF3E8D2, True)):
        m = Kit(3)
        m.turned([0, 0, 0], [(0.0, 0.010), (0.125, 0.0), (0.142, 0.012), (0.132, 0.10), (0.128, 0.18), (0.138, 0.27), (0.126, 0.325), (0.075, 0.352), (0.050, 0.356), (0.0, 0.340)], c, 18, 22 if k == "shirt" else 24)
        m.P[-1][:, 2] *= 0.52
        for s in (-1, 1):
            roll(m, [[s * 0.108, 0.305, 0], [s * 0.176, 0.240, 0.008], [s * 0.196, 0.150, 0.018], [s * 0.190, 0.078, 0.030]], [0.050, 0.049, 0.045, 0.042], c, 11, 3, 0.02, 22 if k == "shirt" else 24)
            if fur:
                for q in range(6):
                    b = q * math.pi / 3
                    boulder(m, [s * 0.190 + math.cos(b) * 0.034, 0.060, 0.032 + math.sin(b) * 0.034], 0.024, d, q, 7, 5, 0, 0.9)
            else:
                m.ring([s * 0.190, 0.070, 0.031], 0.036, 0.0145, d, 12, 6, k=0.8)
        if fur:
            for q in range(9):
                b = q * 2 * math.pi / 9
                boulder(m, [math.cos(b) * 0.066, 0.352, math.sin(b) * 0.046], 0.030, d, q, 8, 5, 0, 0.9)
            for q in range(5):
                boulder(m, [0, 0.055 + q * 0.058, -0.074], [0.022, 0.032, 0.018], d, q, 7, 5, 0, 0.9)
        else:
            m.ring([0, 0.352, 0], 0.056, 0.020, d if k != "shirt" else hx(c) * 0.94, 14, 6, k=0.8)
            m.P[-1][:, 2] *= 0.72
            m.rbox([0, 0.185, -0.072], [0.030, 0.300, 0.014], hx(c) * (0.90 if k == "shirt" else 1.12), 0.006)
            for q in range(4):
                boulder(m, [0, 0.075 + q * 0.070, -0.081], [0.0115, 0.0115, 0.0070], GOLD if k != "shirt" else 0x9A6236, 1, 8, 5, 0, 0.9, 16 if k != "shirt" else 0)
        m.ring([0, 0.135, 0], 0.130, 0.0135, 0x6E4326 if k != "shirt" else d, 18, 6, k=0.8, kind=24)
        m.P[-1][:, 2] *= 0.54
        n[k] = m.fit(o[k])
    m = Kit(3)
    for s in (-1, 1):
        x = s * 0.062
        m.turned([x, 0, 0.026], [(0.034, 0.030), (0.040, 0.050), (0.043, 0.100), (0.047, 0.150), (0.044, 0.158), (0.034, 0.152), (0.036, 0.080), (0.0, 0.074)], 0x9A6236, 13, 24)
        boulder(m, [x, 0.036, -0.026], [0.043, 0.036, 0.082], 0x9A6236, 2, 13, 8, 0, 0.8, 24)
        boulder(m, [x, 0.010, -0.022], [0.047, 0.013, 0.090], 0x5A3822, 1, 13, 5, 0, 0.8, 24)
        m.ring([x, 0.148, 0.026], 0.045, 0.0135, 0xD9B07A, 13, 6, k=0.8)
        m.rbox([x, 0.064, 0.024], [0.092, 0.018, 0.096], 0x6E4326, 0.0085)
        m.rbox([x + s * 0.046, 0.064, 0.024], [0.010, 0.026, 0.026], GOLD, 0.0045, kind=16)
    n["boots"] = m.fit(o["boots"])
    # Кузнечные мехи, весло, шестерня с пухлыми зубьями, труба.
    m = Kit(1)
    line = rom([[-0.105, 0.0], [-0.085, 0.060], [-0.02, 0.074], [0.06, 0.038], [0.105, 0.012], [0.105, -0.012], [0.06, -0.038], [-0.02, -0.074], [-0.085, -0.060]], 2)
    for q, (y, s, c) in enumerate(((0.012, 1.0, HAFT), (0.034, 0.86, 0x7A4C2A), (0.052, 0.92, 0x9A6236), (0.070, 0.86, 0x7A4C2A), (0.092, 1.0, HAFT))):
        m.plate(np.array(line) * s, 0.024 if q in (0, 4) else 0.021, c, bev=0.42, R=turn("x", -90), t=[0, y, 0])
    m.limbs([[0.092, 0.052, 0], [0.135, 0.052, 0], [0.170, 0.052, 0]], [0.021, 0.0155, 0.0125], IRON, 10, 16)
    for y in (0.012, 0.092):
        m.limbs([[-0.096, y, 0], [-0.150, y, 0]], [0.0125, 0.0145], HAFT, 8, 12)
    n["bellows"] = m.fit(o["bellows"])
    m = Kit(1)
    roll(m, [[0, -0.40, 0], [0, 0.05, 0], [0, 0.62, 0]], [0.021, 0.0195, 0.022], HAFT, 10, 2, 0.02, 25)
    boulder(m, [0, -0.415, 0], [0.032, 0.026, 0.026], 0xC94F3A, 1, 10, 6, 0, 0.9)
    m.plate(rom([[-0.022, 0.56], [-0.072, 0.68], [-0.078, 0.86], [-0.046, 0.965], [0.0, 0.985], [0.046, 0.965], [0.078, 0.86], [0.072, 0.68], [0.022, 0.56]], 2), 0.030, 0xD9A062, 18, 0.42)
    m.rbox([0, 0.905, 0], [0.140, 0.052, 0.034], 0xC94F3A, 0.014)
    n["paddle"] = m.fit(o["paddle"], s=1.0)
    m = Kit(1)
    m.turned([0, 0, 0], [(0.020, 0.0), (0.050, 0.0), (0.056, 0.006), (0.056, 0.024), (0.050, 0.030), (0.020, 0.030), (0.016, 0.024), (0.016, 0.006), (0.020, 0.0)], IRON, 18, 16)
    for q in range(8):
        a = q * 45
        m.rbox([math.cos(math.radians(a)) * 0.064, 0.015, -math.sin(math.radians(a)) * 0.064], [0.030, 0.029, 0.024], IRON, 0.0085, R=turn("y", a), kind=16, var=0.02)
    n["gear"] = m.fit(o["gear"])
    m = Kit(1)
    R = turn("z", -90)
    m.turned([0, 0.042, 0], [(0.026, -0.120), (0.028, -0.156), (0.036, -0.160), (0.044, -0.154), (0.044, -0.128), (0.037, -0.120), (0.036, 0.0), (0.037, 0.120), (0.044, 0.128), (0.044, 0.154), (0.036, 0.160), (0.028, 0.156), (0.026, 0.120)], 0xE08A52, 14, 16, R=R)
    for s in (-1, 1):
        m.turned([0, 0.042, 0], [(0.028, s * 0.146), (0.0, s * 0.146)][:: 1 if s > 0 else -1], 0x3A2A22, 12, R=R)
    n["pipe"] = m.fit(o["pipe"])
    # Черепичина и мелкая медь.
    m = Kit(1)
    a = np.linspace(0.12, math.pi - 0.12, 11)
    for q in range(10):
        pass
    out = np.c_[np.cos(a) * 0.092, np.sin(a) * 0.092]
    inn = np.c_[np.cos(a) * 0.070, np.sin(a) * 0.070][::-1]
    m.plate(np.vstack([out, inn]), 0.225, 0xD0603A, bev=0.045, R=turn("y", 90))
    n["tile"] = m.fit(o["tile"], s=1.0)
    m = Kit(3)
    m.turned([0, 0, 0], [(0.0, 0.0), (0.115, 0.0), (0.140, 0.014), (0.152, 0.046), (0.156, 0.056), (0.146, 0.062), (0.134, 0.052), (0.124, 0.024), (0.0, 0.020)], 0x59606B, 20, 16)
    roll(m, [[0.146, 0.044, 0], [0.200, 0.056, 0], [0.240, 0.060, 0]], [0.013, 0.014, 0.016], 0x59606B, 8, 2, 0.0, 16)
    roll(m, [[0.228, 0.060, 0], [0.290, 0.066, 0], [0.352, 0.070, 0]], [0.022, 0.0255, 0.0225], HAFT, 10, 2, 0.02, 12)
    n["pan"] = m.fit(o["pan"])
    return n


def scallop(m, at, s, col, rim, yaw=0.0, ribs=6, n=9, fine=2):
    """Ракушка-гребешок: толстые колбаски веером от замка, у замка два ушка. s - половина ширины."""
    R, at = turn("y", yaw), np.asarray(at, float)
    for q in range(ribs):
        t = (q / (ribs - 1) * 2 - 1)
        b, L = t * 0.88, s * (1.66 - 0.30 * t * t)
        d = np.array([math.cos(b), 0, -math.sin(b)])
        up = 1 - 0.45 * t * t
        pts = [np.array([-0.86 * s, h * s, 0]) + d * L * k for k, h in ((0.0, 0.16), (0.36, 0.16 + 0.34 * up), (0.72, 0.14 + 0.32 * up), (1.0, 0.17))]
        w = s * 6.0 / (ribs - 1)
        roll(m, [at + R @ p for p in pts], [0.08 * w, 0.17 * w, 0.27 * w, 0.27 * w], hx(col) * (1 - 0.5 * (q % 2)) + hx(rim) * 0.5 * (q % 2), n, fine, 0.0, seed=q)
        m.dark(len(m.P) - 1, 0.8)
    for q in (-1, 1):
        boulder(m, at + R @ (np.array([-0.84, 0.15, 0.20 * q]) * s), [0.16 * s, 0.13 * s, 0.24 * s], hx(col) * 0.95, 3, 7, 5, 0, 0.8)
    return m


def own(o):
    """Свои модели тому, что раньше занимало чужие: кора, тряпка, яичница, известняк, базальт, гниль."""
    n = {}
    m = Kit(2)
    for q, (x, z, a, w, l) in enumerate(((0.0, -0.030, 8, 0.050, 0.150), (0.010, 0.034, -14, 0.044, 0.130), (-0.016, 0.004, 32, 0.036, 0.110))):
        t = np.linspace(0.25, math.pi - 0.25, 9)
        line = np.vstack([np.c_[np.cos(t) * w, np.sin(t) * w * 0.72], np.c_[np.cos(t) * (w - 0.016), np.sin(t) * (w - 0.016) * 0.72][::-1]])
        m.plate(line, l * 2, (0xA4703F, 0x8F5F38, 0xB98148)[q], bev=0.035, R=turn("y", 90 + a), t=[x, 0.026 * q, z])
    n["bark"] = m
    m = Kit(3)
    for q, (y, a, s) in enumerate(((0.014, 6, 1.0), (0.036, -9, 0.90), (0.057, 14, 0.76))):
        i = len(m.P)
        m.rbox([0, 0, 0], [0.240 * s, 0.024, 0.190 * s], (0xE9DCC0, 0xDCCDAD, 0xF1E7D0)[q], 0.0115, R=turn("y", a), kind=22)
        P = m.P[i]
        m.P[i] = P * [1, 1, 1] + np.c_[P[:, 0] * 0, y + 0.007 * np.sin(P[:, 0] * 34 + q) + 0.006 * np.cos(P[:, 2] * 38 + q), P[:, 0] * 0]
    m.rbox([0.030, 0.076, 0.020], [0.060, 0.010, 0.050], 0xC94F3A, 0.0045, R=turn("y", 14), kind=22)
    n["rag"] = m
    m = Kit(1)
    a = np.arange(20) * 2 * np.pi / 20
    r = 0.094 * (1 + 0.13 * np.sin(3 * a + 0.6) + 0.08 * np.sin(5 * a))
    m.plate(np.c_[np.cos(a) * r, np.sin(a) * r], 0.024, 0xFDF9EE, bev=0.45, R=turn("x", -90), t=[0, 0.012, 0])
    m.turned([0.012, 0.022, -0.006], [(0.043, 0.0), (0.040, 0.013), (0.026, 0.024), (0.010, 0.029), (0.0, 0.030)], 0xF8B62D, 16, 16)
    n["egg_fried"] = m
    n["shell"] = scallop(Kit(1), [0, 0, 0], 0.075, 0xE79A84, 0xFBE7D8, 24)
    m = Kit(1)
    line = [[math.cos(a) * 0.105 * (1 + 0.05 * math.sin(3 * a)), 0.012, -math.sin(a) * 0.092] for a in np.arange(26) * 2 * np.pi / 26 - 1.4]
    m.limbs(line, 0.0055, ROPE, 5)
    for q, p in enumerate(line[4:-3:2]):
        boulder(m, p, [0.0135, 0.0125, 0.0135], (0xF4EAD6, 0x6FB3AE, 0xE79A84)[q % 3], q, 7, 5, 0, 0.9)
    for x, z, s, y, c in ((0.018, 0.100, 0.040, -90, 0xE79A84), (-0.052, 0.082, 0.030, -122, 0xF0C79A), (0.082, 0.070, 0.030, -58, 0xD98AA0)):
        scallop(m, [x, 0.006, z], s, c, 0xF8E6D8, y, 5, 6, 1)
    n["beads"] = m
    n["limestone"] = chunk(Kit(5), [0, 0, 0], [0.135, 0.095, 0.115], 0xEFE6D2, 33).fit(o["stone"])
    n["basalt"] = chunk(Kit(5), [0, 0, 0], [0.125, 0.105, 0.115], 0x5E6270, 45).fit(o["stone"])
    n["rot"] = heap2((0x6E6A3C, 0x7F7A48, 0x57532F), 0.11, 0.07, 8, 4, (0.36, 0.46), 9, 5)
    return n


def build(o):
    """o - уже готовые предметы: от них берутся место и размер."""
    Kit.FINE = 1.45  # вещь держат у самых глаз: края круглых тел не должны распадаться на отрезки
    try:
        n = {**woods(o), **earths(o), **soft_goods(o), **food(o), **gear_(o)}
        return {**{k: v for k, v in n.items() if k in o or k in NEW}, **own(o)}
    finally:
        Kit.FINE = 1.0
