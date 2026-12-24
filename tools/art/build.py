#!/usr/bin/env python3
"""Собирает все модели игры в двоичный пакет для import_models.gd.

  build.py <папка вывода>
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animals
import bpy
import flora
import human
import items
import sea
from lib import write
from rig import BEAST, BEAST_PARENT, write_rigs

out = sys.argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(out, exist_ok=True)
m = {**flora.build(), **items.build(), **animals.build(), **sea.build(), **human.arms()}
write(f"{out}/models.bin", m)
r = {**human.rigs(), **animals.rigs()}
write_rigs(f"{out}/rigs.bin", r)
json.dump({"animals": animals.META, "rig": human.RIG, "parent": human.PARENT, "trunks": flora.TRUNKS, "beast": BEAST, "beast_parent": BEAST_PARENT}, open(f"{out}/meta.json", "w"))
print(len(m), "моделей,", sum(len(x.arrays()[4]) for x in m.values()), "треугольников;", len(r), "тел с костями,", sum(len(q[4]) for q in r.values()))
