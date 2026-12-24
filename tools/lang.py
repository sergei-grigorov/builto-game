#!/usr/bin/env python3
"""Надписи игры и их переводы.

  lang.py update   дописать в game/lang/ru.txt новые надписи из кода, в переводы - пустые строки под них
  lang.py check    проверить: всё ли из кода есть в ru.txt, равны ли файлы по длине, целы ли подстановки

В ru.txt по одной надписи на строку, как в коде, с \\n вместо перевода строки. Перевод стоит на той же строке
файла языка. Строки не удаляем и не переставляем, пустая строка - перевода пока нет.
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent / "game"
TEXT = re.compile(r'"((?:[^"\\]|\\.)*)"')
RUS = re.compile("[а-яё]", re.I)
HOLE = re.compile(r"%[-+.\d]*[sdf%]")


def used():
    """Русские надписи кода по порядку, с именами инструментов, которые складываются из частей."""
    out = {}
    for f in sorted((ROOT / "src").rglob("*.gd")):
        if f.name == "lang.gd":
            continue
        for line in f.read_text().split("\n"):
            if "Lang.like(r, w)" in line:
                continue  # начала фраз, а не надписи
            for m in TEXT.finditer(line):
                if "#" in TEXT.sub('""', line[: m.start()]):
                    break
                if RUS.search(m[1]) and not re.search(r"(Lang\.like\([^\"]*|_tool\(.*)$", line[: m.start()]):
                    out[m[1]] = 1
    items = (ROOT / "src/defs/items.gd").read_text()
    metals = re.findall(r'"(\w+)": \{"n": "([А-Я][а-я]+)", "power"', items)
    tools = re.findall(r'_tool\("(\w+)", "([^"]*)", "([^"]*)"', items)
    for _, n in metals:
        out.pop(n, None)
    out.pop("ый серп", None)
    for kind, stem, end in tools:
        for metal, n in metals:
            if kind == "sickle":
                out[f"{n}ый серп"] = 1
            elif not (kind == "saw" and metal == "stone"):
                out[f"{n}{end} {stem}"] = 1
    return list(out)


def read(p):
    return p.read_text().split("\n")[:-1]


base = ROOT / "lang/ru.txt"
have = read(base) if base.exists() else []
need = [s for s in used() if s not in set(have)]
others = sorted(p for p in (ROOT / "lang").glob("*.txt") if p != base)
if sys.argv[1:] == ["update"]:
    base.write_text("\n".join(have + need) + "\n")
    for p in others:
        t = read(p)
        p.write_text("\n".join(t + [""] * (len(have) + len(need) - len(t))) + "\n")
    print("добавлено", len(need), "всего", len(have) + len(need))
else:
    bad = [f"нет в ru.txt: {s}" for s in need]
    for p in others:
        t = read(p)
        if len(t) != len(have):
            bad.append(f"{p.name}: строк {len(t)}, а нужно {len(have)}")
        for i, (r, x) in enumerate(zip(have, t), 1):
            if x and HOLE.findall(r) != HOLE.findall(x):
                bad.append(f"{p.name}:{i}: подстановки не те: {r} | {x}")
        print(p.stem, "переведено", sum(1 for x in t if x), "из", len(have))
    print("\n".join(bad[:40]))
    sys.exit(bool(bad))
