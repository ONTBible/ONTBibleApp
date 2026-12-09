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
from asc import Client, application, localisation  # noqa: E402

RACINE = pathlib.Path(__file__).resolve().parents[2]
VITRINE = RACINE / "app" / "Captures" / "vitrine-app-store"

# Les trois formats qu'Apple a ouverts, et leurs tailles exactes. On ne les
# vérifie pas ici : `composer.py` les produit, et une image mal dimensionnée
# serait refusée par Apple avec son propre message, plus clair que le nôtre.
ATTENDUES = ("en-tete-3840x1646.png", "recherche-3840x2560.png",
             "universelle-5244x2950.png")

# Où chaque image se pose sur la fiche.
#
# **Téléverser ne suffit pas.** Une image montée sans placement reste dans la
# bibliothèque, approuvée, et Apple ne sait pas quoi en faire — c'est ce que
# l'interface dit en toutes lettres : « Browse approved assets to select a
# header asset ».
#
#   Une image dans la bibliothèque n'est pas une image sur la fiche. Il faut
#   dire OÙ.
#
# Les valeurs viennent de `AppAssetLibraryPlacementType`, relevées dans la
# spec OpenAPI officielle d'Apple (4.6.1) — pas devinées. L'énumération
# complète en porte dix ; deux concernent la vitrine.
PLACEMENTS = {
    "en-tete-3840x1646.png": "PRODUCT_PAGE_HEADER_ASSET",
    "recherche-3840x2560.png": "APP_STORE_SEARCH_RESULTS_ASSET",
    # **`universelle` n'a pas de type évident**, et on ne lui en invente pas.
    # Aucune entrée de l'énumération ne correspond à une image « bonne
    # partout » ; les candidates restantes sont publicitaires
    # (`SEARCH_RESULTS_ADS_ASSET`, `TODAY_TAB_ADS_ASSET`) et engagent autre
    # chose. Elle reste donc en bibliothèque, réutilisable le jour où l'on
    # saura.
}

TOURS = 20
PAUSE = 6


def bibliotheque(c: Client, app: str) -> str | None:
    """L'identifiant de l'Asset Library de l'app."""
    try:
        return c.get(f"apps/{app}/assetLibrary")["data"]["id"]
    except Exception as e:  # noqa: BLE001 — on rapporte, on ne traite pas
        print(f"  bibliothèque illisible : {str(e)[:120]}")
        return None


def inventaire(c: Client, lib: str) -> dict[str, dict]:
    """Ce que la bibliothèque contient déjà, par nom de fichier.

    **L'idempotence est à ce prix.** Une image reposée à chaque livraison
    s'empilerait en double, et Apple servirait l'une des deux sans dire
    laquelle.

    On garde l'identifiant **et** l'état : le premier sert à poser le
    placement et à déposer en revue, le second à ne pas resoumettre ce qui est
    déjà parti.
    """
    try:
        d = c.get(f"appAssetLibraries/{lib}/images", limit=200)["data"]
        return {
            i["attributes"].get("fileName", ""): {
                "id": i["id"],
                "etat": i["attributes"].get("state", "?"),
            }
            for i in d
        }
    except BaseException as e:  # noqa: BLE001
        print(f"  contenu illisible, on suppose vide : {str(e)[:90]}")
        return {}


def poser(c: Client, lib: str, chemin: pathlib.Path) -> str | None:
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
            return reserve["id"]
        time.sleep(PAUSE)
    print(f"  {chemin.name} : reste en UPLOAD_COMPLETE après "
          f"{TOURS * PAUSE} s — à regarder dans l'Asset Library")
    return None


def ou_poser(c: Client, app: str) -> str | None:
    """La localisation qui fait foi, sur une version en préparation.

    Le choix de la langue n'est pas ici : il est dans `asc.localisation`, qui
    la nomme au lieu de prendre la première du tableau. Cette fonction-ci ne
    répond plus qu'à « y a-t-il une version où poser ».

    **Un placement a besoin de deux choses, pas d'une.** Le schéma
    `AppAssetLibraryPlacementCreateRequest` n'impose rien explicitement, mais
    ses relations se lisent en deux colonnes :

        ce qu'on place      image · video
        OÙ on le place      appStoreVersionLocalization
                            appCustomProductPageLocalization
                            appEventLocalization · …

    Envoyer l'image seule fait répondre à Apple :

        · The provided entity is missing a required combination of fields.
          — This request requires one of the following combinations of
            fields to be present.

    Le message ne liste pas les combinaisons. La liste des relations, si.

      Un en-tête de page produit n'est pas une propriété de l'app : c'est une
      propriété d'une VERSION, dans une LANGUE. Il n'y a donc nulle part où le
      poser tant qu'aucune version n'est en préparation.

    C'est ce que l'interface dit à sa façon : « Browse approved assets to
    select a header asset » s'affiche sur la page d'une version, pas sur celle
    de l'app.
    """
    MODIFIABLES = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED")
    versions = [
        v for v in c.get(f"apps/{app}/appStoreVersions", limit=50)["data"]
        if v["attributes"].get("platform") == "IOS"
        and v["attributes"].get("appStoreState") in MODIFIABLES
    ]
    if not versions:
        return None
    # `versions[0]` sans tri : Apple ne garantit pas l'ordre non plus. Tant
    # qu'une seule version est modifiable à la fois, prendre la première est
    # juste — mais c'est à dire, pas à supposer, donc on la nomme.
    version = versions[0]
    numero = version["attributes"].get("versionString", "?")
    if len(versions) > 1:
        print(f"  ⚠ {len(versions)} versions modifiables — on prend {numero}")
    else:
        print(f"  version : {numero}")
    return localisation(c, version["id"])


def placer(c: Client, image_id: str, type_de_place: str, loc: str) -> None:
    """Dire où une image se pose : son type, et la localisation qui la porte.

    `POST appAssetLibraryPlacements`. Les noms viennent de la spec officielle
    4.6.1, relevés et non devinés.
    """
    c.post(
        "appAssetLibraryPlacements",
        {
            "data": {
                "type": "appAssetLibraryPlacements",
                "attributes": {"placementType": type_de_place},
                "relationships": {
                    "image": {
                        "data": {"type": "appAssetLibraryImages", "id": image_id}
                    },
                    "appStoreVersionLocalization": {
                        "data": {
                            "type": "appStoreVersionLocalizations",
                            "id": loc,
                        }
                    },
                },
            }
        },
    )


def soumettre(c: Client, app: str, images: list[str]) -> None:
    """Déposer les images dans une soumission, et l'envoyer.

    **Même motif que `soumettre.py` pour une version**, à ceci près que la
    relation s'appelle `appAssetLibraryImage` (singulier) et non
    `appStoreVersion`. Les dix-sept relations possibles d'un
    `reviewSubmissionItem` sont dans la spec ; une seule vaut ici.

    On reprend une soumission ouverte plutôt que d'en créer une seconde :
    Apple n'en accepte qu'une à la fois par plateforme, et la seconde est
    refusée sans dire que la première existe.
    """
    ouvertes = [
        s for s in c.get(f"apps/{app}/reviewSubmissions", limit=50)["data"]
        if s["attributes"].get("state") == "READY_FOR_REVIEW"
        and s["attributes"].get("platform") == "IOS"
    ]
    if ouvertes:
        soumission = ouvertes[0]["id"]
        print("  soumission déjà ouverte, reprise")
    else:
        soumission = c.post(
            "reviewSubmissions",
            {
                "data": {
                    "type": "reviewSubmissions",
                    "attributes": {"platform": "IOS"},
                    "relationships": {"app": {"data": {"type": "apps", "id": app}}},
                }
            },
        )["data"]["id"]
        print("  soumission ouverte")

    # Ce qui y est déjà, pour ne pas déposer deux fois la même image.
    deja = {
        (i.get("relationships", {}).get("appAssetLibraryImage", {}).get("data") or {})
        .get("id")
        for i in c.get(f"reviewSubmissions/{soumission}/items")["data"]
    }

    pose = 0
    for image_id in images:
        if image_id in deja:
            continue
        c.post(
            "reviewSubmissionItems",
            {
                "data": {
                    "type": "reviewSubmissionItems",
                    "relationships": {
                        "reviewSubmission": {
                            "data": {"type": "reviewSubmissions", "id": soumission}
                        },
                        "appAssetLibraryImage": {
                            "data": {"type": "appAssetLibraryImages", "id": image_id}
                        },
                    },
                }
            },
        )
        pose += 1
    print(f"  {pose} image(s) déposée(s) dans la soumission")

    etat = c.patch(
        f"reviewSubmissions/{soumission}",
        {
            "data": {
                "type": "reviewSubmissions",
                "id": soumission,
                "attributes": {"submitted": True},
            }
        },
    )
    print(f"  envoyé à Apple — {etat['data']['attributes']['state']}")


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

        presentes = inventaire(c, lib)

        # ── 1. Téléverser ce qui manque
        connues: dict[str, dict] = {}
        for chemin in images:
            if chemin.name in presentes:
                connues[chemin.name] = presentes[chemin.name]
                print(f"  {chemin.name} déjà là ({presentes[chemin.name]['etat']})")
                continue
            neuf = poser(c, lib, chemin)
            if neuf:
                connues[chemin.name] = {"id": neuf, "etat": "PREPARE_FOR_SUBMISSION"}

        # ── 2. Dire où chaque image se pose
        #
        # Un placement déjà posé fait répondre 409 à Apple. On ne relit pas
        # les placements existants pour autant : la liste se lit image par
        # image, ce qui coûte un appel par fichier à chaque livraison. On tente
        # et l'on dit, ce qui est moins cher et aussi sûr.
        loc = ou_poser(c, app)
        if loc is None:
            print("  placements : aucune version en préparation, remis à plus "
                  "tard")
            print("    (un en-tête se pose sur la localisation d'une VERSION ; "
                  "ouvrir la suivante les posera)")
        for nom, type_de_place in PLACEMENTS.items():
            fiche = connues.get(nom)
            if not fiche or loc is None:
                continue
            try:
                placer(c, fiche["id"], type_de_place, loc)
                print(f"  {nom} → {type_de_place}")
            except BaseException as e:  # noqa: BLE001
                # **En entier, et sur ses propres lignes.**
                #
                # Ce message était tronqué à 70 caractères, et la coupe tombait
                # juste avant le nom du champ manquant :
                #
                #     placement non posé (409 sur appAsset
                #     · The provided entity is missing)
                #
                # Toute la journée du 8 décembre 2026 a tourné autour du fait
                # qu'Apple nomme mieux que sa documentation. Tronquer sa
                # réponse, c'est bâillonner la seule source qui restait.
                #
                #   Un message d'erreur qu'on coupe est une mesure qu'on jette.
                print(f"  {nom} : placement non posé")
                for ligne in str(e).splitlines():
                    print(f"      {ligne}")

        # ── 3. Envoyer en revue ce qui ne l'est pas encore
        #
        # Une image déjà passée en revue ne se redépose pas : ses états
        # d'arrivée sont `ACCEPTED` et `APPROVED`, et ceux de transit
        # `READY_FOR_REVIEW`, `WAITING_FOR_REVIEW`, `IN_REVIEW`. Les douze
        # valeurs sont dans `AppAssetLibraryAssetState`.
        PARTIES = {"READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW",
                   "ACCEPTED", "APPROVED", "ARCHIVED"}
        a_soumettre = [
            f["id"] for f in connues.values() if f["etat"] not in PARTIES
        ]
        if a_soumettre:
            soumettre(c, app, a_soumettre)
        else:
            print("  revue : rien de neuf à envoyer")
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
