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

OBJCOPY="$(command -v llvm-objcopy || echo "$(brew --prefix llvm 2>/dev/null)/bin/llvm-objcopy")"
[ -x "$OBJCOPY" ] || { ko "llvm-objcopy introuvable — brew install llvm"; exit 1; }
command -v sentry-cli >/dev/null || { ko "sentry-cli introuvable — brew install getsentry/tools/sentry-cli"; exit 1; }

CIBLE="$RACINE/backend/target/lambda/ont-backend"

# ── La chaîne Rust, choisie parce qu'elle COMPILE ────────────────────────────
#
# **Le défaut, le 10 décembre 2026 à 05h45.** Le déploiement s'est arrêté sur :
#
#     error[E0463]: can't find crate for `std`
#       = note: the `aarch64-unknown-linux-gnu` target may not be installed
#
# Deux chaînes cohabitent sur ce Mac, et le `PATH` décide laquelle répond :
#
#     /opt/homebrew/bin/rustc              formule `rust` — ne sait PAS cibler
#     /opt/homebrew/opt/rustup/bin/rustc   rustup — sait cibler
#
#   Un outil installé deux fois n'est pas redondant : c'est celui qui gagne le
#   `PATH` qui décide, et il décide en silence.
#
# ## On ne désinstalle rien
#
# `brew uninstall rust` a été tenté et **refusé, à raison** : les formules
# `pommier` et `vm` le déclarent en `depends_on "rust" => :build`, et toutes
# deux compilent depuis leurs sources. Le forçage aurait cassé leur prochain
# `brew upgrade`.
#
# ## La première garde était fausse, et voici comment
#
# Elle demandait `rustup target list --installed`, puis mettait
# `dirname "$(command -v rustup)"` en tête du `PATH`. Trois erreurs dans trois
# lignes :
#
#     command -v rustup   →  /opt/homebrew/bin/rustup   (le lien Homebrew)
#     dirname             →  /opt/homebrew/bin          ← le dossier du MAUVAIS
#                                                          rustc, déjà en tête
#     rustc --version     →  1.100.1 pour les DEUX, depuis `rustup update`
#
# Elle a donc annoncé « chaîne : 1.100.1 — cible présente » et laissé passer
# une compilation qui a échoué trente secondes plus tard. Et son témoin était
# devenu aveugle **au moment même où on le posait** : avant la mise à jour de
# rustup, le numéro de version aurait distingué les deux chaînes ; après, non.
#
#   ==Demander à un gestionnaire ce qu'il a installé n'est pas demander au
#   compilateur ce qu'il sait faire.== Vérifier la cible n'est pas vérifier
#   l'effet.
#
# ## Ce qu'on mesure désormais : une compilation
#
# On essaie chaque chaîne candidate en lui faisant **compiler réellement**
# `fn main(){}` vers la cible. C'est le seul test qu'aucune déclaration ne
# peut rendre faux — et il a aussi écarté deux tests intermédiaires qui
# mentaient :
#
#     rustup target list --installed      liste la cible, sans garantir le std
#     rustc --print target-libdir         imprime un chemin, existe ou non
#     rustc … -o /dev/null                échoue sur le dossier temporaire,
#                                         pas sur la cible
CHAINE="aarch64-unknown-linux-gnu"

sait_compiler() {
    local dossier="$1" bac
    [ -x "$dossier/rustc" ] || return 1
    bac="$(mktemp -d)" || return 1
    printf 'fn main(){}\n' > "$bac/essai.rs"
    "$dossier/rustc" --target "$CHAINE" --emit=metadata \
        "$bac/essai.rs" -o "$bac/essai.rmeta" >/dev/null 2>&1
    local verdict=$?
    rm -rf "$bac"
    return $verdict
}

CHOISIE=""
for candidat in \
    "$(rustup which rustc 2>/dev/null | xargs dirname 2>/dev/null)" \
    "/opt/homebrew/opt/rustup/bin" \
    "$HOME/.cargo/bin" \
    "$(dirname "$(command -v rustc 2>/dev/null || echo /nulle/part)")"
do
    [ -n "$candidat" ] || continue
    if sait_compiler "$candidat"; then CHOISIE="$candidat"; break; fi
done

if [ -n "$CHOISIE" ]; then
    PATH="$CHOISIE:$PATH"
    export PATH
    ok "chaîne : $CHOISIE — compile vers $CHAINE (vérifié, pas déclaré)"
else
    ko "aucune chaîne joignable ne compile vers $CHAINE"
    echo "   essayées : rustup which · /opt/homebrew/opt/rustup/bin · ~/.cargo/bin · PATH" >&2
    echo "   remède   : rustup target add $CHAINE" >&2
    exit 1
fi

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
trap 'rm -rf "$BOITE"' EXIT
cp "$CIBLE/bootstrap.strip" "$BOITE/bootstrap"
chmod +x "$BOITE/bootstrap"

# ─────────────────────────────────────────────────────────────────────────────
# Le corpus d'atelier, s'il a été empaqueté
# ─────────────────────────────────────────────────────────────────────────────
#
# Deux fichiers à côté de `bootstrap` — c'est là que `dossier_de_l_atelier()`
# les cherche, puisqu'une Lambda démarre dans `/` et non dans son archive.
#
#     ./scripts/empaqueter-l-atelier.sh   les produit
#
# **Facultatif, et c'est le point.** Un déploiement sans eux démarre et sert
# tout le reste ; `GET /atelier` répond `503`, après la garde du droit. C'est le
# patron de la diffusion : lire ne dépend pas de savoir servir l'atelier.
#
# Mesuré le 9 décembre 2026 : 2,6 Mo gzippés, soit 56 % de marge sous les 6 Mo
# d'une réponse Lambda — et 2,6 Mo sur les 50 Mo d'une archive téléversée
# directement.
ATELIER="${ONT_ATELIER_PAQUET:-$RACINE/dist-atelier}"
if [ -f "$ATELIER/atelier.json.gz" ] && [ -f "$ATELIER/atelier-manifeste.json" ]; then
  cp "$ATELIER/atelier.json.gz" "$ATELIER/atelier-manifeste.json" "$BOITE/"
  POIDS="$(python3 -c "
import os
print(f\"{os.path.getsize('$ATELIER/atelier.json.gz')/1048576:.1f}\")" 2>/dev/null || echo "?")"
  ok "corpus d'atelier embarqué — ${POIDS} Mo gzippés"
else
  # `info` et non `warn` : l'absence est l'état normal d'un déploiement qui ne
  # sert pas l'atelier, et un avertissement à chaque fois apprendrait à ne plus
  # le lire.
  echo "  (pas de corpus d'atelier en $ATELIER — GET /atelier répondra 503)"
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
