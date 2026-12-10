#!/usr/bin/env bash
# Dit si une poussée sur une branche de livraison porte de quoi faire un build
# Apple — et donc si elle mérite une place du quota de téléversement.
#
#   delivery-needed.sh <base> <tête>   compare par l'API GitHub (GH_REPO requis)
#   delivery-needed.sh --files         lit une liste de fichiers sur l'entrée
#
# Imprime `true` ou `false` sur la sortie, et la raison sur l'erreur.
#
# ## Pourquoi
#
# Gloire, le 10 décembre 2026 : une promotion qui ne porte que le pipeline ou le
# backend envoyait quand même un build iOS à Apple, et Apple limite les
# téléversements par plateforme et par jour. Le site lit le pipeline sur `dev` :
# chaque correction de ses données coûtait une place, sans rien d'utile pour
# l'app.
#
# ## Ce dont les builds Apple sont faits
#
# - `app/`, tout entier : les sources, le projet, le corpus embarqué, la fiche ;
# - ce qui **engendre** `Schema.swift`, compilé dans l'app sans être committé :
#   le schéma, le générateur et son binaire.
#
# Les épreuves vivent sous `app/` mais ne partent jamais dans le build envoyé :
# une PR qui ne touche qu'elles ne mérite pas de place.
#
# Le corpus que la CI embarque vient aussi du pipeline et du vault ; un build
# qui ne part pas garde le sien, et l'app télécharge le corpus du site de toute
# façon. Ce n'est donc pas une raison de livrer.
set -euo pipefail

CE_DONT_L_APP_EST_FAITE='^(app/|pipeline/src/schema\.rs$|pipeline/src/codegen/|pipeline/src/bin/engendrer\.rs$|pipeline/src/emissions\.rs$)'
HORS_DU_BUILD='^app/(Tests|UITests)/|^app/Packages/[^/]+/Tests/'
# L'API de comparaison ne liste que 300 fichiers : au-delà, on ne sait pas.
PLAFOND=300

decider() {
  local fichiers="$1" nombre touches
  nombre=$(printf '%s\n' "$fichiers" | grep -c . || true)
  if [ "$nombre" -ge "$PLAFOND" ]; then
    echo "au moins $PLAFOND fichiers changés : la liste est tronquée, on livre par prudence" >&2
    echo true; return
  fi
  touches=$(printf '%s\n' "$fichiers" | grep -E "$CE_DONT_L_APP_EST_FAITE" | grep -vE "$HORS_DU_BUILD" || true)
  if [ -n "$touches" ]; then
    echo "l'app a changé : $(printf '%s\n' "$touches" | head -3 | tr '\n' ' ')" >&2
    echo true; return
  fi
  echo "rien de ce dont l'app est faite n'a changé ($nombre fichier(s), ailleurs)" >&2
  echo false
}

if [ "${1:-}" = "--files" ]; then
  decider "$(cat)"
  exit 0
fi

base="${1:-}"
tete="${2:?usage : delivery-needed.sh <base> <tête>}"
if [ -z "$base" ]; then
  echo "aucune livraison réussie connue sur cette branche : on livre" >&2
  echo true
  exit 0
fi
decider "$(gh api "repos/${GH_REPO:?GH_REPO requis}/compare/$base...$tete" --jq '.files[].filename')"
