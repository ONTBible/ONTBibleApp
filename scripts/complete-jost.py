#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["fonttools"]
# ///
"""Jost ONT : la Jost, complétée des signes que les noms ONT écrivent.

    ./scripts/complete-jost.py          réécrit app/Resources/Fonts/JostONT-SemiBold.ttf

## Pourquoi

Jost 3.710 ne dessine ni ə Ə, ni ʾ ʿ, ni ḥ Ḥ ṣ. iOS les empruntait à une autre
fonte, d'une autre graisse et d'un autre espacement : sur les cartes de Récents,
« Bə-řéʾshīth » se lisait en deux écritures (Gloire, 23/12/26). Quarante-trois
géométriques mesurées : celles qui ont le caractère de la Jost n'ont pas ʾ ʿ,
celles qui ont tous les signes n'ont pas son caractère. Gloire a choisi, sur
spécimen, de compléter la Jost elle-même.

## Comment

Chaque signe est construit avec les formes de la Jost, pas dessiné à côté :

- ə est un e tourné, ce qui est la définition du schwa ; Ə, le même à la
  hauteur de capitale ;
- ḥ Ḥ ṣ composent la lettre et le point de la Jost, centré dessous ;
- ʾ ʿ sont des demi-anneaux à l'épaisseur du trait vertical de « l ».

La Jost est sous OFL sans nom réservé : la version modifiée prend tout de même
un nom à elle, pour qu'on ne la confonde jamais avec l'originale.
"""

import math
from pathlib import Path

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.ttLib.tables._g_l_y_f import Glyph, GlyphComponent

FONTS = Path(__file__).resolve().parent.parent / "app" / "Resources" / "Fonts"
SOURCE = FONTS / "Jost-SemiBold.ttf"
TARGET = FONTS / "JostONT-SemiBold.ttf"
FAMILY = "Jost ONT"
ADDITIONS = "Additional glyphs (schwa, half rings, dot below) 2026, Gloire Bikouta."


def main() -> None:
    font = TTFont(SOURCE)
    glyf, hmtx = font["glyf"], font["hmtx"]
    glyph_set = font.getGlyphSet()
    best = font.getBestCmap()
    order = font.getGlyphOrder()

    def bounds(name: str):
        pen = BoundsPen(glyph_set)
        glyph_set[name].draw(pen)
        return pen.bounds

    def add(name: str, glyph, advance: int, lsb: int, codepoint: int) -> None:
        order.append(name)
        font.setGlyphOrder(order)
        glyf[name] = glyph
        hmtx[name] = (advance, lsb)
        for table in font["cmap"].tables:
            if table.isUnicode():
                table.cmap[codepoint] = name

    def transformed(base: str, matrix):
        pen = TTGlyphPen(glyph_set)
        glyph_set[base].draw(TransformPen(pen, matrix))
        glyph = pen.glyph()
        glyph.recalcBounds(glyf)
        return glyph

    # ə Ə : le e tourné de 180° autour de son centre.
    e = best[ord("e")]
    ex0, ey0, ex1, ey1 = bounds(e)
    cx, cy = (ex0 + ex1) / 2, (ey0 + ey1) / 2
    schwa = transformed(e, (-1, 0, 0, -1, 2 * cx, 2 * cy))
    add("schwa", schwa, hmtx[e][0], schwa.xMin, 0x0259)
    cap = bounds(best[ord("H")])[3]
    scale = cap / (ey1 - ey0)
    capital = transformed(e, (-scale, 0, 0, -scale, 2 * cx * scale, cap + ey0 * scale))
    add("Schwa", capital, round(hmtx[e][0] * scale), capital.xMin, 0x018F)

    # ḥ Ḥ ṣ : la lettre et le point de la Jost, centré dessous.
    dot = best[ord(".")]
    dx0, dy0, dx1, dy1 = bounds(dot)
    for letter, name, codepoint in (("h", "hdotbelow", 0x1E25), ("H", "Hdotbelow", 0x1E24), ("s", "sdotbelow", 0x1E63)):
        base = best[ord(letter)]
        bx0, _, bx1, _ = bounds(base)
        glyph = Glyph()
        glyph.numberOfContours = -1
        letter_part, dot_part = GlyphComponent(), GlyphComponent()
        letter_part.glyphName, letter_part.x, letter_part.y, letter_part.flags = base, 0, 0, 0
        dot_part.glyphName = dot
        dot_part.x = round((bx0 + bx1) / 2 - (dx1 - dx0) / 2 - dx0)
        dot_part.y = round(-(dy1 - dy0) * 1.6 - dy0)
        dot_part.flags = 0
        glyph.components = [letter_part, dot_part]
        glyph.recalcBounds(glyf)
        add(name, glyph, hmtx[base][0], hmtx[base][1], codepoint)

    # ʾ ʿ : des demi-anneaux, à l'épaisseur du trait vertical de « l ».
    lx0, _, lx1, ascender = bounds(best[ord("l")])
    stroke = lx1 - lx0
    x_height = bounds(best[ord("x")])[3]
    outer = (ascender - x_height) * 0.42
    inner = outer - stroke * 0.82
    centre_y = ascender - outer
    margin = stroke * 0.55
    steps = 24
    for name, codepoint, opens_left in (("uni02BE", 0x02BE, True), ("uni02BF", 0x02BF, False)):
        side = 1 if opens_left else -1
        centre_x = margin + (0 if opens_left else outer)

        def arc(radius: float, reverse: bool):
            indices = range(steps, -1, -1) if reverse else range(steps + 1)
            return [
                (centre_x + side * radius * math.sin(math.pi * i / steps), centre_y + radius * math.cos(math.pi * i / steps))
                for i in indices
            ]

        points = arc(outer, False) + arc(inner, True)
        if not opens_left:
            points.reverse()
        pen = TTGlyphPen(None)
        pen.moveTo(tuple(map(round, points[0])))
        for point in points[1:]:
            pen.lineTo(tuple(map(round, point)))
        pen.closePath()
        glyph = pen.glyph()
        glyph.recalcBounds(glyf)
        add(name, glyph, round(outer + 2 * margin), glyph.xMin, codepoint)

    font["maxp"].numGlyphs = len(order)
    for record in font["name"].names:
        text = record.toUnicode()
        if record.nameID == 0:
            record.string = f"{text} {ADDITIONS}"
        elif record.nameID == 6:
            record.string = text.replace("Jost", FAMILY.replace(" ", ""))
        elif record.nameID in (1, 3, 4, 16):
            record.string = text.replace("Jost*", FAMILY).replace("Jost", FAMILY)
    font.save(TARGET)
    print(f"✓ {TARGET.name}")


if __name__ == "__main__":
    main()
