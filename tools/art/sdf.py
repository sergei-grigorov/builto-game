"""Мультяшные тела: капсулы и эллипсоиды плавно сливаются в одну гладкую форму.

Форма задаётся расстоянием до поверхности, сетка снимается маршем по кубам и прореживается.
Оси как в игре: x вправо, y вверх, -z вперёд.
"""

import bpy
import numpy as np
from skimage.measure import marching_cubes

from lib import hx, ss


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k):
    return -smin(-a, -b, k)


def cap(p, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    q = p - a
    t = np.clip(q @ ab / (ab @ ab + 1e-12), 0, 1)
    return np.linalg.norm(q - t[..., None] * ab, axis=-1) - (ra + (rb - ra) * t)


def ell(p, c, h, R=None):
    q = p - np.asarray(c, float)
    if R is not None:
        q = q @ np.asarray(R)
    h = np.asarray(h, float)
    a = q / h
    k0 = np.linalg.norm(a, axis=-1)
    k1 = np.linalg.norm(a / h, axis=-1)
    return k0 * (k0 - 1) / (k1 + 1e-9)


def box(p, c, h, r, R=None):
    q = p - np.asarray(c, float)
    if R is not None:
        q = q @ np.asarray(R)
    a = np.abs(q) - np.asarray(h, float) + r
    return np.linalg.norm(np.maximum(a, 0), axis=-1) + np.minimum(a.max(-1), 0) - r


def _hash(i, s):
    h = (i[..., 0] * 0x9E3779B1 ^ i[..., 1] * 0x85EBCA77 ^ i[..., 2] * 0xC2B2AE3D ^ s * 0x27D4EB2F) & 0xFFFFFFFF
    h = ((h ^ h >> 15) * 0x2C1B3C6D) & 0xFFFFFFFF
    h = ((h ^ h >> 12) * 0x297A2D39) & 0xFFFFFFFF
    return h ^ h >> 15


def cells(p, c, seed, jit=0.8):
    """Расстояние до ближайшей точки клетки (в долях клетки) и её случайное число."""
    q = p / c
    i = np.floor(q).astype(np.int64)
    d, r = np.full(q.shape[:-1], 9.0), np.zeros(q.shape[:-1])
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            for e in (-1, 0, 1):
                j = i + [a, b, e]
                h = _hash(j, seed)
                o = np.stack([(h & 255), (h >> 8 & 255), (h >> 16 & 255)], -1) / 255 - 0.5
                l = np.linalg.norm(j + 0.5 + o * jit - q, axis=-1)
                m = l < d
                d = np.where(m, l, d)
                r = np.where(m, (h >> 24 & 255) / 255, r)
    return d, r


def surface(f, lo, hi, res, tris, pad=2):
    """Сетка поверхности f(p) = 0 внутри коробки, не больше tris треугольников."""
    lo, hi = np.asarray(lo, float) - res * pad, np.asarray(hi, float) + res * pad
    n = np.ceil((hi - lo) / res).astype(int) + 1
    ax = [lo[k] + np.arange(n[k]) * res for k in range(3)]
    D = np.empty(n, np.float32)
    for i in range(0, n[0], 24):
        g = np.stack(np.meshgrid(ax[0][i:i + 24], ax[1], ax[2], indexing="ij"), -1)
        D[i:i + 24] = f(g.reshape(-1, 3)).reshape(g.shape[:-1])
    V, F, _, _ = marching_cubes(D, 0.0, spacing=(res, res, res))
    V = V + lo
    if len(F) > tris:
        V, F = decimate(V, F, tris)
    # на поверхность и нормаль из самой формы
    for _ in range(2):
        N, d = grad(f, V, res * 0.6)
        V = V - N * np.clip(d, -res, res)[:, None]
    N, _ = grad(f, V, res * 1.2)
    T = V[F]
    fn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    if np.sum(fn * N[F].mean(1)) < 0:
        F = F[:, ::-1]
    return V, F, N


def grad(f, V, e):
    d = f(V)
    g = np.stack([f(V + np.eye(3)[k] * e) - f(V - np.eye(3)[k] * e) for k in range(3)], -1)
    return g / (np.linalg.norm(g, axis=1, keepdims=True) + 1e-9), d / np.maximum(np.linalg.norm(g, axis=1) / (2 * e), 0.3)


def decimate(V, F, tris):
    me = bpy.data.meshes.new("s")
    me.from_pydata(V.tolist(), [], F.tolist())
    ob = bpy.data.objects.new("s", me)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio = tris / len(F)
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    ev.calc_loop_triangles()
    V2 = np.empty(len(ev.vertices) * 3)
    ev.vertices.foreach_get("co", V2)
    F2 = np.empty(len(ev.loop_triangles) * 3, int)
    ev.loop_triangles.foreach_get("vertices", F2)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    return V2.reshape(-1, 3), F2.reshape(-1, 3)


class Shape:
    """Набор деталей одной формы. k - насколько мягко деталь сливается с остальными."""

    def __init__(self, k=0.05):
        self.q, self.k = [], k

    def cap(self, a, b, ra, rb, col, k=None):
        a, b = np.asarray(a, float), np.asarray(b, float)
        r = max(ra, rb)
        self.q.append((lambda p: cap(p, a, b, ra, rb), np.minimum(a, b) - r, np.maximum(a, b) + r, hx(col), self.k if k is None else k))
        return self

    def ell(self, c, h, col, k=None, R=None):
        c, h = np.asarray(c, float), np.asarray(h, float) * np.ones(3)
        m = max(h) if R is not None else h
        self.q.append((lambda p: ell(p, c, h, R), c - m, c + m, hx(col), self.k if k is None else k))
        return self

    def box(self, c, h, r, col, k=None, R=None):
        c, h = np.asarray(c, float), np.asarray(h, float) * np.ones(3)
        m = np.linalg.norm(h) if R is not None else h
        self.q.append((lambda p: box(p, c, h, r, R), c - m, c + m, hx(col), self.k if k is None else k))
        return self

    def dist(self, p):
        d = None
        for f, _, _, _, k in self.q:
            e = f(p)
            d = e if d is None else smin(d, e, k)
        return d

    def color(self, p, soft=0.012):
        """Цвет ближайшей детали, на стыке - мягкий переход."""
        E = np.stack([q[0](p) for q in self.q], 1)
        w = np.exp(-(E - E.min(1, keepdims=True)) / soft)
        w /= w.sum(1, keepdims=True)
        return w @ np.array([q[3] for q in self.q])

    def mesh(self, m, tris, res=0.016, kind=0, paint=None, soft=0.012, sway=0.0):
        lo = np.min([q[1] for q in self.q], 0)
        hi = np.max([q[2] for q in self.q], 0)
        V, F, N = surface(self.dist, lo, hi, res, tris)
        C = self.color(V, soft)
        if paint is not None:
            C = paint(V, N, C)
        m.add(V, F, C, N, kind=kind, sway=sway)
        return V, F, N


def ball_eyes(m, at, r, side=1.0, white=False):
    """Глаза: тёмные бусины с бликом."""
    x, y, z = at
    for s in (-1, 1):
        if white:
            m.ball([s * x, y, z + r * 0.25], [r * 1.30, r * 1.45, r * 0.7], 0xFDF8EE, k=1)
        m.ball([s * x, y, z], [r * 0.85, r * 1.12, r * 0.6], 0x2A1A14, k=1)
        m.ball([s * x + r * 0.22 * side, y + r * 0.42, z - r * 0.46], r * 0.33, 0xFFFFFF, k=0)


__all__ = ["Shape", "surface", "cells", "smin", "smax", "cap", "ell", "box", "ball_eyes", "ss"]
