#!/usr/bin/env bash
#
# Choisir la chaîne Rust qui sait compiler vers une cible — en la **mesurant**.
#
#   source "$(dirname "$0")/choisir-la-chaine-rust.sh"
#   choisir_la_chaine aarch64-unknown-linux-gnu || exit 1
#   export PATH="$CHAINE_CHOISIE:$PATH"
#
# ## Pourquoi ce fichier existe séparément du déploiement
#
# **Le défaut, le 10 décembre 2026 à 05h45.** `deployer-backend.sh` s'est arrêté
# sur `error[E0463]: can't find crate for 'std'`, la cible étant pourtant
# installée. Deux chaînes cohabitaient sur ce Mac et le `PATH` décidait :
#
#     /opt/homebrew/bin/rustc              formule `rust` — ne sait PAS cibler
#     /opt/homebrew/opt/rustup/bin/rustc   rustup — sait cibler
#
#   Un outil installé deux fois n'est pas redondant : c'est celui qui gagne le
#   `PATH` qui décide, et il décide en silence.
#
# Le même piège a cassé le serveur du site sur `wasm32` le même jour. La règle
# de tri est donc commune à deux dépôts, et une règle commune ne vit pas dans
# le script d'un seul — d'où ce fichier, qui prend la cible en argument au lieu
# de la nommer.
#
#   Déplacer une garde la retire de là où elle était : `deployer-backend.sh`
#   échoue bruyamment si ce fichier manque, plutôt que de déployer sans lui.
#
# ## Ce qu'on mesure : une compilation, et rien d'autre
#
# On fait **compiler réellement** `fn main(){}` vers la cible par chaque
# candidat, et l'on retient le premier qui réussit. Trois tests intermédiaires
# ont été essayés et mentaient :
#
#     rustup target list --installed      liste la cible, sans garantir le std
#     rustc --print target-libdir         imprime un chemin, existe ou non
#     rustc … -o /dev/null                échoue sur le dossier de sortie,
#                                         pas sur la cible
#
#   ==Demander à un gestionnaire ce qu'il a installé n'est pas demander au
#   compilateur ce qu'il sait faire.==
#
# ## Les candidats s'injectent, pour que le tri soit éprouvable
#
# `ONT_CANDIDATS_CHAINE` remplace la liste par défaut — des dossiers séparés
# par `:`, comme un `PATH`. C'est ce qui permet à
# `eprouver-le-tri-de-la-chaine.sh` de fabriquer un candidat qui échoue.
#
# **Il le fallait, parce que le témoin naturel vient de disparaître.** Jusqu'au
# 10 décembre 2026 au matin, `/opt/homebrew/bin` était le seul candidat qui
# échouait : il prouvait, sur cette machine, que la boucle sait écarter. Un
# `brew unlink rust` l'a retiré — le bon geste, `uninstall` étant refusé parce
# que `pommier` et `vm` déclarent `depends_on "rust" => :build`. Depuis, les
# quatre candidats se valent et la garde passe sans rien démontrer.
#
#   Éteindre une voie éteint ses contrôles, et l'extinction est muette.
#
# On ne rend donc pas le témoin à l'état du Mac : on le fabrique.
#
# ## Ce fichier se source, il ne se lance pas
#
# Il ne porte pas le bit exécutable, pour que `engendrer-les-alias.sh` ne lui
# fabrique pas une commande `ont-choisir-la-chaine-rust` qui ne ferait rien —
# une bibliothèque n'est pas un geste. Et il refuse de s'exécuter quand même,
# parce que le bit n'empêche pas un `bash choisir-la-chaine-rust.sh` : un script
# qui définit des fonctions puis sort à 0 **ressemble à un succès**.

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    echo "choisir-la-chaine-rust.sh se source, il ne se lance pas :" >&2
    echo "    source scripts/choisir-la-chaine-rust.sh" >&2
    echo "    choisir_la_chaine aarch64-unknown-linux-gnu || exit 1" >&2
    echo "    export PATH=\"\$CHAINE_CHOISIE:\$PATH\"" >&2
    exit 64
fi

# Les candidats, dans l'ordre où on les essaie. `rustup which` d'abord parce
# qu'il nomme le sysroot de la chaîne active, et non un lien de gestionnaire.
#
# `~/.cargo/bin` est dans la liste pour les machines où rustup s'installe là, et
# **il est vide sur ce Mac** : ce dossier ne porte que les sous-commandes de
# cargo. C'est le cas que la boucle doit enjamber sans s'arrêter — la session du
# site a perdu du temps dessus le 10 décembre 2026, en écrivant
# `~/.cargo/bin/cargo` pour contourner Homebrew puis en filtrant la sortie sur
# `^error` : le shell avait répondu `no such file or directory`, qui ne commence
# pas par `error`.
#
#   Un filtre qui ne connaît qu'une forme d'échec lit le silence comme un succès.
candidats_de_chaine() {
    if [ -n "${ONT_CANDIDATS_CHAINE:-}" ]; then
        printf '%s\n' "${ONT_CANDIDATS_CHAINE//:/$'\n'}"
        return 0
    fi
    rustup which rustc 2>/dev/null | xargs dirname 2>/dev/null || true
    echo "/opt/homebrew/opt/rustup/bin"
    echo "$HOME/.cargo/bin"
    dirname "$(command -v rustc 2>/dev/null || echo /nulle/part)"
}

# Vrai si le `rustc` de ce dossier produit des métadonnées pour cette cible.
sait_compiler() {
    local dossier="$1" cible="$2" bac verdict
    [ -x "$dossier/rustc" ] || return 1
    bac="$(mktemp -d)" || return 1
    printf 'fn main(){}\n' > "$bac/essai.rs"
    "$dossier/rustc" --target "$cible" --emit=metadata \
        "$bac/essai.rs" -o "$bac/essai.rmeta" >/dev/null 2>&1
    verdict=$?
    rm -rf "$bac"
    return $verdict
}

# Pose `CHAINE_CHOISIE` et rend 0, ou explique et rend 1. N'exporte aucun
# `PATH` : c'est à l'appelant de décider de la portée de son choix.
choisir_la_chaine() {
    local cible="$1" candidat
    CHAINE_CHOISIE=""
    while IFS= read -r candidat; do
        [ -n "$candidat" ] || continue
        if sait_compiler "$candidat" "$cible"; then
            CHAINE_CHOISIE="$candidat"
            return 0
        fi
    done < <(candidats_de_chaine)

    {
        echo "aucune chaîne joignable ne compile vers $cible"
        echo "   essayées :"
        candidats_de_chaine | sed 's/^/     /'
        echo "   remède   : rustup target add $cible"
    } >&2
    return 1
}
