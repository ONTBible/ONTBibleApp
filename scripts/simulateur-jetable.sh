#!/usr/bin/env bash
#
# Un simulateur le temps d'un travail, puis plus rien.
#
#   eval "$(./scripts/simulateur-jetable.sh --prendre)"   # pose $SIM_UDID
#   ./scripts/simulateur-jetable.sh --rendre              # le reprend
#
# Ou, le plus souvent, par `eprouver-l-app.sh` qui s'en sert tout seul.
#
# ## Pourquoi
#
# Mot de l'auteur, le 9 décembre 2026 :
#
#     « en vrai je ne les utilise jamais moi-même les sim, donc il peut très
#       bien en rester zéro dès que les jobs sont terminés — comme ça ça
#       m'économise aussi de la place sur mon MacBook »
#
# Il reprenait celui du 4 décembre, déjà inscrit dans `tests.yml` : « je ne
# veux pas polluer ma machine pour rien ».
#
# ## Les mesures qui décident, prises le 9 décembre 2026
#
# | | |
# |---|---|
# | créer | **0,4 s** |
# | amorcer | **17,5 s** |
# | un simulateur **neuf** | **348 Mo** |
# | `ONT SIM` après des mois d'usage | **4,4 Go** |
# | les 20 simulateurs de la machine | **36 Go** |
# | place libre ce jour-là | **16 Gi sur 460** |
#
# Le cycle coûte donc **une vingtaine de secondes** par campagne, et rend
# **quatre gigaoctets**. L'écart entre 348 Mo et 4,4 Go n'est pas le simulateur :
# ce sont les apps installées et les caches qui s'y accumulent, campagne après
# campagne, et que rien ne nettoie.
#
# > **Un simulateur ne grossit pas parce qu'il existe, mais parce qu'il dure.**
#
# ## Ce que ça ne remplace pas
#
# Les runtimes — **33 Go** — ne partent pas avec les simulateurs, et c'est
# heureux : sans eux, créer demanderait de retélécharger sept gigaoctets. Ils se
# nettoient à part, et `veiller-sur-l-espace.py` du vault les surveille.
#
# ## Le nom est celui que les scripts attendent
#
# `ONT SIM`, et non « ONT jetable » : `captures.sh`, les lancements et la skill
# du projet le résolvent **par ce nom-là**. Un simulateur éphémère qui
# s'appellerait autrement obligerait à retoucher chacun d'eux — et le premier
# oublié chercherait un appareil qui n'existe plus.
#
# Le rangement ne se fie donc pas au nom : il retient l'**UDID** qu'il a créé,
# et ne supprime que celui-là. Un `ONT SIM` que l'auteur aurait fait lui-même
# n'est jamais touché.

set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
# Hors du dépôt, et par utilisateur : deux sessions qui travaillent en même
# temps ne doivent pas se rendre le simulateur l'une de l'autre.
readonly MARQUE="${TMPDIR:-/tmp}/ont-simulateur-jetable-$(id -u)"

readonly NOM="${ONT_SIM_NOM:-ONT SIM}"
readonly MODELE="${ONT_SIM_MODELE:-com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro}"
readonly RUNTIME="${ONT_SIM_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-27-2}"

prendre() {
  # **Un simulateur qui porte déjà ce nom est emprunté, non remplacé.**
  #
  # L'auteur peut en avoir un ouvert, ou une session voisine. Le supprimer pour
  # le recréer lui retirerait son écran sous les yeux — et c'est exactement ce
  # qu'il a signalé le 9 décembre, dans l'autre sens.
  local existant
  existant="$(xcrun simctl list devices available -j | python3 -c "
import json, sys
nom = '''$NOM'''
trouve = [d for v in json.load(sys.stdin)['devices'].values() for d in v if d['name'] == nom]
print(trouve[0]['udid'] if trouve else '')
")"

  if [ -n "$existant" ]; then
    # Pas de marque posée : on ne rendra pas ce qu'on n'a pas pris.
    echo "export SIM_UDID='$existant'"
    echo "# « $NOM » existait déjà — emprunté, il ne sera pas supprimé." >&2
    return 0
  fi

  local udid
  udid="$(xcrun simctl create "$NOM" "$MODELE" "$RUNTIME")"
  printf '%s' "$udid" > "$MARQUE"
  echo "export SIM_UDID='$udid'"
  echo "# « $NOM » créé (${udid:0:8}) — il sera rendu à la fin." >&2
}

rendre() {
  if [ ! -f "$MARQUE" ]; then
    echo "  rien à rendre — le simulateur n'avait pas été créé ici"
    return 0
  fi

  local udid
  udid="$(cat "$MARQUE")"
  rm -f "$MARQUE"

  # Éteindre avant de supprimer : un simulateur amorcé garde ses fichiers
  # ouverts, et la place revient alors plus tard — ou pas du tout. C'est la
  # mécanique des 30 Go que `CoreSimulatorService` retenait le 2 décembre,
  # invisibles au `du`.
  xcrun simctl shutdown "$udid" 2>/dev/null || true
  if xcrun simctl delete "$udid" 2>/dev/null; then
    echo "  rendu : « $NOM » (${udid:0:8})"
  else
    echo "::warning::« $NOM » (${udid:0:8}) n'a pas pu être rendu" >&2
  fi

  # **Et rien d'autre.**
  #
  # Un premier jet rangeait aussi tout appareil nommé « <base> · <hôte> », les
  # prenant pour des clones de `xcodebuild`. C'était une méprise, signalée par
  # Pinkha et confirmée par la manageuse sur trois sources : `tests.yml` crée
  # délibérément un exemplaire **par runner**, sous ce nom-là.
  #
  #     tests.yml : « Nommer un simulateur unique le rend partagé. »
  #
  # Le 4 décembre 2026 à 12h22, deux commits ont pris le même `ONT SIM` et le
  # second l'a réinitialisé pendant que le premier s'y connectait. Le suffixe
  # `· <runner>` **est le correctif** ; mon script le prenait pour la fuite, et
  # l'aurait supprimé en plein job.
  #
  # Et aucun motif de nom ne peut les séparer : le runner s'appelle
  # littéralement `m3max-ont-2`, donc son nom finit par `-2` comme finirait un
  # clone.
  #
  # > **Ce qui sépare les deux n'est pas une forme, c'est une origine.**
  #
  # D'où la seule règle sûre : ne supprimer que l'UDID qu'on a soi-même écrit
  # dans la marque. Elle ne dépend d'aucune convention de nom, et vaut quel que
  # soit le runner qui travaille à côté.
}

case "${1:-}" in
  --prendre) prendre ;;
  --rendre)  rendre ;;
  *)
    echo "usage : $0 --prendre | --rendre" >&2
    exit 64
    ;;
esac
