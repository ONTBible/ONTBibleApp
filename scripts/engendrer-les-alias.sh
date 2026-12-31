#!/usr/bin/env bash
#
# Un alias par script, lançable de n'importe où.
#
#   ./scripts/engendrer-les-alias.sh          écrit ~/.zont-alias.zsh
#   ./scripts/engendrer-les-alias.sh --dire   montre sans écrire
#
# ## Ce que ça répare
#
# Mot de l'auteur, le 9 décembre 2026, après un `./scripts/…` lancé du mauvais
# dossier :
#
#     « fais moi des alias dans mon .zshrc pour tous mes script et souviens
#       d'en ajouter a chaque fois pour que je puisse lancer mon script avec
#       n'importe quel terminal de n'importe où »
#
# ## Pourquoi un générateur, et non des alias écrits à la main
#
# Les trois dépôts portent **une soixantaine** de scripts, et il s'en ajoute
# chaque semaine. Une liste écrite à la main périmerait au premier script neuf,
# et c'est précisément ce que la demande cherche à éviter : « souviens-t'en à
# chaque fois » ne peut pas reposer sur la mémoire de qui écrit.
#
# > **Ce qui doit être à jour se calcule ; ce qui se recopie vieillit.**
#
# Un script neuf devient donc lançable en relançant ceci — et `ont-alias` est
# lui-même un des alias engendrés.
#
# ## Le `.zshrc` ne reçoit qu'une ligne
#
#     source ~/.zont-alias.zsh
#
# Tout le reste vit dans le fichier engendré, qu'on peut jeter et refaire sans
# jamais toucher à la configuration de l'auteur. Un générateur qui réécrirait
# le `.zshrc` lui-même finirait par effacer autre chose un jour de hâte.
#
# ## Pourquoi `.zont-alias.zsh`
#
# Il s'appelait `~/.ont-alias.zsh` jusqu'au 15 décembre 2026. L'auteur veut des
# fichiers d'alias **cachés** (le point), **explicites** (`.zsh`) et rangés sous
# un **préfixe `z` commun** : Pinkha est passé à `~/.zpinkha-alias.zsh` le même
# jour.
#
# L'ancien fichier est retiré ici, puisque c'est ce générateur qui l'avait
# écrit. L'ancienne ligne du `.zshrc`, elle, **n'est pas réécrite** — la règle
# ci-dessus tient : on y ajoute une ligne, on n'en retouche aucune. Gardée par
# son `[ -f ]`, elle devient inerte dès que l'ancien fichier n'existe plus.
#
# ## Les préfixes, parce que les noms se marchent dessus
#
#     ont-     ONTBibleApp
#     vault-   ONTBibleTranslation
#     web-     ONTBibleWebapp
#
# Sans eux, `relever`, `decisions` ou `apercu` entreraient en collision — entre
# eux et avec de vraies commandes du système. Le préfixe dit aussi **quel
# dépôt** répond, ce qu'un nom nu ne dirait pas.
#
# Et la complétion de zsh les trouve : `ont-ran<Tab>` suffit.

set -euo pipefail

RACINE_ONT="${ONT_RACINE:-$HOME/ONTBible}"
SORTIE="$HOME/.zont-alias.zsh"

[ -d "$RACINE_ONT" ] || { echo "::error::pas de dossier ONT en $RACINE_ONT" >&2; exit 1; }

engendrer() {
  cat <<'ENTETE'
# Les scripts des trois dépôts ONT, lançables de n'importe où.
#
# ENGENDRÉ — ne pas retoucher à la main.
# Relancer : ONTBibleApp/scripts/engendrer-les-alias.sh  (ou `ont-alias`)
#
# Chargé par une seule ligne du .zshrc :
#
#     [ -f ~/.zont-alias.zsh ] && source ~/.zont-alias.zsh

ENTETE

  local total=0
  for couple in "ONTBibleApp:ont" "ONTBibleTranslation:vault" "ONTBibleWebapp:web"; do
    local depot="${couple%%:*}" prefixe="${couple##*:}"
    local base="$RACINE_ONT/$depot"
    [ -d "$base" ] || continue

    echo "# ── $depot ─────────────────────────────────────────────────────────"

    local n=0
    while IFS= read -r chemin; do
      [ -x "$chemin" ] || continue
      local nom lanceur
      nom="$(basename "$chemin")"
      nom="${nom%.sh}"
      nom="${nom%.py}"

      # **Le shebang gagne, quand il y en a un.**
      #
      # Un script Python se lançait ici par `python3`, parce qu'il n'est pas
      # toujours exécutable et que son shebang peut viser un interpréteur
      # absent. C'était juste tant que tous les scripts se contentaient de la
      # bibliothèque standard.
      #
      # Le 10 décembre 2026, `mesurer-les-fonds.py` a eu besoin de Pillow. Il
      # le déclare dans son en-tête PEP 723 et s'appelle par
      # `#!/usr/bin/env -S uv run --script`, qui l'installe à la volée. Son
      # alias, lui, invoquait `python3` — donc contournait la déclaration.
      #
      # Et il marchait quand même. Mesuré :
      #
      #     /opt/homebrew/bin/python3   porte Pillow 13.0.0
      #     /usr/bin/python3            ModuleNotFoundError
      #
      #   ==Un script qui marche parce qu'un paquet se trouve là n'est pas un
      #   script qui déclare ce qu'il lui faut.== Il tombera sur la machine
      #   suivante, ou le jour où le `PATH` change d'avis — et le rapport
      #   accusera le script, pas l'alias qui a ignoré son en-tête.
      #
      # Donc : un script **exécutable et pourvu d'un shebang** s'appelle par
      # son chemin, quel que soit son suffixe. `python3` ne reste que pour
      # ceux qui n'en ont pas — le cas que le commentaire d'origine visait, et
      # qui existe toujours.
      lanceur=""
      if [[ "$chemin" == *.py ]] && ! head -c 2 "$chemin" | grep -q '^#!'; then
        lanceur="python3 "
      fi

      # Une **fonction**, et non un alias à chemin absolu.
      #
      # Un alias figé sur l'arbre principal lancerait ce script-là même depuis
      # un worktree — et `RACINE="$(cd "$(dirname "$0")/.." && pwd)"`, qu'on
      # trouve dans **19 scripts**, résoudrait alors tout sur l'arbre principal.
      #
      # Ce n'est pas un cas limite : le `CLAUDE.md` de la racine impose le
      # worktree à toute session non-leadeuse. Six sessions sur sept.
      #
      # Deux dégâts, et le second a déjà coûté deux journées :
      #
      #   - qui modifie un script dans son worktree et le lance par l'alias
      #     **éprouve l'ancienne version** — une mesure exacte qui porte sur
      #     autre chose ;
      #   - un script qui écrit dans son dépôt dépose ses fichiers **dans
      #     l'arbre d'une autre session**. C'est le 21 août, et le 18 septembre.
      #
      # D'où : le dépôt où l'on **est** d'abord, l'arbre principal sinon. Hors
      # de tout dépôt, rien ne change.
      local relatif="${chemin#$base/}"
      cat <<FONCTION
$prefixe-$nom() {
  local ici
  ici="\$(git rev-parse --show-toplevel 2>/dev/null || true)"
  if [ -n "\$ici" ] && [ -x "\$ici/$relatif" ]; then
    ${lanceur}"\$ici/$relatif" "\$@"
  else
    ${lanceur}"$chemin" "\$@"
  fi
}
FONCTION
      n=$((n + 1))
    done < <(find "$base/scripts" "$base/.github/scripts" -maxdepth 1 -type f \
               \( -name '*.sh' -o -name '*.py' \) 2>/dev/null | sort)

    echo "# $n scripts"
    echo
    total=$((total + n))
  done

  cat <<ENTETE

# ── Les raccourcis des gestes quotidiens ──────────────────────────────────
#
# Écrits à la main dans le générateur, parce qu'ils disent une **intention**
# et non un nom de fichier. Celui qui tape \`epreuves\` ne cherche pas
# \`eprouver-l-app.sh\` : il veut savoir si ça passe.
alias epreuves='"$RACINE_ONT/ONTBibleApp/scripts/eprouver-l-app.sh"'
alias corpus='"$RACINE_ONT/ONTBibleApp/scripts/corpus.sh"'
alias espace='python3 "$RACINE_ONT/ONTBibleTranslation/scripts/veiller-sur-l-espace.py" --dire'
alias postes='python3 "$RACINE_ONT/ONTBibleTranslation/scripts/declarer-son-poste.py" --dire'
alias ont-alias='"$RACINE_ONT/ONTBibleApp/scripts/engendrer-les-alias.sh" && source ~/.zont-alias.zsh && echo "alias rechargés"'

# Aller au dépôt, sans le chercher.
alias cd-ont='cd "$RACINE_ONT/ONTBibleApp"'
alias cd-vault='cd "$RACINE_ONT/ONTBibleTranslation"'
alias cd-web='cd "$RACINE_ONT/ONTBibleWebapp"'

# $total scripts, engendrés le $(date '+%d %B %Y à %H:%M').
ENTETE
}

if [ "${1:-}" = "--dire" ]; then
  engendrer
  exit 0
fi

engendrer > "$SORTIE"
n="$(grep -cE '^(alias |[a-z-]+\(\) \{)' "$SORTIE")"
echo "✓ $SORTIE — $n commandes"

# ── La ligne du .zshrc, posée une seule fois ────────────────────────────────
#
# Cherchée avant d'écrire : relancer le générateur ne doit pas empiler des
# `source` identiques. Et c'est **la seule** chose qu'on écrit dans le fichier
# de l'auteur — tout le reste vit à côté.
LIGNE='[ -f ~/.zont-alias.zsh ] && source ~/.zont-alias.zsh'
if grep -qF '.zont-alias.zsh' "$HOME/.zshrc" 2>/dev/null; then
  echo "  (le .zshrc la charge déjà)"
else
  printf '\n# Les scripts des trois dépôts ONT — voir ONTBibleApp/scripts/engendrer-les-alias.sh\n%s\n' \
    "$LIGNE" >> "$HOME/.zshrc"
  echo "  ligne ajoutée au .zshrc — ouvrir un terminal neuf, ou : source ~/.zshrc"
fi

# ── L'ancien nom, retiré ─────────────────────────────────────────────────────
#
# Un worktree resté sur l'ancien générateur peut le réécrire : on le retire
# donc à chaque passage, pas une seule fois.
ANCIEN="$HOME/.ont-alias.zsh"
if [ -f "$ANCIEN" ] && head -5 "$ANCIEN" | grep -qF 'ENGENDRÉ'; then
  rm -f "$ANCIEN"
  echo "  ancien $ANCIEN retiré"
fi
if grep -qE '^[^#]*\.ont-alias\.zsh' "$HOME/.zshrc" 2>/dev/null; then
  echo "  le .zshrc charge encore ~/.ont-alias.zsh : ligne inerte, à retirer à la main"
fi
