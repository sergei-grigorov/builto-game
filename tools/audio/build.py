#!/usr/bin/env python3
"""Собирает звуки игры: берёт записи CC0 с OpenGameArt и досинтезирует недостающее.

  build.py <папка с распакованными наборами> <куда положить ogg>

Источники (все CC0): RPG Sounds (Kenney), 100 CC0 SFX, 100 CC0 metal and wood SFX,
80 CC0 creature SFX, 40 CC0 water/splash/slime SFX (rubberduck), Different steps (kddekadenz),
Rain loopable, Forest Ambience, Wind Whoosh Loop, Crickets, Winter Wind.
"""
import glob
import os
import subprocess
import sys

import numpy as np

SRC, DST = sys.argv[1], sys.argv[2]
SR = 32000
rng = np.random.default_rng(7)


def load(name):
    hits = [p for p in glob.glob(f"{SRC}/**/*", recursive=True) if os.path.basename(p) == name]
    if not hits:
        sys.exit(f"нет файла {name}")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", hits[0], "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).copy()


def save(name, x, q=3, peak=0.85):
    x = np.asarray(x, np.float32)
    x = x / (np.abs(x).max() + 1e-6) * peak
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", str(q), f"{DST}/{name}.ogg"], input=x.tobytes(), check=True)


def trim(x, limit=2.5):
    e = np.where(np.abs(x) > 0.01 * np.abs(x).max())[0]
    x = x[max(0, e[0] - 60):e[-1] + 800][: int(limit * SR)]
    n = min(len(x), 900)
    x[-n:] *= np.linspace(1, 0, n)
    return x


def pitch(x, k):
    i = np.arange(0, len(x) - 1, k)
    return np.interp(i, np.arange(len(x)), x)


def lowpass(x, hz):
    a = np.exp(-2 * np.pi * hz / SR)
    try:
        from scipy.signal import lfilter
        return lfilter([1 - a], [1, -a], x)
    except ImportError:
        out, y = np.empty_like(x), 0.0
        for i, v in enumerate(x):
            y = y * a + v * (1 - a)
            out[i] = y
        return out


def env(n, a, d):
    t = np.arange(n) / SR
    return np.minimum(t / max(a, 1e-4), 1) * np.exp(-np.maximum(t - a, 0) / d)


def noise(sec):
    return rng.normal(0, 1, int(sec * SR))


def loop(x, fade=1.0):
    n = int(fade * SR)
    t = np.linspace(0, 1, n)
    head = x[:n] * np.sqrt(t) + x[-n:] * np.sqrt(1 - t)
    return np.concatenate([head, x[n:-n]])


def mixdown(parts):
    n = max(int(o * SR) + len(p) for o, p in parts)
    out = np.zeros(n)
    for o, p in parts:
        i = int(o * SR)
        out[i:i + len(p)] += p
    return out


def pluck(freq, sec, bright=0.5, damp=0.996):
    n = int(sec * SR)
    d = max(2, int(SR / freq))
    buf = lowpass(rng.uniform(-1, 1, d), 1500 + 6000 * bright)
    out = np.empty(n)
    for i in range(0, n, d):
        m = min(d, n - i)
        out[i:i + m] = buf[:m]
        buf = damp * 0.5 * (buf + np.roll(buf, 1))
    return out * np.minimum(1, np.arange(n) / 60)


def pad(freq, sec):
    t = np.arange(int(sec * SR)) / SR
    x = sum(np.sin(2 * np.pi * freq * k * (1 + dt) * t + p) / k ** 1.6 for k in (1, 2, 3) for dt, p in ((0, 0), (0.0018, 1.3), (-0.0021, 2.1)))
    return x * np.sin(np.pi * np.clip(t / sec, 0, 1)) ** 0.7


def song(seed, root, scale, chords, bars, beat):
    r = np.random.default_rng(seed)
    hz = lambda s: root * 2 ** (s / 12)
    parts = []
    for b in range(bars):
        ch = chords[b % len(chords)]
        t0 = b * beat * 4
        for s in ch:
            parts.append((t0, 0.10 * pad(hz(s), beat * 4 + 1.6)))
        parts.append((t0, 0.34 * pluck(hz(ch[0] - 12), 3.2, 0.2, 0.998)))
        if b % 8 == 7:
            continue
        step = 0
        note = int(r.integers(0, len(scale)))
        while step < 8:
            if r.random() < 0.62:
                note = int(np.clip(note + r.integers(-2, 3), 0, len(scale) - 1))
                s = scale[note] + 12 * (r.random() < 0.25)
                parts.append((t0 + step * beat / 2 + r.uniform(0, 0.012), r.uniform(0.18, 0.32) * pluck(hz(s + 12), 2.6, 0.45, 0.9965)))
            step += int(r.choice([1, 1, 2, 2, 3]))
    x = mixdown(parts)
    wet = np.zeros(len(x) + SR * 3)
    wet[: len(x)] += x
    for d, g in ((0.11, 0.30), (0.23, 0.22), (0.37, 0.16), (0.61, 0.10), (0.97, 0.06)):
        i = int(d * SR)
        wet[i:i + len(x)] += g * lowpass(x, 2600)
    n = SR * 3
    wet[-n:] *= np.linspace(1, 0, n)
    return wet


os.makedirs(DST, exist_ok=True)
take = {
    "chop1": "wood_hit_01.ogg", "chop2": "wood_hit_02.ogg", "chop3": "wood_hit_03.ogg",
}
names = {os.path.basename(p) for p in glob.glob(f"{SRC}/**/*.ogg", recursive=True)}


def pick(out, *cands, k=1.0, limit=2.5):
    for c in cands:
        if c in names:
            save(out, trim(pitch(load(c), k), limit))
            return
    sys.exit(f"не из чего собрать {out}: {cands}")


chop = load("chop.ogg")
for i, k in enumerate((1.0, 0.92, 1.1)):
    body = lowpass(noise(0.16), 900) * env(int(0.16 * SR), 0.001, 0.03) * 1.5
    save(f"chop{i + 1}", mixdown([(0, trim(pitch(chop, k))), (0, body)]))
for i, c in enumerate(("hit_01.ogg", "hit_02.ogg", "hit_03.ogg")):
    n = int(0.34 * SR)
    ring = sum(np.sin(2 * np.pi * f * np.arange(n) / SR) * env(n, 0.0005, d) for f, d in ((2100 + 170 * i, 0.05), (3650, 0.03), (1240, 0.04)))
    save(f"pick{i + 1}", mixdown([(0, trim(load(c), 0.6)), (0, ring * 0.35)]))
for i in range(3):
    n = int(0.42 * SR)
    grit = lowpass(noise(0.42), 1700 + 300 * i) * (env(n, 0.05, 0.11) + 0.5 * np.roll(env(n, 0.01, 0.07), int(0.12 * SR)))
    save(f"dig{i + 1}", grit)
for i in range(2):
    n = int(0.7 * SR)
    save(f"pour{i + 1}", sum(np.roll(lowpass(noise(0.7), 900 + 500 * j) * env(n, 0.02, 0.10), int(j * 0.09 * SR)) for j in range(4)))
for i, c in enumerate(("leaves01.ogg", "leaves02.ogg")):
    pick(f"step_grass{i + 1}", c)
pick("step_stone1", "stone01.ogg"); pick("step_stone2", "stone01.ogg", k=1.12)
for i, c in enumerate(("wood01.ogg", "wood02.ogg", "wood03.ogg")):
    pick(f"step_wood{i + 1}", c)
pick("step_dirt1", "gravel.ogg"); pick("step_dirt2", "gravel.ogg", k=1.1)
pick("step_mud1", "mud02.ogg")
n = int(0.28 * SR)
for i in range(2):
    save(f"step_snow{i + 1}", lowpass(noise(0.28), 2600) * env(n, 0.03, 0.06) * (1 + 0.6 * np.sin(np.arange(n) / SR * 2 * np.pi * (70 + 20 * i))))
for i, c in enumerate(("creak1.ogg", "creak2.ogg", "creak3.ogg")):
    pick(f"creak{i + 1}", c, k=0.85)
crack = mixdown([(t, lowpass(noise(0.09), 5200) * env(int(0.09 * SR), 0.0005, 0.012) * g) for t, g in ((0, 1), (0.05, 0.6), (0.13, 0.9), (0.21, 0.4), (0.26, 1.1))])
save("crack", crack)
n = int(2.4 * SR)
save("treefall", mixdown([(0, crack), (0.35, lowpass(noise(1.5), 1500) * np.linspace(0, 1, int(1.5 * SR)) ** 2 * 0.6), (1.75, lowpass(noise(1.2), 240) * env(int(1.2 * SR), 0.003, 0.22) * 5), (1.78, lowpass(noise(0.9), 2500) * env(int(0.9 * SR), 0.01, 0.2))]))
save("rumble", lowpass(noise(2.6), 130) * env(int(2.6 * SR), 0.2, 0.9) * 4 + lowpass(noise(2.6), 900) * env(int(2.6 * SR), 0.4, 0.6) * 0.7)
save("collapse", mixdown([(0, crack), (0.1, lowpass(noise(2.2), 200) * env(int(2.2 * SR), 0.01, 0.5) * 5), (0.2, lowpass(noise(1.8), 1900) * env(int(1.8 * SR), 0.02, 0.4))]))
pick("thud", "slam_02.ogg", k=0.9); pick("place_wood", "wooden_01.ogg", "wooden_02.ogg"); pick("place_stone", "hit_04.ogg"); pick("place_wood2", "wooden_03.ogg")
pick("nail", "tools_03.ogg", "tools_01.ogg"); pick("saw", "tools_02.ogg", "noise_01.ogg")
pick("glass", "glass_01.ogg"); pick("glass_break", "glass_05.ogg", "glass_03.ogg")
pick("anvil1", "metal_01.ogg"); pick("anvil2", "metal_04.ogg", k=1.1); pick("metal", "metal_07.ogg")
pick("coin", "handleCoins.ogg", "handleCoins2.ogg"); pick("take", "handleSmallLeather.ogg"); pick("drop", "handleSmallLeather2.ogg"); pick("bag", "cloth2.ogg", "cloth4.ogg")
pick("equip", "beltHandle2.ogg", "beltHandle1.ogg"); pick("knife", "knifeSlice.ogg", "drawKnife2.ogg"); pick("page", "bookFlip1.ogg"); pick("book_open", "bookOpen.ogg", "bookFlip3.ogg"); pick("book_close", "bookClose.ogg")
pick("door_open", "doorOpen_1.ogg", "door_open.ogg"); pick("door_close", "doorClose_1.ogg", "door_close_01.ogg"); pick("chest", "wooded_box_open.ogg"); pick("pot", "metalPot1.ogg", "pot_01.ogg")
for i, c in enumerate(("splash_01.ogg", "splash_05.ogg", "splash_09.ogg")):
    pick(f"splash{i + 1}", c)
pick("bubble", "bubble_01.ogg"); pick("swim", "splash_12.ogg"); pick("eat1", "eat_01.ogg"); pick("eat2", "eat_02.ogg"); pick("drink", "bubble_02.ogg", k=1.2)
pick("shot", "shot_01.ogg", k=0.8); pick("boom", "explosion.ogg", limit=3.5); pick("machine", "machine_01.ogg", limit=6)
pick("hurt1", "hurt_01.ogg"); pick("hurt2", "hurt_03.ogg"); pick("howl", "howl.ogg", limit=4); pick("bark", "barking_01.ogg"); pick("growl", "monster_02.ogg", k=1.1); pick("bear", "roar_01.ogg", limit=3); pick("grunt", "grunt_02.ogg"); pick("snort", "grunt_04.ogg"); pick("squeal", "scream_02.ogg", k=1.2)
pick("npc1", "ooh.ogg"); pick("npc2", "grunt_01.ogg", k=1.15); pick("npc3", "misc_02.ogg")
t = np.arange(int(0.5 * SR)) / SR
save("bow", mixdown([(0, np.sin(2 * np.pi * (150 * t - 60 * t * t)) * np.exp(-t / 0.05)), (0.01, lowpass(noise(0.3), 3800) * env(int(0.3 * SR), 0.03, 0.07) * 0.5)]))
save("swing", lowpass(noise(0.32), 1500) * np.sin(np.pi * np.clip(np.arange(int(0.32 * SR)) / SR / 0.32, 0, 1)) ** 2)
baa = np.sign(np.sin(2 * np.pi * 330 * t + 5 * np.sin(2 * np.pi * 9 * t))) * np.sin(np.pi * np.clip(t / 0.5, 0, 1))
save("sheep", lowpass(baa, 1300))
t = np.arange(int(1.1 * SR)) / SR
save("cow", lowpass(np.sign(np.sin(2 * np.pi * (118 * t + 14 * np.sin(np.pi * t / 1.1)))) * np.sin(np.pi * t / 1.1) ** 0.6, 520))
for i in range(4):  # птицы
    ps = []
    f0 = (2900, 3700, 2300, 4300)[i]
    for j in range((4, 7, 3, 9)[i]):
        d = 0.08 + 0.05 * rng.random()
        tt = np.arange(int(d * SR)) / SR
        ps.append((j * (0.16, 0.10, 0.30, 0.075)[i], np.sin(2 * np.pi * (f0 * tt + rng.uniform(-9000, 9000) * tt * tt)) * np.sin(np.pi * tt / d)))
    save(f"bird{i + 1}", mixdown(ps), peak=0.5)
t = np.arange(int(1.3 * SR)) / SR
save("gull", lowpass(np.sign(np.sin(2 * np.pi * (1050 * t - 260 * t * t))) * (0.5 + 0.5 * np.sin(2 * np.pi * 4.5 * t)) * np.sin(np.pi * t / 1.3), 2400), peak=0.45)
save("chicken", mixdown([(j * 0.13, lowpass(np.sign(np.sin(2 * np.pi * (520 + 260 * (j == 3)) * np.arange(int(0.08 * SR)) / SR)) * env(int(0.08 * SR), 0.01, 0.03), 1900)) for j in range(4)]), peak=0.5)
save("bee", lowpass(np.sign(np.sin(2 * np.pi * 210 * np.arange(SR) / SR + 3 * np.sin(np.arange(SR) / SR * 30))), 900), peak=0.3)
save("ui", np.sin(2 * np.pi * 740 * np.arange(int(0.07 * SR)) / SR) * env(int(0.07 * SR), 0.002, 0.018), peak=0.4)
save("ui_ok", mixdown([(0, 0.7 * pluck(523, 0.5, 0.6)), (0.07, pluck(784, 0.7, 0.6))]), peak=0.5)
save("ui_no", mixdown([(0, pluck(233, 0.3, 0.3)), (0.08, pluck(196, 0.4, 0.3))]), peak=0.5)
save("learn", mixdown([(0, pluck(392, 1.2, 0.6)), (0.12, pluck(494, 1.2, 0.6)), (0.24, pluck(587, 1.2, 0.6)), (0.36, pluck(784, 1.6, 0.6))]), peak=0.6)
save("ignite", mixdown([(0, lowpass(noise(0.9), 900) * env(int(0.9 * SR), 0.12, 0.25)), (0.05, crack * 0.2)]))
save("hiss", (lambda x: x - lowpass(x, 2500))(noise(1.4)) * env(int(1.4 * SR), 0.02, 0.4))
save("spark", (lambda x: x - lowpass(x, 3000))(noise(0.12)) * env(int(0.12 * SR), 0.001, 0.02))
save("rub", lowpass(noise(0.35), 2600) * np.sin(np.pi * np.clip(np.arange(int(0.35 * SR)) / SR / 0.35, 0, 1)), peak=0.5)
save("steam", (lambda x: x - lowpass(x, 1500))(noise(0.5)) * env(int(0.5 * SR), 0.02, 0.12), peak=0.5)
thunder = lowpass(noise(5.5), 170) * (env(int(5.5 * SR), 0.02, 0.5) + 0.6 * np.roll(env(int(5.5 * SR), 0.3, 0.9), int(0.9 * SR))) * 4 + lowpass(noise(5.5), 1600) * env(int(5.5 * SR), 0.005, 0.12)
save("thunder", thunder)
# Петли
fire = lowpass(noise(7), 420) * (0.7 + 0.3 * np.interp(np.arange(7 * SR), np.linspace(0, 7 * SR, 40), rng.random(40))) * 1.6
for _ in range(95):
    i = int(rng.uniform(0, 6.8) * SR)
    c = lowpass(noise(0.03), 7000) * env(int(0.03 * SR), 0.0004, 0.004) * rng.uniform(0.5, 3.2)
    fire[i:i + len(c)] += c
save("loop_fire", loop(fire))
engine = np.zeros(4 * SR)
for j in range(40):
    p = lowpass(noise(0.1), 260) * env(int(0.1 * SR), 0.004, 0.025) * (3 if j % 2 else 2.2)
    engine[j * SR // 10:j * SR // 10 + len(p)] += p
save("loop_engine", engine)
save("loop_wind", loop(load("wind%20woosh%20loop_0.ogg"))[: 24 * SR], q=2)
save("loop_storm", loop(load("winter-wind_0.mp3")[: 32 * SR]), q=2)
save("loop_crickets", loop(load("crickets_1.mp3")[: 20 * SR]), q=2, peak=0.5)
save("loop_forest", loop(load("Forest_Ambience_0.mp3")[: 45 * SR], 2), q=2, peak=0.7)
rain = sorted(glob.glob(f"{SRC}/x_Rain*/**/*.ogg", recursive=True))
save("loop_rain", loop(load(os.path.basename(rain[0]))[: 24 * SR]), q=2)
save("loop_river", loop(load("loop_water_02.ogg")), q=2)
wave = lowpass(noise(20), 1100) * (0.25 + 0.75 * np.maximum(0, np.sin(np.arange(20 * SR) / SR * 2 * np.pi / 5)) ** 2)
save("loop_sea", loop(wave), q=2)
# Музыка: щипковые и мягкие подложки
save("music_day", song(3, 146.8, [0, 2, 4, 7, 9, 12, 14, 16], [(0, 4, 7), (9, 12, 16), (5, 9, 12), (7, 11, 14)], 32, 0.62), q=3, peak=0.7)
save("music_calm", song(8, 130.8, [0, 2, 3, 7, 10, 12, 14, 15], [(0, 3, 7), (8, 12, 15), (3, 7, 10), (10, 14, 17)], 28, 0.78), q=3, peak=0.7)
save("music_night", song(14, 110.0, [0, 3, 5, 7, 10, 12, 15], [(0, 7, 10), (5, 8, 12), (0, 3, 7), (7, 10, 14)], 24, 0.92), q=3, peak=0.6)
save("music_sea", song(21, 164.8, [0, 2, 4, 5, 7, 9, 12, 14], [(0, 4, 7), (5, 9, 12), (0, 4, 7), (7, 11, 14)], 32, 0.55), q=3, peak=0.7)
print(len(os.listdir(DST)), "файлов")
# Боцманская дудка: ровный тон, подъём с трелью, спад.
wt = np.arange(int(1.9 * SR)) / SR
wf = 2050 + 900 * np.clip((wt - 0.55) / 0.12, 0, 1) - 900 * np.clip((wt - 1.45) / 0.35, 0, 1) + 110 * np.sin(2 * np.pi * 17 * wt) * ((wt > 0.68) & (wt < 1.4))
wp = 2 * np.pi * np.cumsum(wf) / SR
wa = np.clip(wt / 0.04, 0, 1) * np.clip((1.9 - wt) / 0.2, 0, 1) * (1 - 0.8 * np.exp(-((wt - 0.52) / 0.03) ** 2))
save("whistle", (np.sin(wp) + 0.18 * np.sin(2 * wp) + 0.05 * lowpass(noise(1.9), 5000)[: len(wt)]) * wa, peak=0.5)
