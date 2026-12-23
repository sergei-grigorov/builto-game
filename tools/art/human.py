"""Люди и руки игрока из базовой сетки MakeHuman (CC0).

Папка с исходниками: base.obj, t1.target, t2.target (мужчина), f1.target, f2.target (женщина),
d.mhskel - скелет, w.mhw - веса.
"""

import json
import math

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from lib import Mesh, hx, ss

DIR = ""


def nz(v):
    return v / np.linalg.norm(v)


def rm(ax, deg):
    ax = nz(np.asarray(ax, float))
    a = math.radians(deg)
    k = np.array([[0, -ax[2], ax[1]], [ax[2], 0, -ax[0]], [-ax[1], ax[0], 0]])
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * k @ k


class Body:
    def __init__(self, targets):
        V, F, g = [], [], ""
        for line in open(DIR + "base.obj", encoding="utf-8"):
            p = line.split()
            if not p:
                continue
            if p[0] == "v":
                V.append([float(x) for x in p[1:4]])
            elif p[0] == "g":
                g = p[1]
            elif p[0] == "f" and g == "body":
                F.append([int(q.split("/")[0]) - 1 for q in p[1:]])
        V = np.array(V)
        for t in targets:
            for line in open(DIR + t, encoding="utf-8"):
                if line[0] == "#" or not line.strip():
                    continue
                i, x, y, z = line.split()
                V[int(i)] += [float(x), float(y), float(z)]
        self.V, self.F = V * 0.1, F
        sk = json.load(open(DIR + "d.mhskel", encoding="utf-8"))
        self.bones = sk["bones"]
        self.J = {k: self.V[v].mean(0) for k, v in sk["joints"].items()}
        self.W = json.load(open(DIR + "w.mhw", encoding="utf-8"))["weights"]

    def head(self, b):
        return self.J[self.bones[b]["head"]]

    def tail(self, b):
        return self.J[self.bones[b]["tail"]]


FIST = {1: (26, 34, 30), 2: (62, 82, 46), 3: (66, 84, 48), 4: (70, 84, 48), 5: (74, 82, 46), "spread": 0, "opp": -18}
REST = {1: (8, 14, 10), 2: (24, 30, 16), 3: (30, 34, 18), 4: (36, 36, 20), 5: (40, 36, 20), "spread": 3, "opp": 0}
OPEN = {1: (0, 6, 6), 2: (4, 10, 6), 3: (6, 12, 8), 4: (9, 14, 10), 5: (12, 14, 10), "spread": 5, "opp": 6}


def arm(b, S, palm, pose, cut=0.09):
    """Кисть с запястьем в нуле, предплечье уходит в +z, ладонь смотрит в palm."""
    H, T = (lambda n: b.head(f"{n}.{S}")), (lambda n: b.tail(f"{n}.{S}"))
    W, E = H("wrist"), H("lowerarm01")
    f = nz(W - E)
    k2, k5, k3 = H("finger2-1"), H("finger5-1"), H("finger3-1")
    hd = nz(k3 - W)
    n = nz(np.cross(k2 - W, k5 - W))
    if n @ (T("finger1-3") - k2) < 0:
        n = -n
    n = nz(n - hd * (n @ hd))
    side = nz(np.cross(hd, n))
    aff = lambda R, c: (R, c - R @ c)
    mul = lambda a, c: (a[0] @ c[0], a[0] @ c[1] + a[1])
    wr = aff(rm(side, 4), W)
    M = {"wrist": wr}
    for i in range(1, 5):
        M[f"metacarpal{i}"] = wr
    sg = 1 if np.cross(hd, side) @ n < 0 else -1
    for i in range(2, 6):
        par = mul(wr, aff(rm(n, pose["spread"] * (i - 3) * sg), H(f"finger{i}-1")))
        for j in (1, 2, 3):
            q = f"finger{i}-{j}"
            ax = np.cross(nz(T(q) - H(q)), n)
            par = mul(par, aff(rm(ax, pose[i][j - 1]), H(q)))
            M[q] = par
    par = mul(wr, aff(rm(hd, pose["opp"] * (1 if S == "R" else -1) * sg), H("finger1-1")))
    pl = nz(k5 - H("finger1-2"))
    for j in (1, 2, 3):
        q = f"finger1-{j}"
        ax = np.cross(nz(T(q) - H(q)), nz(pl + 0.35 * n))
        par = mul(par, aff(rm(ax, pose[1][j - 1]), H(q)))
        M[q] = par
    nv = len(b.V)
    acc, ws = np.zeros((nv, 3)), np.zeros(nv)
    for q in list(M) + ["lowerarm01", "lowerarm02", "upperarm01", "upperarm02"]:
        w = b.W.get(f"{q}.{S}")
        if not w:
            continue
        R, t = M.get(q, (np.eye(3), np.zeros(3)))
        idx, ww = np.array([x[0] for x in w], int), np.array([x[1] for x in w], float)
        acc[idx] += ww[:, None] * (b.V[idx] @ R.T + t)
        ws[idx] += ww
    ok = ws > 0.55
    P = b.V.copy()
    P[ok] = acc[ok] / ws[ok][:, None]
    al = (b.V - W) @ f
    mask = ok & (al > -cut)
    n2 = nz(n - f * (n @ f))
    A = np.stack([f, n2, np.cross(f, n2)], 1)
    F0, Np = np.array([0, 0, -1.0]), np.asarray(palm, float)
    B = np.stack([F0, Np, np.cross(F0, Np)], 1)
    P = (P - W) @ (B @ A.T).T
    keep = [q for q in b.F if all(mask[v] for v in q)]
    used = sorted({v for q in keep for v in q})
    mp = {v: i for i, v in enumerate(used)}
    me = bpy.data.meshes.new("h")
    me.from_pydata(P[used].tolist(), [], [[mp[v] for v in q] for q in keep])
    ob = bpy.data.objects.new("h", me)
    bpy.context.scene.collection.objects.link(ob)
    s = ob.modifiers.new("s", "SUBSURF")
    s.levels = 1
    # Кисть видна всегда, но на телефоне хватает двух с лишним тысяч граней.
    dc = ob.modifiers.new("d", "DECIMATE")
    dc.ratio = 0.17
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    ev.calc_loop_triangles()
    V, F = np.array([v.co[:] for v in ev.vertices]), np.array([t.vertices[:] for t in ev.loop_triangles])
    T_ = V[F]
    if np.sum(np.cross(T_[:, 0], T_[:, 1]) * T_[:, 2]) < 0:
        F = F[:, ::-1]
    return V, F


def player_arm(b, S, pose):
    m = Mesh(1)
    palm = [-1.0 if S == "R" else 1.0, 0, 0]
    V, F = arm(b, S, palm, pose)
    N = np.zeros_like(V)
    T = V[F]
    fn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    for i in range(3):
        np.add.at(N, F[:, i], fn)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
    C = np.tile(hx(0xE6AF8A), (len(V), 1))
    C = C + (hx(0xDB9676) - C) * (np.clip((-V[:, 2] - 0.11) / 0.07, 0, 1) * 0.45)[:, None]
    bv = BVHTree.FromPolygons(V.tolist(), F.tolist())
    r = np.random.default_rng(2)
    D = r.normal(size=(14, 3))
    D /= np.linalg.norm(D, axis=1, keepdims=True)
    for i in range(len(V)):
        o = Vector(V[i] + N[i] * 0.0015)
        h = sum(1 for d in D + N[i] * 1.05 if bv.ray_cast(o, Vector(d / np.linalg.norm(d)), 0.05)[0] is not None)
        C[i] *= np.array([0.70, 0.58, 0.53]) ** (h / 14 * 1.1)
    m.add(V, F, C, N, kind=8)
    # рукав: kind 6 перекрашивается под одежду
    nu, nv = 22, 16
    P, Cc = [], []
    for j in range(nv + 1):
        s = 0.42 * (j / nv) ** 1.3
        for i in range(nu):
            a = 2 * math.pi * i / nu
            ca, sa = math.cos(a), math.sin(a)
            fold = 0.006 * math.sin(s * 95 + 2.2 * math.sin(a) + (1 if S == "L" else 3)) * min(1, s / 0.06) + 0.004 * math.sin(a * 3 + s * 40)
            cu = 0.006 if s < 0.040 else 0
            if j == 0:
                cu = -0.004
            P.append([sa * (0.034 + 0.075 * s + fold + cu) * palm[0], ca * (0.043 + 0.05 * s + fold + cu), 0.038 + s])
            k = 0.5 + 0.5 * math.sin(s * 95 + 2.2 * math.sin(a) + (1 if S == "L" else 3))
            Cc.append(np.ones(3) * (0.86 if s < 0.040 else 0.66 + 0.22 * k))
    i, q = np.arange(nv)[:, None] * nu, np.arange(nu)[None]
    q2 = (q + 1) % nu
    F2 = np.concatenate([np.stack([i + q, i + q2, i + nu + q2], -1).reshape(-1, 3), np.stack([i + q, i + nu + q2, i + nu + q], -1).reshape(-1, 3)])
    P = np.array(P)
    T = P[F2[0]]
    if np.cross(T[1] - T[0], T[2] - T[0]) @ (T.mean(0) - [0, 0, T.mean(0)[2]]) < 0:
        F2 = F2[:, ::-1]
    m.add(P, F2, np.array(Cc), kind=6)
    ring = P[:nu]
    f = [[k, (k + 1) % nu, nu] for k in range(nu)]
    m.add(np.vstack([ring, [[0, 0, 0.055]]]), f + [x[::-1] for x in f], np.ones(3) * 0.3, kind=6)
    return m


RIG = ["hips", "spine", "chest", "head", "armL", "foreL", "handL", "armR", "foreR", "handR", "legL", "shinL", "footL", "legR", "shinR", "footR"]
PARENT = {"hips": "", "spine": "hips", "chest": "spine", "head": "chest", "armL": "chest", "foreL": "armL", "handL": "foreL", "armR": "chest", "foreR": "armR", "handR": "foreR", "legL": "hips", "shinL": "legL", "footL": "shinL", "legR": "hips", "shinR": "legR", "footR": "shinR"}


def rig_of(bones, name):
    """Какой из простых костей принадлежит подробная кость MakeHuman."""
    table = [("head", "head"), ("neck", "head"), ("wrist", "hand"), ("finger", "hand"), ("metacarpal", "hand"), ("lowerarm", "fore"), ("upperarm", "arm"), ("foot", "foot"), ("toe", "foot"), ("lowerleg", "shin"), ("upperleg", "leg"), ("clavicle", "chest"), ("shoulder", "chest"), ("breast", "chest"), ("spine01", "chest"), ("spine02", "chest"), ("spine03", "spine"), ("spine04", "spine"), ("spine05", "hips"), ("pelvis", "hips"), ("root", "hips")]
    q = name
    while q:
        for k, v in table:
            if q.startswith(k):
                return v + (name[-1] if v in ("hand", "fore", "arm", "foot", "shin", "leg") else "")
        q = bones[q]["parent"]
    return "hips"


def person(b, female, lod_ratio):
    """Человек с опущенными руками: сетка, веса, точки костей."""
    src = {"hips": "spine05", "spine": "spine04", "chest": "spine02", "head": "neck01"}
    for s in "LR":
        src |= {f"arm{s}": f"upperarm01.{s}", f"fore{s}": f"lowerarm01.{s}", f"hand{s}": f"wrist.{s}", f"leg{s}": f"upperleg01.{s}", f"shin{s}": f"lowerleg01.{s}", f"foot{s}": f"foot.{s}"}
    J = {k: b.head(v).copy() for k, v in src.items()}
    nv = len(b.V)
    W = np.zeros((nv, len(RIG)))
    for name, w in b.W.items():
        if name not in b.bones:
            continue
        r = RIG.index(rig_of(b.bones, name))
        for i, x in w:
            W[i, r] += x
    W /= W.sum(1, keepdims=True) + 1e-9
    # руки вниз
    P = b.V.copy()
    out = np.zeros_like(P)
    M = {k: (np.eye(3), np.zeros(3)) for k in RIG}
    for s in "LR":
        d = J[f"fore{s}"] - J[f"arm{s}"]
        want = nz(np.array([0.16 if d[0] > 0 else -0.16, -1, 0.02]))
        ax = np.cross(nz(d), want)
        R = rm(ax, math.degrees(math.atan2(np.linalg.norm(ax), nz(d) @ want)))
        A = (R, J[f"arm{s}"] - R @ J[f"arm{s}"])
        for k in ("arm", "fore", "hand"):
            M[k + s] = A
        for k in ("fore", "hand"):
            J[k + s] = R @ J[k + s] + A[1]
        d = nz(J[f"hand{s}"] - J[f"fore{s}"])
        want = nz(np.array([0.05 if J[f"arm{s}"][0] > 0 else -0.05, -1, 0.16]))
        ax = np.cross(d, want)
        R2 = rm(ax, math.degrees(math.atan2(np.linalg.norm(ax), d @ want)))
        A2 = (R2 @ R, R2 @ A[1] + J[f"fore{s}"] - R2 @ J[f"fore{s}"])
        for k in ("fore", "hand"):
            M[k + s] = A2
        J[f"hand{s}"] = R2 @ (J[f"hand{s}"] - J[f"fore{s}"]) + J[f"fore{s}"]
    for i, k in enumerate(RIG):
        out += W[:, i:i + 1] * (P @ M[k][0].T + M[k][1])
    P = out
    foot = P[:, 1][[v for q in b.F for v in q]].min()
    P[:, 1] -= foot
    for k in J:
        J[k][1] -= foot
    used = sorted({v for q in b.F for v in q})
    mp = {v: i for i, v in enumerate(used)}
    me = bpy.data.meshes.new("p")
    me.from_pydata(P[used].tolist(), [], [[mp[v] for v in q] for q in b.F])
    ob = bpy.data.objects.new("p", me)
    bpy.context.scene.collection.objects.link(ob)
    for i, k in enumerate(RIG):
        g = ob.vertex_groups.new(name=k)
        for v in used:
            if W[v, i] > 0.01:
                g.add([mp[v]], float(W[v, i]), "REPLACE")
    # лицо держим подробнее
    g = ob.vertex_groups.new(name="keep")
    hy = J["head"][1]
    for v in used:
        p = P[v]
        g.add([mp[v]], 0.7 if p[1] > hy + 0.06 and p[2] > 0.0 else 0.6 if p[1] > hy else 0.55, "REPLACE")
    dm = ob.modifiers.new("d", "DECIMATE")
    dm.ratio = lod_ratio
    dm.vertex_group = "keep"
    dm.invert_vertex_group = True
    dm.vertex_group_factor = 0.1
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    ev.calc_loop_triangles()
    V = np.array([v.co[:] for v in ev.vertices])
    F = np.array([t.vertices[:] for t in ev.loop_triangles])
    BW = np.zeros((len(V), len(RIG)))
    for i, v in enumerate(ev.vertices):
        for e in v.groups:
            if e.group < len(RIG):
                BW[i, e.group] = e.weight
    BW /= BW.sum(1, keepdims=True) + 1e-9
    N = np.zeros_like(V)
    T = V[F]
    fn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    for i in range(3):
        np.add.at(N, F[:, i], fn)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
    # одежда по частям тела: 6 рубаха, 7 штаны, 8 кожа, 9 волосы, 0 обувь
    y = V[:, 1]
    hip, neck, sh = J["hips"][1], J["head"][1], J["footL"][1]
    kind = np.full(len(V), 8)
    main = BW.argmax(1)
    arm_i = [RIG.index(k) for k in ("armL", "foreL", "armR", "foreR")]
    torso = [RIG.index(k) for k in ("spine", "chest", "hips")]
    kind[np.isin(main, torso) & (y > hip - 0.02) & (y < neck + 0.015)] = 6
    kind[np.isin(main, arm_i)] = 6
    legs_ = [RIG.index(k) for k in ("legL", "shinL", "legR", "shinR")]
    kind[(np.isin(main, legs_) | (np.isin(main, torso) & (y <= hip - 0.02)))] = 7
    kind[np.isin(main, [RIG.index("footL"), RIG.index("footR")]) | (y < sh + 0.10)] = 0
    grow = np.select([kind == 6, kind == 7, kind == 0], [0.016, 0.014, 0.012], 0.0)
    V = V + N * grow[:, None]
    col = np.where((kind == 6)[:, None], 0.92, np.where((kind == 7)[:, None], 0.85, 1.0)) * np.ones(3)
    skin = hx(0xE6AF8A)
    col = np.where((kind == 8)[:, None], skin, np.where((kind == 0)[:, None], hx(0x5A3E2A), col))
    c = np.array([0, neck + 0.115, 0.0])
    hc = V[main == RIG.index("head")]
    c = np.array([0, hc[:, 1].max() - 0.115, hc[:, 2].mean()])
    hair = (main == RIG.index("head")) & (((V - c) @ nz(np.array([0, 0.75, -0.62])) > 0.018) | ((V[:, 2] < c[2] - 0.03) & (y > c[1] - (0.10 if female else 0.055))))
    kind[hair] = 9
    V[hair] += N[hair] * 0.016
    col[hair] = 0.9
    lip = (main == RIG.index("head")) & (V[:, 2] > c[2] + 0.075) & (np.abs(y - (c[1] - 0.073)) < 0.010) & (np.abs(V[:, 0]) < 0.026)
    col[lip] = hx(0xC9786A)
    parts = [(V, N, col, kind, F, BW)]

    def attach(m, bone, k):
        P_, N_, C_, _, F_ = m.arrays()
        w = np.zeros((len(P_), len(RIG)))
        w[:, RIG.index(bone)] = 1
        parts.append((P_, N_, C_, np.full(len(P_), k), F_, w))

    e = Mesh(1)
    ey = c[1] - 0.012
    ez = V[(main == RIG.index("head")) & (np.abs(V[:, 0]) < 0.045) & (np.abs(V[:, 0]) > 0.012) & (np.abs(y - ey) < 0.03)][:, 2].max()
    for s in (-1, 1):
        e.ball([s * 0.032, ey, ez - 0.010], [0.0145, 0.0115, 0.012], 0xFAF7F0, k=1).ball([s * 0.031, ey, ez - 0.001], [0.0068, 0.0078, 0.0045], 0x3A2A1C, k=1)
    attach(e, "head", 0)
    br = Mesh(1)
    for s in (-1, 1):
        br.tube([[s * 0.017, ey + 0.021, ez + 0.004], [s * 0.034, ey + 0.026, ez + 0.002], [s * 0.050, ey + 0.020, ez - 0.012]], [0.0034, 0.0040, 0.0022], 5, 0xE6E6E6)
    attach(br, "head", 9)
    if female:
        hb = Mesh(2).ball([0, c[1] + 0.01, c[2] - 0.115], [0.052, 0.055, 0.045], 0xE6E6E6, k=2, bump=0.08)
        attach(hb, "head", 9)
        sk = Mesh(2)
        r0 = np.abs(V[(np.abs(y - hip) < 0.12) & np.isin(main, torso + legs_)][:, 0]).max()
        sk.tube([[0, hip + 0.10, -0.005], [0, hip - 0.05, 0], [0, hip - 0.35, 0.0], [0, sh + 0.24, 0.0]], [r0 * 0.88, r0 * 1.10, r0 * 1.35, r0 * 1.62], 16, [[0.8] * 3, [0.86] * 3, [0.92] * 3, [0.78] * 3], ridge=0.03)
        P_, N_, C_, _, F_ = sk.arrays()
        P_ = P_ * [1, 1, 0.78]
        w = np.zeros((len(P_), len(RIG)))
        t = np.clip((hip - 0.02 - P_[:, 1]) / 0.5, 0, 0.8)
        left = ss(-0.10, 0.10, P_[:, 0]) if J["legL"][0] > 0 else ss(0.10, -0.10, P_[:, 0])
        w[:, RIG.index("hips")] = 1 - t
        w[:, RIG.index("legL")] = t * left
        w[:, RIG.index("legR")] = t * (1 - left)
        parts.append((P_, N_, C_, np.full(len(P_), 7), np.vstack([F_, F_[:, ::-1]]), w))
    belt = Mesh(3)
    wy = hip + 0.09
    near = next(q for q in (V[(np.abs(y - wy) < d) & np.isin(main, torso)] for d in (0.03, 0.05, 0.08, 0.14, 0.3)) if len(q) > 5)
    bx, bz0, bz1 = np.abs(near[:, 0]).max() + 0.008, near[:, 2].min() - 0.008, near[:, 2].max() + 0.008
    belt.tube([[bx * math.cos(a), wy, (bz0 + bz1) / 2 + (bz1 - bz0) / 2 * math.sin(a)] for a in np.linspace(0, 2 * math.pi, 19)], 0.013, 5, 0x5A3A22)
    belt.box([0, wy, bz1 + 0.012], [0.045, 0.04, 0.014], 0xC29A4E)
    attach(belt, "hips", 0)
    n0, out = 0, [[], [], [], [], [], []]
    for V_, N_, C_, K_, F_, W_ in parts:
        out[0].append(V_); out[1].append(N_); out[2].append(C_); out[3].append(K_); out[4].append(F_ + n0); out[5].append(W_)
        n0 += len(V_)
    V, N, C, K, F, BW = (np.concatenate(x) for x in out)
    # лицом в -z, как всё в игре
    flip = np.array([-1, 1, -1])
    return V * flip, N * flip, C, K, F, BW, {k: (J[k] * flip).tolist() for k in RIG}


def write_people(path, people):
    with open(path, "wb") as f:
        np.array([len(people)], np.int32).tofile(f)
        for V, N, C, K, F, BW, J in people:
            top = np.argsort(-BW, 1)[:, :4]
            w = np.take_along_axis(BW, top, 1)
            w /= w.sum(1, keepdims=True) + 1e-9
            np.array([len(V), len(F)], np.int32).tofile(f)
            V.astype(np.float32).tofile(f); N.astype(np.float32).tofile(f)
            np.concatenate([np.clip(C, 0, 1), np.ones((len(C), 1))], 1).astype(np.float32).tofile(f)
            np.stack([K, np.zeros(len(K))], 1).astype(np.float32).tofile(f)
            top.astype(np.int32).tofile(f); w.astype(np.float32).tofile(f)
            F[:, ::-1].astype(np.int32).tofile(f)
            np.array([J[k] for k in RIG], np.float32).tofile(f)
