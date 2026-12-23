#!/usr/bin/env python3
"""Собирает все модели игры в двоичный пакет для import_models.gd.

  build.py <папка с файлами MakeHuman> <папка вывода>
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
from lib import write

src, out = sys.argv[1].rstrip("/") + "/", sys.argv[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(out, exist_ok=True)
human.DIR = src
man = human.Body(["t1.target", "t2.target"])
woman = human.Body(["f1.target", "f2.target"])
m = {**flora.build(), **items.build(), **animals.build()}
for name, side, pose in (("arm_r_grip", "R", human.FIST), ("arm_r_rest", "R", human.REST), ("arm_r_open", "R", human.OPEN), ("arm_l_grip", "L", human.FIST), ("arm_l_rest", "L", human.REST), ("arm_l_open", "L", human.OPEN)):
    m[name] = human.player_arm(man, side, pose)
write(f"{out}/models.bin", m)
people = [human.person(man, False, 0.11), human.person(woman, True, 0.11), human.person(man, False, 0.03), human.person(woman, True, 0.03)]
human.write_people(f"{out}/people.bin", people)
json.dump({"animals": animals.META, "rig": human.RIG, "parent": human.PARENT}, open(f"{out}/meta.json", "w"))
print(len(m), "моделей,", sum(len(x.arrays()[4]) for x in m.values()), "треугольников; люди", [len(p[4]) for p in people], "руки", len(m["arm_r_grip"].arrays()[4]))
