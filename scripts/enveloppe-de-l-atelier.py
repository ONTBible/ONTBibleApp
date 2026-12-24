#!/usr/bin/env python3
"""Mettre une arborescence de corpus dans un seul JSON, pour qu'elle voyage.

    enveloppe-de-l-atelier.py <dossier-dist> <dossier-sortie>

Écrit `atelier.json` (l'enveloppe) et `atelier-manifeste.json` (ce qu'on peut
dire du corpus sans l'envoyer).

## Pourquoi une enveloppe, et non une archive

Mesuré le 9 décembre 2026 sur `ouvrir-aharit-ha-yamim` :

    corpus.json       48 Ko    les titres et l'ordre
    books/           4,4 Mo    le texte
    search.json      4,3 Mo    l'index de recherche
    glossary.json    1,0 Mo
    ─────────────────────────
    total           12,2 Mo

N'empaqueter que `corpus.json` donnait un paquet **complet en apparence et
vide de texte** — le premier jet de ce script le faisait, et son contrôle de
taille annonçait « 0,0 Mo » sans que rien ne s'en plaigne.

Une archive `tar` ou `zip` serait la forme naturelle, mais iOS ne sait ouvrir
ni l'une ni l'autre sans dépendance, et le `zlib` d'Apple n'est pas gzip — il
lui manque l'en-tête de deux octets.

En revanche `URLSession` **décompresse `Content-Encoding: gzip` tout seul**.
L'app reçoit donc du JSON sans rien décoder, et le serveur sert des octets
gzippés qu'il n'a jamais à toucher.

## Les fichiers sont des valeurs, pas des chaînes

    {"fichiers": {"corpus.json": {"schema": …}}}      ← ce qu'on fait
    {"fichiers": {"corpus.json": "{\\"schema\\": …}"}}  ← ce qu'on évite

La seconde forme échapperait les guillemets de tout le corpus : chaque `"`
devient `\\"`, et un corpus qui en contient des centaines de milliers gonflerait
sans rien gagner. La première se relit aussi directement, sans second décodage.

## Ce que `unites` compte

Les chapitres que le corpus **porte**, et non les fichiers que `find` a vus. Un
`.md` que le pipeline a écarté — titre absent, balisage cassé — ne doit pas être
annoncé au lecteur : le bandeau dirait « 225 chapitres » pour 224 lisibles, et
c'est précisément le genre d'écart qu'on ne remarque jamais.
"""

from __future__ import annotations

import json
import pathlib
import sys


# Les dossiers de `dist/` que l'enveloppe laisse : ils redisent un fichier
# qu'elle emporte déjà.
#
# `shemot/` (24 décembre 2026, #903) porte les fiches de `shemot.json`
# découpées — un index et une part par lettre. Le client d'atelier lit
# `shemot.json` entier : emporter aussi les parts ajouterait ~2 Mo au paquet,
# pour rien, au moment même où il dépasse le plafond d'une réponse Lambda.
DOSSIERS_REDONDANTS = frozenset({"shemot"})


def enveloppe(brut: pathlib.Path) -> dict:
    """Lit les JSON de `brut` et les range sous leur chemin relatif."""
    fichiers: dict[str, object] = {}
    for chemin in sorted(brut.rglob("*.json")):
        relatif = chemin.relative_to(brut).as_posix()
        if relatif.split("/", 1)[0] in DOSSIERS_REDONDANTS and "/" in relatif:
            continue
        try:
            fichiers[relatif] = json.loads(chemin.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as erreur:
            # Refuser, et non ignorer. Un fichier illisible retiré de
            # l'enveloppe donnerait un corpus amputé qui se charge
            # parfaitement — sept livres sur huit, et rien pour le dire.
            raise SystemExit(f"::error::{relatif} illisible : {erreur}") from erreur
    if not fichiers:
        raise SystemExit(f"::error::aucun JSON sous {brut}")
    return fichiers


def compter_les_unites(fichiers: dict) -> int:
    """Les chapitres que le corpus porte.

    Deux sources, dans cet ordre : les fiches de livre, puis l'arborescence.
    Les fiches font foi — elles portent les chapitres réellement écrits ;
    l'arborescence peut annoncer un livre dont aucune unité n'a été lue.
    """
    depuis_les_livres = sum(
        len(contenu.get("chapters", []))
        for nom, contenu in fichiers.items()
        if nom.startswith("books/") and isinstance(contenu, dict)
    )
    if depuis_les_livres:
        return depuis_les_livres

    arbre = fichiers.get("corpus.json", {})
    return sum(
        len(livre.get("chapters", []))
        for corpus in arbre.get("corpora", [])
        for groupe in corpus.get("groups", [])
        for livre in groupe.get("books", [])
    )


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    brut, sortie = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    sortie.mkdir(parents=True, exist_ok=True)

    fichiers = enveloppe(brut)
    genere = fichiers.get("manifest.json", {}).get("generatedAt", "")
    unites = compter_les_unites(fichiers)

    if not genere:
        print(
            "::warning::enveloppe sans estampille — les liseuses gèleront la "
            "mise à jour, par doctrine « refuser plutôt qu'accepter quand "
            "l'ordre est indécidable »",
            file=sys.stderr,
        )
    if unites == 0:
        raise SystemExit("::error::aucune unité dans le corpus — rien à empaqueter")

    # `separators` sans espaces : le paquet voyage, il n'est pas relu à la main.
    # `ensure_ascii=False` garde l'hébreu et les lettres savantes en UTF-8 —
    # les échapper en `\\uXXXX` triplerait leur poids avant compression.
    (sortie / "atelier.json").write_text(
        json.dumps(
            {"genere": genere, "unites": unites, "fichiers": fichiers},
            ensure_ascii=False,
            separators=(",", ":"),
        ),
        encoding="utf-8",
    )
    (sortie / "atelier-manifeste.json").write_text(
        json.dumps({"genere": genere, "unites": unites}, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    print(f"→ {len(fichiers)} fichiers, {unites} unités, estampille {genere or '(vide)'}")


if __name__ == "__main__":
    main()
