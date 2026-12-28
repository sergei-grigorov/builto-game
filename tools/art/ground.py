#!/usr/bin/env python3
"""Рисованные картинки земли: трава, пол ямы, срез, насыпь, камень, песок. Все сшиваются сами с собой.

  ground.py <art/pictures> <game/assets/tex>

Стиль - мягкая игрушка: пологие бугорки и вмятины, спокойная заливка, ни одного тёмного контура.
На выходе одна высокая картинка: слои идут сверху вниз в порядке LAYERS, за ними MARKS, снег (11), холст (12), глина (13), мягкое (14),
кладка (15), черепица (16) и штукатурка (17).
"""

import math
import os
import sys

import cairocffi as cairo
import cv2
import numpy as np

S = 1024
LAYERS = ("grass", "floor", "wall", "heap", "rock", "sand")
# Рисунок предметов: серые листы, на которые шейдер умножает цвет вершин (середина 128 - без изменений).
MARKS = ("bark", "birch", "palm", "grain", "rings")
# Средний цвет слоя, sRGB. Те же числа стоят в core/src/world.cpp (AVG_*).
TONE = {"grass": (136, 163, 80), "floor": (170, 124, 84), "wall": (156, 106, 69), "heap": (186, 138, 94), "rock": (168, 162, 154), "sand": (232, 207, 148)}


def hexf(c):
    return tuple(v / 255 for v in c)


class Pad:
    """Лист, который продолжается сам в себя: каждый мазок у края рисуется и с другой стороны."""

    def __init__(self, base):
        self.im = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S)
        self.c = cairo.Context(self.im)
        self.c.set_source_rgb(*hexf(base))
        self.c.paint()

    def put(self, x, y, r, fn):
        for dx in (-S, 0, S):
            for dy in (-S, 0, S):
                if -r < x + dx < S + r and -r < y + dy < S + r:
                    self.c.save()
                    self.c.translate(x + dx, y + dy)
                    fn(self.c)
                    self.c.restore()

    def array(self):
        a = np.frombuffer(self.im.get_data(), np.uint8).reshape(S, S, 4)
        return a[..., [2, 1, 0]].copy()


def blob(c, g, rx, ry, turn, n=9, rough=0.13):
    """Гладкое неровное пятно."""
    k = 1 + g.uniform(-rough, rough, n)
    P = [(rx * k[i] * math.cos(i * 6.283 / n), ry * k[i] * math.sin(i * 6.283 / n)) for i in range(n)]
    P = [(x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn)) for x, y in P]
    c.new_path()
    for i in range(n):
        p0, p1, p2, p3 = P[i - 1], P[i], P[(i + 1) % n], P[(i + 2) % n]
        if i == 0:
            c.move_to(*p1)
        c.curve_to(p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6, p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6, *p2)
    c.close_path()


def stroke(c, L, w, bend):
    """Мазок: толстая середина, острые концы."""
    c.new_path()
    c.move_to(-L / 2, 0)
    c.curve_to(-L / 6, -w + bend, L / 6, -w + bend, L / 2, 0)
    c.curve_to(L / 6, w + bend, -L / 6, w + bend, -L / 2, 0)
    c.close_path()


def scatter(g, n, gap):
    """Точки не ближе gap друг к другу, с учётом заворота."""
    out = []
    for _ in range(n * 40):
        p = g.uniform(0, S, 2)
        if all(np.hypot(*((p - q + S / 2) % S - S / 2)) > gap for q in out):
            out.append(p)
            if len(out) == n:
                break
    return out


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


# --- мягкая игрушка: рисунок - пологие вмятины и бугорки, как на пластилине, без тёмных мазков


def field(seed, size, ax=1.0, ay=1.0):
    """Гладкий шум без швов, -1..1. size - ширина бугров в точках, ax и ay - вытянутость."""
    r = np.random.default_rng(seed).normal(size=(S, S)).astype(np.float32)
    fy, fx = np.fft.fftfreq(S)[:, None], np.fft.rfftfreq(S)[None]
    k = np.exp(-((fx * size * ax) ** 2 + (fy * size * ay) ** 2) * 9.0) * (1 - np.exp(-((fx * size * 5 * ax) ** 2 + (fy * size * 5 * ay) ** 2) * 9.0))
    f = np.fft.irfft2(np.fft.rfft2(r) * k, s=(S, S))
    return (f / (np.abs(f).max() * 0.72)).clip(-1, 1).astype(np.float32)


def bumps(seed, n, r0, r1, flat=0.7, gap=0.9):
    """Высота россыпи пухлых камешков: 0 - земля, 1 - макушка. Второе - номер камешка (для своего тона)."""
    g = np.random.default_rng(seed)
    h, who = np.zeros((S, S), np.float32), np.zeros((S, S), np.float32)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    for q in scatter(g, n, (r0 + r1) * gap):
        a, rx = g.uniform(0, 3.14), g.uniform(r0, r1)
        ry, m = rx * g.uniform(0.66, 0.92), int(rx * 1.3)
        ii, jj = np.arange(int(q[1]) - m, int(q[1]) + m + 1), np.arange(int(q[0]) - m, int(q[0]) + m + 1)
        dy, dx = np.meshgrid(ii - q[1], jj - q[0], indexing="ij")
        u, v = dx * np.cos(a) + dy * np.sin(a), -dx * np.sin(a) + dy * np.cos(a)
        d = (np.abs(u / rx) ** 2.5 + np.abs(v / ry) ** 2.5) ** (1 / 2.5)
        z = np.clip(1 - d ** 3, 0, 1) ** flat
        ix = np.ix_(ii % S, jj % S)
        who[ix] = np.where(z > h[ix], g.uniform(-1, 1), who[ix])
        h[ix] = np.maximum(h[ix], z)
    return h, who


def moulded(base, h, depth, warm=1.0):
    """Краска по рельефу h (в точках высоты): свет сверху слева, впадины глубже и теплее."""
    b = cv2.GaussianBlur(np.pad(h, 48, mode="wrap"), (0, 0), 1.6)[48:-48, 48:-48]
    gy, gx = np.roll(b, -1, 0) - np.roll(b, 1, 0), np.roll(b, -1, 1) - np.roll(b, 1, 1)
    lit = np.tanh((gx * 0.5 + gy * 0.85) * 0.5 * depth)
    big = cv2.GaussianBlur(np.pad(h, 128, mode="wrap"), (0, 0), 26)[128:-128, 128:-128]
    low = np.clip((big - b) / (np.abs(big - b).max() + 1e-6), 0, 1)
    c = np.asarray(base, np.float32)
    if c.ndim == 1:
        c = np.tile(c, (S, S, 1))
    up, dn = np.array([1.10, 1.09, 1.05]), np.array([0.84, 0.80 - 0.02 * warm, 0.82])
    k = np.where(lit[..., None] > 0, 1 + (up - 1) * lit[..., None], 1 + (1 - dn) * lit[..., None])
    return np.clip(c * k * (1 - 0.13 * low[..., None]), 0, 255).astype(np.uint8)


def spread(base, col, k):
    return np.asarray(base, np.float32) + (np.asarray(col, np.float32) - np.asarray(base, np.float32)) * k[..., None]


def tufts(seed, n, l0, l1, w, lean=0.35):
    """Высота войлока: короткие пухлые ворсинки в разные стороны, больше вверх."""
    g = np.random.default_rng(seed)
    p = Pad((0, 0, 0))
    for q in scatter(g, n, 30 * math.sqrt(260 / n)):
        L, t, b, k = g.uniform(l0, l1), -math.pi / 2 + g.normal(0, lean), g.uniform(-5, 5), g.uniform(0.55, 1.0)

        def f(c, L=L, t=t, b=b, k=k):
            c.rotate(t)
            stroke(c, L, w, b)
            c.set_source_rgba(1, 1, 1, k)
            c.fill()
        p.put(*q, l1, f)
    a = p.array()[..., 0].astype(np.float32) / 255
    return cv2.GaussianBlur(np.pad(a, 16, mode="wrap"), (0, 0), 2.2)[16:-16, 16:-16]


def grass():
    """Трава: ровный зелёный войлок, большие тёплые и прохладные пятна, редкие пухлые ворсинки."""
    a, b = field(5, 260, 1.2, 1), field(6, 90)
    k = np.clip(a * 0.26 + b * 0.24, -1, 1)
    c = np.where(k[..., None] > 0, spread((136, 163, 80), (160, 182, 90), k), spread((136, 163, 80), (112, 146, 78), -k))
    h = tufts(7, 420, 26, 54, 4.6) * 5.0 + field(8, 46) * 1.4 + field(9, 18) * 0.5
    c = c * (1 + 0.05 * tufts(7, 420, 26, 54, 4.6)[..., None])
    return moulded(c, h, 0.42)


def floor():
    """Дно ямы и дорога: плотная земля с пологими вмятинами, вросшие камешки."""
    a = field(12, 200) * 0.6
    c = np.where(a[..., None] > 0, spread((170, 124, 84), (188, 142, 99), a), spread((170, 124, 84), (150, 105, 72), -a))
    s, who = bumps(14, 26, 13, 34)
    c = c + (spread((186, 172, 158), (150, 138, 130), who * 0.5 + 0.5) - c) * np.clip(s * 5, 0, 1)[..., None]
    t, _ = bumps(15, 70, 5, 11)
    c = c + (np.array([196, 152, 110]) - c) * np.clip(t * 4, 0, 1)[..., None] * 0.6
    return moulded(c, field(13, 90) * 7 + field(16, 34) * 2.2 + s * 9 + t * 3.5, 0.34)


def wall():
    """Срез: пухлые пологие пласты, в них камешки."""
    y = np.arange(S, dtype=np.float32)[:, None]
    warp = field(21, 300, 1.0, 1.6) * 30
    band = 0.5 + 0.5 * np.cos((y + warp) * 2 * math.pi / S * 6)
    a = field(22, 170, 1.8, 0.6) * 0.7
    c = spread(spread((146, 101, 69), (126, 84, 60), np.clip(-a, 0, 1)), (166, 118, 82), np.clip(a, 0, 1))
    c = c * (0.95 + 0.09 * band[..., None])
    s, who = bumps(24, 30, 12, 38)
    c = c + (spread((180, 166, 152), (146, 134, 126), who * 0.5 + 0.5) - c) * np.clip(s * 5, 0, 1)[..., None]
    return moulded(c, band ** 0.6 * 11 + field(23, 70, 1.4, 0.6) * 5 + s * 9, 0.36)


def heap():
    """Насыпь: рыхлые круглые комочки."""
    a, wa = bumps(31, 230, 18, 36, 0.8, 0.72)
    b, wb = bumps(32, 420, 7, 15, 0.8, 0.8)
    top = a >= b * 0.55
    who = np.where(top, wa, wb)
    c = spread(spread((192, 148, 105), (170, 126, 88), np.clip(-who, 0, 1) * 0.8), (208, 166, 122), np.clip(who, 0, 1) * 0.8)
    c = c * (0.84 + 0.16 * np.clip(np.maximum(a, b) * 2.5, 0, 1)[..., None])
    return moulded(c, np.maximum(a * 15, b * 7) + field(33, 60) * 3, 0.30)


def rock():
    """Скала: крупные пухлые наплывы и мягкие ложбинки между ними."""
    a, b = field(41, 200, 1.3, 0.7), field(42, 90, 1.3, 0.7)
    vein = np.abs(field(43, 260, 1.4, 0.7) + 0.22 * field(44, 80))
    groove = np.exp(-(vein / 0.075) ** 2) * np.clip(field(45, 300) * 1.6 + 0.5, 0, 1) * 0.75
    c = spread(spread((158, 151, 153), (138, 130, 138), np.clip(-a, 0, 1) * 0.6), (178, 171, 166), np.clip(a, 0, 1) * 0.6)
    c = c * (1 - 0.16 * groove[..., None])
    return moulded(c, a * 14 + b * 6 + field(46, 32) * 1.6 - groove * 9, 0.34)


def sand():
    """Песок: пологая рябь от ветра и редкие гладкие камушки."""
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    warp = field(51, 260, 0.8, 1.4) * 42 + field(52, 110) * 12
    rip = 0.5 + 0.5 * np.cos((y + warp + 14 * np.sin(x * 2 * math.pi / S)) * 2 * math.pi / S * 13)
    show = np.clip(field(53, 280) * 1.2 + 0.55, 0.12, 1)
    a = field(54, 230)
    c = spread(spread((226, 203, 153), (212, 186, 137), np.clip(-a, 0, 1)), (238, 219, 174), np.clip(a, 0, 1))
    s, who = bumps(55, 16, 7, 15)
    c = c + (spread((222, 204, 176), (190, 168, 142), who * 0.5 + 0.5) - c) * np.clip(s * 5, 0, 1)[..., None]
    return moulded(c, rip ** 0.8 * show * 9 + field(56, 60) * 2 + s * 6, 0.30)


GREY = (128, 128, 128)
INK, GLINT = (74, 64, 78), (166, 162, 152)


def marks(p, q, L, w, bend, turn=0.0, ink=INK, a=0.8, glint=True):
    """Тёмный мазок со светлым подмалёвком рядом: так выпуклость читается без светотени."""

    def f(c):
        c.rotate(turn)
        if glint:
            c.save()
            c.translate(0, -w * 1.7)
            stroke(c, L * 0.94, w * 0.9, bend)
            c.set_source_rgba(*hexf(GLINT), a * 0.8)
            c.fill()
            c.restore()
        stroke(c, L, w, bend)
        c.set_source_rgba(*hexf(ink), a)
        c.fill()
    p.put(*q, L * 0.6 + 40, f)


def patches(p, g, n, gap, rx, ry, a=0.30):
    for q in scatter(g, n, gap):
        col = (104, 98, 106) if g.random() < 0.5 else (150, 148, 142)
        s, x, y = np.random.default_rng(int(q[0] * 7)), g.uniform(*rx), g.uniform(*ry)

        def f(c, col=col, s=s, x=x, y=y):
            blob(c, s, x, y, 0)
            c.set_source_rgba(*hexf(col), a)
            c.fill()
        p.put(*q, max(rx[1], ry[1]) * 1.3, f)


def streaks(seed, across, along, k):
    """Едва заметные волокна вдоль ствола: across штук в обхват, along вдоль."""
    g = np.random.default_rng(seed)
    a = np.zeros((S, S), np.float32)
    for q, w in ((1, 0.6), (3, 0.4)):
        n = g.random((along * q, across * q)).astype(np.float32) - 0.5
        n = np.pad(n, 2, mode="wrap")
        u = (np.arange(S) + 0.5) / S
        mx, my = np.meshgrid(u * across * q + 1.5, u * along * q + 1.5)
        a += w * cv2.remap(n, mx.astype(np.float32), my.astype(np.float32), cv2.INTER_CUBIC)
    c = 128 * (1 + k * a[..., None] * np.ones(3))
    return np.clip(c * (128 / c.mean()), 0, 255).astype(np.uint8)


def bark():
    """Ствол гладкий, как из пластилина: только мягкие волокна вдоль."""
    return streaks(61, 14, 3, 0.20)


def birch():
    """Береста: гладкая, с мягкими тёмными чёрточками в обхват, у середины они толще."""
    g = np.random.default_rng(37)
    p = Pad((0, 0, 0))
    for i, q in enumerate(scatter(g, 22, 150)):
        L, w = (g.uniform(60, 150), g.uniform(7, 12)) if i > 6 else (g.uniform(170, 260), g.uniform(20, 32))

        def f(c, L=L, w=w, b=g.uniform(-6, 6)):
            stroke(c, L, w, b)
            c.set_source_rgba(1, 1, 1, 1)
            c.fill()
        p.put(*q, 180, f)
    m = cv2.GaussianBlur(np.pad(p.array()[..., 0].astype(np.float32) / 255, 16, mode="wrap"), (0, 0), 2.6)[16:-16, 16:-16]
    a = field(38, 260, 0.5, 1.4)
    c = 130.0 + 7 * a[..., None] + np.zeros((S, S, 3))
    c = c + (np.array([58, 52, 56]) - c) * m[..., None] * 0.92
    return moulded(c, field(39, 90, 0.5, 1.4) * 4 - m * 3, 0.24)


def palm():
    """Ствол пальмы: звенья вылеплены в модели, на картинке одни волокна."""
    return streaks(41, 12, 4, 0.14)


def grey(c, h, depth, warm=1.0):
    """Серый лист-множитель: рельеф h на краске c, среднее ровно 128."""
    a = moulded(c, h, depth, warm).astype(np.float32)
    return np.clip(a * (128 / a.reshape(-1, 3).mean(0)), 0, 255).astype(np.uint8)


def grain():
    """Доска вдоль: мягкие волокна-бороздки, редкие короткие трещинки и пара гладких сучков."""
    a, b = field(41, 30, 13, 1), field(42, 12, 16, 1)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    k = a * 0.6 + b * 0.4
    c = np.where(k[..., None] > 0, spread((130, 129, 128), (142, 140, 135), k), spread((130, 129, 128), (106, 98, 92), -k))
    h = a * 5 + b * 2.6
    g = np.random.default_rng(43)
    for q in scatter(g, 4, 360):
        dx, dy = (x - q[0] + S / 2) % S - S / 2, (y - q[1] + S / 2) % S - S / 2
        r = np.hypot(dx / 58, dy / 34)
        eye = np.clip(1 - r, 0, 1)
        c = c * (1 - 0.26 * np.clip(eye * 3, 0, 1)[..., None] * (0.7 + 0.3 * np.cos(r * 16))[..., None])
        h = h + np.clip(1 - r ** 2, 0, 1) * 12
    p = Pad((0, 0, 0))
    for q in scatter(g, 26, 120):
        L, w, b2 = g.uniform(60, 190), g.uniform(3.0, 5.0), g.uniform(-6, 6)

        def f(c2, L=L, w=w, b2=b2):
            stroke(c2, L, w, b2)
            c2.set_source_rgba(1, 1, 1, 0.8)
            c2.fill()
        p.put(*q, L, f)
    t = cv2.GaussianBlur(p.array()[..., 0].astype(np.float32) / 255, (0, 0), 1.6)
    return grey(c * (1 - 0.24 * t[..., None]), h - t * 6, 0.34)


def rings():
    """Спил: мягкие годовые кольца от середины листа, край темнее, пара тонких трещинок."""
    y, x = (np.mgrid[0:S, 0:S].astype(np.float32) - S / 2) / (S / 2)
    r, t = np.hypot(x, y), np.arctan2(y, x)
    q = r * (1 + 0.030 * np.sin(t * 2 + 1.0) + 0.018 * np.sin(t * 5 + 2.2)) + 0.012 * field(47, 90)
    w = 0.5 + 0.5 * np.cos(q * 2 * math.pi * 7.0)
    c = spread((136, 133, 126), (110, 100, 90), (1 - w) ** 2 * (0.55 + 0.35 * np.clip(q, 0, 1)))
    for a, l0, l1 in ((0.6, 0.12, 0.62), (2.9, 0.20, 0.80), (4.4, 0.05, 0.45)):
        d = np.abs((t - a + math.pi) % (2 * math.pi) - math.pi) * r
        k = np.clip(1 - d / (0.012 * np.clip((l1 - r) / (l1 - l0), 0, 1) + 1e-4), 0, 1) * (r > l0 * 0.5)
        c = c * (1 - 0.30 * cv2.GaussianBlur(k, (0, 0), 1.5)[..., None])
    return grey(c, w * 5, 0.30)


def snow():
    """Снег: мягкие взбитые намёты, голубая тень с одной стороны, редкие искры."""
    a, b = field(71, 250, 1.5, 0.7), field(72, 110, 1.4, 0.7)
    k = a * 0.5 + b * 0.3
    c = spread(spread((234, 242, 253), (206, 222, 246), np.clip(-k, 0, 1)), (252, 254, 255), np.clip(k, 0, 1))
    o = moulded(c, a * 26 + b * 9 + field(73, 40) * 1.5, 0.22, 0.0).astype(np.float32)
    g = np.random.default_rng(74)
    for q in scatter(g, 30, 90):
        cv2.circle(o, (int(q[0]), int(q[1])), int(g.integers(2, 5)), (255, 255, 255), -1, cv2.LINE_AA)
    return np.clip(o, 0, 255).astype(np.uint8)


def weave():
    """Холст: нити крест-накрест короткими мазками, кое-где складка и узелок."""
    g = np.random.default_rng(71)
    p = Pad(GREY)
    n, step = 26, S / 26
    for i in range(n):
        for j in range(n):
            up = (i + j) % 2 == 0
            k = g.uniform(-9, 9)

            def f(c, up=up, k=k):
                c.rotate(0 if up else math.pi / 2)
                for dy, col, a in ((step * 0.20, INK, 0.30), (0, (150 + k, 147 + k, 142 + k) if up else (124 + k, 121 + k, 117 + k), 1.0), (-step * 0.14, GLINT, 0.28)):
                    c.save()
                    c.translate(0, dy)
                    stroke(c, step * 1.02, step * (0.34 if a > 0.9 else 0.10), 0)
                    c.set_source_rgba(*hexf(tuple(min(255, v) for v in col)), a)
                    c.fill()
                    c.restore()
            p.put((i + 0.5) * step, (j + 0.5) * step, step, f)
    for q in scatter(g, 9, 220):
        marks(p, q, g.uniform(220, 430), g.uniform(7, 13), g.uniform(-26, 26), g.uniform(0.9, 1.5), a=0.30)
    return p.array()


def clay():
    """Глина с круга: пологие кольца, светлый блик мазком, крапины и сколы."""
    g = np.random.default_rng(73)
    p = Pad(GREY)
    patches(p, g, 12, 220, (150, 280), (24, 46), 0.34)
    for q in scatter(g, 26, 120):
        marks(p, q, g.uniform(260, 620), g.uniform(4, 8), g.uniform(-10, 10), g.uniform(-0.04, 0.04), a=0.40)
    for q in scatter(g, 60, 70):
        r = g.uniform(5, 13)
        dark = g.random() < 0.65

        def f(c, r=r, dark=dark, s=int(q[0])):
            blob(c, np.random.default_rng(s), r * 1.3, r, 0.3, 6)
            c.set_source_rgba(*hexf(INK if dark else GLINT), 0.42 if dark else 0.55)
            c.fill()
        p.put(*q, 24, f)
    return p.array()


def soft():
    """Кожа, тесто, мешки, плоды: мягкие пятна, короткие штрихи и точки."""
    g = np.random.default_rng(79)
    p = Pad(GREY)
    patches(p, g, 16, 200, (90, 170), (60, 110), 0.40)
    for q in scatter(g, 40, 104):
        n, t = int(g.integers(2, 4)), g.uniform(-0.7, 0.3)
        for j in range(n):
            marks(p, (q[0] + j * 6, q[1] + j * g.uniform(18, 26)), g.uniform(46, 100), g.uniform(3.5, 6), g.uniform(-8, 8), t, a=0.40, glint=j == 0)
    for q in scatter(g, 50, 74):
        r = g.uniform(4, 8)

        def f(c, r=r):
            c.new_path()
            c.arc(0, 0, r, 0, 6.2832)
            c.set_source_rgba(*hexf(INK), 0.34)
            c.fill()
        p.put(*q, 14, f)
    return p.array()


def pads(rects, r):
    """Пухлые камни-подушки: rects - [x, y, ширина, высота] в точках, r - насколько скруглены. Высота 0..1 и номер камня."""
    h, who = np.zeros((S, S), np.float32), np.zeros((S, S), np.float32)
    g = np.random.default_rng(7)
    for x, y, w, t in rects:
        X, Y = np.arange(int(x - w / 2) - 2, int(x + w / 2) + 3), np.arange(int(y - t / 2) - 2, int(y + t / 2) + 3)
        dy, dx = np.meshgrid(Y - y, X - x, indexing="ij")
        # Расстояние до края скруглённого прямоугольника, внутрь - положительное.
        qx, qy = np.abs(dx) - (w / 2 - r), np.abs(dy) - (t / 2 - r)
        d = r - np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) - np.minimum(np.maximum(qx, qy), 0) * 0.999
        z = np.where(d > 0, 1 - np.clip(1 - d / (r * 1.25), 0, 1) ** 2.4, 0).astype(np.float32)
        ix = np.ix_(Y % S, X % S)
        k = g.uniform(-1, 1)
        who[ix] = np.where(z > 0, k, who[ix])
        h[ix] = np.maximum(h[ix], z)
    return h, who


def ashlar():
    """Каменная кладка: пухлые тёсаные камни вразбежку, швы мягкие и тёплые. Лист - 2,4 на 2,4 м, ряд - 0,4 м."""
    g = np.random.default_rng(83)
    rows = 6
    h, R = S / rows, []
    for j in range(rows):
        n = 3 if j % 2 else 4
        W = g.uniform(0.8, 1.25, n)
        W = W / W.sum() * S
        x = (0.5 if j % 2 else 0.0) * S / n + g.uniform(-30, 30)
        for w in W:
            R.append((x + w / 2, (j + 0.5) * h, w - 9, h - 9))
            x += w
    z, who = pads(R, 44)
    a = field(84, 150)
    c = spread(spread((134, 132, 129), (118, 113, 112), np.clip(-who, 0, 1)), (148, 145, 139), np.clip(who, 0, 1)) * (1 + 0.035 * a[..., None])
    c = c * (0.74 + 0.26 * np.clip(z * 3.2, 0, 1)[..., None])
    return grey(c, z * 26 + field(85, 60) * 1.6, 0.26)


def shingles():
    """Черепица: ряды пухлых язычков внахлёст, u - вдоль конька, v - вниз по скату. Лист - 2,4 на 2,4 м."""
    g = np.random.default_rng(89)
    rows, n = 6, 6
    h, w = S / rows, S / n
    K = g.uniform(-0.6, 0.6, (rows, n))
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    z, who = np.zeros((S, S), np.float32), np.zeros((S, S), np.float32)
    # Снизу вверх: верхний ряд ложится на нижний.
    for j in range(rows + 1, -2, -1):
        u = (x / w - (0.5 if j % 2 else 0.0)) % n
        i = np.floor(u).astype(int) % n
        t = (u % 1 - 0.5) * 2  # -1..1 поперёк язычка
        low = (j + 1.02) * h - np.clip(np.abs(t), 0, 1) ** 2.6 * h * 0.46  # нижний край дугой
        d = (low - y) / h  # сколько до края, в рядах
        on = d > 0
        top = np.clip(1 - np.clip(1 - d / 0.17, 0, 1) ** 2.2, 0, 1) * (1 - 0.45 * np.abs(t) ** 3.5) * np.clip(1.25 - d * 0.42, 0.3, 1)
        z = np.where(on, top, z)
        who = np.where(on, K[j % rows][i], who)
    c = spread(spread((133, 130, 128), (114, 104, 104), np.clip(-who, 0, 1)), (150, 145, 136), np.clip(who, 0, 1))
    c = c * (0.70 + 0.30 * np.clip(z * 1.5, 0, 1)[..., None])
    return grey(c, z * 30, 0.24)


def plaster():
    """Штукатурка: ровная, с большими мягкими разводами и едва заметными вмятинами от мастерка."""
    a, b = field(97, 240), field(98, 70, 1.6, 1)
    c = np.array([129, 128, 127], np.float32) * (1 + 0.030 * a[..., None] + 0.010 * b[..., None])
    return grey(c, field(99, 190) * 3 + b * 0.8, 0.14)


def cobbles():
    """Булыжник издали: вид сверху на ту же мостовую, что лежит вблизи (items.cobble), 1,8 на 1,8 м; u - вдоль x, v - вдоль z."""
    import items
    m = items.cobble(False)
    k, h = S / 1.8, np.zeros((S, S), np.float32)
    c = np.tile(np.array(items.hx(items.GROUT), np.float32), (S, S, 1))
    for P, C in zip(m.P[:-1], m.C[:-1]):  # последняя часть - земля под камнями
        ring = P[4:12][:, [0, 2]]
        a = np.unwrap(np.arctan2(*(ring - ring.mean(0)).T[::-1]))
        ring = ring[np.argsort(a)]
        one = np.zeros((S * 3, S * 3), np.uint8)
        cv2.fillPoly(one, [((ring + 0.9) * k + S).astype(np.int32)], 1)
        one = (cv2.GaussianBlur(one.astype(np.float32), (0, 0), 0.034 * k) > 0.47).astype(np.uint8)  # окатанные углы
        d = cv2.distanceTransform(one, cv2.DIST_L2, 5) / k
        z = np.sqrt(np.clip(1 - (1 - np.clip(d / 0.17, 0, 1)) ** 2, 0, 1)).astype(np.float32)
        for i in range(3):
            for j in range(3):
                q = z[i * S:i * S + S, j * S:j * S + S]
                on = q > h
                h = np.maximum(h, q)
                c[on] = C[0]
    c = c * 255 * (0.84 + 0.16 * np.clip(h * 1.25, 0, 1)[..., None])
    a = moulded(c, h * 40, 0.26).astype(np.float32) / 255
    return np.clip(a / np.mean([items.hx(q) for q in items.ROCKS], 0) * 128, 0, 255).astype(np.uint8)


def lab(a):
    return cv2.cvtColor(a.astype(np.float32) / 255, cv2.COLOR_RGB2LAB)


def tone(a, want, keep, chroma=1.0):
    """Привести картинку к нужному среднему цвету, сохранив рисунок."""
    L = lab(a)
    m = L.reshape(-1, 3).mean(0)
    t = lab(np.array([[want]], np.uint8))[0, 0]
    L = (L - m) * [keep, keep * chroma, keep * chroma] + t
    o = np.clip(cv2.cvtColor(L.astype(np.float32), cv2.COLOR_LAB2RGB) * 255, 0, 255)
    return o.astype(np.uint8)


def lumps(n=512, tile=2.6, whose=False):
    """Каменная стена из пухлых валунов: в красном и зелёном - наклон, в синем - насколько точка открыта (щели тёмные), в прозрачности - высота: по ней камни у ног поднимаются по-настоящему."""
    rng = np.random.default_rng(11)
    y, x = np.mgrid[0:n, 0:n] * (tile / n)
    h = np.full((n, n), -1.0)
    spots = []
    for r0, count in ((0.42, 9), (0.30, 26), (0.20, 60), (0.12, 90)):
        for _ in range(count * 30):
            if count == 0:
                break
            p, r = rng.random(2) * tile, r0 * rng.uniform(0.85, 1.12)
            if all(math.hypot(*[min(abs(a - b), tile - abs(a - b)) for a, b in zip(p, q)]) > (r + s) * 0.80 for q, s in spots):
                spots.append((p, r))
                count -= 1
    near, own = np.full((n, n), 1e9), np.zeros((n, n, 3))
    dice = np.random.default_rng(5).permutation(len(spots)) / max(len(spots) - 1, 1)
    for i, (p, r) in enumerate(spots):
        if whose:
            p = np.round(p * n / tile) * tile / n
        a, e, lift = rng.uniform(0, math.pi), rng.uniform(0.78, 1.0), rng.uniform(-0.03, 0.05)
        dx = (x - p[0] + tile / 2) % tile - tile / 2
        dy = (y - p[1] + tile / 2) % tile - tile / 2
        u, v = dx * math.cos(a) + dy * math.sin(a), (dy * math.cos(a) - dx * math.sin(a)) / e
        d = np.sqrt(u * u + v * v) / r
        d = np.clip(d * (1 + 0.05 * np.sin(np.arctan2(v, u) * 3 + p[0] * 9)), 0, None)
        cap = np.where(d < 1.06, r * 0.75 * np.sqrt(np.clip(1.06 - d ** 2.4, 0, None)) + lift, -1.0)
        # Чей это ком: тот, что здесь выше, а в щели - ближний.
        mine = np.where(cap > -0.5, -cap - 10, d)
        won = mine < near
        near[won] = mine[won]
        own[won] = np.stack([np.round(-dx * n / tile) + 128, np.round(-dy * n / tile) + 128, np.full_like(dx, 5 + 245 * dice[i])], -1)[won]
        h = np.maximum(h, cap)
    if whose:
        return np.clip(own + 0.5, 0, 255).astype(np.uint8)
    h = np.maximum(h, -0.02 + 0.02 * np.sin(x * 2 * math.pi / tile * 3) * np.sin(y * 2 * math.pi / tile * 2))
    pad = lambda a: np.pad(a, 24, mode="wrap")
    cut = lambda a: a[24:-24, 24:-24]
    soft_h = cut(cv2.GaussianBlur(pad(h).astype(np.float32), (0, 0), 2.6))
    gx = (np.roll(soft_h, -1, 1) - np.roll(soft_h, 1, 1)) / (2 * tile / n)
    gy = (np.roll(soft_h, -1, 0) - np.roll(soft_h, 1, 0)) / (2 * tile / n)
    ao = np.clip(0.5 + (soft_h - cut(cv2.GaussianBlur(pad(h).astype(np.float32), (0, 0), 16))) * 6.5, 0, 1)
    k = np.sqrt(gx * gx + gy * gy + 1)
    high = 0.1 + 0.9 * np.clip((soft_h + 0.04) / 0.36, 0, 1)  # не меньше 0.1: у прозрачных точек импорт портит цвет
    pic = np.stack([-gx / k * 0.5 + 0.5, -gy / k * 0.5 + 0.5, ao, high], -1)
    return np.clip(pic * 255, 0, 255).astype(np.uint8)


def clods():
    """Какому кому принадлежит точка картинки lumps: в красном и зелёном - сколько точек до его середины (128 - ноль), в синем - жребий. Точки целые: иначе один ком решал бы вразнобой. По ней песок и земля делят комья целиком."""
    return lumps(whose=True)


def dents(rock, n=640, tile=16.5):
    """Мягкие вмятины земли одним листом: крупные валуны карты lumps через 3,3 м и повёрнутые мелкие через 1,27 м (на лист их ложится ровно
    5 и 13). Шейдер складывал их в каждой точке из двух проб с двумя уровнями каждая. Красный и зелёный - наклон, делённый на 1,6, синий -
    насколько точка открыта: 0,5 + 0,6 синего. Уровней у листа нет: вдали вмятины сходят на нет раньше, чем они понадобились бы."""
    mips = [rock[..., :3].astype(np.float64) / 255]
    for _ in range(4):
        m = mips[-1]
        mips.append((m[::2, ::2] + m[1::2, ::2] + m[::2, 1::2] + m[1::2, 1::2]) / 4)

    def tap(u, v, lod):
        out = 0
        for level, part in ((int(lod), 1 - lod % 1), (int(lod) + 1, lod % 1)):
            m = mips[level]
            k = len(m)
            x, y = u * k - 0.5, v * k - 0.5
            i, j = np.floor(x).astype(int), np.floor(y).astype(int)
            fx, fy = (x - i)[..., None], (y - j)[..., None]
            out = out + part * ((m[j % k, i % k] * (1 - fx) + m[j % k, (i + 1) % k] * fx) * (1 - fy) + (m[(j + 1) % k, i % k] * (1 - fx) + m[(j + 1) % k, (i + 1) % k] * fx) * fy)
        return out

    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n
    a = tap(x * 5, y * 5, 3.4)
    b = tap(y * 13 + 0.31, x * 13 + 0.31, 3.6)
    lean = (a[..., :2] * 2 - 1) + (b[..., 1::-1] * 2 - 1) * 0.55
    open_ = 0.55 + 0.5 * a[..., 2] * (0.6 + 0.4 * b[..., 2])
    return np.clip(np.dstack([lean / 3.2 + 0.5, (open_ - 0.5) / 0.6]) * 255 + 0.5, 0, 255).astype(np.uint8)


def main(src, out):
    pic = {"grass": grass(), "rock": rock(), "sand": sand()}
    pic |= {"floor": floor(), "wall": wall(), "heap": heap()}
    # Рисунок еле слышен, как в рендерах: говорит форма, а не картинка.
    keep = {"grass": (0.35, 0.5), "floor": (0.30, 0.6), "wall": (0.26, 0.6), "heap": (0.35, 0.7), "rock": (0.35, 0.5), "sand": (0.22, 0.5)}
    rows = [tone(pic[n], TONE[n], *keep[n]) for n in LAYERS]
    rows += [globals()[n]() for n in MARKS]
    ice = snow()
    ice = (ice * 0.45 + ice.reshape(-1, 3).mean(0) * 0.55).astype(np.uint8)
    rows += [ice, weave(), clay(), soft(), ashlar(), shingles(), plaster(), cobbles()]
    os.makedirs(out, exist_ok=True)
    cv2.imwrite(f"{out}/ground.png", np.concatenate(rows)[..., ::-1])
    cv2.imwrite(f"{out}/lumps.png", lumps()[..., [2, 1, 0, 3]])
    cv2.imwrite(f"{out}/clods.png", clods()[..., ::-1])
    cv2.imwrite(f"{out}/dents.png", dents(lumps())[..., ::-1])


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
