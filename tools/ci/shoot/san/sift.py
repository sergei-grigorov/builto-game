#!/usr/bin/env python3
"""Отчёты о гонках из журнала: только те, где хоть в одном следе есть игра, без повторов. sift.py <журнал>"""
import collections
import re
import sys

OURS = re.compile(r"GDScript|libbuilto|builto::")
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
blocks = re.findall(r"WARNING: ThreadSanitizer: .*?(?=\n={18}|\Z)", text, re.S)
seen = collections.OrderedDict()
count = collections.Counter()
kept = 0
for b in blocks:
    parts = re.split(r"\n\s*\n", b)
    # Следы самих обращений; где заведён поток или взят замок, к делу не относится.
    stacks = [p for p in parts if re.search(r"^\s*(?:WARNING.*\n\s*)?(?:Previous |Atomic |Write|Read|atomic )", p, re.M)][:2]
    if not any(OURS.search(s) for s in stacks):
        continue
    kept += 1
    key = tuple(sorted(" < ".join(re.findall(r"#\d+ (\S+)", s)[:4]) for s in stacks))
    count[key] += 1
    seen.setdefault(key, b)
print(f"всего отчётов {len(blocks)}, с игрой {kept}, разных {len(seen)}")
for key, n in count.most_common():
    print(f"\n######## {n} раз\n{seen[key]}")
