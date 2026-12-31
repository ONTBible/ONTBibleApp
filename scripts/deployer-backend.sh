#!/usr/bin/env bash
#
# Déploie la Lambda, en laissant à Sentry de quoi lire une panique.
#
#   ./scripts/deployer-backend.sh
#
# ## Pourquoi ce script existe plutôt qu'un `cargo lambda build && terraform apply`
#
# Un binaire Rust dépouillé ne dit plus le nom de ses fonctions : une panique
# arriverait dans Sentry en adresses hexadécimales. Mais le garder bavard coûte
# 11 Mo sur chaque démarrage à froid (24,3 Mo contre 13,2), et l'éditeur de
# liens de cargo-lambda n'offre aucun intermédiaire — `strip = "debuginfo"`
# dépouille autant que `strip = true`, c'est mesuré.
#
# La sortie est de faire les deux à la fois : on construit **complet**, on
# téléverse les symboles vers Sentry, puis on déploie une **copie dépouillée**.
# Sentry symbolise côté serveur. C'est exactement le mécanisme des dSYM d'iOS,
# et il tient à une vérification : l'identifiant de débogage est dérivé du code
# machine, pas de la table des symboles — il survit donc au dépouillement.
#
#     complet     24 321 856 o   Debug ID 3b687dd2-d5be-7e30-a257-74cdb38a39b6
#     dépouillé   13 155 432 o   Debug ID 3b687dd2-d5be-7e30-a257-74cdb38a39b6
#
# Si un jour les deux identifiants divergent, le contrôle plus bas échoue et
# le déploiement s'arrête : mieux vaut ne pas déployer que déployer aveugle.

set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

export SENTRY_ORG="${SENTRY_ORG:-pinkha-app}"
export SENTRY_PROJECT="${SENTRY_PROJECT:-ont-api}"

gras=$'\033[1m'; vert=$'\033[32m'; rouge=$'\033[31m'; gris=$'\033[90m'; fin=$'\033[0m'
titre() { printf '\n%s── %s ──%s\n' "$gras" "$1" "$fin"; }
ok()    { printf '%s✓%s %s\n' "$vert" "$fin" "$1"; }
ko()    { printf '%s✗%s %s\n' "$rouge" "$fin" "$1" >&2; }
note()  { printf '%s  %s%s\n' "$gris" "$1" "$fin"; }

# ── Les deux outils du dehors, et ce qui peut les emporter ───────────────────
#
# Ce script dépend de `llvm-objcopy` et de `sentry-cli` sans qu'aucun fichier ne
# les déclare. Les deux gardes ci-dessous rendent l'absence lisible — mais il y
# a un cas où l'outil part sans que personne ne le demande.
#
# **Le 10 décembre 2026.** `brew uninstall rust` a entraîné le nettoyage de ses
# dépendances devenues orphelines, et `llvm` en était une : aucune formule ne
# l'avait installé « à la demande ». Il a été réinstallé dans la minute, et
# marqué à la demande cette fois-ci, donc un prochain `brew autoremove` ne le
# reprendra plus.
#
#   Un script qui marche parce qu'un paquet se trouve là n'est pas un script qui
#   déclare ce qu'il lui faut.
#
# On ne peut pas déclarer une formule depuis un script shell. Ce qu'on peut, et
# qui vaut mieux qu'un silence : **le dire avant qu'un nettoyage ne l'emporte**.
# Un avertissement qui ne coûte rien tant qu'il ne se produit pas.
OBJCOPY="$(command -v llvm-objcopy || echo "$(brew --prefix llvm 2>/dev/null)/bin/llvm-objcopy")"
[ -x "$OBJCOPY" ] || {
    ko "llvm-objcopy introuvable — brew install llvm"
    echo "   Il a déjà disparu une fois sans qu'on y touche : un \`brew autoremove\`" >&2
    echo "   emporte une formule qui n'a été installée que comme dépendance." >&2
    exit 1
}
command -v sentry-cli >/dev/null || { ko "sentry-cli introuvable — brew install getsentry/tools/sentry-cli"; exit 1; }

# Présent, mais à la merci du prochain ménage ? On le dit, on ne s'arrête pas :
# le déploiement d'aujourd'hui marche, c'est celui d'après qui tomberait.
if ! brew list --installed-on-request 2>/dev/null | grep -qx llvm; then
    note "llvm n'est installé que comme dépendance — un \`brew autoremove\` l'emportera."
    note "remède : brew install llvm (le marque « à la demande », sans rien recompiler)"
fi

CIBLE="$RACINE/backend/target/lambda/ont-backend"

# ── La chaîne Rust, choisie parce qu'elle COMPILE ────────────────────────────
#
# La règle de tri vit dans `choisir-la-chaine-rust.sh`, qui porte le récit de
# l'incident du 10 décembre 2026 et la raison de chaque candidat. Elle a été
# sortie d'ici parce que le site rencontre le même piège sur `wasm32` : une
# règle commune à deux dépôts ne vit pas dans le script d'un seul.
#
# **Mais déplacer une garde la retire de là où elle était.** Si le fichier
# manque, on s'arrête : un déploiement qui compile avec la chaîne que le `PATH`
# a choisie est exactement le défaut que cette garde existe pour empêcher.
TRI="$RACINE/scripts/choisir-la-chaine-rust.sh"
[ -r "$TRI" ] || { ko "garde absente : $TRI"; exit 1; }
# shellcheck source=./choisir-la-chaine-rust.sh
source "$TRI"

CHAINE="aarch64-unknown-linux-gnu"
choisir_la_chaine "$CHAINE" || exit 1
PATH="$CHAINE_CHOISIE:$PATH"
export PATH
ok "chaîne : $CHAINE_CHOISIE — compile vers $CHAINE (vérifié, pas déclaré)"

# La fonction et sa région, nommées ici et non à l'endroit où l'on pousse.
#
# `eprouver-le-backend.sh` porte déjà les mêmes valeurs par défaut : deux
# endroits, et c'est volontaire — ce script-là se lance aussi tout seul, sur
# une fonction qu'on nomme en argument. Ce qui compte est qu'ils s'accordent,
# et l'épreuve qui suit le déploiement interroge précisément ce qu'on vient de
# pousser.
#
# **La région est explicite.** Un `aws` sans `--region` prend celle du profil,
# et le 9 décembre 2026 un `us-east-1` par défaut a rendu une erreur que j'ai
# affichée comme un succès.
#
# **Ces deux lignes ont été effacées le 10 décembre à 06h10**, par un patch
# qui remplaçait un intervalle de texte sans regarder ce qu'il emportait. Le
# script a compilé, envoyé ses symboles, dépouillé, préparé son archive, lancé
# Terraform — et s'est arrêté à la dernière ligne sur « FONCTION: unbound
# variable », après dix minutes de travail.
#
#   Remplacer un intervalle n'est pas remplacer ce qu'on y a mis. Un patch
#   qui vise des bornes emporte tout ce qui est entre elles, y compris ce
#   qu'on n'a pas lu.
FONCTION="${ONT_LAMBDA:-ont-api}"
REGION="${AWS_REGION:-eu-west-3}"

# ── 1. Construction, symboles compris ────────────────────────────────────────
titre "Construction"
cd "$RACINE/backend"
cargo lambda build --release --arm64
ok "$(du -h "$CIBLE/bootstrap" | cut -f1) — avec table des symboles"

# ── 2. Les symboles partent chez Sentry ──────────────────────────────────────
titre "Symboles → Sentry"
sentry-cli debug-files upload --include-sources --force-foreground "$CIBLE/bootstrap"

# ── 3. La copie dépouillée, c'est elle qu'on déploie ─────────────────────────
titre "Dépouillement"
# La sortie est capturée entière avant d'être filtrée : un `awk … exit` ferme
# le tuyau, et sentry-cli panique sur l'écriture suivante au lieu de répondre.
identifiant() {
  local sortie
  sortie="$(sentry-cli debug-files check "$1")"
  # `$NF` et non `$3` : la ligne est « > Debug ID: <uuid> », l'identifiant est
  # le dernier champ. Avec `$3` la fonction renvoyait « ID: » des deux côtés —
  # une comparaison toujours vraie, donc un contrôle qui ne contrôlait rien.
  printf '%s\n' "$sortie" | grep -m1 'Debug ID:' | awk '{print $NF}'
}

AVANT="$(identifiant "$CIBLE/bootstrap")"
cp "$CIBLE/bootstrap" "$CIBLE/bootstrap.strip"
"$OBJCOPY" --strip-all "$CIBLE/bootstrap.strip"
APRES="$(identifiant "$CIBLE/bootstrap.strip")"

if [ "$AVANT" != "$APRES" ]; then
  ko "l'identifiant de débogage a changé au dépouillement :"
  ko "  complet   $AVANT"
  ko "  dépouillé $APRES"
  note "Sentry ne pourrait pas apparier les symboles. Déploiement interrompu."
  exit 1
fi
ok "$(du -h "$CIBLE/bootstrap.strip" | cut -f1) — identifiant inchangé ($AVANT)"

# `bootstrap` est le nom attendu par le runtime Lambda, et le bit exécutable
# doit survivre à l'archivage : la copie dépouillée entre donc sous ce nom-là,
# depuis un répertoire à part pour ne pas piétiner le binaire complet.
BOITE="$(mktemp -d)"
SERVI="$(mktemp -d)"
trap 'rm -rf "$BOITE" "$SERVI"' EXIT
cp "$CIBLE/bootstrap.strip" "$BOITE/bootstrap"
chmod +x "$BOITE/bootstrap"

# ─────────────────────────────────────────────────────────────────────────────
# Le corpus d'atelier — jamais moins que celui qui est servi
# ─────────────────────────────────────────────────────────────────────────────
#
# Deux fichiers à côté de `bootstrap` — c'est là que `dossier_de_l_atelier()`
# les cherche, puisqu'une Lambda démarre dans `/` et non dans son archive.
#
#     ./scripts/package-workshop.sh   les produit
#
# **Facultatif, et c'est le point.** Un déploiement sans eux démarre et sert
# tout le reste ; `GET /atelier` répond `503`, après la garde du droit. C'est le
# patron de la diffusion : lire ne dépend pas de savoir servir l'atelier.
#
# Mesuré le 9 décembre 2026 : 2,6 Mo gzippés, soit 56 % de marge sous les 6 Mo
# d'une réponse Lambda — et 2,6 Mo sur les 50 Mo d'une archive téléversée
# directement.
#
# **Jamais moins que ce qui est servi.** Le 10 décembre 2026, la production
# servait 225 unités d'atelier qu'aucun dépôt public ne porte : un déploiement
# depuis un poste sans `dist-workshop/`, ou avec un paquet amputé, les aurait
# retirées sans un mot. Le choix vit dans `workshop-corpus.sh`, éprouvé par
# `test-workshop-corpus.sh` :
#
#     pas de paquet local, ou un paquet plus ancien   on reprend celui servi
#     un paquet plus récent, et pas plus petit        on l'embarque
#     un paquet plus petit, ou le servi illisible     on refuse
#
# shellcheck source=workshop-corpus.sh
. "$RACINE/scripts/workshop-corpus.sh"
# Ce qui est servi sur chaque canal : l'objet S3 quand il existe, sinon le zip
# (#605). Embarquer **ce** paquet fait du repli du zip le servi du moment — une
# instance froide pendant une panne de S3 ne reculera pas.
if fetch_served_channel "$SERVI" published "$FONCTION" "$REGION"; then ETAT_SERVI=0; else ETAT_SERVI=$?; fi
# `ONT_WORKSHOP_PACKAGE`, sinon l'ancien `ONT_ATELIER_PAQUET` (#929).
WORKSHOP_LOCAL="${ONT_WORKSHOP_PACKAGE:-${ONT_ATELIER_PAQUET:-$RACINE/dist-workshop}}"
# Un paquet local ne part que sur le canal de sa branche : un essai rangé dans
# `dist-workshop/` partirait sinon chez les testeurs, à chaque repli sur le zip.
refuse_package_from_other_branch "$WORKSHOP_LOCAL" published || {
  ko "déploiement refusé : le paquet local du canal publié ne vient pas de lambda-atelier"
  exit 1
}
if ! WORKSHOP="$(pick_workshop_package "$WORKSHOP_LOCAL" "$SERVI" "$ETAT_SERVI")"; then
  ko "déploiement refusé : il retirerait tout ou partie de l'atelier"
  exit 1
fi
if [ -n "$WORKSHOP" ]; then
  cp "$WORKSHOP/$WORKSHOP_PACKAGE" "$WORKSHOP/$WORKSHOP_MANIFEST" "$BOITE/"
  WORKSHOP_UNITS="$(workshop_units "$WORKSHOP/$WORKSHOP_MANIFEST" || echo "?")"
  POIDS="$(python3 -c "
import os
print(f\"{os.path.getsize('$WORKSHOP/$WORKSHOP_PACKAGE')/1048576:.1f}\")" 2>/dev/null || echo "?")"
  if [ "$WORKSHOP" = "$SERVI" ]; then
    ok "corpus d'atelier en service repris — ${WORKSHOP_UNITS} unités, ${POIDS} Mo gzippés"
  else
    ok "corpus d'atelier embarqué — ${WORKSHOP_UNITS} unités, ${POIDS} Mo gzippés"
  fi
else
  # `info` et non `warn` : l'absence est l'état normal d'un déploiement qui ne
  # sert pas l'atelier, et un avertissement à chaque fois apprendrait à ne plus
  # le lire.
  echo "  (aucun corpus d'atelier, ni en $WORKSHOP_LOCAL ni en service — GET /atelier répondra 503)"
fi

# ── Le canal d'essai : `preview/`, le même choix, la même garde ─────────────
#
# Deux canaux, décision de Gloire du 11 décembre 2026 : l'essai pour qui porte
# `atelier-essai`, le publié pour les autres. Le backend le cherche dans
# `preview/`, à côté de `bootstrap` (`main.rs`). Le choix est celui du publié :
# un essai local plus récent et pas plus petit, sinon celui qui est servi, et
# un refus plutôt qu'un essai retiré sans un mot.
ESSAI_LOCAL="${ONT_WORKSHOP_PREVIEW_PACKAGE:-${ONT_ATELIER_ESSAI_PAQUET:-$RACINE/dist-workshop/preview}}"
if fetch_served_channel "$SERVI/preview" preview "$FONCTION" "$REGION"; then ETAT_ESSAI=0; else ETAT_ESSAI=$?; fi
refuse_package_from_other_branch "$ESSAI_LOCAL" preview || {
  ko "déploiement refusé : le paquet local du canal essai ne vient pas de lambda-atelier-essai"
  exit 1
}
if ! ESSAI="$(pick_workshop_package "$ESSAI_LOCAL" "$SERVI/preview" "$ETAT_ESSAI")"; then
  ko "déploiement refusé : il retirerait tout ou partie de l'atelier d'essai"
  exit 1
fi
if [ -n "$ESSAI" ]; then
  mkdir -p "$BOITE/preview"
  cp "$ESSAI/$WORKSHOP_PACKAGE" "$ESSAI/$WORKSHOP_MANIFEST" "$BOITE/preview/"
  UNITES_ESSAI="$(workshop_units "$ESSAI/$WORKSHOP_MANIFEST" || echo "?")"
  if [ "$ESSAI" = "$SERVI/preview" ]; then
    ok "canal d'essai en service repris — ${UNITES_ESSAI} unités"
  else
    ok "canal d'essai embarqué — ${UNITES_ESSAI} unités"
  fi
else
  echo "  (aucun canal d'essai, ni en $ESSAI_LOCAL ni en service — l'essai voit le publié)"
fi

( cd "$BOITE" && zip -q -9 -r bootstrap.zip . )
mv "$BOITE/bootstrap.zip" "$CIBLE/bootstrap.zip"
rm -f "$CIBLE/bootstrap.strip"
ok "archive prête"

if [ "${1:-}" = "--sans-deploiement" ]; then
  note "--sans-deploiement : on s'arrête avant terraform."
  exit 0
fi

# ── 4. Déploiement ───────────────────────────────────────────────────────────
titre "Déploiement"
cd "$RACINE/backend/terraform"
source ./secrets.env
source ./oauth.env

export TF_VAR_apple_client_id="$APPLE_CLIENT_ID"
export TF_VAR_apple_team_id="$APPLE_TEAM_ID"
export TF_VAR_apple_key_id="$APPLE_KEY_ID"
# **Une clé absente doit arrêter le déploiement, pas le traverser.**
#
# `$(cat fichier-absent)` rend une chaîne vide sans faire échouer quoi que ce
# soit : Terraform pousse alors une variable vide, la Lambda part avec, et Sign
# in with Apple cesse de fonctionner en production — sans une ligne d'erreur.
#
# C'est arrivé le 21 août 2026. La clé avait simplement été rangée de
# `CloudDocs/Downloads/` vers `CloudDocs/Secrets/`, et le déploiement a
# continué comme si de rien n'était.
verifier_cle() {
  local chemin="${1/#\~/$HOME}" quoi="$2"
  if [ ! -r "$chemin" ]; then
    echo "  ✗ $quoi : clé illisible ou absente — $chemin" >&2
    echo "    Déployer maintenant écraserait la valeur en production par du vide." >&2
    exit 1
  fi
  cat "$chemin"
}

export TF_VAR_apple_private_key="$(verifier_cle "$APPLE_KEY_PATH" "Sign in with Apple")"
export TF_VAR_google_client_id="$GOOGLE_CLIENT_ID"
export TF_VAR_google_client_secret="$GOOGLE_CLIENT_SECRET"
# APNs. Facultatif : sans ces valeurs, la diffusion reste éteinte et le
# backend se déploie normalement. `:-` plutôt qu'une erreur, parce qu'un
# backend sans notifications reste un backend qui marche.
# **Le DSN de Sentry, qui n'était posé nulle part.**
#
# La variable Terraform vaut `""` par défaut : chaque déploiement écrasait donc
# la valeur en production, et le backend cessait de remonter ses erreurs. Le
# projet `ont-api` avait reçu un événement le 12 août — renseigné à la main —
# puis le déploiement suivant l'a effacé, en silence.
#
# C'est ce qui a rendu invisible la panne de Sign in with Apple du 21 août : le
# backend ne pouvait rien signaler.
export TF_VAR_sentry_dsn="${SENTRY_DSN:-}"
export TF_VAR_apns_team_id="${APNS_TEAM_ID:-}"
export TF_VAR_apns_key_id="${APNS_KEY_ID:-}"
# APNs, lui, reste facultatif : sans chemin, la diffusion est éteinte et c'est
# un état valide. Mais un chemin **renseigné et illisible** est une erreur, pas
# une absence — on ne peut pas la distinguer d'un secret perdu.
export TF_VAR_apns_private_key="$([ -n "${APNS_KEY_PATH:-}" ] && verifier_cle "$APNS_KEY_PATH" "APNs" || echo "")"
export TF_VAR_apns_topic="${APNS_TOPIC:-com.labibleont.ONT}"
export TF_VAR_apns_sandbox_key_id="${APNS_SANDBOX_KEY_ID:-}"
export TF_VAR_apns_sandbox_private_key="$([ -n "${APNS_SANDBOX_KEY_PATH:-}" ] && verifier_cle "$APNS_SANDBOX_KEY_PATH" "APNs sandbox" || echo "")"
export TF_VAR_secret_diffusion="${SECRET_DIFFUSION:-}"
export TF_VAR_github_client_id="$GITHUB_CLIENT_ID"
export TF_VAR_github_client_secret="$GITHUB_CLIENT_SECRET"
# Les identités du site. Facultatives — tant qu'elles manquent, le backend dit
# « fournisseur non configuré » au lieu de présenter la mauvaise identité et de
# recevoir un `invalid_grant` qu'on chercherait chez le site.
export TF_VAR_apple_services_id="${APPLE_SERVICES_ID:-}"
export TF_VAR_github_web_client_id="${GITHUB_WEB_CLIENT_ID:-}"
export TF_VAR_github_web_client_secret="${GITHUB_WEB_CLIENT_SECRET:-}"

terraform apply -auto-approve -no-color | tail -3

# ── Le code, que Terraform ne pousse pas ────────────────────────────────────
#
# `main.tf` porte `ignore_changes = [filename, source_code_hash]`, et c'est
# délibéré : un `apply` lancé d'un poste pour ajouter une variable remettrait
# en production le zip qui traîne localement — une version d'il y a trois
# semaines, sans qu'aucune commande n'ait parlé de code.
#
# Le partage est donc « Terraform décrit la forme, la CI livre le code ». Mais
# **la CI livre sur `main`**, et tout le travail se fait sur `device`. Entre
# les deux, personne ne livre.
#
# ## Ce que ça a coûté, deux fois le 9 décembre 2026
#
# Le matin : j'ai cru avoir déployé, et le backend a servi du code du **30
# août** pendant que je vérifiais des routes qui n'existaient pas encore.
#
# Le soir : l'auteur lance ce script pour un correctif attendu, le script
# annonce « déployé », et le binaire ne bouge pas. Les variables, elles,
# étaient bien posées — donc tout avait l'air d'avoir marché.
#
# > ==Un script qui s'appelle « déployer le backend » et qui ne déploie pas le
# > backend est un piège, pas un outil.== Son nom est une promesse, et c'est
# > elle qu'on croit quand il rend `0`.
#
# ## Pourquoi c'est sûr de le faire ici
#
# Le danger qu'`ignore_changes` écarte est un `apply` qui pousse un zip
# **périmé**, trouvé par hasard. Ici l'archive vient d'être construite trente
# lignes plus haut, depuis la source du dossier courant. Il n'y a pas de zip
# qui traîne : il y a celui qu'on vient de faire.
echo
printf '\033[1m── Le code ──\033[0m\n'
AVANT="$(aws lambda get-function-configuration \
  --function-name "$FONCTION" --region "$REGION" \
  --query CodeSha256 --output text 2>/dev/null || echo "?")"

aws lambda update-function-code \
  --function-name "$FONCTION" --region "$REGION" \
  --zip-file "fileb://$CIBLE/bootstrap.zip" \
  --output text --query 'LastModified' >/dev/null

# **On attend que la mise à jour prenne.** `update-function-code` rend la main
# avant qu'AWS ait fini : une épreuve lancée tout de suite interrogerait encore
# l'ancien code, et rendrait un vert qui ne dit rien.
aws lambda wait function-updated \
  --function-name "$FONCTION" --region "$REGION" 2>/dev/null || true

APRES="$(aws lambda get-function-configuration \
  --function-name "$FONCTION" --region "$REGION" \
  --query CodeSha256 --output text 2>/dev/null || echo "?")"

# **L'empreinte est relue, pas supposée.** C'est tout ce qui sépare « j'ai
# lancé la commande » de « le code est en ligne », et c'est la distinction qui
# a manqué les deux fois.
if [ "$AVANT" = "$APRES" ]; then
  echo "  (empreinte inchangée — le binaire était déjà celui-là)"
else
  ok "code poussé — ${APRES:0:12}…"
fi

# **Vérifier l'arrivée, pas seulement le départ.**
#
# Tout ce qui précède garde le *départ* : les chemins de clés sont contrôlés, la
# précondition Terraform refuse un apply lancé sans `oauth.env`. Rien ne
# regardait ce qui est **réellement en ligne** une fois l'apply rendu — et les
# trois pannes de ce backend se ressemblent toutes : une variable partie vide,
# aucune erreur, et la découverte des semaines plus tard.
#
# Le contrôle lit la configuration de la fonction déployée et rend 1 si une
# variable nécessaire est vide. Il ne lit jamais une valeur.
"$RACINE/scripts/eprouver-le-backend.sh"
ok "déployé"
