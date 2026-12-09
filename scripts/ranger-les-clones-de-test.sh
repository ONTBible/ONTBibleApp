#!/usr/bin/env bash
#
# Les clones que `xcodebuild test` laisse derrière lui.
#
#   ./scripts/ranger-les-clones-de-test.sh            les relever
#   ./scripts/ranger-les-clones-de-test.sh --ranger   les retirer
#
# ## Ce que ça répare
#
# `xcodebuild test` **clone** le simulateur de destination pour répartir les
# épreuves — c'est la parallélisation, et elle est nécessaire : mesuré le
# 9 décembre 2026, la suite de l'app dépasse **560 secondes** sans elle, contre
# une trentaine avec.
#
# Les clones portent le nom `<base> · <hôte>-<n>` et **survivent à la
# campagne**. Le 9 décembre, `ONT SIM · m3max-ont` et `· m3max-ont-2` sont
# restés amorcés dans le Device Hub de l'auteur, qui les a vus avant moi :
#
#     « ça a lancé ONT SIM · m3max-ont-2 alors que ONT SIM est libre »
#
# ## Pourquoi un relevé plutôt qu'un `-parallel-testing-enabled NO`
#
# Couper la parallélisation ferait disparaître les clones — et rendrait la
# suite dix fois plus lente, pour un défaut qui n'est pas elle.
#
# > **Le défaut n'est pas que les clones naissent, c'est qu'ils restent.**
#
# C'est la règle du dépôt sur `DeviceFS`, écrite au `CLAUDE.md` de la racine :
# « le vider après une telle campagne fait partie de la campagne ».
#
# ## Et ils coûtent deux fois
#
# - **de la place** : chaque clone porte sa propre copie des données. Le disque
#   de cette machine est tombé à zéro deux fois cette année ;
# - **de l'attention** : ils s'ajoutent à la liste du Device Hub, où l'auteur
#   choisit sur quoi il regarde. Un simulateur qu'on n'a pas voulu, portant
#   presque le nom d'un qu'on a voulu, est une invitation à se tromper.
#
# ## Ce script ne supprime **que** des clones
#
# Un clone se reconnaît à `·` suivi d'un nom d'hôte — jamais un simulateur
# nommé à la main. La garde est double : le motif, et le refus de toucher à
# quoi que ce soit que `simctl` ne décrive pas comme tel.

set -euo pipefail

RANGER=false
[ "${1:-}" = "--ranger" ] && RANGER=true

# Le motif des clones de xcodebuild : « Base · hôte » ou « Base · hôte-2 ».
#
# L'espace insécable autour du point médian est celui qu'Xcode emploie. Le
# chercher littéralement, et non par un `·` seul : un simulateur que
# quelqu'un aurait nommé « ONT · relecture » n'est pas un clone de test.
readonly MOTIF=' · [a-zA-Z0-9][-a-zA-Z0-9]*$'

releve="$(xcrun simctl list devices -j | python3 -c "
import json, re, sys

motif = re.compile(r'$MOTIF')
for runtime, appareils in json.load(sys.stdin)['devices'].items():
    for d in appareils:
        if motif.search(d['name']):
            print(f\"{d['udid']}\t{d['state']}\t{d['name']}\")
")"

if [ -z "$releve" ]; then
  echo "✓ aucun clone de test — rien à ranger"
  exit 0
fi

nombre="$(printf '%s\n' "$releve" | wc -l | tr -d ' ')"
echo "$nombre clone(s) de test :"
printf '%s\n' "$releve" | while IFS=$'\t' read -r udid etat nom; do
  printf '  %-34s %-10s %s\n' "$nom" "$etat" "${udid:0:8}"
done

if ! $RANGER; then
  echo
  echo "Pour les retirer : $0 --ranger"
  # Un relevé qui rougit : en CI, des clones laissés sont un défaut de la
  # campagne précédente, et la suivante hériterait de leur place sur le disque.
  [ -n "${CI:-}" ] && exit 1
  exit 0
fi

echo
printf '%s\n' "$releve" | while IFS=$'\t' read -r udid etat nom; do
  # Éteindre avant de supprimer : un simulateur amorcé garde ses fichiers
  # ouverts, et la suppression rend alors la place plus tard — ou pas du tout.
  # C'est la même mécanique que les runtimes que `CoreSimulatorService`
  # retenait, 30 Go invisibles au `du`.
  [ "$etat" = "Booted" ] && xcrun simctl shutdown "$udid" 2>/dev/null || true
  xcrun simctl delete "$udid" >/dev/null 2>&1 && echo "  retiré : $nom"
done

echo "✓ rangé"
