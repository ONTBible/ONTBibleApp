# La Bible ONT — le pipeline, les liseuses, le backend

Ce dépôt porte trois choses qui ne se ressemblent pas :

| pièce | dossier | langage | ce qu'elle fait |
|---|---|---|---|
| **le pipeline** | `pipeline/` | Rust | transforme le vault de traduction en données typées |
| **les liseuses** | `app/`, `android/` | Swift, Kotlin | lisent ces données — iPhone, iPad, Mac, Android |
| **le backend** | `backend/` | Rust, sur Lambda | comptes, synchronisation, atelier, notifications |

La traduction elle-même vit à côté, dans
[`ONTBibleTranslation`](https://github.com/ONTBible/ONTBibleTranslation). Le
site [ontbible.com](https://ontbible.com) vit dans
[`ONTBibleWebapp`](https://github.com/ONTBible/ONTBibleWebapp), et compile le
pipeline de ce dépôt-ci.

```bash
./scripts/corpus.sh                                # vault → dist/ → ressources → projet Xcode
cargo test --manifest-path pipeline/Cargo.toml     # 289 épreuves
cargo test --manifest-path backend/Cargo.toml      # 216 épreuves, sans réseau ni AWS
```

Les autres suites, et pourquoi aucune ne parle au nom des autres : voir
[Les tests](#les-tests).

---

## Sommaire

1. [Le pipeline](#i-le-pipeline)
2. [Les liseuses Apple](#ii-les-liseuses-apple)
3. [Android](#iii-android)
4. [Le backend](#iv-le-backend)
5. [La livraison](#v-la-livraison)
6. [Les tests](#les-tests)
7. [Se repérer dans le dépôt](#se-repérer-dans-le-dépôt)

Les schémas de ce document sont écrits en [D2](https://d2lang.com) dans
[`docs/diagrams/`](docs/diagrams), et rendus en sombre et en clair — le même
style que la [page de l'organisation](https://github.com/ONTBible) :

```bash
python3 docs/diagrams/render.py docs/diagrams/pipeline.d2 docs/diagrams/
```

---

# I. Le pipeline

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/pipeline-dark.svg">
  <img src="docs/diagrams/pipeline-light.svg" alt="Le vault, la traduction en Markdown avec CLAUDE.md, corpus-order.md et le lexique, est lu par le pipeline Rust, à côté ou par la variable ONT_VAULT. Le pipeline passe par quatre étapes : lire l'arborescence, qui est l'ordre canonique ; typer les trois niveaux du texte ; relier les renvois pour les rendre navigables ; vérifier ce qui sort et écrire report.md. Il écrit dist/ : corpus.json, books/, glossary.json, shemot.json, search.json, daily.json, chuqqot.json et manifest.json. schema.rs, le contrat, décrit les types du pipeline ; la commande engendrer en tire Schema.swift et Schema.kt, réécrits à chaque build et jamais committés, qui donnent leurs DTO aux liseuses. dist/ va dans les liseuses par scripts/corpus.sh, et dans ontbible.com au déploiement, depuis la branche webapp. Le site publie ontbible.com/corpus/, d'où les liseuses se mettent à jour sans App Store.">
</picture>

```bash
cargo run --manifest-path pipeline/Cargo.toml --bin ont-pipeline --release
```

| variable | effet |
|---|---|
| `ONT_VAULT` | viser un vault ailleurs qu'à côté — ce dont les CI se servent |
| `ONT_OUT` | changer la destination de `dist/` |
| `ONT_WORKSHOP=1` (ancien nom : `ONT_ATELIER=1`) | lire aussi `in-writing/` — **pour le paquet de l'atelier seulement**, jamais pour `dist/` public |
| `ONT_PRETTY=1` | indenter le JSON pour l'inspecter — **à ne jamais livrer** : l'indentation change les empreintes, et tout le corpus serait retéléchargé |
| `ONT_GENERE` | la date du **contenu** ; `scripts/corpus.sh` la calcule depuis le dernier commit du vault |

Rien ici n'est propre à une plateforme. La sortie est du JSON que Swift, Kotlin
et Rust lisent aussi bien : **le choix du socle d'une liseuse ne change pas une
ligne de ce dossier.**

## Le contrat : les trois niveaux ne sont jamais aplatis

Tout le pipeline existe pour cette raison. Le `CLAUDE.md` du vault (§2.1) pose
trois niveaux de texte. Un parseur Markdown générique les écraserait en gras et
italique indifférenciés ; ici, **chaque niveau reste un type de nœud distinct**,
du vault jusqu'à l'écran.

| dans le vault | nœud | niveau |
|---|---|---|
| texte ordinaire | `text` | 1 — le corps de la traduction |
| `**chesed**` | `term` + `lemma` | 1 — un intraduisible, en or, qui ouvre sa fiche |
| `==« Jour »==` | `accentuation` | 1 — une insistance, colorée mais **inerte** |
| `*[glose]*` | `gloss` | 2 — la voix du projet |
| `(*chasdo* / חַסְדּוֹ)` | `translit` | 3 — translittération et hébreu |
| hébreu isolé | `heb` | 3 — une séquence de droite à gauche déjà repérée |
| « Psaumes 16:7 » | `reference` | un renvoi vers un autre passage |

C'est ce qui rend les interrupteurs de lecture gratuits côté client : **gloses
oui/non**, **hébreu oui/non**, corps seul pour la lecture continue.

Une conséquence au rendu : retirer un niveau laisse des espaces doubles là où le
nœud a disparu. Le client resserre les blancs à l'affichage ; les données
restent fidèles à la source.

## Le schéma n'est décrit qu'à un endroit

`pipeline/src/schema.rs`. Tout le reste en découle, par deux chemins :

| qui | comment | ce qui casse si une variante est ajoutée |
|---|---|---|
| le site, en Rust | **dépendance de caisse** — il prend les mêmes types | sa compilation |
| les liseuses Swift et Kotlin | **engendrement** — `cargo run --bin engendrer` | le `switch` exhaustif de `SchemaMapping` |

`Schema.swift` et `Schema.kt` ne sont pas dans le dépôt, comme `dist/` et
`ONT.xcodeproj`. Committer un fichier engendré, c'est garantir qu'il divergera
de sa source le jour où quelqu'un le corrigera à la main.

**Ce que le compilateur ne garde pas** : un *champ* ajouté. Un décodeur ignore
une clé qu'il ne connaît pas — c'est une compatibilité douce, et elle est
voulue. Une *variante* ignorée, elle, ferait disparaître du texte.

### Le contrat des nœuds, et le format public de `/corpus/`

`manifest.json` porte `contrat` — aujourd'hui **4** —, qui monte quand un type
de nœud entre ou sort d'`Inline`. L'épreuve `le_contrat_des_noeuds_suit_les_noeuds`
compte les variantes et rougit si le compte bouge sans que le nombre suive.

Depuis le 16 décembre 2026, **`ontbible.com/corpus/` est un format public** : un
client hors des trois dépôts le lit pour citer des versets ONT, et refuse un
`contrat` qu'il ne connaît pas. Le site garde la forme publiée
(`scripts/forme-du-corpus.json` dans `ONTBibleWebapp`) : un champ ajouté sous un
numéro immobile y fait refuser la publication.

## Sortie

```text
dist/
  corpus.json         l'arborescence — corpus → mode → livre → unités, les 70 slots
  books/<id>.json     le contenu complet d'un livre
  glossary.json       le lexique des intraduisibles
  shemot.json         les fiches des noms propres, entières — le site, les anciennes apps
  shemot/index.json   les mêmes sans leur corps — ce que l'app lit au lancement
  shemot/<part>.json  leurs corps, une part par lettre — lus à l'ouverture d'une fiche
  shemot/<langue>/    les fiches traduites (`traductions/<langue>/lexique/` du vault) :
                      index.json (titres des seules fiches traduites), <part>.json (corps)
  shemot/en-GB/       une variante régionale : les seules fiches qui diffèrent de `en` ;
                      la liseuse replie fiche par fiche, en-GB → en → français
  glossary/<langue>/  les mots d'or traduits (mêmes dossiers du vault) : index.json
                      (titre et part de chaque fiche traduite), <part>.json (corps)
  occurrences.json    lemme → tous ses passages, corps ou glose
  search.json         l'index — texte plié, hébreu dénudé
  daily.json          le vivier du verset du jour
  chuqqot.json        les ḥuqqot verrouillées
  prononciation.json  la feuille de prononciation
  prononciation/<langue>.json  la même, traduite — une langue par fichier
  sources/            les langues sources — le témoin hébreu
  manifest.json       les empreintes, le contrat, les compteurs
  report.md           l'état du corpus, et ce que le build trouve dans le vault
```

Quelques règles de lecture du vault, qui ne se devinent pas :

- **L'arborescence est l'ordre canonique.** Les préfixes numériques des dossiers
  (`01. bereshit (Genèse)`) donnent l'ordre ; ajouter un slot dans le vault
  suffit à le voir apparaître.
- **Les titres et les noms courts** des livres se lisent dans
  `corpus-order.md`. Une liseuse affiche le nom court par défaut, le complet en
  réglage.
- **Le lexique est construit depuis le `CLAUDE.md`**, pas recopié : une décision
  terminologique prise dans le vault arrive dans la liseuse au build suivant.
- **Les renvois deviennent navigables.** « Psaumes 16:7 » porte sa `cible` quand
  le passage est traduit, et son code USFM (`PSA`) pour l'ouvrir dans une Bible
  externe sinon — les livres numérotés compris (« 2 Rois » → `2KI`).
- **Les ḥuqqot** vivent à côté du corpus, dans `huqqot/{locked,brouillons,in-writing}/`.
  Seul le verrouillé est publié ; l'`in-writing` ne sort que dans le paquet de
  l'atelier.

## Les modules

| fichier | rôle |
|---|---|
| `schema.rs` | **le contrat** — les types, les formes des fichiers publiés |
| `inline.rs` | le tokeniseur — les trois niveaux, et le contrôle des marqueurs |
| `blocks.rs` | titres, paragraphes, listes, citations, tableaux |
| `chapter.rs` | un `.md` → une unité : versets, sous-titre, pied de page |
| `vault.rs` | l'arborescence du vault → corpus, mode, livre |
| `reference.rs` | le `CLAUDE.md` → lexique et répertoires de noms |
| `renvois.rs` | les renvois d'un passage à un autre, rendus navigables |
| `niveau_trois.rs` | rendre touchable la translittération, quand elle se résout |
| `usfm.rs` | le code USFM d'un livre, pour une Bible externe |
| `chuqqot.rs` | les ḥuqqot, et ce qui décide qu'elles sortent |
| `sources.rs` | la couche des langues sources |
| `search.rs` | l'index de recherche |
| `controles.rs`, `emissions.rs` | mesurer **ce qui est livré**, pas ce que le vault dit |
| `build.rs` | l'assemblage, l'index des occurrences, le rapport |
| `config.rs` | les chemins et les quelques noms qui ne se déduisent pas |
| `codegen/` | `schema.rs` → Swift et Kotlin |
| `bin/engendrer.rs`, `bin/departager.rs` | engendrer les DTO ; lister les mots que deux fiches se disputent |

`regex`, `once_cell` et `unicode-normalization` sont derrière la fonctionnalité
`parsers`, active par défaut. Le site prend la caisse en
`default-features = false` : il lit du JSON déjà produit et ne parse aucun
Markdown, donc ces tables n'ont rien à faire dans son binaire Lambda. La CI
compile les deux configurations : un `#[cfg]` mal placé ne se verrait sinon
qu'au déploiement du site.

---

# II. Les liseuses Apple

SwiftUI, Swift 6 en concurrence stricte, une base de code pour **iPhone, iPad
et Mac**. Le Mac est une **cible native** (`ONTMac`), pas du Catalyst : il
partage les paquets — corpus, thèmes, moteur de rendu, seuils de contraste —,
et seule la coquille diffère.

Le projet Xcode est **engendré** par `xcodegen` depuis `app/project.yml` et
n'est pas committé, pour la même raison que `Schema.swift`.

## Les modules, et une seule règle

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/modules-app-dark.svg">
  <img src="docs/diagrams/modules-app-light.svg" alt="L'app, racine de composition — Sources/App pour iOS et iPadOS, MacSources pour macOS — assemble, injecte et route. Elle monte ONTFeatures, les écrans et leurs modèles : Qahal, Reading, Lexicon, Search, Chuqqot et You. Elle branche aussi ONTData, les adaptateurs : bundle, disque, réseau, trousseau. ONTFeatures dépend du design system et d'ONTKit, dont il ne connaît que les ports. ONTDesignSystem — jetons, thèmes, surfaces, moteur de rendu des trois niveaux — dépend d'ONTKit. ONTData implémente les ports d'ONTKit. ONTKit, le domaine, n'a aucune dépendance.">
</picture>

**Les flèches ne remontent jamais**, et c'est le compilateur qui le fait
respecter : ce sont des paquets SPM, pas des dossiers. Un dossier est une
convention qu'on oublie ; un module est une barrière.

**Les écrans ne connaissent pas les données.** `ONTFeatures` dépend d'`ONTKit`
et du design system, **jamais d'`ONTData`** : un écran demande « le corpus » à
un port, et c'est l'app, au démarrage, qui lui branche l'adaptateur — le disque,
le bundle, ou une doublure dans une épreuve. C'est l'architecture hexagonale
(*ports & adapters*).

Le découpage détaillé vit dans [`docs/architecture-app.md`](docs/architecture-app.md).

## Les onglets

| onglet | ce qu'il fait |
|---|---|
| **Qahal** (קָהָל) | l'assemblée — le verset du jour, sur un fond vivant ; sur iPhone, un tiroir sous la vue principale |
| **Bible** | la lecture : chapitre, réglages, surlignages, onglets récents, recherche |
| **Lexique** | les intraduisibles, et la fiche d'un terme avec ses passages |
| **Ḥuqqot** | les énoncés permanents, quand ils sont verrouillés |
| **Vous** | compte, synchronisation, thème, effacement |

S'y ajoutent un **widget** et une **notification** de verset du jour. Les trois
tombent sur le même verset le même jour sans se parler : c'est une fonction de
la date, pas un tirage — et le site rejoue le même calcul.

L'interface est traduite en **sept langues** : français, anglais, japonais,
allemand, espagnol, hébreu, chinois simplifié. Le **texte de la traduction ONT
ne l'est jamais** ; les noms reçus des livres (« la Loi », « Romains »), qui
mènent vers elle, le sont — dans une langue qu'on choisit à part de celle de
l'interface.

## Le corpus n'est pas prisonnier du binaire

Il est embarqué au build **et** publié sur `ontbible.com/corpus/`. Le bundle
garantit qu'une installation neuve lit avant d'avoir vu le réseau ; le disque
le recouvre ensuite, fichier par fichier, selon un manifeste d'empreintes.

| pourquoi | ce qui en découle |
|---|---|
| corriger un verset ne doit pas attendre une revue d'Apple | la mise à jour arrive en minutes |
| iOS purge `Caches` quand l'espace manque | le corpus vit dans `Application Support`, exclu des sauvegardes |
| une empreinte dit que deux corpus diffèrent, jamais lequel est le plus récent | le manifeste porte une **date**, et un manifeste sans date est refusé |
| un corpus publié plus ancien écraserait une app neuve | deux gardes : refuser le manifeste ancien, et purger au lancement le disque plus vieux que le bundle |

## L'atelier

Les lecteurs qui en ont le **droit** reçoivent, en plus du corpus public, le
travail en cours de traduction. Le paquet vient du backend (`GET /atelier`),
jamais de `/corpus/` : il ne voyage que vers un compte autorisé.

Deux canaux, chacun servi depuis son objet S3 : **publié** pour les testeurs,
**essai** pour l'auteur. L'app lit l'atelier dans un dossier à part
(`atelier/actif/`), et les mêmes dépôts de données s'y branchent.

## La liseuse du Mac

Ce qui lui est propre, et seulement ça :

- **Les écarts passent par `ONTPlateformes`**, côté design system : une vue
  déclare une intention — « ce titre est compact » —, jamais un système.
- **⌘= grossit l'interface** (`ONTEchelleUI`), puisque Dynamic Type est inerte
  sur macOS.
- **Le mode vault** relit les brouillons en direct : *Fichier → Suivre un
  vault…* (⇧⌘O). Le pipeline est **embarqué dans l'app**, attend deux secondes
  de silence avant de reconstruire, et écrit dans `Application Support`, jamais
  dans `dist/`.
- **Le bac à sable** (`app-sandbox`) est actif. Côté fichiers et réseau, trois
  droits et pas un de plus : lecture seule du dossier choisi, signet pour le
  retrouver, réseau sortant. S'y ajoutent, pour la version App Store, Sign in
  with Apple, les notifications et les domaines associés.

**Pourquoi ce mode existe.** Un aperçu Markdown distingue le corps des gloses
par l'italique — la pente des lettres. C'est le pire discriminant possible pour
un lecteur atteint de kératocône. L'app les distingue par **la couleur, la
taille et l'espace**, et sait éteindre les gloses. C'est aussi la raison du
standard de contraste **au-dessus d'AA** que ce projet s'impose — une exigence
dont on connaît le motif se défend ; une exigence orpheline se fait raboter.

## Installer la liseuse du Mac sans l'App Store

```sh
brew install --cask ontbible/ont/la-bible-ont        # stable — l'état de l'App Store
brew install --cask ontbible/ont/la-bible-ont@beta   # bêta — l'état des testeurs invités
```

L'étiquette `brew-vX.Y.Z` se pose sur `app-store`, `brew-beta-vX.Y.Z-N` sur
`beta-test` ; `cask.yml` construit, signe (Developer ID), notarise, publie et
réécrit le cask dans [`ONTBible/homebrew-ont`](https://github.com/ONTBible/homebrew-ont).
Cette voie ne consomme aucune place du quota d'App Store Connect.

Un écart, dit aussi par le cask : il ne porte que les quatre droits du bac à
sable. « Continuer avec Apple » et les notifications n'y fonctionnent donc pas ;
Google et GitHub, si.

---

# III. Android

`android/` porte la même liseuse, en Kotlin et Jetpack Compose. Son propre
[README](android/README.md) détaille les modules, les copies du build, la
typographie, les épreuves et la boucle sur l'émulateur. Les modules sont calqués
un à un sur les paquets Swift :

| Android | Swift | rôle |
|---|---|---|
| `ontkit` | `ONTKit` | le domaine, sans dépendance |
| `ontdata` | `ONTData` | les adaptateurs |
| `ontdesignsystem` | `ONTDesignSystem` | jetons, thèmes, rendu |
| `ontfeatures` | `ONTFeatures` | les écrans |
| `app` | `Sources/App` | l'assemblage |

**Android suit iOS** : les arbitrages d'interface se décident sur iPhone, puis se
portent ici. Le corpus s'y met à jour par le même manifeste, avec les mêmes
gardes de date.

Les textes de l'interface **ne s'écrivent pas à la main** : `strings.xml` est
engendré depuis le catalogue d'iOS par `scripts/import-ios-strings.py`, et
`scripts/check-android-strings.py` garde l'écart à zéro.

```bash
export JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home
cd android && ./gradlew test
```

**`./gradlew test`, pas `testDebugUnitTest`** : la seconde tâche saute `ontkit`,
un module Kotlin pur sans variante de build, et rend un total plus petit sans
rien signaler.

La livraison vers Play est écrite (`livraison-android.yml`) et construit un
bundle signé ; **l'envoi lui-même attend** le compte de service de la console
Play, et reste éteint tant que son secret n'existe pas.

---

# IV. Le backend

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/backend-dark.svg">
  <img src="docs/diagrams/backend-light.svg" alt="Deux clients — les liseuses iOS, iPadOS, macOS et Android, et le site ontbible.com pour les comptes, l'écran d'administration et la diffusion — appellent l'API Gateway HTTP, en région eu-west-3 à Paris, sur api.ontbible.com et sur l'adresse execute-api, avec une limite de débit. Elle mène à la Lambda ont-api, en Rust sur ARM, rangée en quatre couches : interface, les routes HTTP avec axum ; application, les cas d'usage ; domain, jetons, synchronisation, passkeys, droits, atelier, diffusion et nom d'usage ; infrastructure, les adaptateurs qui implémentent les ports du domaine. L'infrastructure parle à DynamoDB, table unique à la demande pour les comptes, surlignages et positions ; à S3, les paquets de l'atelier, un objet par canal revalidé par ETag toutes les 60 secondes ; à APNs pour les notifications ; et à Apple, Google et GitHub pour l'échange OAuth.">
</picture>

Ce qu'il porte, et rien d'autre : **les comptes** (Apple, Google, GitHub ; et
les passkeys, que seul le site propose aujourd'hui), **la synchronisation** facultative des surlignages et de la position,
**les droits** (qui voit l'atelier, qui administre), **l'atelier**, et **la
diffusion** des notifications. Il ne sert pas le corpus public : c'est le site.

Le détail — routes, durées de jeton, comptes OAuth, Terraform — vit dans
[`backend/README.md`](backend/README.md).

Trois décisions à ne pas défaire sans les connaître :

- **Pas de Cognito.** Il facture *par personne* quand tout le reste facture *par
  requête* : à 50 000 lecteurs, 600 $ contre 30 $. Le chiffrage est dans
  [`docs/backend-aws.md`](docs/backend-aws.md).
- **Paris, et la synchronisation facultative.** Les surlignages d'un lecteur de
  la Bible révèlent des convictions — catégorie particulière au sens de
  l'article 9 du RGPD. D'où un consentement séparé, un `DELETE /me` qui efface
  pour de vrai, et une app pleinement utilisable sans compte.
- **Un surlignage vise `(unité, verset)`**, jamais un décalage de caractères :
  réviser la traduction déplace les caractères, pas les versets.

---

# V. La livraison

## Une branche nomme un destinataire

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/promotion-dark.svg">
  <img src="docs/diagrams/promotion-light.svg" alt="La chaîne de promotion descend en cinq branches, chaque passage étant une pull request fusionnée sur décision de l'auteur. device est la voie de travail : personne ne reçoit rien, et les pull requests y sont fusionnées au vert. webapp est la presse du site : propager.yml y relance ontbible.com. dev livre à TestFlight, groupe interne. beta-test livre à TestFlight, testeurs invités, et au cask la-bible-ont@beta. app-store part à la revue d'Apple, déploie le backend, publie la release GitHub et le cask stable.">
</picture>

| branche | qui reçoit | ce qui part |
|---|---|---|
| `device` | **personne** — les appareils de l'auteur, par `scripts/lancer-sur-*` | rien |
| `webapp` | **le site** | `propager.yml` relance le déploiement d'ontbible.com, qui compile le pipeline de cette branche |
| `dev` | le groupe de test interne | `livraison.yml` : iOS et macOS vers TestFlight, groupe « Dev » |
| `beta-test` | les testeurs invités | `livraison.yml`, groupe « Beta » ; le cask `@beta` |
| `app-store` | la revue d'Apple | `livraison.yml` soumet ; `deployer-backend.yml` ; `publier-la-version.yml` ; le cask stable |

**On ne saute pas un palier** : `branch-policy.yml` refuse une PR vers `dev` qui
ne vient pas de `webapp`, et ainsi de suite. Posé comme contrôle requis, il a la
force d'une règle.

**`device` ne livre rien**, et c'est tout son intérêt. Apple limite les
téléversements par plateforme et par jour ; on vérifie sur l'appareil, et l'on
ne consomme une place que pour ce qui la mérite.

**`webapp` sépare la presse du site de la livraison de l'app.** Une correction
de corpus atteint ontbible.com sans consommer de place Apple. Et puisque `dev`
ne reçoit que de `webapp`, le site n'est jamais en retard sur l'app des
testeurs.

## Les workflows

| workflow | quand | ce qu'il fait |
|---|---|---|
| `tests.yml` | chaque poussée, chaque PR | éprouve tout — job `tests` (Mac) et job `Android` |
| `branch-policy.yml` | PR vers un palier | « Chaîne de promotion » — refuse un palier sauté |
| `nommer-l-issue.yml` | chaque PR | exige `Closes #N` ou l'adresse d'une issue |
| `close-issues-on-merge.yml` | fusion dans `device` | ferme les issues nommées — GitHub ne le fait que sur la branche par défaut |
| `propager.yml` | poussée sur `webapp` (`pipeline/**`) | relance le déploiement du site |
| `livraison.yml` | `dev`, `beta-test`, `app-store` | iOS et macOS vers App Store Connect, par [pommier](https://github.com/gloiiire/pommier) 1.1.0 |
| `deployer-backend.yml` | `app-store` | remplace le **code** de la Lambda, jamais son infrastructure |
| `publier-la-version.yml` | `app-store` | une release GitHub `vX.Y.Z` |
| `cask.yml` | étiquettes `brew-v*`, `brew-beta-v*` | le cask Homebrew du Mac |
| `fiche.yml` | à la main | pousse la fiche App Store depuis `app/AppStore/fiche.json` |
| `livraison-android.yml` | étiquettes `android-v*`, à la main | le bundle Android signé |
| `signature-diagnostic.yml` | à la main | ce que la clé App Store Connect a le droit de voir |

Trois règles qui traversent ces fichiers :

- **pommier remplace les scripts Python** d'App Store Connect : un binaire
  statique, épinglé par commit. Une version `x.y.0` dépose aussi son
  **événement intégré** (`app/AppStore/evenement.json`) avant la soumission.
- **Aucune clé AWS nulle part** : OIDC, et la condition sur `sub` épingle le
  dépôt et la branche. **La CI ne touche jamais à Terraform** — l'état vit en
  local.
- **Le job `tests` tourne sur un runner auto-hébergé**, la machine de l'auteur
  (`mac-local`) ; le job `Android`, sur un runner GitHub.

---

# Les tests

Relevés le 16 décembre 2026, **chaque suite lancée séparément** — sauf les deux
suites marquées « déclarées », comptées dans le code : celles du Mac et de
l'interface demandent une signature ou un simulateur dédié.

| suite | commande | épreuves |
|---|---|---|
| `pipeline` | `cargo test` | **289** |
| `backend` | `cargo test` | **216** |
| `ONTKit` | `swift test --package-path app/Packages/ONTKit` | **225** |
| `ONTData` | `swift test --package-path app/Packages/ONTData` | **97** |
| `app/Tests` | `xcodebuild test -scheme ONT` | **302** |
| `app/MacTests` | `xcodebuild test -scheme ONTMac` | **33** déclarées |
| `app/UITests` | `xcodebuild test -scheme ONTUITests` | **62** déclarées |
| `android` | `./gradlew test` | voir [`android/README.md`](android/README.md#les-tests) |

`ONTDesignSystem` et `ONTFeatures` n'ont pas de cible d'épreuves à eux : ils
sont éprouvés par `app/Tests`, qui les monte avec l'app. Le compte d'Android,
module par module, vit dans son propre README : un seul endroit pour une même
mesure. Sans la fonctionnalité `parsers` — la configuration
que prend le site —, 33 épreuves du pipeline restent applicables.

Ce qu'elles couvrent et qu'on n'attend pas d'une liseuse : le contraste de
chaque thème, la typographie sous Dynamic Type, les pierres tombales de
suppression, l'image de partage, et le corpus réel — **même vault, même octet**
d'un build à l'autre.

## Un total ne se dit pas d'un chiffre

`xcodebuild test -scheme ONT` **ne lance pas** les épreuves des paquets, ni
celles du Mac, ni `cargo`, ni Gradle. Annoncer son résultat comme « les tests de
l'app » a été fait trois fois ici, et chaque fois c'était exact et trompeur : la
mesure était juste, la question n'était pas celle qu'on croyait poser.

## Ce que la CI lance

| suite | en CI |
|---|---|
| pipeline, backend, paquets Swift, app, Mac, Android | **oui**, à chaque poussée et chaque PR |
| `app/UITests` | **une seule** épreuve, celle qui garde un défaut connu — les autres se lancent à la main |

Une épreuve n'est retenue que si elle **peut rougir** : on la retourne contre le
code d'avant, ou contre un mutant qui retire la garde qu'elle vise.

---

## Se repérer dans le dépôt

| dossier | ce qu'il porte |
|---|---|
| `pipeline/` | le contrat et sa mise en œuvre |
| `app/` | iOS et iPadOS : `Sources/App`, `Packages/`, `Widget/`, `Tests/`, `UITests/` |
| `app/MacSources/` | la liseuse macOS — cible `ONTMac`, et `MacTests/` |
| `app/AppStore/` | la fiche, l'événement intégré — voir son `LISEZ-MOI.md` |
| `android/` | la liseuse Android |
| `backend/` | la Lambda Rust, son Terraform, son propre README |
| `scripts/` | `corpus.sh` d'abord ; puis captures, atelier, déploiement, appareils |
| `docs/` | l'architecture de l'app, le chiffrage AWS, les comptes OAuth, les schémas |
| `dist/` | **engendré** — jamais committé |

`scripts/corpus.sh` est le geste qu'on répète : pipeline, engendrement des DTO,
recopie dans les ressources, `xcodegen`. Quatre choses qui vont toujours
ensemble et qu'on ne veut pas voir se désynchroniser.

## État du corpus public

Build du 16 décembre 2026, vault public au commit `479cfc3`.

| | |
|---|---|
| slots | **5 rédigés sur 70** |
| unités | 42 chapitres et 5 introductions — **938 versets** |
| lexique | 160 entrées — **3 358 occurrences indexées** |
| sortie | 6,7 Mo |

Le relevé courant vit dans `dist/report.md` ; c'est lui qui fait foi, pas ce
tableau.

---

## Les dépôts voisins

| dépôt | ce qu'il porte |
|---|---|
| [`ONTBibleTranslation`](https://github.com/ONTBible/ONTBibleTranslation) | le vault — la traduction, **la source de tout le reste** |
| [`ONTBibleWebapp`](https://github.com/ONTBible/ONTBibleWebapp) | [ontbible.com](https://ontbible.com) |
| [`homebrew-ont`](https://github.com/ONTBible/homebrew-ont) | le tap Homebrew de la liseuse du Mac |

Les trois premiers portent le même ruleset : passage par pull request,
**signatures exigées**, suppression de la branche après fusion, CI au vert
exigée avant fusion.

---

Traduction et direction : **Gloire Bikouta**.
