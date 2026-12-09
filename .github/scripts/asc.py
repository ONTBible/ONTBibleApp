"""Ce que les livraisons partagent avec App Store Connect.

Deux scripts parlent à cette API — `beta.py` pour la bêta externe, et
`soumettre.py` pour la revue de l'App Store. Ils ont en commun l'authentification,
la lecture des erreurs d'Apple et l'attente du build. Recopier ces trois choses
dans les deux fichiers les ferait diverger à la première correction, et une
divergence sur la signature d'un jeton ne se voit qu'en production.
"""

import os
import time
from datetime import datetime, timedelta, timezone

import jwt
import requests

API = "https://api.appstoreconnect.apple.com/v1"
BUNDLE = "com.labibleont.ONT"


#: La durée de vie d'un jeton, **imposée par Apple** et non choisie.
#:
#: L'API refuse un `exp` à plus de vingt minutes. Ce n'est donc pas un réglage
#: qu'on peut monter pour couvrir une attente plus longue — c'est le plafond.
#: Le docstring disait « il n'y a aucune raison d'aller au maximum autorisé »
#: tout en y allant : une phrase qui se contredit elle-même, et qui aurait
#: envoyé le prochain lecteur chercher une marge qui n'existe pas.
VIE_DU_JETON = timedelta(minutes=20)

#: On reforge avec cette avance, pour qu'une requête partie juste avant
#: l'échéance n'arrive pas après.
MARGE = timedelta(minutes=2)

#: L'attente d'un build chez Apple : soixante tours de trente secondes.
#:
#: **Nommées plutôt qu'écrites dans la boucle**, parce qu'une épreuve les
#: compare à `VIE_DU_JETON` — l'attente doit la dépasser, sinon le
#: renouvellement serait devenu inutile et l'épreuve cesserait de mesurer.
#: Elle les lisait par expression régulière dans le source ; le premier
#: remaniement de la boucle l'a cassée. ==Un contrôle qui lit du code au lieu
#: d'une valeur mesure la façon d'écrire, pas ce qui est écrit.==
# **Quatre-vingt-dix minutes, et non trente.**
#
# Trente suffisaient tant que la chaine ne servait qu'iOS, dont les builds sont
# traites en cinq a quinze minutes. Le 3 decembre 2026, la PREMIERE soumission
# macOS du projet s'y est arretee : le build 261203.1845 etait televerse et
# valide, Apple ne l'avait simplement pas fini de traiter.
#
# Apple ne promet aucun delai. Une premiere parution sur une plateforme neuve
# demande davantage — validation des entitlements, de la signature, du bundle
# entier — et sa file varie avec sa charge.
#
# > Un delai calibre sur le cas habituel echoue sur le cas inhabituel. Et le
# > premier passage est toujours inhabituel.
#
# **Ce que l'attente coute, mesure :** `soumettre` tourne sur `ubuntu-latest`,
# facture au coefficient 1 — contre 10 pour macOS. Attendre une heure de plus
# y coute moins qu'une minute de compilation sur un Mac.
#
# **Le plafond reel n'est donc pas ici** : c'est `timeout-minutes` du job, dans
# `livraison.yml`. Il est monte a 150 dans le meme changement — un delai
# d'attente plus long que le job qui le porte mourrait d'une autre mort, et
# moins claire. C'est exactement la forme du defaut corrige la veille, ou un
# jeton de vingt minutes gardait une attente de trente.
TOURS = 180
PAUSE = timedelta(seconds=30)


def jeton() -> str:
    """Le jeton JWT qu'attend App Store Connect.

    Vingt minutes de validité — le maximum qu'Apple accepte. Voir
    `VIE_DU_JETON`, et `Client.entetes` pour ce que cette limite impose.
    """
    maintenant = datetime.now(timezone.utc)
    return jwt.encode(
        {
            "iss": os.environ["ASC_ISSUER_ID"],
            "iat": int(maintenant.timestamp()),
            "exp": int((maintenant + VIE_DU_JETON).timestamp()),
            "aud": "appstoreconnect-v1",
        },
        os.environ["ASC_PRIVATE_KEY"],
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"]},
    )


def detailler(reponse) -> str:
    """Les erreurs d'Apple, lisibles.

    Elles arrivent en JSON et portent le champ fautif dans `source.pointer` —
    la seule information qui dise quoi corriger. Rendre `r.text` brut oblige à
    le déchiffrer à l'œil dans un journal de CI.
    """
    try:
        erreurs = reponse.json().get("errors", [])
    except ValueError:
        return reponse.text
    lignes = []
    for e in erreurs:
        champ = (e.get("source") or {}).get("pointer", "")
        lignes.append(f"  · {e.get('title')} — {e.get('detail')}"
                      + (f"  [{champ}]" if champ else ""))
    return "\n".join(lignes) or reponse.text


class Client:
    """Le client d'App Store Connect, et son jeton qui se renouvelle.

    ## Pourquoi il se renouvelle, et ce que ça répare

    Le jeton était forgé **une fois**, à la construction. Toute attente plus
    longue que sa vie — vingt minutes, le plafond d'Apple — mourait donc en
    `401 Unauthorized`.

    `attendre_le_build` boucle soixante fois à trente secondes : **trente
    minutes**. Son message de fin — « Le build n'était pas prêt après trente
    minutes » — ne pouvait donc **jamais** s'afficher. ==Du code mort qui a la
    forme d'une garde.==

    Mesuré le 1er décembre 2026, run 46656397690 : `soumettre (MAC_OS)` a tourné
    vingt-deux minutes et s'est arrêté sur un `401` à `/v1/builds`.

    ## Ce qui rend ce défaut cher n'est pas qu'il casse, c'est qui il accuse

    Un `401` désigne les identifiants. Ils étaient valides — `soumettre (IOS)`
    avait réussi avec la même clé huit minutes plus tôt. ==Celui qui déboguera
    ça ira fouiller le secret ASC et ne trouvera rien.==

    ## Pourquoi renouveler plutôt que raccourcir l'attente

    Ramener la boucle sous vingt minutes aurait aussi fait taire le `401`, et
    perdu ce que l'attente protège : Apple met parfois plus de vingt minutes à
    traiter un build, et l'abandon coûte une place de quota. ==On répare
    l'authentification, pas l'horloge qu'elle empêchait de tenir.==
    """

    def __init__(self) -> None:
        self.session = requests.Session()
        self._forge()

    def _forge(self) -> None:
        self._echeance = datetime.now(timezone.utc) + VIE_DU_JETON
        self.session.headers["Authorization"] = f"Bearer {jeton()}"

    def entetes(self) -> None:
        """Reforge le jeton si son échéance approche.

        Appelée avant **chaque** requête, et non seulement dans la boucle
        d'attente : `soumettre.py` enchaîne des `post` qui peuvent tomber de
        l'autre côté de l'échéance, et un renouvellement qui ne couvrirait que
        le cas connu laisserait les autres au même endroit.
        """
        if datetime.now(timezone.utc) + MARGE >= self._echeance:
            print("  jeton renouvelé")
            self._forge()

    def get(self, chemin: str, **params) -> dict:
        self.entetes()
        r = self.session.get(f"{API}/{chemin}", params=params, timeout=30)
        r.raise_for_status()
        return r.json()

    def post(
        self,
        chemin: str,
        corps: dict,
        tolerer: tuple[int, ...] = (),
        tolerer_si: tuple[str, ...] = (),
    ) -> dict:
        """`tolerer` nomme les codes d'échec qui ne sont pas des échecs.

        Apple rend 409 quand on redemande ce qu'il a déjà — une soumission de
        bêta pour un build qu'il a déjà vu, par exemple. Ce n'est pas une
        erreur : c'est l'état voulu, atteint plus tôt. Sans cette porte, une
        relance du workflow échouerait pour avoir réussi.

        `tolerer_si` fait la même chose, mais **sur le motif** : le code seul ne
        suffit pas toujours à distinguer une file d'attente d'une vraie
        malfaçon. Un 422 dit aussi bien « un autre build est déjà en revue »,
        qui se résout tout seul, que « il manque une information de test », qui
        ne se résout jamais. Tolérer le code entier masquerait la seconde.
        """
        self.entetes()
        r = self.session.post(f"{API}/{chemin}", json=corps, timeout=30)
        if r.status_code in tolerer:
            return {}
        if r.status_code >= 400:
            motif = detailler(r)
            if any(m in motif for m in tolerer_si):
                print(f"  toléré — {motif.strip()}")
                return {}
            raise SystemExit(f"{r.status_code} sur {chemin} :\n{motif}")
        # Une relation créée rend 204 : appeler `.json()` dessus lèverait.
        return r.json() if r.content else {}

    def patch(self, chemin: str, corps: dict) -> dict:
        self.entetes()
        r = self.session.patch(f"{API}/{chemin}", json=corps, timeout=30)
        if r.status_code >= 400:
            raise SystemExit(f"{r.status_code} sur {chemin} :\n{detailler(r)}")
        return r.json() if r.content else {}

    def delete(self, chemin: str) -> None:
        """404 est toléré : l'objet qu'on voulait absent l'est déjà."""
        self.entetes()
        r = self.session.delete(f"{API}/{chemin}", timeout=30)
        if r.status_code == 404:
            return
        if r.status_code >= 400:
            raise SystemExit(f"{r.status_code} sur {chemin} :\n{detailler(r)}")


def application(client: Client) -> str:
    """L'identifiant de l'app, depuis son bundle."""
    apps = client.get("apps", **{"filter[bundleId]": BUNDLE})["data"]
    if not apps:
        raise SystemExit(
            f"Aucune app pour {BUNDLE}. La fiche doit exister dans App Store "
            "Connect — c'est l'étape zéro, et elle se fait à la main."
        )
    return apps[0]["id"]


# La langue dont la fiche fait foi, et son nom de variable pour en changer.
#
# **Lue a l'appel, pas au chargement du module.** Une constante calculee a
# l'import fige la valeur qu'avait l'environnement quand Python a lu le
# fichier : la CI, qui pose ses variables avant de lancer le processus, n'y
# verrait rien — mais une epreuve qui pose `ONT_LOCALE` autour d'un appel
# n'aurait aucun effet, et l'on croirait tenir un reglage qu'on ne peut pas
# eprouver. Un reglage qu'aucune epreuve ne peut atteindre n'est pas un
# reglage, c'est une valeur en dur avec un nom de variable.
LANGUE_PAR_DEFAUT = "fr-FR"


def langue() -> str:
    """La langue qui fait foi : `ONT_LOCALE`, sinon le francais."""
    return os.environ.get("ONT_LOCALE") or LANGUE_PAR_DEFAUT


def localisation(client: Client, version: str) -> str:
    """La localisation de `version` dans la langue qui fait foi.

    ## Le defaut que cette fonction existe pour supprimer

    Deux endroits ecrivaient, chacun de son cote :

        locs = client.get(f"appStoreVersions/{version}/appStoreVersionLocalizations")
        return locs["data"][0]["id"]

    et tous deux portaient au-dessus un commentaire qui nommait le francais.

        ce que le commentaire promettait     fr-FR
        ce que le code prenait               l'element 0 du tableau d'Apple

    **Apple ne garantit aucun ordre.** Tant que la fiche n'a qu'une langue,
    les deux coincident et personne ne voit rien ; le jour d'une seconde, un
    en-tete se pose sur la mauvaise page **et le run reste vert**, puisque
    poser a reussi. C'est la silhouette exacte de « ca fait trois versions
    que je relance et je ne vois rien arriver ».

      Un commentaire qui nomme une langue que le code ne selectionne pas se
      relit sans qu'on le remarque.

    Trouve par la session Pinkha depuis son depot — ou le defaut ne mord pas,
    sa fiche n'ayant qu'une langue — et confirme ici le 9 decembre 2026.

    ## Pourquoi on refuse plutot que de retomber sur le premier

    Un repli silencieux (`par_code.get(LANGUE) or locs[0]`) reintroduit
    exactement ce qu'on retire : le code choisirait encore une langue que
    personne n'a nommee. **Nommer un index ne suffit pas ; il faut decider ce
    qu'on fait quand la langue manque.** Ici : on s'arrete, et l'on dit
    laquelle on cherchait et lesquelles existent — avec le remede dans la
    phrase, puisque `ONT_LOCALE` le repare sans toucher au code.

    ## Et l'on imprime toujours ce qu'on a trouve

    Au moment ou cette fonction est ecrite, **personne ne sait combien de
    langues porte la fiche** : aucune cle d'API n'est sur la machine, et les
    runs passes n'ont rien dit de ce qu'ils choisissaient. La ligne
    `localisations : …` coute un `print` et ferme cette question au premier
    passage — pour ce run-ci comme pour celui de l'annee prochaine.
    """
    attendue = langue()
    locs = client.get(
        f"appStoreVersions/{version}/appStoreVersionLocalizations"
    )["data"]
    codes = {
        l["attributes"].get("locale"): l["id"]
        for l in locs
        if l["attributes"].get("locale")
    }
    print(f"  localisations : {', '.join(sorted(codes)) or 'aucune'}")
    if attendue in codes:
        return codes[attendue]
    raise SystemExit(
        f"Aucune localisation {attendue} sur cette version. "
        f"Elle en porte {len(codes)} : {', '.join(sorted(codes)) or 'aucune'}. "
        "Ajouter la langue dans App Store Connect, ou poser ONT_LOCALE sur "
        "celle qui fait foi — et surtout ne pas prendre la premiere venue : "
        "c'est le defaut que cette fonction remplace."
    )


def attendre_le_build(
    client: Client, app: str, numero: str, plateforme: str = "IOS"
) -> str:
    """Le build, attendu jusqu'à ce qu'Apple l'ait traité.

    Le téléversement ne suffit pas : Apple le déchiffre, le valide et l'indexe,
    ce qui prend de cinq à trente minutes. Tant qu'il n'est pas `VALID`, on ne
    peut ni le rattacher à un groupe ni le soumettre.

    ## Pourquoi la plateforme est un filtre et non un détail

    L'app est en **achat universel** : `com.labibleont.ONT` est le même
    identifiant sur l'iPhone et sur le Mac, donc une seule fiche App Store
    Connect porte les builds des deux. Et le numéro de build est **daté à la
    minute** — `250831.1430`. Les deux livraisons partant du même push, elles
    tombent dans la même minute dès que les deux chaînes vont à la même vitesse.

    Sans ce filtre, `filter[version]` rendrait alors deux builds et `limit: 1`
    en choisirait un au hasard : on attendrait l'iPhone en croyant attendre le
    Mac, on rattacherait le mauvais au groupe, et rien ne le dirait — les deux
    réponses sont `VALID`.

    `IOS` ou `MAC_OS`, les valeurs d'Apple.
    """
    # **Un build nommé à la main ne s'attend pas.**
    #
    # Quand `BUILD` vient d'un `workflow_dispatch`, il désigne un build qu'on
    # sait déjà chez Apple — on relance la soumission d'une livraison dont le
    # téléversement a réussi. S'il est absent, c'est une faute de frappe ou le
    # numéro d'un autre run, et ==attendre trente minutes pour l'apprendre est
    # trente minutes pour rien==.
    #
    # Le cas vient du 1er décembre 2026 : le job `mac` relancé seul a produit
    # `261201.2106` pendant que `soumettre` cherchait `261201.1327`. Vingt-trois
    # minutes à répéter « pas encore reçu » sur un build qui n'existait pas.
    tours = 1 if os.environ.get("BUILD_NOMME") else TOURS
    for tour in range(tours):
        builds = client.get(
            "builds",
            **{
                "filter[app]": app,
                "filter[version]": numero,
                "filter[preReleaseVersion.platform]": plateforme,
                "limit": 1,
            },
        )["data"]
        if builds:
            etat = builds[0]["attributes"]["processingState"]
            print(f"  build {numero} : {etat}")
            if etat == "VALID":
                return builds[0]["id"]
            if etat in ("FAILED", "INVALID"):
                raise SystemExit(f"Apple a rejeté le build {numero} : {etat}")
        else:
            print(f"  build {numero} : pas encore reçu")
        # **Pas de pause après le dernier tour.** Elle était inoffensive tant
        # que la boucle en faisait soixante — une demi-minute sur trente. Avec
        # un seul tour, elle devient la totalité du temps : l'épreuve du build
        # nommé a mis soixante secondes à constater une absence immédiate, et
        # c'est sa **durée** qui l'a trahie, pas son verdict.
        if tour + 1 < tours:
            time.sleep(PAUSE.total_seconds())

    if os.environ.get("BUILD_NOMME"):
        raise SystemExit(
            f"Le build {numero} n'existe pas chez Apple pour {plateforme}.\n"
            "  Il a été nommé à la main : vérifier le numéro dans le job qui l'a "
            "téléversé — il est daté AAMMJJ.hhmm, et relancer un seul job en "
            "produit un neuf."
        )

    raise SystemExit(
        f"Le build {numero} n'était pas prêt après "
        f"{int(TOURS * PAUSE.total_seconds() / 60)} minutes.\n"
        "  Il n'est pas perdu : il est chez Apple, téléversé. Relancer ce seul "
        "job le reprendra — sans recompiler, et sans changer son numéro.\n"
        "  Si l'attente se répète, regarder le courriel d'App Store Connect : "
        "un binaire refusé au traitement n'apparaît jamais, et aucune attente "
        "ne le fera venir."
    )
