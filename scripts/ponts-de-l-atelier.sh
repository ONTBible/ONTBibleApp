#!/usr/bin/env bash
#
# Joint au paquet de l'atelier les ponts traduits du vault privé.
#
#   ./scripts/ponts-de-l-atelier.sh <vault> <brut>
#
# Appelé par `empaqueter-l-atelier.sh`, et isolé ici pour être éprouvé seul
# (`test-ponts-de-l-atelier.sh`).
#
# ## Deux noms pour le dossier, et l'absence arrête tout
#
# Le dossier du vault privé s'appelle `atelier/` ; il deviendra `workshop/`,
# selon la règle de l'auteur du 24 décembre 2026 (un nom de dossier qui n'est
# pas de l'hébreu s'écrit en anglais). Les deux noms se lisent pendant la
# transition. S'ils existent tous les deux, l'empaquetage s'arrête : on ne
# choisit pas en silence entre deux tables.
#
# L'absence du fichier était tolérée. Mais depuis que le vault privé le porte,
# une absence ne veut plus dire « pas de ponts » : elle veut dire « le dossier
# a été renommé sans que ce script le sache ». Le paquet partait alors sans ses
# ponts, et l'app retombait sur la table publique sans que rien le signale.

set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "usage : $0 <vault> <brut>" >&2
  exit 2
fi
VAULT="$1"
BRUT="$2"

NOUVEAU="$VAULT/workshop/ponts.json"
ANCIEN="$VAULT/atelier/ponts.json"

if [ -f "$NOUVEAU" ] && [ -f "$ANCIEN" ]; then
  echo "::error::workshop/ponts.json et atelier/ponts.json existent tous deux — ne garder que workshop/ponts.json." >&2
  exit 1
elif [ -f "$NOUVEAU" ]; then
  PONTS="$NOUVEAU"
elif [ -f "$ANCIEN" ]; then
  PONTS="$ANCIEN"
else
  echo "::error::ni workshop/ponts.json ni atelier/ponts.json dans le vault — le paquet partirait sans les ponts traduits." >&2
  echo "Ce n'est pas une panne : une référence d'avant le 11 décembre 2026, qui n'avait pas encore ce fichier, ne s'empaquette plus. Empaqueter une référence récente." >&2
  exit 1
fi

cp "$PONTS" "$BRUT/ponts.json"
echo "→ ponts traduits de l'atelier : joints au paquet (${PONTS#"$VAULT/"})"
