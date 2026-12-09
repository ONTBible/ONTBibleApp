#!/usr/bin/env bash
#
# La suite de l'app, sur un simulateur libre, sans rien laisser derrière.
#
#   ./scripts/eprouver-l-app.sh                 sur « ONT SIM »
#   ./scripts/eprouver-l-app.sh "ONT Pro Max"   sur un autre
#
# ## Pourquoi ce script existe
#
# `xcodebuild test` **clone** le simulateur de destination, et le clone
# survit à la campagne. Mesuré le 9 décembre 2026 : **1,9 Go** laissés par un
# seul `ONT SIM · m3max-ont`, encore amorcé dans le Device Hub de l'auteur
# plusieurs minutes après la fin des épreuves.
#
#     « regarde encore un SIM lancé alors que ONT SIM n'est pas utilisé,
#       c'est du stockage utilisé pour rien »
#
# Le disque de cette machine est tombé à zéro **deux fois** cette année.
#
# ## Trois choses qu'on a essayées et qui ne marchent pas
#
# | | |
# |---|---|
# | `parallelizable = "NO"` dans le scheme | **y est déjà** — ce n'est pas la parallélisation qui clone |
# | `-parallel-testing-enabled NO` | un clone naît quand même |
# | `-IDEDisableSimulatorCloning YES` | `xcodebuild: error: invalid option` |
#
# Le seul levier est la préférence **globale** `IDEDisableSimulatorCloning` du
# domaine `com.apple.dt.Xcode`. On ne la pose pas ici : elle vaudrait pour tout
# le travail de l'auteur, y compris les campagnes où la parallélisation est
# utile. Qui la veut :
#
#     defaults write com.apple.dt.Xcode IDEDisableSimulatorCloning -bool YES
#
# ## Ce qu'on fait à la place
#
# On laisse le clone naître — il sert pendant la campagne — et on le **range en
# sortant, quoi qu'il arrive** : succès, échec, interruption. Le `trap` tient
# les trois.
#
# > Le défaut n'est pas que les clones naissent, c'est qu'ils restent.
#
# C'est la règle du `CLAUDE.md` de la racine sur `DeviceFS`, appliquée ici :
# « le vider après une telle campagne fait partie de la campagne ».

set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RACINE" || { echo "::error::impossible d'entrer dans $RACINE" >&2; exit 1; }

NOM="${1:-ONT SIM}"

# ── Le simulateur est **jetable** par défaut ────────────────────────────────
#
# Mot de l'auteur, le 9 décembre 2026 : « je ne les utilise jamais moi-même les
# sim, donc il peut très bien en rester zéro dès que les jobs sont terminés ».
#
# Mesuré le même jour : un simulateur neuf pèse **348 Mo**, et `ONT SIM` après
# des mois d'usage en pèse **4,4 Go**. Le créer coûte 0,4 s, l'amorcer 17,5 s.
# Une vingtaine de secondes par campagne contre quatre gigaoctets rendus — et
# il ne restait ce jour-là que 16 Gi libres sur 460.
#
# `ONT_SIM_GARDER=1` le garde, pour qui enchaîne plusieurs campagnes et ne veut
# pas payer l'amorçage à chaque fois.
JETABLE=true
[ -n "${ONT_SIM_GARDER:-}" ] && JETABLE=false
# Un nom donné en argument désigne un simulateur qu'on veut **précis** — celui
# de l'auteur, le Duo, l'iPad. On ne le crée pas, et on ne le supprime pas.
[ $# -gt 0 ] && JETABLE=false

if $JETABLE; then
  eval "$("$RACINE/scripts/simulateur-jetable.sh" --prendre)"
fi

# ── Le simulateur, résolu par son nom ───────────────────────────────────────
#
# Jamais par « le premier trouvé » : c'est cette commodité qui a amorcé un
# *iPhone Air* le 25 août 2026, à côté du simulateur déjà ouvert. Et jamais par
# UDID écrit en dur — il change si l'appareil est recréé.
UDID="${SIM_UDID:-}"
[ -n "$UDID" ] || UDID="$(xcrun simctl list devices available -j | python3 -c "
import json, sys
nom = '''$NOM'''
trouve = [d for v in json.load(sys.stdin)['devices'].values() for d in v if d['name'] == nom]
print(trouve[0]['udid'] if trouve else '')
")"

if [ -z "$UDID" ]; then
  echo "::error::aucun simulateur nommé « $NOM »." >&2
  echo "Les simulateurs du projet :" >&2
  xcrun simctl list devices available -j | python3 -c "
import json, sys
for v in json.load(sys.stdin)['devices'].values():
    for d in v:
        if d['name'].startswith('ONT'):
            print(f\"  {d['name']}\")
" >&2
  exit 1
fi

echo "→ épreuves sur « $NOM » (${UDID:0:8})"

# ── Ranger en sortant, quoi qu'il arrive ────────────────────────────────────
#
# `EXIT` couvre le succès, l'échec et l'interruption — les trois cas où un
# clone de 1,9 Go resterait sinon. Posé **avant** la campagne : posé après, une
# interruption pendant les épreuves le manquerait, et c'est précisément le cas
# où l'on oublie de nettoyer.
ranger() {
  local code=$?
  echo
  if $JETABLE; then
    # Rend le simulateur **et** les clones que la campagne a faits de lui.
    "$RACINE/scripts/simulateur-jetable.sh" --rendre || true
  else
    "$RACINE/scripts/ranger-les-clones-de-test.sh" --ranger || true
  fi
  exit $code
}
trap ranger EXIT INT TERM

cd "$RACINE/app"
xcodebuild test \
  -scheme ONT \
  -destination "id=$UDID" \
  -quiet
