#!/usr/bin/env python3
"""Собирает звуки игры из живых записей: шаги, удары, звери, вода, огонь и речь. Все записи - CC0.

  build.py <папка со скачанными записями> <куда положить ogg>

Что скачать - sources.txt (сами записи в репозитории не лежат), что из чего вырезать - cuts.txt. Синтезируются только
музыка, звуки интерфейса, боцманская дудка и паровая машина. Авторы записей - docs/credits.md.
"""
import glob
import os
import subprocess
import sys

import numpy as np
from scipy.signal import butter, istft, sosfilt, sosfiltfilt, stft

HERE = os.path.dirname(os.path.abspath(__file__))
SR = 32000
LOUD = -16.0  # громкость самой громкой десятой доли секунды: по ней все звуки сведены друг с другом
# Чему быть тише или громче остальных, дБ.
LEVEL = {"step_": -3, "drip": -4, "boom": 4, "shot": 3, "thunder": 4, "treefall": 3, "collapse": 3, "rumble": 3, "cloth": -3, "page": -4, "take": -3, "drop": -3, "bag": -3, "equip": -4, "bird": -1, "snore": -3, "sigh": -3, "ui": 0, "wings": -3}
rng = np.random.default_rng(7)
SRC, DST = sys.argv[1], sys.argv[2]
FILES = [p.replace(os.sep, "/") for p in glob.glob(f"{SRC}/**/*", recursive=True) if os.path.isfile(p)]
_cache = {}


def load(name):
    """Запись по номеру или по концу пути: в разных наборах имена бывают одинаковые."""
    if name not in _cache:
        tail = "/" + (name + ".wav" if name.isdigit() else name)
        hits = sorted(p for p in FILES if p.endswith(tail))
        if not hits:
            sys.exit(f"нет записи {name}")
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", hits[0], "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
        _cache[name] = np.frombuffer(raw, np.float32).astype(float)
    return _cache[name]


def encode(name, x, q):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", str(q), f"{DST}/{name}.ogg"], input=np.asarray(x, np.float32).tobytes(), check=True)


def save(name, x, q=3, peak=0.85):
    encode(name, x / (np.abs(x).max() + 1e-6) * peak, q)


def loudness(x):
    y = sosfilt(butter(2, 150, "high", fs=SR, output="sos"), x)
    n = int(0.1 * SR)
    c = np.cumsum(np.r_[0, y * y])
    return 10 * np.log10((np.max(c[n:] - c[:-n]) if len(y) > n else c[-1]) / n + 1e-9)


def even(name, x, q=3):
    """Свести по громкости; острые пики мягко прижать, а не обрезать."""
    x = x * 10 ** ((LOUD + next((v for k, v in LEVEL.items() if name.startswith(k)), 0) - loudness(x)) / 20)
    a = np.abs(x)
    x = np.where(a > 0.6, np.sign(x) * (0.6 + 0.35 * np.tanh((a - 0.6) / 0.35)), x)
    encode(name, x, q)


def lowpass(x, hz):
    a = np.exp(-2 * np.pi * hz / SR)
    from scipy.signal import lfilter
    return lfilter([1 - a], [1, -a], x)


def cutoff(x, lo, hi):
    if lo:
        x = sosfiltfilt(butter(2, lo, "high", fs=SR, output="sos"), x) if len(x) > 60 else x
    if hi:
        x = sosfiltfilt(butter(2, hi, "low", fs=SR, output="sos"), x) if len(x) > 60 else x
    return x


_hiss = {}


def clean(name, a, b, db):
    """Ровный шум записи (ветер, микрофон, улица) - тише на db: его образец берём там, где тише всего."""
    x = load(name)
    if db <= 0 or len(x) < SR:
        return x[a:b].copy()
    if name not in _hiss:
        _, _, Z = stft(x, SR, nperseg=1024, noverlap=768)
        e = (np.abs(Z) ** 2).mean(0)
        _hiss[name] = np.sqrt((np.abs(Z[:, e <= np.percentile(e, 10)]) ** 2).mean(1, keepdims=True))
    p, q = max(0, a - 2048), min(len(x), b + 2048)
    _, _, Z = stft(x[p:q], SR, nperseg=1024, noverlap=768)
    m = np.abs(Z)
    g = np.clip(1 - (1.6 * _hiss[name] / (m + 1e-9)) ** 2, 0, 1) ** 0.5
    g = (g + np.roll(g, 1, 1) + np.roll(g, -1, 1) + np.roll(g, 1, 0) + np.roll(g, -1, 0)) / 5  # иначе булькает
    _, y = istft(Z * np.maximum(g, 10 ** (-db / 20)), SR, nperseg=1024, noverlap=768)
    y = np.pad(y, (0, max(0, b - p - len(y))))
    return y[a - p:b - p]


def pitch(x, k):
    return x if k == 1 else np.interp(np.arange(0, len(x) - 1, k), np.arange(len(x)), x)


def snip(row):
    """Кусок записи по строке таблицы."""
    _, src, a, b, k, lo, hi, db, _, fade, back, nr = row
    x = load(src)
    i, j = int(float(a) * SR), min(len(x), int(float(b) * SR))
    y = pitch(cutoff(clean(src, i, j, float(nr)), float(lo), float(hi)), float(k))
    if back == "1":
        y = y[::-1].copy()  # толпа задом наперёд: гул тот же, а слов не разобрать
    return y * 10 ** (float(db) / 20), int(float(fade) * SR)


def soften(y, fade):
    n, m = min(len(y), 96), min(len(y), max(fade, 64))
    y[:n] *= np.linspace(0, 1, n)
    y[-m:] *= np.linspace(1, 0, m) ** 1.5
    return y


def env(n, a, d):
    t = np.arange(n) / SR
    return np.minimum(t / max(a, 1e-4), 1) * np.exp(-np.maximum(t - a, 0) / d)


def noise(sec):
    return rng.normal(0, 1, int(sec * SR))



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


def ring(x, fade):
    """Петля: конец плавно переходит в начало."""
    n = min(fade, len(x) // 3)
    t = np.linspace(0, 1, n)
    return np.concatenate([x[:n] * np.sqrt(t) + x[-n:] * np.sqrt(1 - t), x[n:-n]])


# --- речь


def syllables(x):
    """Разбить запись голоса на слоги: режем там, где голос тише всего между гласными."""
    e = np.sqrt(np.convolve(cutoff(x, 250, 3500) ** 2, np.ones(int(0.02 * SR)) / int(0.02 * SR), "same"))[:: SR // 200]
    top = np.percentile(e, 95)
    peaks = []
    for i in range(1, len(e) - 1):
        if e[i] >= e[i - 1] and e[i] > e[i + 1] and e[i] > 0.16 * top:
            if peaks and i - peaks[-1] < 18:
                if e[i] > e[peaks[-1]]:
                    peaks[-1] = i
            elif peaks and e[peaks[-1]:i].min() > 0.72 * min(e[i], e[peaks[-1]]):
                if e[i] > e[peaks[-1]]:
                    peaks[-1] = i
            else:
                peaks.append(i)
    out = []
    for n, p in enumerate(peaks):
        a = peaks[n - 1] + int(np.argmin(e[peaks[n - 1]:p])) if n else max(0, p - 24)
        b = p + int(np.argmin(e[p:peaks[n + 1]])) if n + 1 < len(peaks) else min(len(e) - 1, p + 40)
        while a < p and e[a] < 0.05 * top:
            a += 1
        while b > p and e[b] < 0.05 * top:
            b -= 1
        a, b = max(a, p - 26), min(b, p + 30)  # слог не длиннее четверти секунды с небольшим
        if b - a >= 14:
            y = x[a * SR // 200:b * SR // 200].copy()
            out.append(y / (np.sqrt((y * y).mean()) + 1e-6) * 0.12)
    return out


def phrase(bag, r, words, tune):
    """Тарабарщина: слоги одного голоса вперемешку, по словам, с мелодией речи. Слов в ней нет, а говорят по-человечески."""
    total = sum(words)
    out, last, i = np.zeros(int(0.02 * SR)), [], 0
    for w, count in enumerate(words):
        for k in range(count):
            free = [q for q in range(len(bag)) if q not in last and q - 1 not in last[-1:]] or list(range(len(bag)))
            q = int(r.choice(free))
            last = (last + [q])[-7:]
            t = i / max(1, total - 1)
            y = pitch(bag[q], (1.05 - 0.12 * t if tune == "say" else 0.97 + 0.20 * max(0.0, t - 0.55) / 0.45) * r.uniform(0.965, 1.035))
            n = min(len(y) // 3, int(0.016 * SR))
            y = y * r.uniform(0.75, 1.0) * (1.15 if k == 0 else 1.0)
            y[:n] *= np.linspace(0, 1, n)
            y[-n:] *= np.linspace(1, 0, n)
            if k == 0 and w:
                out = np.concatenate([out, np.zeros(int(r.uniform(0.02, 0.07) * SR))])
                out = np.concatenate([out, y])
            else:
                m = min(n, len(out))
                out = np.concatenate([out[:-m], out[-m:] + y[:m], y[m:]]) if m else y
            i += 1
    return np.concatenate([out, np.zeros(int(0.03 * SR))])


SPEECH = {"hi": ("say", 3, (2, 3)), "talk": ("say", 5, (6, 10)), "ask": ("ask", 3, (4, 7)), "mm": ("say", 2, (1, 2))}  # лад, сколько, слогов


def speak(who, bag, seed):
    r = np.random.default_rng(seed)
    for kind, (tune, count, (lo, hi)) in SPEECH.items():
        for n in range(count):
            left, words = int(r.integers(lo, hi + 1)), []
            while left > 0:
                words.append(int(min(left, r.integers(1, 4))))
                left -= words[-1]
            even(f"say_{who}_{kind}{n + 1}", phrase(bag, r, words, tune))


# --- сборка

os.makedirs(DST, exist_ok=True)
for p in glob.glob(f"{DST}/*.ogg"):
    os.remove(p)
table = {}
for line in open(f"{HERE}/cuts.txt", encoding="utf-8"):
    if line.strip() and line[0] != "#":
        row = line.rstrip("\n").split("\t")
        table.setdefault(row[0], []).append(row)
for num, (name, rows) in enumerate(table.items()):
    if name.startswith("voice_"):
        bag = [s for r in rows for s in syllables(snip(r)[0])]
        speak(name[6:], bag, 100 + num)
        print(name, len(bag), "слогов")
    elif name.startswith("loop_"):
        parts = [ring(*snip(r)) for r in rows]
        n = max(map(len, parts))
        x = np.zeros(n)
        for y, r in zip(parts, rows):
            f = SR // 2
            tile = np.concatenate([y] * (n // len(y) + 2))[: n + f]
            x += ring(tile, f)[:n] if len(y) != n else y
        even(name, x, 2)
    else:
        even(name, mixdown([(float(r[8]), soften(*snip(r))) for r in rows]))

# --- что живьём не записано: интерфейс, паровая машина, дудка, музыка

t = np.arange(int(0.5 * SR)) / SR


def tone(freq, sec, parts, decay, attack=0.002):
    """Звонкая пластинка: у каждой доли своя высота, громкость и своё затухание."""
    q = np.arange(int(sec * SR)) / SR
    return sum(v * np.sin(2 * np.pi * freq * k * q) * np.exp(-q / (decay * d)) for k, v, d in parts) * np.minimum(1, q / attack)


def glide(f0, f1, sec, decay):
    """Капля или пузырь: тон быстро едет от f0 к f1."""
    q = np.arange(int(sec * SR)) / SR
    f = f0 + (f1 - f0) * (1 - np.exp(-q * 40))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-q / decay) * np.minimum(1, q / 0.0015)


WOOD = [(1, 1.0, 1.0), (2.76, 0.35, 0.45), (5.4, 0.12, 0.25)]  # деревянный брусок: гулко и коротко
STRING = [(k, 1 / k**1.15, 1 / k**0.7) for k in range(1, 9)]  # нейлоновая струна укулеле
PAN = [(1, 1.0, 1.0), (2.0, 0.55, 0.7), (3.0, 0.22, 0.4), (4.07, 0.10, 0.25)]  # стальной барабан

# Кнопка: пальцем щёлкнули по гулкой дощечке, а под ней булькнуло. Три записи, чтобы подряд не звучали одинаково.
for i, (f, up) in enumerate([(620, 1.5), (700, 1.35), (560, 1.65)], 1):
    save(f"ui{i}", mixdown([(0, tone(f, 0.16, WOOD, 0.030)), (0.004, 0.55 * glide(f * 0.62, f * up, 0.09, 0.022)), (0, 0.10 * noise(0.006))]), peak=0.5)

# Знак студии: пробка, волна по песку, укулеле, стальной барабан, а под конец лёд в стакане.
wave = noise(3.4)
q = np.arange(len(wave)) / SR
wave = lowpass(wave, 1500) * (np.exp(-((q - 0.75) / 0.42) ** 2) + 0.55 * np.exp(-((q - 2.25) / 0.6) ** 2))
strum = [(0.42 + 0.028 * i, 0.34 * tone(f, 1.4, STRING, 0.34)) for i, f in enumerate([392.0, 523.3, 659.3, 880.0])]
strum += [(1.32 + 0.022 * i, 0.32 * tone(f, 1.7, STRING, 0.42)) for i, f in enumerate([392.0, 523.3, 659.3, 784.0])]
tune = [(0.74, 659.3, 0.7), (0.92, 784.0, 0.75), (1.10, 880.0, 0.75), (1.32, 1046.5, 1.0), (1.68, 784.0, 0.5), (1.86, 1046.5, 0.8)]
save(
    "studio",
    mixdown(
        [(0, 0.10 * wave / np.abs(wave).max() * 4), (0.10, 0.9 * glide(210, 640, 0.16, 0.035)), (0.10, 0.25 * noise(0.012))]
        + strum
        + [(o, 0.42 * v * tone(f, 1.3, PAN, 0.32, 0.004)) for o, f, v in tune]
        + [(0.42, 0.55 * tone(130.8, 0.9, [(1, 1, 1), (2, 0.25, 0.6)], 0.30, 0.006)), (1.32, 0.60 * tone(130.8, 1.3, [(1, 1, 1), (2, 0.25, 0.6)], 0.40, 0.006))]
        + [(2.32 + o, v * tone(f, 0.5, [(1, 1, 1), (2.6, 0.5, 0.6), (4.3, 0.25, 0.4)], 0.09)) for o, f, v in [(0, 2350, 0.10), (0.07, 2790, 0.08), (0.17, 2100, 0.06)]]
    ),
    q=5,
    peak=0.75,
)
t = np.arange(int(0.5 * SR)) / SR
save("ui_ok", mixdown([(0, 0.7 * pluck(523, 0.5, 0.6)), (0.07, pluck(784, 0.7, 0.6))]), peak=0.5)
save("ui_no", mixdown([(0, pluck(233, 0.3, 0.3)), (0.08, pluck(196, 0.4, 0.3))]), peak=0.5)
save("learn", mixdown([(0, pluck(392, 1.2, 0.6)), (0.12, pluck(494, 1.2, 0.6)), (0.24, pluck(587, 1.2, 0.6)), (0.36, pluck(784, 1.6, 0.6))]), peak=0.6)
engine = np.zeros(4 * SR)
for j in range(40):
    p = lowpass(noise(0.1), 260) * env(int(0.1 * SR), 0.004, 0.025) * (3 if j % 2 else 2.2)
    engine[j * SR // 10:j * SR // 10 + len(p)] += p
save("loop_engine", engine)
# Музыка: щипковые и мягкие подложки
save("music_day", song(3, 146.8, [0, 2, 4, 7, 9, 12, 14, 16], [(0, 4, 7), (9, 12, 16), (5, 9, 12), (7, 11, 14)], 32, 0.62), q=3, peak=0.7)
save("music_calm", song(8, 130.8, [0, 2, 3, 7, 10, 12, 14, 15], [(0, 3, 7), (8, 12, 15), (3, 7, 10), (10, 14, 17)], 28, 0.78), q=3, peak=0.7)
save("music_night", song(14, 110.0, [0, 3, 5, 7, 10, 12, 15], [(0, 7, 10), (5, 8, 12), (0, 3, 7), (7, 10, 14)], 24, 0.92), q=3, peak=0.6)
save("music_sea", song(21, 164.8, [0, 2, 4, 5, 7, 9, 12, 14], [(0, 4, 7), (5, 9, 12), (0, 4, 7), (7, 11, 14)], 32, 0.55), q=3, peak=0.7)
# Боцманская дудка: ровный тон, подъём с трелью, спад.
wt = np.arange(int(1.9 * SR)) / SR
wf = 2050 + 900 * np.clip((wt - 0.55) / 0.12, 0, 1) - 900 * np.clip((wt - 1.45) / 0.35, 0, 1) + 110 * np.sin(2 * np.pi * 17 * wt) * ((wt > 0.68) & (wt < 1.4))
wp = 2 * np.pi * np.cumsum(wf) / SR
wa = np.clip(wt / 0.04, 0, 1) * np.clip((1.9 - wt) / 0.2, 0, 1) * (1 - 0.8 * np.exp(-((wt - 0.52) / 0.03) ** 2))
save("whistle", (np.sin(wp) + 0.18 * np.sin(2 * wp) + 0.05 * lowpass(noise(1.9), 5000)[: len(wt)]) * wa, peak=0.5)
print(len(glob.glob(f"{DST}/*.ogg")), "звуков,", sum(map(os.path.getsize, glob.glob(f"{DST}/*.ogg"))) // 1024, "КБ")
