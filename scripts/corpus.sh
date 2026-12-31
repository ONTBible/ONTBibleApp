#!/usr/bin/env bash
#
# Le vault devient des données, puis un projet Xcode.
#
#   ./scripts/corpus.sh
#
# Trois gestes qui vont toujours ensemble, et qu'on ne veut pas voir se
# désynchroniser :
#
#   1. le pipeline lit le vault et écrit `dist/`
#   2. le schéma engendre les DTO Swift
#   3. `dist/` est recopié dans les ressources de l'app
#   4. `xcodegen` engendre le projet, qui n'est pas committé
#
# C'était `npm run app`. Le pipeline est en Rust depuis le 14 août 2026 : un
# binaire, sans runtime à installer — ni sur cette machine, ni dans les deux CI
# qui le rejouent.

set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RACINE"

vert=$'\033[32m'; fin=$'\033[0m'

# `--release` et non le profil de développement.
#
# Le pipeline parcourt le corpus entier avec des expressions rationnelles
# Unicode ; en débogage il met une trentaine de secondes là où il en met deux.
# La compilation du binaire est mise en cache par cargo, donc on ne la paie
# qu'une fois.
# **L'estampille du corpus vient d'ici, pas du pipeline.**
#
# La date du dernier commit du vault — celle de son *contenu*, et non de sa
# compilation. C'est elle qui permet à une liseuse de savoir si le corpus publié
# est plus récent que celui qu'elle embarque ; une empreinte dit que deux corpus
# diffèrent, jamais lequel vient après.
#
# Le pipeline ne lit pas `.git` lui-même : il resterait dépendant de la forme du
# checkout — un export d'archive, un `--depth 1`, un vault copié sans `.git`, et
# il tomberait. Il reste une fonction pure de ses entrées.
#
# Vide si le vault n'est pas un dépôt git. Les liseuses refusent alors le
# manifeste publié, ce qui gèle la mise à jour au lieu de risquer un corpus
# remplacé par du plus ancien. Un texte figé se voit ; un texte silencieusement
# rajeuni à l'envers ne se voit pas.
# **En UTC, terminée par `Z`, et c'est une contrainte, pas un goût.** Les
# liseuses comparent ces dates comme des chaînes : deux écritures du même instant
# s'ordonnent alors à l'envers dès que le fuseau diffère.
#
#     "2026-08-30T00:14:00Z"  <  "2026-08-30T02:14:00+02:00"     → vrai
#
# L'app garderait le plus ancien des deux corpus en croyant garder le plus
# récent — le défaut d'aujourd'hui, mais sous une date bien formée, donc bien
# plus difficile à voir qu'un champ vide.
#
# `%cI` ne convient pas : il rend l'offset du commit. Et `--date=format:` garde
# l'heure **du commit** en y collant notre `Z` — une date fausse de deux heures,
# parfaitement plausible. Il faut `format-local` avec `TZ=UTC`, qui convertit.
# ## Deux sources, et l'estampille prend la plus récente
#
# Elle ne datait que le **vault**. C'est ce que `pipeline/src/config.rs:20` dit
# vouloir — « la date de son contenu, pas de sa compilation » — et c'était juste
# tant que seul le vault décidait du contenu.
#
# Il ne décide pas de tout. La glose de `Besorot` vit dans
# `pipeline/src/config.rs`, table `SECTIONS` : la changer modifie les octets du
# corpus **sans bouger l'estampille**. Les deux gardes se referment alors sur le
# lecteur :
#
#     SourcesUpdater:327   if let estampille, !(estampille < plancher) { return }
#                          une estampille égale garde le corpus du disque
#     SourcesUpdater:220   publiee > plancher  &&  publiee > estampilleActive
#                          un corpus republié à estampille égale est « rienDeNeuf »
#
# **Mesuré le 1er décembre 2026** : les deux vitrines, iOS et macOS, ont affiché
# « les besorot — annonce royale d'un acte accompli » avec un bundle qui portait
# « l'annonce royale de l'accompli ». Le corpus du disque, téléchargé pendant le
# lancement même, répondait à sa place.
#
# > ==Une métadonnée exacte qui répond à une autre question que celle qu'on lui
# > pose.== Elle dit « quel contenu du **vault** est le plus récent », et on lui
# > fait dire « quel **corpus** est le plus récent ».
#
# Ce n'est pas « jamais » : dès que le vault bouge, l'estampille avance et le
# corpus part. Mais ==une correction de pipeline seule est indélivrable==, et
# elle voyage en passager du prochain commit du vault sans que personne fasse le
# lien.
#
# **Le déterminisme est préservé**, et c'est ce qui interdisait un horodatage de
# compilation : deux exécutions sur le même couple de checkouts rendent le même
# octet, donc aucun retéléchargement inutile. On prend un **maximum de deux
# dates de commit**, pas l'heure qu'il est.
VAULT="${ONT_VAULT:-$(cd "$(dirname "$0")/../../ONTBibleTranslation" && pwd)}"
PIPELINE="$(cd "$(dirname "$0")/.." && pwd)"

# On passe par l'**epoch** pour comparer : deux entiers se comparent sans
# connaître de fuseau, là où deux chaînes formatées demandent de faire confiance
# au formatage des deux côtés.
EPOCH_VAULT="$(git -C "$VAULT" log -1 --format=%ct 2>/dev/null || true)"
EPOCH_PIPELINE="$(git -C "$PIPELINE" log -1 --format=%ct 2>/dev/null || true)"
EPOCH=""
for e in "$EPOCH_VAULT" "$EPOCH_PIPELINE"; do
  [ -n "$e" ] || continue
  if [ -z "$EPOCH" ] || [ "$e" -gt "$EPOCH" ]; then EPOCH="$e"; fi
done

# Le dépôt qui porte la date retenue. C'est **lui** qui formate l'estampille,
# par le chemin git — le témoin plus bas la recoupera par le chemin système.
#
# ==Les deux chemins doivent rester indépendants.== Formater des deux côtés
# avec `date` rendrait le témoin identique par construction : un contrôle qui ne
# peut plus rougir. C'est la faute qu'on a failli poser ici en passant par
# l'epoch des deux côtés.
if [ -n "$EPOCH_PIPELINE" ] && [ "$EPOCH" = "$EPOCH_PIPELINE" ]; then
  DEPOT_DATANT="$PIPELINE"
else
  DEPOT_DATANT="$VAULT"
fi
ONT_GENERE="$(TZ=UTC git -C "$DEPOT_DATANT" log -1 \
  --date=format-local:%Y-%m-%dT%H:%M:%SZ --format=%cd 2>/dev/null || true)"

# **Le recoupement, et il n'est pas décoratif.**
#
# Ce qui précède est juste aujourd'hui. Le jour où quelqu'un retire `TZ=UTC`, ou
# revient à `--date=format:` en trouvant `format-local` obscur — ce que j'ai
# failli faire moi-même —, la commande rend l'heure **du commit** avec un `Z`
# collé dessus. Vingt signes, secondes présentes, `Z` final : la garde de forme
# du pipeline la laisse passer, celle des liseuses aussi, et la chaîne publie
# une date fausse de deux heures.
#
# On recalcule donc par un chemin qui ne connaît aucun fuseau — l'horodatage
# brut du commit — et on refuse si les deux ne concordent pas. Le défaut devient
# impossible au lieu d'être évité par un commentaire.
if [ -n "$ONT_GENERE" ]; then
  # **Le témoin recoupe le même epoch que l'estampille retenue**, et non plus
  # celui du vault : depuis que la date peut venir du pipeline, recouper le
  # vault ferait rougir la garde à chaque fois que le pipeline gagne — un
  # contrôle qui refuse ce qu'il doit laisser passer.
  #
  # Il reste utile : il confronte deux chemins de formatage du **même** instant,
  # et c'est le fuseau qu'il surveille, pas la source.
  # BSD et GNU ne prennent pas le même drapeau ; on essaie les deux.
  TEMOIN="$(date -u -r "$EPOCH" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null \
         || date -u -d "@$EPOCH" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || true)"
  if [ -z "$TEMOIN" ]; then
    echo "✗ impossible de recouper l'estampille — ni date -r ni date -d" >&2
    exit 1
  fi
  if [ "$ONT_GENERE" != "$TEMOIN" ]; then
    echo "✗ l'estampille ne concorde pas avec l'horodatage du commit :" >&2
    echo "    calculée : $ONT_GENERE" >&2
    echo "    attendue : $TEMOIN" >&2
    echo "  La date porte un « Z » sans être en UTC. Vérifier TZ et format-local." >&2
    exit 1
  fi
fi
export ONT_GENERE
if [ -n "$ONT_GENERE" ]; then
  # **Nommer la source retenue**, pas « le vault » : depuis que l'estampille
  # peut venir du pipeline, un message qui dit toujours « vault » est un texte
  # qui ne décrit plus ce qu'il fait — et c'est précisément ce genre de phrase
  # qu'on relit sans la voir.
  if [ "$DEPOT_DATANT" = "$PIPELINE" ]; then QUI="pipeline"; else QUI="vault"; fi
  echo "→ le corpus — $QUI du $ONT_GENERE"
else
  echo "→ le corpus — sans estampille : la mise à jour à distance restera gelée"
fi
cargo run --manifest-path pipeline/Cargo.toml --bin ont-pipeline --release --quiet

# ─────────────────────────────────────────────────────────────────────────────
# Le corpus publié ne porte pas d'atelier
# ─────────────────────────────────────────────────────────────────────────────
#
# `in-writing/` porte le travail en cours — 183 unités au 9 décembre 2026,
# contre 60 publiées. Elles ne sont relues par personne, et ce qui part dans
# `dist/` part sur `ontbible.com`, **en clair et sans jeton** : l'app le tire
# d'une simple URL (`SourcesUpdater.swift`). Une sortie accidentelle n'est donc
# pas rattrapable — on ne reprend pas un fichier servi.
#
# ## La garde mesure le produit, non l'intention
#
# Le réflexe serait de vérifier `ONT_ATELIER`. Ce serait mesurer **ce qu'on a
# demandé**, pas ce qui a été écrit : un défaut dans `arbres()`, un défaut
# ailleurs, ou un `dist/` laissé par une construction d'atelier précédente
# passeraient tous les trois.
#
# C'est la même faute que le dépôt connaît déjà : « un contrôle qui lit du code
# mesure la façon d'écrire, pas ce qui est écrit ». Ici, on lit le JSON.
#
# ## Pourquoi un grep et non un parseur
#
# `"status":"atelier"` est la forme exacte que `serde` écrit — l'enum porte
# `#[serde(rename_all = "lowercase")]`, et le sérialiseur n'insère pas
# d'espaces. Une épreuve Rust fixe cette forme, pour qu'un changement de
# sérialisation fasse rougir au lieu de rendre ce grep muet.
echo "→ le corpus publié ne porte pas d'atelier"
if WORKSHOP_FOUND="$(grep -rl '"status":"atelier"' dist/ 2>/dev/null)"; then
  echo "::error::Le corpus construit porte des unités d'atelier — rien n'est publié." >&2
  echo "Fichiers en cause :" >&2
  printf '  %s\n' $WORKSHOP_FOUND >&2
  echo >&2
  echo "in-writing/ ne doit jamais atteindre dist/, qui est servi en clair sur" >&2
  echo "ontbible.com. Reconstruire sans ONT_WORKSHOP ni ONT_ATELIER :" >&2
  echo "    unset ONT_WORKSHOP ONT_ATELIER && rm -rf dist && ./scripts/corpus.sh" >&2
  exit 1
fi

# Les DTO Swift, engendrés depuis `schema.rs`.
#
# **Inconditionnel, et c'est le point.** Aucun déclencheur à écrire, donc aucun
# filtre de chemins à oublier de mettre à jour : le fichier est réécrit à chaque
# fois, il ne peut pas être périmé. C'est la même règle que `ONT.xcodeproj`, et
# pour la même raison — committer les deux, c'est garantir qu'ils divergeront.
echo "→ le schéma Swift"
cargo run --manifest-path pipeline/Cargo.toml --bin engendrer --release --quiet

echo "→ les ressources de l'app"
# `rm -rf` d'abord : une copie par-dessus laisserait en place un livre retiré
# du vault, que l'app continuerait d'afficher sans que rien ne l'explique.
rm -rf app/Resources/data
mkdir -p app/Resources/data
# ## Ce qu'on embarque est **nommé**, et le reste ne suit pas
#
# Une copie du dossier entier ferait entrer dans les deux apps tout ce que le
# pipeline se met à produire, sans que personne l'ait décidé. La liste nommée
# est donc la décision, et non une commodité.
#
# **`dist/sources/` voyage à moitié, et la moitié est nommée.**
#
# Le contrat du 7 septembre 2026 les excluait toutes : hébreu, grec, guèze,
# latin se téléchargeraient à la demande, plusieurs dizaines de mégaoctets pour
# un corpus complet que la plupart des lecteurs n'ouvriraient jamais.
#
# **Amendé par l'auteur le 11 septembre 2026**, et l'amendement tient à une
# asymétrie que le contrat traitait comme une symétrie : *l'hébreu n'est pas une
# langue source parmi d'autres*. C'est la langue de la quasi-totalité du corpus
# ONT — c'est lui qu'on ouvre en touchant un verset, pas le latin. Le mettre à
# la demande, c'est mettre la fonctionnalité elle-même à la demande.
#
# Donc : `he-wlc` embarque, le reste se télécharge. 476 Ko aujourd'hui pour
# Bereshit, quelques mégaoctets quand les soixante-dix livres seront traduits —
# le prix d'une langue, pas de quatre.
#
# Le manifeste voyage avec, et il le faut : sans lui, la liseuse ne sait ni
# quels témoins existent, ni comment les nommer à l'écran.
#
# L'exclusion était déjà vraie avant d'être écrite, par le simple fait que
# personne ne l'avait ajoutée. Une absence déduite se comble un jour par
# mégarde ; une absence motivée s'interroge — et celle-ci vient de l'être.
#
# Côté Android, la garde `verifierLeCorpus` refuse ce qui arrive ici sans
# lecteur. Elle ne surveille pas ce que le pipeline produit — elle surveille ce
# que ces deux lignes décident de faire traverser.
cp dist/*.json app/Resources/data/
cp -R dist/books app/Resources/data/
# **Les fiches de Shem partagées** — l'index sans corps et une part par
# lettre, depuis le 24 décembre 2026. iOS, macOS et Android les lisent à la
# place de `shemot.json`, qui reste copié : il ne répond que si l'index manque.
if [ -d dist/shemot ]; then
  cp -R dist/shemot app/Resources/data/
fi

# **Les fiches traduites, une langue par dossier** — `shemot/en/index.json`
# (les titres) et `shemot/en/<part>.json` (les corps), depuis le 24 décembre
# 2026. Elles traversent avec la copie ci-dessus.
#
# Mais une langue entière pèse autant que le français : mesuré sur la copie
# d'essai du vault, 2,11 Mo compressés pour l'anglais, 2,15 Mo pour
# l'espagnol. Au-delà de 2 Mo compressés, le paquet ne garde que l'index de
# la langue, et les corps se téléchargent — seulement ceux de sa langue, voir
# `CorpusUpdater`. En attendant, chaque fiche reste **entièrement** française,
# titre compris : la liseuse n'affiche un titre traduit que si la part de son
# corps est là (`ShemotShelf`). Une part arrivée fait basculer ses fiches au
# prochain chargement.
#
# La règle porte sur la mesure, pas sur une liste de langues : une langue qui
# n'a encore que vingt fiches embarque tout, et passera d'elle-même à l'index
# seul le jour où elle grossira.
#
# **Les mots d'or traduits, de même** — `glossary/en/index.json` et ses parts
# (`glossary.json`, le français, est copié plus haut). Le dossier est refait à
# chaque passe, pour qu'une langue retirée du vault quitte le paquet ; son
# `.gitkeep` est committé, parce que le projet Xcode référence le dossier et
# qu'un vault sans traductions n'en émet aucun.
rm -rf app/Resources/data/glossary
mkdir -p app/Resources/data/glossary
touch app/Resources/data/glossary/.gitkeep
if [ -d dist/glossary ]; then
  cp -R dist/glossary/. app/Resources/data/glossary/
fi
sh scripts/trim-shemot-languages.sh app/Resources/data

# **La feuille de prononciation traduite**, `prononciation/<langue>.json` — un
# fichier par langue, ~55 Ko, donc sans plafond. Même montage que `glossary` :
# le dossier est refait à chaque passe et son `.gitkeep` est committé.
rm -rf app/Resources/data/prononciation
mkdir -p app/Resources/data/prononciation
touch app/Resources/data/prononciation/.gitkeep
if [ -d dist/prononciation ]; then
  cp -R dist/prononciation/. app/Resources/data/prononciation/
fi

# **Le lexique grec** (#1063), `lexiques/grc/index.json` et ses parts. Même
# montage que `glossary` : le dossier est refait à chaque passe et son
# `.gitkeep` est committé, `xcodegen` refusant un chemin absent.
rm -rf app/Resources/data/lexiques
mkdir -p app/Resources/data/lexiques
touch app/Resources/data/lexiques/.gitkeep
if [ -d dist/lexiques ]; then
  cp -R dist/lexiques/. app/Resources/data/lexiques/
fi

# **Le vivier du widget, qui est une copie et non un partage.**
#
# Une extension ne lit pas le bundle de l'app qui la contient : `project.yml`
# recopie donc `daily.json` dans `Widget/Resources/` plutôt que de configurer
# un groupe d'app. Le choix tient — 125 Ko contre une capacité de plus sur
# l'App ID — mais **la recopie n'était faite nulle part**.
#
# Résultat, mesuré le 2 octobre 2026 : le fichier du widget datait du 12 août
# à 01:47, jour de sa création, et portait **251** versets quand le vivier en
# comptait **254**.
#
# Ce n'est pas un retard de contenu, c'est un autre verset. `DailySelection`
# avance d'un pas premier avec la **taille** du vivier : trois entrées de plus
# déplacent l'indice, et l'app comme le widget calculent juste — sur deux
# viviers différents. Le lecteur voit deux versets du jour qui ne se
# ressemblent que par hasard.
#
# `cp` du seul fichier, jamais `rm -rf` du dossier : il porte aussi les deux
# coupes de Literata, qui ne viennent pas de `dist/`.
cp dist/daily.json app/Widget/Resources/daily.json
# L'hébreu seul — voir plus haut. `-R` sur le dossier nommé, jamais sur
# `dist/sources/` entier : le jour où un témoin grec arrive, il ne doit pas
# entrer dans le paquet parce que personne n'a relu cette ligne.
if [ -d dist/sources/he-wlc ]; then
  mkdir -p app/Resources/data/sources
  cp dist/sources/manifeste.json app/Resources/data/sources/
  cp -R dist/sources/he-wlc app/Resources/data/sources/
fi

echo "→ le projet Xcode"
(cd app && xcodegen generate)

printf '%s✓%s corpus, ressources et projet à jour\n' "$vert" "$fin"
