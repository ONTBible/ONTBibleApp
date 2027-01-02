#!/usr/bin/env python3
"""Engendrer le fichier de fiche que lit `pommier`, depuis `app/AppStore/fiche.json`.

    python3 scripts/engendrer-la-fiche.py "$RUNNER_TEMP/fiche.json"

## Pourquoi un gabarit, et pas le fichier tel quel

`pommier` lit la fiche App Store (textes, nouveautés, contact et notes de
revue, captures) dans un fichier JSON du dépôt — c'est ce qui le garde
indépendant d'ONT. Mais deux textes **annoncent le compte des livres** : la
description et les notes de revue. Ce compte vit dans le corpus, et
`compte_du_corpus.py` existe précisément pour qu'aucune phrase ne l'écrive à
la main (« Trois livres sur soixante-dix » est resté quatre fois faux en
septembre 2026).

Le gabarit porte donc `{{phrase}}` (ou `{{phrase-bas}}`, en minuscule) là où
ce compte doit paraître, et ce script le remplace par la valeur lue dans le
corpus embarqué, à chaque livraison.

## Ce qu'il fait d'autre

Les dossiers de captures sont écrits relativement à la racine du dépôt.
Le fichier engendré vit ailleurs (`$RUNNER_TEMP`), et `pommier` lit ces
chemins relativement **au fichier** : ils sont donc rendus absolus ici.

Bibliothèque standard seulement : aucun venv, aucune dépendance.
"""

import json
import pathlib
import sys

RACINE = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RACINE / "scripts"))
from compte_du_corpus import phrase  # noqa: E402

GABARIT = RACINE / "app" / "AppStore" / "fiche.json"
# « Description can't contain the following character(s) » — 31 décembre 2026.
REFUSED_SIGN = "ʾ"


def remplir(valeur):
    """Les marqueurs remplacés, dans chaque chaîne du gabarit."""
    if isinstance(valeur, str):
        return valeur.replace("{{phrase}}", phrase()).replace("{{phrase-bas}}", phrase(bas=True))
    if isinstance(valeur, dict):
        return {cle: remplir(v) for cle, v in valeur.items()}
    if isinstance(valeur, list):
        return [remplir(v) for v in valeur]
    return valeur


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__.splitlines()[2].strip(), file=sys.stderr)
        return 2
    fiche = remplir(json.loads(GABARIT.read_text(encoding="utf-8")))
    for formats in fiche.get("screenshots", {}).values():
        for type_, dossier in formats.items():
            formats[type_] = str(RACINE / dossier)
    restants = [m for m in ("{{phrase}}", "{{phrase-bas}}") if m in json.dumps(fiche, ensure_ascii=False)]
    if restants:
        print(f"marqueurs non remplacés : {restants}", file=sys.stderr)
        return 1
    if REFUSED_SIGN in json.dumps(fiche["locales"], ensure_ascii=False):
        print(f"Apple refuse « {REFUSED_SIGN} » dans la fiche : écrire le mot sans lui", file=sys.stderr)
        return 1
    sortie = pathlib.Path(sys.argv[1])
    sortie.write_text(json.dumps(fiche, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"fiche engendrée : {sortie} — {phrase()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
