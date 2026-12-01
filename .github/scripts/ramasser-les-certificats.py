"""Révoquer les certificats jetables qu'une livraison passée a laissés.

    python3 ramasser-les-certificats.py

Apple plafonne à vingt les certificats de développement d'une équipe. Chaque
livraison en crée un par `xcodebuild -allowProvisioningUpdates`, et un job
interrompu — annulation, panne de runner, dépassement de temps — laisse le sien
derrière lui. Sans ménage, le plafond revient et plus aucune livraison ne signe.

## Pourquoi ce script n'est plus dans le YAML

Il y était en ligne, dans `livraison.yml`. Un script inline n'est ni éprouvé ni
relu : celui-ci a révoqué pendant des mois des certificats qui n'étaient pas les
siens sans que personne le voie. ==Un `DELETE` qui réussit est un succès.==

## Le défaut qu'il corrige, et pourquoi la garde d'avant ne pouvait pas le voir

Il révoquait tout certificat nommé exactement `Apple Development: Created via
API`. **Ce filtre porte sur le compte, pas sur le dépôt** — or Pinkha livre sous
la même équipe `N49VNC2G57`.

Le fichier justifiait son innocuité ainsi :

> « La concurrence de ce workflow est sérialisée (`group: testflight`), donc
>   aucune autre livraison ne peut être en train d'utiliser celui qu'on révoque. »

C'était vrai quand un seul dépôt livrait. ==Un `concurrency` group ne sérialise
qu'à l'intérieur de son dépôt== — il n'a aucune prise sur un autre. Et la garde
ne rougira jamais, puisqu'une révocation réussit toujours.

## Le critère retenu : l'âge, que l'objet porte par l'autre bout

On ne choisit pas le nom — c'est Apple qui le pose. Un correctif par le nom
aurait supposé qu'on contrôle un champ qu'on subit.

L'API ne rend **pas** de date de création : les attributs d'un `Certificate`
sont `name`, `certificateType`, `displayName`, `serialNumber`, `platform`,
`expirationDate`, `certificateContent`, `isActivated`. Une seule date.

Mais la validité d'un certificat de développement Apple est **fixe**, mesurée
sur trois certificats réels du trousseau — `Apple Development` ×2 et
`Apple Distribution` : **365,000 jours**, à la seconde près.

    date de création = expirationDate − 365 jours

Un orphelin est le déchet d'un run passé ; un certificat créé il y a deux
minutes appartient peut-être à une livraison **en cours**, ici ou ailleurs. On
ne révoque donc que ce qui a plus d'une heure.

## Pourquoi une heure

Mesuré sur six runs : la compilation et la signature — les seuls moments où le
certificat sert — prennent de six à neuf minutes. Jamais plus de quinze. Une
heure donne **quatre fois** le pire cas observé.

Et dans l'autre sens, puisque trop long ramènerait le plafond : les livraisons
sont sérialisées et durent ~10 minutes, donc ONT ne peut en laisser que six en
une heure. Le plafond est à vingt. Deux heures passeraient aussi — je ne vois
pas ce que la marge achèterait.

## Ce qu'il fait quand il ne sait pas

**Il ne révoque pas.** Une date illisible, absente ou future laisse le
certificat en place : le coût d'un orphelin de plus est une place sur vingt, le
coût d'une révocation fautive est une livraison cassée chez quelqu'un qui ne
saura pas pourquoi.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

import jwt

#: Le nom qu'**Apple** donne aux certificats créés par l'API. On ne le choisit
#: pas : `xcodebuild -allowProvisioningUpdates` le crée, Apple le nomme.
JETABLE = "Apple Development: Created via API"

#: La validité d'un certificat de développement, mesurée et non supposée.
VALIDITE = timedelta(days=365)

#: L'âge à partir duquel un certificat jetable est un déchet, et non le
#: certificat d'une livraison en cours — ici ou dans un autre dépôt.
AGE_MINIMAL = timedelta(hours=1)

RACINE = "https://api.appstoreconnect.apple.com/v1"


def jeton() -> str:
    return jwt.encode(
        {
            "iss": os.environ["ASC_ISSUER_ID"],
            "exp": int(time.time()) + 600,
            "aud": "appstoreconnect-v1",
        },
        os.environ["ASC_PRIVATE_KEY"],
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def naissance(expiration: str | None) -> datetime | None:
    """La date de création, déduite de l'expiration.

    Rend `None` sur tout ce qu'on ne sait pas lire — et l'appelant garde alors
    le certificat. `fromisoformat` accepte le `Z` final depuis Python 3.11 ;
    on le remplace quand même, pour que ce script tourne sur un runner plus
    ancien sans se taire d'une façon qui ressemblerait à « pas d'orphelin ».
    """
    if not expiration:
        return None
    try:
        quand = datetime.fromisoformat(expiration.replace("Z", "+00:00"))
    except ValueError:
        return None
    if quand.tzinfo is None:
        quand = quand.replace(tzinfo=timezone.utc)
    return quand - VALIDITE


def a_ramasser(certificat: dict, maintenant: datetime) -> tuple[bool, str]:
    """Faut-il révoquer ce certificat, et pourquoi.

    Rend aussi le motif : un ménage qui ne dit pas ce qu'il épargne laisse
    croire qu'il n'a rien vu.
    """
    attributs = certificat.get("attributes", {})
    if attributs.get("name") != JETABLE:
        return False, "nominatif"

    ne_le = naissance(attributs.get("expirationDate"))
    if ne_le is None:
        return False, "date illisible — gardé par précaution"

    age = maintenant - ne_le
    if age < timedelta(0):
        return False, "créé dans le futur — gardé par précaution"
    if age < AGE_MINIMAL:
        minutes = int(age.total_seconds() // 60)
        return False, f"créé il y a {minutes} min — peut-être une livraison en cours"
    return True, f"orphelin de {int(age.total_seconds() // 3600)} h"


def main() -> int:
    entetes = {"Authorization": f"Bearer {jeton()}"}
    requete = urllib.request.Request(
        f"{RACINE}/certificates?filter[certificateType]=DEVELOPMENT&limit=200",
        headers=entetes,
    )
    try:
        with urllib.request.urlopen(requete) as r:
            corps = json.load(r)
    except urllib.error.HTTPError as e:
        # On n'arrête pas la livraison pour un ménage : le plafond n'est
        # peut-être pas atteint, et l'archive dira elle-même s'il l'est.
        print(f"::warning::lecture des certificats impossible (HTTP {e.code}) — on continue")
        return 0

    maintenant = datetime.now(timezone.utc)
    a_revoquer, epargnes = [], []
    for certificat in corps.get("data", []):
        oui, motif = a_ramasser(certificat, maintenant)
        (a_revoquer if oui else epargnes).append((certificat, motif))

    print(f"{len(a_revoquer)} à révoquer, {len(epargnes)} gardé(s)")
    for certificat, motif in epargnes:
        print(f"  gardé {certificat['id']} — {motif}")

    for certificat, motif in a_revoquer:
        identifiant = certificat["id"]
        suppression = urllib.request.Request(
            f"{RACINE}/certificates/{identifiant}", headers=entetes, method="DELETE"
        )
        try:
            urllib.request.urlopen(suppression)
            print(f"  révoqué {identifiant} — {motif}")
        except urllib.error.HTTPError as e:
            print(f"::warning::  {identifiant} non révoqué (HTTP {e.code})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
