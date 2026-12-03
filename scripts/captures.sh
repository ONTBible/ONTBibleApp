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

# L'unité montrée est **verrouillée**. Bereshit 1 porte « Brouillon — en attente
# de validation » : honnête dans l'app, mal choisi pour une vitrine.
# ## Les trois drapeaux d'une vitrine, et pourquoi aucun n'est optionnel
#
# Ils existaient tous les trois et **aucun n'était passé ici**. Chacun répond à
# une question que le script ne peut pas poser autrement :
#
#   `-les-deux-registres`  la vitrine montre « Parashiot (Chapitres) », les
#                          deux noms. Décision de l'auteur du 28 novembre 2026 :
#                          le nom de l'ONT est le titre, le français est le
#                          pont. Sans ce drapeau, l'affiche montre **un seul**
#                          registre — celui du réglage du simulateur, c'est-à-
#                          dire un état de machine.
#
#   `-corpusDuBundle`      le corpus vient du **bundle** qu'Apple recevra, et
#                          non du corpus téléchargé. Les deux vitrines ont
#                          affiché l'ancienne glose de Besorot avec un bundle
#                          qui portait la nouvelle, le 1er décembre.
#
#   `-lecteurJetable`      aucune position de lecture, aucun surlignage. Une
#                          capture de contrôle portait « Reprendre — Bereshit
#                          3:1 » venue du conteneur du simulateur.
#
# ==Les trois disent la même chose sous trois formes : une vitrine ne dépend
# d'aucun état de la machine.== C'est la règle du `LISEZ-MOI` de ce dossier, et
# chacun de ces drapeaux est né d'une fois où elle a été enfreinte sans qu'on le
# voie — la capture restait nette, et la taille juste.
DRAPEAUX=(-les-deux-registres -corpusDuBundle -lecteurJetable)

# ## Le Python qui regarde les images, et pourquoi il se déclare ici
#
# La garde de contenu — celle qui refuse une capture vide — emploie `numpy` et
# `Pillow`. Le Python du système ne les a pas, et PEP 668 lui interdit de les
# installer.
#
# ==Le script l'apprenait au milieu de la campagne== : le 3 décembre 2026, il
# s'est arrêté sur `ModuleNotFoundError` **après** avoir pris la première
# capture, laissant un jeu à moitié neuf et à moitié vieux de soixante-quinze
# jours. Et il a rendu `exit 0` en le faisant.
#
# Une dépendance qui manque doit arrêter **avant** le premier geste, et dire
# comment la poser. Le venv vit dans `/tmp` et se réutilise : les sept
# `DerivedData` improvisés du 18 septembre ont assez coûté pour qu'on ne crée
# pas un chemin de plus.
PYTHON_IMAGES="/tmp/ont-captures-venv/bin/python"
if [ ! -x "$PYTHON_IMAGES" ]; then
  if python3 -c "import numpy, PIL" 2>/dev/null; then
    PYTHON_IMAGES="python3"
  else
    printf '%s→%s numpy et Pillow manquent — on prépare %s\n' \
      "${gris:-}" "${fin:-}" "/tmp/ont-captures-venv"
    python3 -m venv /tmp/ont-captures-venv
    /tmp/ont-captures-venv/bin/pip install --quiet numpy pillow || {
      echo "✗ impossible d'installer numpy et Pillow." >&2
      echo "  La garde de contenu en dépend : sans elle, une capture vide" >&2
      echo "  partirait à la revue d'Apple sans que rien ne le dise." >&2
      exit 1
    }
  fi
fi

ECRANS=(
  ""                                # le corpus, les 70 livres
  "ont://read/bereshit/bereshit-3"  # la lecture, les trois niveaux
  "ont://term/elohim"               # une fiche d'intraduisible
  "ont://read/bereshit"             # la table d'un livre
)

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
simulateur() {
  python3 "$(dirname "$0")/simulateur.py" "$1" "$2" "$3"
}

serie() {
  local sim="$1" dossier="$2"
  mkdir -p "$SORTIE/$dossier"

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
  for cible in "${ECRANS[@]}"; do
    xcrun simctl terminate "$sim" "$BUNDLE" >/dev/null 2>&1 || true
    sleep 2
    if [ -n "$cible" ]; then
      xcrun simctl launch "$sim" "$BUNDLE" "${DRAPEAUX[@]}" -ouvrir "$cible" >/dev/null
    else
      xcrun simctl launch "$sim" "$BUNDLE" "${DRAPEAUX[@]}" >/dev/null
    fi

    # Quatorze secondes. L'app analyse le corpus au premier lancement, et une
    # capture prise trop tôt rend un écran noir qui passe pour un défaut de
    # mise en page.
    sleep 14

    local f="$SORTIE/$dossier/$(printf '%02d' $i).png"
    xcrun simctl io "$sim" screenshot "$f" >/dev/null 2>&1

    # Une capture presque noire est une app qui n'avait pas fini de charger.
    # La laisser passer, c'est envoyer un écran vide à la revue d'Apple.
    "$PYTHON_IMAGES" - "$f" <<'PY'
import sys
import numpy as np
from PIL import Image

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
im = Image.open(sys.argv[1])
gris = np.asarray(im.convert("L"), dtype=float)
contraste = gris.std()
lum = gris.mean()
assez = contraste > 12
etat = "✓" if assez else "✗ ÉCRAN VIDE"
print(f"  {sys.argv[1]}  {im.size[0]}×{im.size[1]}  {etat}"
      f"  (contraste {contraste:.1f}, luminance {lum:.1f})")
if not assez:
    raise SystemExit(1)
PY
    i=$((i + 1))
  done
}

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
serie "$(simulateur 'ONT Pro Max' 1320 2868)" "iphone-6.9"

etape "iPad 13″"
serie "$(simulateur 'ONT iPadOS' 2064 2752)" "ipad-13"

# Ce qu'on téléverse n'est pas ce qu'on vient de prendre. Les captures brutes
# restent dans `brut/` ; `vitrine.py` en fait les affiches. Enchaîné ici, et
# pas laissé à la main : une capture refaite sans son affiche remet la fiche
# dans l'état qu'on essaie de quitter.
etape "Les affiches"
./scripts/vitrine.py

printf '\n\033[1m%s\033[0m\n' "→ app/Captures"
