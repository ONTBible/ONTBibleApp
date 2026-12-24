#!/bin/sh
# Garde l'index seul d'une langue de fiches trop lourde pour le paquet.
#
#     sh scripts/trim-shemot-languages.sh <dossier des données>
#
# Appelé par `corpus.sh` (le paquet iOS et le build Android local) et par le
# job `android` de `tests.yml`, qui recopie `dist/` à la main : la règle vit
# ici une seule fois, pour que l'APK de la CI soit celui qu'on construit sur
# la machine. Sans bit exécutable, délibérément : c'est une étape, pas un
# geste, et `engendrer-les-alias.sh` ne lui donne pas d'alias.
#
# La règle, posée par iOS le 24 décembre 2026 (#911) : au-delà de 2 Mo
# compressés, une langue ne garde que son `index.json` — ses corps se
# téléchargent, seulement ceux de la langue de l'interface. Elle porte sur la
# mesure et non sur une liste : une langue qui n'a encore que vingt fiches
# embarque tout, et passera d'elle-même à l'index seul le jour où elle
# grossira. En attendant leurs corps, les fiches restent entièrement
# françaises — la liseuse n'affiche un titre traduit que si sa part est là.
#
# Les mots d'or traduits (`glossary/<langue>/`) suivent la même règle, mesurés
# à part : ~400 Ko compressés par langue le 24 décembre 2026, donc embarqués
# entiers tant qu'ils ne grossissent pas.
set -eu
data="${1:?le dossier des données}"
LANGUAGE_BUNDLE_LIMIT=$((2 * 1024 * 1024))
for layer in shemot glossary; do
  for language_dir in "$data/$layer"/*/; do
    [ -f "${language_dir}index.json" ] || continue
    compressed=0
    for file in "${language_dir}"*.json; do
      compressed=$((compressed + $(gzip -9c "$file" | wc -c)))
    done
    if [ "$compressed" -gt "$LANGUAGE_BUNDLE_LIMIT" ]; then
      find "$language_dir" -name '*.json' ! -name index.json -delete
      echo "→ $layer/$(basename "$language_dir") : $((compressed / 1024)) Ko compressés, l'index seul embarque"
    fi
  done
done
