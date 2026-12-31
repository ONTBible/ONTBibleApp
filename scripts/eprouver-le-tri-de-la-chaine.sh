#!/usr/bin/env bash
#
# La garde de chaîne Rust **écarte** ce qui ne compile pas — éprouvé.
#
#   ./scripts/eprouver-le-tri-de-la-chaine.sh
#
# ## Le témoin que ce script remplace
#
# `choisir-la-chaine-rust.sh` essaie quatre dossiers et retient le premier dont
# le `rustc` compile vraiment vers la cible. Jusqu'au 10 décembre 2026 au matin,
# l'un des quatre — `/opt/homebrew/bin`, la formule `rust` — échouait sur cette
# machine : il prouvait, à chaque déploiement, que la boucle sait écarter.
#
# Un `brew unlink rust` l'a retiré. C'était le bon geste — `brew uninstall` est
# refusé, `pommier` et `vm` déclarant `depends_on "rust" => :build`. Mais les
# quatre candidats se valent depuis, et la garde passe sans plus rien démontrer.
#
#   Éteindre une voie éteint ses contrôles, et l'extinction est muette.
#
# Et le témoin n'avait jamais existé en CI, où `/opt/homebrew/bin` n'a jamais
# porté de `rustc`.
#
# ## Ce qu'on mesure, et ce qu'on ne mesure pas
#
# On **fabrique** les candidats : des `rustc` de pacotille, l'un qui réussit,
# l'autre qui échoue, injectés par `ONT_CANDIDATS_CHAINE`. On éprouve donc la
# **règle de tri**, pas l'état de la machine.
#
# Ce n'est pas un faux témoin pour autant, parce que le `rustc` qui réussit
# **vérifie ce qu'on lui demande** : il sort 0 seulement s'il a reçu
# `--target <la cible attendue>` et un fichier source lisible. Une garde qui
# oublierait de passer la cible, ou qui n'écrirait pas de source, le ferait
# échouer.
#
#   Un faux qui accepte tout ne mesure que l'appel ; un faux qui exige ce que
#   le vrai exige mesure le contrat.
#
# Ce que ce script ne dit pas : que *cette* machine sache compiler vers la
# Lambda. C'est `eprouver-le-backend.sh` et le job `tests` qui le disent, en
# construisant pour de bon.

set -euo pipefail
cd "$(dirname "$0")/.."

readonly CIBLE="aarch64-unknown-linux-gnu"
readonly AUTRE="wasm32-unknown-unknown"

bac="$(mktemp -d)"
trap 'rm -rf "$bac"' EXIT

# Un `rustc` de pacotille. Il sort 0 si et seulement si on lui a passé
# `--target <attendue>` et un fichier `.rs` lisible — c'est là tout l'écart
# avec un faux complaisant.
poser_un_rustc() {
    local dossier="$bac/$1" attendue="$2"
    mkdir -p "$dossier"
    cat > "$dossier/rustc" <<SCRIPT
#!/usr/bin/env bash
cible=""
source=""
while [ \$# -gt 0 ]; do
    case "\$1" in
        --target) cible="\$2"; shift 2 ;;
        *.rs)     source="\$1"; shift ;;
        *)        shift ;;
    esac
done
[ "\$cible" = "$attendue" ] || { echo "cible \$cible" >&2; exit 1; }
[ -r "\$source" ]           || { echo "source \$source" >&2; exit 1; }
exit 0
SCRIPT
    chmod +x "$dossier/rustc"
    echo "$dossier"
}

# Un candidat qui n'a pas de `rustc` du tout — le cas `~/.cargo/bin` absent.
poser_un_vide() {
    mkdir -p "$bac/$1"
    echo "$bac/$1"
}

QUI_REUSSIT="$(poser_un_rustc qui-reussit "$CIBLE")"
QUI_ECHOUE="$(poser_un_rustc qui-echoue "$AUTRE")"
VIDE="$(poser_un_vide sans-rustc)"

# La garde, sourcée telle que le déploiement la source.
source ./scripts/choisir-la-chaine-rust.sh

fautes=0
dire_la_faute() {
    echo "::error::$1" >&2
    fautes=$((fautes + 1))
}

# ── 1. Un candidat qui échoue est écarté, pas retenu ─────────────────────────
#
# C'est le défaut du 10 décembre : `/opt/homebrew/bin` arrivait en tête et la
# première garde le prenait sans l'essayer.
if ONT_CANDIDATS_CHAINE="$QUI_ECHOUE:$QUI_REUSSIT" choisir_la_chaine "$CIBLE" 2>/dev/null \
   && [ "$CHAINE_CHOISIE" = "$QUI_REUSSIT" ]; then
    echo "✓ 1. le candidat qui ne compile pas est écarté au profit du suivant"
else
    dire_la_faute "1. la garde a retenu « ${CHAINE_CHOISIE:-rien} » au lieu du candidat qui compile"
fi

# ── 2. Un candidat sans rustc est enjambé, il n'arrête pas la boucle ─────────
if ONT_CANDIDATS_CHAINE="$VIDE:$QUI_REUSSIT" choisir_la_chaine "$CIBLE" 2>/dev/null \
   && [ "$CHAINE_CHOISIE" = "$QUI_REUSSIT" ]; then
    echo "✓ 2. un dossier sans rustc est enjambé"
else
    dire_la_faute "2. un dossier sans rustc a arrêté la boucle — retenu « ${CHAINE_CHOISIE:-rien} »"
fi

# ── 3. Quand aucun ne compile, la garde rougit ───────────────────────────────
#
# Le témoin négatif. Sans lui, les deux épreuves ci-dessus passeraient encore
# avec une garde qui retourne toujours son dernier candidat.
sortie="$bac/plainte"
if ONT_CANDIDATS_CHAINE="$QUI_ECHOUE:$VIDE" choisir_la_chaine "$CIBLE" 2>"$sortie"; then
    dire_la_faute "3. la garde a retenu « $CHAINE_CHOISIE » alors qu'aucun candidat ne compile"
elif ! grep -q "$CIBLE" "$sortie" || ! grep -q "rustup target add" "$sortie"; then
    dire_la_faute "3. la garde rougit, mais sa plainte ne nomme ni la cible ni le remède"
    sed 's/^/    /' "$sortie" >&2
else
    echo "✓ 3. aucun candidat ne compile : la garde rougit, nomme la cible et le remède"
fi

# ── 4. La cible est passée au compilateur, pas supposée ──────────────────────
#
# Le `rustc` de `qui-echoue` réussit pour `$AUTRE`. Si la garde ignorait son
# argument — cible écrite en dur, ou oubliée — ce candidat serait retenu.
if ONT_CANDIDATS_CHAINE="$QUI_ECHOUE" choisir_la_chaine "$AUTRE" 2>/dev/null \
   && [ "$CHAINE_CHOISIE" = "$QUI_ECHOUE" ]; then
    echo "✓ 4. la cible demandée atteint le compilateur — le même candidat change de verdict"
else
    dire_la_faute "4. la garde a refusé un candidat qui compile vers $AUTRE : la cible n'est pas transmise"
fi

# ── 5. La liste par défaut ne dépend pas de l'injection ──────────────────────
#
# `ONT_CANDIDATS_CHAINE` est un instrument d'épreuve : sans lui, la garde doit
# retrouver ses quatre chemins. Sinon ce script mesurerait un code mort.
defaut="$(candidats_de_chaine | wc -l | tr -d ' ')"
if [ "$defaut" -ge 3 ]; then
    echo "✓ 5. sans injection, la garde propose $defaut candidats réels"
else
    dire_la_faute "5. la liste par défaut est tombée à $defaut candidats"
    candidats_de_chaine | sed 's/^/    /' >&2
fi

if (( fautes > 0 )); then
    cat >&2 <<'AIDE'

La règle vit dans `scripts/choisir-la-chaine-rust.sh`. Ce qu'elle promet :

  · essayer les candidats dans l'ordre, retenir le PREMIER qui compile ;
  · enjamber un dossier sans `rustc` ;
  · rougir, en nommant la cible et `rustup target add`, si aucun ne compile ;
  · passer la cible reçue en argument, jamais une cible écrite en dur.

Un déploiement qui perd l'une des quatre compile avec la chaîne que le `PATH`
a choisie — et le `PATH` décide en silence.
AIDE
    exit 1
fi

echo
echo "✓ la garde de chaîne trie, enjambe, rougit et transmet sa cible"
