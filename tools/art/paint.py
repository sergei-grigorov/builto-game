#!/usr/bin/env python3
"""Две картинки для мира: сборный плавный шум и лента облаков. Остальное шейдеры закрашивают сами.

  paint.py <game/assets/tex>
"""

import os
import sys

import cv2
import numpy as np


def hexc(h):
    return np.array([(h >> 16) & 255, (h >> 8) & 255, h & 255], np.float32) / 255


def ss(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def save(path, im):
    im = np.clip(im, 0, 1)
    if im.ndim == 2:
        im = np.repeat(im[..., None], 3, 2)
    u = (im * 255 + 0.5).astype(np.uint8)
    cv2.imwrite(path, u[..., ::-1] if im.shape[2] == 3 else u[..., [2, 1, 0, 3]])


def noise2(w, h, nx, ny, seed, tile=True):
    """Плавный шум -1..1, nx на ny клеток, без шва."""
    r = np.random.default_rng(seed)
    g = r.uniform(-1, 1, (ny + (0 if tile else 1), nx + (0 if tile else 1))).astype(np.float32)
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    x, y = (x + 0.5) / w * nx, (y + 0.5) / h * ny
    i, j = x.astype(int), y.astype(int)
    u, v = x - i, y - j
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    i1, j1 = i + 1, j + 1
    if tile:
        i1, j1 = i1 % nx, j1 % ny
    return (g[j, i] * (1 - u) + g[j, i1] * u) * (1 - v) + (g[j1, i] * (1 - u) + g[j1, i1] * u) * v


def fbm(w, h, nx, ny, o, seed, tile=True):
    a, s, t = 1.0, 0, 0.0
    for k in range(o):
        s = s + a * noise2(w, h, nx << k, ny << k, seed + k, tile)
        t += a
        a *= 0.5
    return s / t * 1.6


def worley(n, cells, seed, jit=0.85, sy=1.0):
    """Клетки: расстояние до первой и второй точки, номер и сдвиг. Без шва."""
    r = np.random.default_rng(seed)
    cy = max(1, round(cells * sy))
    P = np.stack(np.meshgrid(np.arange(cells), np.arange(cy)), -1).astype(np.float32) + 0.5 + r.uniform(-0.5, 0.5, (cy, cells, 2)).astype(np.float32) * jit
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    x, y = (x + 0.5) / n * cells, (y + 0.5) / n * cy
    i, j = x.astype(int), y.astype(int)
    a, b = np.full((n, n), 9.0, np.float32), np.full((n, n), 9.0, np.float32)
    idx, dx, dy = np.zeros((n, n), int), np.zeros((n, n), np.float32), np.zeros((n, n), np.float32)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            ii, jj = i + ox, j + oy
            p = P[jj % cy, ii % cells]
            ex, ey = p[..., 0] + (ii - ii % cells) - x, p[..., 1] + (jj - jj % cy) - y
            d = np.hypot(ex, ey)
            near = d < a
            b = np.where(near, a, np.minimum(b, d))
            idx = np.where(near, (jj % cy) * cells + ii % cells, idx)
            dx, dy = np.where(near, ex, dx), np.where(near, ey, dy)
            a = np.where(near, d, a)
    return a, b, idx, dx, dy


def noise(path):
    """Четыре шума в одном: для кромок, волн, снега и пятен. Считать их в шейдере телефону дорого."""
    n = 256
    ch = [fbm(n, n, 4, 4, 4, 5), fbm(n, n, 8, 8, 3, 15), fbm(n, n, 3, 12, 3, 25), None]
    a, b, _, _, _ = worley(n, 7, 31, 0.9)
    im = np.stack([0.5 + 0.5 * c for c in ch[:3]] + [np.clip((b - a) * 1.6, 0, 1)], -1)
    save(path, im)


def dashes(path):
    """Белые штрихи на воде: 8 x 16 клеток, в каждой третьей - короткий мазок, острый с концов.

    Яркость - расстояние до края (0,5 - сам край): так край остаётся чётким и вблизи.
    """
    W, H = 512, 1024
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    x, y = (x + 0.5) / W * 8, (y + 0.5) / H * 16
    r = np.random.default_rng(7)
    x = (x + r.uniform(0, 8, 16)[y.astype(int)]) % 8
    n = r.uniform(0, 1, (16, 8))[y.astype(int), x.astype(int)]
    on = r.uniform(0, 1, (16, 8))[y.astype(int), x.astype(int)] > 0.70
    ex, ey = x % 1 - 0.5, y % 1 - 0.5
    ln = 0.14 + 0.20 * n
    d = 0.036 * (1 - np.abs(ex) / ln) - np.abs(ey + 0.05 * np.sin(ex * 9) + (n - 0.5) * 0.5)
    save(path, np.where(on & (np.abs(ex) < ln), np.clip(0.5 + d * 9, 0, 1), 0))


def clouds(path):
    """Лента облаков по кругу неба: белые овалы разной высоты на ровном основании, к низу лиловее.

    R - белизна, G - порядок появления, A - форма.
    """
    W, H = 4096, 1024
    r = np.random.default_rng(21)
    light, order, alpha = np.zeros((H, W), np.float32), np.zeros((H, W), np.float32), np.zeros((H, W), np.float32)
    X, Y = np.meshgrid(np.arange(W, dtype=np.float32), np.arange(H, dtype=np.float32))
    placed = []
    for k in range(60):
        cx = (k * 0.6180339 % 1.0) * W + r.uniform(-60, 60)
        lvl = (k % 3) / 2 * 0.85 + r.uniform(0, 0.08)
        base = H - 70 - lvl * 520
        w = r.uniform(120, 270) * (0.65 + 0.5 * lvl)
        if any(abs((cx - q[0] + W / 2) % W - W / 2) < (w + q[2]) * 1.35 and abs(base - q[1]) < (w + q[2]) * 0.6 for q in placed):
            continue
        placed.append((cx, base, w))
        rank = 0.12 + 0.86 * ((len(placed) * 7) % 23) / 23
        dx = (X - cx + W / 2) % W - W / 2
        x, y = dx / w, (base - Y) / w
        box = (np.abs(x) < 1.7) & (y > -0.2) & (y < 1.3)
        x, y = x[box], y[box]
        L, A = np.zeros_like(x), np.zeros_like(x)
        s = 1.4 / w
        n = int(r.integers(4, 7))
        tall = int(r.integers(1, n - 1))
        # Подушка снизу и овалы на ней; каждый следующий ложится поверх.
        shapes = [(0.0, 0.05, 1.40, 0.075, 0.0)]
        for q in range(n):
            u = (q + 0.5) / n * 2 - 1
            hgt = (0.62 if q == tall else r.uniform(0.18, 0.40)) * (1 - 0.35 * u * u)
            shapes.append((u * 0.92, hgt * 0.42, r.uniform(0.24, 0.34) * (1.2 if q == tall else 1), hgt * 0.72, r.uniform(-0.25, 0.25)))
        order_ = [0] + list(1 + r.permutation(n))
        for q in order_:
            px, py, rx, ry, tilt = shapes[q]
            ex, ey = x - px, y - py
            ex, ey = ex * np.cos(tilt) + ey * np.sin(tilt), -ex * np.sin(tilt) + ey * np.cos(tilt)
            d = (np.hypot(ex / rx, ey / ry) - 1) * min(rx, ry)
            a = ss(s, -s, d) * ss(-s, s, y + 0.012)
            tone = ss(-0.10, 0.34 if q else 0.9, y) * 0.9 + 0.10
            L = L * (1 - a) + tone * a
            A = np.maximum(A, a)
        light[box] = np.where(A > 0.004, L, light[box])
        order[box] = np.where(A > 0.004, rank, order[box])
        alpha[box] = np.maximum(alpha[box], A)
    m = alpha > 0.5
    ker = np.ones((5, 5), np.uint8)
    im = np.stack([np.where(m, light, cv2.dilate(np.where(m, light, 0), ker)), np.where(m, order, cv2.dilate(np.where(m, order, 0), ker)), np.zeros_like(light), alpha], -1)
    save(path, cv2.resize(im, (2048, 512), interpolation=cv2.INTER_AREA))


def main(out):
    os.makedirs(out, exist_ok=True)
    noise(f"{out}/noise.png")
    clouds(f"{out}/clouds.png")
    dashes(f"{out}/dashes.png")


if __name__ == "__main__":
    main(sys.argv[1])
