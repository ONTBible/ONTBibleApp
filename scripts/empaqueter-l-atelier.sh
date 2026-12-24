#!/usr/bin/env bash
#
# Le corpus d'atelier, prêt à être servi par le backend.
#
#   ./scripts/empaqueter-l-atelier.sh [dossier-de-sortie]
#
# Écrit deux fichiers à côté l'un de l'autre :
#
#     atelier.json.gz          les octets servis tels quels
#     atelier-manifeste.json   genere, unites
#
# ## Pourquoi déjà compressé
#
# Mesuré le 9 décembre 2026 : 13,0 Mo de JSON deviennent 2,7 Mo gzippés —
# ratio ~5:1, parce que le corpus répète ses clés des milliers de fois et que
# le français y revient sur lui-même.
#
# Une Lambda synchrone plafonne sa réponse à 6 Mo : elle la met entière en
# mémoire avant de l'envoyer. 2,7 Mo passe, 13 Mo ne passerait pas.
#
# **Et un corps binaire y voyage en base64**, soit 4/3 de sa taille : le
# 23 décembre 2026, 5,87 Mo gzippés en faisaient ~7,5, et ce script annonçait
# « marge 7 % » pour un paquet qui ne passait pas. Depuis #899, l'app demande un
# pointeur — une URL S3 signée — et télécharge l'objet elle-même : le plafond ne
# vaut plus que pour les apps d'avant le pointeur. La marge se compte donc en
# base64, et la dépasser avertit au lieu de refuser.
#
# Et comprimer à chaque requête coûterait du processeur sur une fonction à
# 256 Mo, pour un résultat identique à chaque fois. On comprime une fois, ici.
#
# ## Le vault bouge pendant qu'on le lit
#
# Mesuré le 9 décembre : la branche du vault a changé **deux fois entre deux
# commandes**, et deux constructions sont tombées dans la fenêtre où
# `in-writing/` était vide. Elles ont rendu des chiffres identiques au corpus
# public — ce qui ressemblait à un défaut de câblage, et n'en était pas.
#
# > **Un corpus d'atelier n'existe que pour une référence git donnée.**
#
# Ce script fige donc une référence dans un worktree détaché avant de lire, et
# le démonte en sortant. Sans ça, il mesure un instant qu'il ne peut pas
# reproduire.
#
# ## La référence par défaut est `prive/lambda-atelier`, et non plus `HEAD`
#
# Mesuré le 10 décembre 2026 : 183 des 225 unités servies n'existent que dans
# le dépôt privé du vault. `HEAD` lisait l'arbre de travail du vault public, qui
# ne les porte pas — un vault sur `main` rendait un atelier amputé, en silence.
#
# Le vault tient l'invariant qui rend une seule référence suffisante : **le
# public descend dans le privé, jamais l'inverse.** Chaque branche du privé est
# donc un sur-ensemble du vault public, et l'atelier s'y lit en entier. Depuis
# le 11 décembre, il y en a une par canal : `lambda-atelier` pour le publié,
# `lambda-atelier-essai` pour l'essai — avant, c'était `prive/main`.
#
# ## Le privé se lit dans son propre clone — 11 décembre 2026
#
# `${ONT_PRIVE:-$HOME/ONTBible-prive}`, dont le **seul** distant est le privé.
# Jusque-là, il se lisait par un distant `prive` ajouté au vault public : les
# objets privés entraient dans le `.git` public et dans toutes ses worktrees.
# `prive/<branche>` garde son sens — le préfixe nomme le dépôt, la suite la
# branche : `prive/lambda-atelier` (les testeurs), `prive/lambda-atelier-essai`
# (l'auteur).
#
# **Jamais un clone sous `~/ONTBible/`** : `concorder-la-synchronisation.py` y
# compte chaque dossier qui porte un `SYNCHRONISATION.md`, et le privé
# deviendrait une quatrième copie en divergence permanente. Le script le refuse.
#
# ## Le privé doit contenir tout le public
#
# Sinon l'atelier, qui **remplace** le corpus quand il est actif, servirait
# moins que l'app publique. La pointe de `lambda-corpus` doit être un ancêtre de
# la référence ; à défaut, le script refuse et renvoie à la descente
# (`PRIVE.md` du dépôt privé, « Une seule règle »).
#
# ## Le cliquet
#
# Le corpus se construit à part, et ne remplace le paquet qu'après une
# comparaison : **il ne compte pas moins d'unités que celui qui est servi** — ou,
# si la Lambda ne répond pas, que le paquet précédent. Une mauvaise référence ou
# un clone neuf se voient ici, et non le jour où l'atelier manque. Voir
# `workshop-corpus.sh`.

set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RACINE" || { echo "::error::impossible d'entrer dans $RACINE" >&2; exit 1; }
[ "$(git rev-parse --show-toplevel)" = "$RACINE" ] || {
  echo "::error::$RACINE n'est pas la racine du dépôt" >&2; exit 1; }

PRIVE="${ONT_PRIVE:-$HOME/ONTBible-prive}"
REFERENCE="${ONT_ATELIER_REF:-prive/lambda-atelier}"
BRANCHE="${REFERENCE#prive/}"

# **Le canal se lit sur la branche**, et la sortie par défaut suit le canal :
# l'essai s'écrit dans `dist-atelier/preview`, jamais à la place du publié. La
# vraie garde est ailleurs — la branche inscrite au manifeste, que
# `publish-workshop.sh` vérifie — ; ceci n'est qu'une commodité.
CANAL=published
SORTIE_PAR_DEFAUT="$RACINE/dist-atelier"
if [ "$BRANCHE" = lambda-atelier-essai ]; then
  CANAL=preview
  SORTIE_PAR_DEFAUT="$RACINE/dist-atelier/preview"
fi
SORTIE="${1:-$SORTIE_PAR_DEFAUT}"
PUBLIC_URL="${ONT_PUBLIC_URL:-https://github.com/ONTBible/ONTBibleTranslation.git}"

[ -d "$PRIVE/.git" ] || {
  echo "::error::pas de clone du dépôt privé en $PRIVE" >&2
  echo "  git clone https://github.com/ONTBible/ONTBibleTranslation-prive.git \"$PRIVE\"" >&2
  exit 1
}
RACINE_ONT="$(cd "$RACINE/.." && pwd -P)"
case "$(cd "$PRIVE" && pwd -P)/" in
  "$RACINE_ONT"/*)
    echo "::error::$PRIVE est sous $RACINE_ONT — la concordance du journal le compterait" >&2
    echo "  le clone privé vit hors de ce dossier, par défaut ~/ONTBible-prive" >&2
    exit 1 ;;
esac

# Une référence distante périmée rendrait l'atelier d'hier sous l'estampille
# d'aujourd'hui.
git -C "$PRIVE" fetch -q origin "$BRANCHE" || {
  echo "::error::impossible de rafraîchir $BRANCHE dans $PRIVE" >&2; exit 1; }

# ── Figer la référence ──────────────────────────────────────────────────────
#
# `FETCH_HEAD`, et non `origin/$BRANCHE` : un clone `--single-branch` ne range
# pas une autre branche sous `refs/remotes`, et l'on lirait une pointe périmée
# — ou rien.
SHA="$(git -C "$PRIVE" rev-parse FETCH_HEAD)"

# ── Le privé contient-il tout le public ? ───────────────────────────────────
#
# `ls-remote` lit la pointe publique sans rien écrire dans le clone privé. Une
# pointe absente du clone n'a jamais été descendue : elle n'est donc l'ancêtre
# de rien, et la garde refuse pour la même raison.
PUBLIC_SHA="$(git ls-remote "$PUBLIC_URL" refs/heads/lambda-corpus | cut -f1)"
[ -n "$PUBLIC_SHA" ] || {
  echo "::error::impossible de lire lambda-corpus sur $PUBLIC_URL" >&2; exit 1; }
if ! git -C "$PRIVE" merge-base --is-ancestor "$PUBLIC_SHA" "$SHA" 2>/dev/null; then
  echo "::error::$REFERENCE (${SHA:0:12}) ne contient pas tout le vault public (lambda-corpus = ${PUBLIC_SHA:0:12})." >&2
  echo "  L'atelier servirait moins que l'app publique. Descendre d'abord le public dans le privé :" >&2
  echo "  PRIVE.md du dépôt privé, section « Une seule règle »." >&2
  exit 1
fi

FIXE="$(mktemp -d)"
nettoyer() {
  git -C "$PRIVE" worktree remove --force "$FIXE/vault" 2>/dev/null || true
  rm -rf "$FIXE"
}
trap nettoyer EXIT

echo "→ référence figée : ${REFERENCE} = ${SHA:0:12} (contient lambda-corpus ${PUBLIC_SHA:0:12})"
git -C "$PRIVE" worktree add -q --detach "$FIXE/vault" "$SHA"

# Le vault range ses arbres sous `corpus/` depuis décembre 2026 ; une
# référence d'avant le déménagement les porte encore à la racine. Même règle
# que `corpus_root` dans le pipeline.
ATELIER="$FIXE/vault/in-writing"
[ -d "$FIXE/vault/corpus" ] && ATELIER="$FIXE/vault/corpus/in-writing"
UNITES="$(find "$ATELIER" -name '*.md' -type f 2>/dev/null | wc -l | tr -d ' ')"
echo "→ ${UNITES} unités sous ${ATELIER#"$FIXE/vault/"}"
if [ "$UNITES" -eq 0 ]; then
  echo "::warning::aucune unité d'atelier sur ${REFERENCE} — le corpus d'atelier sera identique au public" >&2
fi

# ── L'estampille, comme corpus.sh la calcule ────────────────────────────────
#
# **Le plus tardif des deux dépôts.** Un corpus dépend du vault *et* du
# pipeline : une correction de balisage change le JSON sans que le vault ait
# bougé, et dater depuis le vault seul rendrait un corpus neuf sous une vieille
# date — que la garde d'âge des liseuses refuserait.
#
# Prise sur la **référence figée**, non sur l'arbre de travail du vault : c'est
# le point qu'on lit, donc c'est lui qui date.
EPOCH_VAULT="$(git -C "$PRIVE" log -1 --format=%ct "$SHA" 2>/dev/null || true)"
EPOCH_PIPELINE="$(git -C "$RACINE" log -1 --format=%ct -- pipeline 2>/dev/null || true)"
DATANT="$PRIVE"; DATANT_REF="$SHA"
if [ -n "$EPOCH_PIPELINE" ] && [ -n "$EPOCH_VAULT" ] \
   && [ "$EPOCH_PIPELINE" -gt "$EPOCH_VAULT" ]; then
  DATANT="$RACINE"; DATANT_REF="HEAD"
fi
ONT_GENERE="$(TZ=UTC git -C "$DATANT" log -1 \
  --date=format-local:%Y-%m-%dT%H:%M:%SZ --format=%cd "$DATANT_REF" 2>/dev/null || true)"
if [ -n "$ONT_GENERE" ]; then
  echo "→ estampille $ONT_GENERE"
else
  echo "::warning::sans estampille — les liseuses gèleront la mise à jour, par doctrine" >&2
fi

# ── Bâtir ───────────────────────────────────────────────────────────────────
BRUT="$FIXE/dist"
mkdir -p "$BRUT"
# ## Le plafond des liens morts, desserré pour l'essai seulement
#
# Décision de Gloire, 16 décembre 2026 : dans son essai, les noms de l'atelier
# restent touchables même quand leur fiche n'est pas encore écrite. Le plafond
# se desserre alors par un **nombre** écrit dans la commande —
#
#     ONT_PLAFOND_LIENS_MORTS=1000 ONT_ATELIER_REF=prive/lambda-atelier-essai ./scripts/empaqueter-l-atelier.sh dist-atelier/preview
#
# — et seulement sur `lambda-atelier-essai`. Le canal des testeurs garde le
# plafond du pipeline : la variable posée pour lui est refusée, pas ignorée.
PLAFOND_ESSAI=""
if [ -n "${ONT_PLAFOND_LIENS_MORTS:-}" ]; then
  if [ "$BRANCHE" != "lambda-atelier-essai" ]; then
    echo "::error::ONT_PLAFOND_LIENS_MORTS ne vaut que pour lambda-atelier-essai, pas pour $BRANCHE" >&2
    exit 1
  fi
  PLAFOND_ESSAI="$ONT_PLAFOND_LIENS_MORTS"
  echo "→ plafond des liens morts desserré à $PLAFOND_ESSAI, pour l'essai seulement"
fi

echo "→ construction du corpus d'atelier"
ONT_PLAFOND_LIENS_MORTS="$PLAFOND_ESSAI" \
ONT_ATELIER=1 ONT_VAULT="$FIXE/vault" ONT_OUT="$BRUT" ONT_GENERE="$ONT_GENERE" \
  cargo run --manifest-path pipeline/Cargo.toml --bin ont-pipeline --release --quiet

# ## Le témoin qui doit rougir si l'atelier n'y est pas
#
# `ONT_ATELIER=1` dit ce qu'on a **demandé**. Ce contrôle lit ce qui a été
# **écrit** — et c'est la même règle que la garde inverse de `corpus.sh`, qui
# refuse de publier un corpus où figure un statut d'atelier.
#
# Sans lui, un `arbres()` cassé rendrait un corpus d'atelier identique au
# public, servi sous le nom d'atelier, et personne ne le verrait.
TROUVE="$(grep -rl '"status":"atelier"' "$BRUT" 2>/dev/null | wc -l | tr -d ' ')"
if [ "$UNITES" -gt 0 ] && [ "$TROUVE" -eq 0 ]; then
  echo "::error::${UNITES} unités lues, et aucun statut « atelier » dans le corpus produit." >&2
  echo "Le corpus bâti est celui du public — rien n'a été empaqueté." >&2
  exit 1
fi

# ## Les ponts traduits des sections pas encore parues
#
# Ils voyagent dans le paquet privé, jamais dans le dépôt public : le vault
# privé les porte dans `atelier/ponts.json`, l'enveloppe les prend avec les
# autres `.json`, et l'app les lit dans `atelier/actif/ponts.json` avant la
# table publique. Un vault qui n'en a pas ne retire rien : l'app retombe sur la
# table publique. Décision de Gloire, le 11 décembre 2026.
#
# Un `if`, et non `[ -f … ] && cp …` : sous `set -e`, la forme courte rend 1
# quand le fichier manque, et suffit à faire tomber un appelant qui la lirait.
if [ -f "$FIXE/vault/atelier/ponts.json" ]; then
  cp "$FIXE/vault/atelier/ponts.json" "$BRUT/ponts.json"
  echo "→ ponts traduits de l'atelier : joints au paquet"
fi

# ── Empaqueter ──────────────────────────────────────────────────────────────
#
# Toute l'arborescence dans un seul JSON. Le détail et les raisons sont en tête
# de `enveloppe-de-l-atelier.py` ; en un mot : `corpus.json` ne pèse que 48 Ko,
# le texte vit dans `books/` et `search.json`.
# Construit à part : le paquet en place n'est remplacé qu'après le cliquet.
PAQUET="$FIXE/paquet"
mkdir -p "$PAQUET"
python3 "$RACINE/scripts/enveloppe-de-l-atelier.py" "$BRUT" "$PAQUET"

# **Le paquet dit d'où il vient** : la branche et le commit lus. C'est la garde
# qui empêche un essai de partir chez les testeurs — `publish-workshop.sh`
# refuse un paquet dont la branche n'est pas celle du canal visé. Le backend
# ne lit que `genere` et `unites`, et ignore le reste.
python3 - "$PAQUET/atelier-manifeste.json" "$BRANCHE" "$SHA" <<'MARQUER'
import json, sys
chemin, branche, commit = sys.argv[1:4]
manifeste = json.load(open(chemin, encoding="utf-8"))
manifeste["branche"], manifeste["commit"] = branche, commit
json.dump(manifeste, open(chemin, "w", encoding="utf-8"), ensure_ascii=False)
MARQUER

# Gzippé une fois, ici. Le serveur rend ces octets tels quels : comprimer à
# chaque requête coûterait du processeur sur une fonction à 256 Mo pour un
# résultat identique à chaque fois.
gzip -9 -c "$PAQUET/atelier.json" > "$PAQUET/atelier.json.gz"
AVANT="$(wc -c < "$PAQUET/atelier.json" | tr -d ' ')"
APRES="$(wc -c < "$PAQUET/atelier.json.gz" | tr -d ' ')"
rm -f "$PAQUET/atelier.json"

python3 -c "
a, b = $AVANT, $APRES
print(f'→ {a/1048576:.1f} Mo → {b/1048576:.1f} Mo gzippés (ratio {a/b:.1f}:1)')
# Ce que pèse le corps dans la réponse Lambda : du base64, 4 octets pour 3.
fil = 4 * -(-b // 3)
plafond = 6 * 1024 * 1024
marge = (plafond - fil) / plafond * 100
print(f'→ {fil/1048576:.1f} Mo en base64 — marge sous les 6 Mo d\'une réponse Lambda : {marge:.0f} %')
if fil >= plafond:
    print('::warning::trop gros pour une réponse Lambda : seules les apps qui demandent le pointeur '
          '(#899) le recevront — les versions d\'avant le pointeur, iOS comme Android, ne le recevront pas. '
          'Ne le publier qu\'une fois la version au pointeur installée chez tous les détenteurs du droit d\'atelier.')
elif marge < 20:
    print('::warning::moins de 20 % de marge pour les apps d\'avant le pointeur (#899)')
# Le vrai plafond qui reste : le zip de la Lambda, qui embarque le paquet
# servi comme repli, se téléverse à 50 Mo au plus (deployer-backend.sh).
if b >= 50 * 1024 * 1024:
    raise SystemExit('::error::le corpus compressé dépasse les 50 Mo du zip de la Lambda')
"

# shellcheck source=workshop-corpus.sh
. "$RACINE/scripts/workshop-corpus.sh"
# Le cliquet compare au paquet servi **sur ce canal** — l'objet S3, sinon le zip
# (#605) ; pour un essai qui n'existe nulle part, au publié, que le compte
# d'essai recevait jusque-là.
if fetch_ratchet_reference "$FIXE/servi" "$CANAL" "${ONT_LAMBDA:-ont-api}" "${AWS_REGION:-eu-west-3}"; then
  REFERENCE_DU_CLIQUET="$FIXE/servi"
  echo "→ cliquet du canal $CANAL : contre le paquet servi ($(workshop_units "$FIXE/servi/atelier-manifeste.json" || echo "?") unités)"
elif [ -f "$SORTIE/atelier-manifeste.json" ]; then
  REFERENCE_DU_CLIQUET="$SORTIE"
  echo "→ cliquet : contre le paquet précédent — le corpus servi n'a pas pu être lu"
else
  REFERENCE_DU_CLIQUET=""
  echo "::warning::ni corpus servi lisible, ni paquet précédent : rien à quoi comparer" >&2
fi
if [ -n "$REFERENCE_DU_CLIQUET" ]; then
  refuse_workshop_shrink "$PAQUET/atelier-manifeste.json" \
    "$REFERENCE_DU_CLIQUET/atelier-manifeste.json" || {
    echo "::error::rien n'a été écrit en $SORTIE — le paquet précédent est intact" >&2
    exit 1
  }
fi

mkdir -p "$SORTIE"
mv -f "$PAQUET/atelier.json.gz" "$PAQUET/atelier-manifeste.json" "$SORTIE/"
echo "✓ $SORTIE/atelier.json.gz et atelier-manifeste.json — $(workshop_units "$SORTIE/atelier-manifeste.json" || echo "?") unités"
