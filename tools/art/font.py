#!/usr/bin/env python3
"""Пиксельный шрифт игры: Monocraft (OFL) с буквами разной ширины, под своим именем, как требует лицензия.

  font.py <папка с распакованными пакетами> <game/assets/fonts> <game/lang>

В папке: monocraft и cjk-zh, cjk-ja, cjk-ko (@fontsource/fusion-pixel-12px-proportional-sc, -jp, -kr).
"""

import pathlib
import shutil
import sys

from fontTools import subset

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


def cjk(src, dst, name, text):
    """Иероглифы перевода: только те, что встречаются в игре, иначе шрифт весит мегабайты."""
    f = TTFont(next(pathlib.Path(src, "files").glob("*.woff2")))
    f.flavor = None
    o = subset.Options()
    o.layout_features = []
    o.name_IDs = ["*"]
    o.notdef_outline = True
    s = subset.Subsetter(o)
    s.populate(unicodes={ord(c) for c in text if ord(c) > 0x2000})
    s.subset(f)
    for r in f["name"].names:
        if r.nameID in (1, 16):
            r.string = name
        elif r.nameID in (3, 4):
            r.string = f"{name} Regular"
        elif r.nameID == 6:
            r.string = name.replace(" ", "")
    f.save(dst)


root, out, lang = sys.argv[1], sys.argv[2], pathlib.Path(sys.argv[3])
src = f"{root}/monocraft"
for weight, style in ((400, "Regular"), (700, "Bold")):
    convert(f"{src}/files/monocraft-latin-{weight}-normal.woff2", f"{out}/BuiltoPixel-{style}.ttf", "Builto Pixel", style)
shutil.copy(f"{src}/LICENSE", f"{out}/BuiltoPixel-OFL.txt")
for code in ("zh", "ja", "ko"):
    # Названия языков в списке видны при любом языке.
    cjk(f"{root}/cjk-{code}", f"{out}/BuiltoCJK-{code}.ttf", f"Builto CJK {code}", (lang / f"{code}.txt").read_text() + "中文日本語한국어")
shutil.copy(f"{root}/cjk-zh/LICENSE", f"{out}/BuiltoCJK-OFL.txt")
