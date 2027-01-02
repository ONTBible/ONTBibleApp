#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow"]
# ///
#
# Les affiches se composent avec Pillow, que le python du système ne porte pas.
# Déclaré ici, et non supposé : `captures.sh` et `captures-mac.sh` appellent ce
# fichier par son chemin, donc par son shebang.

"""Les captures brutes deviennent des affiches.

    ./scripts/vitrine.py

## Pourquoi une affiche et pas la capture

Une capture d'écran nue rend deux services à personne. Dans la fiche de l'App
Store elle arrive en vignette, où l'interface n'est plus lisible ; et dans un
lien partagé, iMessage la reprend telle quelle et fabrique une carte où rien
ne se voit — c'est le défaut relevé le 19 août 2026 sur le lien de l'app.

Le détail qui décide, et qu'on ne devine pas : Apple **échantillonne la
couleur de fond de la capture n°1** et la sert dans le JSON de la fiche
(`backgroundColor`). iMessage en teinte toute la bulle. Une première capture
sur parchemin donnait donc une carte blafarde. Le fond de nuit ne rend pas
seulement l'affiche lisible, il assombrit la carte entière.

## La disposition

Celle de toutes les fiches qui tiennent : marque, accroche, phrase, appareil
qui déborde par le bas. Les quatre écrans reprennent, mot pour mot, la
description de la fiche — on n'écrit pas une deuxième fois ce qui est déjà
écrit, sinon les deux divergent.

## Ce dont ça dépend

Les polices du dépôt, `app/Resources/Fonts` — pas celles de la machine. Une
affiche qui se compose ici et pas dans la CI n'est pas reproductible.
"""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

from compte_du_corpus import phrase

RACINE = Path(__file__).resolve().parent.parent
POLICES = RACINE / "app/Resources/Fonts"
CAPTURES = RACINE / "app/Captures"
# Hors de `app/Resources`, qui part en bloc dans le binaire : l'app ne lit
# jamais le wordmark, et il n'a rien à faire dans ce que les lecteurs
# téléchargent.
WORDMARK = RACINE / "app/Marque/wordmark.svg"

# La palette, relevée sur `ONTColors.swift`. Le bordeaux et l'or viennent du
# logo ; la nuit est le fond de `ontbible.com`. Aucune teinte inventée ici.
NUIT = (0x18, 0x09, 0x0D)
BORDEAUX = (0x42, 0x1B, 0x26)
OR = (0xCD, 0xBE, 0x83)
ENCRE_VIVE = (0xED, 0xE3, 0xD6)
ENCRE_DOUCE = (0xB3, 0xA5, 0x9B)

def spellings(*lemmas):
    """La graphie de chaque terme, lue dans le glossaire du corpus construit.

    Une graphie recopiée ici vieillit en silence : le vault les change, et
    l'affiche continuait de dire « Elohim ».
    """
    entries = json.loads((RACINE / "app/Resources/data/glossary.json").read_text())["entries"]
    titles = {entry["lemma"]: entry["title"] for entry in entries}
    return ", ".join(titles[lemma] for lemma in lemmas)


# Les cinq écrans, dans l'ordre de `captures.sh`. Les coupures de ligne du
# titre sont écrites à la main : une coupure automatique place le verbe seul
# sur la dernière ligne une fois sur deux.
AFFICHES = [
    (
        ["Trois niveaux,", "jamais confondus."],
        "Ce que l’hébreu dit, ce qu’il portait pour son lecteur, "
        "et le mot original. Chaque niveau s’éteint d’un geste.",
    ),
    (
        ["Les intraduisibles", "restent debout."],
        f"{spellings('ʾelohim', 'neshamah', 'kavod', 'ruaḥ')}. Les rendre coûterait "
        "ce qu’ils portent : chacun a sa fiche.",
    ),
    (
        ["L’hébreu et le grec,", "mot par mot."],
        "Le lexique garde chaque mot dans sa langue, avec sa translittération.",
    ),
    (
        ["Vos passages", "restent ouverts."],
        "Gardez plusieurs chapitres sous la main, chacun à sa place.",
    ),
    (
        ["Un chantier", "ouvert."],
        f"{phrase()}. Le compte est public, et "
        "il est tenu par le corpus lui-même.",
    ),
    (
        ["Le cosmos hébreu", "n’est pas une usine.", "C’est un Temple."],
        "Une restitution française du corpus hébreu, araméen et grec "
        "antique, fondée sur l’ontologie hébraïque fonctionnelle.",
    ),
]

# L'appareil de la sixième affiche, le Temple, est agrandi et coupé par le bas :
# le verset doit se lire en vignette. Il reste entier en largeur — aucun mot
# coupé au bord. Sur iPad, la fiche (2) s'ouvre si bas qu'à la largeur commune
# l'affiche n'en montrait que le haut : tablette réduite pour elle seule.
WIDTH_OVERRIDES = {
    ("iphone-6.9", 6): 0.95,
    ("iphone-duo", 6): 0.59,
    ("ipad-13", 6): 0.95,
    ("ipad-13", 2): 0.60,
}


def police(nom, taille):
    return ImageFont.truetype(str(POLICES / nom), taille)


def marque(largeur_cible):
    """Le wordmark de la marque, rastérisé depuis son SVG.

    ## Pourquoi pas « LA BIBLE ONT » composé en Jost

    Parce que ce n'est pas la marque, c'est une imitation de la marque. Le
    wordmark porte le titre **et** מקרא הקדם, dans un dessin qui ne se
    reconstitue pas en interlettrant une police.

    ## Pourquoi on rastérise à chaque composition

    Le SVG est la seule source. Committer aussi le PNG, c'est deux fichiers
    qui divergeront le jour où le dessin bouge — et personne ne verra la
    divergence, puisque le PNG est celui qui part à l'App Store.

    ## Ce que fait `qlmanage`, et ce qu'il faut réparer derrière

    C'est le seul rastériseur SVG présent sur un Mac sans rien installer, et
    le script est déjà lié à macOS par `simctl`. Il rend en carré, sur un
    **fond blanc opaque** : on reconstruit la transparence depuis la distance
    au blanc, ce qui est exact ici parce que le dessin est un aplat d'or —
    `pixel = blanc·(1−α) + or·α` s'inverse sans perte sur le bleu, la voie où
    l'or s'écarte le plus du blanc.
    """
    with tempfile.TemporaryDirectory() as dossier:
        subprocess.run(
            ["qlmanage", "-t", "-s", "2400", "-o", dossier, str(WORDMARK)],
            capture_output=True,
            check=True,
        )
        rendus = list(Path(dossier).glob("*.png"))
        if not rendus:
            sys.exit(f"qlmanage n'a rien rendu pour {WORDMARK}")
        plat = Image.open(rendus[0]).convert("RGB")

    ecart = 255 - OR[2]
    alpha = plat.split()[2].point(lambda b: min(255, round((255 - b) * 255 / ecart)))
    dessin = Image.new("RGBA", plat.size, OR + (0,))
    dessin.putalpha(alpha)
    dessin = dessin.crop(alpha.getbbox())

    hauteur = round(largeur_cible * dessin.height / dessin.width)
    return dessin.resize((largeur_cible, hauteur), Image.LANCZOS)


def fond(largeur, hauteur):
    """Le dégradé bordeaux → nuit, du haut vers le bas.

    Peint ligne à ligne sur une image d'un pixel de large, puis étiré : un
    dégradé calculé pour chaque pixel de la largeur coûte deux secondes par
    affiche et rend exactement la même chose.
    """
    colonne = Image.new("RGB", (1, hauteur))
    dessin = ImageDraw.Draw(colonne)
    for y in range(hauteur):
        t = y / (hauteur - 1)
        # Une progression au carré : le bordeaux tient le haut, où se pose le
        # texte, et la nuit prend le bas, où l'appareil se détache.
        t = t * t
        dessin.point((0, y), tuple(round(a + (b - a) * t) for a, b in zip(BORDEAUX, NUIT)))
    return colonne.resize((largeur, hauteur), Image.BICUBIC)


def ajuster(dessin, lignes, nom_police, corps_max, largeur_max):
    """Le plus grand corps où la ligne la plus longue tient dans la largeur.

    Écrit ainsi et non réglé une fois pour toutes : « Les intraduisibles » et
    « Un chantier » n'ont pas la même longueur, l'iPhone et l'iPad n'ont pas la
    même largeur, et un corps unique donnait un titre qui touchait les deux
    bords sur la moitié des affiches. Le corps est une conséquence du texte.
    """
    corps = corps_max
    while corps > 8:
        fonte = police(nom_police, corps)
        if max(dessin.textlength(l, font=fonte) for l in lignes) <= largeur_max:
            return fonte, corps
        corps -= 1
    return police(nom_police, corps), corps


def couper(dessin, texte, fonte, largeur_max):
    lignes, courante = [], ""
    for mot in texte.split():
        essai = f"{courante} {mot}".strip()
        if dessin.textlength(essai, font=fonte) <= largeur_max or not courante:
            courante = essai
        else:
            lignes.append(courante)
            courante = mot
    return lignes + [courante]


# Le châssis. L'arête est **dorée** et non grise : c'est le titane désert, une
# finition qui existe, et c'est celle que prend le mockup de YouVersion. Elle
# tombe juste — l'or est déjà la couleur de la marque, et un rail gris aurait
# introduit la seule teinte froide de l'affiche.
CHASSIS = (0x2A, 0x21, 0x24)  # le corps, dans l'ombre
RAIL = OR                     # l'arête qui prend la lumière
LUNETTE = (0x07, 0x07, 0x09)  # le noir entre l'arête et la dalle


def arrondi(taille, rayon, remplissage):
    """Un rectangle arrondi, tracé au quadruple puis réduit.

    Un arrondi tracé à la taille finale sort en escalier, et l'escalier se voit
    sur un fond sombre.
    """
    n = 4
    largeur, hauteur = taille
    masque = Image.new("L", (largeur * n, hauteur * n), 0)
    ImageDraw.Draw(masque).rounded_rectangle(
        (0, 0, largeur * n - 1, hauteur * n - 1), radius=rayon * n, fill=255
    )
    masque = masque.resize(taille, Image.LANCZOS)
    plaque = Image.new("RGBA", taille, remplissage + (0,))
    plaque.putalpha(masque)
    return plaque, masque


# La Dynamic Island, en fractions de la largeur de l'écran. Relevées sur
# l'iPhone 17 Pro Max : 440 × 956 pt d'écran, une pilule de 125 × 37 pt posée à
# 11 pt du bord haut.
ILE = (125 / 440, 37 / 440, 11 / 440)


def appareil(capture, largeur_cible, cadre):
    """La capture montée dans un châssis d'appareil.

    ## Sauf sur le Mac, où l'on ne dessine rien

    `screencapture -l` rend la fenêtre **avec ses coins arrondis en
    transparence** — vérifié, alpha 0 aux quatre angles. Une fenêtre de macOS
    est déjà un objet fini : elle porte sa barre de titre, ses trois pastilles
    et sa forme. Lui ajouter un châssis d'écran serait dessiner un moniteur
    autour d'une fenêtre, ce qu'aucune fiche du Mac App Store ne fait.

    D'où `nu` : on met la capture à l'échelle et rien d'autre. L'ombre, elle,
    reste — c'est elle qui décolle la fenêtre du fond.

    ## Pourquoi ce n'est pas un rectangle arrondi

    Ça l'a été, et l'affiche s'est fait prendre pour un appareil Android. Un
    rectangle nu ne dit pas « iPhone » : ce qui le dit, c'est l'arête de titane
    qui prend la lumière, la lunette noire, les boutons sur la tranche, et la
    Dynamic Island. Aucun de ces quatre éléments n'est dans la capture —
    `simctl` ne rend que la dalle — donc tous se dessinent ici.

    L'écran n'est pas non plus arrondi à même le bord. Il l'a été, et le coin
    mangeait la barre d'état : sur une capture, l'heure touche le bord haut, là
    où un vrai appareil garde une lunette.

    ## Ce qui change d'un appareil à l'autre

    Tout est dans `CADRES`, en fractions de la largeur : l'iPad a une lunette
    plus fine, des coins bien moins arrondis, deux boutons au lieu de quatre,
    et **pas d'île** — la caméra de l'iPad Pro M5 est sur le bord long,
    invisible en portrait.
    """
    if cadre.get("nu"):
        hauteur = round(capture.height * largeur_cible / capture.width)
        return capture.convert("RGBA").resize(
            (largeur_cible, hauteur), Image.LANCZOS
        )

    bordure = max(3, round(largeur_cible * cadre["bordure"]))
    rayon = round(largeur_cible * cadre["rayon"])
    saillie = max(2, round(largeur_cible * 0.007))
    # L'arête est épaisse à dessein. Un filet d'un pixel disparaît dès que
    # l'affiche est vue en vignette, et c'est précisément là qu'elle doit dire
    # « iPhone ».
    trait = max(2, round(largeur_cible * 0.010))

    largeur_ecran = largeur_cible - bordure * 2
    hauteur_ecran = round(largeur_ecran * capture.height / capture.width)
    hauteur_cible = hauteur_ecran + bordure * 2

    vignette = Image.new(
        "RGBA", (largeur_cible + saillie * 2, hauteur_cible + saillie), (0, 0, 0, 0)
    )
    dessin = ImageDraw.Draw(vignette)

    # Les boutons d'abord : ils sortent de la tranche, et le châssis vient
    # ensuite recouvrir la part qui rentre dedans. Les départs et longueurs
    # comptent le long de la tranche — en hauteur sur les côtés, en largeur sur
    # le dessus, où l'iPad porte sa veille.
    for cote, depart, longueur in cadre["boutons"]:
        if cote == "haut":
            a = saillie + round(largeur_cible * depart)
            boite = (a, 0, a + round(largeur_cible * longueur), saillie + bordure)
        else:
            a = saillie + round(hauteur_cible * depart)
            b = a + round(hauteur_cible * longueur)
            if cote == "gauche":
                boite = (0, a, saillie + bordure, b)
            else:
                boite = (saillie + largeur_cible - bordure, a, largeur_cible + saillie * 2 - 1, b)
        dessin.rounded_rectangle(boite, radius=saillie, fill=RAIL)

    corps, _ = arrondi((largeur_cible, hauteur_cible), rayon, CHASSIS)
    ImageDraw.Draw(corps).rounded_rectangle(
        (trait / 2, trait / 2, largeur_cible - trait / 2 - 1, hauteur_cible - trait / 2 - 1),
        radius=rayon,
        outline=RAIL + (255,),
        width=trait,
    )

    # La lunette noire, encastrée entre l'arête et la dalle.
    creux = trait
    noir, masque_noir = arrondi(
        (largeur_cible - creux * 2, hauteur_cible - creux * 2), max(1, rayon - creux), LUNETTE
    )
    corps.paste(noir, (creux, creux), masque_noir)

    ecran = capture.convert("RGB").resize((largeur_ecran, hauteur_ecran), Image.LANCZOS)
    if cadre["ile"]:
        large, haut, marge = (round(largeur_ecran * f) for f in ILE)
        gauche = (largeur_ecran - large) // 2
        pilule, masque_pilule = arrondi((large, haut), haut // 2, (0, 0, 0))
        ecran.paste(pilule.convert("RGB"), (gauche, marge), masque_pilule)
        # L'objectif, un cran plus clair que la pilule. Invisible en vignette,
        # mais l'affiche est aussi regardée en grand dans la fiche.
        oeil = round(haut * 0.42)
        ImageDraw.Draw(ecran).ellipse(
            (
                gauche + large - round(haut * 0.78),
                marge + (haut - oeil) // 2,
                gauche + large - round(haut * 0.78) + oeil,
                marge + (haut + oeil) // 2,
            ),
            fill=(0x1C, 0x1C, 0x22),
        )

    _, masque_ecran = arrondi((largeur_ecran, hauteur_ecran), max(1, rayon - bordure), (0, 0, 0))
    corps.paste(ecran, (bordure, bordure), masque_ecran)

    # L'objectif de l'iPad, posé sur la lunette et non dans l'écran.
    #
    # Sur le bord **long**, donc à droite en portrait : depuis l'iPad Pro M4 la
    # caméra a déménagé pour qu'on soit cadré droit en visio, l'iPad posé en
    # paysage. C'est le détail qui date un mockup — le mettre en haut, c'est
    # dessiner un iPad d'avant 2024.
    if cadre.get("camera"):
        cote, hauteur_relative = cadre["camera"]
        oeil = max(2, round(largeur_cible * 0.005))
        centre_x = largeur_cible - (bordure + trait) / 2 if cote == "droite" else (bordure + trait) / 2
        centre_y = hauteur_cible * hauteur_relative
        ImageDraw.Draw(corps).ellipse(
            (centre_x - oeil, centre_y - oeil, centre_x + oeil, centre_y + oeil),
            fill=(0x1C, 0x1C, 0x22),
        )

    vignette.alpha_composite(corps, (saillie, saillie))
    return vignette


def ombre(taille_vignette, rayon, flou, decalage):
    marge = flou * 3
    largeur, hauteur = taille_vignette
    plaque = Image.new("RGBA", (largeur + marge * 2, hauteur + marge * 2), (0, 0, 0, 0))
    ImageDraw.Draw(plaque).rounded_rectangle(
        (marge, marge + decalage, marge + largeur, marge + hauteur + decalage),
        radius=rayon,
        fill=(0, 0, 0, 150),
    )
    return plaque.filter(ImageFilter.GaussianBlur(flou)), marge


def affiche(chemin_capture, titre, phrase, cadre):
    capture = Image.open(chemin_capture)
    L, H = capture.size

    toile = fond(L, H).convert("RGBA")
    dessin = ImageDraw.Draw(toile)

    # **Le texte se mesure sur le petit côté, l'appareil sur la largeur.**
    #
    # C'était « tout sur la largeur », et ça tenait tant que les affiches
    # étaient en portrait : sur l'iPhone comme sur l'iPad, le petit côté *est*
    # la largeur, donc `ref` vaut exactement ce que valait `L` et rien ne bouge
    # pour eux.
    #
    # Le Mac est en paysage — 2880 × 1800. Mesurer son texte sur la largeur
    # donnerait une accroche de trois cents points de corps dans dix-huit cents
    # points de hauteur : le titre seul remplirait l'affiche.
    #
    # `texte` rattrape ce qui reste : même sur le petit côté, un paysage laisse
    # moins de place au-dessus de l'appareil qu'un portrait.
    ref = round(min(L, H) * cadre.get("texte", 1.0))
    marge = round(ref * 0.075)
    f_titre, corps_titre = ajuster(
        dessin, titre, "Literata-SemiBold.ttf", round(ref * 0.103), min(L, ref * 0.86)
    )
    f_phrase = police("Literata-Regular.ttf", round(ref * 0.040))

    y = marge

    signature = marque(round(ref * 0.30))
    toile.alpha_composite(signature, ((L - signature.width) // 2, y))
    y += signature.height + round(ref * 0.055)

    hauteur_ligne = round(corps_titre * 1.16)
    for ligne in titre:
        dessin.text((L / 2, y), ligne, font=f_titre, fill=ENCRE_VIVE, anchor="ma")
        y += hauteur_ligne
    y += round(ref * 0.042)

    # La phrase est tenue plus étroite que le titre : une ligne de soixante
    # signes se relit, une ligne qui court sur toute la largeur non.
    for ligne in couper(dessin, phrase, f_phrase, min(L, ref * 0.74)):
        dessin.text((L / 2, y), ligne, font=f_phrase, fill=ENCRE_DOUCE, anchor="ma")
        y += round(ref * 0.040 * 1.42)

    y += round(ref * 0.070)

    # La largeur de l'appareil se mesure sur celle de l'affiche, et par cadre :
    # un portrait supporte des marges généreuses, un paysage les fait paraître
    # vides. Le Mac occupe donc plus de sa largeur que l'iPhone de la sienne.
    largeur_appareil = round(L * cadre.get("largeur", 0.735))
    vignette = appareil(capture, largeur_appareil, cadre)
    x = (L - vignette.width) // 2
    plaque, decalage_ombre = ombre(
        vignette.size,
        round(largeur_appareil * cadre["rayon"]),
        round(L * 0.028),
        round(L * 0.012),
    )
    toile.alpha_composite(plaque, (x - decalage_ombre, y - decalage_ombre))
    toile.alpha_composite(vignette, (x, y))

    return toile.convert("RGB")


# Les châssis, en fractions de la largeur de l'appareil. Les boutons sont
# donnés en fractions de sa hauteur : (côté, départ, longueur).
#
# Un dossier Android s'ajoutera ici le jour venu — sans île, coins moins
# arrondis, rail neutre — et rien d'autre ne bougera.
CADRES = {
    # **Le Mac ne se dessine pas.** Voir `appareil()` : la capture porte déjà
    # ses coins, sa barre de titre et ses pastilles.
    #
    # `texte` à 0,62 parce qu'un paysage laisse moins de hauteur au-dessus de
    # l'appareil qu'un portrait : à 1,0 le titre et la phrase mangeaient la
    # fenêtre. Le rayon vaut celui d'une fenêtre de macOS — dix points sur une
    # fenêtre de mille quatre cent quarante — ramené en fraction de la largeur
    # de la vignette, et il ne sert qu'à l'ombre.
    "mac": {
        "nu": True,
        "texte": 0.62,
        "largeur": 0.82,
        "rayon": 0.007,
    },
    "iphone-6.9": {
        "ile": True,
        "bordure": 0.030,
        "rayon": 0.145,
        "boutons": [
            ("gauche", 0.112, 0.028),  # le bouton Action
            ("gauche", 0.162, 0.056),  # volume +
            ("gauche", 0.232, 0.056),  # volume −
            ("droite", 0.176, 0.088),  # veille, et la commande d'appareil photo
        ],
    },
    # **L'ecran de couverture du Duo est TRAPU**, et c'est ce qui le distingue.
    #
    #     iPhone 6,9   1320 x 2868   rapport 0,46
    #     Duo externe  1398 x 2034   rapport 0,69
    #
    # Un rayon de coin exprime en fraction de la LARGEUR donnerait donc un
    # arrondi beaucoup plus marque ici que sur un iPhone, pour un appareil qui
    # ne l'est pas davantage. On le reduit a proportion.
    #
    # Les boutons sont ceux de la tranche quand l'appareil est ferme : pas de
    # bouton Action sur cette face, et la veille plus haute qu'ailleurs.
    "iphone-duo": {
        # **Pas d'ile dynamique.** Je l'avais posee par analogie avec
        # l'iPhone 6,9 ; la capture brute dit le contraire — « La Bible ONT »
        # s'y lit entierement en haut a gauche, sans decoupe. L'ile dessinee
        # par-dessus RECOUVRAIT le titre de l'app.
        #
        # Une analogie n'est pas une mesure.
        "ile": False,
        "bordure": 0.030,
        "rayon": 0.098,
        "boutons": [
            ("gauche", 0.185, 0.080),  # volume +
            ("gauche", 0.285, 0.080),  # volume −
            ("droite", 0.195, 0.125),  # veille
        ],
    },
    # L'iPad ne se dessine pas comme un grand iPhone : lunette large et
    # symétrique — la dalle ne va pas au bord —, coins trois fois moins
    # arrondis, veille sur la tranche haute, volume sur la tranche droite, et
    # la caméra sur le bord long.
    "ipad-13": {
        "ile": False,
        "bordure": 0.030,
        "rayon": 0.046,
        "boutons": [
            ("haut", 0.720, 0.075),  # veille
            ("droite", 0.055, 0.032),  # volume +
            ("droite", 0.100, 0.032),  # volume −
        ],
        "camera": ("droite", 0.5),
    },
}


# Les scènes de chaque dossier, par numéro d'affiche. Le Mac n'a pas la
# quatrième : « Récents » n'a chez lui ni onglet ni menu, et l'on ne montre pas
# un écran qu'on ne peut pas ouvrir.
SCENES = {"mac": (1, 2, 3, 5, 6)}


def scenes_of(folder):
    return SCENES.get(folder, range(1, len(AFFICHES) + 1))


def extra_posters(folder):
    """Les affiches en trop : `pommier` envoie tous les PNG du dossier."""
    count = len(scenes_of(folder))
    return [
        poster
        for poster in sorted((CAPTURES / folder).glob("[0-9][0-9].png"))
        if int(poster.stem) > count
    ]


def stale_posters():
    """Les affiches plus vieilles que l'écran brut dont elles sont tirées."""
    return [
        poster
        for raw in sorted((CAPTURES / "brut").glob("*/*.png"))
        if (poster := CAPTURES / raw.parent.name / raw.name).is_file()
        and poster.stat().st_mtime < raw.stat().st_mtime
    ]


def check():
    stale = stale_posters()
    for poster in stale:
        print(f"  périmée : {poster.relative_to(RACINE)}")
    extra = [poster for folder in CADRES for poster in extra_posters(folder)]
    for poster in extra:
        print(f"  en trop : {poster.relative_to(RACINE)}")
    if stale or extra:
        sys.exit(f"{len(stale)} affiche(s) périmée(s), {len(extra)} en trop")
    print("  aucune affiche périmée ni en trop")


def main():
    # **Un dossier brut absent est sauté, pas fatal — et il est nommé.**
    #
    # Les captures de l'iPhone et celles du Mac se prennent par deux scripts
    # différents, sur deux machines qui n'ont pas les mêmes moyens : un
    # simulateur d'un côté, la fenêtre native de l'autre. Refuser de composer
    # les unes parce que les autres manquent obligerait à tout refaire pour
    # retoucher une accroche.
    #
    # Ce qui reste fatal : n'avoir rien composé du tout. Sinon le script rendrait
    # zéro et l'on croirait la vitrine à jour.
    faits = 0
    for dossier, cadre in CADRES.items():
        source = CAPTURES / "brut" / dossier
        if not source.is_dir():
            print(f"  {dossier} : aucune capture brute, sauté")
            continue
        # Par image, et non par série : une série interrompue doit quand même
        # recomposer ce qu'elle a repris, sinon l'ancienne affiche reste en
        # place à côté d'un écran brut neuf et passe pour à jour.
        cible = CAPTURES / dossier
        missing = []
        for i, scene in enumerate(scenes_of(dossier), start=1):
            titre, phrase = AFFICHES[scene - 1]
            nom = f"{i:02d}.png"
            if not (source / nom).is_file():
                missing.append(nom)
                continue
            cible.mkdir(parents=True, exist_ok=True)
            particulier = dict(cadre)
            if (dossier, scene) in WIDTH_OVERRIDES:
                particulier["largeur"] = WIDTH_OVERRIDES[dossier, scene]
            image = affiche(source / nom, titre, phrase, particulier)
            image.save(cible / nom)
            faits += 1
            print(f"  {cible.relative_to(RACINE)}/{nom}  {image.width}×{image.height}")
        for poster in extra_posters(dossier):
            poster.unlink()
            print(f"  {poster.relative_to(RACINE)} retirée : en trop")
        if missing:
            print(f"  {dossier} : série incomplète, sans écran brut : {', '.join(missing)}")

    if faits == 0:
        sys.exit(
            f"aucune capture brute sous {(CAPTURES / 'brut').relative_to(RACINE)} — "
            "lancer ./scripts/captures.sh ou ./scripts/captures-mac.sh d'abord"
        )


if __name__ == "__main__":
    if sys.argv[1:] == ["--check"]:
        check()
    else:
        main()
