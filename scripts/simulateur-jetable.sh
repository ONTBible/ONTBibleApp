#!/usr/bin/env bash
#
# Un simulateur le temps d'un travail, puis plus rien.
#
#   eval "$(./scripts/simulateur-jetable.sh --prendre)"   # pose $SIM_UDID
#   ./scripts/simulateur-jetable.sh --rendre              # le supprime, par $SIM_UDID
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
#
# ## Une marque par simulateur, jamais un fichier commun
#
# `--prendre` **crée toujours** son simulateur, et pose une marque à son UDID
# dans `$MARQUES`. `--rendre` reprend l'UDID que `--prendre` a exporté —
# `$SIM_UDID`, ou un UDID passé en argument — et ne supprime que s'il porte une
# marque. Rien n'est jamais déduit d'un nom, ni d'un fichier qu'une autre
# session pourrait réécrire.
#
# Jusqu'au 10 décembre 2026, la marque était **un seul fichier par
# utilisateur**, et `--prendre` **empruntait** un `ONT SIM` existant au lieu
# d'en créer un. Deux défauts, et le même soir ils ont tué deux campagnes :
#
#   - la marque commune gardait le dernier qui l'avait écrite. Une session a
#     rendu le simulateur d'une autre, en plein `xcodebuild test` — « Invalid
#     device state… server died », à 128 épreuves sur 285 ;
#   - l'emprunt faisait de deux sessions les locataires d'un même appareil :
#     la première qui rendait supprimait celui où l'autre tournait encore.
#
# > **On ne rend que ce qu'on a créé, et on ne le retrouve que par son UDID.**
#
# Un homonyme — le simulateur de l'auteur, ou celui d'une session voisine — fait
# renommer le nôtre en `ONT SIM · <udid court>` : deux appareils du même nom
# rendraient ambiguë la résolution par nom des autres scripts.
#
# ## Le runtime : le plus récent installé, jamais un numéro écrit ici
#
# Le script épinglait `iOS-27-2`. Le 23 décembre 2026, seul le 27.3 restait
# installé, et `--prendre` échouait sur « Invalid runtime » : une mise à jour
# d'Xcode suffisait à le casser, sans qu'aucune ligne du dépôt ait bougé.
# `--prendre` demande donc à `simctl` les runtimes iOS **disponibles** et prend
# le plus récent, comparé **par nombres** — 27.10 passe devant 27.3, ce
# qu'un tri de chaînes inverserait. `ONT_SIM_RUNTIME` le remplace toujours.
#
# `scripts/test-disposable-simulator.sh` l'éprouve contre un faux `xcrun`, et
# rougit contre la version d'avant.

set -euo pipefail

readonly MARQUES="${TMPDIR:-/tmp}/ont-simulateur-jetable-$(id -u).d"

readonly NOM="${ONT_SIM_NOM:-ONT SIM}"
readonly MODELE="${ONT_SIM_MODELE:-com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro}"

newest_ios_runtime() {
  xcrun simctl list runtimes available -j | python3 -c "
import json, sys
ios = [r for r in json.load(sys.stdin)['runtimes']
       if r.get('platform') == 'iOS' and r.get('isAvailable', True)]
if ios:
    newest = max(ios, key=lambda r: tuple(int(p) for p in r['version'].split('.')))
    print(newest['identifier'])
"
}

homonymes() {
  xcrun simctl list devices available -j | python3 -c "
import json, sys
nom = sys.argv[1]
print(sum(d['name'] == nom for v in json.load(sys.stdin)['devices'].values() for d in v))
" "$NOM"
}

prendre() {
  local udid nom="$NOM" runtime="${ONT_SIM_RUNTIME:-}"
  if [ -z "$runtime" ]; then
    runtime="$(newest_ios_runtime)"
  fi
  if [ -z "$runtime" ]; then
    echo "aucun runtime iOS installé — Xcode ▸ Settings ▸ Components, ou ONT_SIM_RUNTIME" >&2
    return 1
  fi
  udid="$(xcrun simctl create "$NOM" "$MODELE" "$runtime")"

  # La marque avant tout le reste : si la suite échoue, `--rendre` sait encore
  # que ce simulateur est le nôtre.
  mkdir -p "$MARQUES"
  : > "$MARQUES/$udid"

  if [ "$(homonymes)" -gt 1 ]; then
    nom="$NOM · ${udid:0:8}"
    xcrun simctl rename "$udid" "$nom"
  fi

  echo "export SIM_UDID='$udid'"
  echo "# « $nom » créé (${udid:0:8}) — il sera rendu à la fin." >&2
}

rendre() {
  local udid="${1:-${SIM_UDID:-}}"

  if [ -z "$udid" ] || [ ! -f "$MARQUES/$udid" ]; then
    echo "  rien à rendre — ${udid:+${udid:0:8} }n'a pas été créé par --prendre"
    return 0
  fi

  rm -f "$MARQUES/$udid"

  # Éteindre avant de supprimer : un simulateur amorcé garde ses fichiers
  # ouverts, et la place revient alors plus tard — ou pas du tout. C'est la
  # mécanique des 30 Go que `CoreSimulatorService` retenait le 2 décembre,
  # invisibles au `du`.
  xcrun simctl shutdown "$udid" 2>/dev/null || true
  if xcrun simctl delete "$udid" 2>/dev/null; then
    echo "  rendu : ${udid:0:8}"
  else
    echo "::warning::${udid:0:8} n'a pas pu être rendu" >&2
  fi

  # **Et rien d'autre.** Un premier jet rangeait aussi tout appareil nommé
  # « <base> · <hôte> », les prenant pour des clones de `xcodebuild`. Or
  # `tests.yml` crée délibérément un exemplaire **par runner** sous ce nom-là
  # (« Nommer un simulateur unique le rend partagé »), et le runner s'appelle
  # `m3max-ont-2`. Ce qui sépare les deux n'est pas une forme, c'est une
  # origine — d'où la marque.
}

case "${1:-}" in
  --prendre) prendre ;;
  --rendre)  shift; rendre "$@" ;;
  *)
    echo "usage : $0 --prendre | --rendre [udid]" >&2
    exit 64
    ;;
esac
