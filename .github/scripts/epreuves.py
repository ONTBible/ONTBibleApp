"""Les épreuves des scripts de livraison, sans toucher à App Store Connect.

## Pourquoi un faux client plutôt qu'un appel réel

Ces scripts ne peuvent pas être éprouvés contre l'API : il faudrait une clé en
CI, et une épreuve qui livre pour se vérifier n'est pas une épreuve. Le faux
client rend ce qu'Apple rend — la **forme** des réponses, relevée sur des
appels réels — et ce qu'on mesure est la branche, pas le réseau.

Ce qu'elles couvrent est donc étroit et il faut le dire : **le choix d'un objet
parmi plusieurs**. C'est là que les deux vrais défauts du 31 août 2026 se
tenaient, et c'est ce qu'aucun `py_compile` n'attrape.

    python3 -m unittest discover -s .github/scripts -p 'epreuves*.py'
"""

import contextlib
import io
import os
import sys
import types
import unittest
from datetime import datetime, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import accessibilite
import asc
import beta
import fiche
import soumettre
import version_libre

# Le nom du fichier porte des tirets : on le charge par son chemin.
import importlib.util as _util

_spec = _util.spec_from_file_location(
    "ramasser", os.path.join(os.path.dirname(__file__), "ramasser-les-certificats.py")
)
ramasser = _util.module_from_spec(_spec)
_spec.loader.exec_module(ramasser)


class Reponse:
    """Ce que `requests` rend quand tout va bien."""
    status_code = 200

    def json(self):
        return {}


class FauxClient:
    """Un App Store Connect de papier.

    `reponses` associe un chemin — ou son suffixe — à ce que le vrai rendrait.
    Tout appel non prévu rend une collection vide plutôt que de lever : c'est ce
    que fait l'API pour une relation sans contenu, et une épreuve qui explose
    sur un chemin qu'elle n'a pas anticipé mesure sa propre incomplétude.
    """

    def __init__(self, reponses=None):
        self.reponses = reponses or {}
        self.demandes = []   # (chemin, paramètres)
        self.envois = []     # (chemin, corps)
        self.session = types.SimpleNamespace(patch=lambda *a, **k: Reponse())

    def _trouver(self, chemin):
        if chemin in self.reponses:
            return self.reponses[chemin]
        for cle, valeur in self.reponses.items():
            if chemin.endswith(cle):
                return valeur
        return {"data": []}

    def get(self, chemin, **params):
        self.demandes.append((chemin, params))
        return self._trouver(chemin)

    def post(self, chemin, corps, **k):
        self.envois.append((chemin, corps))
        return {"data": {"id": "cree", "attributes": {"state": "WAITING_FOR_REVIEW"}}}

    def patch(self, chemin, corps):
        self.envois.append((chemin, corps))
        return {"data": {"id": "modifie", "attributes": {"state": "WAITING_FOR_REVIEW"}}}


@contextlib.contextmanager
def env(**valeurs):
    """Les variables posées le temps d'une épreuve, et reprises après."""
    avant = {c: os.environ.get(c) for c in valeurs}
    os.environ.update({c: v for c, v in valeurs.items() if v is not None})
    try:
        yield
    finally:
        for c, v in avant.items():
            if v is None:
                os.environ.pop(c, None)
            else:
                os.environ[c] = v


def taire(fonction):
    """Ce que le script imprime, capté plutôt que déversé dans le rapport."""
    sortie = io.StringIO()
    with contextlib.redirect_stdout(sortie):
        fonction()
    return sortie.getvalue()


class LaRechercheDUnBuild(unittest.TestCase):
    """`attendre_le_build` — la plateforme doit être dans la requête."""

    def test_la_plateforme_est_demandee_a_apple(self):
        client = FauxClient({"builds": {"data": [
            {"id": "b-1", "attributes": {"processingState": "VALID"}}]}})

        asc.attendre_le_build(client, "app-1", "260831.1200", "MAC_OS")

        chemin, params = client.demandes[0]
        self.assertEqual(chemin, "builds")
        self.assertEqual(params.get("filter[preReleaseVersion.platform]"), "MAC_OS")

    def test_iOS_par_defaut(self):
        """Le défaut reconduit ce que faisait l'appel avant que le Mac existe.

        Un défaut qui change de comportement le jour où l'on ajoute un appelant
        est un défaut que personne ne relit.
        """
        client = FauxClient({"builds": {"data": [
            {"id": "b-1", "attributes": {"processingState": "VALID"}}]}})

        asc.attendre_le_build(client, "app-1", "260831.1200")

        self.assertEqual(
            client.demandes[0][1].get("filter[preReleaseVersion.platform]"), "IOS")


def groupe(nom, identifiant, interne=False):
    return {"id": identifiant,
            "attributes": {"name": nom, "isInternalGroup": interne}}


class LeChoixDUnGroupeDeTesteurs(unittest.TestCase):
    """`beta.py` — le groupe est cherché par son nom, qui peut être partagé."""

    def executer(self, groupes, plateforme="IOS"):
        client = FauxClient({"betaGroups": {"data": groupes}})
        beta.Client = lambda: client
        beta.application = lambda c: "app-1"
        beta.attendre_le_build = lambda c, a, n, p="IOS": "b-1"
        with env(BUILD="260831.1200", GROUPE_BETA="Dev",
                 NOTES_BETA="un sujet", PLATEFORME=plateforme):
            return taire(beta.main), client

    def test_un_seul_groupe_le_build_est_rattache(self):
        texte, client = self.executer([groupe("Dev", "g-1")])
        self.assertIn("rattaché", texte)
        self.assertTrue(
            any("relationships/builds" in c for c, _ in client.envois),
            "le build devrait être rattaché au groupe")

    def test_aucun_groupe_les_noms_existants_sont_nommes(self):
        with self.assertRaises(SystemExit) as bilan:
            self.executer([groupe("Beta", "g-2")])
        self.assertIn("Beta", str(bilan.exception))

    def test_deux_homonymes_le_script_refuse_de_choisir(self):
        """Le cas que l'achat universel rend possible.

        Si App Store Connect range ses groupes par plateforme, deux « Dev »
        coexistent. Prendre le premier rattacherait le build du Mac au groupe
        de l'iPhone — sans un mot, les deux étant valides.
        """
        with self.assertRaises(SystemExit) as bilan:
            self.executer([groupe("Dev", "g-ios"), groupe("Dev", "g-mac")])
        message = str(bilan.exception)
        self.assertIn("g-ios", message)
        self.assertIn("g-mac", message)


# L'état réel de la fiche « La Bible ONT » au 31 août 2026, une heure après que
# la plateforme macOS y a été ajoutée. C'est ce qui a armé le défaut ci-dessous.
FICHE_A_DEUX_PLATEFORMES = [
    {"id": "v-ios-104", "attributes": {"platform": "IOS", "versionString": "1.0.4",
                                       "appStoreState": "READY_FOR_SALE"}},
    {"id": "v-mac-10", "attributes": {"platform": "MAC_OS", "versionString": "1.0",
                                      "appStoreState": "PREPARE_FOR_SUBMISSION"}},
]


class LeChoixDUneVersionDeLaFiche(unittest.TestCase):
    """`soumettre.py` — une fiche en achat universel porte deux plateformes."""

    def executer(self, versions, plateforme):
        client = FauxClient({
            "appStoreVersions": {"data": versions},
            "appStoreReviewDetail": {"data": {"id": "d-1",
                                              "attributes": {"notes": "déjà écrites"}}},
            # **Une capture, pour franchir la garde du 12 septembre 2026.**
            #
            # Ces quatre épreuves ont rougi quand elle a été posée : leur faux
            # client ne portait aucune capture, la garde arrêtait donc `main`
            # avant le choix de version — ce qu'elles mesurent.
            #
            # Le signe est bon : une garde neuve qui fait rougir les épreuves
            # d'avant mord quelque part. Mais elles n'éprouvent pas les
            # captures, donc on leur en donne une et on ne touche pas à ce
            # qu'elles disent. `LesCapturesAvantDeSoumettre` s'en charge à part.
            "appStoreVersionLocalizations": {
                "data": [{"id": "loc-1",
                          "attributes": {"locale": "fr-FR",
                                         "whatsNew": "déjà écrites"}}]},
            "appScreenshotSets": {"data": [{"id": "jeu-1"}]},
            "appScreenshots": {"data": [{"id": "cap-1"}]},
        })
        soumettre.Client = lambda: client
        soumettre.application = lambda c: "app-1"
        soumettre.attendre_le_build = lambda c, a, n, p="IOS": "b-1"
        soumettre.numero_de_version = lambda c, b: "1.0.5"
        with env(BUILD="260831.1200", PLATEFORME=plateforme,
                 ASC_CONTACT_EMAIL="x@exemple.fr",
                 ASC_CONTACT_TELEPHONE="+33 6 00 00 00 00"):
            return taire(soumettre.main), client

    def test_une_livraison_iphone_ne_reprend_pas_la_version_du_mac(self):
        """Le défaut du 31 août 2026, et la raison d'être de ce fichier.

        La version macOS `1.0` est `PREPARE_FOR_SUBMISSION`, donc modifiable ;
        l'iOS `1.0.4` est `READY_FOR_SALE` et ne l'est plus. « La première
        modifiable » rendait donc celle du Mac à une livraison iPhone, qui y
        aurait écrit ses informations de revue et rattaché son binaire.
        """
        texte, client = self.executer(FICHE_A_DEUX_PLATEFORMES, "IOS")

        self.assertNotIn("version 1.0 reprise", texte)
        creees = [c for c, _ in client.envois if c == "appStoreVersions"]
        self.assertEqual(len(creees), 1, "une version iOS aurait dû être créée")
        corps = next(b for c, b in client.envois if c == "appStoreVersions")
        self.assertEqual(corps["data"]["attributes"]["platform"], "IOS")

    def test_une_livraison_mac_reprend_bien_la_sienne(self):
        """Elle reprend celle du Mac — et la renumérote, puisqu'elle diffère.

        Cette épreuve affirmait « version 1.0 reprise », c'est-à-dire le
        comportement qui a cassé la soumission macOS du 4 décembre 2026. Son
        intention restait juste — une livraison Mac prend la version Mac — mais
        son attente encodait le défaut.
        """
        texte, client = self.executer(FICHE_A_DEUX_PLATEFORMES, "MAC_OS")

        # Celle du Mac, et non celle d'iOS.
        self.assertIn("1.0 →", texte)
        # Renumérotée au numéro du binaire, et non reprise telle quelle.
        self.assertIn("1.0.5", texte)
        # Et aucune version n'a été créée : on renomme, on n'empile pas.
        creees = [c for c, _ in client.envois if c == "appStoreVersions"]
        self.assertEqual(creees, [], "aucune version ne devait être créée")

    def test_une_version_au_mauvais_numero_est_renumerotee(self):
        """Le défaut du 4 décembre 2026, et la raison de ce correctif.

        La fiche macOS traînait un brouillon `1.0` jamais soumis ; le binaire
        disait `1.0.5`. La version précédente l'attachait à ce brouillon, et
        Apple répondait :

            409 · appStoreVersions … is not in valid state

        Le message ne nomme pas le numéro — l'erreur la plus coûteuse à
        chercher est celle qui ne se nomme pas.
        """
        _, client = self.executer(FICHE_A_DEUX_PLATEFORMES, "MAC_OS")

        patchs = [
            (c, b) for c, b in client.envois
            if c.startswith("appStoreVersions/")
            and b.get("data", {}).get("attributes", {}).get("versionString")
        ]
        self.assertTrue(patchs, "la version devait être renumérotée")
        self.assertEqual(
            patchs[0][1]["data"]["attributes"]["versionString"], "1.0.5")

    def test_la_soumission_de_revue_porte_la_plateforme(self):
        _, client = self.executer(FICHE_A_DEUX_PLATEFORMES, "MAC_OS")
        corps = next(b for c, b in client.envois if c == "reviewSubmissions")
        self.assertEqual(corps["data"]["attributes"]["platform"], "MAC_OS")

    def test_sans_le_champ_plateforme_rien_n_est_ecarte(self):
        """Le filtre dégrade vers « ne rien faire », pas vers « tout rejeter ».

        Si Apple cessait de rendre `platform`, un filtre écrit « garder ce qui
        correspond » viderait la liste, et la chaîne créerait une version de
        plus à chaque passage — sans rien dire. Écrit « garder ce qui ne
        contredit pas », il se contente de ne plus filtrer.
        """
        muette = [{"id": "v-muette",
                   "attributes": {"versionString": "1.0.5",
                                  "appStoreState": "PREPARE_FOR_SUBMISSION"}}]
        texte, client = self.executer(muette, "MAC_OS")

        self.assertIn("version 1.0.5 reprise", texte)
        self.assertFalse([c for c, _ in client.envois if c == "appStoreVersions"],
                         "aucune version ne devrait être créée en double")


class LesCapturesAvantDeSoumettre(unittest.TestCase):
    """`compter_les_captures` — poser la question avant de dépenser.

    Apple refuse une version sans captures, **et le refus arrive au bout** :
    compilation, signature, téléversement, puis le dernier appel casse. Même
    forme que le numéro déjà approuvé, donc même remède — demander d'abord.

    Le cas s'est ouvert le 12 septembre 2026 en ajoutant macOS à la matrice de
    soumission : iOS avait ses captures depuis longtemps, la plateforme neuve
    pouvait n'en avoir aucune, et seule la revue l'aurait dit.
    """

    def _client(self, captures_par_jeu):
        """Une fiche d'une langue, un jeu, et autant de captures qu'on veut."""
        return FauxClient({
            "appStoreVersions/v-1/appStoreVersionLocalizations": {
                "data": [{"id": "loc-1", "attributes": {"locale": "fr-FR"}}]},
            "appStoreVersionLocalizations/loc-1/appScreenshotSets": {
                "data": [{"id": "jeu-1"}]},
            "appScreenshotSets/jeu-1/appScreenshots": {
                "data": [{"id": f"cap-{i}"} for i in range(captures_par_jeu)]},
        })

    def test_aucun_texte_ne_depasse_la_limite_d_apple(self):
        """Les textes tiennent dans ce qu'Apple accepte.

        **Un dépassement est refusé sans être expliqué.** L'API rend un 409
        dont le message ne nomme ni le champ ni la limite ; on cherche alors
        dans six textes lequel a grossi, un soir de soumission.

        Cette épreuve le dit à la pull request, pas à Apple.
        """
        textes = {**fiche.FICHE, **{"whatsNew": max(fiche.NOUVEAUTES.values(), key=len)}}
        for champ, limite in fiche.LIMITES.items():
            if champ not in textes:
                continue
            with self.subTest(champ=champ):
                self.assertLessEqual(
                    len(textes[champ]), limite,
                    f"{champ} fait {len(textes[champ])} caractères pour "
                    f"{limite} permis",
                )

    def test_mesurer_nomme_le_champ_et_l_excedent(self):
        """Le refus dit lequel, et de combien — sinon il ne sert à rien."""
        with self.assertRaises(SystemExit) as pris:
            fiche.mesurer({"subtitle": "x" * 40})
        message = str(pris.exception)
        self.assertIn("subtitle", message)
        self.assertIn("+10", message)

    def test_la_version_du_projet_a_ses_nouveautes(self):
        """La version qu'on soumet ne part pas avec le texte de repli.

        Le repli existe pour ne pas bloquer une livraison, pas pour servir de
        norme : une version qui l'emploie raconte la même chose que la
        précédente, et le lecteur ne sait plus ce qui a bougé.
        """
        numero = fiche.numero_du_projet()
        self.assertIn(
            numero, fiche.NOUVEAUTES,
            f"La version {numero} n'a pas de nouveautés. Les écrire dans "
            "NOUVEAUTES avant de soumettre.",
        )

    def test_une_fiche_garnie_laisse_passer(self):
        self.assertEqual(soumettre.compter_les_captures(self._client(4), "v-1"), 4)

    def test_une_fiche_vide_rend_zero_et_non_none(self):
        """**Zéro et « non mesurable » ne disent pas la même chose**, et tout
        l'intérêt de la garde est là : un jeu présent mais vide est un défaut de
        la fiche ; une question sans réponse est un défaut de transport. Les
        confondre ferait soit bloquer une soumission valide, soit laisser
        passer celle qu'Apple refusera."""
        self.assertEqual(soumettre.compter_les_captures(self._client(0), "v-1"), 0)

    def test_une_panne_rend_none_et_ne_bloque_pas(self):
        class Casse:
            def get(self, *a, **k):
                raise RuntimeError("502 depuis le bord")

        self.assertIsNone(soumettre.compter_les_captures(Casse(), "v-1"))

    def test_aucune_localisation_rend_zero(self):
        """Une version sans localisation n'a pas de captures non plus — et ce
        n'est pas une panne : l'API a répondu, elle a répondu vide."""
        self.assertEqual(soumettre.compter_les_captures(FauxClient(), "v-1"), 0)


class LaFicheDesMagasins(unittest.TestCase):
    """`fiche.py` — le texte et les captures vont sur la bonne plateforme."""

    def choisir(self, versions, plateforme):
        client = FauxClient({"appStoreVersions": {"data": versions}})
        return fiche.version_a_remplir(client, "app-1", plateforme), client

    def test_la_fiche_de_l_iphone_ne_va_pas_sur_la_version_du_mac(self):
        """Le même défaut que `soumettre.py` portait, et qui n'a jamais tiré.

        `fiche.yml` est manuel et n'avait jamais tourné quand on l'a trouvé.
        Une exécution après l'ajout de la plateforme macOS aurait écrit la
        description, les mots-clés et les captures de l'iPhone sur la version
        du Mac — la seule modifiable.
        """
        _, client = self.choisir(FICHE_A_DEUX_PLATEFORMES, "IOS")
        creees = [b for c, b in client.envois if c == "appStoreVersions"]
        self.assertEqual(len(creees), 1, "une version iOS aurait dû être créée")
        self.assertEqual(creees[0]["data"]["attributes"]["platform"], "IOS")

    def test_la_fiche_du_mac_reprend_la_sienne(self):
        version, _ = self.choisir(FICHE_A_DEUX_PLATEFORMES, "MAC_OS")
        self.assertEqual(version, "v-mac-10")

    def test_chaque_plateforme_a_ses_formats_de_capture(self):
        """Le Mac n'a qu'un format, et ce n'est pas celui de l'iPhone."""
        self.assertIn("APP_DESKTOP", fiche.FORMATS["MAC_OS"].values())
        self.assertNotIn("APP_DESKTOP", fiche.FORMATS["IOS"].values())



def version(numero, etat):
    return {"id": f"v-{numero}", "attributes":
            {"versionString": numero, "appStoreState": etat}}


class LeNumeroPublic(unittest.TestCase):
    """`version_libre` — ce qui arrête la livraison, et ce qui la laisse passer.

    Trois livraisons sont mortes en quinze jours faute de ce contrôle, et chaque
    fois après la compilation et la signature de l'archive. Ce qui se mesure ici
    est le **choix de la branche** : un état trop large bloquerait la correction
    qu'un rejet appelle, un état trop étroit laisserait repartir la dépense.
    """

    def test_une_version_approuvee_arrete_tout(self):
        client = FauxClient({"appStoreVersions": {
            "data": [version("1.0.5", "READY_FOR_SALE")]}})

        with self.assertRaises(SystemExit) as leve:
            taire(lambda: version_libre.verifier(client, "app-1", "1.0.5", "IOS"))

        self.assertIn("1.0.5", str(leve.exception))
        self.assertIn("READY_FOR_SALE", str(leve.exception))

    def test_en_attente_de_mise_en_vente_arrete_aussi(self):
        """Le cas de l'auteur : Apple a validé, la version n'est pas encore en
        vente. Le numéro est acquis quand même — c'est précisément l'état où
        l'approbation « arrive sans prévenir »."""
        client = FauxClient({"appStoreVersions": {
            "data": [version("1.0.5", "PENDING_DEVELOPER_RELEASE")]}})

        with self.assertRaises(SystemExit):
            taire(lambda: version_libre.verifier(client, "app-1", "1.0.5", "IOS"))

    def test_une_version_rejetee_laisse_passer(self):
        """**Le défaut inverse, et il coûterait plus cher.** Un rejet appelle un
        build de correction sous le même numéro public. Bloquer là empêcherait
        exactement le geste qui répare — et c'est ce que ferait un contrôle
        appuyé sur les releases GitHub, qui existent dès la soumission."""
        for etat in ("PREPARE_FOR_SUBMISSION", "REJECTED", "DEVELOPER_REJECTED",
                     "METADATA_REJECTED", "WAITING_FOR_REVIEW", "IN_REVIEW"):
            with self.subTest(etat=etat):
                client = FauxClient({"appStoreVersions": {
                    "data": [version("1.0.6", etat)]}})
                taire(lambda: version_libre.verifier(client, "app-1", "1.0.6", "IOS"))

    def test_un_numero_inconnu_dApple_laisse_passer(self):
        client = FauxClient()
        taire(lambda: version_libre.verifier(client, "app-1", "9.9.9", "IOS"))

    def test_la_plateforme_est_dans_la_requete(self):
        """Le Mac et l'iOS portent des versions distinctes chez Apple. Sans ce
        filtre, la livraison macOS s'arrêterait sur une version iOS approuvée —
        un instrument exact qui répond à une autre question."""
        client = FauxClient()
        taire(lambda: version_libre.verifier(client, "app-1", "1.0.6", "MAC_OS"))

        chemin, params = client.demandes[0]
        self.assertEqual(chemin, "apps/app-1/appStoreVersions")
        self.assertEqual(params.get("filter[platform]"), "MAC_OS")
        self.assertEqual(params.get("filter[versionString]"), "1.0.6")

    def test_la_version_se_lit_dans_le_project_yml(self):
        """La première `CFBundleShortVersionString` du fichier est celle de la
        cible `ONT` — l'app iOS, la seule qui aille à l'App Store."""
        racine = os.path.join(
            os.path.dirname(os.path.abspath(__file__)), "..", "..")
        lue = version_libre.version_du_projet(
            os.path.join(racine, "app", "project.yml"))

        self.assertRegex(lue, r"^\d+\.\d+\.\d+$")

class LeRamassageDesCertificats(unittest.TestCase):
    """Ne révoquer que ses propres déchets.

    ## Le défaut, et pourquoi il ne pouvait pas se voir

    Le ramassage révoquait tout certificat nommé `Apple Development: Created
    via API`. Ce filtre porte sur **le compte**, pas sur le dépôt — et Pinkha
    livre sous la même équipe Apple `N49VNC2G57`.

    Le workflow se croyait protégé par son `concurrency: testflight`. Mais
    ==un `concurrency` group ne sérialise qu'à l'intérieur de son dépôt== : il
    n'a aucune prise sur un autre. Et la garde ne pouvait pas rougir, puisqu'un
    `DELETE` qui réussit est un succès.

    ## Le critère, mesuré et non supposé

    L'API ne rend **pas** de date de création. Mais la validité d'un certificat
    Apple Development est fixe — **365,000 jours**, vérifié sur trois
    certificats réels du trousseau — donc la naissance se déduit de
    l'expiration. L'objet porte son âge par l'autre bout.
    """

    @staticmethod
    def _certificat(nom: str, age: "timedelta | None") -> dict:
        from datetime import timedelta as td

        attributs = {"name": nom}
        if age is not None:
            expiration = datetime.now(timezone.utc) - age + ramasser.VALIDITE
            attributs["expirationDate"] = expiration.strftime("%Y-%m-%dT%H:%M:%S.000Z")
        return {"id": "CERT1", "attributes": attributs}

    def test_un_orphelin_ancien_se_revoque(self) -> None:
        from datetime import timedelta as td

        oui, motif = ramasser.a_ramasser(
            self._certificat(ramasser.JETABLE, td(hours=5)), datetime.now(timezone.utc)
        )
        self.assertTrue(oui, motif)

    def test_un_certificat_de_livraison_en_cours_est_epargne(self) -> None:
        """**Le cas qui protège Pinkha**, et nous-mêmes.

        Cinq minutes : la compilation et la signature durent de six à neuf
        minutes sur les runs mesurés. Révoquer à cet âge casserait une
        livraison en train de signer, dans ce dépôt ou dans un autre.
        """
        from datetime import timedelta as td

        oui, motif = ramasser.a_ramasser(
            self._certificat(ramasser.JETABLE, td(minutes=5)), datetime.now(timezone.utc)
        )
        self.assertFalse(oui, "un certificat de cinq minutes a été révoqué")
        self.assertIn("en cours", motif)

    def test_un_certificat_nominatif_n_est_jamais_touche(self) -> None:
        from datetime import timedelta as td

        oui, _ = ramasser.a_ramasser(
            self._certificat("Apple Development: Yannis Bikouta", td(days=200)),
            datetime.now(timezone.utc),
        )
        self.assertFalse(oui)

    def test_une_date_illisible_garde_le_certificat(self) -> None:
        """==Quand on ne sait pas, on ne révoque pas.==

        Le coût d'un orphelin de plus est une place sur vingt ; celui d'une
        révocation fautive est une livraison cassée chez quelqu'un qui ne
        saura pas pourquoi.
        """
        for valeur in (None, "", "pas une date", "2026-13-45T99:99:99Z"):
            certificat = {"id": "C", "attributes": {"name": ramasser.JETABLE}}
            if valeur is not None:
                certificat["attributes"]["expirationDate"] = valeur
            oui, motif = ramasser.a_ramasser(certificat, datetime.now(timezone.utc))
            self.assertFalse(oui, f"révoqué sur {valeur!r} : {motif}")

    def test_la_naissance_se_deduit_a_la_seconde(self) -> None:
        """La mesure sur laquelle tout repose, posée en clair."""
        ne = ramasser.naissance("2027-06-22T12:11:05.000Z")
        self.assertIsNotNone(ne)
        self.assertEqual(ne.year, 2026)
        self.assertEqual((ne.month, ne.day), (6, 22))
        self.assertEqual(ne.tzinfo, timezone.utc)

    def test_le_seuil_couvre_largement_une_signature(self) -> None:
        """La garde par l'énoncé, comme pour le jeton.

        Si quelqu'un abaisse `AGE_MINIMAL` sous la durée d'une signature, cette
        épreuve rougit — sans quoi le défaut reviendrait sans que rien ne le
        dise.
        """
        from datetime import timedelta as td

        self.assertGreaterEqual(
            ramasser.AGE_MINIMAL,
            td(minutes=30),
            "une signature prend jusqu'à quinze minutes ; sous trente, on "
            "risque de révoquer un certificat en cours d'usage.",
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)


class LAdresseDAccessibilite(unittest.TestCase):
    """Le champ que la fiche App Store affiche publiquement.

    **Ce qui est mesuré ici est un refus**, pas une pose. Le danger de ce
    champ n'est pas qu'il reste vide : c'est qu'il mène à une page absente,
    sous les yeux de qui vérifie si l'app lui est utilisable.

    Le cas s'est présenté le 8 décembre 2026 : la page était fusionnée et pas
    encore déployée — `ontbible.com/fr/accessibilite` rendait `404` pendant
    que son adresse était connue.
    """

    def _sans_reseau(self, code):
        """`requests.head` remplacé, pour ne rien demander au vrai site."""
        return lambda *a, **k: types.SimpleNamespace(status_code=code)

    def _client(self, adresse=None):
        return FauxClient({"apps/app-1": {
            "data": {"id": "app-1", "attributes": {"accessibilityUrl": adresse}}
        }})

    def test_une_page_morte_n_est_jamais_publiee(self):
        client = self._client()
        avant = accessibilite.requests.head
        accessibilite.requests.head = self._sans_reseau(404)
        try:
            dit = taire(lambda: accessibilite.poser_l_adresse(client, "app-1"))
        finally:
            accessibilite.requests.head = avant

        self.assertEqual(client.envois, [],
                         "une adresse en 404 a été posée sur la fiche")
        self.assertIn("404", dit)

    def test_une_page_vivante_se_pose(self):
        client = self._client()
        avant = accessibilite.requests.head
        accessibilite.requests.head = self._sans_reseau(200)
        try:
            taire(lambda: accessibilite.poser_l_adresse(client, "app-1"))
        finally:
            accessibilite.requests.head = avant

        self.assertEqual(len(client.envois), 1)
        chemin, corps = client.envois[0]
        self.assertEqual(chemin, "apps/app-1")
        self.assertEqual(corps["data"]["attributes"]["accessibilityUrl"],
                         accessibilite.ADRESSE)
        self.assertEqual(corps["data"]["type"], "apps",
                         "l'adresse vit sur l'app, pas sur la déclaration")

    def test_une_adresse_deja_posee_ne_se_repose_pas(self):
        client = self._client(adresse=accessibilite.ADRESSE)
        appele = []
        avant = accessibilite.requests.head
        accessibilite.requests.head = lambda *a, **k: appele.append(1)
        try:
            dit = taire(lambda: accessibilite.poser_l_adresse(client, "app-1"))
        finally:
            accessibilite.requests.head = avant

        self.assertEqual(client.envois, [])
        self.assertEqual(appele, [],
                         "le site a été sollicité alors que rien ne changeait")
        self.assertIn("déjà posée", dit)

    def test_un_site_injoignable_ne_pose_rien(self):
        client = self._client()

        def tombe(*a, **k):
            raise OSError("nom de domaine introuvable")

        avant = accessibilite.requests.head
        accessibilite.requests.head = tombe
        try:
            dit = taire(lambda: accessibilite.poser_l_adresse(client, "app-1"))
        finally:
            accessibilite.requests.head = avant

        self.assertEqual(client.envois, [])
        self.assertIn("injoignable", dit)



class LaLangueSeNommeEtNeSePrendPasParPosition(unittest.TestCase):
    """`asc.localisation` — le defaut qui a coute trois versions.

    **Ce que ces epreuves mesurent, et comment elles rougissent.** La fiche de
    papier ci-dessous porte `en-US` **en premier** et `fr-FR` ensuite. L'ancien
    code — `locs["data"][0]["id"]` — rendait donc `en-US-id`. Remis en place,
    il fait tomber **deux** de ces epreuves, mesure faite : le choix du
    francais, et le refus d'une langue absente.

    L'ordre de la fiche de papier n'est pas un detail : avec `fr-FR` en tete,
    les deux versions du code rendraient la meme chose et rien ne serait garde.

    **Et deux de ces epreuves ne rougissent pas contre l'ancien code** — il
    faut le dire plutot que de laisser croire le contraire :

        ONT_LOCALE=en-US        l'ancien rendait deja en-US, par coincidence
        la ligne imprimee       l'ancien n'imprimait rien, mais c'est la
                                fonction elle-meme qui est neuve

    Elles gardent l'avenir, pas le passe. Une epreuve qui ne peut pas rougir
    contre ce qu'elle remplace n'est pas inutile : elle est seulement d'une
    autre espece, et confondre les deux fait croire qu'on a mesure.
    """

    DEUX_LANGUES = {
        "appStoreVersionLocalizations": {
            "data": [
                {"id": "en-US-id", "attributes": {"locale": "en-US"}},
                {"id": "fr-FR-id", "attributes": {"locale": "fr-FR"}},
            ]
        }
    }

    def test_le_francais_est_choisi_meme_quand_il_n_est_pas_premier(self):
        c = FauxClient(self.DEUX_LANGUES)
        trouve = {}
        taire(lambda: trouve.update(id=asc.localisation(c, "v1")))
        self.assertEqual(trouve["id"], "fr-FR-id")

    def test_la_langue_trouvee_est_imprimee(self):
        c = FauxClient(self.DEUX_LANGUES)
        dit = taire(lambda: asc.localisation(c, "v1"))
        self.assertIn("localisations : en-US, fr-FR", dit)

    def test_ONT_LOCALE_deplace_le_choix(self):
        c = FauxClient(self.DEUX_LANGUES)
        trouve = {}
        with env(ONT_LOCALE="en-US"):
            taire(lambda: trouve.update(id=asc.localisation(c, "v1")))
        self.assertEqual(trouve["id"], "en-US-id")

    def test_une_langue_absente_arrete_au_lieu_de_prendre_la_premiere(self):
        """Le repli silencieux est le defaut, pas le remede.

        `codes.get(attendue) or locs[0]` aurait l'air prudent et rendrait
        exactement ce qu'on cherche a supprimer : une langue que personne n'a
        nommee. On s'arrete, et le message porte le remede.
        """
        c = FauxClient({
            "appStoreVersionLocalizations": {
                "data": [{"id": "de-DE-id", "attributes": {"locale": "de-DE"}}]
            }
        })
        with self.assertRaises(SystemExit) as refus:
            taire(lambda: asc.localisation(c, "v1"))
        message = str(refus.exception)
        self.assertIn("fr-FR", message)
        self.assertIn("de-DE", message)
        self.assertIn("ONT_LOCALE", message)

    def test_aucune_localisation_du_tout_est_dite_et_non_tue(self):
        c = FauxClient({"appStoreVersionLocalizations": {"data": []}})
        with self.assertRaises(SystemExit):
            taire(lambda: asc.localisation(c, "v1"))

    def test_la_langue_est_lue_a_l_appel_pas_a_l_import(self):
        """Sans cela, le reglage existerait sans qu'aucune epreuve l'atteigne."""
        with env(ONT_LOCALE="es-ES"):
            self.assertEqual(asc.langue(), "es-ES")
        self.assertEqual(asc.langue(), asc.LANGUE_PAR_DEFAUT)


class LeJetonSeRenouvelle(unittest.TestCase):
    """Le jeton ne doit pas expirer pendant l'attente qu'il garde.

    ## Le défaut, mesuré sur un run réel

    Le jeton était forgé **une fois**, à la construction du client. Il vit vingt
    minutes — le plafond d'Apple. `attendre_le_build` boucle soixante fois à
    trente secondes, soit **trente minutes**.

    Toute attente dépassant vingt minutes mourait donc en `401 Unauthorized`,
    et le message prévu pour ce cas — « Le build n'était pas prêt après trente
    minutes » — ne pouvait **jamais** s'afficher. Du code mort qui a la forme
    d'une garde.

    Run 46656397690, le 1er décembre 2026 : `soumettre (MAC_OS)` a tourné
    vingt-deux minutes et s'est arrêté sur un `401` à `/v1/builds`, alors que
    `soumettre (IOS)` avait réussi avec la même clé huit minutes plus tôt.
    """

    def setUp(self) -> None:
        os.environ.setdefault("ASC_ISSUER_ID", "issuer-d-epreuve")
        os.environ.setdefault("ASC_KEY_ID", "kid-d-epreuve")
        # Une clé ES256 jetable, engendrée ici : l'épreuve ne doit dépendre
        # d'aucun secret, et elle doit pouvoir tourner sur un poste.
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import ec

        cle = ec.generate_private_key(ec.SECP256R1())
        os.environ["ASC_PRIVATE_KEY"] = cle.private_bytes(
            encoding=serialization.Encoding.PEM,
            format=serialization.PrivateFormat.PKCS8,
            encryption_algorithm=serialization.NoEncryption(),
        ).decode()

    def test_la_vie_du_jeton_couvre_l_attente(self) -> None:
        """La garde par l'énoncé : l'attente ne doit pas dépasser le jeton.

        Celle-ci rougirait aussi le jour où quelqu'un allongerait la boucle
        sans toucher au renouvellement — c'est le défaut d'origine, pris par
        l'autre bout.
        """
        attente = asc.TOURS * asc.PAUSE

        self.assertGreater(
            attente,
            asc.VIE_DU_JETON,
            "si l'attente tient dans la vie du jeton, cette épreuve ne mesure "
            "plus rien — le renouvellement serait devenu inutile.",
        )

    def test_le_jeton_se_reforge_quand_l_echeance_approche(self) -> None:
        """Le cœur du correctif, éprouvé sans réseau.

        On recule l'échéance à la main plutôt que d'attendre vingt minutes :
        ce qu'on mesure est la décision de reforger, pas l'horloge.
        """
        client = asc.Client.__new__(asc.Client)
        client.session = types.SimpleNamespace(headers={})
        client._forge()
        premier = client.session.headers["Authorization"]

        # Loin de l'échéance : rien ne bouge.
        client.entetes()
        self.assertEqual(premier, client.session.headers["Authorization"])

        # L'échéance arrive : on reforge.
        client._echeance = datetime.now(timezone.utc) + asc.MARGE / 2
        with contextlib.redirect_stdout(io.StringIO()):
            client.entetes()
        self.assertNotEqual(
            premier,
            client.session.headers["Authorization"],
            "le jeton n'a pas été reforgé : une attente de plus de vingt "
            "minutes mourra en 401, et le message de fin restera inatteignable.",
        )

    def test_les_quatre_verbes_renouvellent(self) -> None:
        """Un renouvellement qui ne couvrirait qu'une porte n'en couvre aucune.

        `soumettre.py` enchaîne des `post` autant que des `get` ; ne garder que
        la boucle d'attente laisserait les autres au même endroit. C'est la
        forme « un drapeau qui tient à peu près » — il marche, il se mesure, et
        il manque un cas.
        """
        import inspect

        for verbe in ("get", "post", "patch", "delete"):
            source = inspect.getsource(getattr(asc.Client, verbe))
            self.assertIn(
                "self.entetes()",
                source,
                f"`Client.{verbe}` ne renouvelle pas le jeton avant d'appeler Apple.",
            )


class UnBuildNommeNeSAttendPas(unittest.TestCase):
    """Un numéro passé à la main désigne un build qui existe — ou une faute.

    ## Le cas, du 1er décembre 2026

    Le job `mac` annulé faute de runner a été relancé **seul**. Il a produit un
    build neuf — `CFBundleVersion` est daté `AAMMJJ.hhmm` — pendant que
    `soumettre` recevait toujours le numéro de `livrer`, un job non rejoué :

        téléversé par le mac relancé    261201.2106
        cherché par soumettre           261201.1327

    Vingt-trois minutes à répéter « pas encore reçu » sur un build qui
    n'existait pas. ==Attendre trente minutes pour apprendre qu'on s'est trompé
    de numéro est trente minutes pour rien.==
    """

    def setUp(self) -> None:
        self._garde = os.environ.get("BUILD_NOMME")
        os.environ.pop("BUILD_NOMME", None)

    def tearDown(self) -> None:
        os.environ.pop("BUILD_NOMME", None)
        if self._garde is not None:
            os.environ["BUILD_NOMME"] = self._garde

    class _ClientVide:
        """Un Apple qui ne connaît aucun build."""

        def __init__(self) -> None:
            self.appels = 0

        def get(self, chemin: str, **params) -> dict:
            self.appels += 1
            return {"data": []}

    @staticmethod
    def _sans_dormir():
        """Neutralise la pause le temps d'une épreuve.

        ==Une épreuve doit rougir vite.== Contre le code d'avant, celle-ci
        mettait trente minutes à constater qu'il bouclait — elle rougissait
        bien, mais par le temps, ce qui ne se lit dans aucun rapport et ne
        tient dans aucune CI.
        """
        vrai = asc.time.sleep
        asc.time.sleep = lambda _: None
        return vrai

    def test_un_build_nomme_echoue_au_premier_tour(self) -> None:
        os.environ["BUILD_NOMME"] = "oui"
        client = self._ClientVide()
        vrai = self._sans_dormir()
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(SystemExit) as leve:
                    asc.attendre_le_build(client, "APP", "261201.1327", "MAC_OS")
        finally:
            asc.time.sleep = vrai
        self.assertEqual(client.appels, 1, "il a bouclé au lieu d'échouer tout de suite")
        self.assertIn("n'existe pas", str(leve.exception))
        self.assertIn("261201.1327", str(leve.exception))

    def test_le_message_dit_la_cause_et_non_le_symptome(self) -> None:
        """Le message doit mener au bon endroit.

        Dire « pas prêt » enverrait attendre ; ce qu'il faut dire est que le
        numéro est daté et qu'une relance partielle en produit un neuf.
        """
        os.environ["BUILD_NOMME"] = "oui"
        vrai = self._sans_dormir()
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(SystemExit) as leve:
                    asc.attendre_le_build(self._ClientVide(), "APP", "X", "MAC_OS")
        finally:
            asc.time.sleep = vrai
        message = str(leve.exception)
        self.assertIn("AAMMJJ.hhmm", message)
        self.assertIn("relancer un seul job", message.lower())

    def test_sans_build_nomme_l_attente_reste_entiere(self) -> None:
        """La moitié qu'on oublierait : le cas ordinaire ne doit pas changer.

        Une livraison normale attend bien son build — c'est ce que protège
        l'attente de trente minutes, et la raccourcir coûterait une place de
        quota Apple.
        """
        client = self._ClientVide()
        dormi = []
        vrai_sleep = asc.time.sleep
        asc.time.sleep = dormi.append  # on ne dort pas, on compte
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(SystemExit):
                    asc.attendre_le_build(client, "APP", "X", "IOS")
        finally:
            asc.time.sleep = vrai_sleep

        self.assertEqual(
            client.appels,
            asc.TOURS,
            "le cas ordinaire n'attend plus son build : une livraison normale "
            "abandonnerait avant qu'Apple ait fini, et la place de quota serait "
            "perdue.",
        )
        # Et pas de pause après le dernier tour.
        self.assertEqual(len(dormi), asc.TOURS - 1)
