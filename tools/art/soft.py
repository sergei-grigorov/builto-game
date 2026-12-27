"""Мягкие тела: гладкие трубки, шары, оболочки и пряди с весами костей. Люди собираются из них прямо в осях игры:
x вправо, y вверх, лицом в -z. Каждая деталь знает свой вид (kind), цвет, кость и рубчик вязки (UV.y)."""

import hashlib
import math
import pathlib

import numpy as np

from lib import BVHTree, Vector, frame, hx, nooks


def cubic(pts, rad, fine):
    """Плавный изгиб: промежуточные точки между опорными."""
    p, r = np.asarray(pts, float), np.asarray(rad, float)
    if fine <= 0 or len(p) < 3:
        return p, r
    out, rr = [], []
    n = len(p)
    for i in range(n - 1):
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, n - 1)]
        for j in range(fine + 1):
            t = j / (fine + 1)
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
            rr.append(r[i] + (r[i + 1] - r[i]) * t * t * (3 - 2 * t))
    out.append(p[-1])
    rr.append(r[-1])
    return np.array(out), np.array(rr)


PLUMP = 0.42
# Куда смотреть с грани, чтобы понять, видно ли её хоть откуда-нибудь: (вбок, наружу, вбок).
LOOK = [(0.0, 1.0, 0.0)] + [(math.cos(a) * math.sin(t), math.cos(t), math.sin(a) * math.sin(t)) for t, n in ((0.6, 6), (1.05, 10), (1.38, 14)) for a in (2 * math.pi * (i + 0.5 * (n % 4)) / n for i in range(n))]


def buried(V, F):
    """Какие грани не видно ниоткуда: изнанка прядей, кожа под волосами. Ответ помним в build: считать долго."""
    memo = pathlib.Path(__file__).resolve().parents[2] / "build" / "assets" / "buried" / (hashlib.sha1(b"2" + V.round(5).tobytes() + F.tobytes()).hexdigest()[:20] + ".npy")
    if memo.exists():
        return np.load(memo)
    tree = BVHTree.FromPolygons([tuple(p) for p in V], [tuple(int(i) for i in f) for f in F])
    T = V[F]
    nn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    nn /= np.linalg.norm(nn, axis=1, keepdims=True) + 1e-12
    mid = T.mean(1)
    out = np.zeros(len(F), bool)
    for i in range(len(F)):
        n, u, w = frame(nn[i])
        # Смотрим из середины, из углов и с рёбер: крупная грань может выглядывать краем.
        e = np.linalg.norm(T[i] - T[i][[1, 2, 0]], axis=1).max()
        at = np.concatenate([mid[i][None], mid[i] + (T[i] - mid[i]) * 0.90, mid[i] + ((T[i] + T[i][[1, 2, 0]]) / 2 - mid[i]) * 0.90])
        if e > 0.025:
            at = np.concatenate([at, mid[i] + (T[i] - mid[i]) * 0.45, mid[i] + ((T[i] * 0.72 + T[i][[1, 2, 0]] * 0.28) - mid[i]) * 0.92, mid[i] + ((T[i] * 0.28 + T[i][[1, 2, 0]] * 0.72) - mid[i]) * 0.92])
        out[i] = all(tree.ray_cast(Vector(p + nn[i] * 0.0012), Vector(u * a + n * b + w * c), 0.8)[0] is not None for p in at for a, b, c in LOOK)
    memo.parent.mkdir(parents=True, exist_ok=True)
    np.save(memo, out)
    return out


class Body:
    def __init__(self, bones, seed=1):
        self.bones, self.J, self.q = bones, {}, []
        self.rng = np.random.default_rng(seed)
        self.tag, self.tags, self.T = "", [], None  # чьё это: наряд, лицо, волосы, шляпа - чтобы потом разнять

    def joint(self, **kw):
        self.J |= {k: np.asarray(v, float) for k, v in kw.items()}

    def vary(self, c, k=0.08):
        c = hx(c) if isinstance(c, int) else np.asarray(c, float)
        return np.clip(c * (1 + self.rng.uniform(-k, k)), 0, 1)

    def add(self, V, N, F, col, kind, bone, rib=None, group=None):
        """bone - имя кости или функция (точки) -> {имя: вес}. group - с кем вместе считать тени в углах."""
        V = np.asarray(V, float)
        C = hx(col) if isinstance(col, int) else np.asarray(col, float)
        C = np.tile(C, (len(V), 1)) if C.ndim == 1 else C
        W = np.zeros((len(V), len(self.bones)))
        if callable(bone):
            for b, w in bone(V).items():
                W[:, self.bones.index(b)] += w
            W /= W.sum(1, keepdims=True) + 1e-9
            name = "chest"
        else:
            W[:, self.bones.index(bone)] = 1
            name = bone
        g = group or ("arm" + name[-1] if name[:3] in ("arm", "for", "han") else "leg" + name[-1] if name[:3] in ("leg", "shi", "foo") else "body")
        self.tags.append(self.tag)
        self.q.append((V, np.asarray(N, float), C, np.full(len(V), float(kind)), np.asarray(F, int), W, np.zeros(len(V)) if rib is None else rib, g))
        return self

    def grid(self, rows, col, kind, bone, close=True, ribs=0, cols=None, group=None):
        """Кольца точек rows[i][k]: снаружи - если смотреть, как идут кольца сверху вниз, точки против часовой."""
        R = np.asarray(rows, float)
        m, n = R.shape[:2]
        i, k = np.meshgrid(np.arange(m - 1), np.arange(n if close else n - 1), indexing="ij")
        a, b, c, d = i * n + k, i * n + (k + 1) % n, (i + 1) * n + k, (i + 1) * n + (k + 1) % n
        F = np.concatenate([np.stack([a, c, b], -1).reshape(-1, 3), np.stack([b, c, d], -1).reshape(-1, 3)])
        V = R.reshape(-1, 3)
        T = V[F]
        fn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
        keep = np.linalg.norm(fn, axis=1) > 1e-10
        N = np.zeros_like(V)
        for j in range(3):
            np.add.at(N, F[:, j], fn)
        N = N.reshape(m, n, 3)
        for r in range(m):
            if close and np.linalg.norm(R[r] - R[r].mean(0), axis=1).max() < 1e-6:
                N[r] = N[r].sum(0)
        N = N.reshape(-1, 3)
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
        F = F[keep]
        rib = None
        if ribs and close:
            # Шов: последний столбец повторяет первый, чтобы рубчик не сжимался на стыке.
            V = np.concatenate([V, R[:, 0]])
            N = np.concatenate([N, N.reshape(m, n, 3)[:, 0]])
            rib = np.concatenate([np.tile(np.arange(n) / n * ribs, m), np.full(m, float(ribs))])
            F = F.copy()
            last = (F % n == 0) & ((F % n == n - 1).any(1)[:, None])
            F = np.where(last, m * n + F // n, F)
        if cols is not None:
            C = np.repeat(np.asarray([hx(q) if isinstance(q, int) else q for q in cols], float), n, 0)
            col = np.concatenate([C, C[::n]]) if rib is not None else C
        return self.add(V, N, F, col, kind, bone, rib, group)

    def ball(self, c, r, col, kind, bone, su=10, sv=7, R=None, cut=None, group=None):
        """Шар или яйцо. cut - косинус, ниже которого шар срезан (веко)."""
        r = np.asarray(r, float) * np.ones(3)
        th = np.linspace(0, math.pi if cut is None else math.acos(cut), sv + 1)
        ph = np.arange(su) * 2 * math.pi / su
        P = np.stack([np.sin(th)[:, None] * np.cos(ph), np.repeat(np.cos(th)[:, None], su, 1), -np.sin(th)[:, None] * np.sin(ph)], -1) * r
        if R is not None:
            P = P @ np.asarray(R).T
        return self.grid(P + np.asarray(c, float), col, kind, bone, group=group)

    def dome(self, c, r, col, kind, bone, su=10, sv=3, R=None, cut=0.0):
        """Половинка шара, выпуклая к -z: глаза и пуговицы без невидимой изнанки."""
        T = np.array([[1.0, 0, 0], [0, 0, 1.0], [0, -1.0, 0]])  # полюс шара смотрит вперёд
        r = np.asarray(r, float) * np.ones(3)
        th, ph = np.linspace(0, math.acos(cut), sv + 1), np.arange(su) * 2 * math.pi / su
        P = np.stack([np.sin(th)[:, None] * np.cos(ph), np.repeat(np.cos(th)[:, None], su, 1), -np.sin(th)[:, None] * np.sin(ph)], -1) @ T.T * r
        if R is not None:
            P = P @ np.asarray(R).T
        return self.grid(P + np.asarray(c, float), col, kind, bone)

    def tube(self, pts, rad, col, kind, bone, n=8, fine=0, flat=1.0, ribs=0, ends=(1, 1), up=None, group=None):
        """Трубка по точкам, концы скруглены; ends - сколько колец в скруглении на каждом конце (0 - острый)."""
        p, r = cubic(pts, rad, fine)
        e0, e1 = p[0] - p[1], p[-1] - p[-2]
        e0, e1 = e0 / np.linalg.norm(e0), e1 / np.linalg.norm(e1)
        cap = {0: [], 1: [0.72], 2: [0.5, 0.87], 3: [0.383, 0.707, 0.924], 4: [0.309, 0.588, 0.809, 0.951]}
        P = [p[0] + e0 * r[0]] + [p[0] + e0 * r[0] * math.sqrt(1 - k * k) for k in cap[ends[0]]] + list(p) + [p[-1] + e1 * r[-1] * math.sqrt(1 - k * k) for k in cap[ends[1]][::-1]] + [p[-1] + e1 * r[-1]]
        Q = [0.0] + [r[0] * k for k in cap[ends[0]]] + list(r) + [r[-1] * k for k in cap[ends[1]][::-1]] + [0.0]
        P = np.array(P)
        t0 = -e0
        u = np.cross(t0, [0, 1.0, 0] if abs(t0[1]) < 0.9 else [1.0, 0, 0]) if up is None else np.asarray(up, float)
        rows = []
        th = np.arange(n) * 2 * math.pi / n
        for i in range(len(P)):
            t = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]
            t /= np.linalg.norm(t) + 1e-12
            u = u - t * (u @ t)
            u /= np.linalg.norm(u) + 1e-12
            w = np.cross(t, u)
            rows.append(P[i] + (np.outer(np.cos(th), u) + np.outer(np.sin(th), w) * flat) * Q[i])
        rows = np.array(rows)
        return self.grid(rows[:, ::-1], col, kind, bone, ribs=ribs, group=group)

    def lathe(self, o, prof, col, kind, bone, n=16, sq=(1.0, 1.0), R=None, cols=None, group=None):
        """Точёное вокруг y: профиль [радиус, высота] снизу вверх."""
        th = np.arange(n) * 2 * math.pi / n
        rows = np.array([[[math.cos(a) * r * sq[0], y, -math.sin(a) * r * sq[1]] for a in th] for r, y in prof[::-1]])
        if R is not None:
            rows = rows @ np.asarray(R).T
        return self.grid(rows + np.asarray(o, float), col, kind, bone, cols=cols[::-1] if cols else None, group=group)

    def build(self, reach=0.30, shade=1.0, bury=()):
        """bury - кости, у деталей которых убрать грани, которых не видно ниоткуда."""
        n, V, N, C, K, F, W, G = 0, [], [], [], [], [], [], []
        for v, nn, c, k, f, w, rib, g in self.q:
            V.append(v), N.append(nn), C.append(c), K.append(np.stack([k, rib], 1)), F.append(f + n), W.append(w), G.append(np.full(len(v), g))
            n += len(v)
        V, N, C, K, F, W, G = (np.concatenate(x) for x in (V, N, C, K, F, W, G))
        T = np.repeat(self.tags, [len(q[0]) for q in self.q])
        if bury:
            q = np.zeros(len(F), bool)
            for b in bury:
                f = (W[:, self.bones.index(b)] > 0.99)[F].all(1)
                if f.sum() > 60:
                    q[f] = buried(V, F[f])
            F = F[~q]
            used, inv = np.unique(F, return_inverse=True)
            V, N, C, K, W, G, F = V[used], N[used], C[used], K[used], W[used], G[used], inv.reshape(-1, 3)
            T = T[used]
        self.T = T
        # Руку и ногу затеняет только то, что рядом с ними при любой позе; туловище - всё, кроме рук.
        ao = np.ones(len(V))
        fg = G[F[:, 0]]
        for g in np.unique(G):
            i = np.where(G == g)[0]
            f = F[(fg == g) | ((fg == "body") if g[:3] == "leg" else (fg == g))]
            used, inv = np.unique(f, return_inverse=True)
            a = nooks(V[used], N[used], inv.reshape(-1, 3), reach)
            m = np.ones(len(V))
            m[used] = a
            ao[i] = m[i]
        ao = 1 - (1 - ao) * np.where(K[:, 0] == 8, shade * 0.6, shade)  # лицо под волосами темнит мягче
        # У круглых форм в рендерах-образцах тень почти ровная, около 0,4: на ней держится их сочный цвет.
        ao = PLUMP * (0.55 + 0.45 * ao)
        J = np.array([self.J.get(b, np.zeros(3)) for b in self.bones], float)
        return V, N, np.concatenate([np.clip(C, 0, 1), ao[:, None]], 1), K, F, W, J
