#!/usr/bin/env python3
"""Refuser de livrer avec un Xcode qui n'est pas publié.

## Ce que ça garde, et ce que ça a coûté de ne pas l'avoir

Le 3 décembre 2026, la bascule des jobs macOS sur la machine de l'auteur les a
fait bâtir avec son **Xcode 27.1 bêta**. Apple a refusé les binaires des deux
plateformes, et ne l'a dit qu'à la toute fin :

    Unable to Add for Review — This build is using a beta version of Xcode
    and can't be submitted.

Entre la bascule et ce message : cinq heures, trois chaînes complètes, et deux
places de téléversement dépensées. La version d'Xcode était **dans le journal
de chaque run** depuis le début.

  Journaliser n'est pas garder. Un journal ne se lit qu'après ; une garde
  parle avant.

## Pourquoi on interroge un catalogue plutôt que de deviner

Trois façons de deviner ont été essayées, et les trois se trompent :

    licenseType = GM        vaut « GM » même sur une bêta
    le suffixe en minuscule 27A266a est PUBLIÉE, 27A9269 est une bêta SANS suffixe
    DTXcodeBuild            27B51 n'existe dans aucun catalogue — ce n'est pas
                            le numéro de publication, il diffère d'une unité

Le champ qui fait foi est `xcodebuild -version`, confronté à la liste de
`xcodereleases.com`. Trouvée par la session Pinkha le 4 décembre 2026 ; sa
PR #293 porte la même garde de son côté.

## En cas de panne du réseau, on se replie — on ne devine pas

Le Mac App Store ne distribue **jamais** de pré-version. Un
`Contents/_MASReceipt/receipt` présent vaut donc preuve, et c'est le seul
repli acceptable.

Si ni l'un ni l'autre ne répond, on **s'arrête**. Une garde qui laisse passer
quand elle ne sait pas ne garde rien — c'est la leçon du contrôle qui ne
pouvait pas rougir, au journal du 9 septembre.
"""

import json
import pathlib
import plistlib
import re
import subprocess
import sys
import urllib.error
import urllib.request

CATALOGUE = "https://xcodereleases.com/data.json"
DELAI = 20


def build_employe() -> tuple[str, str]:
    """Le numéro de build de l'Xcode que `xcodebuild` emploie, et son chemin."""
    sortie = subprocess.run(
        ["xcodebuild", "-version"], capture_output=True, text=True, check=False
    ).stdout
    trouve = re.search(r"Build version (\S+)", sortie)
    if not trouve:
        raise SystemExit(f"Numéro de build introuvable dans :\n{sortie}")
    chemin = subprocess.run(
        ["xcode-select", "-p"], capture_output=True, text=True, check=False
    ).stdout.strip()
    return trouve.group(1), chemin


def vient_du_mac_app_store(chemin_developer: str) -> bool:
    """Le MAS ne distribue jamais de pré-version — le reçu vaut preuve."""
    app = pathlib.Path(chemin_developer).parent.parent  # …/Xcode.app
    return (app / "Contents" / "_MASReceipt" / "receipt").is_file()


def est_publie(build: str) -> bool | None:
    """`True` publiée, `False` pré-version, `None` catalogue injoignable."""
    try:
        with urllib.request.urlopen(CATALOGUE, timeout=DELAI) as r:
            catalogue = json.load(r)
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as e:
        print(f"  catalogue injoignable : {e}")
        return None

    # **`version.build`, et non `build`.** Le champ de premier niveau n'existe
    # pas ; chercher là rendrait « absent » pour tout, donc « refusé » pour
    # tout — une garde qui bloque tout ne vaut pas mieux qu'une qui ne bloque
    # rien.
    for entree in catalogue:
        version = entree.get("version", {})
        if version.get("build") != build:
            continue
        publication = version.get("release", {})
        etat = ", ".join(f"{k}={v}" for k, v in publication.items())
        print(f"  {build} — Xcode {version.get('number', '?')} · {etat}")
        return publication.get("release") is True

    print(f"  {build} absent du catalogue ({len(catalogue)} versions connues)")
    return False


def main() -> int:
    build, chemin = build_employe()
    print(f"Xcode employé : {build}")
    print(f"  {chemin}")

    verdict = est_publie(build)

    if verdict is True:
        print("  ✓ version publiée — Apple l'acceptera")
        return 0

    if verdict is None:
        if vient_du_mac_app_store(chemin):
            print("  ✓ repli : reçu Mac App Store présent, donc version publique")
            return 0
        print(
            "\nCatalogue injoignable ET pas de reçu Mac App Store.\n"
            "  On ne devine pas : une garde qui laisse passer quand elle ne\n"
            "  sait pas ne garde rien."
        )
        return 1

    print(
        f"\nL'Xcode {build} n'est pas une version publiée.\n"
        "  Apple refusera le binaire à la soumission, et ne le dira qu'à la\n"
        "  toute fin — après la compilation, le téléversement et le\n"
        "  traitement. C'est ce qui a coûté la nuit du 3 au 4 décembre 2026.\n"
        "\n"
        "  Installer une version publiée depuis le Mac App Store, ou pointer\n"
        "  `xcode-select` vers celle qui est déjà là."
    )
    return 1


if __name__ == "__main__":
    sys.exit(main())
