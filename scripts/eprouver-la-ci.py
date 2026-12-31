#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pyyaml"]
# ///
#
# Ce script lit des YAML, donc il lui faut `pyyaml` — que le python du système
# ne porte pas, et que PEP 668 lui interdit de recevoir. Il le **déclare** ici
# plutôt que de compter sur l'environnement de qui l'appelle.
#
#   Un script qui marche parce qu'un paquet se trouve là n'est pas un script qui
#   déclare ce qu'il lui faut.
#
# L'incident, le 10 décembre 2026 : l'alias `ont-eprouver-la-ci` échouait sur
# `ModuleNotFoundError: No module named 'yaml'`, alors que la CI le lançait sans
# peine — elle lui montait un venv et y posait `pyyaml`. Le défaut ne se voyait
# donc **que hors de la CI**, c'est-à-dire là où personne ne regarde un contrôle
# de CI. Et la déclaration était en double : l'étape du workflow la portait, le
# script non.
"""Éprouver la CI elle-même, avant qu'elle ne s'exécute.

## Pourquoi ce fichier existe

Dans la nuit du 3 au 4 décembre 2026, la bascule des cinq jobs macOS sur les
runners de l'auteur a produit **cinq pannes de suite**, chacune découverte
après quinze minutes d'attente, chacune d'une famille différente :

    un commentaire au milieu d'une commande à continuation
    `cargo` absent d'un PATH posé dans le `.env` du runner
    la clé de signature partagée entre deux jobs simultanés
    `sentry-cli is already installed` sur une machine qui reste
    `-derivedDataPath` posé sur un `-exportArchive`, qui le refuse

Aucune n'était visible à la relecture. `yaml.safe_load` passait, `bash -n`
passait, l'éditeur colorait tout correctement.

  Ce qui ne se voit qu'à l'exécution coûte un tour complet pour être vu.
  Une garde mécanique le dit en une seconde.

## Ce que chaque famille a en commun

Les cinq viennent de la même bascule, et de la même hypothèse tacite : **un
runner jeté après chaque job n'a pas de voisin.** Ce qui s'écrivait « en
privé » dans `$HOME`, ce qui s'installait « sur du neuf », ce qui remplissait
un DerivedData promis à la destruction — tout cela devient commun sur une
machine qui reste.

Employé par `tests.yml`, donc à chaque proposition.
"""

import pathlib
import re
import subprocess
import sys

RACINE = pathlib.Path(__file__).resolve().parent.parent
WORKFLOWS = sorted((RACINE / ".github" / "workflows").glob("*.yml"))
SCRIPTS = sorted((RACINE / "scripts").glob("*.sh")) + sorted(
    (RACINE / ".github" / "scripts").glob("*.sh")
)


def commande_entiere(lignes: list[str], i: int) -> tuple[str, int]:
    """Recolle une commande et ses continuations. Rend le texte et la dernière ligne."""
    bloc, j = [lignes[i]], i
    while lignes[j].rstrip().endswith("\\") and j + 1 < len(lignes):
        j += 1
        bloc.append(lignes[j])
    return " ".join(b.strip().rstrip("\\") for b in bloc), j


def commentaire_dans_une_continuation() -> list[str]:
    """Un `#` après un `\\` n'est pas ignoré : il avale les arguments.

    Le shell JOINT la ligne suivante. `xcodebuild test \\` suivi d'un
    commentaire part donc sans aucun argument, et les lignes d'après
    deviennent des commandes séparées. Ni YAML ni `bash -n` ne le voient :
    ce n'est pas une erreur de syntaxe, c'est une commande amputée.
    """
    soucis = []
    for p in WORKFLOWS + SCRIPTS:
        lignes = p.read_text(encoding="utf8").split("\n")
        for i in range(len(lignes) - 1):
            if lignes[i].rstrip().endswith("\\") and lignes[i + 1].strip().startswith("#"):
                soucis.append(f"{p.name}:{i + 2} — le commentaire tronque la commande")
    return soucis


def derived_data_sans_scheme() -> list[str]:
    """`-derivedDataPath` exige `-scheme`, `-xctestrun` ou `-testProductsPath`.

    Un `-exportArchive` ne compile rien : il lit une archive déjà faite, donc
    il n'a pas de DerivedData où écrire, et xcodebuild le refuse en clair.
    """
    soucis = []
    for p in WORKFLOWS + SCRIPTS:
        lignes = p.read_text(encoding="utf8").split("\n")
        i = 0
        while i < len(lignes):
            if "xcodebuild" in lignes[i] and not lignes[i].strip().startswith("#"):
                cmd, fin = commande_entiere(lignes, i)
                pose = "-derivedDataPath" in cmd or "DD[@]" in cmd
                cible = any(
                    k in cmd for k in ("-scheme", "-xctestrun", "-testProductsPath")
                )
                if pose and not cible:
                    soucis.append(f"{p.name}:{i + 1} — -derivedDataPath sans -scheme")
                i = fin
            i += 1
    return soucis


def chemin_partage_entre_jobs() -> list[str]:
    """Sur un runner persistant, `$HOME` est commun aux jobs simultanés.

    `livrer` et `mac` partent ensemble sur la même machine. Une clé écrite
    dans `~/private_keys` par l'un est lue — et effacée — par l'autre.
    `$RUNNER_TEMP` est au job, et le runner le vide lui-même.
    """
    soucis = []
    for p in WORKFLOWS:
        texte = p.read_text(encoding="utf8")
        if "self-hosted" not in texte:
            continue
        for i, ligne in enumerate(texte.split("\n")):
            if ligne.strip().startswith("#"):
                continue
            if re.search(r'(?<![\w/"])~/|\$HOME/', ligne):
                soucis.append(f"{p.name}:{i + 1} — chemin dans $HOME, employer $RUNNER_TEMP")
    return soucis


def installation_non_idempotente() -> list[str]:
    """Sur une machine qui reste, les outils sont là d'une fois sur l'autre.

    `sentry-cli` rend « already installed » et sort en 1 ; `brew install`
    avertit. On demande donc avant d'agir, plutôt que d'avaler toute panne
    par un `|| true` qui rendrait la CI aveugle à une vraie coupure.
    """
    soucis = []
    for p in WORKFLOWS:
        texte = p.read_text(encoding="utf8")
        if "self-hosted" not in texte:
            continue
        for i, ligne in enumerate(texte.split("\n")):
            if ligne.strip().startswith("#") or "--notes" in ligne:
                continue
            installe = re.search(
                r"^\s*(run:\s*)?(brew install|curl .*\| sh|gem install)", ligne
            )
            garde = re.search(r"(\|\||command -v|brew list)", ligne)
            if installe and not garde:
                soucis.append(f"{p.name}:{i + 1} — installation sans garde")
    return soucis


def shell_invalide() -> list[str]:
    return [
        f"{p.name} — `bash -n` échoue"
        for p in SCRIPTS
        if subprocess.run(["bash", "-n", str(p)], capture_output=True).returncode
    ]


def yaml_invalide() -> list[str]:
    # Le shebang déclare `pyyaml`, donc ce repli ne se déclenche plus que si on
    # a court-circuité le shebang — `python3 eprouver-la-ci.py` au lieu de
    # `./eprouver-la-ci.py`. C'est ce que faisait l'alias engendré jusqu'au
    # 10 décembre 2026, et c'est pourquoi le repli reste : il **nomme** le
    # contournement au lieu de laisser une trace de pile.
    try:
        import yaml
    except ModuleNotFoundError:
        return [
            "pyyaml absent — ce fichier le déclare dans son shebang (PEP 723), "
            "donc il a été lancé par un python3 nu. L'appeler par son chemin : "
            "./scripts/eprouver-la-ci.py"
        ]
    soucis = []
    for p in WORKFLOWS:
        try:
            yaml.safe_load(p.read_text(encoding="utf8"))
        except Exception as e:  # noqa: BLE001 — on rapporte, on ne traite pas
            soucis.append(f"{p.name} — {str(e)[:60]}")
    return soucis



def concurrence_cadree_sur_la_reference() -> list[str]:
    """Un workflow déclenché sur `push` ET `pull_request` ne se groupe pas par `ref`.

    Les deux événements portent le **même commit** mais des références
    différentes — `refs/heads/device` et `refs/pull/390/merge`. Groupés par
    référence, ils ne se voient pas et partent ensemble.

    Le 4 décembre 2026, `tests.yml` a ainsi lancé deux fois les épreuves sur
    le même commit. Les deux ont pris le simulateur `ONT SIM` — nommé, donc
    unique — et l'un a réinitialisé l'autre en plein test :
    `Test crashed with signal term`.

      Deux jobs qui testent le même commit ne se complètent pas : l'un est du
      travail perdu, et sur une ressource nommée, c'est du travail perdu qui
      casse l'autre.

    Le groupe doit suivre le commit :
    `${{ github.event.pull_request.head.sha || github.sha }}`.
    """
    try:
        import yaml
    except ModuleNotFoundError:
        return []
    soucis = []
    for p in WORKFLOWS:
        d = yaml.safe_load(p.read_text(encoding="utf8"))
        if not isinstance(d, dict):
            continue
        # `on:` se lit `True` en YAML — c'est le mot-clé booléen.
        declencheurs = d.get(True) or d.get("on") or {}
        if not isinstance(declencheurs, dict):
            continue
        if not ("push" in declencheurs and "pull_request" in declencheurs):
            continue
        groupe = (d.get("concurrency") or {})
        groupe = groupe.get("group", "") if isinstance(groupe, dict) else str(groupe)
        if "github.ref" in groupe:
            soucis.append(
                f"{p.name} — groupe sur github.ref, employer le commit"
            )
    return soucis


def menage_qui_ne_ferme_pas_son_job() -> list[str]:
    """Une étape de ménage en `if: always()` doit être la DERNIÈRE de son job.

    `if: always()` ne dit pas **quand** une étape tourne, il dit **malgré
    quoi** : elle s'exécute même si ce qui précède a échoué. C'est sa
    position dans la liste qui décide du moment.

    Le 4 décembre 2026, l'étape qui rend le simulateur était posée juste après
    celle qui le crée. Elle l'a donc supprimé avant que les épreuves ne s'en
    servent :

        11:32:34  rendu : ONT SIM · m3max-ont
        11:33:36  Unable to find a device matching the destination

      Une étape qui rend une ressource ferme son job. Tout ce qui la suit
      travaille sans elle.

    On reconnaît le ménage à son verbe : rendre, nettoyer, supprimer, libérer.
    """
    try:
        import yaml
    except ModuleNotFoundError:
        return []
    VERBES = ("rendre", "nettoyer", "supprimer", "libérer", "liberer", "cleanup")
    soucis = []
    for p in WORKFLOWS:
        d = yaml.safe_load(p.read_text(encoding="utf8"))
        if not isinstance(d, dict):
            continue
        for nom, bloc in (d.get("jobs") or {}).items():
            etapes = bloc.get("steps") or []
            for i, e in enumerate(etapes):
                titre = str(e.get("name", "")).lower()
                if not any(v in titre for v in VERBES):
                    continue
                if "always()" not in str(e.get("if", "")):
                    continue
                if i != len(etapes) - 1:
                    soucis.append(
                        f"{p.name}:{nom} — « {e['name'][:34]} » est à l'étape "
                        f"{i + 1}/{len(etapes)}, pas en dernier"
                    )
    return soucis

GARDES = (
    ("un commentaire tronque une commande à continuation", commentaire_dans_une_continuation),
    ("-derivedDataPath sans -scheme", derived_data_sans_scheme),
    ("un chemin partagé entre jobs simultanés", chemin_partage_entre_jobs),
    ("une installation non idempotente", installation_non_idempotente),
    ("un script shell qui ne parse pas", shell_invalide),
    ("un workflow YAML invalide", yaml_invalide),
    ("une concurrence cadrée sur la référence, non sur le commit",
     concurrence_cadree_sur_la_reference),
    ("un ménage en always() qui ne ferme pas son job",
     menage_qui_ne_ferme_pas_son_job),
)


def main() -> int:
    total = 0
    for titre, garde in GARDES:
        soucis = garde()
        total += len(soucis)
        marque = "✓" if not soucis else "✗"
        print(f"  {marque} {titre}")
        for s in soucis:
            print(f"      {s}")
    if total:
        print(f"\n{total} problème(s) — la CI casserait à l'exécution.")
        return 1
    print(f"\n  {len(WORKFLOWS)} workflows, {len(SCRIPTS)} scripts : rien à signaler.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
