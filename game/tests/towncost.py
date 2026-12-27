#!/usr/bin/env python3
"""Разбор прогона towncost p: сколько мкс на кадр стоит каждая функция. towncost.py <журнал> [сколько строк]"""

import re
import sys
from pathlib import Path

HEAD = re.compile(r"ПРОФИЛЬ (.+?): кадров (\d+), шагов (\d+), главный поток (\d+) мс, из них за рабочих (\d+) мс")


def main() -> None:
    text = Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace")
    most = int(sys.argv[2]) if len(sys.argv) > 2 else 45
    for part in text.split("ПРОФИЛЬ ")[1:]:
        head = HEAD.match("ПРОФИЛЬ " + part)
        if head is None:
            continue
        frames = max(1, int(head[2]))
        body = part.split("ACCUMULATED", 1)[-1].split("КОНЕЦ ПРОФИЛЯ")[0]
        rows = re.findall(r"^\d+:(\S.*)\n\s+total: ([\d.e-]+)/.*?self: ([\d.e-]+)/.*?tcalls: (\d+)", body, re.M)
        rows = [(re.sub(r"^res://src/|\.gd(?=::)", "", n), float(t) * 1e6 / frames, float(s) * 1e6 / frames, int(c) / frames) for n, t, s, c in rows]
        print(f"\n== {head[1]}: кадров {frames}, шагов {head[3]}; главный поток {int(head[4]) * 1000 / frames:.0f} мкс на кадр, скрипты {sum(r[2] for r in rows):.0f}")
        for title, key in (("вместе с тем, что внутри", 1), ("сами по себе", 2)):
            print(f"-- {title}, мкс на кадр")
            for r in sorted(rows, key=lambda r: -r[key])[:most]:
                print(f"{r[key]:8.0f}  {r[3]:8.1f} раз  {r[0]}")


main()
