#!/bin/bash
# Promouvoir une version le long de la chaîne, avec arrêt à la première rougeur.
#
#     ./scripts/promouvoir.sh 1.0.9              device → app-store
#     ./scripts/promouvoir.sh 1.0.9 dev          depuis dev
#
# ## Pourquoi il vit ici, et non dans un dossier temporaire
#
# Il a passé sa vie dans `/tmp`, réécrit une dizaine de fois sous dix noms —
# `chaine-109.sh`, `chaine-macos.sh`, `finir-macos.sh`, `reprendre-macos.sh`,
# `derniere-marche.sh`… Chaque session le refaisait parce qu'elle ne voyait
# pas celui d'avant, et chacune réapprenait les mêmes pièges.
#
#   Un script à usage unique qu'on relance est un script à paramétrer, pas à
#   recopier. Et un script qu'on recopie perd à chaque fois ce que le
#   précédent avait appris.
#
# Remarque de l'auteur, le 4 décembre 2026 : « cest un script a usage unique
# ou cest quelque chose que je veias lancer a chaque fois mtn ? parce si cest
# le cas il serait judicieux de le sortir de dossier tmp ».
#
# ## Deux règles qu'il tient, et pourquoi
#
# 1. **Le numéro de PR se relit, il ne se devine pas.** La première version
#    l'extrayait de la sortie de `gh pr create` par `grep -oE '[0-9]+$'` : la
#    sortie porte une URL ET d'autres lignes, le grep en ramassait plusieurs, et
#    `num` devenait « 357\n1 ». Les appels suivants rendaient du vide et la
#    boucle tournait sur une erreur JSON sans jamais avancer.
#    Désormais : on crée, puis on RELIT par `gh pr list`, qui est la source de
#    vérité, et on refuse de continuer si ce n'est pas un entier simple.
#
# 2. **Vérifier la cible n'est pas vérifier l'effet.** Avant chaque fusion on
#    recompare la tête de la PR à `git ls-remote` : un rollup peut juger un
#    ancien SHA, et c'est le piège qui a coûté une fausse annonce.
#
# ## Le numéro de version est un paramètre, pas une constante
#
# Il était écrit en dur quatre fois. Un script qui nomme une version se périme
# au numéro suivant — et la session d'après en réécrit un neuf dans `/tmp`,
# ce qui est exactement comment on en arrive à dix copies.

set -uo pipefail

VERSION="${1:-}"
DEPART="${2:-device}"

if [ -z "$VERSION" ]; then
    echo "usage : $0 <version> [branche de départ]" >&2
    echo "        $0 1.0.9" >&2
    echo "        $0 1.0.9 dev" >&2
    exit 2
fi

# Le dépôt sur lequel `gh` agit.
#
# **Il était employé onze fois et défini nulle part.** Le script vient d'une
# copie de `/tmp` où `D` tombait de l'environnement ; sorti de là, `set -u`
# l'arrête à la première ligne qui s'en sert — après avoir annoncé la chaîne,
# donc en ayant l'air d'avoir commencé.
#
#   Une variable héritée d'un contexte qu'on a quitté est une variable
#   absente qui porte encore son nom.
#
# Lu plutôt qu'écrit en dur : le script vit dans le dépôt qu'il promeut, et
# `gh` sait le nommer. `ONT_DEPOT` reste là pour l'éprouver ailleurs.
D="${ONT_DEPOT:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"
if [ -z "$D" ]; then
    echo "Impossible de nommer le dépôt : gh repo view n'a rien rendu." >&2
    echo "Lancer depuis le dépôt, ou poser ONT_DEPOT." >&2
    exit 2
fi

# Les paliers, dans l'ordre. On ne saute pas : `branch-policy.yml` le tient
# de toute façon, et un saut rendrait la file incohérente plutôt que rapide.
PALIERS=(device dev beta-test app-store)

# Le départ décide où l'on entre dans la chaîne — reprendre à mi-parcours
# après un arrêt est le cas normal, pas l'exception.
DEBUT=-1
for i in "${!PALIERS[@]}"; do
    [ "${PALIERS[$i]}" = "$DEPART" ] && DEBUT=$i && break
done
[ "$DEBUT" -lt 0 ] && { echo "branche de départ inconnue : $DEPART" >&2; exit 2; }

dire() { echo "[$(date +%H:%M)] $*"; }
stop() { dire "✗ ARRÊT — $*"; exit 1; }

entier() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

champ() { python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('$1',''))" 2>/dev/null; }

attendre_branche() {
  # **On attend le run qui juge CE commit, pas le dernier qui porte ce nom.**
  #
  # La version d'avant prenait `[.[] | select(.name=="Livraison")][0]` : juste
  # après une fusion, le run neuf n'est pas encore listé, et elle rendait donc
  # un ANCIEN succès. C'est ce qui m'a fait annoncer « soumis » le 1er décembre
  # alors que le run était en file.
  #
  # Ici on lit d'abord la tête réelle de la branche, puis on ne regarde que les
  # runs dont `headSha` est cette tête. Un nom désigne une famille de runs ;
  # un couple (nom, commit) en désigne un.
  local br="$1" nom="$2" n=0 sha c
  sha=$(git ls-remote origin "refs/heads/$br" | cut -f1)
  [ -n "$sha" ] || stop "branche $br introuvable sur le distant"
  dire "  ... $nom sur $br @ ${sha:0:8}"
  while [ $n -lt 90 ]; do
    c=$(gh run list --repo $D --branch "$br" --limit 20 \
        --json name,status,conclusion,headSha --jq \
        "[.[] | select(.name==\"$nom\" and .headSha==\"$sha\")][0] | .conclusion // .status" 2>/dev/null)
    case "$c" in
      success) dire "  OK $nom ($br @ ${sha:0:8})"; return 0 ;;
      failure|cancelled|timed_out) stop "$nom a rendu \"$c\" sur $br @ ${sha:0:8}" ;;
    esac
    sleep 60; n=$((n+1))
  done
  stop "$nom n'a pas conclu en 90 min sur $br @ ${sha:0:8}"
}

# Les tickets Linear que ce palier emporte.
#
# ## Pourquoi une promotion doit les nommer
#
# La règle par branche de Linear ne regarde que la branche visée par la PR
# qui cite le ticket. Une PR « Ferme PRO-170 » vise `device` ; le travail
# atteint ensuite `dev` par une promotion dont le corps est un texte fixe et
# ne cite rien.
#
#   Avec la règle « Done sur dev », aucun ticket ne se fermerait jamais —
#   et rien ne le dirait, puisque chaque PR individuelle, elle, cite bien
#   son ticket.
#
# On relit donc ce que le palier emporte, et on le réécrit dans son corps.
# Aux marches suivantes, ça ne coûte rien : un ticket déjà Done y reste.
#
# ## Deux sources, parce qu'une seule ne suffit pas
#
#   git log base..tête    les sujets de commit — `— PRO-252` y vit
#   gh pr view <n>        le TITRE et le CORPS — « Ferme PRO-170 » n'est
#                         nulle part dans git
#
# Les numéros de PR se lisent dans les `#nnn` des commits de fusion et des
# squashes ; une PR dont rien ne porte le numéro est simplement absente de la
# seconde source, et sa première source reste.
tickets_emportes() {
  local base="$1" tete="$2" nums n
  nums=$(git log --oneline "origin/$base..origin/$tete" 2>/dev/null \
         | grep -oE '#[0-9]+' | tr -d '#' | sort -u)
  {
    git log "origin/$base..origin/$tete" --format='%s%n%b' 2>/dev/null
    for n in $nums; do
      gh pr view "$n" --repo "$D" --json title,body --jq '.title, .body' 2>/dev/null
    done
  } | grep -oE 'PRO-[0-9]+' | sort -u
}

promouvoir() {
  local base="$1" tete="$2" n=0 num etat tete_pr ms st reel rouge
  dire "── $tete → $base ──"

  reel=$(git ls-remote origin "refs/heads/$tete" | cut -f1)
  [ -n "$reel" ] || stop "branche $tete introuvable sur le distant"

  # **« Rien à promouvoir » n'est pas un échec.** Si la base contient déjà
  # toute la tête, `gh pr create` rend « No commits between » et la version
  # d'avant s'arrêtait dessus — alors que le palier était simplement DÉJÀ
  # FRANCHI. Relevé le 3 décembre : `dev` avait reçu `device` à 15h24, et la
  # relance de 16h40 a cru à une panne.
  base_sha=$(git ls-remote origin "refs/heads/$base" | cut -f1)
  if [ -n "$base_sha" ]; then
    git fetch origin "$base" "$tete" --quiet 2>/dev/null
    if [ -z "$(git log "$base_sha..$reel" --oneline 2>/dev/null)" ]; then
      dire "  -- $base contient deja $tete, palier deja franchi"
      return 0
    fi
  fi

  # **Une ligne `Fixes` par ticket**, et non une seule liste séparée par des
  # virgules : le mot-clé répété est la forme qu'on sait reconnue partout.
  # Une liste tiendrait sur une ligne et fermerait peut-être le premier seul
  # — un ticket qui ne se ferme pas ressemble à un ticket qu'on a oublié de
  # citer, et rien ne distinguerait les deux cas.
  local tickets fermetures=""
  tickets=$(tickets_emportes "$base" "$tete")
  if [ -n "$tickets" ]; then
    fermetures=$(printf 'Fixes %s\n' $tickets)
    dire "  tickets emportes : $(echo $tickets | tr '\n' ' ')"
  fi

  num=$(gh pr list --repo $D --base "$base" --head "$tete" --state open \
        --json number --jq '.[0].number' 2>/dev/null)
  if ! entier "$num"; then
    gh pr create --repo $D --base "$base" --head "$tete" \
      --title "Promotion $tete → $base — $VERSION" \
      --body "Promotion automatique de la chaîne de livraison.

Palier : \`$tete\` → \`$base\`
Tête : \`${reel:0:8}\`

$fermetures

Ouverte par la session de la racine, sur décision de Gloire du 1er décembre 2026 :
aller d'un trait jusqu'à la soumission App Store." >/dev/null 2>&1 || true
    sleep 5
    num=$(gh pr list --repo $D --base "$base" --head "$tete" --state open \
          --json number --jq '.[0].number' 2>/dev/null)
    entier "$num" || stop "numéro de PR illisible pour $tete → $base : « $num »"
    dire "  PR #$num ouverte"
  else
    dire "  PR #$num déjà ouverte"
  fi

  while [ $n -lt 90 ]; do
    etat=$(gh pr view "$num" --repo $D --json mergeStateStatus,state,headRefOid 2>/dev/null)
    [ -n "$etat" ] || stop "#$num illisible"
    st=$(echo "$etat" | champ state)
    ms=$(echo "$etat" | champ mergeStateStatus)
    tete_pr=$(echo "$etat" | champ headRefOid)
    [ "$st" = "MERGED" ] && { dire "  ✓ #$num déjà fusionnée"; return 0; }
    case "$ms" in
      CLEAN)
        reel=$(git ls-remote origin "refs/heads/$tete" | cut -f1)
        [ "$tete_pr" = "$reel" ] \
          || stop "#$num juge ${tete_pr:0:8}, la branche est à ${reel:0:8}"
        if gh pr merge "$num" --repo $D --merge >/dev/null 2>&1; then
          dire "  ✓ #$num fusionnée dans $base"; return 0
        fi
        stop "la fusion de #$num a échoué"
        ;;
      DIRTY|BEHIND) stop "#$num est $ms — conflit ou retard, il faut une main" ;;
    esac
    # **Un contrôle vaut par son DERNIER run, pas par n'importe lequel.**
    #
    # La version precedente refusait la PR des qu'un run portait `failure`,
    # meme relance et repasse au vert depuis. Le 4 decembre 2026 a 00h07, elle
    # s'est arretee en une seconde sur un rouge de 23h59 qu'un run de 00h03
    # avait deja remplace.
    #
    #   On designe une chose par ce qui reste vrai d'elle. L'etat d'un
    #   controle est celui de son dernier run, les autres sont de l'histoire.
    #
    # `gh run list` rend du plus recent au plus ancien : le premier vu pour un
    # nom donne est donc le sien, et les suivants ne comptent pas.
    rouge=$(gh run list --repo $D --commit "$tete_pr" --limit 20 \
            --json name,conclusion,status 2>/dev/null | python3 -c "
import sys, json
vu, rouges = set(), []
for r in json.load(sys.stdin):
    n = r['name']
    if n in vu:
        continue
    vu.add(n)
    if r.get('conclusion') == 'failure':
        rouges.append(n)
print(', '.join(rouges))
" 2>/dev/null)
    [ -n "$rouge" ] && stop "contrôle(s) en échec sur #$num : $rouge"
    sleep 60; n=$((n+1))
  done
  stop "#$num n'a pas atteint CLEAN en 90 min"
}


# ── LA CHAÎNE ─────────────────────────────────────────────────────────────
#
# Les paliers s'enchaînent depuis `$DEPART`, chacun attendant sa `Livraison`
# avant d'ouvrir le suivant.
#
# **Chaque Livraison tourne chez l'auteur**, sur les runners `m3max-ont`. Le
# 3 décembre 2026, huit pénuries de runner GitHub en une journée ont fait
# décider de tout rapatrier — voir `la-ci-macos-tourne-chez-gloire`.
#
#   On ne saute pas un palier, et l'on n'ouvre pas le suivant avant que la
#   livraison du précédent soit verte. Un palier franchi sans livraison, c'est
#   un binaire qui manque là où on le croira posé.
# `${PALIERS[-1]}` serait plus lisible, et ne marche pas ici : macOS livre
# bash **3.2**, et l'index négatif n'arrive qu'en 4.3. Avec `set -u`, ce n'est
# pas une dégradation mais un arrêt sec — « bad array subscript », avant la
# première fusion. Le script ne pouvait donc pas tourner par son shebang.
DERNIER="${PALIERS[$((${#PALIERS[@]} - 1))]}"
dire "═══ chaîne $VERSION — $DEPART → $DERNIER ═══"

for ((i = DEBUT; i < ${#PALIERS[@]} - 1; i++)); do
    promouvoir "${PALIERS[$((i + 1))]}" "${PALIERS[$i]}"
    attendre_branche "${PALIERS[$((i + 1))]}" Livraison
done

dire "═══ les deux soumissions ═══"
sha=$(git ls-remote origin refs/heads/app-store | cut -f1)
id=$(gh run list --repo $D --branch app-store --limit 20 \
     --json databaseId,name,headSha --jq \
     "[.[] | select(.name==\"Livraison\" and .headSha==\"$sha\")][0].databaseId" 2>/dev/null)
if entier "$id"; then
  gh run view "$id" --repo $D --json jobs 2>/dev/null \
   | python3 -c "
import sys, json
for j in json.load(sys.stdin).get('jobs', []):
    if 'soumettre' in j['name']:
        s = j.get('conclusion') or j.get('status')
        print(f\"  {'OK' if s=='success' else 'KO'} {j['name']:<26}{s}\")"
else
  dire "  run de app-store illisible"
fi
dire "═══ fin ═══"
