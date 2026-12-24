#!/usr/bin/env bash
#
# Publier un canal de l'atelier dans S3 (#605).
#
#   ./scripts/publish-workshop.sh published   dist-workshop/          → lambda-atelier/
#   ./scripts/publish-workshop.sh preview     dist-workshop/preview/  → lambda-atelier-essai/
#
# Le paquet vient d'`package-workshop.sh` ; le canal essai s'empaquette avec
# `ONT_WORKSHOP_REF=prive/lambda-atelier-essai`, vers `dist-workshop/preview`. La
# Lambda relit le canal dans la minute (`backend/src/infrastructure/workshop_s3.rs`) :
# il n'y a rien à redéployer.
#
# ## Les octets et leur manifeste partent ensemble
#
# `genere` et `unites` voyagent comme **métadonnées de l'objet**. Une seule
# écriture les pose avec les octets, et la Lambda les relit d'une seule lecture.
#
# ## Le cliquet compare au servi, où qu'il soit
#
# **On ne sert jamais moins que ce qui est servi, sans l'avoir demandé.** Le
# servi d'un canal est l'objet S3 quand il existe, et le paquet du zip de la
# Lambda sinon — c'est ce que la Lambda rend (`fetch_served_channel`). Un paquet
# plus petit est refusé ; `ONT_ALLOW_WORKSHOP_REGRESSION=1` le force, comme
# partout ailleurs. Un servi illisible refuse aussi.
#
# ## Un paquet ne part que sur le canal de sa branche
#
# `package-workshop.sh` inscrit au manifeste la branche et le commit lus. Un
# paquet de `lambda-atelier-essai` ne se publie pas sur le canal publié, ni
# l'inverse : sans cette garde, l'essai de l'auteur partirait chez les testeurs
# dès qu'on se tromperait de dossier. Un paquet sans branche est refusé.
#
# ## Une écriture qui ne passe que sur ce qu'on a lu
#
# `--if-match` sur l'ETag lu, ou `--if-none-match '*'` sur un canal vide : si
# quelqu'un a publié entre la lecture et l'écriture, S3 refuse (412), et le
# cliquet n'a pas été contourné.

set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=workshop-corpus.sh
. "$RACINE/scripts/workshop-corpus.sh"

CANAL="${1:-}"
case "$CANAL" in
  published) DOSSIER="${2:-$RACINE/dist-workshop}" ;;
  preview)   DOSSIER="${2:-$RACINE/dist-workshop/preview}" ;;
  *) echo "usage : $0 published|preview [dossier du paquet]" >&2; exit 2 ;;
esac
CLE="$(workshop_channel_key "$CANAL")"
REGION="${AWS_REGION:-eu-west-3}"
BUCKET="$(workshop_bucket)" || {
  echo "::error::bucket inconnu — poser ONT_WORKSHOP_BUCKET, ou ouvrir une session AWS" >&2
  exit 1
}

adopt_legacy_package_names "$DOSSIER"
PAQUET="$DOSSIER/$WORKSHOP_PACKAGE"
MANIFESTE="$DOSSIER/$WORKSHOP_MANIFEST"
[ -s "$PAQUET" ] && [ -f "$MANIFESTE" ] || {
  echo "::error::pas de paquet complet dans $DOSSIER ($WORKSHOP_PACKAGE et $WORKSHOP_MANIFEST)" >&2
  exit 1
}
UNITES="$(workshop_units "$MANIFESTE")" || {
  echo "::error::$MANIFESTE ne dit pas combien d'unités il porte" >&2
  exit 1
}
GENERE="$(workshop_field "$MANIFESTE" genere)"
BRANCHE="$(workshop_field "$MANIFESTE" branche)"
COMMIT="$(workshop_field "$MANIFESTE" commit)"
ATTENDUE="$(workshop_channel_branch "$CANAL")"
if [ -z "$BRANCHE" ]; then
  echo "::error::$MANIFESTE ne dit pas de quelle branche vient le paquet — réempaqueter avec package-workshop.sh" >&2
  exit 1
fi
if [ "$BRANCHE" != "$ATTENDUE" ]; then
  echo "::error::ce paquet vient de $BRANCHE : il ne part pas sur le canal $CANAL, qui sert $ATTENDUE" >&2
  exit 1
fi

TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT

# ── Ce que S3 porte, pour n'écrire que dessus ───────────────────────────────
if TETE="$(aws s3api head-object --bucket "$BUCKET" --key "$CLE" --region "$REGION" \
     --output json 2>"$TRAVAIL/erreur")"; then
  CONDITION=(--if-match "$(printf '%s' "$TETE" | python3 -c 'import json,sys; print(json.load(sys.stdin)["ETag"])')")
elif grep -q -E 'NoSuchKey|NoSuchBucket|\(404\)|Not Found' "$TRAVAIL/erreur"; then
  CONDITION=(--if-none-match '*')
else
  echo "::error::impossible de lire s3://$BUCKET/$CLE — on ne remplace pas ce qu'on ne sait pas lire" >&2
  sed 's/^/  /' "$TRAVAIL/erreur" >&2
  exit 1
fi

# ── Le cliquet, contre ce que la Lambda sert sur ce canal ───────────────────
if fetch_ratchet_reference "$TRAVAIL/servi" "$CANAL" "${ONT_LAMBDA:-ont-api}" "$REGION"; then ETAT=0; else ETAT=$?; fi
case "$ETAT" in
  0)
    echo "→ servi sur le canal $CANAL : $(workshop_units "$TRAVAIL/servi/$WORKSHOP_MANIFEST" || echo "?") unités"
    refuse_workshop_shrink "$MANIFESTE" "$TRAVAIL/servi/$WORKSHOP_MANIFEST" || exit 1 ;;
  3)
    echo "→ rien n'est servi sur le canal $CANAL : première publication" ;;
  *)
    echo "::error::impossible de lire ce que la Lambda sert sur le canal $CANAL — on ne remplace pas ce qu'on ne sait pas lire" >&2
    exit 1 ;;
esac

# ── Publier, puis relire ce qui a été écrit ─────────────────────────────────
METADONNEES="$(python3 -c 'import json,sys; print(json.dumps({"genere": sys.argv[1], "unites": sys.argv[2], "branche": sys.argv[3], "commit": sys.argv[4]}))' "$GENERE" "$UNITES" "$BRANCHE" "$COMMIT")"
if ! ECRIT="$(aws s3api put-object --bucket "$BUCKET" --key "$CLE" --region "$REGION" --body "$PAQUET" \
     --content-type application/gzip --metadata "$METADONNEES" "${CONDITION[@]}" \
     --output json 2>"$TRAVAIL/erreur")"; then
  if grep -q -E 'PreconditionFailed|\(412\)' "$TRAVAIL/erreur"; then
    echo "::error::quelqu'un a publié sur le canal $CANAL entre la lecture et l'écriture — relancer" >&2
  else
    echo "::error::la publication a échoué" >&2
    sed 's/^/  /' "$TRAVAIL/erreur" >&2
  fi
  exit 1
fi
VERSION="$(printf '%s' "$ECRIT" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("VersionId", ""))')"

RELU="$(aws s3api head-object --bucket "$BUCKET" --key "$CLE" --region "$REGION" --output json)"
OCTETS="$(wc -c < "$PAQUET" | tr -d ' ')"
python3 - "$RELU" "$UNITES" "$OCTETS" "$BRANCHE" <<'VERIFIER'
import json, sys
tete, unites, octets, branche = json.loads(sys.argv[1]), sys.argv[2], int(sys.argv[3]), sys.argv[4]
ecart = []
if tete.get("Metadata", {}).get("branche") != branche:
    ecart.append(f"branche {tete.get('Metadata', {}).get('branche')!r} au lieu de {branche!r}")
if tete.get("Metadata", {}).get("unites") != unites:
    ecart.append(f"unités {tete.get('Metadata', {}).get('unites')!r} au lieu de {unites!r}")
if int(tete.get("ContentLength", -1)) != octets:
    ecart.append(f"{tete.get('ContentLength')} octets au lieu de {octets}")
if ecart:
    sys.exit("::error::l'objet relu ne correspond pas au paquet : " + " ; ".join(ecart))
VERIFIER

echo "✓ canal $CANAL : s3://$BUCKET/$CLE — $UNITES unités, $OCTETS octets, $BRANCHE@${COMMIT:0:12}${VERSION:+, version $VERSION}"
echo "  la Lambda le servira dans la minute"
