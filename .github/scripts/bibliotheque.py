#!/usr/bin/env python3
"""Poser les images de vitrine dans l'Asset Library d'Apple.

**Il ne se nomme pas `vitrine.py`, et c'est délibéré.** `scripts/vitrine.py`
existe déjà : il encadre les captures brutes pour en faire des affiches. Deux
fichiers du même nom pour deux gestes différents coûtent une heure à celui qui
cherchera, dans six mois, « le script de la vitrine ».

  Un nom qui désigne deux choses n'en désigne aucune.

Celui-ci parle à la **bibliothèque** d'Apple ; l'autre compose des images.

## Ce que ce fichier fait, et ce qu'il ne fait pas

Depuis le 5 octobre 2026, une fiche App Store porte des images au-delà de ses
captures : un en-tête de page produit, une image de résultat de recherche, et
une universelle. Elles vivent dans l'**Asset Library**, qui est une autre API
que celle des captures.

`fiche.py` pousse les captures ; ce fichier pousse la vitrine. Les deux ne se
confondent pas :

    les captures   dans la VERSION, par taille d'appareil, avec empreinte MD5
    la vitrine     dans la BIBLIOTHÈQUE de l'app, sans empreinte

  Commiter une image dans le dépôt ne la met pas chez Apple. La PR 379 les a
  mises à l'abri, pas en ligne.

## Pourquoi ce script ne fait jamais échouer une livraison

L'API de l'Asset Library est **récente et mal documentée**. La référence
publique ne nomme pas tous ses champs, et les sources tierces divergent sur
`assetCategory`. On la tente donc, on dit précisément ce qui se passe, et on
rend toujours zéro.

  Une livraison ne tombe pas parce qu'une image décorative n'est pas montée.
  Un binaire refusé est un échec ; une vitrine manquante est une ligne de
  journal, et trois glissés-déposés dans l'interface.

C'est le même arbitrage que `APP_IPHONE_DUO` dans `fiche.py` — un pari déclaré
comme tel, avec sa sortie de secours écrite à côté.

## Le cycle, qui diffère de celui des captures

    POST   /v1/appAssetLibraryImages        réserver, en annonçant nom et taille
    PUT    aux adresses rendues             pousser les octets
    PATCH  /v1/appAssetLibraryImages/{id}   `uploaded: true`, SANS empreinte
    GET    /v1/appAssetLibraryImages/{id}   attendre PREPARE_FOR_SUBMISSION

Les captures exigent un `sourceFileChecksum` ; celles-ci non. Le poser ferait
refuser la requête.
"""

import json
import pathlib
import sys
import time

import requests

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from asc import Client, application  # noqa: E402

RACINE = pathlib.Path(__file__).resolve().parents[2]
VITRINE = RACINE / "app" / "Captures" / "vitrine-app-store"

# Les trois formats qu'Apple a ouverts, et leurs tailles exactes. On ne les
# vérifie pas ici : `composer.py` les produit, et une image mal dimensionnée
# serait refusée par Apple avec son propre message, plus clair que le nôtre.
ATTENDUES = ("en-tete-3840x1646.png", "recherche-3840x2560.png",
             "universelle-5244x2950.png")

TOURS = 20
PAUSE = 6


def bibliotheque(c: Client, app: str) -> str | None:
    """L'identifiant de l'Asset Library de l'app."""
    try:
        return c.get(f"apps/{app}/assetLibrary")["data"]["id"]
    except Exception as e:  # noqa: BLE001 — on rapporte, on ne traite pas
        print(f"  bibliothèque illisible : {str(e)[:120]}")
        return None


def deja_posees(c: Client, lib: str) -> set[str]:
    """Les noms de fichier déjà dans la bibliothèque.

    **L'idempotence est à ce prix.** Une image reposée à chaque livraison
    s'empilerait en double, et Apple servirait l'une des deux sans dire
    laquelle.
    """
    try:
        d = c.get(f"appAssetLibraries/{lib}/images", limit=200)["data"]
        return {i["attributes"].get("fileName", "") for i in d}
    except Exception as e:  # noqa: BLE001
        print(f"  contenu illisible, on suppose vide : {str(e)[:90]}")
        return set()


def poser(c: Client, lib: str, chemin: pathlib.Path) -> bool:
    octets = chemin.read_bytes()
    reserve = c.post(
        "appAssetLibraryImages",
        {
            "data": {
                "type": "appAssetLibraryImages",
                # **`category` et `assetLibrary`, et c'est Apple qui les a
                # nommés.** Ce fichier est parti avec `assetCategory` et
                # `appAssetLibrary`, devinés d'après des sources tierces. Le
                # 8 décembre 2026, le serveur a répondu :
                #
                #     · 'assetCategory' is not an attribute on the resource
                #       'appAssetLibraryImages'
                #     · You must provide a value for the attribute 'category'
                #     · 'appAssetLibrary' is not a relationship
                #     · You must provide a value for the relationship
                #       'assetLibrary'
                #
                # C'est le seul endroit où ces noms sont écrits : la référence
                # d'Apple ne les porte pas, la spec OpenAPI non plus.
                #
                #   Un serveur qui refuse nomme souvent mieux que sa
                #   documentation. Le 409 est la source, pas l'échec.
                "attributes": {
                    "fileName": chemin.name,
                    "fileSize": len(octets),
                    "category": "CREATIVE_ASSETS",
                },
                "relationships": {
                    "assetLibrary": {
                        "data": {"type": "appAssetLibraries", "id": lib}
                    }
                },
            }
        },
    )["data"]

    # **Le jeton d'API ne part PAS aux adresses de téléversement.** Elles sont
    # signées et temporaires ; y joindre l'en-tête d'autorisation ferait
    # refuser la requête. On n'emploie donc que les en-têtes rendus.
    for morceau in reserve["attributes"]["uploadOperations"]:
        requests.request(
            morceau["method"],
            morceau["url"],
            headers={h["name"]: h["value"] for h in morceau["requestHeaders"]},
            data=octets[morceau["offset"] : morceau["offset"] + morceau["length"]],
            timeout=180,
        ).raise_for_status()

    # Sans empreinte : l'API de la bibliothèque n'en veut pas, contrairement à
    # celle des captures. En poser une fait refuser la requête.
    c.patch(
        f"appAssetLibraryImages/{reserve['id']}",
        {
            "data": {
                "type": "appAssetLibraryImages",
                "id": reserve["id"],
                "attributes": {"uploaded": True},
            }
        },
    )

    # **On attend l'état, et on ne le suppose pas.** Une image restée en
    # `UPLOAD_COMPLETE` n'apparaît nulle part, et rien ne le dit.
    for _ in range(TOURS):
        etat = (
            c.get(f"appAssetLibraryImages/{reserve['id']}")["data"]["attributes"]
            .get("state", "?")
        )
        if etat not in ("UPLOAD_COMPLETE", "AWAITING_UPLOAD"):
            print(f"  {chemin.name} → {etat}")
            return True
        time.sleep(PAUSE)
    print(f"  {chemin.name} : reste en UPLOAD_COMPLETE après "
          f"{TOURS * PAUSE} s — à regarder dans l'Asset Library")
    return False


def main() -> int:
    if not VITRINE.is_dir():
        print(f"Pas de vitrine en {VITRINE} — rien à poser.")
        return 0

    images = [VITRINE / n for n in ATTENDUES if (VITRINE / n).is_file()]
    if not images:
        print("Aucune des trois images de vitrine n'est présente.")
        return 0

    print(f"Vitrine : {len(images)} image(s) à poser")
    try:
        c = Client()
        app = application(c)
        lib = bibliotheque(c, app)
        if not lib:
            print("  l'Asset Library n'a pas répondu — les poser à la main.")
            return 0

        presentes = deja_posees(c, lib)
        for chemin in images:
            if chemin.name in presentes:
                print(f"  {chemin.name} déjà dans la bibliothèque")
                continue
            poser(c, lib, chemin)
    except BaseException as e:  # noqa: BLE001
        # **`BaseException` et non `Exception`, et ce n'est pas de la
        # paranoïa.** `asc.Client` lève `SystemExit` sur une réponse d'erreur,
        # et `SystemExit` hérite de `BaseException` — pas d'`Exception`.
        #
        # Le 8 décembre 2026, le 409 sur les noms de champs a donc traversé ce
        # `except` et fait tomber le job, alors que ce fichier promet en
        # en-tête de toujours rendre zéro.
        #
        #   Un filet qui ne retient pas ce qu'on lui jette n'est pas un filet.
        #   Et celui-ci avait l'air d'en être un.
        #
        # **On n'échoue jamais.** Voir l'en-tête : une vitrine manquante est
        # une ligne de journal, pas un binaire refusé.
        print(f"\n::warning::Vitrine non posée : {str(e)[:200]}")
        print("  L'API de l'Asset Library est récente et mal documentée.")
        print("  Les trois images se glissent à la main dans App Store "
              "Connect → Asset Library.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
