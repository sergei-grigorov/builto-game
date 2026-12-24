#!/usr/bin/env python3
"""Пиксельный шрифт игры: Monocraft (OFL) с буквами разной ширины, под своим именем, как требует лицензия.

  font.py <распакованный пакет @fontsource/monocraft> <game/assets/fonts>
"""

import shutil
import sys

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont


def convert(src, dst, name, style):
    f = TTFont(src)
    f.flavor = None
    glyphs, cmap, metrics = f.getGlyphSet(), f.getBestCmap(), f["hmtx"]
    px = metrics[cmap[ord("a")]][0] / 6
    new = {}
    for g in f.getGlyphOrder():
        b = BoundsPen(glyphs)
        glyphs[g].draw(b)
        a = metrics[g][0]
        if a == 0 or b.bounds is None:
            new[g] = (None, int(px * 3.5) if a else 0)
            continue
        x0, _, x1, _ = b.bounds
        pen = TTGlyphPen(None)
        glyphs[g].draw(TransformPen(pen, (1, 0, 0, 1, -x0 + px * 0.5, 0)))
        new[g] = (pen.glyph(), int(round(x1 - x0 + px)))
    for g, (shape, a) in new.items():
        if shape is not None:
            f["glyf"][g] = shape
        metrics[g] = (a, int(px * 0.5) if shape is not None else 0)
    # Цифры одной ширины: часы не прыгают.
    digits = [cmap[ord(c)] for c in "0123456789"]
    wide = max(metrics[g][0] for g in digits)
    for g in digits:
        a, left = metrics[g]
        d = (wide - a) // 2
        if d:
            f["glyf"][g].coordinates.translate((d, 0))
            f["glyf"][g].recalcBounds(f["glyf"])
        metrics[g] = (wide, left + d)
    for t in ("GSUB", "GPOS", "GDEF", "DSIG", "kern"):
        if t in f:
            del f[t]
    f["post"].isFixedPitch = 0
    f["OS/2"].panose.bProportion = 0
    for r in f["name"].names:
        if r.nameID in (1, 16):
            r.string = name
        elif r.nameID == 4:
            r.string = f"{name} {style}"
        elif r.nameID == 6:
            r.string = f"{name.replace(' ', '')}-{style}"
    f.save(dst)


src, out = sys.argv[1], sys.argv[2]
for weight, style in ((400, "Regular"), (700, "Bold")):
    convert(f"{src}/files/monocraft-latin-{weight}-normal.woff2", f"{out}/BuiltoPixel-{style}.ttf", "Builto Pixel", style)
shutil.copy(f"{src}/LICENSE", f"{out}/BuiltoPixel-OFL.txt")
