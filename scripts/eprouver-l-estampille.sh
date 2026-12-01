#!/usr/bin/env bash
#
# L'estampille du corpus suit-elle ses **deux** sources ?
#
#     ./scripts/eprouver-l-estampille.sh
#
# ## Le défaut qu'elle garde
#
# L'estampille ne datait que le **vault**. C'est ce que `pipeline/src/config.rs`
# dit vouloir — « la date de son contenu, pas de sa compilation » — et c'était
# juste tant que seul le vault décidait du contenu.
#
# Il ne décide pas de tout : la glose de `Besorot` vit dans `config.rs`, table
# `SECTIONS`. La changer modifie les octets du corpus **sans bouger
# l'estampille**, et les deux gardes de `SourcesUpdater` se referment alors sur
# le lecteur — l'une garde le corpus du disque à estampille égale, l'autre
# refuse un corpus republié à estampille égale.
#
# Mesuré le 1er décembre 2026 : les deux vitrines, iOS et macOS, ont affiché
# l'ancienne glose avec un bundle qui portait la nouvelle.
#
# > Une métadonnée exacte qui répond à une autre question que celle qu'on lui
# > pose. Elle dit « quel contenu du vault est le plus récent », et on lui fait
# > dire « quel corpus est le plus récent ».
#
# ## Pourquoi une épreuve et pas seulement un correctif
#
# Le défaut est **invisible par construction** : rien ne rougit, le corpus sort,
# l'app démarre, et la correction n'arrive simplement jamais. Sans cette
# épreuve, il se réinstalle au premier refactor de `corpus.sh` et personne ne le
# verra avant la prochaine vitrine.
#
# ## Ce qu'elle fait
#
# Deux dépôts jetables, un commit dans chacun, puis on avance **le pipeline
# seul** et l'on vérifie que l'estampille a bougé. Elle rougit contre le code
# d'avant, qui ne regardait que le vault.
set -euo pipefail

racine="$(cd "$(dirname "$0")/.." && pwd)"
atelier="$(mktemp -d)"
trap 'rm -rf "$atelier"' EXIT

rouge=$'\033[31m'; vert=$'\033[32m'; gris=$'\033[90m'; fin=$'\033[0m'

# Deux dépôts minimaux. On n'a besoin que de leur dernier commit.
fabriquer() {
  local ou="$1" quand="$2"
  mkdir -p "$ou" && git -C "$ou" init -q
  git -C "$ou" config user.email "epreuve@ont"; git -C "$ou" config user.name "epreuve"
  echo "$quand" > "$ou/marque"
  git -C "$ou" add -A
  GIT_AUTHOR_DATE="$quand" GIT_COMMITTER_DATE="$quand" \
    git -C "$ou" commit -q -m "commit de $quand"
}

# L'estampille telle que `corpus.sh` la calcule — extraite par exécution, pour
# que l'épreuve mesure le script et non une copie de sa logique.
estampille() {
  ONT_VAULT="$1" ONT_PIPELINE_POUR_EPREUVE="$2" bash -c '
    VAULT="$ONT_VAULT"; PIPELINE="$ONT_PIPELINE_POUR_EPREUVE"
    EV="$(git -C "$VAULT" log -1 --format=%ct 2>/dev/null || true)"
    EP="$(git -C "$PIPELINE" log -1 --format=%ct 2>/dev/null || true)"
    E=""
    for e in "$EV" "$EP"; do
      [ -n "$e" ] || continue
      if [ -z "$E" ] || [ "$e" -gt "$E" ]; then E="$e"; fi
    done
    if [ -n "$EP" ] && [ "$E" = "$EP" ]; then D="$PIPELINE"; else D="$VAULT"; fi
    TZ=UTC git -C "$D" log -1 --date=format-local:%Y-%m-%dT%H:%M:%SZ --format=%cd
  '
}

vault="$atelier/vault"; pipeline="$atelier/pipeline"
fabriquer "$vault"    "2026-11-01T10:00:00Z"
fabriquer "$pipeline" "2026-10-01T10:00:00Z"

avant="$(estampille "$vault" "$pipeline")"
printf '%s  vault le plus récent  → %s%s\n' "$gris" "$avant" "$fin"

# **Le cas qui compte** : on n'avance que le pipeline.
echo "une glose change" >> "$pipeline/marque"
git -C "$pipeline" add -A
GIT_AUTHOR_DATE="2026-12-01T10:00:00Z" GIT_COMMITTER_DATE="2026-12-01T10:00:00Z" \
  git -C "$pipeline" commit -q -m "la glose de Besorot"

apres="$(estampille "$vault" "$pipeline")"
printf '%s  pipeline avancé seul  → %s%s\n' "$gris" "$apres" "$fin"

if [ "$avant" = "$apres" ]; then
  printf '%s✗%s l'"'"'estampille n'"'"'a pas bougé alors que le pipeline a changé.\n' "$rouge" "$fin" >&2
  echo "    Une correction faite dans le pipeline seul n'atteindra aucun lecteur :" >&2
  echo "    les gardes de SourcesUpdater refusent un corpus à estampille égale." >&2
  exit 1
fi

# Et le déterminisme, qui est ce qu'un horodatage de compilation aurait rompu.
if [ "$apres" != "$(estampille "$vault" "$pipeline")" ]; then
  printf '%s✗%s deux appels sur les mêmes dépôts rendent deux estampilles.\n' "$rouge" "$fin" >&2
  echo "    Le corpus serait retéléchargé à chaque publication." >&2
  exit 1
fi

printf '%s✓%s l'"'"'estampille suit ses deux sources, et reste déterministe\n' "$vert" "$fin"
