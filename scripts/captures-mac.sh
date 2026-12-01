#!/usr/bin/env bash
#
# Les captures d'écran du Mac, pour l'App Store.
#
#     ./scripts/captures-mac.sh
#
# ## Pourquoi il n'y a pas de simulateur ici
#
# Il n'existe **pas de simulateur macOS** — l'app y tourne nativement. La
# capture est donc celle de la vraie fenêtre, et c'est plus simple que sur
# l'iPhone, pas moins : rien à démarrer, rien à effacer.
#
# ## La taille, qui tombe juste
#
# Apple n'accepte que quatre tailles pour macOS : 1280 × 800, 1440 × 900,
# 2560 × 1600, 2880 × 1800. Une fenêtre de **1440 × 900 points** capturée sur un
# écran Retina rend **2880 × 1800** — une taille acceptée, sans redimensionner
# après coup. Redimensionner coûterait la netteté du texte, qui est tout ce que
# cette app montre.
#
# La fenêtre est posée par un **argument de lancement**, comme `captures.sh` le
# fait pour l'iPhone avec `-ouvrir`. Les deux autres voies sont fermées :
# `osascript` n'a pas l'accessibilité sur cette machine, et les préférences de
# cadre de SwiftUI sont des clés de neuf cents caractères qui portent l'arbre de
# vues entier.
#
# ## Ce que le script refuse de faire
#
# Il ne garde **aucune** capture dont la taille n'est pas exactement celle
# qu'Apple attend. Une image d'une taille voisine est rejetée au téléversement,
# et le découvrir là coûte le trajet entier.
set -euo pipefail

cd "$(dirname "$0")/.."

# La stable compile, la bêta reste sélectionnée — voir ce fichier.
. "$(dirname "$0")/xcode-de-la-chaine.sh"
vert=$'\033[32m'; rouge=$'\033[31m'; gris=$'\033[90m'; fin=$'\033[0m'
echec() { printf '%s✗%s %s\n' "$rouge" "$fin" "$1" >&2; exit 1; }

SORTIE="app/Captures/brut/mac"
TAILLE="1440x900"
ATTENDU_L=2880
ATTENDU_H=1800

# Les mêmes scènes que l'iPhone, pour que la fiche raconte la même chose.
# L'unité montrée est verrouillée : Bereshit 1 porte « Brouillon — en attente de
# validation », honnête dans l'app et mal choisi pour une vitrine.
#
# **La fiche d'intraduisible est en dernier, et ce n'est pas un goût.** Elle
# s'ouvre en feuille par-dessus la lecture, et **ne se ferme pas** quand on
# navigue ailleurs : dans le premier jet, elle était en troisième position et la
# quatrième capture la montrait encore, par-dessus la table du livre. Deux
# captures pour une scène, et la taille était juste dans les deux.
ECRANS=(
  ""                                # le corpus, les 70 livres
  "ont://read/bereshit/bereshit-3"  # la lecture, les trois niveaux
  "ont://read/bereshit"             # la table d'un livre
  # Le demi-anneau est signifiant depuis le 16 septembre 2026 : la clé du
  # glossaire est « ʾelohim », plus « elohim » — l'ancienne URL ouvrait la
  # feuille « Terme non documenté », et la vitrine l'a montrée sans rougir.
  # U+02BE s'écrit %CA%BE dans une URL.
  "ont://term/%CA%BEelohim"         # une fiche d'intraduisible — en dernier
)

TRAVAIL=$(mktemp -d)
trap 'rm -rf "$TRAVAIL"' EXIT

# ── Le repéreur de fenêtre
#
# `System Events` est muet ici — l'accessibilité est refusée à `osascript` — et
# le serveur de fenêtres, lui, répond toujours.
#
# **`.optionAll` et non `.optionOnScreenOnly`.** Le second ne rend que les
# fenêtres de l'**espace courant** : le 28 novembre 2026, l'auteur travaillait
# dans une app en plein écran — donc sur un autre Space — et le repéreur n'a
# rien trouvé pendant vingt secondes, sur une fenêtre pourtant posée à
# 1440 × 900. Le script a conclu « Stage Manager l'a peut-être garée » : un
# diagnostic faux, et une vitrine qui dépendait de l'écran que l'auteur
# regardait. `screencapture -l` atteint la fenêtre hors-espace sans rien
# demander — c'était le repérage, pas la capture, qui était lié au Space.
#
# **Le prix de `.optionAll`, et comment il se paie.** Il rend aussi des
# fenêtres fantômes — quatre de 2056 × 39, la barre de titre seule — qui
# passaient le seul contrôle de largeur. On exige donc **les deux dimensions** :
# un fantôme échoue par la hauteur, et la vignette de Stage Manager (124 × 130),
# qui est le motif historique de ce contrôle, échoue par les deux.
cat > "$TRAVAIL/fenetre.swift" <<'SWIFT'
import CoreGraphics
import Foundation
let liste = CGWindowListCopyWindowInfo(
    [.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for f in liste {
    guard let nom = f[kCGWindowOwnerName as String] as? String, nom.contains("Bible") else { continue }
    let b = f[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
    let l = Int(b["Width"] ?? 0), h = Int(b["Height"] ?? 0)
    guard l >= 1400, h >= 850 else { continue }
    print("\(f[kCGWindowNumber as String] as? Int ?? -1)\t\(l)\t\(h)")
    break
}
SWIFT
swiftc -O "$TRAVAIL/fenetre.swift" -o "$TRAVAIL/fenetre" 2>/dev/null || echec "le repéreur ne compile pas"

# **On attend une géométrie plausible, on ne dort pas un temps fixe.**
#
# Stage Manager rend une fenêtre garée comme une **vignette en perspective** de
# 124 × 130, et `CGWindowList` rapporte la vignette comme si c'était la fenêtre.
# Une capture prise à ce moment-là est nette, de la bonne forme, et fausse. Ça a
# coûté une heure le 31 août 2026.
attendre_la_fenetre() {
    local i ligne largeur
    for i in $(seq 1 20); do
        sleep 1
        ligne=$("$TRAVAIL/fenetre" 2>/dev/null || true)
        largeur=$(printf '%s' "$ligne" | cut -f2)
        if [ -n "$largeur" ] && [ "$largeur" -ge 1400 ]; then
            printf '%s' "$ligne"; return 0
        fi
    done
    return 1
}

# **Le choix de l'app se dit en entier, pas par son nom de fichier.**
#
# Sans chemin passé en argument, on prend la plus récente — et toutes
# s'appellent « La Bible ONT.app ». La trace disait donc le nom, qui est le
# même pour toutes, et taisait le **dossier de build**, qui est la seule chose
# qui les distingue. Deux `DerivedData` sur la machine, et la vitrine aurait
# montré une compilation d'hier sans que rien ne l'indique.
#
# Même famille que le repéreur de fenêtre ci-dessus, et que le `sim.sh` du
# site, trouvé le même soir : **l'instrument qui choisit la cible doit dire ce
# qu'il a choisi**, sinon la vérification porte sur le geste et jamais sur la
# désignation.
APP="${1:-}"
if [ -z "$APP" ]; then
  LISTE="$(ls -dt ~/Library/Developer/Xcode/DerivedData/ONT-*/Build/Products/Debug/*.app 2>/dev/null || true)"
  APP="${LISTE%%$'\n'*}"
  AUTRES=$(printf '%s\n' "$LISTE" | grep -c . || true)
  [ "${AUTRES:-0}" -gt 1 ] && printf '%s⚠ %s compilations candidates — on prend la plus récente%s\n' \
    "$gris" "$AUTRES" "$fin" >&2
fi
[ -n "$APP" ] && [ -d "$APP" ] || echec "app introuvable — compiler ONTMac, ou passer un chemin"

XCODE=$(xcodebuild -version)
echo "${gris}→ ${XCODE%%$'\n'*}  ·  fenêtre $TAILLE${fin}"
echo "${gris}  $APP${fin}"

pkill -f "La Bible ONT" 2>/dev/null || true
sleep 2
rm -rf "$SORTIE" && mkdir -p "$SORTIE"

# **`-tab bible` : la première scène ne dépend plus de l'onglet restauré.**
#
# La scène 1 n'a pas de cible `ont://` — elle montre le corpus, c'est-à-dire
# l'onglet Bible au repos. Or l'app restaure le dernier onglet quitté
# (`UserDefaults`, clé `tab`) : le 17 septembre 2026, la vitrine a montré le
# squelette de Chuqqot, vide, parce que c'était le dernier écran d'une session
# de travail. `UserDefaults.standard` lit les arguments de lancement comme
# domaine prioritaire — le même mécanisme que `-tailleDeCapture` — donc la
# clé se force ici, sans toucher ni au code ni aux préférences du bac à sable.
# **Et le lecteur est neuf.** `-tab` ne suffisait pas : il vit dans
# `UserDefaults`, que les arguments de lancement dominent — mais le thème, la
# position et le réglage « français reçu » viennent de `lecteur.json`, qu'aucun
# argument n'atteint. Mes affiches disaient donc « Parashiot » quand celles de
# l'iPhone disaient « Chapitres » : elles portaient le réglage de la machine.
#
# On ne peut pas effacer ce conteneur — c'est le vrai lecteur de l'auteur, avec
# ses surlignages. On **pointe ailleurs** : `-lecteurJetable` envoie le store
# dans un dossier temporaire, et la vitrine montre ce qu'un lecteur neuf voit.
LECTEUR_JETABLE="$TRAVAIL/lecteur-neuf"
mkdir -p "$LECTEUR_JETABLE"
# **Et les deux registres.** Décision de l'auteur du 28 novembre 2026 : la
# vitrine montre le nom de l'ONT puis le français reçu entre parenthèses —
# « les Réalités voilées (Écrits apocalyptiques) ». C'est un **troisième état
# interne**, que seul ce script emploie : le réglage « Le français reçu » garde
# ses deux états et son office entier, et le lecteur voit exactement ce qu'il
# voyait. Il porte sur les noms de corpus et de modes, jamais sur la
# numérotation — les lignes restent « Chapitre 1 … 7 ».
# **Et le corpus du bundle.** Le disque recouvre le bundle, et la garde
# d'estampille ne le rattrape pas quand le changement vient du pipeline : le
# 1er décembre 2026, la vitrine a montré l'ancienne glose de Besorot avec un
# bundle qui portait la nouvelle. Voir `Composition.swift`.
open -a "$APP" --args -tailleDeCapture "$TAILLE" -tab bible \
  -lecteurJetable "$LECTEUR_JETABLE" -les-deux-registres -corpusDuBundle
LIGNE=$(attendre_la_fenetre) || echec "la fenêtre n'atteint pas $TAILLE — Stage Manager l'a peut-être garée"

# **L'écran de lancement doit avoir fini.** La fenêtre atteint sa taille avant
# que la montagne du démarrage ne s'efface : le premier jet a capturé le splash
# en croyant capturer le corpus. La fenêtre était de la bonne taille, et l'image
# ne montrait pas l'app.
echo "${gris}  l'écran de lancement s'efface…${fin}"
sleep 6

i=0
for cible in "${ECRANS[@]}"; do
  i=$((i + 1))
  if [ -n "$cible" ]; then
    open -a "$APP" "$cible"
  else
    open -a "$APP"
  fi
  LIGNE=$(attendre_la_fenetre) || echec "fenêtre perdue avant la capture $i"
  ID=$(printf '%s' "$LIGNE" | cut -f1)
  # Une seconde de plus : la navigation est animée, et une capture prise au
  # milieu montre deux écrans superposés.
  sleep 2

  F="$SORTIE/$(printf '%02d' $i).png"
  screencapture -o -x -l "$ID" "$F" || echec "capture $i impossible"

  L=$(sips -g pixelWidth "$F" | tail -1 | awk '{print $2}')
  H=$(sips -g pixelHeight "$F" | tail -1 | awk '{print $2}')
  if [ "$L" != "$ATTENDU_L" ] || [ "$H" != "$ATTENDU_H" ]; then
    rm -f "$F"
    echec "capture $i rendue en ${L}×${H}, attendu ${ATTENDU_L}×${ATTENDU_H} — rien n'est gardé"
  fi
  printf '  %s  %s×%s  %s\n' "$(basename "$F")" "$L" "$H" "${cible:-le corpus}"
done

pkill -f "La Bible ONT" 2>/dev/null || true

printf '%s✓%s %s captures brutes dans %s\n' "$vert" "$fin" "$i" "$SORTIE"

# **Ce qu'on téléverse n'est pas ce qu'on vient de prendre.** Une capture nue
# arrive en vignette dans la fiche, où l'interface n'est plus lisible.
# `vitrine.py` en fait des affiches — marque, accroche, phrase — et c'est le
# même script que pour l'iPhone, pour que les deux fiches se ressemblent.
echo "→ les affiches"
./scripts/vitrine.py

cat <<TEXTE

${gris}  Les regarder avant de les téléverser : la taille est vérifiée, le contenu
  non. Une bannière de vault, une carte d'actions ouverte ou un verset
  sélectionné passeraient ce contrôle sans un mot.

      qlmanage -p app/Captures/mac/*.png

  Puis, pour les poser sur la fiche :

      cd .github/scripts && PLATEFORME=MAC_OS python3 fiche.py --captures${fin}
TEXTE
