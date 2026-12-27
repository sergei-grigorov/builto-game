#!/usr/bin/env python3
"""Собирает все модели игры в двоичный пакет для import_models.gd.

  build.py <папка вывода>          всё
  build.py <папка вывода> rigs     только люди и звери: остальное остаётся от прошлой сборки
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animals
import bpy
import dress
import fish
import flora
import human
import items
import lamps
import sea
import ship
from lib import write
from rig import BEAST, BEAST_PARENT, write_rigs

out = sys.argv[1]


def safe(fn, path, data):
    """Файл появляется целиком или не появляется: прерванная сборка не портит прошлую."""
    fn(path + ".part", data)
    os.replace(path + ".part", path)


only = sys.argv[2] if len(sys.argv) > 2 else ""
bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(out, exist_ok=True)
if only == "rigs":
    r = {**human.rigs(), **{"w_" + k: q for k, q in dress.rigs().items()}, **animals.rigs()}
    safe(write_rigs, f"{out}/rigs.bin", r)
    meta = json.load(open(f"{out}/meta.json"))
    meta |= {"animals": animals.META, "rig": human.RIG, "parent": human.PARENT, "beast": BEAST, "beast_parent": BEAST_PARENT}
    json.dump(meta, open(f"{out}/meta.json", "w"))
    print(len(r), "тел с костями,", sum(len(q[4]) for q in r.values()), "треугольников")
    sys.exit()
things = items.build()
m = {**flora.build(), **things, **lamps.build(things), **ship.build(), **animals.build(), **fish.build(), **sea.build(), **human.arms()}
safe(write, f"{out}/models.bin", m)
if only == "models":
    meta = json.load(open(f"{out}/meta.json")) | {"trunks": flora.TRUNKS}
    json.dump(meta, open(f"{out}/meta.json", "w"))
    print(len(m), "моделей,", sum(len(x.arrays()[4]) for x in m.values()), "треугольников")
    sys.exit()
r = {**human.rigs(), **{"w_" + k: q for k, q in dress.rigs().items()}, **animals.rigs()}
safe(write_rigs, f"{out}/rigs.bin", r)
json.dump({"animals": animals.META, "rig": human.RIG, "parent": human.PARENT, "trunks": flora.TRUNKS, "beast": BEAST, "beast_parent": BEAST_PARENT}, open(f"{out}/meta.json", "w"))
print(len(m), "моделей,", sum(len(x.arrays()[4]) for x in m.values()), "треугольников;", len(r), "тел с костями,", sum(len(q[4]) for q in r.values()))
