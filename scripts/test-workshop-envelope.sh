#!/usr/bin/env bash
#
# Éprouve scripts/enveloppe-de-l-atelier.py : ce qu'elle emporte, et ce
# qu'elle laisse.
#
#   ./scripts/test-workshop-envelope.sh
#
# `WORKSHOP_ENVELOPE` désigne un autre script : c'est ce qui permet de vérifier
# que cette épreuve rougit contre une version mutée.

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENVELOPE="${WORKSHOP_ENVELOPE:-$ROOT/scripts/enveloppe-de-l-atelier.py}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0
pass() { printf '✓ %s\n' "$1"; }
fail() { printf '✗ %s\n' "$1" >&2; failures=$((failures + 1)); }

DIST="$WORK/dist"
mkdir -p "$DIST/books" "$DIST/shemot"
echo '{"generatedAt":"2026-12-24T00:00:00Z"}' > "$DIST/manifest.json"
echo '{"chapters":[{"id":"bereshit-1"},{"id":"bereshit-2"}]}' > "$DIST/books/bereshit.json"
echo '{"entries":[{"lemma":"Qayin","definition":"…"}]}' > "$DIST/shemot.json"
echo '{"entries":[{"lemma":"Qayin"}]}' > "$DIST/shemot/index.json"
echo '{"Qayin":"…"}' > "$DIST/shemot/q.json"

python3 "$ENVELOPE" "$DIST" "$WORK/out" >/dev/null
KEYS="$(python3 -c 'import json,sys; print("\n".join(sorted(json.load(open(sys.argv[1]))["fichiers"])))' "$WORK/out/atelier.json")"

# Les fiches de Shem voyagent une fois, entières : le client d'atelier lit
# `shemot.json`, et les parts de #903 les doubleraient (~2 Mo).
if grep -qx 'shemot.json' <<<"$KEYS"; then pass "shemot.json est emporté"; else fail "shemot.json manque"; fi
if grep -q '^shemot/' <<<"$KEYS"; then fail "les parts de shemot/ sont emportées : $(grep '^shemot/' <<<"$KEYS" | tr '\n' ' ')"; else pass "les parts de shemot/ restent hors de l'enveloppe"; fi
if grep -qx 'books/bereshit.json' <<<"$KEYS"; then pass "le texte est emporté"; else fail "books/ manque"; fi

UNITES="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["unites"])' "$WORK/out/atelier-manifeste.json")"
if [ "$UNITES" = 2 ]; then pass "2 unités annoncées"; else fail "unités annoncées : $UNITES"; fi

[ "$failures" -eq 0 ] || { echo "$failures échec(s)" >&2; exit 1; }
