#!/usr/bin/env bash

# Les captures d'écran pour l'App Store.
#
#     ./scripts/captures.sh
#
# ## Pourquoi un script et pas quelques captures à la main
#
# Une capture reprise à la main après chaque changement visuel finit par montrer
# une version qui n'existe plus : on refait celle qui saute aux yeux, on oublie
# les trois autres, et la fiche de l'App Store devient un collage de trois
# époques. Ici, une commande les refait toutes.
#
# ## Les deux tailles qu'Apple exige
#
# | simulateur | taille | pourquoi |
# |---|---|---|
# | `ONT Pro Max` | 1320 × 2868 | obligatoire ; Apple redimensionne pour les écrans plus petits |
# | `ONT iPadOS` | 2064 × 2752 | obligatoire, l'app visant `TARGETED_DEVICE_FAMILY: "1,2"` |
#
# Ce sont les simulateurs de la machine, réutilisés et démarrés au besoin — pas
# des jetables créés à côté. `ONT` n'y figure pas : c'est un iPhone 17 Pro, il
# rend 1206 × 2622, et l'App Store refuse cette taille. `scripts/simulateur.py`
# le vérifie sur une vraie capture avant que rien ne soit construit.
#
# ## Comment l'app est conduite
#
# Par l'argument de lancement `-ouvrir`, pas par `simctl openurl`.
#
# La différence n'est pas cosmétique : un lien ouvert de l'extérieur déclenche
# une confirmation système — « Open in "La Bible ONT"? » — que `simctl` ne sait
# pas taper, et qui se retrouve au milieu de la capture. Pire, elle **survit aux
# relancements** : elle appartient à SpringBoard, pas à l'app, et il faut
# effacer le simulateur pour s'en débarrasser.
#
# L'argument de lancement, lui, passe par `openLaunchArgumentURL` et n'ouvre
# aucun dialogue.

set -euo pipefail

cd "$(dirname "$0")/.."

# **La stable compile ici aussi — mais pour le simulateur seulement.**
#
# Les trois simulateurs de captures tournent en **iOS 27.0**, que la stable
# sait servir. L'iPhone de l'auteur, lui, est en **27.2** : c'est pourquoi
# `lancer-sur-iphone.sh` reste sur la bêta, et le dit chez lui.
#
# Ce qui se joue ici est la divergence de la #216 — l'init synthétisée d'une
# struct `private` à clôture `@ViewBuilder` compilait en bêta et rougissait en
# stable. Une campagne de captures qui compile en bêta peut donc réussir sur
# une app que la CI refusera.
. "$(dirname "$0")/xcode-de-la-chaine.sh"

SORTIE="app/Captures/brut"
BUNDLE="com.labibleont.ONT"

# Les cinq scènes, dans l'ordre des affiches de `vitrine.py`. Toutes se posent
# par arguments de lancement : rien à toucher, donc rien qui dépende d'un doigt.
#
# L'unité montrée est **verrouillée** : un brouillon porte sa mention dans l'app,
# honnête là et mal choisie pour une vitrine.
ECRANS=(
  "-ouvrir ont://read/bereshit/bereshit-3"  # la lecture, les trois niveaux
  "-ouvrir ont://term/%CA%BEelohim"         # une fiche d'intraduisible
  "-ongletInitial lexicon"                  # le lexique, hébreu et grec
  "-ongletInitial recents"                  # les onglets de Récents, en sombre
  "-ouvrir ont://read/bereshit"             # le chantier ouvert
  "-ouvrir ont://read/bereshit/bereshit-1"  # l'affiche du Temple, défilée
)
# La scène qui part d'un lecteur garni, `scripts/captures-lecteur/`.
SEEDED_SCENE=4
# L'affiche du Temple : mystique, niveau 1 seul, au plus grand corps du curseur
# (28), pour que le verset 1 se lise encore en vignette. La page est défilée
# pour que ce verset commence sous la barre du haut.
TEMPLE_SCENE=6
# La distance de défilement, en points. 440 est mesurée sur l'iPhone 6,9 ; les
# autres sont à vérifier à l'œil après chaque passe.
TEMPLE_SCROLL_IPHONE=440
TEMPLE_SCROLL_IPAD=456
TEMPLE_SCROLL_DUO=360

# Ce que chaque lancement pose : le corpus du paquet et lui seul, les deux noms,
# aucune demande système (`-les-deux-registres` la fait taire), et le français.
COMMON_ARGS=(-corpusDuBundle -les-deux-registres
  -AppleLanguages "(fr)" -AppleLocale fr_FR)

etape() { printf '\n\033[1m── %s\033[0m\n' "$1"; }

# Le simulateur des captures — **le tien**, pas un jetable.
#
# ## Pourquoi on réutilise les simulateurs nommés
#
# Le script créait « Captures 6.9 » et « Captures 13 » à côté de `ONT` et
# `ONT iPadOS`, qui existaient déjà et servaient au développement. Deux
# appareils de plus par machine, chacun avec son conteneur de plusieurs
# gigaoctets, pour rendre exactement ce que les tiens rendent.
#
# On prend donc les tiens, et on les démarre s'ils sont éteints.
#
# ## Pourquoi on vérifie quand même la taille de la dalle
#
# Parce qu'un nom ne dit pas une résolution. `ONT` est un iPhone 17 Pro : il
# rend 1206 × 2622, quand l'emplacement 6,9″ de l'App Store n'accepte que
# 1320 × 2868. Une capture à la mauvaise taille est refusée au téléversement,
# à la fin d'une chaîne de plusieurs minutes — ou pire, passe et déforme la
# vitrine.
#
# La mesure est prise sur une **vraie capture**, la seule qui ne puisse pas
# mentir là où un nom de type d'appareil peut tromper. Et elle est prise
# **avant** de rien construire : c'est la leçon des trois pannes précédentes,
# ce qui n'est pas vérifié tôt se découvre tard et à l'aveugle.
# L'UUID d'un ecran, trouve PAR SA TAILLE.
#
# **Les UUID d'ecran changent a chaque demarrage du simulateur.** Mesure le
# 3 decembre 2026 sur l'iPhone Duo : l'ecran interne etait `21386CFC-…`, puis
# `7ADABAC6-…` apres un simple redemarrage. Un script qui code l'UUID en dur
# marche une fois et ment ensuite.
#
# On enumere donc a chaque appel, et on apparie sur la taille — qui, elle, ne
# bouge pas. `Display class: 0` ecarte les ports de capture et de miroir, qui
# annoncent des tailles fantaisistes (7680 x 4320, 720 x 480).
ecran_par_taille() {
  local sim="$1" l="$2" h="$3"
  xcrun simctl io "$sim" enumerate 2>/dev/null | python3 -c "
import sys, re
L, H = sys.argv[1], sys.argv[2]
for bloc in sys.stdin.read().split('Port:'):
    u = re.search(r'UUID: ([0-9A-Fa-f-]+)', bloc)
    w = re.search(r'Default width: (\\d+)', bloc)
    t = re.search(r'Default height: (\\d+)', bloc)
    c = re.search(r'Display class: (\\d+)', bloc)
    if u and w and t and c and c.group(1) == '0' and w.group(1) == L and t.group(1) == H:
        print(u.group(1)); break
" "$l" "$h"
}

simulateur() {
  python3 "$(dirname "$0")/simulateur.py" "$1" "$2" "$3"
}

# `simctl` ne sait pas faire défiler : cette scène-là passe par une épreuve
# d'interface, `StoreShotTests`, qui glisse puis écrit l'image.
shoot_scrolled_page() {
  local sim="$1" output="$2" reader_dir distance
  case "$3" in
    ipad-13) distance=$TEMPLE_SCROLL_IPAD ;;
    iphone-duo) distance=$TEMPLE_SCROLL_DUO ;;
    *) distance=$TEMPLE_SCROLL_IPHONE ;;
  esac
  reader_dir=$(mktemp -d "$SCRATCH_DIRS/lecteur.XXXXXX")
  local reader_settings=scripts/captures-temple
  [ -d "$reader_settings-$3" ] && reader_settings="$reader_settings-$3"
  cp "$reader_settings"/*.json "$reader_dir/"
  rm -f "$output"
  TEST_RUNNER_ONT_SHOT_PATH="$output" \
  TEST_RUNNER_ONT_SHOT_READER="$reader_dir" \
  TEST_RUNNER_ONT_SHOT_SCROLL="$distance" \
    xcodebuild test -project app/ONT.xcodeproj -scheme ONTUITests \
      -destination "id=$sim" -derivedDataPath /tmp/ont-captures-dd \
      -only-testing:ONTUITests/StoreShotTests >"$SCRATCH_DIRS/defile.log" 2>&1 \
    || { tail -20 "$SCRATCH_DIRS/defile.log"; return 1; }
  # Une épreuve sautée réussit sans rien écrire : c'est le fichier qui fait foi.
  [ -f "$output" ] || { echo "  ✗ la page défilée n'a pas été écrite"; return 1; }
  echo "  $output"
  ./scripts/check-capture-text.swift "$output"
}

# Sur une machine partagée : `CAPTURE_MAX_LOAD=100` retient chaque appareil
# tant que la charge à une minute dépasse ce seuil. Sans la variable, rien
# n'attend.
wait_for_load() {
  [ -n "${CAPTURE_MAX_LOAD:-}" ] || return 0
  while [ "$(sysctl -n vm.loadavg | awk '{print int($2)}')" -ge "$CAPTURE_MAX_LOAD" ]; do
    sleep 30
  done
}

# Ne refaire qu'une partie : CAPTURES_SERIES="ipad-13 iphone-duo". Demandé
# **avant** `simulateur`, qui allume l'appareil qu'on lui nomme.
wants_series() {
  case " ${CAPTURES_SERIES:-iphone-6.9 ipad-13 iphone-duo} " in
    *" $1 "*) return 0 ;;
    *) return 1 ;;
  esac
}

serie() {
  # Les troisieme et quatrieme arguments, facultatifs, sont la TAILLE de
  # l'ecran a capturer — pas son UUID.
  #
  # **Et c'est tout l'objet de cette signature.** Un appareil a plusieurs
  # ecrans doit etre vise explicitement : sans `--display`, `simctl` prend le
  # premier, et sur l'iPhone Duo c'est l'ecran INTERNE, eteint quand
  # l'appareil est ferme — une capture 2007 x 2853 entierement noire, que la
  # garde a refusee le 3 decembre 2026.
  #
  # Mais on ne peut pas recevoir l'UUID tout fait : `serie` REDEMARRE le
  # simulateur quelques lignes plus bas pour lui poser sa langue, et **les
  # UUID d'ecran changent a chaque demarrage**. Un UUID calcule par l'appelant
  # est donc perime avant d'etre employe — `simctl io screenshot` rend alors 22
  # sans un mot. Mesure le meme jour, apres avoir ecrit la regle et l'avoir
  # enfreinte dans la ligne suivante.
  #
  # La taille, elle, survit au redemarrage. On resout donc l'UUID au dernier
  # moment, juste avant de capturer.
  local sim="$1" dossier="$2" ecran_l="${3:-}" ecran_h="${4:-}"
  local ecran=""
  mkdir -p "$SORTIE/$dossier"

  wait_for_load
  xcrun simctl bootstatus "$sim" -b >/dev/null 2>&1

  # Le simulateur en français. Il naît en anglais et n'hérite pas de la langue
  # de l'app : l'iPad affiche la date à côté de l'heure, et la vitrine d'une
  # app française portait « Wed 19 Aug ». Les préférences ne sont relues qu'au
  # démarrage, d'où le cycle d'arrêt.
  xcrun simctl spawn "$sim" defaults write "Apple Global Domain" \
    AppleLanguages -array fr-FR >/dev/null 2>&1 || true
  xcrun simctl spawn "$sim" defaults write "Apple Global Domain" \
    AppleLocale -string fr_FR >/dev/null 2>&1 || true
  xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$sim" -b >/dev/null 2>&1

  # **Désinstaller avant d'installer.** `install` par-dessus garde le conteneur
  # de données, donc les réglages de lecture de la dernière séance de travail —
  # et le thème en fait partie. Le 18 septembre 2026, `ONT iPadOS` a rendu ses
  # quatre affiches en sombre pendant que l'iPhone les rendait en parchemin :
  # une même fiche d'App Store dans deux thèmes.
  #
  # Effacer le conteneur ferme la famille entière d'un coup — le thème, l'onglet
  # retenu, la position de lecture, tout ce qu'une séance laisse derrière elle.
  # C'est plus sûr que de supprimer les clés une par une : la prochaine
  # préférence ajoutée est couverte sans qu'on y pense.
  xcrun simctl uninstall "$sim" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl install "$sim" "$APP"

  # **L'apparence, imposée.** `ONT Pro Max` était en clair et `ONT iPadOS` en
  # sombre — deux affiches de la même fiche dans deux thèmes, parce que chaque
  # simulateur gardait le réglage de sa dernière séance de travail. La vitrine
  # ne doit pas dépendre de ça, exactement comme elle ne doit pas dépendre de
  # l'onglet restauré.
  #
  # `light` reproduit les affiches en place. Le passer à `dark` change toute la
  # vitrine d'un mot — c'est une décision de l'auteur, pas un réglage technique.
  xcrun simctl ui "$sim" appearance light >/dev/null 2>&1 || true

  # L'onglet, remis sur Bible.
  #
  # Le routeur retient le dernier onglet ouvert dans `UserDefaults` — utile
  # pour un lecteur, ruineux pour une vitrine : `ONT iPadOS` avait servi au
  # développement avec le Lexique ouvert, et la première affiche montrait donc
  # le Lexique là où elle doit montrer le corpus.
  #
  # Les trois autres écrans ne craignent rien, ils sont ouverts par un lien qui
  # impose son onglet. Seul le premier dépendait de l'état de la machine, et
  # c'est exactement le genre de dépendance qu'une capture ne doit pas avoir.
  #
  # La clé est **supprimée** plutôt que réécrite : le routeur retombe alors sur
  # son défaut, et on ne code pas ici une valeur qu'il faudrait suivre s'il
  # changeait d'avis.
  conteneur=$(xcrun simctl get_app_container "$sim" "$BUNDLE" data 2>/dev/null || true)
  if [ -n "$conteneur" ]; then
    /usr/libexec/PlistBuddy -c "Delete :tab" \
      "$conteneur/Library/Preferences/$BUNDLE.plist" >/dev/null 2>&1 || true
  fi

  # La barre d'état, figée. Sans ça elle porte l'heure de la machine et une
  # jauge à moitié vide — deux détails qui datent la capture et trahissent
  # l'émulateur. 9:41 est l'heure des vitrines d'Apple depuis le premier iPhone.
  #
  # `discharging` et non `charged` : `charged` peint une pile **verte avec un
  # éclair**, la seule tache de couleur vive de l'affiche, et elle tombe dans
  # le cadre de l'appareil où l'œil va en premier.
  xcrun simctl status_bar "$sim" override \
    --time "9:41" \
    --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 \
    --batteryState discharging --batteryLevel 100 >/dev/null 2>&1 || true

  local i=1
  local cible lecteur
  for cible in "${ECRANS[@]}"; do
    if [ "$i" = "$TEMPLE_SCENE" ]; then
      shoot_scrolled_page "$sim" "$PWD/$SORTIE/$dossier/06.png" "$dossier"
      i=$((i + 1))
      continue
    fi
    xcrun simctl terminate "$sim" "$BUNDLE" >/dev/null 2>&1 || true
    sleep 2
    # Un lecteur jetable à chaque scène : ni compte, ni marques, ni rien qui
    # vienne de la machine.
    lecteur=$(mktemp -d "$SCRATCH_DIRS/lecteur.XXXXXX")
    if [ "$i" = "$SEEDED_SCENE" ]; then
      cp scripts/captures-lecteur/*.json "$lecteur/"
    fi
    # shellcheck disable=SC2086 # la scène est une liste d'arguments
    xcrun simctl launch "$sim" "$BUNDLE" "${COMMON_ARGS[@]}" \
      -lecteurJetable "$lecteur" $cible >/dev/null

    # Quatorze secondes. L'app analyse le corpus au premier lancement, et une
    # capture prise trop tôt rend un écran noir qui passe pour un défaut de
    # mise en page. Une machine chargée demande davantage : `CAPTURE_WAIT`.
    sleep "${CAPTURE_WAIT:-14}"

    # L'UUID se resout ICI, apres tous les redemarrages de `serie`.
    if [ -n "$ecran_l" ] && [ -z "$ecran" ]; then
      ecran=$(ecran_par_taille "$sim" "$ecran_l" "$ecran_h")
      [ -n "$ecran" ] || { echo "  aucun ecran ${ecran_l}x${ecran_h} sur ce simulateur"; return 1; }
    fi

    # **L'app doit encore tourner.** Un écran d'accueil porte du texte et du
    # contraste : les deux gardes d'image le laissent passer. Le 30 décembre
    # 2026, la CI de la même machine a fermé l'app en pleine scène.
    if ! xcrun simctl spawn "$sim" launchctl list | grep "UIKitApplication:$BUNDLE" >/dev/null; then
      echo "  ✗ scène $i : l'app n'est plus lancée sur ce simulateur"
      return 1
    fi

    local f="$SORTIE/$dossier/$(printf '%02d' $i).png"
    if [ -n "$ecran" ]; then
      xcrun simctl io "$sim" screenshot --display "$ecran" "$f" >/dev/null 2>&1
    else
      xcrun simctl io "$sim" screenshot "$f" >/dev/null 2>&1
    fi

    # Une capture presque noire est une app qui n'avait pas fini de charger.
    # La laisser passer, c'est envoyer un écran vide à la revue d'Apple.
    python3 - "$f" <<'PY'
import sys
from PIL import Image, ImageStat

# **Ce qu'on cherche, c'est du contenu — pas de la lumière.**
#
# La garde mesurait la luminance moyenne et refusait en dessous de 100. Le
# 18 septembre 2026, elle a refusé une capture d'iPad parfaitement rendue :
# l'app y était en **thème sombre**, moyenne 22,2. Le seuil n'attrapait pas une
# app qui n'a pas fini de charger, il attrapait un fond foncé — et c'est le
# thème que l'auteur emploie.
#
# L'écart-type sépare les deux sans rien supposer du thème : un écran vide est
# uniforme, quelle que soit sa couleur ; un écran rendu porte du texte, des
# cartes, des bords. Un aplat noir et un aplat crème tombent tous les deux,
# comme ils le doivent.
# **`ImageStat` plutot que `numpy`.** La mesure est la meme — ecart-type des
# niveaux de gris — et PIL la porte deja. `numpy` n'etait pas installe dans le
# python du systeme, et la campagne du 3 decembre 2026 s'est arretee dessus
# APRES avoir pris la premiere capture : une dependance manquante avait le
# dernier mot sur une garde qui, elle, fonctionnait.
im = Image.open(sys.argv[1])
stat = ImageStat.Stat(im.convert("L"))
contraste = stat.stddev[0]
lum = stat.mean[0]
assez = contraste > 12
etat = "✓" if assez else "✗ ÉCRAN VIDE"
print(f"  {sys.argv[1]}  {im.size[0]}×{im.size[1]}  {etat}"
      f"  (contraste {contraste:.1f}, luminance {lum:.1f})")
if not assez:
    raise SystemExit(1)
PY
    ./scripts/check-capture-text.swift "$f"
    i=$((i + 1))
  done
  # Un seul simulateur allumé à la fois.
  xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true
  # Composé aussitôt, et non à la fin : un appareil suivant qui échoue arrête
  # le script, et les anciennes affiches restaient à côté d'écrans neufs.
  ./scripts/vitrine.py
}

SCRATCH_DIRS=$(mktemp -d)
trap 'rm -rf "$SCRATCH_DIRS"' EXIT

etape "Le corpus et le projet"
./scripts/corpus.sh >/dev/null

etape "L'app"
xcodebuild -project app/ONT.xcodeproj -scheme ONT \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/ont-captures-dd build >/dev/null
# `-print -quit` plutôt que `| head -1` : `find` s'arrête lui-même au premier
# résultat, au lieu d'être tué en écrivant dans un tuyau que `head` vient de
# fermer. Sous `set -o pipefail`, cette mort rend 141 et **abandonne le
# script** — mais seulement quand `find` a encore de quoi écrire après le
# premier résultat, donc jamais sur un dossier neuf et toujours sur un vieux.
APP=$(find /tmp/ont-captures-dd/Build/Products -name "ONT.app" -maxdepth 3 -print -quit)

etape "iPhone 6,9″"
if wants_series iphone-6.9; then
  serie "$(simulateur "${CAPTURES_IPHONE:-ONT Pro Max}" 1320 2868)" "iphone-6.9"
fi

etape "iPad 13″"
if wants_series ipad-13; then
  serie "$(simulateur "${CAPTURES_IPAD:-ONT iPadOS}" 2064 2752)" "ipad-13"
fi

# **L'iPhone Duo — Apple l'exigera en avril 2027.** La regle vise les apps
# baties au SDK iOS 27.1 ou plus recent, et c'est le notre : `xcrun --sdk
# iphoneos --show-sdk-version` rend 27.1.
#
# 1398 x 2034 est l'ECRAN EXTERNE, celui que l'appareil montre ferme. L'ecran
# interne fait 2007 x 2853 et n'est pas pris ici : le simulateur rend l'un ou
# l'autre selon son etat, et on n'a pas encore eprouve comment le lui demander.
# Mieux vaut un jeu juste qu'un jeu devine.
etape "iPhone Duo"
# **L'ECRAN EXTERNE, nomme explicitement.** Le Duo en porte deux :
#
#     1398 x 2034   l'externe, celui qu'on voit l'appareil ferme
#     2007 x 2853   l'interne, eteint tant qu'il ne l'est pas
#
# Sans `--display`, `simctl` prend le premier — et c'est l'interne. La campagne
# du 3 decembre l'a appris en rendant un ecran noir, que la garde a refuse.
#
# Apple accepte les deux tailles. On ne prend que l'externe pour l'instant :
# faire s'ouvrir le simulateur n'a pas ete eprouve, et un jeu juste vaut mieux
# qu'un jeu devine.
if wants_series iphone-duo; then
  serie "$(simulateur "${CAPTURES_DUO:-ONT Duo}" 1398 2034)" "iphone-duo" 1398 2034
fi

# Ce qu'on téléverse n'est pas ce qu'on vient de prendre. Les captures brutes
# restent dans `brut/` ; `vitrine.py` en fait les affiches. Enchaîné ici, et
# pas laissé à la main : une capture refaite sans son affiche remet la fiche
# dans l'état qu'on essaie de quitter.
etape "Les affiches"
./scripts/vitrine.py

printf '\n\033[1m%s\033[0m\n' "→ app/Captures"
