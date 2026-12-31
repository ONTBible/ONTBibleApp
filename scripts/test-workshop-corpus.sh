#!/usr/bin/env bash
#
# Éprouve scripts/workshop-corpus.sh — et d'abord ce qu'il refuse.
#
#   ./scripts/test-workshop-corpus.sh
#
# Un faux `aws` rend une adresse file:// vers une archive fabriquée ici ;
# `curl` et `unzip` sont les vrais. Le cliquet n'a de valeur que par ses refus :
# chacun a son témoin, à commencer par le cas réel du 10 décembre 2026 — un
# vault sur `main`, qui rend un atelier amputé, plus récent mais plus petit.
#
# `WORKSHOP_CORPUS_LIB` désigne une autre bibliothèque : c'est ce qui permet de
# vérifier que cette épreuve rougit contre une version mutée.

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=workshop-corpus.sh
. "${WORKSHOP_CORPUS_LIB:-$ROOT/scripts/workshop-corpus.sh}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0
pass() { printf '✓ %s\n' "$1"; }
fail() { printf '✗ %s\n' "$1" >&2; failures=$((failures + 1)); }

# Le code de sortie d'une commande, sans que `set -e` l'interrompe.
status_of() { if "$@" >/dev/null 2>&1; then echo 0; else echo $?; fi; }

make_package() {  # dossier unités estampille
  mkdir -p "$1"
  printf '{"genere": "%s", "unites": %s}\n' "$3" "$2" >"$1/workshop-manifest.json"
  printf 'corpus %s\n' "$2" | gzip -c >"$1/workshop.json.gz"
}

# La paire d'avant le renommage (#929) : ce que sert une Lambda déployée avant
# lui, et ce qu'un poste peut encore porter dans `dist-atelier/`.
make_legacy_package() {  # dossier unités estampille
  mkdir -p "$1"
  printf '{"genere": "%s", "unites": %s}\n' "$3" "$2" >"$1/atelier-manifeste.json"
  printf 'corpus %s\n' "$2" | gzip -c >"$1/atelier.json.gz"
}

make_served_zip() {  # archive avec-paquet [unités estampille]
  local box
  box="$(mktemp -d "$WORK/box.XXXXXX")"
  printf 'binaire' >"$box/bootstrap"
  if [ "$2" = 1 ]; then make_package "$box" "$3" "$4"; fi
  (cd "$box" && zip -q -r "$1" .)
}

mkdir -p "$WORK/bin"
cat >"$WORK/bin/aws" <<'FAKE'
#!/usr/bin/env bash
if [ "${FAKE_AWS_FAILS:-}" = 1 ]; then
  echo "An error occurred (AccessDeniedException)" >&2
  exit 254
fi
printf 'file://%s\n' "$FAKE_ZIP"
FAKE
chmod +x "$WORK/bin/aws"
export PATH="$WORK/bin:$PATH"

SERVED_DATE=2026-12-09T15:37:59Z

# ── Lire le corpus servi ─────────────────────────────────────────────────────

make_served_zip "$WORK/with.zip" 1 225 "$SERVED_DATE"
export FAKE_ZIP="$WORK/with.zip"
s="$(status_of fetch_served_workshop "$WORK/got" ont-api eu-west-3)"
if [ "$s" = 0 ] && [ "$(workshop_units "$WORK/got/workshop-manifest.json")" = 225 ] \
   && [ -f "$WORK/got/workshop.json.gz" ]; then
  pass "le corpus servi est copié, manifeste et corps"
else fail "le corpus servi n'est pas copié (état $s)"; fi

make_served_zip "$WORK/without.zip" 0
export FAKE_ZIP="$WORK/without.zip"
s="$(status_of fetch_served_workshop "$WORK/got-none" ont-api eu-west-3)"
if [ "$s" = 3 ]; then pass "un paquet servi sans atelier rend 3, pas une panne"
else fail "un paquet servi sans atelier rend $s, et non 3"; fi

export FAKE_ZIP="$WORK/absent.zip"
s="$(status_of fetch_served_workshop "$WORK/got-absent" ont-api eu-west-3)"
if [ "$s" = 1 ]; then pass "une archive introuvable est une panne (1)"
else fail "une archive introuvable rend $s, et non 1"; fi

export FAKE_ZIP="$WORK/with.zip" FAKE_AWS_FAILS=1
s="$(status_of fetch_served_workshop "$WORK/got-denied" ont-api eu-west-3)"
if [ "$s" = 1 ]; then pass "un refus d'AWS est une panne (1), pas « rien n'est servi »"
else fail "un refus d'AWS rend $s, et non 1"; fi
unset FAKE_AWS_FAILS

# ── Les noms d'avant le renommage (#929) ─────────────────────────────────────
#
# Jusqu'au déploiement de #929, la Lambda en service porte `atelier.json.gz`.
# Un déploiement qui ne le reconnaîtrait plus le prendrait pour « rien n'est
# servi » (3) — et retirerait l'atelier de tous ceux qui l'ont.

legacy_box="$(mktemp -d "$WORK/box.XXXXXX")"
printf 'binaire' >"$legacy_box/bootstrap"
make_legacy_package "$legacy_box" 224 "$SERVED_DATE"
make_legacy_package "$legacy_box/preview" 229 "$SERVED_DATE"
(cd "$legacy_box" && zip -q -r "$WORK/legacy.zip" .)
export FAKE_ZIP="$WORK/legacy.zip"
s="$(status_of fetch_served_workshop "$WORK/got-legacy" ont-api eu-west-3)"
if [ "$s" = 0 ] && [ "$(workshop_units "$WORK/got-legacy/workshop-manifest.json")" = 224 ] \
   && [ -f "$WORK/got-legacy/workshop.json.gz" ] \
   && [ "$(workshop_units "$WORK/got-legacy/preview/workshop-manifest.json")" = 229 ]; then
  pass "un zip servi sous les noms d'avant est lu, et rendu sous les noms neufs"
else fail "un zip servi sous les noms d'avant n'est pas lu (état $s)"; fi

make_legacy_package "$WORK/legacy-local" 226 2026-12-24T00:00:00Z
if [ "$(pick_workshop_package "$WORK/legacy-local" "$WORK/got-legacy" 0)" = "$WORK/legacy-local" ] \
   && [ -f "$WORK/legacy-local/workshop.json.gz" ] && [ ! -f "$WORK/legacy-local/atelier.json.gz" ]; then
  pass "un paquet local d'avant le renommage est reconnu, et renommé"
else fail "un paquet local d'avant le renommage est ignoré"; fi

mkdir -p "$WORK/half-legacy"
printf 'corps seul' >"$WORK/half-legacy/atelier.json.gz"
adopt_legacy_package_names "$WORK/half-legacy"
if [ -f "$WORK/half-legacy/atelier.json.gz" ] && [ ! -f "$WORK/half-legacy/workshop.json.gz" ]; then
  pass "une paire d'avant incomplète n'est pas renommée"
else fail "une paire d'avant incomplète a été renommée à moitié"; fi

if [ "$(ONT_WORKSHOP_BUCKET=neuf ONT_ATELIER_BUCKET=ancien workshop_bucket)" = neuf ] \
   && [ "$(ONT_WORKSHOP_BUCKET='' ONT_ATELIER_BUCKET=ancien workshop_bucket)" = ancien ]; then
  pass "le bucket se lit sous ONT_WORKSHOP_BUCKET, puis sous l'ancien nom"
else fail "le bucket ne se lit pas sous ses deux noms"; fi

# ── Le canal d'essai servi ───────────────────────────────────────────────────
#
# Deux canaux, décision de Gloire du 11 décembre 2026 : `preview/` à côté du
# publié. Un déploiement doit le reprendre comme il reprend le publié, sans
# quoi il retirerait l'essai sans un mot.

make_served_zip_with_preview() {  # archive unités estampille unités-essai estampille-essai
  local box
  box="$(mktemp -d "$WORK/box.XXXXXX")"
  printf 'binaire' >"$box/bootstrap"
  make_package "$box" "$2" "$3"
  make_package "$box/preview" "$4" "$5"
  (cd "$box" && zip -q -r "$1" .)
}

make_served_zip_with_preview "$WORK/with-preview.zip" 225 "$SERVED_DATE" 230 2026-12-11T00:11:23Z
export FAKE_ZIP="$WORK/with-preview.zip"
s="$(status_of fetch_served_workshop "$WORK/got-preview" ont-api eu-west-3)"
if [ "$s" = 0 ] && [ "$(workshop_units "$WORK/got-preview/preview/workshop-manifest.json")" = 230 ] \
   && [ -f "$WORK/got-preview/preview/workshop.json.gz" ] \
   && [ "$(workshop_units "$WORK/got-preview/workshop-manifest.json")" = 225 ]; then
  pass "le canal d'essai servi est copié dans preview/, et le publié à côté"
else fail "le canal d'essai servi n'est pas copié (état $s)"; fi

# Le cas qui compte : un déploiement sans essai local reprend l'essai servi.
if [ "$(pick_workshop_package "$WORK/nul-part" "$WORK/got-preview/preview" 0)" = "$WORK/got-preview/preview" ]; then
  pass "sans essai local, le déploiement reprend l'essai servi"
else fail "sans essai local, l'essai servi serait retiré"; fi

# ── Choisir ce qu'un déploiement embarque ────────────────────────────────────

make_package "$WORK/served" 225 "$SERVED_DATE"
make_package "$WORK/same" 225 "$SERVED_DATE"
make_package "$WORK/update" 240 2026-12-11T09:00:00Z
make_package "$WORK/stale" 225 2026-12-01T00:00:00Z
make_package "$WORK/amputated" 42 2026-12-11T09:00:00Z

expect_pick() {  # libellé attendu local servi état
  local got code
  if got="$(pick_workshop_package "$3" "$4" "$5" 2>/dev/null)"; then code=0; else code=$?; fi
  if [ "$code" = 0 ] && [ "$got" = "$2" ]; then pass "$1"
  else fail "$1 — rendu « $got », état $code"; fi
}
expect_refusal() {  # libellé local servi état
  local got code
  if got="$(pick_workshop_package "$2" "$3" "$4" 2>/dev/null)"; then code=0; else code=$?; fi
  if [ "$code" != 0 ] && [ -z "$got" ]; then pass "$1"
  else fail "$1 — accepté : « $got »"; fi
}

expect_pick "sans paquet local, le servi est repris (la CI)" \
  "$WORK/served" "$WORK/nowhere" "$WORK/served" 0
expect_pick "un local identique au servi est embarqué" \
  "$WORK/same" "$WORK/same" "$WORK/served" 0
expect_pick "un local plus récent et plus grand est une mise à jour" \
  "$WORK/update" "$WORK/update" "$WORK/served" 0
expect_pick "un local plus ancien cède la place au servi" \
  "$WORK/served" "$WORK/stale" "$WORK/served" 0
expect_refusal "un local plus récent mais plus petit est refusé (le vault sur main)" \
  "$WORK/amputated" "$WORK/served" 0
expect_refusal "un corpus servi illisible refuse le déploiement" \
  "$WORK/update" "$WORK/served" 1
expect_pick "rien n'est servi : le local est embarqué" \
  "$WORK/update" "$WORK/update" "$WORK/nowhere" 3
expect_pick "rien n'est servi et rien en local : rien" \
  "" "$WORK/nowhere" "$WORK/nowhere" 3

export ONT_ALLOW_WORKSHOP_REGRESSION=1
expect_pick "un recul demandé passe" \
  "$WORK/amputated" "$WORK/amputated" "$WORK/served" 0
unset ONT_ALLOW_WORKSHOP_REGRESSION

# ── Le cliquet de l'empaquetage ──────────────────────────────────────────────

s="$(status_of refuse_workshop_shrink "$WORK/amputated/workshop-manifest.json" "$WORK/served/workshop-manifest.json")"
if [ "$s" != 0 ]; then pass "l'empaquetage refuse un corpus plus petit que la référence"
else fail "l'empaquetage a accepté 42 unités contre 225"; fi

s="$(status_of refuse_workshop_shrink "$WORK/same/workshop-manifest.json" "$WORK/served/workshop-manifest.json")"
if [ "$s" = 0 ]; then pass "l'empaquetage accepte un corpus de même taille"
else fail "l'empaquetage refuse un corpus de même taille (état $s)"; fi

printf 'pas du json' >"$WORK/broken.json"
s="$(status_of refuse_workshop_shrink "$WORK/broken.json" "$WORK/served/workshop-manifest.json")"
if [ "$s" != 0 ]; then pass "un manifeste illisible est refusé, pas compté pour zéro"
else fail "un manifeste illisible est passé"; fi

# ── Un paquet local ne part que sur le canal de sa branche ──────────────────
local_package() {  # local_package <dossier> <branche | ->
  mkdir -p "$1"
  if [ "$2" = - ]; then
    printf '{"genere":"2026-12-11T05:00:00Z","unites":225}' > "$1/workshop-manifest.json"
  else
    printf '{"genere":"2026-12-11T05:00:00Z","unites":225,"branche":"%s"}' "$2" > "$1/workshop-manifest.json"
  fi
}
local_package "$WORK/local-publie" lambda-atelier
local_package "$WORK/local-essai" lambda-atelier-essai
local_package "$WORK/local-sans-branche" -

if [ "$(status_of refuse_package_from_other_branch "$WORK/nulle-part" published)" = 0 ]; then
  pass "sans paquet local, rien à vérifier"
else fail "l'absence de paquet local a été refusée"; fi
if [ "$(status_of refuse_package_from_other_branch "$WORK/local-publie" published)" = 0 ] \
   && [ "$(status_of refuse_package_from_other_branch "$WORK/local-essai" preview)" = 0 ]; then
  pass "chaque paquet passe sur le canal de sa branche"
else fail "un paquet a été refusé sur le canal de sa branche"; fi
if [ "$(status_of refuse_package_from_other_branch "$WORK/local-essai" published)" = 1 ]; then
  pass "un paquet de lambda-atelier-essai est refusé sur le canal publié"
else fail "un essai passerait sur le canal publié"; fi
if [ "$(status_of refuse_package_from_other_branch "$WORK/local-sans-branche" published)" = 1 ]; then
  pass "un paquet local qui ne dit pas sa branche est refusé"
else fail "un paquet sans branche passerait"; fi
if [ "$(ONT_ALLOW_WORKSHOP_REGRESSION=1 status_of refuse_package_from_other_branch "$WORK/local-essai" published)" = 1 ]; then
  pass "ONT_ALLOW_WORKSHOP_REGRESSION ne lève pas la garde de branche"
else fail "ONT_ALLOW_WORKSHOP_REGRESSION a laissé passer un essai sur le publié"; fi
# La garde ne vaut que si le déploiement l'appelle, pour les deux canaux.
if [ "$(grep -c -E '^refuse_package_from_other_branch "\$(WORKSHOP_LOCAL" published|ESSAI_LOCAL" preview)' "$ROOT/scripts/deployer-backend.sh")" = 2 ]; then
  pass "deployer-backend.sh vérifie la branche des deux paquets locaux"
else fail "deployer-backend.sh n'appelle pas la garde de branche pour les deux canaux"; fi

# ── L'identité AWS : celle de l'ONT, jamais par-dessus une autre ─────────────
#
# La sourcer pose `AWS_PROFILE=ont` quand rien n'est posé. Condition d'iOS du
# 11 décembre 2026 : un `AWS_PROFILE` explicite n'est jamais écrasé.
identity_after_sourcing() {  # identity_after_sourcing [VAR=valeur …]
  env -i PATH="$PATH" HOME="$HOME" "$@" bash -c \
    '. "$1"; printf "%s" "${AWS_PROFILE:-<aucun>}"' _ \
    "${WORKSHOP_CORPUS_LIB:-$ROOT/scripts/workshop-corpus.sh}"
}
if [ "$(identity_after_sourcing)" = ont ]; then
  pass "sans identité posée, les scripts prennent le profil ont"
else fail "sans identité posée, le profil n'est pas ont : $(identity_after_sourcing)"; fi
if [ "$(identity_after_sourcing AWS_PROFILE=autre)" = autre ]; then
  pass "un AWS_PROFILE explicite n'est jamais écrasé"
else fail "un AWS_PROFILE explicite a été écrasé : $(identity_after_sourcing AWS_PROFILE=autre)"; fi
if [ "$(identity_after_sourcing GITHUB_ACTIONS=true)" = "<aucun>" ]; then
  pass "en CI, aucun profil n'est posé"
else fail "en CI, un profil a été posé : $(identity_after_sourcing GITHUB_ACTIONS=true)"; fi
if [ "$(identity_after_sourcing AWS_ACCESS_KEY_ID=EXEMPLE)" = "<aucun>" ]; then
  pass "des identifiants explicites ne sont pas recouverts par un profil"
else fail "un profil recouvre des identifiants explicites"; fi

# ── Un refus d'accès S3 se nomme ─────────────────────────────────────────────
#
# Sans le code, le déploiement refusait en annonçant « il retirerait tout ou
# partie de l'atelier ». Un message trompeur sur une garde, c'est une garde
# qu'on finit par contourner.
if erreur_s3="$(export ONT_WORKSHOP_BUCKET=bac-d-essai FAKE_AWS_FAILS=1
     fetch_served_channel "$WORK/refuse" published ont-api eu-west-3 2>&1 >/dev/null)"; then
  fail "une lecture S3 refusée a été prise pour un succès"
elif printf '%s' "$erreur_s3" | grep -q 'AccessDeniedException' \
     && printf '%s' "$erreur_s3" | grep -q 'AWS_PROFILE=ont'; then
  pass "une lecture S3 refusée nomme son code et la remédiation"
else fail "une lecture S3 refusée ne dit pas pourquoi : ${erreur_s3:-<rien>}"; fi

echo
if [ "$failures" -gt 0 ]; then
  echo "✗ $failures épreuve(s) en échec" >&2
  exit 1
fi
echo "✓ le cliquet de l'atelier tient"
