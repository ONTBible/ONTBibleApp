#!/usr/bin/env bash
#
# Éprouve `publish-workshop.sh` sans AWS : un faux `aws` imite S3 dans un
# dossier, et la Lambda par une archive servie en file://. `curl` et `unzip`
# sont les vrais.
#
#   ./scripts/test-publish-workshop.sh
#
# Les cas qui comptent le plus sont ceux du cliquet : un paquet plus petit que
# le servi est refusé — que le servi soit dans S3 ou, canal vide, dans le zip —
# et l'objet servi n'a pas bougé. Retirer le cliquet doit les faire rougir.

set -uo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
PUBLIER="$RACINE/scripts/publish-workshop.sh"
BAC="$(mktemp -d)"
trap 'rm -rf "$BAC"' EXIT

mkdir -p "$BAC/bin" "$BAC/s3"
cat > "$BAC/bin/aws" <<'FAUX'
#!/usr/bin/env python3
"""Un faux `aws` : s3api head-object, get-object, put-object ; lambda get-function."""
import json, os, pathlib, shutil, sys

args = sys.argv[1:]
racine = pathlib.Path(os.environ["FAKE_S3"])
with open(racine / "appels.log", "a") as journal:
    journal.write(" ".join(args[:2]) + "\n")

def opt(nom):
    return args[args.index(nom) + 1] if nom in args else None

def erreur(code, message):
    sys.stderr.write(f"An error occurred ({code}) when calling the operation: {message}\n")
    sys.exit(254)

if args[:2] == ["lambda", "get-function"]:
    zip_servi = os.environ.get("FAKE_LAMBDA_ZIP", "")
    if not zip_servi:
        erreur("ResourceNotFoundException", "Function not found")
    print(f"file://{zip_servi}")
    sys.exit(0)

cible = racine / opt("--bucket") / opt("--key")
meta, etag = cible.with_name(cible.name + ".meta"), cible.with_name(cible.name + ".etag")
if os.environ.get("FAKE_S3_DENY") == "1":
    erreur("403", "Forbidden")
if os.environ.get("FAKE_S3_NO_BUCKET") == "1":
    # Comme S3 : un HEAD n'a pas de corps et ne dit que 404 ; un GET nomme l'erreur.
    if args[:2] == ["s3api", "head-object"]:
        erreur("404", "Not Found")
    erreur("NoSuchBucket", "The specified bucket does not exist")

def tete():
    return {"ContentLength": cible.stat().st_size, "ETag": etag.read_text(),
            "Metadata": json.loads(meta.read_text()), "VersionId": "v-relu"}

if args[:2] == ["s3api", "head-object"]:
    if not cible.exists():
        erreur("404", "Not Found")
    print(json.dumps(tete()))
elif args[:2] == ["s3api", "get-object"]:
    if not cible.exists():
        erreur("NoSuchKey", "The specified key does not exist.")
    shutil.copyfile(cible, args[-1])
    print(json.dumps(tete()))
elif args[:2] == ["s3api", "put-object"]:
    if os.environ.get("FAKE_S3_RACE") == "1":
        # Un autre poste publie entre la lecture et l'écriture.
        cible.parent.mkdir(parents=True, exist_ok=True)
        cible.write_bytes(b"concurrent")
        meta.write_text(json.dumps({"genere": "", "unites": "999"}))
        etag.write_text('"concurrent"')
    present = etag.read_text() if cible.exists() else None
    if "--if-match" in args and opt("--if-match") != present:
        erreur("PreconditionFailed", "At least one of the pre-conditions you specified did not hold")
    if "--if-none-match" in args and present is not None:
        erreur("PreconditionFailed", "At least one of the pre-conditions you specified did not hold")
    cible.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(opt("--body"), cible)
    meta.write_text(opt("--metadata"))
    compte = racine / "compteur"
    n = int(compte.read_text()) + 1 if compte.exists() else 1
    compte.write_text(str(n))
    etag.write_text(f'"e{n}"')
    print(json.dumps({"ETag": f'"e{n}"', "VersionId": f"v{n}"}))
else:
    sys.stderr.write(f"faux aws : appel inattendu {args}\n")
    sys.exit(2)
FAUX
chmod +x "$BAC/bin/aws"

export PATH="$BAC/bin:$PATH" FAKE_S3="$BAC/s3" ONT_WORKSHOP_BUCKET="bac-d-essai"

paquet() {  # paquet <dossier> <unités | vide> [branche | -]
  mkdir -p "$1"
  head -c 2048 /dev/urandom > "$1/workshop.json.gz"
  local branche="${3:-lambda-atelier}" champs
  champs='"genere":"2026-12-11T04:00:00Z"'
  if [ -n "$2" ]; then champs="$champs,\"unites\":$2"; fi
  if [ "$branche" != - ]; then champs="$champs,\"branche\":\"$branche\",\"commit\":\"0123456789ab\""; fi
  printf '{%s}' "$champs" > "$1/workshop-manifest.json"
}
zip_servi() {  # zip_servi <archive> [unités du publié]
  local boite; boite="$(mktemp -d)"
  echo bootstrap > "$boite/bootstrap"
  if [ -n "${2:-}" ]; then paquet "$boite" "$2"; fi
  ( cd "$boite" && zip -q -r "$1" . ) && rm -rf "$boite"
}
servi() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["unites"])' "$FAKE_S3/bac-d-essai/$1.meta" 2>/dev/null || echo "-"; }

ECHECS=0
attendre() {  # attendre <nom> <code attendu> <code obtenu> [condition]
  if [ "$2" = "$3" ] && { [ -z "${4:-}" ] || eval "$4"; }; then
    echo "  ✓ $1"
  else
    echo "  ✗ $1 — code $3 (attendu $2)${4:+, condition : $4}"
    ECHECS=$((ECHECS + 1))
  fi
}
PUBLIE="lambda-atelier/atelier.json.gz"
ESSAI="lambda-atelier-essai/atelier.json.gz"
zip_servi "$BAC/servi-vide.zip"
zip_servi "$BAC/servi-225.zip" 225

echo "→ publish-workshop.sh"
export FAKE_LAMBDA_ZIP="$BAC/servi-vide.zip"

paquet "$BAC/p225" 225
"$PUBLIER" published "$BAC/p225" >/dev/null 2>&1
attendre "un canal vide reçoit sa première publication" 0 $? '[ "$(servi $PUBLIE)" = 225 ]'

paquet "$BAC/p220" 220
"$PUBLIER" published "$BAC/p220" >/dev/null 2>&1
attendre "un paquet plus petit que l'objet S3 servi est refusé, et l'objet ne bouge pas" 1 $? '[ "$(servi $PUBLIE)" = 225 ]'

ONT_ALLOW_WORKSHOP_REGRESSION=1 "$PUBLIER" published "$BAC/p220" >/dev/null 2>&1
attendre "ONT_ALLOW_WORKSHOP_REGRESSION=1 le force, comme partout ailleurs" 0 $? '[ "$(servi $PUBLIE)" = 220 ]'

# L'essai de l'auteur ne part jamais sur le canal des testeurs.
paquet "$BAC/essai230" 230 lambda-atelier-essai
"$PUBLIER" published "$BAC/essai230" >/dev/null 2>&1
attendre "un paquet de lambda-atelier-essai est refusé sur le canal publié" 1 $? '[ "$(servi $PUBLIE)" = 220 ]'
ONT_ALLOW_WORKSHOP_REGRESSION=1 "$PUBLIER" published "$BAC/essai230" >/dev/null 2>&1
attendre "ONT_ALLOW_WORKSHOP_REGRESSION ne lève pas la garde de branche" 1 $? '[ "$(servi $PUBLIE)" = 220 ]'

paquet "$BAC/sans-branche" 230 -
"$PUBLIER" published "$BAC/sans-branche" >/dev/null 2>&1
attendre "un paquet qui ne dit pas sa branche est refusé" 1 $? '[ "$(servi $PUBLIE)" = 220 ]'

# Un essai absent partout se compare au publié, que le compte d'essai recevait.
paquet "$BAC/essai210" 210 lambda-atelier-essai
"$PUBLIER" preview "$BAC/essai210" >/dev/null 2>&1
attendre "un essai absent partout se compare au publié : plus petit, il est refusé" 1 $? '[ "$(servi $ESSAI)" = - ]'
paquet "$BAC/essai220" 220 lambda-atelier-essai
"$PUBLIER" preview "$BAC/essai220" >/dev/null 2>&1
attendre "un essai à hauteur du publié passe, sous lambda-atelier-essai/" 0 $? '[ "$(servi $ESSAI)" = 220 ]'

rm -f "$FAKE_S3/bac-d-essai/$PUBLIE" "$FAKE_S3/bac-d-essai/$PUBLIE".*
FAKE_LAMBDA_ZIP="$BAC/servi-225.zip" "$PUBLIER" published "$BAC/p220" >/dev/null 2>&1
attendre "canal vide dans S3 : un paquet plus petit que le zip servi est refusé" 1 $? '[ "$(servi $PUBLIE)" = - ]'

: > "$FAKE_S3/appels.log"
FAKE_S3_DENY=1 "$PUBLIER" published "$BAC/p225" >/dev/null 2>&1
attendre "un canal illisible refuse, sans rien écrire" 1 $? '! grep -q put-object "$FAKE_S3/appels.log"'

FAKE_S3_NO_BUCKET=1 "$PUBLIER" published "$BAC/p225" >/dev/null 2>&1
attendre "un bucket introuvable est une erreur, pas un canal vide" 1 $? '[ "$(servi $PUBLIE)" = - ]'

FAKE_S3_RACE=1 "$PUBLIER" published "$BAC/p225" >/dev/null 2>&1
attendre "une publication croisée est refusée par S3 (412), et l'autre reste" 1 $? '[ "$(servi $PUBLIE)" = 999 ]'
rm -f "$FAKE_S3/bac-d-essai/$PUBLIE" "$FAKE_S3/bac-d-essai/$PUBLIE".*

"$PUBLIER" tout "$BAC/p225" >/dev/null 2>&1
attendre "un canal inconnu est refusé" 2 $?

paquet "$BAC/sans-unites" "" lambda-atelier
"$PUBLIER" published "$BAC/sans-unites" >/dev/null 2>&1
attendre "un manifeste sans unités est refusé" 1 $? '[ "$(servi $PUBLIE)" = - ]'

if [ "$ECHECS" -eq 0 ]; then echo "✓ toutes les épreuves passent"; else echo "✗ $ECHECS épreuve(s) en échec"; exit 1; fi
