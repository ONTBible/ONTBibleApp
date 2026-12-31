#!/usr/bin/env bash
#
# Retire des produits de compilation l'interface périmée d'un paquet.
#
#   ./scripts/remove-stale-swift-modules.sh <DerivedData>/Build/Products/Debug-iphonesimulator
#
# ## Pourquoi
#
# Les runners gardent leur DerivedData d'un run à l'autre, et deux schémas y
# bâtissent le même paquet de deux façons :
#
#   -scheme ONT         PackageFrameworks/ReadingFeature.framework, interface DEDANS
#   -scheme ONTUITests  ReadingFeature.swiftmodule, au premier niveau
#
# `ONT` ne réécrit jamais le second, mais il le lit s'il existe. Au run suivant,
# l'app se compile donc contre l'interface du run précédent : « Extra argument »
# sur un paramètre neuf (#1008, trois rouges le 25/12/26), ou, si l'interface
# reste compatible à la compilation, un plantage au lancement (9/12/26, #415).
#
# Seul un paquet bâti en vrai framework est concerné. Ceux dont le framework
# porte le suffixe `_PackageProduct` laissent leur interface au premier niveau,
# et `ONT` la tient à jour lui-même : on n'y touche pas.
set -euo pipefail

products="${1:?usage : remove-stale-swift-modules.sh <dossier des produits>}"

removed=0
for framework in "$products"/PackageFrameworks/*.framework; do
  [ -d "$framework" ] || continue
  module="$(basename "$framework" .framework)"
  case "$module" in *_PackageProduct) continue ;; esac
  stale="$products/$module.swiftmodule"
  [ -e "$stale" ] || continue
  rm -rf "$stale"
  echo "retiré : $module.swiftmodule"
  removed=$((removed + 1))
done
echo "$removed interface(s) périmée(s) retirée(s)"
