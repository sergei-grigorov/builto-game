#!/usr/bin/env python3
"""Рисованные картинки земли: трава, пол ямы, срез, насыпь, камень, песок. Все сшиваются сами с собой.

  ground.py <art/pictures> <game/assets/tex>

Срез, пол и насыпь - рисованные картинки 0.4.0, здесь они приводятся к общей палитре.
Трава, камень и песок рисуются кодом в том же духе: спокойная заливка, пятна в два-три тона, мазки.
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
TONE = {"grass": (136, 163, 80), "floor": (170, 124, 84), "wall": (146, 101, 69), "heap": (192, 148, 105), "rock": (158, 151, 153), "sand": (226, 203, 153)}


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


def grass():
    g = np.random.default_rng(5)
    base = (136, 163, 80)
    dark, lite = (116, 145, 74), (156, 180, 92)
    p = Pad(base)
    for q in scatter(g, 15, 190):
        col = dark if g.random() < 0.55 else lite
        for k, a in ((1.25, 0.16), (1.0, 0.24)):
            rx, ry, t = g.uniform(80, 150) * k, g.uniform(45, 80) * k, g.uniform(-0.6, 0.2)
            s = np.random.default_rng(int(q[0]))

            def f(c, col=col, a=a, rx=rx, ry=ry, t=t, s=s):
                blob(c, s, rx, ry, t)
                c.set_source_rgba(*hexf(col), a)
                c.fill()
            p.put(*q, 260, f)
    # Кустики из трёх-пяти травинок: тёмные у земли, светлые поверх.
    for i, q in enumerate(scatter(g, 120, 62)):
        up = g.random() < 0.5
        n = int(g.integers(3, 6))
        B = [((j - (n - 1) / 2) * g.uniform(6, 9), g.uniform(17, 34), (j - (n - 1) / 2) * 0.26 + g.uniform(-0.12, 0.12)) for j in range(n)]

        def f(c, B=B, up=up):
            for x, h, t in B:
                c.save()
                c.translate(x, 0)
                c.rotate(t)
                c.new_path()
                c.move_to(-3.4, 0)
                c.curve_to(-3.0, -h * 0.5, -1.0, -h * 0.8, 1.6, -h)
                c.curve_to(2.0, -h * 0.7, 3.4, -h * 0.4, 3.4, 0)
                c.close_path()
                c.set_source_rgba(*hexf(mix(lite, (190, 203, 118), 0.35) if up else dark), 0.62 if up else 0.70)
                c.fill()
                c.restore()
        p.put(*q, 50, f)
    return p.array()


def crack(p, g, x, y, turn, n, w):
    """Трещина: ломаный мазок, который к концу сходит на нет, под ним - светлый скол."""
    P, d = [(0.0, 0.0)], turn
    for _ in range(n):
        L = g.uniform(38, 85)
        d += g.uniform(-0.75, 0.75)
        P.append((P[-1][0] + math.cos(d) * L, P[-1][1] + math.sin(d) * L * 0.8))
        d = d * 0.5 + turn * 0.5
    P = np.array(P)
    T = np.gradient(P, axis=0)
    N = np.stack([-T[:, 1], T[:, 0]], 1) / np.linalg.norm(T, axis=1, keepdims=True)
    k = np.sin(np.linspace(0.12, 1, len(P)) * math.pi)[:, None] ** 0.8 * w
    k[-1] = 0

    def f(c):
        for off, col, al in ((np.array([1.5, w * 1.25]), (190, 183, 178), 0.85), (np.zeros(2), (104, 96, 110), 0.85)):
            Q = np.concatenate([P + N * k + off, (P - N * k + off)[::-1]])
            c.new_path()
            for q in Q:
                c.line_to(*q)
            c.close_path()
            c.set_source_rgba(*hexf(col), al)
            c.fill()
    p.put(x, y, 420, f)


def chip(p, g, x, y, r):
    """Вросший обломок: угловатый, верх светлый, низ в тени - как валуны на лугу."""
    n = 6
    A = np.sort(np.arange(n) * 6.283 / n + g.uniform(-0.3, 0.3, n))
    V = np.stack([np.cos(A) * r * g.uniform(0.85, 1.15, n), np.sin(A) * r * 0.62 * g.uniform(0.85, 1.15, n)], 1)
    c0 = V.mean(0) + [g.uniform(-0.12, 0.12) * r, -0.10 * r]

    def f(c):
        c.new_path()
        for q in V:
            c.line_to(q[0] + 2, q[1] + r * 0.12)
        c.close_path()
        c.set_source_rgba(*hexf((104, 96, 110)), 0.75)
        c.fill()
        for i in range(n):
            a, b = V[i], V[(i + 1) % n]
            up = -(a[1] + b[1]) / 2 / (r * 0.62)
            col = mix((158, 151, 153), (194, 187, 181), up) if up > 0 else mix((158, 151, 153), (128, 120, 131), -up)
            c.new_path()
            c.move_to(*c0)
            c.line_to(*a)
            c.line_to(*b)
            c.close_path()
            c.set_source_rgb(*hexf(col))
            c.fill_preserve()
            c.set_line_width(1.2)
            c.stroke()
    p.put(x, y, r * 1.6, f)


def rock():
    """Скала: спокойная заливка с большими пятнами, редкие трещины и вросшие обломки. Грани даёт сама форма земли."""
    g = np.random.default_rng(12)
    p = Pad((158, 151, 153))
    for q in scatter(g, 13, 210):
        col, s, x, y, t = ((143, 135, 142), (170, 163, 161))[int(g.random() < 0.5)], np.random.default_rng(int(q[0] * 7)), g.uniform(120, 250), g.uniform(55, 115), g.uniform(-0.25, 0.25)

        def f(c, col=col, s=s, x=x, y=y, t=t):
            blob(c, s, x, y, t, 11, 0.20)
            c.set_source_rgba(*hexf(col), 0.62)
            c.fill()
        p.put(*q, 330, f)
    for i, q in enumerate(scatter(g, 7, 300)):
        crack(p, g, *q, (0.25, -0.5, 1.2, 0.1, 2.6, -0.2, 0.7)[i % 7], 3 + i % 3, g.uniform(3.5, 6.0))
    for q in scatter(g, 9, 220):
        chip(p, g, *q, g.uniform(20, 52))
    for q in scatter(g, 16, 150):
        L, w, b2 = g.uniform(28, 70), g.uniform(2.0, 3.4), g.uniform(-6, 6)
        marks(p, q, L, w, b2, g.uniform(-0.5, 0.5), (112, 104, 117), 0.6)
    return p.array()


def sand():
    g = np.random.default_rng(23)
    base = (226, 203, 153)
    p = Pad(base)
    for q in scatter(g, 12, 220):
        col = (212, 186, 137) if g.random() < 0.5 else (236, 217, 172)
        rx, ry = g.uniform(130, 220), g.uniform(40, 75)
        for k, a in ((1.2, 0.30), (1.0, 0.45)):
            def f(c, rx=rx * k, ry=ry * k, col=col, a=a, s=int(q[0])):
                blob(c, np.random.default_rng(s), rx, ry, -0.12)
                c.set_source_rgba(*hexf(col), a)
                c.fill()
            p.put(*q, 330, f)
    # Рябь от ветра: пологие мазки рядами.
    for q in scatter(g, 46, 105):
        L, w, b = g.uniform(110, 230), g.uniform(3.0, 5.5), g.uniform(-12, 12)

        def f(c, L=L, w=w, b=b):
            c.rotate(-0.10)
            c.save()
            c.translate(0, -w * 1.6)
            stroke(c, L * 0.9, w * 0.9, b)
            c.set_source_rgba(*hexf((241, 225, 184)), 0.75)
            c.fill()
            c.restore()
            stroke(c, L, w, b)
            c.set_source_rgba(*hexf((203, 175, 126)), 0.62)
            c.fill()
        p.put(*q, 260, f)
    for q in scatter(g, 34, 110):
        r = g.uniform(4, 9)

        def f(c, r=r, s=int(q[1])):
            for dy, col in ((r * 0.35, (178, 150, 112)), (0, (214, 194, 158))):
                c.save()
                c.translate(0, dy)
                blob(c, np.random.default_rng(s), r * 1.4, r, 0.1, 7, 0.12)
                c.set_source_rgb(*hexf(col))
                c.fill()
                c.restore()
        p.put(*q, 24, f)
    return p.array()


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


def bark():
    """Кора: длинные вертикальные трещины вразбежку, между ними пластины разного тона."""
    g = np.random.default_rng(31)
    p = Pad(GREY)
    patches(p, g, 34, 120, (26, 48), (90, 190))
    for q in scatter(g, 62, 84):
        marks(p, q, g.uniform(130, 330), g.uniform(5, 11), g.uniform(-26, 26), math.pi / 2 + g.uniform(-0.10, 0.10))
    for q in scatter(g, 60, 60):
        marks(p, q, g.uniform(40, 90), g.uniform(2.5, 4), g.uniform(-8, 8), math.pi / 2 + g.uniform(-0.3, 0.3), a=0.5, glint=False)
    return p.array()


def birch():
    """Береста: чёрные поперечные чёрточки и редкие ромбы."""
    g = np.random.default_rng(37)
    p = Pad(GREY)
    patches(p, g, 16, 180, (90, 170), (24, 50), 0.12)
    dark = (40, 36, 42)
    for q in scatter(g, 60, 78):
        marks(p, q, g.uniform(50, 190), g.uniform(3.5, 9), g.uniform(-5, 5), 0, dark, 0.92, False)
    for q in scatter(g, 7, 300):
        s, w = np.random.default_rng(int(q[1])), g.uniform(50, 90)

        def f(c, s=s, w=w):
            blob(c, s, w, w * 0.62, 0, rough=0.3)
            c.set_source_rgba(*hexf(dark), 0.88)
            c.fill()
        p.put(*q, 150, f)
        for k in (-1, 1):
            marks(p, (q[0], q[1] + k * w * 0.75), w * 3.2, 7, k * 16, 0, dark, 0.8, False)
    return p.array()


def palm():
    """Ствол пальмы: кольца-рубцы неровной толщины, под каждым светлый край."""
    g = np.random.default_rng(41)
    p = Pad(GREY)
    x = np.arange(S + 1)
    for k in range(5):
        y0 = (k + 0.5) * S / 5
        ph = g.uniform(0, 6.28, 5)
        y = y0 + 11 * np.sin(x * 6.2832 / S + ph[0]) + 5 * np.sin(x * 6.2832 * 3 / S + ph[1])
        w = 12 + 7 * np.sin(x * 6.2832 / S + ph[2]) + 4 * np.sin(x * 6.2832 * 2 / S + ph[3])
        for dy, m, col, a in ((-17, 0.9, GLINT, 0.75), (0, 1.0, (70, 54, 64), 0.85)):
            def f(c, y=y, w=w, dy=dy, m=m):
                c.new_path()
                for i in range(0, S + 1, 16):
                    c.line_to(x[i], y[i] + dy - w[i] * m)
                for i in range(S, -1, -16):
                    c.line_to(x[i], y[i] + dy + w[i] * m)
                c.close_path()
            for sh in (-S, 0, S):
                p.c.save()
                p.c.translate(0, sh)
                f(p.c)
                p.c.set_source_rgba(*hexf(col), a)
                p.c.fill()
                p.c.restore()
    for q in scatter(g, 46, 90):
        marks(p, q, g.uniform(40, 110), g.uniform(2, 4), g.uniform(-8, 8), math.pi / 2 + g.uniform(-0.15, 0.15), a=0.42, glint=False)
    return p.array()


def grain():
    """Доска вдоль: волокна длинными тонкими мазками и несколько сучков."""
    g = np.random.default_rng(43)
    p = Pad(GREY)
    patches(p, g, 22, 150, (160, 330), (16, 34), 0.34)
    for q in scatter(g, 74, 46):
        marks(p, q, g.uniform(220, 640), g.uniform(2.2, 4.6), g.uniform(-14, 14), g.uniform(-0.02, 0.02), a=0.62)
    for q in scatter(g, 5, 330):
        w = g.uniform(20, 32)

        def f(c, w=w):
            for k, col, a in ((2.3, (150, 146, 140), 0.55), (1.75, INK, 0.45), (1.35, (140, 134, 130), 1.0), (0.8, INK, 0.75)):
                c.save()
                c.scale(1.5, 1)
                c.new_path()
                c.arc(0, 0, w * k, 0, 6.2832)
                c.restore()
                c.set_source_rgba(*hexf(col), a)
                c.fill()
        p.put(*q, 130, f)
    return p.array()


def rings():
    """Спил: годовые кольца от середины листа и пара трещин."""
    g = np.random.default_rng(47)
    p = Pad((134, 132, 128))
    c = p.c
    c.translate(S / 2, S / 2)
    ph = g.uniform(0, 6.28, 3)
    for k in range(9, 0, -1):
        r = k * 58 + g.uniform(-8, 8)
        for w, col, a in ((9, INK, 0.55), (-9, GLINT, 0.0)):
            c.new_path()
            for i in range(97):
                t = i * 6.2832 / 96
                q = r * (1 + 0.035 * math.sin(t * 2 + ph[0]) + 0.02 * math.sin(t * 5 + ph[1]))
                c.line_to(q * math.cos(t), q * math.sin(t))
            c.close_path()
            c.set_source_rgba(*hexf(col), a)
            c.set_line_width(5 + 3 * (k % 2))
            c.stroke()
    for t in (0.6, 2.9, 4.4):
        c.save()
        c.rotate(t)
        c.translate(250, 0)
        stroke(c, 300, 5, 6)
        c.set_source_rgba(*hexf(INK), 0.6)
        c.fill()
        c.restore()
    return p.array()


def snow():
    """Снег: мягкие намёты с голубой тенью снизу и белым гребнем, рябь от ветра, лунки и искры."""
    g = np.random.default_rng(61)
    base, shade, deep, lite = (232, 240, 252), (206, 222, 246), (186, 206, 238), (252, 254, 255)
    p = Pad(base)
    # Большие спокойные пятна: где намело, там светлее.
    for q in scatter(g, 12, 230):
        rx, ry, t, up, s = g.uniform(130, 220), g.uniform(70, 120), g.uniform(-0.3, 0.3), g.random() < 0.6, int(q[0])

        def f(c, rx=rx, ry=ry, t=t, up=up, s=s):
            for k, a in ((1.22, 0.30), (1.0, 0.45)):
                blob(c, np.random.default_rng(s), rx * k, ry * k, t)
                c.set_source_rgba(*hexf(lite if up else mix(base, shade, 0.6)), a)
                c.fill()
        p.put(*q, 330, f)
    # Гребни намётов: длинная дуга тени, над ней белый гребень. Концы сходят на нет.
    for q in scatter(g, 19, 165):
        L, w, b, t = g.uniform(210, 400), g.uniform(9, 17), g.uniform(18, 40) * (1 if g.random() < 0.75 else -1), g.uniform(-0.28, 0.16)

        def f(c, L=L, w=w, b=b, t=t):
            c.rotate(t)
            for dy, kl, kw, col, a in ((w * 1.5, 0.92, 1.5, shade, 0.85), (w * 0.7, 0.80, 0.62, deep, 0.80), (-w * 0.65, 1.0, 1.0, lite, 1.0)):
                c.save()
                c.translate(0, dy)
                stroke(c, L * kl, w * kw, b)
                c.set_source_rgba(*hexf(col), a)
                c.fill()
                c.restore()
        p.put(*q, 260, f)
    # Мелкая рябь пачками и редкие лунки.
    for q in scatter(g, 22, 130):
        n, t = int(g.integers(2, 4)), g.uniform(-0.25, 0.1)
        M = [(g.uniform(-14, 14), j * g.uniform(14, 19), g.uniform(40, 86), g.uniform(2.2, 3.6)) for j in range(n)]

        def f(c, M=M, t=t):
            c.rotate(t)
            for x, y, L, w in M:
                c.save()
                c.translate(x, y)
                stroke(c, L, w, 6)
                c.set_source_rgba(*hexf(shade), 0.9)
                c.fill()
                c.restore()
        p.put(*q, 130, f)
    # Искры - четырёхлучевые звёздочки.
    for q in scatter(g, 40, 80):
        r = g.uniform(6, 13)

        def f(c, r=r):
            c.new_path()
            for i in range(8):
                a, k = i * math.pi / 4, r if i % 2 == 0 else r * 0.24
                c.line_to(math.cos(a) * k, math.sin(a) * k)
            c.close_path()
            c.set_source_rgba(1, 1, 1, 1)
            c.fill()
        p.put(*q, 20, f)
    return p.array()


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


def stone(p, x, y, w, h, k, r, chip=None):
    """Камень спокойной заливкой: скруглённый, чуть светлее сверху, чуть темнее снизу, изредка скол мазком."""
    base = tuple(int(np.clip(v * (1 + k), 0, 255)) for v in (131, 128, 126))

    def shape(c, d=0.0):
        X, Y = w / 2 - d, h / 2 - d
        c.new_path()
        c.arc(X - r, -Y + r, r, -1.571, 0)
        c.arc(X - r, Y - r, r, 0, 1.571)
        c.arc(-X + r, Y - r, r, 1.571, 3.142)
        c.arc(-X + r, -Y + r, r, 3.142, 4.712)
        c.close_path()

    def f(c):
        shape(c)
        c.set_source_rgb(*hexf(base))
        c.fill_preserve()
        c.clip()
        c.set_source_rgba(1, 1, 1, 0.09)
        c.rectangle(-w / 2, -h / 2, w, h * 0.16)
        c.fill()
        c.set_source_rgba(*hexf(INK), 0.10)
        c.rectangle(-w / 2, h * 0.36, w, h * 0.2)
        c.fill()
        if chip:
            c.translate(chip[0] * w * 0.3, chip[1] * h * 0.25)
            c.rotate(chip[2])
            stroke(c, chip[3], 4.5, 3)
            c.set_source_rgba(*hexf(INK), 0.16)
            c.fill()
    p.put(x, y, max(w, h) * 0.6 + 20, f)


def ashlar():
    """Каменная кладка: крупные тёсаные камни вразбежку, швы мягкие. Лист - 2,4 на 2,4 м, ряд - 0,4 м."""
    g = np.random.default_rng(83)
    p = Pad((104, 98, 101))
    rows = 6
    h = S / rows
    for j in range(rows):
        n = 3 if j % 2 else 4
        W = g.uniform(0.8, 1.25, n)
        W = W / W.sum() * S
        x = (0.5 if j % 2 else 0.0) * S / n + g.uniform(-30, 30)
        for w in W:
            chip = (g.uniform(-1, 1), g.uniform(-1, 1), g.uniform(-0.5, 0.2), g.uniform(40, 80)) if g.random() < 0.35 else None
            stone(p, (x + w / 2) % S, (j + 0.5) * h, w - 11, h - 11, g.choice([0.0, 0.0, 0.035, -0.035, 0.06]), 20, chip)
            x += w
    return p.array()


def shingles():
    """Черепица: ряды полукруглых пластин внахлёст, u - вдоль конька, v - вниз по скату. Лист - 2,4 на 2,4 м."""
    g = np.random.default_rng(89)
    p = Pad((112, 104, 108))
    rows, n = 6, 6
    h, w = S / rows, S / n
    K = g.choice([0.0, 0.0, 0.0, 0.07, -0.07], (rows, n))
    # Снизу вверх: верхний ряд ложится на нижний. По высоте лист заворачиваем сами, иначе шов ляжет не в том порядке.
    for j in range(rows + 1, -3, -1):
        for i in range(n):
            base = 131 * (1 + K[j % rows][i])
            x, y = (i + (0.5 if j % 2 else 0.0) + 0.5) * w, (j + 0.5) * h

            def f(c, base=base):
                X = w / 2 - 2

                def edge(go):
                    go(X, h * 0.14)
                    c.curve_to(X, h * 0.56, X * 0.5, h * 0.62, 0, h * 0.62)
                    c.curve_to(-X * 0.5, h * 0.62, -X, h * 0.56, -X, h * 0.14)
                c.new_path()
                c.move_to(-X, -h * 0.8)
                c.line_to(X, -h * 0.8)
                edge(c.line_to)
                c.close_path()
                c.set_source_rgb(*hexf((base + 3, base, base - 2)))
                c.fill_preserve()
                c.save()
                c.clip()
                c.set_source_rgba(*hexf(INK), 0.14)
                c.rectangle(-X, -h * 0.8, X * 2, h * 0.40)
                c.fill()
                c.restore()
                c.set_source_rgba(*hexf(INK), 0.26)
                c.set_line_width(8)
                c.new_path()
                edge(c.move_to)
                c.stroke()
            for dx in (-S, 0, S):
                p.c.save()
                p.c.translate(x + dx, y)
                f(p.c)
                p.c.restore()
    return p.array()


def plaster():
    """Штукатурка: ровная заливка, пара светлых разводов и редкие короткие мазки."""
    g = np.random.default_rng(97)
    p = Pad((129, 128, 127))
    patches(p, g, 5, 330, (190, 300), (60, 110), 0.07)
    for q in scatter(g, 9, 250):
        marks(p, q, g.uniform(70, 150), g.uniform(4, 7), g.uniform(-12, 12), g.uniform(-0.2, 0.2), a=0.13)
    return p.array()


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


def main(src, out):
    pic = {"grass": grass(), "rock": rock(), "sand": sand()}
    for n in ("floor", "wall", "heap"):
        pic[n] = cv2.imread(f"{src}/{n}.png", 1)[..., ::-1]
    keep = {"grass": (1.0, 1.0), "floor": (0.95, 0.8), "wall": (0.92, 0.75), "heap": (0.80, 0.7), "rock": (1.0, 1.0), "sand": (1.0, 1.0)}
    rows = [tone(pic[n], TONE[n], *keep[n]) for n in LAYERS]
    rows += [globals()[n]() for n in MARKS]
    rows += [snow(), weave(), clay(), soft(), ashlar(), shingles(), plaster()]
    os.makedirs(out, exist_ok=True)
    cv2.imwrite(f"{out}/ground.png", np.concatenate(rows)[..., ::-1])


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
