# La Bible ONT — la liseuse Android

La même liseuse que sur iPhone, iPad et Mac, écrite en **Kotlin** et
**Jetpack Compose**. Elle lit le corpus que produit le pipeline Rust de ce dépôt
(`../pipeline/`), et parle au même backend que les apps Apple et le site.

```bash
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
cd android
./gradlew test                 # 383 épreuves, dans les cinq modules
./gradlew :app:assembleDebug   # l'APK de mise au point
```

Le [README du dépôt](../README.md) porte le pipeline, le backend et la
livraison. Ce fichier-ci ne décrit que ce qui est propre à Android.

---

## Sommaire

1. [Android suit iOS](#android-suit-ios)
2. [Les modules](#les-modules)
3. [Ce qui vient d'ailleurs, et n'est jamais écrit ici](#ce-qui-vient-dailleurs-et-nest-jamais-écrit-ici)
4. [Le corpus : embarqué, puis recouvert](#le-corpus--embarqué-puis-recouvert) — et l'atelier
5. [La typographie](#la-typographie)
6. [Les tests](#les-tests)
7. [Voir l'app tourner](#voir-lapp-tourner)
8. [La livraison](#la-livraison)

---

## Android suit iOS

**Les arbitrages d'interface se décident sur iPhone, puis se portent ici.**
Chaque changement porté nomme la PR iOS dont il vient (« iOS #705 ») dans son
commit, son commentaire et sa ligne de journal (`SYNCHRONISATION.md`). On peut
ainsi remonter d'une ligne Kotlin à la décision qui l'a fait naître.

Deux écarts sont assumés et documentés à l'endroit du code :

| écart | pourquoi |
|---|---|
| **Georgia** n'existe pas sur Android : c'est **Noto Serif** qui la rend | Georgia appartient à Microsoft. Le choix reste dans les réglages, pour qu'un compte synchronisé depuis un iPhone ne retombe pas en silence sur Literata |
| **L'atelier bascule par un pointeur**, pas en remplaçant un dossier | Linux ne remplace pas un dossier non vide d'un seul geste : chaque génération a son dossier, et le fichier `actif` la désigne. L'app en cours garde la génération choisie à son lancement |

---

## Les modules

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../docs/diagrams/modules-android-dark.svg">
  <img src="../docs/diagrams/modules-android-light.svg" alt="Cinq modules Gradle. app, la racine de composition (MainActivity, compte, notifications, widget), monte ontfeatures et branche les adaptateurs d'ontdata. ontfeatures, les écrans et leurs modèles (qahal, reading, recents, lexicon, chuqqot, search, you), dépend d'ontdesignsystem et ne connaît d'ontkit que les ports. ontdesignsystem, jetons, thèmes, fontes, surfaces et moteur de rendu des trois niveaux, dépend d'ontkit. ontdata, les adaptateurs (bundle, remote, store, account, schema), implémente les ports d'ontkit. ontkit est le domaine, en Kotlin pur, sans dépendance Android.">
</picture>

Les modules sont calqués un à un sur les paquets Swift. Un même concept porte
donc le même nom des deux côtés, et le portage se fait fichier à fichier.

| module | Swift | rôle | ce qu'il ne fait jamais |
|---|---|---|---|
| `ontkit` | `ONTKit` | le domaine : corpus, registre des noms, recherche, onglets, compte, **ports** | importer Android, lire un fichier |
| `ontdata` | `ONTData` | les adaptateurs : assets embarqués, disque, réseau, `Schema.kt` | décider de ce qu'un écran montre |
| `ontdesignsystem` | `ONTDesignSystem` | jetons de couleur, thèmes, fontes, surfaces, rendu des trois niveaux | connaître un écran |
| `ontfeatures` | `ONTFeatures` | les écrans et leurs modèles | dépendre d'`ontdata` |
| `app` | `Sources/App` | l'assemblage : choisit les adaptateurs, route, notifications, widget | contenir une règle métier |

**`ontfeatures` ne dépend pas d'`ontdata`, et ce n'est pas un oubli.** Un écran
reçoit un `CorpusRepository`, l'interface. Il ne sait pas s'il y a derrière un
fichier embarqué, un cache ou le réseau : c'est `app` qui tranche au moment de
câbler. C'est ce qui permet d'éprouver un modèle d'écran sans émulateur, avec
une doublure de trois lignes. On appelle ce découpage *ports & adapters*, ou
architecture hexagonale.

| | |
|---|---|
| langage | Kotlin 2.4 |
| interface | Jetpack Compose, Material 3 (BOM 2026.06) |
| build | Android Gradle Plugin 9.3 |
| SDK | `minSdk 26`, `targetSdk 36` |
| paquet | `com.labibleont.ont`, sans suffixe `.debug` |

---

## Ce qui vient d'ailleurs, et n'est jamais écrit ici

Quatre choses arrivent dans le build sans être committées sous `android/`. Les
corriger ici, c'est du travail perdu au build suivant.

| quoi | source | comment |
|---|---|---|
| le **corpus** | `../app/Resources/data/`, écrit par le pipeline | tâche `copierLesDonnees` vers les assets |
| les **noms reçus** et les **gloses traduites** | `../app/Resources/Ponts.xcstrings`, `Gloses.xcstrings` | même tâche ; `BridgeCatalog` les relit tels quels |
| les **fontes** | les fichiers de la liseuse iOS | tâche `copierLesFontes` d'`ontdesignsystem` |
| les **DTO** du corpus | `Schema.kt`, engendré depuis `pipeline/src/schema.rs` | `cargo run --bin engendrer`, ignoré par git |

Et les **textes de l'interface** : `strings.xml` est engendré depuis le
catalogue d'iOS par `../scripts/import-ios-strings.py`.
`../scripts/check-android-strings.py` garde l'écart à zéro. Un libellé propre à
Android s'ajoute dans `interface-strings.json`, jamais dans le XML.

**`verifierLeCorpus` refuse un fichier du pipeline que rien ne lit.** Quand le
pipeline émet un fichier neuf, il faut soit le lire, soit l'inscrire à
`exclusDeLaCopie` avec sa raison. Le tableau `pipeline/src/emissions.rs` dit,
pour chaque plateforme, si le fichier est lu, ignoré ou en lacune connue.

---

## Le corpus : embarqué, puis recouvert

L'app embarque un corpus complet. Elle s'ouvre donc au premier lancement, sans
réseau. Ensuite, `CorpusUpdater` télécharge ce qu'`ontbible.com/corpus/` publie
de plus neuf, avec le même manifeste et les mêmes gardes de date qu'iOS.

    assets (le bundle)  ◄── recouvert fichier par fichier par ──  disque (le publié)

- **Les dépôts lisent le disque d'abord**, et le bundle à défaut. Ils décodent
  tous par `lireDuDisque`, avec `ontJson`, le discriminant `"t"` du schéma. Un
  `Json` ordinaire échouait en silence, et l'app retombait sur le bundle.
- **Un bundle plus neuf purge le disque** au lancement
  (`purgerSiLeBundleEstPlusNeuf`). Sans cette purge, un build récent se
  faisait recouvrir par un publié plus ancien.

### L'atelier

Un compte qui porte le droit `atelier` (ou `atelier-essai`) reçoit en plus le
travail en cours, par `GET /atelier` (`WorkshopUpdater`) :

- au lancement, en fond : le manifeste d'abord, et le corpus seulement si
  l'empreinte a changé. Le corpus est posé dans une génération neuve
  (`files/workshop/gen-…`), désignée par le fichier `actif` ;
- le dossier lu est choisi **une fois, au lancement** : la génération
  désignée, sinon le corpus public. Jamais de rechargement en pleine lecture ;
- un atelier neuf notifie « Atelier mis à jour ». Le toucher **relance**
  l'app (tâche neuve, ouverture rejouée), qui lit alors la génération neuve ;
- `401` et `503` ne sont pas des erreurs. La déconnexion voulue et un `403`
  posent la marque `workshop-a-oublier` ; le lancement suivant efface l'atelier
  avant de choisir son dossier (iOS #717) ;
- les ponts de son `ponts.json` passent avant la table publique ;
- au-delà de 6 Mo, le backend rend un **pointeur** vers l'objet S3 au lieu des
  octets : l'app le demande dans `Accept`, puis télécharge l'objet **sans**
  `Authorization` (S3 refuse une URL signée qui arrive avec un `Bearer`).

#### « atelier » devient « workshop » — 24 décembre 2026

Décision de Gloire : le code dit « workshop », les commentaires français
gardent « atelier ». **Les contrats en service ne bougent pas d'un coup** :

| | ce que l'app fait | jusqu'à quand |
|---|---|---|
| routes | `GET /atelier`, `/atelier/manifeste` | le déploiement du backend #932, puis `/workshop` |
| pointeur | demande `workshop-pointer` **puis** `atelier-pointer`, reconnaît les deux | — |
| droits | lit `workshop` et `workshop-preview` comme `atelier` et `atelier-essai` (`DroitDuCompte.canonical`), **émet** les anciens | la bascule de l'émission, sur décision de Gloire |
| statut d'unité | `Status.WORKSHOP` lit la valeur `"atelier"` que le pipeline émet | un alias dans `schema.rs`, s'il vient |

Sur l'appareil, le lancement **migre** avant tout le reste
(`WorkshopUpdater.migrerLAncienDossier`) : `files/atelier` → `files/workshop`,
sa marque d'oubli, et le manifeste de chaque génération. Le canal de
notification change d'identifiant en **reprenant l'importance** de l'ancien.

---

## La typographie

Le texte n'est pas du Markdown aplati. Chaque niveau du corpus garde son style
jusqu'à l'écran, par des `SpanStyle` posés sur un `AnnotatedString`. C'est le
pendant des `AttributedString` d'iOS (`ONTTypography`, `ONTTextRenderer`).

| ce qui s'écrit | fonte |
|---|---|
| le corps | la fonte choisie : Literata par défaut, EB Garamond, Spectral, Source Serif, Newsreader, Jost, « Georgia » |
| l'**hébreu translittéré**, partout : intraduisibles, Shemot, noms ONT des livres, corpus, lexique | **Literata Italic**, un seul jeton, `ONTFonts.hebreu` |
| l'hébreu carré, avec niqqud et te'amim | Ezra SIL |
| la marque et les titres d'écran | Jost |

L'hébreu translittéré se pose **à la taille apparente** de la fonte qui
l'entoure : `xHeight(fonte) / 0,507`, la hauteur d'x de Literata Italic.

**Le thème sombre est une exigence, pas une option.** Les couleurs passent par
`ONTColors` et le thème de lecture, jamais par des valeurs en dur.
`ContrastesTest` éprouve les rapports de contraste de chaque thème.

---

## Les tests

```bash
./gradlew test
```

**`./gradlew test`, pas `testDebugUnitTest`** : la seconde tâche saute
`ontkit`, un module Kotlin pur sans variante de build, et rend un total plus
petit sans rien signaler.

Compté le 24 décembre 2026, d'après les rapports de `./gradlew test`
(variante debug pour les modules Android) :

| module | suites | épreuves |
|---|---:|---:|
| `ontkit` | 25 | 187 |
| `ontdata` | 27 | 164 |
| `app` | 4 | 25 |
| `ontfeatures` | 6 | 29 |
| `ontdesignsystem` | 5 | 14 |
| **total** | **67** | **419** |

Deux épreuves de `CollisionDesVersetsTest` échouent **sur la machine** et
passent en CI. Elles lisent le corpus de `../app/Resources/data/`. Sur la
machine, au 24 décembre, `bereshit-7` y porte deux fois les versets 1 à 22. La
CI, elle, régénère son corpus avant les épreuves. Régénérer celui de la machine
(`scripts/corpus.sh`) est la première chose à essayer.

Plusieurs épreuves d'`ontdata` lisent les **fichiers réels**, pas des
doublures : le corpus du pipeline, `Ponts.xcstrings`, `Gloses.xcstrings`. Elles
sont déclarées en entrées de la tâche de test, sinon une table changée la
laisserait `UP-TO-DATE`.

En CI, le job **`Android`** de `tests.yml` lance `./gradlew test`, puis
`:app:bundleRelease`. Le bundle release est construit aussi parce que R8 ne
tourne pas en debug : un défaut de minification passerait les épreuves sans
qu'aucune ne rougisse. Le job est **exigé** pour fusionner vers `dev`,
`beta-test` et `app-store`.

---

## Voir l'app tourner

Une modification non relancée ne sert à rien. La boucle :

```bash
./gradlew :app:assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb logcat -c                                     # avant, toujours
adb shell am start -W -n com.labibleont.ont/.MainActivity
adb shell sleep 6                                 # le corpus se décode en fond
adb exec-out screencap -p > capture.png
adb logcat -d | grep -c "FATAL EXCEPTION"
```

- **Le thème sombre** : `adb shell cmd uimode night yes`.
- **Une autre langue** : `adb shell cmd locale set-app-locales com.labibleont.ont --locales en`.
- **`INSTALL_FAILED_VERSION_DOWNGRADE`** : le `versionCode` suit l'horloge (voir
  plus bas), et un APK construit plus tôt est plus ancien que celui déjà
  installé. `adb install -r -d` l'accepte en debug.

L'AVD de travail est `ONT-Pixel9`. Les pièges de capture sont décrits dans le
skill [`emulateur-ont`](../.claude/skills/emulateur-ont/SKILL.md) : journal non vidé, retour qui sort
de l'app, capture prise avant le rendu.

---

## La livraison

- **Le `versionCode` est dérivé de l'horloge**, en UTC et à la minute près :
  `(année − 2020) × 10⁸ + mois × 10⁶ + jour × 10⁴ + heure × 100 + minute`.
  Play refuse définitivement un numéro déjà téléversé, et la consigne « à
  monter à la main » ne tenait pas. Le `versionName` reste écrit à la main :
  c'est celui que le lecteur lit.
- **`livraison-android.yml`** construit le bundle signé sur une étiquette
  `android-v*`, ou à la main. L'envoi vers Play attend le compte de service de
  la console, et reste éteint tant que le secret `PLAY_SERVICE_ACCOUNT_JSON`
  n'existe pas.
- La chaîne des branches est celle du dépôt : `device → webapp → dev →
  beta-test → app-store`. Voir le [README du dépôt](../README.md#v-la-livraison).
