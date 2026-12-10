#!/usr/bin/env python3

"""Remplit la fiche App Store, et y téléverse les captures.

Se lance par le workflow **Fiche**, qui porte les clés :

    gh workflow run fiche.yml -f captures=true

ou à la main, si on les a sous le coude :

    ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_PRIVATE_KEY="$(cat AuthKey_….p8)" \\
      ./.github/scripts/fiche.py --captures

Rejouable : il reprend la version en préparation, la crée si aucune n'attend,
et remplace les jeux de captures au lieu de les empiler.

## Pourquoi automatiser une fiche qu'on ne remplit qu'une fois

Parce qu'on ne la remplit pas une fois. Le sous-titre se retouche, les captures
se refont à chaque changement visuel, et la description se corrige. Chaque
retouche à la main est une occasion de laisser la fiche décrire une version qui
n'existe plus — c'est exactement le défaut que `scripts/captures.sh` évite du
côté des images.

## Ce qu'il fait, et ce qu'il ne peut pas faire

| | |
|---|---|
| sous-titre, description, mots-clés, adresses | ✅ |
| droits sur le contenu | ✅ |
| classement d'âge | ✅ |
| **captures d'écran** | ✅ — les huit, aux deux tailles |
| **confidentialité** (les étiquettes) | ❌ interface web seulement |
| **statut de commerçant** (DSA) | ❌ interface web seulement |

Les deux dernières ne sont pas exposées par l'API d'Apple. Elles restent à
faire à la main, et sans elles la soumission est refusée.
"""

import argparse
import hashlib
import os
import pathlib
import re
import sys

import requests

from asc import API, Client, application, localisation

RACINE = pathlib.Path(__file__).resolve().parents[2]
# Le compte des livres vit dans `scripts/`, avec les autres gestes du dépôt :
# la vitrine et la fiche doivent annoncer le même nombre, et deux copies
# finiraient par diverger — c'est exactement ce qui vient d'arriver.
sys.path.insert(0, str(RACINE / "scripts"))
from compte_du_corpus import phrase  # noqa: E402
CAPTURES = RACINE / "app" / "Captures"
PROJET = RACINE / "app" / "project.yml"

# Les états d'une version qu'on a encore le droit de modifier. Repris de
# `soumettre.py`, qui les tient pour la même raison.
MODIFIABLES = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED")

# Les tailles qu'Apple exige, par plateforme, et le nom qu'il leur donne. Il
# redimensionne lui-même pour les écrans plus petits.
#
# **Le Mac n'a qu'un format**, `APP_DESKTOP`, et pas de simulateur : l'app y
# tourne nativement, donc la capture est celle de la vraie fenêtre. Une fenêtre
# de 1440 × 900 points capturée en Retina rend 2880 × 1800, l'une des quatre
# tailles acceptées.
FORMATS = {
    "IOS": {
        "iphone-6.9": "APP_IPHONE_67",
        "ipad-13": "APP_IPAD_PRO_3GEN_129",
        # **`APP_IPHONE_DUO` n'est PAS documentee par Apple** — ni dans la
        # reference de l'API App Store Connect, ni dans la spec OpenAPI. Des
        # mainteneurs d'outils tiers rapportent qu'elle est acceptee pour
        # l'ecran externe ; on la pose donc en sachant que c'est un pari, et
        # que la fiche se pousse a la main en secours si Apple la refuse.
        "iphone-duo": "APP_IPHONE_DUO",
    },
    "MAC_OS": {
        "mac": "APP_DESKTOP",
    },
}

# Le texte de la fiche. Ici et non dans un formulaire : il se relit en diff,
# il se corrige en pull request, et il ne se perd pas.
FICHE = {
    "subtitle": "Le cosmos hébreu restitué",
    "description": (
        "La Bible ONT est une restitution française du corpus hébreu et araméen "
        "antique, fondée sur l'ontologie hébraïque fonctionnelle.\n\n"
        "Le cosmos hébreu n'est pas une usine. C'est un Temple.\n\n"
        "TROIS NIVEAUX, JAMAIS CONFONDUS\n\n"
        "Une restitution ne peut pas tout dire dans la même ligne. L'ONT sépare "
        "ce que l'hébreu dit, ce qu'il portait implicitement pour son lecteur, "
        "et le mot original avec sa translittération. Chaque niveau s'éteint "
        "d'un geste, pour lire le corps seul.\n\n"
        "LES INTRADUISIBLES RESTENT DEBOUT\n\n"
        "Elohim, neshamah, kavod, ruach. Ces mots ne sont pas traduits : les "
        "rendre coûterait ce qu'ils portent. Chacun a sa fiche, et chaque fiche "
        "montre où le terme paraît dans le corpus.\n\n"
        "UN CHANTIER OUVERT\n\n"
        f"{phrase()}. Le compte est public, et il est tenu par "
        "le corpus lui-même. Une unité verrouillée a été relue et validée ; une "
        "unité qui ne l'est pas est un brouillon, et le dit.\n\n"
        "HORS LIGNE\n\n"
        "Le texte est dans l'app. Il se met à jour tout seul quand une "
        "correction paraît, et il se lit sans réseau."
    ),
    # **Le seul champ qui se change sans repasser en revue.** Apple le met à
    # jour sur la fiche en vente, le jour même, sans build ni soumission —
    # c'est le seul. Tout le reste attend la prochaine version.
    #
    #   Un champ qui change sans revue est un champ qu'on peut corriger le
    #   jour où l'on voit qu'il ne va pas. Les autres, non.
    #
    # Il s'affiche en tête de la description, au-dessus de « plus ».
    "promotionalText": (
        "Un chantier ouvert, relu unité par unité. "
        "Ce qui est verrouillé a été validé ; ce qui ne l'est pas le dit."
    ),
    "keywords": "bible,hébreu,traduction,torah,araméen,exégèse,ONT,corpus,lexique",
    "supportUrl": "https://ontbible.com/fr/assistance",
    "marketingUrl": "https://ontbible.com",
}

# Les nouveautés, qui ne sont pas de la fiche mais de la **version**.
#
# Apple l'exige dès la deuxième version : une mise à jour sans note est
# refusée. Elle était posée à la main jusqu'ici, et une note posée à la main
# est une note qu'on oublie le soir où l'on soumet à 23 h.
#
#   La fiche décrit l'app ; les nouveautés décrivent ce qui a bougé. Les
#   mélanger ferait raconter la même chose à chaque version.
#
# Une version absente de ce tableau reçoit la ligne de repli — qui est vraie,
# et qui ne ment pas, plutôt qu'un texte inventé pour remplir.
NOUVEAUTES = {
    "1.0.8": (
        "Le corpus suit les corrections du chantier.\n"
        "Correctifs d'affichage sur les trois niveaux."
    ),
    "1.0.9": (
        "La Bible ONT arrive sur Mac.\n\n"
        "Le même corpus, la même lecture à trois niveaux, hors ligne.\n"
        "Les surlignages et la position de lecture suivent le compte, "
        "d'un appareil à l'autre."
    ),
    "1.0.10": (
        "Choisissez votre nom d'usage.\n\n"
        "Un @ à vous, vérifié pendant que vous l'écrivez, et qui vous "
        "identifie partout — sur l'iPhone, sur le Mac, sur le site.\n"
        "Votre profil suit désormais le compte d'un appareil à l'autre."
    ),
}

REPLI = "Corrections du corpus et de l'affichage."

# Les longueurs qu'Apple impose, par champ.
#
# **Un dépassement est refusé sans être expliqué.** L'API rend un 409 dont le
# message ne nomme ni le champ ni la limite, et l'on cherche alors dans six
# textes lequel a grossi. On mesure donc avant d'envoyer.
#
#   Mieux vaut un refus qui nomme le champ qu'un refus d'Apple qui ne nomme
#   rien.
LIMITES = {
    "subtitle": 30,
    "promotionalText": 170,
    "keywords": 100,
    "description": 4000,
    "whatsNew": 4000,
}


def mesurer(textes: dict) -> None:
    """Refuser un texte trop long, en nommant le champ et l'excédent."""
    trop = [
        f"{champ} : {len(textes[champ])} caractères pour {limite} permis "
        f"(+{len(textes[champ]) - limite})"
        for champ, limite in LIMITES.items()
        if champ in textes and len(textes[champ]) > limite
    ]
    if trop:
        raise SystemExit("Texte trop long :\n  " + "\n  ".join(trop))


def numero_du_projet() -> str:
    """La version publique, lue là où elle fait déjà foi.

    `CFBundleShortVersionString` d'`app/project.yml` est le numéro que porte le
    binaire ; c'est lui qu'App Store Connect doit trouver en face. L'écrire une
    seconde fois ici, c'est se garantir qu'un jour la fiche préparera une
    version que personne ne construit.
    """
    trouve = re.search(
        r'CFBundleShortVersionString:\s*"([^"]+)"', PROJET.read_text(encoding="utf8")
    )
    if not trouve:
        raise SystemExit(f"CFBundleShortVersionString introuvable dans {PROJET}")
    return trouve.group(1)


def version_a_remplir(c: Client, app: str, plateforme: str) -> str | None:
    """La version en préparation — reprise si elle existe, créée sinon.

    Une version déjà en vente n'est plus modifiable. Tant que la suivante
    n'existe pas, la fiche n'a nulle part où se poser, et la chaîne s'arrêtait
    ici sur un message demandant d'aller cliquer dans l'interface web.
    `soumettre.py` avait déjà tranché dans l'autre sens pour la même raison.
    """
    # **Filtré par plateforme, et le filtre est écrit à l'envers.**
    #
    # L'achat universel range les versions des deux plateformes dans la même
    # collection. Le 31 août 2026, l'ajout de la plateforme macOS a créé une
    # version « 1.0 » en `PREPARE_FOR_SUBMISSION` — donc modifiable — pendant
    # que l'iOS était `READY_FOR_SALE` et ne l'était plus. Sans ce filtre, la
    # fiche de l'iPhone se serait écrite sur la version du Mac : description,
    # mots-clés et captures.
    #
    # « Garder ce qui ne contredit pas » plutôt que « garder ce qui
    # correspond » : si Apple cessait de rendre `platform`, la seconde forme
    # viderait la liste et l'on créerait une version de plus à chaque passage.
    toutes = [
        v for v in c.get(f"apps/{app}/appStoreVersions", limit=50)["data"]
        if v["attributes"].get("platform", plateforme) == plateforme
    ]
    numero = numero_du_projet()

    # **On ne reprend une version que si elle porte LE BON NUMÉRO.**
    #
    # La version précédente reprenait n'importe quelle version modifiable, sans
    # regarder son `versionString`. Le 4 décembre 2026 à 02h27, la fiche macOS
    # traînait un brouillon `1.0.8` jamais soumis ; le binaire disait `1.0.9`.
    # Le build s'est attaché à la mauvaise version, et Apple a répondu :
    #
    #     409 sur reviewSubmissionItems
    #     · appStoreVersions with id '…' is not in valid state.
    #       This resource cannot be reviewed.
    #
    # Le message ne nomme pas le numéro. On cherche donc l'erreur partout
    # ailleurs — c'est ce qui a coûté la fin de cette nuit-là.
    #
    #   Reprendre une fiche sans vérifier son numéro, c'est poser un binaire
    #   dans la mauvaise boîte. Apple refuse sans dire laquelle.
    #
    # **On renomme plutôt que de créer.** Un brouillon modifiable accepte un
    # nouveau `versionString`, et c'est ce qu'un humain fait dans l'interface.
    # Créer à côté laisserait deux brouillons pour la même plateforme — et le
    # prochain passage reprendrait l'un des deux, au hasard de l'ordre rendu.
    for v in toutes:
        if v["attributes"]["appStoreState"] not in MODIFIABLES:
            continue
        actuel = v["attributes"]["versionString"]
        etat = v["attributes"]["appStoreState"]
        if actuel == numero:
            print(f"  version {actuel} reprise ({etat})")
            return v["id"]
        c.patch(
            f"appStoreVersions/{v['id']}",
            {
                "data": {
                    "type": "appStoreVersions",
                    "id": v["id"],
                    "attributes": {"versionString": numero},
                }
            },
        )
        print(f"  version {actuel} → {numero}, reprise et renumérotée ({etat})")
        return v["id"]

    # **Aucune version modifiable, et le numéro du projet est déjà pris.**
    #
    # C'est l'état normal juste après une mise en vente : 1.0.9 est partie
    # chez Apple, elle est `READY_FOR_SALE`, et le projet porte toujours
    # 1.0.9 parce que personne n'a encore ouvert la suivante.
    #
    # Le script créait alors une version qui existe, et Apple répondait :
    #
    #     409 sur appStoreVersions
    #     · The provided entity includes an attribute with a value that has
    #       already been used
    #
    # Le message ne nomme ni le champ ni la valeur. Le 8 décembre 2026, ça a
    # tué le job — et emporté avec lui la vitrine et l'étiquette
    # d'accessibilité, qui ne dépendent pourtant d'aucune version.
    #
    #   Une fiche qui n'a nulle part où se poser n'est pas une erreur, c'est
    #   un état. On le dit, et on rend la main.
    deja = next((v for v in toutes
                 if v["attributes"]["versionString"] == numero), None)
    if deja is not None:
        print(f"  version {numero} existe déjà et n'est pas modifiable "
              f"({deja['attributes']['appStoreState']})")
        print("  rien à poser sur la version — bump le numéro dans "
              "app/project.yml pour ouvrir la suivante")
        return None

    cree = c.post(
        "appStoreVersions",
        {
            "data": {
                "type": "appStoreVersions",
                "attributes": {
                    "platform": plateforme,
                    "versionString": numero,
                    "releaseType": "AFTER_APPROVAL",
                },
                "relationships": {"app": {"data": {"type": "apps", "id": app}}},
            }
        },
    )
    print(f"  version {numero} créée")
    return cree["data"]["id"]


def televerser_captures(c: Client, version: str, plateforme: str) -> None:
    """Les captures, réservées puis poussées puis validées.

    Apple ne prend pas un fichier d'un coup : on **réserve** une place en
    annonçant le nom et la taille, il rend une adresse et une méthode, on y
    pousse les octets, puis on **valide** avec l'empreinte MD5. Sans cette
    dernière étape, l'image reste en attente et n'apparaît nulle part — sans
    qu'aucune erreur ne le dise.

    ## Pourquoi on supprime avant d'envoyer

    Une version en préparation **hérite des captures de la précédente**. Créer
    un jeu pour un format qui en a déjà un ne le remplace pas : selon les cas
    Apple refuse, ou empile un second jeu et sert l'ancien. Le script partait
    du cas de la 1.0, où la fiche était vierge, et ne pouvait donc pas
    fonctionner deux fois — ce qui est précisément ce qu'on lui demande, les
    captures se refaisant à chaque changement visuel.
    """
    # La langue se nomme, elle ne se prend pas par position — même motif que
    # `bibliotheque.ou_poser`, et même raison : Apple ne garantit pas l'ordre.
    loc = localisation(c, version)

    existants = c.get(f"appStoreVersionLocalizations/{loc}/appScreenshotSets")["data"]

    for dossier, format_apple in FORMATS[plateforme].items():
        images = sorted((CAPTURES / dossier).glob("*.png"))
        if not images:
            print(f"  {dossier} : aucune capture, sauté")
            continue

        for ancien in existants:
            if ancien["attributes"]["screenshotDisplayType"] == format_apple:
                c.delete(f"appScreenshotSets/{ancien['id']}")
                print(f"  {dossier} : ancien jeu supprimé")

        jeu = c.post(
            "appScreenshotSets",
            {
                "data": {
                    "type": "appScreenshotSets",
                    "attributes": {"screenshotDisplayType": format_apple},
                    "relationships": {
                        "appStoreVersionLocalization": {
                            "data": {
                                "type": "appStoreVersionLocalizations",
                                "id": loc,
                            }
                        }
                    },
                }
            },
        )["data"]["id"]

        for image in images:
            octets = image.read_bytes()
            reserve = c.post(
                "appScreenshots",
                {
                    "data": {
                        "type": "appScreenshots",
                        "attributes": {
                            "fileName": image.name,
                            "fileSize": len(octets),
                        },
                        "relationships": {
                            "appScreenshotSet": {
                                "data": {"type": "appScreenshotSets", "id": jeu}
                            }
                        },
                    }
                },
            )["data"]

            for morceau in reserve["attributes"]["uploadOperations"]:
                requests.request(
                    morceau["method"],
                    morceau["url"],
                    headers={h["name"]: h["value"] for h in morceau["requestHeaders"]},
                    data=octets[morceau["offset"] : morceau["offset"] + morceau["length"]],
                    timeout=120,
                ).raise_for_status()

            c.patch(
                f"appScreenshots/{reserve['id']}",
                {
                    "data": {
                        "type": "appScreenshots",
                        "id": reserve["id"],
                        "attributes": {
                            "uploaded": True,
                            "sourceFileChecksum": hashlib.md5(octets).hexdigest(),
                        },
                    }
                },
            )
            print(f"  {dossier}/{image.name} téléversée")


def main() -> None:
    arguments = argparse.ArgumentParser()
    arguments.add_argument("--captures", action="store_true", help="téléverser les captures")
    arguments.add_argument("--plateforme", default=os.environ.get("PLATEFORME", "IOS"),
                           choices=sorted(FORMATS), help="IOS ou MAC_OS")
    options = arguments.parse_args()
    plateforme = options.plateforme
    print(f"  plateforme {plateforme}")

    c = Client()
    app = application(c)
    print(f"  app {app}")

    # Le texte, sur la localisation française de la version en préparation.
    version = version_a_remplir(c, app, plateforme)

    # **Le texte et les captures n'existent que s'il y a une version.**
    # Le sous-titre, plus bas, vit sur `appInfoLocalizations` — au niveau
    # de l'app — et continue donc même sans elle.
    if version is None:
        print("  texte et captures : sautés, aucune version en préparation")
    else:
        # Les nouveautés de CETTE version, et non celles de la dernière écrite.
        numero = numero_du_projet()
        nouveautes = NOUVEAUTES.get(numero, REPLI)
        if numero not in NOUVEAUTES:
            print(f"  nouveautés : {numero} n'est pas au tableau, repli employé")

        sur_la_version = {k: v for k, v in FICHE.items() if k != "subtitle"}
        sur_la_version["whatsNew"] = nouveautes

        # **Avant d'envoyer, pas après.** Un refus d'Apple ne nomme pas le champ.
        mesurer({**sur_la_version, "subtitle": FICHE["subtitle"]})

        loc = c.get(f"appStoreVersions/{version}/appStoreVersionLocalizations")["data"][0]
        c.patch(
            f"appStoreVersionLocalizations/{loc['id']}",
            {
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "id": loc["id"],
                    "attributes": sur_la_version,
                }
            },
        )
        print("  description, mots-clés, adresses, texte promotionnel "
              "et nouveautés posés")

    # Le sous-titre vit sur `appInfoLocalizations`, pas sur la version : il ne
    # change pas d'une version à l'autre.
    #
    # **On ne le pose que sur une fiche modifiable.** Le script prenait la
    # première venue à défaut d'en trouver une en préparation — c'est-à-dire
    # celle de la version *en vente*, qu'Apple verrouille. Il rendait alors
    # 409 « The field 'subtitle' can not be modified in the current state », et
    # mourait là : avant de téléverser les captures, qui sont pourtant la
    # raison d'être de l'appel. Une étape facultative ne doit pas emporter
    # celles qui la suivent.
    infos = c.get(f"apps/{app}/appInfos")["data"]
    modifiable = next(
        (i for i in infos if i["attributes"]["appStoreState"] in MODIFIABLES), None
    )
    if modifiable is None:
        print("  sous-titre : aucune fiche modifiable, sauté")
    else:
        info_loc = c.get(f"appInfos/{modifiable['id']}/appInfoLocalizations")["data"][0]
        c.patch(
            f"appInfoLocalizations/{info_loc['id']}",
            {
                "data": {
                    "type": "appInfoLocalizations",
                    "id": info_loc["id"],
                    "attributes": {
                        "subtitle": FICHE["subtitle"],
                        "privacyPolicyUrl": "https://ontbible.com/fr/confidentialite",
                    },
                }
            },
        )
        print("  sous-titre et politique de confidentialité posés")

    # Les droits sur le contenu. La traduction est celle de l'auteur : l'app ne
    # montre aucun contenu de tiers.
    c.patch(
        f"apps/{app}",
        {
            "data": {
                "type": "apps",
                "id": app,
                "attributes": {
                    "contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"
                },
            }
        },
    )
    print("  droits sur le contenu déclarés")

    # Les captures vivent sur la VERSION : sans elle, il n'y a nulle part où
    # les poser. On le dit plutôt que de passer `None` à une fonction qui
    # construirait une URL avec « None » dedans et recevrait un 404 opaque.
    if options.captures and version is not None:
        televerser_captures(c, version, plateforme)
    elif options.captures:
        print("  captures : sautées, aucune version en préparation")

    print(
        "\n  Restent à faire à la main, l'API d'Apple ne les expose pas :\n"
        "    · les étiquettes de confidentialité (Trust & Safety → App Privacy)\n"
        "    · le statut de commerçant (Business → Trader Status)"
    )


if __name__ == "__main__":
    sys.exit(main())
