#!/usr/bin/env bash
#
# Éprouve scripts/ponts-de-l-atelier.sh : quel fichier il joint, et quand il
# refuse.
#
#   ./scripts/test-ponts-de-l-atelier.sh
#
# `PONTS_DE_L_ATELIER` désigne un autre script : c'est ce qui permet de
# vérifier que cette épreuve rougit contre une version mutée.

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="${PONTS_DE_L_ATELIER:-$ROOT/scripts/ponts-de-l-atelier.sh}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0
pass() { printf '✓ %s\n' "$1"; }
fail() { printf '✗ %s\n' "$1" >&2; failures=$((failures + 1)); }

# Un vault de papier : `cas <nom> [workshop|atelier]…`, chaque dossier nommé
# porte un ponts.json dont le contenu dit d'où il vient.
cas() {
  local nom="$1"; shift
  mkdir -p "$WORK/$nom/vault" "$WORK/$nom/brut"
  for dossier in "$@"; do
    mkdir -p "$WORK/$nom/vault/$dossier"
    echo "{\"de\":\"$dossier\"}" > "$WORK/$nom/vault/$dossier/ponts.json"
  done
}
lancer() { "$SCRIPT" "$WORK/$1/vault" "$WORK/$1/brut" >/dev/null 2>&1; }
joint() { cat "$WORK/$1/brut/ponts.json" 2>/dev/null || true; }

cas nouveau workshop
if lancer nouveau && [ "$(joint nouveau)" = '{"de":"workshop"}' ]; then
  pass "workshop/ponts.json est joint"
else fail "workshop/ponts.json n'est pas joint : $(joint nouveau)"; fi

cas ancien atelier
if lancer ancien && [ "$(joint ancien)" = '{"de":"atelier"}' ]; then
  pass "atelier/ponts.json est joint pendant la transition"
else fail "atelier/ponts.json n'est pas joint : $(joint ancien)"; fi

cas deux workshop atelier
if lancer deux; then fail "les deux noms à la fois sont acceptés"
elif [ -n "$(joint deux)" ]; then fail "les deux noms refusés, mais un fichier a été joint"
else pass "les deux noms à la fois arrêtent l'empaquetage"; fi

cas aucun
if lancer aucun; then fail "l'absence des ponts est acceptée en silence"
else pass "l'absence des ponts arrête l'empaquetage"; fi

if [ "$failures" -gt 0 ]; then
  echo "$failures échec(s)" >&2
  exit 1
fi
