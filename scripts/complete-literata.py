#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["fonttools", "skia-pathops", "pillow", "numpy"]
# ///
"""Literata ONT : la Literata, réglée pour la translittération de l'ONT.

    ./scripts/complete-literata.py      réécrit app/Resources/Fonts/LiterataONT-*.ttf

## Pourquoi

Gloire, le 1er janvier 2027, sur images :

- ʾ et ʿ étaient minuscules, au milieu d'un blanc de 500 unités : le mot se
  lisait en deux morceaux. Ils sont agrandis et serrés ;
- « sh » et « ts » rendent UNE lettre hébraïque, שׁ et צ : une ligature les soude ;
- une consonne redoublée peut se noter par une barre, comme une voyelle longue.
  Sur « sh » et « ts », la barre couvre les deux lettres.

## Ce que le texte écrit

    consonne simple      lettre + U+0304            m̄
    « sh », « ts »       lettre + U+035E + lettre   s͞h, t͞s

Le texte garde ses lettres : la ligature n'est qu'un dessin.

## Deux précautions

- « ts » se soude toujours dans l'italique, qui ne sert qu'aux mots hébreux. Dans
  les coupes droites, qui servent aussi à des titres français (« Géants »), il
  faut demander le trait `ss01`.
- « tsh » vaut ts + h (Yitshār), sauf après ə, où c'est t + sh
  (Bélətshaʾtstsař) : compté sur tout le texte hébreu, 42 emplois contre 10.

La Literata est sous OFL sans nom réservé : la version modifiée prend tout de
même un nom à elle.
"""

import math
from pathlib import Path

import numpy as np
import pathops
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.ttLib.removeOverlaps import removeOverlaps
from fontTools.ttLib.tables import otTables
from PIL import Image, ImageDraw, ImageFont

FONTS = Path(__file__).resolve().parent.parent / "app" / "Resources" / "Fonts"
STYLES = ("Regular", "Italic", "SemiBold")
FAMILY = "Literata ONT"
ADDITIONS = "Half rings, sh/ts ligatures and macron anchors 2027, Gloire Bikouta."

MACRON, DOUBLE_MACRON, SCHWA = 0x0304, 0x035E, 0x0259
HALF_RING_SCALE, HALF_RING_TOP, HALF_RING_SIDE = 1.38, 790, 38
# Comme le « o » et le « e » de « œ », les deux lettres partagent un trait :
# les courbes de la première entrent dans la seconde.
FOOT = 75  # hauteur de l'empattement de pied
HEAD_OF_H = 625  # le « h » : où commence son empattement de tête
STEM_SHARE = 0.35  # « sh » : part de la tige du « h » que le « s » recouvre
CURVE_JOIN = 34  # « ts » : recouvrement du « t » et du « s », en unités
LIGATURES = (("s", "h"), ("t", "s"), ("S", "h"), ("T", "s"), ("S", "H"), ("T", "S"))
DOUBLED = (("s", "h"), ("t", "s"))


def left_serifs(shape: "Shape", x: int, head: int | None) -> pathops.Path:
    """Ce qui dépasse à gauche de la tige : la première lettre le remplace.

    Le pied toujours ; la tête, à partir de la hauteur `head`, devant une
    majuscule, où les deux sommets se cognent. Le bord suit la pente de la tige."""
    path = pathops.Path()
    pen = path.getPen()
    bands = [(-60, FOOT, FOOT + 30, FOOT + 180)]
    if head:
        bands.append((head, 900, head - 130, head - 30))
    for low, high, from_y, to_y in bands:
        slope = (shape.left_edge(to_y) - shape.left_edge(from_y)) / (to_y - from_y)
        edge = lambda y: x + shape.left_edge(from_y) + slope * (y - from_y)
        pen.moveTo((edge(low) - 300, low))
        pen.lineTo((edge(high) - 300, high))
        pen.lineTo((edge(high), high))
        pen.lineTo((edge(low), low))
        pen.closePath()
    return path


class Shape:
    """Les bords d'une lettre, mesurés ligne par ligne sur son dessin."""

    SIZE, ORIGIN, BASELINE = 1000, 400, 1200

    def __init__(self, path: Path, letter: str):
        image = Image.new("L", (1900, 1700), 0)
        font = ImageFont.truetype(str(path), self.SIZE)
        ImageDraw.Draw(image).text((self.ORIGIN, self.BASELINE), letter, 255, font=font, anchor="ls")
        self.ink = np.array(image) > 127

    def rows(self):
        for row in np.flatnonzero(self.ink.any(axis=1)):
            columns = np.flatnonzero(self.ink[row])
            yield self.BASELINE - row, columns[0] - self.ORIGIN, columns[-1] - self.ORIGIN

    def left_edge(self, y: int) -> int:
        return int(np.flatnonzero(self.ink[self.BASELINE - y])[0]) - self.ORIGIN

    def centre_near_top(self) -> tuple[float, int]:
        rows = list(self.rows())
        top = max(y for y, _, _ in rows)
        band = [(left, right) for y, left, right in rows if y > top - 60]
        return (min(l for l, _ in band) + max(r for _, r in band)) / 2, top


def joining_offset(first: Shape, second: Shape, overlap: float, above: int = -50, below: int = 2000) -> int:
    right = {y: r for y, _, r in first.rows() if above < y < below}
    left = {y: l for y, l, _ in second.rows() if above < y < below}
    return round(max(right[y] - left[y] for y in right.keys() & left.keys()) - overlap)


def first_stem(shape: Shape) -> tuple[int, int]:
    """Les deux bords de la tige de gauche, lus au-dessus de l'arche du « h »."""
    row = shape.ink[shape.BASELINE - 600]
    left = int(np.flatnonzero(row)[0])
    width = int(np.flatnonzero(~row[left:])[0])
    return left - shape.ORIGIN, left - shape.ORIGIN + width


def macron_attachment(font: TTFont, mark: str):
    for lookup in font["GPOS"].table.LookupList.Lookup:
        for subtable in lookup.SubTable:
            subtable = getattr(subtable, "ExtSubTable", subtable)
            if subtable.LookupType == 4 and mark in subtable.MarkCoverage.glyphs:
                index = subtable.MarkCoverage.glyphs.index(mark)
                return subtable, subtable.MarkArray.MarkRecord[index].Class
    raise ValueError("aucune ancre pour la barre")


def set_base_anchor(font, subtable, mark_class, glyph, x, y):
    anchor = otTables.Anchor()
    anchor.Format, anchor.XCoordinate, anchor.YCoordinate = 1, round(x), round(y)
    glyphs, array = subtable.BaseCoverage.glyphs, subtable.BaseArray
    if glyph not in glyphs:
        record = otTables.BaseRecord()
        record.BaseAnchor = [None] * subtable.ClassCount
        position = sum(font.getGlyphID(g) < font.getGlyphID(glyph) for g in glyphs)
        glyphs.insert(position, glyph)
        array.BaseRecord.insert(position, record)
        array.BaseCount = len(glyphs)
    array.BaseRecord[glyphs.index(glyph)].BaseAnchor[mark_class] = anchor


def shift_nested_lookups(node, offset: int) -> None:
    """Une règle contextuelle appelle une autre substitution par son rang."""
    if isinstance(node, otTables.SubstLookupRecord):
        node.LookupListIndex += offset
    for path in node.iterSubTables():
        shift_nested_lookups(path.value, offset)


def append_substitutions(font: TTFont, features: str) -> None:
    """Ajoute des substitutions à la fin de la GSUB, sans toucher aux siennes."""
    scratch = TTFont()
    scratch.setGlyphOrder(font.getGlyphOrder())
    addOpenTypeFeaturesFromString(scratch, features, tables=["GSUB"])
    added, table = scratch["GSUB"].table, font["GSUB"].table
    offset = len(table.LookupList.Lookup)
    for lookup in added.LookupList.Lookup:
        for path in lookup.iterSubTables():
            shift_nested_lookups(path.value, offset)
        table.LookupList.Lookup.append(lookup)
    table.LookupList.LookupCount = len(table.LookupList.Lookup)

    new = {r.FeatureTag: [i + offset for i in r.Feature.LookupListIndex] for r in added.FeatureList.FeatureRecord}
    for record in table.FeatureList.FeatureRecord:
        if record.FeatureTag in new:
            record.Feature.LookupListIndex += new[record.FeatureTag]
            record.Feature.LookupCount = len(record.Feature.LookupListIndex)
    missing = new.keys() - {r.FeatureTag for r in table.FeatureList.FeatureRecord}
    if missing:
        raise ValueError(f"traits absents de la GSUB d'origine : {missing}")


def complete(style: str) -> None:
    source, target = FONTS / f"Literata-{style}.ttf", FONTS / f"LiterataONT-{style}.ttf"
    font = TTFont(source)
    for tag in ("vhea", "vmtx"):
        if tag in font:
            del font[tag]
    glyf, hmtx, best = font["glyf"], font["hmtx"], font.getBestCmap()
    slant = math.tan(math.radians(-font["post"].italicAngle))
    shapes = {c: Shape(source, c) for c in "bdhklnpqstSTBHMPQY"}

    # ʾ ʿ : plus grands, et sans le blanc qui coupait le mot.
    for codepoint in (0x02BE, 0x02BF):
        name = best[codepoint]
        ring = glyf[name]
        ring.recalcBounds(glyf)
        left, top = ring.xMin, ring.yMax
        for i, (x, y) in enumerate(ring.coordinates):
            ring.coordinates[i] = (
                round((x - left) * HALF_RING_SCALE + HALF_RING_SIDE),
                round((y - top) * HALF_RING_SCALE + HALF_RING_TOP),
            )
        ring.recalcBounds(glyf)
        hmtx[name] = (ring.xMax + HALF_RING_SIDE, ring.xMin)

    # La barre : posée au-dessus de chaque consonne que l'hébreu redouble.
    macron = best[MACRON]
    attachment, mark_class = macron_attachment(font, macron)

    def anchor_of(letter: str):
        index = attachment.BaseCoverage.glyphs.index(best[ord(letter)])
        anchor = attachment.BaseArray.BaseRecord[index].BaseAnchor[mark_class]
        return anchor.XCoordinate, anchor.YCoordinate

    l_x, l_y = anchor_of("l")
    l_centre, l_top = shapes["l"].centre_near_top()
    for letter in "bdt":
        centre, top = shapes[letter].centre_near_top()
        set_base_anchor(font, attachment, mark_class, best[ord(letter)], centre + l_x - l_centre, top + l_y - l_top)
    n_x, n_y = anchor_of("n")
    y_x, y_y = anchor_of("Y")
    for model, (model_x, model_y), letters in (("n", (n_x, n_y), "pq"), ("Y", (y_x, y_y), "BMPQ")):
        def middle(letter):
            rows = [(l, r) for y, l, r in shapes[letter].rows() if 100 < y < 450]
            return (min(l for l, _ in rows) + max(r for _, r in rows)) / 2
        for letter in letters:
            set_base_anchor(font, attachment, mark_class, best[ord(letter)], model_x + middle(letter) - middle(model), model_y)

    # Les ligatures, et la longue barre.
    bar = glyf[macron]
    bar.recalcBounds(glyf)
    mark_index = attachment.MarkCoverage.glyphs.index(macron)
    bar_rise = bar.yMin - attachment.MarkArray.MarkRecord[mark_index].MarkAnchor.YCoordinate
    thickness = bar.yMax - bar.yMin
    glyph_set = font.getGlyphSet()
    added = {}

    def draw(first: str, second: str, doubled: bool):
        if second in "hH":
            left, right = first_stem(shapes[second])
            head = {("S", "h"): HEAD_OF_H, ("S", "H"): font["OS/2"].sCapHeight - FOOT}.get((first, second))
            overlap = (right - left) * STEM_SHARE
            offset = joining_offset(shapes[first], shapes[second], overlap, FOOT, head or 2000)
        else:
            left = None
            offset = joining_offset(shapes[first], shapes[second], CURVE_JOIN)
        pen = TTGlyphPen(None)
        outlines = pathops.Path()
        for letter, x in ((first, 0), (second, offset)):
            outline = pathops.Path()
            glyph_set[best[ord(letter)]].draw(TransformPen(outline.getPen(glyphSet=glyph_set), (1, 0, 0, 1, x, 0)))
            if letter in "hH":
                serifs = left_serifs(shapes[letter], offset, head)
                outline = pathops.op(outline, serifs, pathops.PathOp.DIFFERENCE)
            outlines = pathops.op(outlines, outline, pathops.PathOp.UNION)
        outlines.draw(pen)
        if doubled:
            top = max(shapes[first].centre_near_top()[1], shapes[second].centre_near_top()[1])
            bottom = top + l_y - l_top + bar_rise
            span = lambda letter: [(l, r) for y, l, r in shapes[letter].rows() if 0 < y < 480]
            start = min(l for l, _ in span(first)) + 15
            end = offset + max(r for _, r in span(second)) - 15
            lean = lambda y: round(slant * (y - 240))
            low, high = lean(bottom), lean(bottom + thickness)
            pen.moveTo((start + low, bottom))
            pen.lineTo((start + high, bottom + thickness))
            pen.lineTo((end + high, bottom + thickness))
            pen.lineTo((end + low, bottom))
            pen.closePath()
        return pen.glyph(), hmtx[best[ord(second)]][0] + offset

    for first, second in LIGATURES:
        added[f"{first}_{second}"] = draw(first, second, doubled=False)
    for first, second in DOUBLED:
        added[f"{first}_{second}.long"] = draw(first, second, doubled=True)
    added["uni035E"] = (TTGlyphPen(None).glyph(), 0)

    font.setGlyphOrder(font.getGlyphOrder() + list(added))
    for name, (glyph, advance) in added.items():
        glyf[name] = glyph
        glyph.recalcBounds(glyf)
        hmtx[name] = (advance, getattr(glyph, "xMin", 0) or 0)
        if name != "uni035E":
            font["GDEF"].table.GlyphClassDef.classDefs[name] = 2
    for table in font["cmap"].tables:
        if table.isUnicode():
            table.cmap[DOUBLE_MACRON] = "uni035E"
    removeOverlaps(font, [n for n in added if n != "uni035E"])

    plain_ts = f"sub {best[ord('t')]} {best[ord('s')]} by t_s; sub {best[ord('T')]} {best[ord('s')]} by T_s; sub {best[ord('T')]} {best[ord('S')]} by T_S;"
    features = f"""
        lookup SH {{ sub s h by s_h; }} SH;
        lookup AFTER_SCHWA {{ sub {best[SCHWA]} t s' lookup SH h'; }} AFTER_SCHWA;
        lookup TS {{ {plain_ts} }} TS;
        lookup LONG {{ sub s uni035E h by s_h.long; sub t uni035E s by t_s.long; }} LONG;
        lookup SH_ALL {{ sub s h by s_h; sub S h by S_h; sub S H by S_H; }} SH_ALL;
        feature liga {{ lookup AFTER_SCHWA; {"lookup TS;" if style == "Italic" else ""} lookup LONG; lookup SH_ALL; }} liga;
        {"" if style == "Italic" else "feature ss01 { lookup AFTER_SCHWA; lookup TS; lookup SH_ALL; } ss01;"}
    """
    append_substitutions(font, features)

    for record in font["name"].names:
        text = record.toUnicode()
        if record.nameID == 0:
            record.string = f"{text} {ADDITIONS}"
        elif record.nameID == 6:
            record.string = text.replace("Literata", FAMILY.replace(" ", ""))
        elif record.nameID in (1, 3, 4, 16):
            record.string = text.replace("Literata", FAMILY)
    font.save(target)
    print(f"✓ {target.name}")


if __name__ == "__main__":
    for style in STYLES:
        complete(style)
