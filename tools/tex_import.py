#!/usr/bin/env python3
"""Настройки импорта картинок: у шума и облаков нужны уменьшенные копии, интерфейс - как есть.

На плавных переходах сжатие даёт квадраты, поэтому сжимаются только слои земли: их видеочип читает на
каждой точке экрана, и сжатые вчетверо дешевле по памяти.

  tex_import.py <папка игры>
"""

import pathlib
import sys

game = pathlib.Path(sys.argv[1])
for f in sorted((game / "assets").glob("*/*.png")):
    if f.parent.name not in ("tex", "ui"):
        continue
    world = f.parent.name == "tex"
    q = pathlib.Path(str(f) + ".import")
    body = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"\n\n[params]\n\ncompress/mode=0\nmipmaps/generate=%s\nprocess/fix_alpha_border=true\ndetect_3d/compress_to=0\n' % (f.relative_to(game).as_posix(), "true" if world else "false")
    if f.stem == "ground":
        body = '[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\nsource_file="res://%s"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/channel_pack=0\nmipmaps/generate=true\nslices/horizontal=1\nslices/vertical=18\n' % f.relative_to(game).as_posix()
    q.write_text(body, encoding="utf-8")
    print(q.name, end=" ")
print()
