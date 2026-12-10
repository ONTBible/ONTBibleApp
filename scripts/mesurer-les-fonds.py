#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow"]
# ///
"""Relever les fonds réels de l'app, les quatre thèmes, sur un simulateur.

    ./scripts/mesurer-les-fonds.py                  l'iPhone (« ONT »)
    ./scripts/mesurer-les-fonds.py iPad             l'iPad (« ONT iPadOS »)
    ./scripts/mesurer-les-fonds.py iPad --garder    ne pas effacer les captures

## Pourquoi ce script existe

Le site se veut un clone de l'app. Or **une partie de ce que l'app montre
n'est pas dans l'app** : les matières du système — la barre latérale de
l'iPad, la capsule flottante de l'iPhone — sont peintes par iOS, et aucun
fichier de jetons ne les porte. Elles ne se connaissent que par la mesure.

Le 10 décembre 2026, la session du site les a reproduites par une équation
calibrée sur **un seul thème**. Elle rendait juste là, et dérivait de neuf
points ailleurs.

    Une valeur calibrée sur un thème est juste une fois ; une recette l'est
    quatre fois.

Ce script fait les quatre d'un coup, et résout le couple (voile, opacité)
qui les rend tous — ou dit qu'il n'y en a pas.

## Le protocole, et pourquoi chacun de ses points

**On écrit le thème dans `lecteur.json`**, le fichier que `FileReaderStore`
tient dans le conteneur de l'app. C'est le seul chemin : le thème n'est pas
un `UserDefaults`, et aucun argument de lancement ne le porte.

**On attend que l'image CESSE de changer**, jamais un délai fixe. L'app
analyse le corpus à sa première ouverture ; un délai fixe mesure la patience
de qui l'écrit, pas la fin du chargement.

**On prélève une moyenne 3×3**, jamais un pixel. Un pixel seul attrape un
bord adouci et rend une teinte que personne n'a posée. Et l'on rapporte la
**dispersion** des neuf : au-delà de 3, le point est sur un bord et la
moyenne ne veut rien dire — sauf sur le fond de page, qui porte un grain.

## Ce qu'on a trouvé le 10 décembre 2026, pour mémoire

    page    = le jeton `background`, exactement, sur les deux appareils
    carte   = le jeton `surface`,    exactement, sur les deux appareils

    barre latérale iPad        voile #708A9F à 15 %   écart max 3,6/255
    capsule flottante iPhone   voile #FFFDFF à 14 %   écart max 3,8/255

**Les deux matières sont différentes, et de vingt points.** Une barre
latérale est une surface ancrée, une capsule flotte au-dessus du contenu :
iOS leur donne deux verres. Qui pose une seule matière pour les deux formats
a raison sur un et faux bien au-dessus du seuil de l'œil sur l'autre.

Et la **pilule de l'onglet actif n'a pas de recette** : le meilleur voile
unique y dérive de 9/255, parce qu'elle prend une teinte et pas seulement une
clarté — en mystique le rouge monte de 15 quand le vert monte de 6. On la
rapporte donc en quatre valeurs mesurées, sans formule.

## Les points de prélèvement

Ils sont en **pixels de la capture**, donc liés à la taille d'écran de
l'appareil et à `BibleTab` barre dépliée. Si la mise en page bouge, le script
le dira de lui-même par la dispersion — il ne rendra pas une valeur fausse en
silence.
"""

import argparse
import json
import pathlib
import subprocess
import sys
import time

from PIL import Image

APP = "com.labibleont.ONT"
THEMES = ("parchment", "light", "dark", "mystique")

# Les jetons du design system, pour que le relevé se compare tout seul.
# Lus dans `ONTColors.swift` le 10 décembre 2026.
JETONS = {
    "parchment": ("#FAF5EB", "#FFFCF6"),
    "light": ("#FFFFFF", "#FFFFFF"),
    "dark": ("#171417", "#252225"),
    "mystique": ("#18090D", "#261016"),
}

APPAREILS = {
    "iPhone": {
        "simulateur": "ONT",
        "taille": (1206, 2622),
        "points": {
            "capsule": (107, 2489),
            "pilule active": (306, 2468),
            "page": (602, 1510),
            "carte": (612, 918),
        },
        "matiere": "capsule",
    },
    "iPad": {
        "simulateur": "ONT iPadOS",
        "taille": (2752, 2064),
        "points": {
            "barre": (273, 1426),
            "page": (1612, 955),
            "page (droite)": (2579, 868),
            "carte": (2108, 533),
        },
        "matiere": "barre",
    },
}


def udid(nom: str) -> str:
    """Le simulateur par son NOM, jamais par un UDID écrit en dur.

    Un UDID change si l'appareil est recréé, et « le premier iPhone trouvé »
    a déjà amorcé un simulateur que personne ne regardait.
    """
    brut = subprocess.run(
        ["xcrun", "simctl", "list", "devices", "available", "-j"],
        capture_output=True, text=True, check=True).stdout
    for appareils in json.loads(brut)["devices"].values():
        for a in appareils:
            if a["name"] == nom:
                return a["udid"]
    raise SystemExit(
        f"Aucun simulateur ne s'appelle « {nom} ».\n"
        "   C'est à l'auteur de décider sur quoi il regarde : on ne va pas en\n"
        "   choisir un autre. Recrée-le, ou nomme-en un avec --simulateur.")


def preferences(sim: str) -> pathlib.Path:
    dossier = subprocess.run(
        ["xcrun", "simctl", "get_app_container", sim, APP, "data"],
        capture_output=True, text=True, check=True).stdout.strip()
    return pathlib.Path(dossier) / "Library/Application Support/lecteur.json"


def poser_le_theme(sim: str, theme: str) -> None:
    p = preferences(sim)
    d = json.loads(p.read_text(encoding="utf-8"))
    d["preferences"]["theme"] = theme
    p.write_text(json.dumps(d), encoding="utf-8")


def capturer(sim: str, vers: pathlib.Path) -> None:
    """Capture quand l'écran a cessé de bouger — pas après un délai choisi."""
    precedent = None
    for _ in range(20):
        time.sleep(3)
        subprocess.run(["xcrun", "simctl", "io", sim, "screenshot", str(vers)],
                       capture_output=True)
        empreinte = subprocess.run(["shasum", "-a", "256", str(vers)],
                                   capture_output=True, text=True).stdout.split()[0]
        if empreinte == precedent:
            return
        precedent = empreinte
    print(f"  ⚠ {vers.name} : l'écran n'a jamais cessé de changer", file=sys.stderr)


def releve(im: Image.Image, x: int, y: int) -> tuple[str, int]:
    """Moyenne 3×3, et la dispersion des neuf pixels."""
    px = im.load()
    valeurs = [px[x + dx, y + dy][:3] for dx in (-1, 0, 1) for dy in (-1, 0, 1)]
    moyenne = tuple(round(sum(v[i] for v in valeurs) / 9) for i in range(3))
    dispersion = max(max(v[i] for v in valeurs) - min(v[i] for v in valeurs)
                     for i in range(3))
    return "#%02X%02X%02X" % moyenne, dispersion


def rgb(h: str) -> tuple[int, int, int]:
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def hexa(c) -> str:
    return "#%02X%02X%02X" % tuple(max(0, min(255, round(v))) for v in c)


def resoudre(paires: list[tuple[tuple, tuple]]) -> tuple[float, list[float], float]:
    """Le couple (voile, opacité) qui rend toutes les peaux, s'il existe.

    `paires` : (matière mesurée, fond sur lequel elle se pose), par thème.
    On balaie l'opacité ; pour chacune, le voile optimal par canal est la
    moyenne des voiles qu'exigerait chaque peau prise seule.
    """
    meilleur = None
    for pas in range(5, 81):
        a = pas / 100
        voile = [sum((M[i] - F[i] * (1 - a)) / a for M, F in paires) / len(paires)
                 for i in range(3)]
        ecart = max(max(abs(voile[i] * a + F[i] * (1 - a) - M[i]) for i in range(3))
                    for M, F in paires)
        if meilleur is None or ecart < meilleur[2]:
            meilleur = (a, voile, ecart)
    return meilleur


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("appareil", nargs="?", default="iPhone", choices=list(APPAREILS))
    p.add_argument("--simulateur", help="un autre nom de simulateur")
    p.add_argument("--garder", action="store_true", help="ne pas effacer les captures")
    args = p.parse_args()

    cfg = APPAREILS[args.appareil]
    nom = args.simulateur or cfg["simulateur"]
    sim = udid(nom)
    bac = pathlib.Path("/tmp/ont-fonds")
    bac.mkdir(exist_ok=True)
    print(f"appareil « {nom} » — {sim}\n")

    mesures: dict[str, dict[str, tuple[str, int]]] = {}
    for theme in THEMES:
        subprocess.run(["xcrun", "simctl", "terminate", sim, APP], capture_output=True)
        time.sleep(1)
        poser_le_theme(sim, theme)
        subprocess.run(["xcrun", "simctl", "launch", sim, APP], capture_output=True)
        png = bac / f"{args.appareil.lower()}-{theme}.png"
        capturer(sim, png)
        im = Image.open(png).convert("RGB")
        if im.size != tuple(cfg["taille"]):
            print(f"⚠ {png.name} fait {im.size}, attendu {tuple(cfg['taille'])} —\n"
                  "   les points de prélèvement sont en pixels : ils ne visent plus rien.",
                  file=sys.stderr)
            return 1
        mesures[theme] = {n: releve(im, *xy) for n, xy in cfg["points"].items()}
        print(f"  {theme:<11} {png.name}", flush=True)

    noms = list(cfg["points"])
    print(f"\n{'thème':<11}" + "".join(f"{n:<16}" for n in noms) + "jetons bg / surface")
    print("-" * (11 + 16 * len(noms) + 20))
    for theme in THEMES:
        ligne = f"{theme:<11}"
        for n in noms:
            v, d = mesures[theme][n]
            ligne += f"{v + (' ·' if d > 3 else '  '):<16}"
        bg, sf = JETONS[theme]
        print(ligne + f"{bg} / {sf}")
    print("\n  « · » : les neuf pixels divergent de plus de 3 — un bord, ou le grain"
          "\n          que l'app pose sur le fond de page.")

    # **Nommer les deux jetons quand ils sont égaux.** En thème clair,
    # `background` et `surface` sont le MÊME blanc : un `elif` rapporterait
    # alors « c'est background », ce qui est exact et répond à côté — on
    # conclurait que la carte n'est pas surélevée, alors que c'est le thème
    # qui ne surélève pas. Le défaut à voir n'est pas dans la carte, il est
    # dans l'écart nul entre les deux jetons.
    print("\nCe que les jetons expliquent déjà :")
    for theme in THEMES:
        bg, sf = JETONS[theme]
        for n in noms:
            v = mesures[theme][n][0]
            if v == bg == sf:
                print(f"  {theme:<11}{n:<16}= `background` ET `surface`, "
                      "qui sont la même valeur dans ce thème")
            elif v == bg:
                print(f"  {theme:<11}{n:<16}= le jeton `background`, exactement")
            elif v == sf:
                print(f"  {theme:<11}{n:<16}= le jeton `surface`, exactement")
    if any(JETONS[t][0] == JETONS[t][1] for t in THEMES):
        plats = [t for t in THEMES if JETONS[t][0] == JETONS[t][1]]
        print(f"\n  ⚠ {', '.join(plats)} : `background` et `surface` sont égaux.")
        print("     Ce thème ne distingue PAS la page de la carte par la couleur —")
        print("     la séparation y tient au filet et à la matière, pas au fond.")
        print("     Un portage qui en déduirait une surélévation universelle")
        print("     aurait raison trois fois sur quatre, sans jamais voir la quatrième.")

    matiere = cfg["matiere"]
    paires = [(rgb(mesures[t][matiere][0]), rgb(mesures[t]["page"][0])) for t in THEMES]
    a, voile, ecart = resoudre(paires)
    verdict = ("une recette" if ecart <= 4
               else "PAS une recette — une valeur déguisée" if ecart > 8
               else "à la limite du seuil de l'œil")
    print(f"\n« {matiere} » comme voile sur la page :")
    print(f"  voile {hexa(voile)}  opacité {a:.2f}   écart maximal {ecart:.1f}/255"
          f"   → {verdict}")
    for theme, (M, F) in zip(THEMES, paires):
        rendu = [voile[i] * a + F[i] * (1 - a) for i in range(3)]
        d = [round(rendu[i] - M[i]) for i in range(3)]
        print(f"    {theme:<11}{mesures[theme][matiere][0]} → {hexa(rendu)}  écart {d}")

    if not args.garder:
        for f in bac.glob(f"{args.appareil.lower()}-*.png"):
            f.unlink()
        print(f"\ncaptures effacées — `--garder` pour les conserver dans {bac}")
    else:
        print(f"\ncaptures gardées dans {bac}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
