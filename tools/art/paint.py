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
    """Лента облаков по кругу неба: пухлые кучевые шапки горкой на ровном основании, к низу лиловее.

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
        s = 1.4 / w
        n = int(r.integers(5, 8))
        peak = r.uniform(-0.35, 0.35)
        # Шары горкой: внизу широкий ряд, над ним поменьше, макушка сбита набок. Каждый освещён как настоящий шар.
        shapes = []
        for q in range(n):
            u = (q + 0.5) / n * 2 - 1
            tall = 1 - abs((u - peak) / 1.4) ** 1.6
            shapes.append((u * 1.02, 0.09, r.uniform(-0.1, 0.1), 0.20 + 0.15 * tall + r.uniform(-0.02, 0.03)))
            if tall > 0.35:
                shapes.append((u * 0.78 + peak * 0.2, 0.20 + 0.22 * tall, r.uniform(-0.1, 0.06), 0.19 + 0.10 * tall))
            if tall > 0.80:
                shapes.append((u * 0.45 + peak * 0.6, 0.42 + 0.24 * tall + r.uniform(-0.04, 0.05), r.uniform(-0.1, 0.0), r.uniform(0.19, 0.25)))
        Z, L, A = np.full_like(x, -9.0), np.zeros_like(x), np.zeros_like(x)
        for px, py, pz, rad in shapes:
            ex, ey = x - px, (y - py) * 1.06
            q = rad * rad - ex * ex - ey * ey
            nz = np.sqrt(np.clip(q, 0, None))
            z = nz + pz
            nx, ny, nz = ex / rad, ey / rad, nz / rad
            lum = 0.5 + 0.5 * (nx * -0.38 + ny * 0.78 + nz * 0.42)
            # Стыки шаров мягкие: ближний плавно перекрывает дальний.
            k = ss(-0.035, 0.035, z - Z) * (q > 0)
            L, Z = np.where(q > 0, L * (1 - k) + lum * k, L), np.where(q > 0, np.maximum(Z, z), Z)
            A = np.maximum(A, ss(s, -s, np.hypot(ex, ey) - rad))
        L = L * ss(-0.10, 0.42, y + 0.10) * 0.80 + 0.20
        A = A * ss(-s, s * 2, y + 0.03 + 0.012 * np.sin(x * 9) - 0.13 * np.clip(np.abs(x) / 1.28, 0, 1) ** 7)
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
