#!/usr/bin/env python3
"""Собирает персонажа: скруглённые блоки, скелет и анимации в одном файле glTF.

  python3 tools/character/build.py game/assets/character/character.glb

Модель стоит ступнями в начале координат, смотрит в -Z, рост 1,8 метра. Нужен numpy.
Новая анимация - это функция, которая для доли времени от 0 до 1 возвращает позу.
"""

import json
import math
import struct
import sys

import numpy as np

FPS = 24

SKIN = (0.95, 0.70, 0.52)
OLIVE = (0.50, 0.41, 0.20)
OLIVE_LIGHT = (0.68, 0.57, 0.33)
SHIRT = (0.93, 0.87, 0.74)
PANTS = (0.33, 0.29, 0.36)
BOOT = (0.45, 0.25, 0.13)
SOLE = (0.25, 0.14, 0.08)
HAIR = (0.40, 0.22, 0.11)
DARK = (0.17, 0.09, 0.05)
WHITE = (1.0, 0.97, 0.92)
NAIL = (0.99, 0.78, 0.63)
LIPS = (0.55, 0.24, 0.16)
LEATHER = (0.66, 0.36, 0.16)
LEATHER_DARK = (0.50, 0.26, 0.11)
BRASS = (0.93, 0.70, 0.28)

# Кость: родитель и место сустава в позе покоя. Руки и ноги опущены, левая сторона - минус X.
BONES = {
    "root": (None, (0, 0, 0)),
    "hips": ("root", (0, 0.74, 0)),
    "chest": ("hips", (0, 0.92, 0)),
    "head": ("chest", (0, 1.27, 0)),
}
for _side, _s in (("l", -1), ("r", 1)):
    BONES.update({
        f"upper_arm_{_side}": ("chest", (_s * 0.35, 1.19, 0)),
        f"forearm_{_side}": (f"upper_arm_{_side}", (_s * 0.35, 0.92, 0)),
        f"hand_{_side}": (f"forearm_{_side}", (_s * 0.35, 0.665, 0)),
        f"fingers_{_side}": (f"hand_{_side}", (_s * 0.35, 0.545, 0)),
        f"fingertips_{_side}": (f"fingers_{_side}", (_s * 0.35, 0.49, 0)),
        f"thumb_{_side}": (f"hand_{_side}", (_s * 0.345, 0.625, -0.06)),
        f"thigh_{_side}": ("hips", (_s * 0.135, 0.72, 0)),
        f"shin_{_side}": (f"thigh_{_side}", (_s * 0.135, 0.41, 0)),
        f"foot_{_side}": (f"shin_{_side}", (_s * 0.135, 0.11, 0)),
    })
NAMES = list(BONES)
REST = {name: np.array(place, float) for name, (_, place) in BONES.items()}


# --- Повороты

def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def rot(axis, degrees):
    x, y, z = unit(axis)
    a = math.radians(degrees)
    c, s, k = math.cos(a), math.sin(a), 1 - math.cos(a)
    return np.array([[c + x * x * k, x * y * k - z * s, x * z * k + y * s],
                     [y * x * k + z * s, c + y * y * k, y * z * k - x * s],
                     [z * x * k - y * s, z * y * k + x * s, c + z * z * k]])


def rx(degrees):
    return rot((1, 0, 0), degrees)


def ry(degrees):
    return rot((0, 1, 0), degrees)


def rz(degrees):
    return rot((0, 0, 1), degrees)


def quaternion(m):
    w = math.sqrt(max(0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    x = math.sqrt(max(0, 1 + m[0, 0] - m[1, 1] - m[2, 2])) / 2
    y = math.sqrt(max(0, 1 - m[0, 0] + m[1, 1] - m[2, 2])) / 2
    z = math.sqrt(max(0, 1 - m[0, 0] - m[1, 1] + m[2, 2])) / 2
    q = np.array([math.copysign(x, m[2, 1] - m[1, 2]), math.copysign(y, m[0, 2] - m[2, 0]),
                  math.copysign(z, m[1, 0] - m[0, 1]), w])
    return q / np.linalg.norm(q)


# --- Блоки

class Shape:
    def __init__(self):
        self.places, self.normals, self.colours, self.joints, self.weights = [], [], [], [], []
        self.faces = []
        self.count = 0

    def box(self, centre, size, radius, colour, bind, turn=np.eye(3), taper=(1, 1), loops=(),
            line=1.0):
        """Скруглённый блок. bind(точка) -> [(кость, вес)], taper - ширина верха по x и z,
        line - толщина контура: у мелочей его нет."""
        half = np.asarray(size, float) / 2
        radius = min(radius, half.min() * 0.999)
        steps = 1 if radius < 0.012 else 2 if radius < 0.045 else 3  # Граней на скруглении угла.
        ticks = []
        for axis in range(3):
            inner = half[axis] - radius
            arc = [radius * math.sin(math.pi / 2 * i / steps) for i in range(steps + 1)]
            marks = [-inner - a for a in reversed(arc)] + [inner + a for a in arc]
            if axis == 1:
                marks += [p - centre[1] for p in loops if abs(p - centre[1]) < inner]
            ticks.append(sorted(set(round(t, 6) for t in marks)))
        for axis in range(3):
            u, v = (axis + 1) % 3, (axis + 2) % 3
            for side in (-1, 1):
                grid = []
                for a in ticks[u]:
                    row = []
                    for b in ticks[v]:
                        p = np.zeros(3)
                        p[axis], p[u], p[v] = side * half[axis], a, b
                        core = np.clip(p, radius - half, half - radius)
                        out = unit(p - core)
                        place = core + out * radius
                        share = place[1] / size[1] + 0.5
                        place = place * [1 + (taper[0] - 1) * share, 1, 1 + (taper[1] - 1) * share]
                        place = turn @ place + centre
                        row.append(self._add(place, turn @ out, colour, bind(place), line))
                    grid.append(row)
                for i in range(len(grid) - 1):
                    for j in range(len(grid[0]) - 1):
                        a, b, c, d = grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]
                        quad = (a, b, c, d) if side > 0 else (a, d, c, b)
                        self.faces += [(quad[0], quad[1], quad[2]), (quad[0], quad[2], quad[3])]

    def _add(self, place, normal, colour, bind, line):
        bind = (list(bind) + [("root", 0.0)] * 4)[:4]
        self.places.append(place)
        self.normals.append(normal)
        self.colours.append(tuple(c ** 2.2 for c in colour) + (line,))
        self.joints.append([NAMES.index(bone) for bone, _ in bind])
        self.weights.append([weight for _, weight in bind])
        self.count += 1
        return self.count - 1


def to(bone):
    return lambda place: [(bone, 1.0)]


def bend(upper, lower, height, reach):
    """Плавный сгиб: выше сустава верхняя кость, ниже нижняя."""
    def bind(place):
        share = float(np.clip((place[1] - height) / (2 * reach) + 0.5, 0, 1))
        share = share * share * (3 - 2 * share)
        return [(upper, share), (lower, 1 - share)]
    return bind


def build_body():
    body = Shape()
    waist = bend("chest", "hips", 0.92, 0.07)
    body.box((0, 1.02, 0), (0.50, 0.60, 0.30), 0.09, OLIVE, waist, taper=(1.04, 1.0),
             loops=(0.86, 0.92, 0.98))
    body.box((0, 0.765, 0), (0.525, 0.085, 0.325), 0.04, OLIVE_LIGHT, to("hips"))
    # Воротник, ворот рубашки, карманы и пуговицы.
    body.box((0, 1.285, 0), (0.33, 0.09, 0.27), 0.04, OLIVE_LIGHT, to("chest"))
    body.box((0, 1.245, -0.135), (0.13, 0.12, 0.05), 0.02, SHIRT, to("chest"))
    for s in (-1, 1):
        body.box((s * 0.135, 1.08, -0.15), (0.14, 0.12, 0.03), 0.013, OLIVE_LIGHT, to("chest"))
        body.box((s * 0.135, 1.125, -0.158), (0.15, 0.045, 0.03), 0.013, OLIVE, to("chest"))
    for y in (0.86, 0.96, 1.06, 1.16):
        body.box((0, y, -0.151), (0.032, 0.032, 0.016), 0.007, BRASS, to("chest"), line=0)
    for side, s in (("l", -1), ("r", 1)):
        x = s * 0.135
        body.box((x, 0.50, 0), (0.235, 0.54, 0.255), 0.07, PANTS,
                 bend(f"thigh_{side}", f"shin_{side}", 0.41, 0.07), loops=(0.35, 0.41, 0.47))
        body.box((x, 0.215, 0.0), (0.255, 0.16, 0.275), 0.06, BOOT, to(f"shin_{side}"))
        body.box((x, 0.10, -0.045), (0.255, 0.17, 0.37), 0.07, BOOT, to(f"foot_{side}"))
        body.box((x, 0.028, -0.045), (0.27, 0.056, 0.385), 0.026, SOLE, to(f"foot_{side}"))
    # Рюкзак: он же мешок с землёй.
    back = to("chest")
    body.box((0, 1.03, 0.255), (0.42, 0.46, 0.21), 0.08, LEATHER, back)
    body.box((0, 1.20, 0.265), (0.45, 0.16, 0.25), 0.07, LEATHER_DARK, back)
    body.box((0, 0.93, 0.365), (0.28, 0.19, 0.08), 0.035, LEATHER_DARK, back)
    body.box((0, 1.115, 0.392), (0.06, 0.13, 0.025), 0.011, LEATHER, back)
    body.box((0, 1.075, 0.402), (0.07, 0.05, 0.025), 0.011, BRASS, back)
    body.box((0, 1.31, 0.25), (0.14, 0.045, 0.045), 0.02, LEATHER, back)
    for s in (-1, 1):
        body.box((s * 0.175, 1.10, -0.150), (0.055, 0.40, 0.035), 0.016, LEATHER_DARK, back)
        body.box((s * 0.175, 1.315, 0.03), (0.055, 0.035, 0.32), 0.016, LEATHER_DARK, back)
        body.box((s * 0.24, 0.95, 0.27), (0.08, 0.20, 0.15), 0.035, LEATHER_DARK, back)
    return body


def build_head():
    head = Shape()
    bone = to("head")
    head.box((0, 1.525, 0), (0.50, 0.47, 0.46), 0.13, SKIN, bone)
    # Волосы: шапка, затылок и чёлка.
    head.box((0, 1.705, 0.012), (0.545, 0.21, 0.505), 0.10, HAIR, bone)
    head.box((0, 1.60, 0.135), (0.54, 0.32, 0.26), 0.10, HAIR, bone)
    for x, y, w, h, turn in ((-0.145, 1.672, 0.21, 0.13, 12), (0.03, 1.685, 0.20, 0.12, -6),
                             (0.18, 1.672, 0.16, 0.13, -16)):
        head.box((x, y, -0.218), (w, h, 0.08), 0.038, HAIR, bone, turn=rz(turn), line=0.5)
    for s in (-1, 1):
        head.box((s * 0.115, 1.515, -0.222), (0.088, 0.128, 0.026), 0.012, DARK, bone, line=0)
        head.box((s * 0.115 - 0.017, 1.548, -0.234), (0.032, 0.040, 0.012), 0.005, WHITE, bone,
                 line=0)
        head.box((s * 0.115 + 0.018, 1.478, -0.234), (0.018, 0.020, 0.012), 0.005, WHITE, bone,
                 line=0)
        head.box((s * 0.12, 1.607, -0.226), (0.095, 0.024, 0.02), 0.0095, HAIR, bone,
                 turn=rz(-s * 7), line=0)
        head.box((s * 0.255, 1.50, 0.0), (0.055, 0.11, 0.10), 0.025, SKIN, bone)
        head.box((s * 0.185, 1.435, -0.212), (0.07, 0.04, 0.03), 0.013, (0.98, 0.60, 0.47), bone,
                 turn=ry(s * -22), line=0)
        head.box((s * 0.052, 1.398, -0.226), (0.036, 0.017, 0.014), 0.0065, LIPS, bone,
                 turn=rz(s * 28), line=0)
    head.box((0, 1.468, -0.238), (0.062, 0.048, 0.04), 0.018, (0.93, 0.62, 0.45), bone, line=0)
    head.box((0, 1.389, -0.226), (0.085, 0.017, 0.014), 0.0065, LIPS, bone, line=0)
    return head


def build_arms():
    arms = Shape()
    for side, s in (("l", -1), ("r", 1)):
        x = s * 0.35
        upper, fore, hand = f"upper_arm_{side}", f"forearm_{side}", f"hand_{side}"
        elbow = bend(upper, fore, 0.92, 0.06)
        arms.box((x, 0.975, 0), (0.185, 0.50, 0.20), 0.065, OLIVE, elbow, loops=(0.86, 0.92, 0.98))
        # Отворот рукава с двумя стежками.
        arms.box((x, 0.735, 0), (0.215, 0.115, 0.225), 0.042, OLIVE_LIGHT, to(fore))
        for k in (0, 1):
            arms.box((x + s * 0.106, 0.725 + 0.026 * k, -0.05), (0.008, 0.008, 0.045), 0.0035, DARK,
                     to(fore), turn=rx(20), line=0)
        arms.box((x, 0.605, 0), (0.088, 0.155, 0.155), 0.036, SKIN,
                 bend(fore, hand, 0.685, 0.02))
        for k in range(4):
            z = -0.0555 + 0.037 * k
            size = (1.0, 1.08, 1.0, 0.85)[k]
            root, tip = f"fingers_{side}", f"fingertips_{side}"
            arms.box((x, 0.505 - 0.006 * size, z), (0.046, 0.115 * size, 0.0355), 0.0165, SKIN,
                     bend(root, tip, 0.49, 0.012), loops=(0.48, 0.49, 0.50), line=0.7)
            # Костяшка: видна, когда рука сжата в кулак.
            arms.box((x + s * 0.020, 0.550, z), (0.040, 0.050, 0.036), 0.0175, SKIN, to(hand),
                     line=0.7)
            # Ноготь на тыльной стороне.
            arms.box((x + s * 0.0215, 0.462 + 0.008 * (1 - size) * 6, z), (0.008, 0.022, 0.021),
                     0.0037, NAIL, to(tip), line=0)
        turn, thumb = rx(52), np.array((x - s * 0.004, 0.585, -0.094))
        arms.box(thumb, (0.05, 0.115, 0.046), 0.021, SKIN, to(f"thumb_{side}"), turn=turn, line=0.7)
        arms.box(thumb + turn @ np.array((s * 0.0235, -0.036, 0)), (0.008, 0.024, 0.024), 0.0037,
                 NAIL, to(f"thumb_{side}"), turn=turn, line=0)
    return arms


# --- Позы: поворот каждой кости относительно родителя и смещение таза

class Pose:
    def __init__(self):
        self.turn = {name: np.eye(3) for name in NAMES}
        self.shift = np.zeros(3)

    def world(self, bone):
        """Поворот и место сустава в этой позе."""
        parent, _ = BONES[bone]
        if parent is None:
            return self.turn[bone], REST[bone]
        r, p = self.world(parent)
        place = p + r @ (REST[bone] - REST[parent])
        if bone == "hips":
            place = place + self.shift
        return r @ self.turn[bone], place

    def aim(self, bone, world_turn):
        parent = BONES[bone][0]
        self.turn[bone] = self.world(parent)[0].T @ world_turn

    def reach(self, side, wrist, pole):
        """Дотянуться запястьем до точки. pole - куда смотрит локоть."""
        s = -1 if side == "l" else 1
        shoulder = self.world(f"upper_arm_{side}")[1]
        a = np.linalg.norm(REST[f"forearm_{side}"] - REST[f"upper_arm_{side}"])
        b = np.linalg.norm(REST[f"hand_{side}"] - REST[f"forearm_{side}"])
        line = np.asarray(wrist, float) - shoulder
        far = min(np.linalg.norm(line), (a + b) * 0.998)
        line = unit(line)
        side_way = unit(np.asarray(pole, float) - line * np.dot(pole, line))
        c = (a * a + far * far - b * b) / (2 * a * far)
        elbow = shoulder + a * (line * c + side_way * math.sqrt(max(0, 1 - c * c)))
        end = shoulder + line * far
        for bone, way in ((f"upper_arm_{side}", elbow - shoulder), (f"forearm_{side}", end - elbow)):
            self.aim(bone, look_down(way, np.cross(way, side_way) * s * -1))

    def hand(self, side, fingers, back, curl=0.0, thumb=0.0):
        """fingers - куда смотрят пальцы, back - куда тыльная сторона, curl - кулак от 0 до 1."""
        s = -1 if side == "l" else 1
        down = -unit(fingers)
        x = np.asarray(back, float) * s
        x = unit(x - down * np.dot(x, down))
        self.aim(f"hand_{side}", np.stack([x, down, np.cross(x, down)], 1))
        self.grip(side, curl, thumb)

    def grip(self, side, curl, thumb=None):
        s = -1 if side == "l" else 1
        self.turn[f"fingers_{side}"] = rz(-s * (6 + 84 * curl))
        self.turn[f"fingertips_{side}"] = rz(-s * (8 + 97 * curl))
        fold = curl if thumb is None or thumb == 0.0 else thumb
        self.turn[f"thumb_{side}"] = rz(-s * 78 * fold) @ rx(4 - 44 * fold)


def look_down(way, side_axis):
    """Поворот кости, которая в покое смотрит вниз. side_axis - куда уходит её ось X."""
    down = -unit(way)
    x = np.asarray(side_axis, float)
    x = unit(x - down * np.dot(x, down))
    return np.stack([x, down, np.cross(x, down)], 1)


def wave(t, shift=0.0):
    return math.sin(2 * math.pi * (t + shift))


def ease(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def path(t, *keys):
    """Плавный ход через ключи (время, значение)."""
    for (t0, a), (t1, b) in zip(keys, keys[1:]):
        if t <= t1:
            k = ease((t - t0) / (t1 - t0))
            return np.asarray(a, float) * (1 - k) + np.asarray(b, float) * k
    return np.asarray(keys[-1][1], float)


def leg(pose, side, swing, knee, foot=0.0):
    pose.turn[f"thigh_{side}"] = rx(swing)
    pose.turn[f"shin_{side}"] = rx(-knee)
    pose.turn[f"foot_{side}"] = rx(foot)


def arm(pose, side, swing, elbow, out=5.0):
    s = -1 if side == "l" else 1
    pose.turn[f"upper_arm_{side}"] = rz(s * out) @ rx(swing)
    pose.turn[f"forearm_{side}"] = rx(elbow)
    pose.grip(side, 0.35)


def idle(t):
    p = Pose()
    breath = wave(t)
    p.shift[1] = 0.006 * breath
    p.turn["chest"] = rx(1.2 * breath)
    p.turn["head"] = rx(-1.0 * breath) @ ry(4 * wave(t, 0.1))
    for side in "lr":
        arm(p, side, 3 + 2 * breath, 12)
    return p


def stride(t, swing, knee, bob, lean, elbow, reach):
    p = Pose()
    p.shift[1] = bob * (abs(wave(t)) - 0.6)
    p.turn["hips"] = ry(5 * wave(t))
    p.turn["chest"] = rx(-lean) @ ry(-9 * wave(t))
    p.turn["head"] = rx(lean * 0.8) @ ry(4 * wave(t))
    for side, phase in (("l", 0.0), ("r", 0.5)):
        lift = max(0.0, wave(t, phase + 0.25))
        leg(p, side, swing * wave(t, phase) + lift * knee * 0.3, 6 + knee * lift,
            -8 * wave(t, phase))
        arm(p, side, -reach * wave(t, phase), elbow, 6)
    return p


def walk(t):
    return stride(t, 30, 45, 0.035, 3, 18, 28)


def run(t):
    return stride(t, 46, 85, 0.07, 12, 75, 46)


def jump(t):
    p = Pose()
    k = ease(t * 2)
    p.turn["chest"] = rx(-6 * k)
    leg(p, "l", 38 * k, 60 * k, -10 * k)
    leg(p, "r", -10 * k, 28 * k, -25 * k)
    arm(p, "l", 60 * k, 35, 16)
    arm(p, "r", 45 * k, 40, 16)
    return p


def fall(t):
    p = Pose()
    sway = wave(t)
    p.turn["chest"] = rx(-4)
    leg(p, "l", 20 + 4 * sway, 35, -20)
    leg(p, "r", 4 - 4 * sway, 25, -20)
    for side in "lr":
        arm(p, side, 20 + 5 * sway, 30, 62 + 6 * sway)
    return p


def squat(p, depth):
    """Присесть: таз вниз, колени вперёд, корпус наклонён, ступни на месте."""
    thigh, shin = 0.31, 0.30
    drop = 0.36 * depth
    angle = math.degrees(math.acos((thigh + shin - drop) / (thigh + shin)))
    p.shift = np.array([0, -drop, 0.10 * depth])
    p.turn["hips"] = rx(-14 * depth)
    p.turn["chest"] = rx(-26 * depth)
    p.turn["head"] = rx(34 * depth)
    return angle


def crouch_idle(t):
    p = Pose()
    angle = squat(p, 1.0)
    for side in "lr":
        leg(p, side, angle + 14, 2 * angle, angle)
        arm(p, side, 42 + 2 * wave(t), 55, 10)
    return p


def crouch_walk(t):
    p = Pose()
    angle = squat(p, 1.0)
    p.shift[1] += 0.02 * abs(wave(t))
    for side, phase in (("l", 0.0), ("r", 0.5)):
        lift = max(0.0, wave(t, phase + 0.25))
        leg(p, side, angle + 14 + 20 * wave(t, phase), 2 * angle + 18 * lift, angle)
        arm(p, side, 42 - 16 * wave(t, phase), 55, 10)
    return p


def crawl(t):
    p = Pose()
    p.shift = np.array([0, -0.44 + 0.012 * abs(wave(t)), 0.25])
    p.turn["hips"] = rx(-84) @ rz(4 * wave(t))
    p.turn["chest"] = rx(6)
    p.turn["head"] = rx(66)
    for side, phase in (("l", 0.0), ("r", 0.5)):
        s = -1 if side == "l" else 1
        leg(p, side, 82 + 20 * wave(t, phase), 88, -40)
        step = wave(t, phase + 0.5)
        lift = max(0.0, wave(t, phase + 0.75))
        shoulder = p.world(f"upper_arm_{side}")[1]
        p.reach(side, (s * 0.30, 0.10 + 0.07 * lift, shoulder[2] - 0.05 - 0.17 * step), (s, 0.2, 1))
        p.hand(side, (0, -0.15, -1), (0, 1, -0.1), 0.05)
    return p


def stand_and_work(lean):
    p = Pose()
    p.turn["chest"] = rx(-lean)
    p.turn["head"] = rx(lean * 0.7)
    leg(p, "l", 16, 12, 0)
    leg(p, "r", -12, 8, 0)
    p.shift[1] = -0.02
    return p


def dig(t):
    hit = float(path(t, (0, 0), (0.3, -1), (0.5, 1), (0.62, 0.9), (1, 0)))
    p = stand_and_work(14 + 10 * hit)
    p.turn["chest"] = p.turn["chest"] @ ry(16 * hit)
    p.reach("r", (0.16, 1.02 - 0.16 * hit, -0.36 - 0.20 * hit), (1, -0.6, 0.6))
    p.hand("r", (0.0, -0.25 - 0.4 * hit, -1), (0.1, 1, -0.2), 1.0)
    p.reach("l", (-0.18, 0.98, -0.32 + 0.08 * hit), (-1, -0.6, 0.6))
    p.hand("l", (0.3, 0.1, -1), (0, 1, 0.1), 0.15)
    return p


def grab(t):
    out = float(path(t, (0, 0), (0.45, 1), (1, 0)))
    p = stand_and_work(18 + 14 * out)
    for side, s in (("l", -1), ("r", 1)):
        p.reach(side, (s * (0.20 - 0.08 * out), 0.98 - 0.32 * out, -0.30 - 0.24 * out),
                (s, -0.5, 0.6))
        p.hand(side, (-s * 0.2, -0.5 * out, -1), (s * 0.5, 0.8, 0), 0.15 + 0.6 * ease(t * 2 - 0.7))
    return p


def throw(t):
    k = path(t, (0, (0.95, -0.34)), (0.3, (0.86, -0.26)), (0.55, (1.18, -0.58)), (1, (0.95, -0.34)))
    p = stand_and_work(6 + 60 * (-0.3 - k[1]))
    for side, s in (("l", -1), ("r", 1)):
        p.reach(side, (s * 0.15, k[0], k[1]), (s, -1, 0.4))
        p.hand(side, (0, 0.35, -1), (s * 0.4, -1, 0), 0.25)
    return p


# --- Руки от первого лица. Камера стоит в точке EYES и смотрит в -Z.

EYES = np.array((0.0, 1.42, 0.10))


def view(left, right, left_hand, right_hand, lean=0.0):
    """lean - насколько всё тело подалось вперёд: иначе рукам не дотянуться."""
    p = Pose()
    p.shift = np.array([0, -0.04 - 0.16 * lean, -0.17 * lean])
    p.reach("l", EYES + left, (-0.75, -1, 0.2))
    p.reach("r", EYES + right, (0.75, -1, 0.2))
    p.hand("l", *left_hand)
    p.hand("r", *right_hand)
    return p


LEFT = np.array((-0.185, -0.215, -0.50))
RIGHT = np.array((0.165, -0.225, -0.50))
OPEN = ((0.34, 0.74, -0.56), (-0.22, 0.52, 0.80), 0.10, 0.02)
FIST = ((-0.14, 0.74, -0.52), (0.10, 0.50, 0.84), 1.0, 0.9)


def tilt(hand, up, curl=None):
    fingers, back, was, thumb = hand
    turn = rx(up)
    return (turn @ np.array(fingers), turn @ np.array(back), was if curl is None else curl, thumb)


def view_idle(t):
    b = wave(t)
    return view(LEFT + (0, 0.005 * b, 0), RIGHT + (0, 0.005 * wave(t, 0.08), 0), OPEN, FIST)


def view_walk(t):
    side, down = wave(t), abs(wave(t))
    return view(LEFT + (0.008 * side, 0.014 * down - 0.007, 0.012 * side),
                RIGHT + (0.008 * side, 0.014 * down - 0.007, -0.012 * side), OPEN, FIST)


def view_dig(t):
    hit = path(t, (0, (0, 0, 0)), (0.28, (0.04, 0.06, 0.07)), (0.5, (-0.10, 0.045, -0.20)),
               (0.62, (-0.09, 0.03, -0.17)), (1, (0, 0, 0)))
    lean = float(path(t, (0, 0), (0.28, 14), (0.5, -42), (0.62, -36), (1, 0)))
    away = float(path(t, (0, 0), (0.28, 0), (0.5, 1), (1, 0)))
    return view(LEFT + np.array((-0.03, -0.025, 0.04)) * away, RIGHT + hit, OPEN,
                tilt(FIST, lean), away)


def view_grab(t):
    out = float(path(t, (0, 0), (0.45, 1), (1, 0)))
    shut = float(path(t, (0, 0.10), (0.3, 0.0), (0.55, 0.8), (0.8, 0.75), (1, 0.10)))
    return view(LEFT + np.array((0.10, 0.03, -0.17)) * out,
                RIGHT + np.array((0.03, -0.03, 0.04)) * out, tilt(OPEN, -50 * out, shut), FIST, out)


def view_throw(t):
    out = float(path(t, (0, 0), (0.25, -0.5), (0.5, 1), (1, 0)))
    ready = float(path(t, (0, 0), (0.2, 1), (0.7, 1), (1, 0)))
    hold_l = [np.array(a) * (1 - ready) + np.array(b) * ready
              for a, b in zip(OPEN[:2], ((0.2, 0.55, -0.8), (-0.5, -0.7, -0.35)))]
    hold_r = [np.array(a) * (1 - ready) + np.array(b) * ready
              for a, b in zip(FIST[:2], ((-0.2, 0.55, -0.8), (0.5, -0.7, -0.35)))]
    move = np.array((0.0, 0.08, -0.14)) * out
    return view(LEFT + (0.07 * ready, 0.02 * ready, 0) + move,
                RIGHT + (-0.05 * ready, 0.03 * ready, 0) + move,
                (hold_l[0], hold_l[1], 0.10 + 0.20 * ready, 0.02),
                (hold_r[0], hold_r[1], 1 - 0.7 * ready, 0.9 - 0.88 * ready), max(out, 0))


CLIPS = {
    "idle": (idle, 2.4), "walk": (walk, 0.8), "run": (run, 0.6), "jump": (jump, 0.4),
    "fall": (fall, 1.0), "crouch_idle": (crouch_idle, 2.4), "crouch_walk": (crouch_walk, 1.0),
    "crawl": (crawl, 1.1), "dig": (dig, 0.4), "grab": (grab, 0.4), "throw": (throw, 0.45),
    "view_idle": (view_idle, 2.4), "view_walk": (view_walk, 0.8), "view_dig": (view_dig, 0.4),
    "view_grab": (view_grab, 0.4), "view_throw": (view_throw, 0.45),
}


# --- Запись glTF

class Writer:
    def __init__(self):
        self.blob = bytearray()
        self.views, self.accessors = [], []

    def add(self, array, kind, component, target=None, bounds=False, normalized=False):
        while len(self.blob) % 4:
            self.blob.append(0)
        data = array.tobytes()
        view = {"buffer": 0, "byteOffset": len(self.blob), "byteLength": len(data)}
        if target:
            view["target"] = target
        self.views.append(view)
        self.blob += data
        accessor = {"bufferView": len(self.views) - 1, "componentType": component,
                    "count": len(array), "type": kind}
        if normalized:
            accessor["normalized"] = True
        if bounds:
            flat = array.reshape(len(array), -1)
            accessor["min"] = [float(v) for v in flat.min(0)]
            accessor["max"] = [float(v) for v in flat.max(0)]
        self.accessors.append(accessor)
        return len(self.accessors) - 1

    def add_short(self, values, kind):
        """Единичные векторы и повороты: шестнадцати бит на число хватает с запасом."""
        array = np.rint(np.clip(values, -1, 1) * np.float64(32767)).astype(np.int16)
        width = array.shape[1]
        if width % 2:  # Каждая запись начинается с границы в четыре байта.
            array = np.concatenate([array, np.zeros((len(array), 1), np.int16)], 1)
        index = self.add(array, kind, 5122, normalized=True)
        if width % 2:
            self.views[-1]["byteStride"] = 2 * (width + 1)
            self.views[-1]["target"] = 34962
        return index

    def shape(self, shape):
        f = np.float32
        share = np.rint(np.array(shape.weights) * 255).astype(np.uint8)
        share[:, 0] = 255 - share[:, 1]  # Сумма весов ровно единица.
        return {"attributes": {
            "POSITION": self.add(np.array(shape.places, f), "VEC3", 5126, 34962, True),
            "NORMAL": self.add_short(np.array(shape.normals), "VEC3"),
            "COLOR_0": self.add((np.array(shape.colours) * 65535 + 0.5).astype(np.uint16), "VEC4",
                                5123, 34962, normalized=True),
            "JOINTS_0": self.add(np.array(shape.joints, np.uint8), "VEC4", 5121, 34962),
            "WEIGHTS_0": self.add(share, "VEC4", 5121, 34962, normalized=True),
        }, "indices": self.add(np.array(shape.faces, np.uint32).reshape(-1), "SCALAR", 5125, 34963)}


def save(target):
    out = Writer()
    nodes = []
    for name, (parent, place) in BONES.items():
        shift = np.array(place, float) - (REST[parent] if parent else 0)
        nodes.append({"name": name, "translation": [float(v) for v in shift]})
    for name, (parent, _) in BONES.items():
        if parent:
            nodes[NAMES.index(parent)].setdefault("children", []).append(NAMES.index(name))
    inverse = np.tile(np.eye(4, dtype=np.float32), (len(NAMES), 1, 1))
    for i, name in enumerate(NAMES):
        inverse[i, 3, :3] = -REST[name]  # По столбцам, как хранит glTF.
    meshes = []
    triangles = 0
    for name, shape in (("Body", build_body()), ("Head", build_head()), ("Arms", build_arms())):
        meshes.append({"name": name, "primitives": [out.shape(shape)]})
        nodes.append({"name": name, "mesh": len(meshes) - 1, "skin": 0})
        triangles += len(shape.faces)
    skin = {"joints": list(range(len(NAMES))), "skeleton": 0,
            "inverseBindMatrices": out.add(inverse.reshape(len(NAMES), 16), "MAT4", 5126)}
    clips = []
    for name, (pose_at, seconds) in CLIPS.items():
        steps = max(2, round(seconds * FPS)) + 1
        poses = [pose_at(i / (steps - 1)) for i in range(steps)]
        times = out.add(np.linspace(0, seconds, steps, dtype=np.float32), "SCALAR", 5126,
                        bounds=True)
        samplers, channels = [], []

        def track(bone, what, values, kind):
            samplers.append({"input": times, "interpolation": "LINEAR",
                             "output": out.add_short(values, kind) if what == "rotation"
                             else out.add(np.array(values, np.float32), kind, 5126)})
            channels.append({"sampler": len(samplers) - 1,
                             "target": {"node": NAMES.index(bone), "path": what}})

        for bone in NAMES[1:]:
            turns = [quaternion(p.turn[bone]) for p in poses]
            for i in range(1, len(turns)):
                if np.dot(turns[i], turns[i - 1]) < 0:
                    turns[i] = -turns[i]
            if all(abs(turn[3]) > 0.99999 for turn in turns):
                continue  # Кость не движется: в позе покоя она и так стоит.
            track(bone, "rotation", turns, "VEC4")
        rest = REST["hips"] - REST["root"]
        track("hips", "translation", [rest + p.shift for p in poses], "VEC3")
        clips.append({"name": name, "samplers": samplers, "channels": channels})
    document = {
        "asset": {"version": "2.0", "generator": "builto tools/character/build.py"},
        "scene": 0, "scenes": [{"nodes": [0] + list(range(len(NAMES), len(nodes)))}],
        "nodes": nodes, "meshes": meshes, "skins": [skin], "animations": clips,
        "accessors": out.accessors, "bufferViews": out.views,
        "buffers": [{"byteLength": len(out.blob)}],
    }
    text = json.dumps(document, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob = bytes(out.blob) + b"\0" * (-len(out.blob) % 4)
    with open(target, "wb") as file:
        file.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        file.write(struct.pack("<I4s", len(text), b"JSON") + text)
        file.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    print(f"{target}: костей {len(NAMES)}, треугольников {triangles}, анимаций {len(clips)}")


if __name__ == "__main__":
    save(sys.argv[1])
