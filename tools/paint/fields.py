#!/usr/bin/env python3
"""Сколько полей каждая краска везёт от вершины к точке и дорого ли она стоит.

Видеочип Adreno 619 принимает 28 полей, 15 из них занимает сам движок. Лишнее поле - и драйвер отказывается от краски, движок молча рисует
запасной, и на экране чернота: так край луга простоял чёрным с 2.280.769 по 2.282.919. Поэтому больше двенадцати нельзя.

    python3 tools/paint/fields.py            - проверить: поля и записанную цену (tools/paint/cost.json)
    python3 tools/paint/fields.py --list     - показать все

Цену считает открытый компилятор Adreno на машине разработчика (tools/paint/README.md), здесь сверяют только, что её пересчитали после
правки и что она не выше предела.
"""
import hashlib
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SHADERS = os.path.join(HERE, "../../game/shaders")
MOST = 12
COST = os.path.join(HERE, "cost.json")


def flat(name, defs, seen=None):
    """Текст краски, как его увидит компилятор: вставки развёрнуты, условия решены."""
    out = []
    keep = [True]
    for line in open(os.path.join(SHADERS, name), encoding="utf-8"):
        t = line.strip()
        if m := re.match(r"#ifdef\s+(\w+)", t):
            keep.append(keep[-1] and m[1] in defs)
            continue
        if m := re.match(r"#ifndef\s+(\w+)", t):
            keep.append(keep[-1] and m[1] not in defs)
            continue
        if m := re.match(r"#if\s+(.*)", t):
            if "CURRENT_RENDERER" in t:  # рисуем только на Vulkan
                keep.append(keep[-1] and "!=" in t)
                continue
            e = re.sub(r"defined\((\w+)\)", lambda q: str(q[1] in defs), m[1]).replace("&&", " and ").replace("||", " or ").replace("!", " not ")
            if not re.fullmatch(r"[\sA-Za-z()]*", e):
                sys.exit(f"{name}: не умею разобрать «{t}»")
            keep.append(keep[-1] and bool(eval(e, {"__builtins__": {}}, {"True": True, "False": False})))
            continue
        if t.startswith("#else"):
            was = keep.pop()
            keep.append(keep[-1] and not was)
            continue
        if t.startswith("#endif"):
            keep.pop()
            continue
        if not keep[-1]:
            continue
        if m := re.match(r"#define\s+(\w+)", t):
            defs.add(m[1])
        if m := re.match(r'#include\s+"([^"]+)"', t):
            out.append(flat(m[1], defs))
            continue
        out.append(line)
    return "".join(out)


def fields(code):
    """Каждое поле занимает место целиком, сколько бы чисел в нём ни было, а массив - по месту на число."""
    n = 0
    for m in re.finditer(r"^\s*varying\s+([^;]+);", re.sub(r"//[^\n]*", "", code), re.M):
        for one in m[1].split(","):
            a = re.search(r"\[(\d+)\]", one)
            n += int(a[1]) if a else 1
        if "mat4" in m[1]:
            n += 3
        elif "mat3" in m[1]:
            n += 2
    return n


def main():
    cost = json.load(open(COST, encoding="utf-8")) if os.path.exists(COST) else {"most": {}, "paints": {}}
    bad = 0
    for f in sorted(os.listdir(SHADERS)):
        if not f.endswith(".gdshader"):
            continue
        code = flat(f, set())
        n = fields(code)
        name = f[:-9]
        key = hashlib.sha256(code.encode()).hexdigest()[:16]
        q = cost["paints"].get(name)
        if "--list" in sys.argv:
            print(f"{name:24s} полей {n:2d}" + (f", вершина {q['v']}, точка {q['p']}" if q else ""))
        if n > MOST:
            bad += 1
            print(f"КРАСКА {name}: полей {n}, а видеочип телефона берёт {MOST}: вместо неё на экране будет чернота")
        if q and q["key"] != key:
            bad += 1
            print(f"КРАСКА {name}: правлена, а цену не пересчитали (tools/paint/README.md)")
        elif q and (q["p"] > q["most_p"] or q["v"] > q["most_v"]):
            bad += 1
            print(f"КРАСКА {name}: дороже предела - вершина {q['v']} из {q['most_v']}, точка {q['p']} из {q['most_p']}")
    print(f"краски: плохих {bad}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
