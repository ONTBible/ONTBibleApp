#!/usr/bin/env bash
#
# Les captures d'écran du Mac, pour l'App Store.
#
#     ./scripts/captures-mac.sh                    [chemin/vers/La Bible ONT.app]
#     ./scripts/captures-mac.sh --vm [--voir]      [chemin/vers/La Bible ONT.app]
#
# ## `--vm` : capturer sans prendre l'écran de l'auteur
#
# Sans option, chaque scène passe par `open -a`, qui **active** l'app : elle
# passe devant, prend le focus, et l'auteur perd la main pendant toute la
# série. L'iPhone n'a pas ce défaut — `simctl` capture un appareil qui n'est
# pas son écran.
#
# `--vm` rend la même chose au Mac : tout se joue dans une machine virtuelle
# Tart, sans fenêtre (`--no-graphics`). Le focus est volé… dans la VM.
# **Le focus appartient à un écran ; deux écrans, deux focus.**
#
# `--voir` ouvre en plus le Partage d'écran sur la VM, pour regarder la série
# se faire. Sans lui, le script dit seulement la commande : on regarde si l'on
# veut, et fermer la fenêtre n'interrompt rien — la capture se prend dans la
# VM, pas dans la fenêtre qui la montre.
#
# Les pièges, levés le 9 décembre 2026, et chacun a sa ligne plus bas :
#
#   - **aucun `osascript` dans la VM.** Il y ouvre une alerte d'autorisation
#     (« contrôler System Events ») que personne ne voit, et la commande pend ;
#   - **l'écran se règle de l'intérieur, à chaque fois.** `tart set --display`
#     laisse l'invité en 1024 × 768, où une fenêtre de 1440 × 900 ne tient pas ;
#     et le Partage d'écran en « résolution dynamique » le redimensionne.
#     `displayplacer` le repose en 1920 × 1200 HiDPI, d'où les 2880 × 1800 ;
#   - **la build `Apple Development` refuse d'y démarrer** — `amfid : No
#     matching profile found`, la VM n'est pas un appareil du profil. On
#     re-signe **la copie de la VM** en ad-hoc. La build de l'hôte, le
#     certificat et le compte développeur ne sont pas touchés ; ce qui manque
#     alors (trousseau, connexion Apple) ne sert pas à un lecteur jetable.
#
# La VM vient de `brew install openai/tools/tart` et vit sur le SSD :
#
#     TART_HOME=/Volumes/Workspace/VMs/tart     ONT_VM=mac-premier-lancement
#
# Si elle est éteinte, le script l'allume, et l'éteint en partant.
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

MODE=hote; VOIR=0
while [ $# -gt 0 ]; do
  case "$1" in
    --vm)   MODE=vm; shift ;;
    --voir) VOIR=1; shift ;;
    *)      break ;;
  esac
done
[ "$VOIR" = 1 ] && [ "$MODE" != vm ] && echec "--voir n'a de sens qu'avec --vm"

export TART_HOME="${TART_HOME:-/Volumes/Workspace/VMs/tart}"
VM="${ONT_VM:-mac-premier-lancement}"
# Le dossier de travail **dans** la VM. Un seul, réutilisé : la VM est jetable,
# mais pas au point d'y empiler une app par série.
ICI_VM="/tmp/ont-captures"
dans_la_vm() { tart exec "$VM" "$@"; }

SORTIE="app/Captures/brut/mac"
TAILLE="1440x900"
ATTENDU_L=2880
ATTENDU_H=1800

# Les mêmes scènes que l'iPhone, pour que la fiche raconte la même chose.
# L'unité montrée est verrouillée : Bereshit 1 porte « Brouillon — en attente de
# validation », honnête dans l'app et mal choisi pour une vitrine.
#
# **L'app est relancée à chaque scène.** La fiche d'intraduisible s'ouvre en
# feuille par-dessus la lecture et **ne se ferme pas** quand on navigue
# ailleurs : la capture suivante la montrait encore, ou saisissait la feuille
# au lieu de la fenêtre (2824 × 1764, le 30 décembre 2026).
# Les scènes de `captures.sh`, dans le même ordre, **moins « Récents »** : sur
# le Mac, ni la barre latérale ni le menu n'y mènent. `vitrine.py` le sait
# (`SCENES`) et apparie les affiches par numéro : 01, 02, 03, puis le chantier
# ouvert en 04 et le Temple en 05.
ECRANS=(
  "ont://read/bereshit/bereshit-3"  # la lecture, les trois niveaux
  # La clé du glossaire porte son demi-anneau, U+02BE — %CA%BE dans une URL.
  "ont://term/%CA%BEelohim"         # une fiche d'intraduisible
  "ont://onglet/lexicon"            # le lexique, hébreu et grec
  "ont://read/bereshit"             # le chantier ouvert
  "ont://read/bereshit/bereshit-1"  # l'affiche du Temple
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
    let x = Int(b["X"] ?? 0), y = Int(b["Y"] ?? 0)
    print("\(f[kCGWindowNumber as String] as? Int ?? -1)\t\(l)\t\(h)\t\(x)\t\(y)")
    break
}
SWIFT
# **`-target … macos15` : le repéreur doit tourner dans la VM.** Compilé sans
# cible, il vise la version de l'hôte — une bêta plus récente que l'invité — et
# l'invité refuse de le charger. 15 est aussi le plancher d'ONTMac.
swiftc -O -target arm64-apple-macos15 "$TRAVAIL/fenetre.swift" -o "$TRAVAIL/fenetre" 2>/dev/null \
  || echec "le repéreur ne compile pas"

# ── La molette
#
# La page du Temple s'ouvre sur son titre, et une affiche ne montre que le haut
# de l'écran : sans défiler, aucun verset. **Dans la VM seulement** — sur l'hôte,
# ces événements déplaceraient la souris de qui travaille.
cat > "$TRAVAIL/molette.swift" <<'SWIFT'
import CoreGraphics
import Foundation
guard CGPreflightPostEventAccess() else {
    FileHandle.standardError.write(Data("molette : pas le droit d'envoyer des événements\n".utf8))
    exit(3)
}
let arguments = CommandLine.arguments.dropFirst().compactMap { Int($0) }
guard arguments.count == 3 else { exit(2) }
func moveMouse(to point: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
            mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(300_000)
}
moveMouse(to: CGPoint(x: arguments[0], y: arguments[1]))
var remaining = Int32(arguments[2])
while remaining > 0 {
    let step = min(remaining, 40)
    CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
            wheel1: -step, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
    remaining -= step
    usleep(30_000)
}
// Hors de la fenêtre : un survol allumerait une ligne sur la capture.
moveMouse(to: CGPoint(x: 1900, y: 1180))
SWIFT
swiftc -O -target arm64-apple-macos15 "$TRAVAIL/molette.swift" -o "$TRAVAIL/molette" 2>/dev/null \
  || echec "la molette ne compile pas"

# Les trois gestes qui touchent un écran, et l'écran qu'ils touchent.
reperer() {
  if [ "$MODE" = vm ]; then dans_la_vm "$ICI_VM/fenetre"; else "$TRAVAIL/fenetre"; fi
}
ouvrir() {
  if [ "$MODE" = vm ]; then dans_la_vm open -a "$APP_LANCEE" "$@"; else open -a "$APP_LANCEE" "$@"; fi
}
fermer_l_app() {
  if [ "$MODE" = vm ]; then dans_la_vm pkill -f "La Bible ONT" 2>/dev/null || true
  else pkill -f "La Bible ONT" 2>/dev/null || true; fi
}
capturer() {  # $1 = identifiant de fenêtre, $2 = fichier de l'hôte
  if [ "$MODE" = vm ]; then
    dans_la_vm screencapture -o -x -l "$1" "$ICI_VM/capture.png" \
      && dans_la_vm cat "$ICI_VM/capture.png" > "$2"
  else
    screencapture -o -x -l "$1" "$2"
  fi
}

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
        ligne=$(reperer 2>/dev/null || true)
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
  # `dd-ont-mac` est le dossier de `lancer-sur-le-mac.sh`. Il manquait ici : le
  # 9 décembre 2026, la seule ONTMac compilée de la machine y était, et ce
  # script répondait « app introuvable ».
  LISTE="$(ls -dt ~/Library/Developer/Xcode/DerivedData/ONT-*/Build/Products/Debug/*.app \
    "${TMPDIR:-/tmp}"/dd-ont-mac/Build/Products/Debug/*.app 2>/dev/null || true)"
  APP="${LISTE%%$'\n'*}"
  AUTRES=$(printf '%s\n' "$LISTE" | grep -c . || true)
  [ "${AUTRES:-0}" -gt 1 ] && printf '%s⚠ %s compilations candidates — on prend la plus récente%s\n' \
    "$gris" "$AUTRES" "$fin" >&2
fi
[ -n "$APP" ] && [ -d "$APP" ] || echec "app introuvable — compiler ONTMac, ou passer un chemin"

XCODE=$(xcodebuild -version)
echo "${gris}→ ${XCODE%%$'\n'*}  ·  fenêtre $TAILLE${fin}"
echo "${gris}  $APP${fin}"

APP_LANCEE="$APP"
ALLUMEE_ICI=0
if [ "$MODE" = vm ]; then
  command -v tart >/dev/null || echec "tart absent — brew trust openai/tools && brew install openai/tools/tart"
  # Le SSD débranché ressemble à une VM effacée : le dire, ne rien recréer.
  [ -d "$TART_HOME" ] || echec "$TART_HOME introuvable — le SSD Workspace est-il branché ?"
  tart get "$VM" >/dev/null 2>&1 || echec "VM « $VM » introuvable dans $TART_HOME"

  if ! dans_la_vm true 2>/dev/null; then
    echo "${gris}  la VM s'allume, sans fenêtre…${fin}"
    tart run "$VM" --no-graphics >/dev/null 2>&1 &
    ALLUMEE_ICI=1
    for _ in $(seq 1 60); do dans_la_vm true 2>/dev/null && break; sleep 3; done
    dans_la_vm true 2>/dev/null || echec "la VM ne répond pas après trois minutes"
  fi
  restore_keyboard_mode() {
    if [ -n "$KEYBOARD_MODE" ]; then
      dans_la_vm defaults write -g AppleKeyboardUIMode -int "$KEYBOARD_MODE" >/dev/null 2>&1 || true
    else
      dans_la_vm defaults delete -g AppleKeyboardUIMode >/dev/null 2>&1 || true
    fi
  }
  # Ce que le script a allumé, il l'éteint — et seulement ça : une VM trouvée
  # allumée est celle de quelqu'un, peut-être de l'auteur qui la regarde.
  trap 'rm -rf "$TRAVAIL"; [ "$ALLUMEE_ICI" = 1 ] && tart stop "$VM" >/dev/null 2>&1; true' EXIT

  # L'écran, reposé à chaque série : voir l'en-tête. `res:… scaling:on` choisit
  # le mode HiDPI, celui où un point vaut deux pixels.
  DP=/opt/homebrew/bin/displayplacer
  dans_la_vm test -x "$DP" || dans_la_vm /opt/homebrew/bin/brew install -q displayplacer >/dev/null \
    || echec "displayplacer ne s'installe pas dans la VM"
  ECRAN=$(dans_la_vm "$DP" list | awk '/^Persistent screen id:/ {print $4; exit}')
  dans_la_vm "$DP" "id:$ECRAN res:1920x1200 scaling:on" >/dev/null 2>&1 || true
  dans_la_vm mkdir -p "$ICI_VM"
  dans_la_vm screencapture -x "$ICI_VM/ecran.png"
  LARGEUR_ECRAN=$(dans_la_vm sips -g pixelWidth "$ICI_VM/ecran.png" | tail -1 | awk '{print $2}')
  [ "$LARGEUR_ECRAN" = 3840 ] || echec "l'écran de la VM fait ${LARGEUR_ECRAN} px de large, attendu 3840 (1920 pt HiDPI)"

  # L'app, copiée puis re-signée en ad-hoc — voir l'en-tête. `tar` par le
  # canal de l'agent : pas de dossier partagé, donc pas de redémarrage.
  fermer_l_app
  dans_la_vm rm -rf "$ICI_VM/La Bible ONT.app" "$ICI_VM/app.tgz"
  # **Par morceaux de 8 Mo.** Le canal de `tart exec -i` (tart 2.43) tombe
  # au-delà d'une quinzaine de Mo d'entrée — « Transport became inactive ».
  # Mesuré le 24 décembre 2026 : 15 Mo passent, 40 Mo tombent, et l'app pèse
  # 36 Mo. D'un seul tenant, la copie échouait à chaque série.
  tar -C "$(dirname "$APP")" -czf "$TRAVAIL/app.tgz" "$(basename "$APP")"
  (cd "$TRAVAIL" && split -b 8m app.tgz morceau.)
  for MORCEAU in "$TRAVAIL"/morceau.*; do
    tart exec -i "$VM" sh -c "cat >> '$ICI_VM/app.tgz'" < "$MORCEAU" \
      || echec "copie de l'app dans la VM impossible ($(basename "$MORCEAU"))"
  done
  dans_la_vm tar -xzf "$ICI_VM/app.tgz" -C "$ICI_VM" || echec "l'app ne se décompresse pas dans la VM"
  dans_la_vm rm -f "$ICI_VM/app.tgz"
  APP_LANCEE="$ICI_VM/$(basename "$APP")"
  dans_la_vm rm -f "$APP_LANCEE/Contents/embedded.provisionprofile"
  dans_la_vm codesign --force --deep --sign - "$APP_LANCEE" 2>/dev/null \
    || echec "la re-signature ad-hoc a échoué dans la VM"
  tart exec -i "$VM" sh -c "cat > '$ICI_VM/fenetre' && chmod +x '$ICI_VM/fenetre'" < "$TRAVAIL/fenetre"
  tart exec -i "$VM" sh -c "cat > '$ICI_VM/molette' && chmod +x '$ICI_VM/molette'" < "$TRAVAIL/molette"
  # La navigation clavier complète entoure d'un anneau le premier bouton de la
  # barre d'outils : relevé sur deux affiches le 30 décembre 2026.
  # Remis en sortant : la VM sert aussi à d'autres.
  KEYBOARD_MODE=$(dans_la_vm defaults read -g AppleKeyboardUIMode 2>/dev/null || true)
  trap 'restore_keyboard_mode; rm -rf "$TRAVAIL"; [ "$ALLUMEE_ICI" = 1 ] && tart stop "$VM" >/dev/null 2>&1; true' EXIT
  dans_la_vm defaults write -g AppleKeyboardUIMode -int 0

  IP=$(tart ip "$VM" 2>/dev/null || true)
  if [ "$VOIR" = 1 ] && [ -n "$IP" ]; then
    open "vnc://admin:admin@$IP"
  elif [ -n "$IP" ]; then
    echo "${gris}  pour regarder : open vnc://admin:admin@$IP  (sans « résolution dynamique »)${fin}"
  fi
fi

fermer_l_app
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
# Dans la VM, le lecteur jetable est un dossier de la VM — l'app n'y voit pas
# le disque de l'hôte. Vidé à chaque série, pour rester neuf.
if [ "$MODE" = vm ]; then
  LECTEUR_JETABLE="$ICI_VM/lecteur-neuf"
  dans_la_vm rm -rf "$LECTEUR_JETABLE"
  dans_la_vm mkdir -p "$LECTEUR_JETABLE"
fi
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
# **Et l'interface en français, imposée.** Depuis les sept langues (10 décembre
# 2026), l'app suit la langue du système — et la VM est en anglais : le
# 24 décembre, la série a rendu « Resume / Lexicon / You » à côté du texte
# français. La langue de l'hôte n'y aurait rien changé non plus ; la vitrine
# ne doit dépendre d'aucune des deux.
# L'app, relancée sur un lecteur vidé, puis garni si un dossier est donné.
launch_app() {  # $1 = dossier de fichiers à poser dans le lecteur jetable, ou rien
  local f
  fermer_l_app
  sleep 2
  if [ "$MODE" = vm ]; then
    dans_la_vm rm -rf "$LECTEUR_JETABLE"
    dans_la_vm mkdir -p "$LECTEUR_JETABLE"
  else
    rm -rf "$LECTEUR_JETABLE" && mkdir -p "$LECTEUR_JETABLE"
  fi
  for f in ${1:+"$1"/*.json}; do
    if [ "$MODE" = vm ]; then
      tart exec -i "$VM" sh -c "cat > '$LECTEUR_JETABLE/$(basename "$f")'" < "$f"
    else
      cp "$f" "$LECTEUR_JETABLE/"
    fi
  done
  ouvrir --args -tailleDeCapture "$TAILLE" -tab bible \
    -lecteurJetable "$LECTEUR_JETABLE" -les-deux-registres -corpusDuBundle \
    -AppleLanguages '(fr)' -AppleLocale fr_FR
  LIGNE=$(attendre_la_fenetre) || echec "la fenêtre n'atteint pas $TAILLE — Stage Manager l'a peut-être garée"
  # **L'écran de lancement doit avoir fini.** La fenêtre atteint sa taille avant
  # que la montagne du démarrage ne s'efface : le premier jet a capturé le
  # splash en croyant capturer le corpus.
  echo "${gris}  l'écran de lancement s'efface…${fin}"
  sleep 6
}

# Le Temple : mystique, niveau 1 seul, au grand corps — `scripts/captures-temple/`.
TEMPLE_SCENE=5
# De combien défiler pour que le premier verset monte sous la barre d'outils.
TEMPLE_SCROLL=384
launch_app

i=0
for cible in "${ECRANS[@]}"; do
  i=$((i + 1))
  case "$i" in
    1) ;;  # déjà lancée, juste au-dessus
    "$TEMPLE_SCENE") launch_app scripts/captures-temple ;;
    *) launch_app ;;
  esac
  # Une scène sans lien est l'écran d'ouverture : le relancement suffit.
  if [ -n "$cible" ]; then
    ouvrir "$cible"
  fi
  LIGNE=$(attendre_la_fenetre) || echec "fenêtre perdue avant la capture $i"
  ID=$(printf '%s' "$LIGNE" | cut -f1)
  # Une seconde de plus : la navigation est animée, et une capture prise au
  # milieu montre deux écrans superposés.
  # Six et non deux : le lexique fait paraître ses lignes une à une.
  sleep 6
  if [ "$i" = "$TEMPLE_SCENE" ]; then
    if [ "$MODE" = vm ]; then
      X=$(printf '%s' "$LIGNE" | cut -f4); Y=$(printf '%s' "$LIGNE" | cut -f5)
      dans_la_vm "$ICI_VM/molette" $((X + 850)) $((Y + 500)) "$TEMPLE_SCROLL" \
        || echec "la page du Temple ne défile pas"
      sleep 4  # la barre de défilement s'efface
    else
      printf '%s⚠ sans --vm, la page du Temple n'"'"'est pas défilée%s\n' "$rouge" "$fin" >&2
    fi
  fi

  F="$SORTIE/$(printf '%02d' $i).png"
  capturer "$ID" "$F" || echec "capture $i impossible"

  L=$(sips -g pixelWidth "$F" | tail -1 | awk '{print $2}')
  H=$(sips -g pixelHeight "$F" | tail -1 | awk '{print $2}')
  if [ "$L" != "$ATTENDU_L" ] || [ "$H" != "$ATTENDU_H" ]; then
    rm -f "$F"
    echec "capture $i rendue en ${L}×${H}, attendu ${ATTENDU_L}×${ATTENDU_H} — rien n'est gardé"
  fi
  printf '  %s  %s×%s  %s\n' "$(basename "$F")" "$L" "$H" "${cible:-le corpus}"
  ./scripts/check-capture-text.swift "$F" || echec "capture $i à refuser"
done

fermer_l_app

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

      gh workflow run fiche.yml -f plateforme=MAC_OS -f captures=true${fin}
TEXTE
