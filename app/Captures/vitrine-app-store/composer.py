#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow"]
# ///
#
# La composition emploie Pillow, que le python du système ne porte pas.
"""L'en-tete de la fiche App Store, et l'image des resultats de recherche.

## Le mot choisi, et pourquoi pas un autre

J'avais d'abord pris `bereshit` avec « dans un commencement ». **C'etait une
faute** : la fiche de l'ONT dit que c'est la lecture ABSOLUE, et que « l'ONT
rend la seconde » — la construite, « quand ʾElohim commenca a orchestrer ».
J'aurais mis sur la vitrine une lecture que la traduction decline.

`kavod` tient en trois lignes ce que l'app fait, et la glose est de l'auteur :

    « Ce que l'hebreu mesure avec ce mot, ce n'est pas une brillance :
      c'est le poids d'une realite dans l'ordre du monde. »

## Les tailles, verifiees chez Apple le 3 decembre 2026

    universelle   5244 x 2950   16:9   sert les DEUX emplacements
    en-tete       3840 x 1646   21:9   taille EXACTE
    recherche     3:2, de 1920x1280 a 3840x2560

Aucune transparence acceptee.

## La zone sure

L'universelle 16:9 est **recadree en 21:9** pour l'en-tete : une bande
disparait en haut et en bas. On la calcule, on ne l'estime pas.
"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HEB = "/Users/gloiiire_/ONTBible/ONTBibleTranslation-carte/utilities/Frank_Ruhl_Libre/static/FrankRuhlLibre-ExtraBold.ttf"
LIT = "/Users/gloiiire_/ONTBible/ONTBibleApp-mac/app/Resources/Fonts"

NUIT = (0x0B, 0x04, 0x06)
VIN = (0x18, 0x09, 0x0D)
OR = (0xCD, 0xBD, 0x83)
OR_PROFOND = (0xA5, 0x87, 0x4F)
CRAIE = (0xEC, 0xE6, 0xDC)
SOURDINE = (0x9A, 0x8C, 0x76)


def fond(l, h):
    """Une nuit qui respire, sans aucun bord visible.

    La premiere version dessinait une ellipse pleine : son contour se voyait
    nettement, ce qui faisait une tache et non un halo. Ici la lueur est
    **floutee** d'un rayon proportionnel a l'image, donc elle n'a plus de bord.
    """
    im = Image.new("RGB", (l, h), NUIT)
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = abs(y / h - 0.5) * 2
        d.line([(0, y), (l, y)], fill=tuple(
            int(VIN[i] + (NUIT[i] - VIN[i]) * t) for i in range(3)))
    lueur = Image.new("L", (l, h), 0)
    ImageDraw.Draw(lueur).ellipse([l * .26, h * .14, l * .74, h * .86], fill=70)
    lueur = lueur.filter(ImageFilter.GaussianBlur(radius=int(h * .11)))
    return Image.composite(Image.new("RGB", (l, h), (0x3A, 0x1C, 0x26)), im, lueur)


def composer(l, h, chemin, e=1.0, mot="כָּבוֹד", tra="kavod",
             glo="le poids d\u2019une r\u00e9alit\u00e9 dans l\u2019ordre du monde"):
    """Une mise en page qui tient a TOUS les rapports.

    La version d'avant posait la signature a `h - marge * .55`, et `marge`
    vaut zero quand l'image est deja en 21:9 : « LA BIBLE ONT » sortait du
    cadre. On mesure donc chaque bloc, et on place par rapport aux BORDS.
    """
    im = fond(l, h)
    d = ImageDraw.Draw(im)
    cx = l // 2

    f_heb = ImageFont.truetype(HEB, int(h * .26 * e))
    f_tra = ImageFont.truetype(f"{LIT}/Literata-SemiBold.ttf", int(h * .066 * e))
    f_glo = ImageFont.truetype(f"{LIT}/Literata-Italic.ttf", int(h * .048 * e))
    f_sig = ImageFont.truetype(f"{LIT}/Literata-Regular.ttf", int(h * .030 * e))

    # **On MESURE le mot hebreu au lieu de l'estimer.** Ses voyelles descendent
    # sous la ligne de base — le qamats du kaf, ici — et c'est ce depassement
    # qui touchait la translittération.
    bb = d.textbbox((0, 0), mot, font=f_heb, anchor="lt", direction="rtl")
    h_heb = bb[3] - bb[1]

    # Le bloc entier, compose puis centre : hebreu + ecart + translitteration
    # + ecart + glose. La signature se pose depuis le BAS, jamais depuis une
    # marge calculee.
    ecart1, ecart2 = h * .085, h * .070
    h_tra = d.textbbox((0, 0), tra, font=f_tra, anchor="lt")[3]
    h_glo = d.textbbox((0, 0), "x", font=f_glo, anchor="lt")[3]
    total = h_heb + ecart1 + h_tra + ecart2 + h_glo
    y = (h - total) / 2 - h * .035        # legerement haut : la signature occupe le bas

    d.text((cx, y), mot, font=f_heb, fill=OR, anchor="mt", direction="rtl")
    y += h_heb + ecart1
    d.text((cx, y), tra, font=f_tra, fill=CRAIE, anchor="mt")
    y += h_tra + ecart2
    d.text((cx, y), glo,
           font=f_glo, fill=SOURDINE, anchor="mt")

    # **La zone sure, CALCULEE.** Apple recadre l'universelle 16:9 en 21:9 pour
    # l'en-tete, et en 3:2 pour la recherche. Une signature posee au bas de
    # l'image tombe donc hors du premier recadrage : sur 5244 x 2950, le 21:9
    # ne garde que la bande 351 -> 2599, et `h - h*.075` vaut 2729.
    #
    # On prend l'INTERSECTION des deux recadrages, et on y pose tout.
    bas_21_9 = h / 2 + (l / 21 * 9) / 2
    bas_sur = min(h - h * .055, bas_21_9 - h * .030)
    d.text((cx, bas_sur), "LA BIBLE ONT", font=f_sig, fill=OR_PROFOND, anchor="mb")
    im.save(chemin, "PNG")


if __name__ == "__main__":
    b = "/private/tmp/claude-501/-Users-gloiiire--ONTBible/873ffa69-d826-44a9-85d1-c6a77994c3a5/scratchpad/vitrine"
    # **`olam` s'ecrit SANS demi-anneau.** La fiche du lexique le dit : « le mot
    # commence par un ayin, que la graphie ONT ne note pas en position initiale
    # (§2.9) ». Le fichier s'appelle `ʿolam.md`, mais son titre est « olam ».
    variantes = {
        "kavod": ("כָּבוֹד", "kavod", "le poids d\u2019une r\u00e9alit\u00e9 dans l\u2019ordre du monde"),
        "olam-a": ("עוֹלָם", "olam", "ce qui \u00e9chappe \u00e0 un regard"),
        "olam-b": ("עוֹלָם", "olam", "ni le monde, ni l\u2019\u00e9ternit\u00e9"),
    }
    for nom, (m, tr, g) in variantes.items():
        composer(3840, 1646, f"{b}/apercu-{nom}.png", e=1.20, mot=m, tra=tr, glo=g)
    print("  ✓ trois aperçus composés")
