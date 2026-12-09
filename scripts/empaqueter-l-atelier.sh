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

set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RACINE" || { echo "::error::impossible d'entrer dans $RACINE" >&2; exit 1; }
[ "$(git rev-parse --show-toplevel)" = "$RACINE" ] || {
  echo "::error::$RACINE n'est pas la racine du dépôt" >&2; exit 1; }

SORTIE="${1:-$RACINE/dist-atelier}"
VAULT="${ONT_VAULT:-$RACINE/../ONTBibleTranslation}"
REFERENCE="${ONT_ATELIER_REF:-HEAD}"

[ -d "$VAULT/.git" ] || { echo "::error::pas de vault git en $VAULT" >&2; exit 1; }

# ── Figer la référence ──────────────────────────────────────────────────────
SHA="$(git -C "$VAULT" rev-parse "$REFERENCE")"
FIXE="$(mktemp -d)"
nettoyer() {
  git -C "$VAULT" worktree remove --force "$FIXE/vault" 2>/dev/null || true
  rm -rf "$FIXE"
}
trap nettoyer EXIT

echo "→ référence figée : ${REFERENCE} = ${SHA:0:12}"
git -C "$VAULT" worktree add -q --detach "$FIXE/vault" "$SHA"

UNITES="$(find "$FIXE/vault/in-writing" -name '*.md' -type f 2>/dev/null | wc -l | tr -d ' ')"
echo "→ ${UNITES} unités sous in-writing"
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
EPOCH_VAULT="$(git -C "$VAULT" log -1 --format=%ct "$SHA" 2>/dev/null || true)"
EPOCH_PIPELINE="$(git -C "$RACINE" log -1 --format=%ct -- pipeline 2>/dev/null || true)"
DATANT="$VAULT"; DATANT_REF="$SHA"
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
echo "→ construction du corpus d'atelier"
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

# ── Empaqueter ──────────────────────────────────────────────────────────────
#
# Toute l'arborescence dans un seul JSON. Le détail et les raisons sont en tête
# de `enveloppe-de-l-atelier.py` ; en un mot : `corpus.json` ne pèse que 48 Ko,
# le texte vit dans `books/` et `search.json`.
mkdir -p "$SORTIE"
python3 "$RACINE/scripts/enveloppe-de-l-atelier.py" "$BRUT" "$SORTIE"

# Gzippé une fois, ici. Le serveur rend ces octets tels quels : comprimer à
# chaque requête coûterait du processeur sur une fonction à 256 Mo pour un
# résultat identique à chaque fois.
gzip -9 -c "$SORTIE/atelier.json" > "$SORTIE/atelier.json.gz"
AVANT="$(wc -c < "$SORTIE/atelier.json" | tr -d ' ')"
APRES="$(wc -c < "$SORTIE/atelier.json.gz" | tr -d ' ')"
rm -f "$SORTIE/atelier.json"

python3 -c "
a, b = $AVANT, $APRES
print(f'→ {a/1048576:.1f} Mo → {b/1048576:.1f} Mo gzippés (ratio {a/b:.1f}:1)')
plafond = 6 * 1024 * 1024
marge = (plafond - b) / plafond * 100
print(f'→ marge sous le plafond Lambda de 6 Mo : {marge:.0f} %')
if b >= plafond:
    raise SystemExit('::error::le corpus compressé dépasse les 6 Mo d\'une réponse Lambda')
if marge < 20:
    print('::warning::moins de 20 % de marge — prévoir le passage au stockage signé')
"

echo "✓ $SORTIE/atelier.json.gz et atelier-manifeste.json"
