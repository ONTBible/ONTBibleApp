#!/usr/bin/env bash
#
# Dans l'onglet Compte, une ligne qui ouvre un écran passe par la **pile**.
#
#   ./scripts/eprouver-les-liens-de-pile.sh
#
# ## Le défaut que ce contrôle tient
#
# Sur le Mac, l'onglet Compte n'a pas de `NavigationStack` : SwiftUI n'anime pas
# une pile logée dans le détail d'une `NavigationSplitView`, et c'est
# `ONTPileAnimee` qui la remplace (#422). Un `NavigationLink` n'y trouve aucune
# pile à qui parler — il s'affiche, et **le clic ne fait rien**.
#
# C'est arrivé le 10 décembre 2026 à « Registre des droits » (#440) : écrite
# avec un `NavigationLink` nu pendant que #422 retirait la pile, l'entrée aurait
# été morte pour l'administrateur sur le Mac. **Aucun conflit git ne l'a dit** —
# les deux branches ne touchaient pas les mêmes lignes. C'est un conflit de
# sens, et seule une règle qui s'exécute l'arrête la fois suivante.
#
# ## L'alternative, qui rend ce contrôle légitime
#
# Un cas de `RouteDeVous`, sa destination dans `YouTab.destination(_:)`, et la
# ligne écrite `ONTLienDePile(RouteDeVous.<cas>) { … }`. Sur iOS, ce lien
# redevient un `NavigationLink(value:)` dans une vraie `NavigationStack` :
# l'iPhone ne perd rien.
#
# ## Sa limite connue
#
# Il ne connaît qu'un dossier et une forme. Les autres onglets portés par
# `ONTPileAnimee` (Bible, Chuqqot) ont leurs propres routes et ne sont pas
# couverts ; un `NavigationLink` construit par une fonction d'aide ailleurs lui
# échapperait. Il réduit la surface, il ne la ferme pas.

set -euo pipefail
cd "$(dirname "$0")/.."

readonly DOSSIER="app/Packages/ONTFeatures/Sources/YouFeature/Presentation"

# Toute forme : `NavigationLink {`, `NavigationLink(`, `NavigationLink("…"`.
# Les lignes de commentaire sont écartées — la documentation qui *cite* le
# défaut ne doit pas le faire rougir, sans quoi on apprendrait à ne plus
# l'écrire.
readonly MOTIF='NavigationLink *[({]'

lignes="$(git grep -nE "$MOTIF" -- "$DOSSIER" \
  | grep -vE '^[^:]+:[0-9]+: *(//|\*|/\*)' || true)"

if [[ -n "$lignes" ]]; then
  echo "::error::Dans l'onglet Compte, une ligne qui ouvre un écran passe par la pile." >&2
  echo >&2
  sed 's/^/  /' <<<"$lignes" >&2
  cat >&2 <<'AIDE'

Sur le Mac, cet onglet n'a pas de NavigationStack : un NavigationLink s'y
affiche, et le clic ne fait rien.

Écrire plutôt :

    1. un cas dans RouteDeVous (RouteDeVous.swift), avec son titre ;
    2. sa destination dans YouTab.destination(_:) ;
    3. la ligne : ONTLienDePile(RouteDeVous.<cas>) { <étiquette> }
AIDE
  exit 1
fi

echo "✓ aucun NavigationLink nu dans l'onglet Compte"
