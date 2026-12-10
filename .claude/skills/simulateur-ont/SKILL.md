---
name: simulateur-ont
description: Voir l'app iOS sans toucher les appareils de l'auteur — par un simulateur jetable, créé le temps d'un travail puis supprimé — et lui montrer sur son iPhone. À employer dès qu'il faut photographier un écran, lancer une épreuve d'interface, ou avant de dire qu'un changement d'interface est fait.
---

# Aucun simulateur à demeure

**Décision de l'auteur, le 9 décembre 2026 :**

> « en vrai je ne les utilise jamais moi-même les sim, donc il peut très bien
> en rester zéro dès que les jobs sont terminés — comme ça ça m'économise
> aussi de la place sur mon MacBook »

Ce fichier disait depuis le 25 août « le simulateur de l'auteur s'appelle
ONT », et il n'a pas suivi la décision. Le 10 décembre, le simulateur `ONT`
avait disparu, et une session a proposé de le recréer sur la foi de ce texte.
L'auteur : « normalement t'as un script qui lance des sim et les supprime juste
après non ? pourquoi t'as besoin d'elle ? ». **On ne le recrée pas.**

## Pour montrer à l'auteur : son iPhone

    ./scripts/lancer-sur-iphone.sh          l'iPhone, comme toujours
    ./scripts/lancer-sur-iphone.sh iPad     l'iPad, quand il le demande

Il regarde l'écran en main, et il envoie une capture. Pour vérifier un effet
**sans** son écran, `devicectl` lit le conteneur d'une app de développement,
dates comprises (`metadata.lastModDate`) :

    xcrun devicectl device info files --device <id> \
      --domain-type appDataContainer --domain-identifier com.labibleont.ONT \
      --subdirectory "Library/Application Support"

Et `xcrun devicectl device process launch --device <id> --terminate-existing
com.labibleont.ONT` relance l'app pour de bon : le geste de fermeture de
l'utilisateur ne la tue pas toujours.

## Pour voir soi-même : un simulateur jetable

    eval "$(./scripts/simulateur-jetable.sh --prendre)"   # pose $SIM_UDID
    # … compiler, installer, capturer …
    ./scripts/simulateur-jetable.sh --rendre              # le supprime

Mesuré le 9 décembre 2026 : créé en 0,4 s, amorcé en 17,5 s, **348 Mo** neuf,
quand un simulateur gardé des mois en pesait 4,4 Go. `eprouver-l-app.sh` s'en
sert tout seul. **Toujours `--rendre`**, y compris après un échec.

## Le cycle, sur le jetable

```bash
cd ~/ONTBible/ONTBibleApp/app
xcodegen generate --quiet
xcodebuild build -scheme ONT -destination "id=$SIM_UDID" 2>&1 \
  | grep -E "^/.*error: |^\*\* BUILD" | tail -5      # ← tail, jamais head
APP=$(ls -d ~/Library/Developer/Xcode/DerivedData/ONT-*/Build/Products/Debug-iphonesimulator/ONT.app | head -1)
xcrun simctl install "$SIM_UDID" "$APP"
xcrun simctl launch "$SIM_UDID" com.labibleont.ONT
xcrun simctl io "$SIM_UDID" screenshot /tmp/ont.png
```

**Le filtre de `xcodebuild` se choisit avec soin.** `grep -E "error:|BUILD"`
paraît juste et ne l'est pas : la sortie contient des dizaines de variables
`BUILD_DIR`, `BUILD_ROOT`… Ancrer en début de ligne, et **lire avec `tail`,
jamais `head`** : un `head` qui ferme le tuyau tue `xcodebuild` d'un SIGPIPE, et
la compilation n'a jamais lieu. Mesuré le 10 décembre 2026 : un filtre `icon`
attrapait le chemin `wt-icone`, `head -6` s'est rempli de bruit, et l'essai
n'a rien prouvé.

## Regarder l'écran

- **Le HTML sérialisé n'est pas le rendu.** Lire ce qui est *rendu*.
- **`simctl` ne sait pas toucher l'écran.** Passer par le schéma d'URL
  (`ont://read/<livre>/<unité>`, `ont://onglet/<id>`), ou par une épreuve
  d'interface (`XCUIApplication`).
- **Le thème** : `xcrun simctl ui "$SIM_UDID" appearance dark`. Vérifier le
  **sombre**, pas seulement le clair : c'est une exigence de l'auteur.
