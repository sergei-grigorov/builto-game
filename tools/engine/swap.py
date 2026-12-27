#!/usr/bin/env python3
"""Шаблон выпуска с нашей библиотекой движка: всё прочее, и Java тоже, остаётся официальным. swap.py <шаблон> <библиотека> <куда>"""

import sys
import zipfile
from pathlib import Path

NAME = "lib/arm64-v8a/libgodot_android.so"


def main() -> None:
    was, lib, to = sys.argv[1:]
    data = Path(lib).read_bytes()
    with zipfile.ZipFile(was) as old, zipfile.ZipFile(to, "w") as new:
        size = old.getinfo(NAME).file_size
        for q in old.infolist():
            if q.filename.startswith("lib/") and not q.filename.startswith("lib/arm64-v8a/"):
                continue  # для других процессоров не собираем
            new.writestr(q, data if q.filename == NAME else old.read(q), q.compress_type)
    off = 100 * (len(data) - size) / size
    print(f"библиотека движка: официальная {size}, наша {len(data)}, разница {off:+.2f}%")
    if abs(off) > 3:
        sys.exit("размер разошёлся больше чем на 3%: ключи сборки не те")


main()
