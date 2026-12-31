#!/usr/bin/env python3
"""Relève les simulateurs que personne ne réclame — et ne supprime rien.

# Pourquoi ce script existe

`simulateur-jetable.sh` range en retenant **l'UDID qu'il a créé**. C'est ce qui
le rend sûr : il ne touche jamais à un appareil que l'auteur aurait fait
lui-même. C'est aussi ce qui le rend aveugle — un simulateur créé par autre
chose n'est réclamé par aucune marque, donc par personne.

L'auteur l'a signalé le 9 décembre 2026 : « ça fait plusieurs fois que ce sim
est oublié ». `ONT-CI`, créé par `.github/workflows/tests.yml` et resté d'un
lancement local, pesait **2,6 Go — la totalité de son magasin de simulateurs**,
les quatre iPad d'Apple faisant 17 Mo chacun.

    Le rangement voyait ce qu'il avait posé, jamais ce que les autres avaient
    laissé.

Un inventaire qui ne liste que ses propres entrées ne mesure pas une pièce, il
mesure sa mémoire.

# Il ne supprime rien, et c'est délibéré

Un simulateur abandonné ressemble **exactement** à un simulateur dont quelqu'un
se sert dans l'autre terminal. Rien dans `simctl` ne dit lequel est lequel : ni
l'état, ni la date, ni le nom.

Ce script nomme et chiffre ; l'auteur tranche. C'est la même règle que pour les
worktrees d'autrui — demander est l'instrument, parce qu'aucun champ ne porte la
réponse.

# Il ne tourne jamais sur un runner

La CI crée `ONT-CI` pour s'en servir. Un relevé qui passerait pendant un job le
dirait « orphelin » alors que des tests tournent dessus — et la tentation serait
de le ranger.

    ont-sims-orphelins          relève
"""

from __future__ import annotations

import json
import os
import subprocess
import sys

# Ce qui est à l'auteur, et qu'on ne relève jamais.
#
# `ONT` tout court en fait partie : c'est le simulateur que la skill du projet
# résout par ce nom-là, et celui dont il regarde la fenêtre. Le proposer à la
# suppression serait lui proposer de perdre son écran.
A_LUI = frozenset({"ONT", "ONT Pro Max", "ONT Duo", "ONT iPadOS", "ONT SIM"})

MAGASIN = os.path.expanduser("~/Library/Developer/CoreSimulator/Devices")


def est_un_nom_de_travail(nom: str) -> bool:
    """Ce nom a-t-il été posé par un job plutôt que par l'auteur ?

    `ONT-CI`, `ONT-CI-2`, `ONT-tests-…` : la marque du projet suivie d'un
    tiret. L'auteur, lui, nomme avec des espaces — `ONT Pro Max`.

    **Ce n'est pas une preuve, c'est un indice.** D'où le fait que ce script
    propose au lieu de supprimer : un nom ne dit pas une origine, et c'est
    précisément ce que la CI a appris au dépôt le 9 décembre, quand un runner
    s'appelait `m3max-ont-2` et ressemblait à un clone.
    """
    return nom.startswith("ONT-") and nom not in A_LUI


def octets_alloues(chemin: str) -> int:
    """Les blocs réellement alloués, jamais la taille apparente.

    APFS clone des fichiers entre un conteneur de simulateur et ce qui le
    reflète. `du -A` annoncerait alors un espace que la suppression ne rendrait
    pas — 89 Go relevés pour 42 libérés, le 18 septembre 2026.
    """
    try:
        sortie = subprocess.run(
            ["du", "-sk", chemin], capture_output=True, text=True, check=True
        ).stdout
        return int(sortie.split()[0]) * 1024
    except (subprocess.CalledProcessError, ValueError, IndexError):
        return 0


def reclame_par_une_session() -> set[str]:
    """Les UDID qu'une session a pris et n'a pas encore rendus.

    Les marques de `simulateur-jetable.sh` : un fichier vide par simulateur
    pris, nommé par son UDID, dans un dossier par utilisateur. Un simulateur
    qui y figure est **en service**, pas abandonné.

    Jusqu'au 10 décembre 2026, la marque était un seul fichier, que la
    dernière session à prendre réécrivait — d'où deux simulateurs supprimés
    en pleine campagne. Voir l'en-tête de `simulateur-jetable.sh`.
    """
    base = os.environ.get("TMPDIR", "/tmp")
    marques = os.path.join(base, f"ont-simulateur-jetable-{os.getuid()}.d")
    try:
        return set(os.listdir(marques))
    except OSError:
        return set()


def main() -> int:
    if os.environ.get("CI"):
        print("→ sur un runner : ONT-CI y est en service, rien à relever.")
        return 0

    try:
        brut = subprocess.run(
            ["xcrun", "simctl", "list", "devices", "available", "-j"],
            capture_output=True,
            text=True,
            check=True,
        ).stdout
    except (subprocess.CalledProcessError, FileNotFoundError) as erreur:
        print(f"→ simctl n'a pas répondu : {erreur}", file=sys.stderr)
        return 1

    reclames = reclame_par_une_session()
    trouves = []

    for runtime, appareils in json.loads(brut)["devices"].items():
        for a in appareils:
            nom, udid = a["name"], a["udid"]
            if udid in reclames or not est_un_nom_de_travail(nom):
                continue
            trouves.append(
                {
                    "nom": nom,
                    "udid": udid,
                    "etat": a["state"],
                    "runtime": runtime.rsplit(".", 1)[-1],
                    "octets": octets_alloues(os.path.join(MAGASIN, udid)),
                }
            )

    # ── Ce qui appartient à l'auteur, dit quand même ────────────────────────
    #
    # Pas pour le proposer : pour qu'une absence se voie. Le 9 décembre, les
    # cinq simulateurs `ONT` avaient disparu avec les runtimes supprimés depuis
    # Xcode, et rien ne le disait — la skill du projet aurait cherché un
    # appareil qui n'existait plus.
    presents = {
        a["name"]
        for appareils in json.loads(brut)["devices"].values()
        for a in appareils
    }
    manquants = sorted(A_LUI - presents)
    if manquants:
        print(f"⚠  {len(manquants)} simulateur(s) de l'auteur ont disparu :")
        for nom in manquants:
            print(f"      {nom}")
        print("   Un runtime supprimé emporte ses appareils. À recréer :")
        print("      xcrun simctl create 'ONT' "
              "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro \\")
        print("          com.apple.CoreSimulator.SimRuntime.iOS-27-2")
        print()

    if not trouves:
        print("→ aucun simulateur abandonné.")
        return 0

    total = sum(t["octets"] for t in trouves)
    print(f"→ {len(trouves)} simulateur(s) que personne ne réclame, "
          f"{total / 2**30:.1f} Go :")
    print()
    for t in sorted(trouves, key=lambda t: -t["octets"]):
        print(f"   {t['octets'] / 2**30:>6.2f} Go  {t['nom']:<16} "
              f"{t['runtime']:<10} {t['etat']:<10} {t['udid'][:8]}")
    print()
    print("   Vérifier qu'aucune session ne s'en sert, puis :")
    for t in sorted(trouves, key=lambda t: -t["octets"]):
        print(f"       xcrun simctl delete {t['udid']}   # {t['nom']}")
    print()
    print("   Jamais un `rm` sur le dossier : CoreSimulator resterait avec un")
    print("   appareil qu'il croit encore avoir.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
