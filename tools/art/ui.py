#!/usr/bin/env python3
"""Деревянный интерфейс: дощечки, ячейки, кнопки, часы и шкалы.

  ui.py <art/pictures> <game/assets/ui>

Картинки вдвое крупнее своих размеров на экране. Шкалы собраны из рисованных дощечек 0.4.0:
отдельно пустая дощечка, отдельно полоска, отдельно значок поверх неё.
"""

import os
import sys

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from paint import fbm, hexc, save, ss

SRC, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)


def grid(w, h):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return x + 0.5, y + 0.5


def rbox(x, y, x0, y0, x1, y1, r):
    """Расстояние до скруглённого прямоугольника, внутри меньше нуля."""
    qx = np.abs(x - (x0 + x1) / 2) - (x1 - x0) / 2 + r
    qy = np.abs(y - (y0 + y1) / 2) - (y1 - y0) / 2 + r
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def grain(w, h, seed, tile=True):
    """Волокна дерева вдоль x, -1..1."""
    a = fbm(w, h, 4, 24, 4, seed, tile)
    b = fbm(w, h, 2, 60, 3, seed + 5, tile)
    return 0.6 * a + 0.4 * b


def over(dst, col, a):
    """Наложить цвет с прозрачностью a на картинку RGBA."""
    a = np.clip(a, 0, 1)[..., None]
    na = a + dst[..., 3:] * (1 - a)
    dst[..., :3] = np.where(na > 0, (col * a + dst[..., :3] * dst[..., 3:] * (1 - a)) / np.maximum(na, 1e-6), 0)
    dst[..., 3:] = na


def aa(d):
    return np.clip(0.5 - d, 0, 1)


def plaque(w, h, r, light, dark, rim, seed, glow=None, sunk=False, line=5.0):
    """Дощечка с тёмным ободком, светлой фаской и волокнами."""
    im = np.zeros((h, w, 4), np.float32)
    x, y = grid(w, h)
    d = rbox(x, y, 3, 2, w - 3, h - 7, r)
    over(im, hexc(0x2A1608), 0.34 * ss(4, -4, rbox(x, y - 5, 3, 2, w - 3, h - 7, r)))
    over(im, hexc(rim), aa(d))
    g = grain(w, h, seed, False)
    t = np.clip(y / h, 0, 1)[..., None]
    base = hexc(light) * (1 - t) + hexc(dark) * t
    base = base * (1 + 0.045 * g[..., None])
    base = base * (1 - 0.10 * ss(0.34, 0.46, g)[..., None])
    over(im, base, aa(d + line))
    hi, lo = (0x5A3517, 0xFFF0C8) if sunk else (0xFFF3D0, 0x8A5426)
    e = np.exp(-((d + line + 2.4) / 1.9) ** 2)
    up = np.clip((h * 0.5 - y) / (h * 0.5) * 1.4, -1, 1)
    over(im, hexc(hi), e * np.clip(up, 0, 1) * (0.55 if sunk else 0.85))
    over(im, hexc(lo), e * np.clip(-up, 0, 1) * (0.55 if sunk else 0.40))
    if glow is not None:
        over(im, hexc(glow), aa(np.abs(d + line * 0.5 + 1.0) - line * 0.62))
        over(im, hexc(0xFFF1B8), aa(np.abs(d + line * 0.5 + 1.0) - 1.0) * 0.8)
    return im


def boards():
    """Стена из досок: повторяется без шва. Две доски по 128 точек."""
    W, H = 512, 256
    im = np.ones((H, W, 4), np.float32)
    x, y = grid(W, H)
    for k in range(2):
        s = slice(k * 128, k * 128 + 128)
        g = grain(W, 128, 11 + k * 7)
        tone = (1.0, 0.94)[k]
        c = hexc(0x8F5F36) * tone * (1 + 0.07 * g[..., None])
        c = c * (1 - 0.13 * ss(0.28, 0.40, g)[..., None])
        yy = y[s] - k * 128
        c = c * (1 + 0.10 * np.exp(-((yy - 5) / 3) ** 2) - 0.10 * np.exp(-((yy - 123) / 4) ** 2))[..., None]
        c = np.where((yy < 2.5)[..., None], hexc(0x4A2B14), c)
        # стык досок и гвозди
        jx = (150, 400)[k]
        c = np.where((np.abs(x[s] - jx) < 1.8)[..., None], hexc(0x4A2B14), c)
        c = c * (1 + 0.10 * np.exp(-((x[s] - jx - 4) / 2.5) ** 2))[..., None]
        for nx in (jx - 16, jx + 16):
            for ny in (26, 102):
                d = np.hypot(x[s] - nx, yy - ny)
                c = c + (hexc(0x3A2412) - c) * aa(d - 5.0)[..., None]
                c = c + (hexc(0xB9A48A) - c) * aa(d - 3.4)[..., None]
                c = c + (hexc(0xF1E6D2) - c) * aa(np.hypot(x[s] - nx + 1, yy - ny + 1) - 1.2)[..., None]
        im[s, :, :3] = c
    return im


def frame():
    """Рамка панели: середина пустая, её заполняют доски."""
    n = 160
    im = np.zeros((n, n, 4), np.float32)
    x, y = grid(n, n)
    d = rbox(x, y, 5, 4, n - 5, n - 10, 36)
    over(im, hexc(0x1E1006), 0.42 * ss(5, -5, rbox(x, y - 6, 5, 4, n - 5, n - 10, 36)))
    over(im, hexc(0x4A2A12), aa(d))
    g = grain(n, n, 3, False)
    over(im, hexc(0xDDB077) * (1 + 0.05 * g[..., None]), aa(d + 5))
    over(im, hexc(0xFFF0CC), np.exp(-((d + 8) / 1.8) ** 2) * np.clip((n * 0.5 - y) / 60, 0, 1) * 0.9)
    over(im, hexc(0xA8703C), np.exp(-((d + 14) / 3) ** 2) * 0.6)
    over(im, hexc(0x4A2A12), aa(np.abs(d + 18.5) - 2.4))
    im[..., 3] *= 1 - aa(d + 20.5)
    # тень рамки на досках
    over(im, hexc(0x24120A), np.where(d < -20, 0.38 * np.exp((d + 20.5) / 6), 0))
    return im


def disc(n, light, dark, rim, seed, wood=True):
    im = np.zeros((n, n, 4), np.float32)
    x, y = grid(n, n)
    c, r = n / 2, n / 2 - 7
    d = np.hypot(x - c, y - c + 2) - r
    over(im, hexc(0x1E1006), 0.36 * ss(5, -5, np.hypot(x - c, y - c - 4) - r))
    over(im, hexc(rim), aa(d))
    t = np.clip(y / n, 0, 1)[..., None]
    b = hexc(light) * (1 - t) + hexc(dark) * t
    if wood:
        g = grain(n, n, seed, False)
        b = b * (1 + 0.05 * g[..., None]) * (1 - 0.10 * ss(0.30, 0.44, g)[..., None])
    over(im, b, aa(d + 5.5))
    up = np.clip((c - y) / r, -1, 1)
    e = np.exp(-((d + 9) / 2.2) ** 2)
    over(im, hexc(0xFFF6DA), e * np.clip(up, 0, 1) * 0.9)
    over(im, hexc(0x7A4418), e * np.clip(-up, 0, 1) * 0.35)
    return im


def clock():
    """Циферблат: спил бревна с годовыми кольцами и медными рисками."""
    n = 148
    im = disc(n, 0xF6DEAE, 0xE6BE84, 0x5A3517, 21, False)
    x, y = grid(n, n)
    c = n / 2
    r = np.hypot(x - c, y - c + 2) + 1.6 * np.sin(np.arctan2(y - c, x - c) * 3) + 1.2 * np.sin(np.arctan2(y - c, x - c) * 5 + 1)
    w = 0.5 + 0.5 * np.sin(r * 0.62)
    over(im, hexc(0xC98F52), ss(0.55, 0.95, w) * 0.42 * aa(r - 56))
    d = np.hypot(x - c, y - c + 2)
    over(im, hexc(0x8A5426), aa(np.abs(d - 57) - 3.2))
    over(im, hexc(0xC07C40), aa(np.abs(d - 57.4) - 1.6))
    for k in range(12):
        a = k * np.pi / 6
        big = k % 3 == 0
        ux, uy = np.sin(a), -np.cos(a)
        t = np.clip((x - c) * ux + (y - c + 2) * uy, 40 if big else 45, 50)
        q = np.hypot(x - c - ux * t, y - c + 2 - uy * t)
        over(im, hexc(0x4A2A12), aa(q - (3.0 if big else 1.8)))
    return im


def flame_icon():
    """Значок тепла в том же духе, что рисованные: тёмный контур, объём, блик."""
    n = 4
    W, H = 100 * n, 124 * n
    pts = np.array([[50, 4], [60, 22], [74, 34], [80, 50], [92, 44], [95, 66], [93, 90], [78, 110], [50, 119], [22, 110], [7, 90], [6, 66], [16, 48], [24, 58], [30, 34], [44, 22]], float)
    cur = []
    m = len(pts)
    for i in range(m):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[(i + 1) % m], pts[(i + 2) % m]
        for t in np.linspace(0, 1, 12, endpoint=False):
            cur.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    cur = (np.array(cur) * n).astype(np.int32)
    mask = np.zeros((H, W), np.uint8)
    cv2.fillPoly(mask, [cur], 255)
    din = cv2.distanceTransform(mask, cv2.DIST_L2, 5) / n
    im = np.zeros((H, W, 4), np.float32)
    x, y = grid(W, H)
    x, y = x / n, y / n
    over(im, hexc(0x6A2408), (din > 0).astype(np.float32))
    t = np.clip((y - 10) / 100, 0, 1)[..., None]
    over(im, hexc(0xFF7A22) * (1 - t) + hexc(0xF0480E) * t, ss(4.5, 5.5, din))
    inner = np.hypot((x - 50) / 30, (y - 84) / 32) - 1 + 0.16 * np.sin(x * 0.22) * ss(84, 50, y)
    over(im, hexc(0xFFC23A), ss(0.03, -0.03, inner) * ss(8, 9.5, din))
    inner = np.hypot((x - 50) / 16, (y - 94) / 19) - 1
    over(im, hexc(0xFFF2A8), ss(0.05, -0.05, inner))
    over(im, hexc(0xFFE2C0), 0.75 * ss(1.0, 0.7, np.hypot((x - 31 - (y - 60) * -0.12) / 3.4, (y - 58) / 13)))
    return cv2.resize(im, (100, 124), interpolation=cv2.INTER_AREA)


# место шкалы на дощечке: трубка (x0, y0, x1, y1), правый край полоски, контур значка
GAUGES = {
    "food": (62, 128, 372, [(178, 48), (184, 62), (185, 78), (178, 98), (164, 113), (146, 121), (120, 122), (100, 127), (92, 137), (89, 150), (82, 159), (70, 161), (62, 154), (60, 144), (49, 141), (45, 131), (51, 120), (66, 116), (78, 116), (80, 104), (88, 88), (92, 64), (106, 44), (124, 34), (142, 32), (162, 37)]),
    "drop": (62, 128, 852, [(576, 29), (584, 40), (598, 58), (612, 78), (622, 96), (625, 110), (621, 128), (610, 145), (594, 154), (576, 157), (558, 154), (542, 144), (532, 126), (530, 106), (536, 88), (550, 64), (566, 40)]),
    "bolt": (208, 272, 372, [(88, 180), (142, 180), (147, 187), (134, 222), (152, 226), (157, 234), (152, 244), (90, 306), (80, 308), (73, 301), (90, 260), (62, 259), (58, 251)]),
    "heat": (208, 272, 852, None),
}

# где на дощечке теперь стоит трубка: левый и правый край
TUBE = {"food": (152, 482), "drop": (634, 964), "bolt": (152, 482), "heat": (634, 964)}


def capsule(h, w, r):
    """Маска скруглённой полоски."""
    m = np.zeros((h * 4, w * 4), np.uint8)
    r4 = int(r * 4)
    cv2.rectangle(m, (r4, 0), (w * 4 - r4 - 1, h * 4 - 1), 255, -1)
    cv2.rectangle(m, (0, r4), (w * 4 - 1, h * 4 - r4 - 1), 255, -1)
    for x in (r4, w * 4 - r4 - 1):
        for y in (r4, h * 4 - r4 - 1):
            cv2.circle(m, (x, y), r4, 255, -1)
    return cv2.resize(m, (w, h), interpolation=cv2.INTER_AREA).astype(np.float32) / 255


def cutout(src, poly):
    m = np.zeros(src.shape[:2], np.uint8)
    cv2.fillPoly(m, [np.array(poly, np.int32)], 255)
    a = cv2.GaussianBlur(m, (0, 0), 0.9).astype(np.float32) / 255
    xs, ys = [p[0] for p in poly], [p[1] for p in poly]
    b = (min(xs) - 3, min(ys) - 3, max(xs) + 4, max(ys) + 4)
    q = src[b[1]:b[3], b[0]:b[2]].copy()
    q[..., 3] = a[b[1]:b[3], b[0]:b[2]]
    return q


def gauges():
    """Правая дощечка: чистое дерево и пустые трубки; полоски и значки - отдельными картинками."""
    im = cv2.imread(f"{SRC}/plank_right.png", cv2.IMREAD_UNCHANGED).astype(np.float32) / 255
    src = im[..., [2, 1, 0, 3]]
    base = src.copy()
    base[24:-26, 24:-24] = src[24:-26, 500:501]
    for k, (y0, y1, fx, poly) in GAUGES.items():
        # Трубка: правый край с картинки, левый - его отражение.
        cap = src[y0 - 20:y1 + 20, fx + 34:fx + 116].copy()
        left, right = TUBE[k]
        base[y0 - 20:y1 + 20, left:right] = cap[:, :1]
        base[y0 - 20:y1 + 20, right - 82:right] = cap
        base[y0 - 20:y1 + 20, left:left + 82] = cap[:, ::-1]
        f = src[y0 - 2:y1 + 2, (700 if poly is None else fx - 60):(701 if poly is None else fx - 59)].copy()
        if poly is None:
            # Вместо сна - тепло: полоску перекрашиваем, значок рисуем свой.
            lum = f[..., :3].max(-1, keepdims=True)
            f[..., :3] = np.clip(np.concatenate([lum * 1.05, lum * 0.50, lum * 0.20], -1), 0, 1)
        strip = np.repeat(f, 112, 1)
        strip[..., 3] = capsule(strip.shape[0], 112, strip.shape[0] / 2 - 1)
        save(f"{OUT}/f_{k}.png", strip)
        save(f"{OUT}/g_{k}.png", flame_icon() if poly is None else cutout(src, poly))
    # Тёмное пятно внизу слева на рисунке закрашиваем соседним деревом.
    spot = (np.clip(base[285:315, 60:110, :3], 0, 1) * 255).astype(np.uint8)
    lum = spot.astype(int).sum(2)
    mask = cv2.dilate((lum < np.median(lum) - 60).astype(np.uint8) * 255, np.ones((5, 5), np.uint8))
    base[285:315, 60:110, :3] = cv2.inpaint(spot, mask, 5, cv2.INPAINT_TELEA) / 255.0
    save(f"{OUT}/hud_right.png", base)


def left_board(src, bag, heart):
    """Левая дощечка: значки меньше и на расстоянии от полосок."""
    base = src.copy()
    base[24:-24, 24:-24] = src[24:-24, 734:735]
    for (x0, x1, y0, y1), pic, y in (((162, 712, 60, 129), bag, 94), ((165, 715, 184, 253), heart, 218)):
        bar = cv2.resize(src[y0:y1, x0:x1], (520, y1 - y0), interpolation=cv2.INTER_AREA)
        over_at(base, bar, capsule(y1 - y0, 520, 34), 198, y0)
        if y0 > 150:
            # Та же полоска без дощечки: шкала отношения посреди экрана.
            save(f"{OUT}/hud_bar.png", np.dstack([bar[..., :3], capsule(y1 - y0, 520, 34)]))
        k = 104 / pic.shape[0]
        q = cv2.resize(pic, None, fx=k, fy=k, interpolation=cv2.INTER_AREA)
        over_at(base, q, q[..., 3], 100 - q.shape[1] // 2, y - q.shape[0] // 2)
    save(f"{OUT}/hud_left.png", base)


def over_at(im, pic, a, x, y):
    h, w = pic.shape[:2]
    a = a[..., None]
    im[y:y + h, x:x + w, :3] = im[y:y + h, x:x + w, :3] * (1 - a) + pic[..., :3] * a


def main():
    save(f"{OUT}/boards.png", boards())
    save(f"{OUT}/frame.png", frame())
    save(f"{OUT}/plate.png", plaque(160, 112, 30, 0xF2D29A, 0xDDAE72, 0x5A3517, 4))
    save(f"{OUT}/plate_on.png", plaque(160, 112, 30, 0xFFC65A, 0xF09A2C, 0x6A3A10, 5))
    save(f"{OUT}/plate_off.png", plaque(160, 112, 30, 0xB08A5E, 0x9A754C, 0x5A3517, 6))
    save(f"{OUT}/cell.png", plaque(160, 160, 30, 0xC79358, 0xDCAE74, 0x5A3517, 7, sunk=True))
    save(f"{OUT}/cell_on.png", plaque(160, 160, 30, 0xE3B26C, 0xF2CB8C, 0x5A3517, 8, glow=0xFFB52E, sunk=True, line=7))
    save(f"{OUT}/cell_dim.png", plaque(160, 160, 30, 0x9A6E42, 0xA87C4E, 0x4A2A12, 9, sunk=True))
    save(f"{OUT}/field.png", plaque(160, 112, 26, 0x53331A, 0x63401F, 0x3A2210, 10, sunk=True))
    save(f"{OUT}/round.png", disc(200, 0xF2D29A, 0xD9A666, 0x5A3517, 13))
    save(f"{OUT}/round_on.png", disc(200, 0xFFCB62, 0xEE932A, 0x6A3A10, 14))
    save(f"{OUT}/clock.png", clock())
    gauges()
    left = cv2.imread(f"{SRC}/plank_left.png", cv2.IMREAD_UNCHANGED).astype(np.float32)[..., [2, 1, 0, 3]] / 255
    parts = {}
    mk = cv2.imread(f"{SRC}/marker.png", cv2.IMREAD_UNCHANGED).astype(np.float32)[..., [2, 1, 0, 3]] / 255
    # у бегунка по краям остались цветные каёмки
    g = mk[..., :3]
    odd = (g.max(-1) - g.min(-1) > 0.30) & (g.max(-1) > 0.45)
    mk[..., 3] = np.where(odd, 0, mk[..., 3])
    save(f"{OUT}/marker.png", mk)
    # рюкзак и сердце отдельно
    for k, poly in {"bag": [(36, 112), (42, 92), (48, 60), (54, 46), (66, 38), (86, 36), (92, 28), (106, 26), (118, 28), (124, 34), (134, 36), (146, 46), (151, 60), (153, 88), (161, 98), (162, 124), (156, 136), (148, 142), (96, 153), (82, 151), (56, 140), (44, 132)], "heart": [(104, 178), (118, 169), (134, 166), (150, 170), (163, 182), (166, 200), (162, 218), (150, 236), (104, 276), (60, 236), (46, 218), (43, 200), (48, 182), (60, 171), (78, 167), (94, 171)]}.items():
        parts[k] = cutout(left, poly)
        save(f"{OUT}/{k}.png", parts[k])
    left_board(left, parts["bag"], parts["heart"])


main()
