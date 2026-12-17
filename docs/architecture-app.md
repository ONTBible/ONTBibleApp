# Les liseuses Apple — l'architecture

Une base de code pour **iPhone, iPad et Mac** : quatre paquets Swift partagés,
et deux racines d'application. Ce document dit où vit chaque responsabilité, et
pourquoi pas ailleurs.

Android reproduit ce découpage module pour module — voir le
[README](../README.md#iii-android), partie III.

---

## 1. Le graphe des modules

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="diagrams/modules-app-dark.svg">
  <img src="diagrams/modules-app-light.svg" alt="L'app, racine de composition — Sources/App pour iOS et iPadOS, MacSources pour macOS — assemble, injecte et route. Elle monte ONTFeatures, les écrans et leurs modèles : Qahal, Reading, Lexicon, Search, Chuqqot et You. Elle branche aussi ONTData, les adaptateurs : bundle, disque, réseau, trousseau. ONTFeatures dépend du design system et d'ONTKit, dont il ne connaît que les ports. ONTDesignSystem — jetons, thèmes, surfaces, moteur de rendu des trois niveaux — dépend d'ONTKit. ONTData implémente les ports d'ONTKit. ONTKit, le domaine, n'a aucune dépendance.">
</picture>

Lu dans les `Package.swift` :

| paquet | dépend de | ne peut pas voir |
|---|---|---|
| `ONTKit` | rien | SwiftUI, le disque, le réseau, AWS |
| `ONTData` | `ONTKit` | les écrans, le design system |
| `ONTDesignSystem` | `ONTKit` | le disque, le réseau |
| `ONTFeatures` | `ONTKit`, `ONTDesignSystem` | **`ONTData`** |
| l'app (`Sources/App`, `MacSources`) | les quatre | — |

**Les flèches ne remontent jamais**, et c'est le compilateur qui le fait
respecter. Des paquets SPM et non des dossiers : un dossier est une convention
qu'on oublie, un module est une barrière. Le jour où quelqu'un écrit
`import ONTFeatures` depuis `ONTKit`, la compilation casse — c'est le but.

## 2. Ports et adaptateurs

La ligne la plus importante du tableau est la quatrième : **les écrans ne
connaissent pas les données.**

```text
ONTKit        déclare   protocol CorpusRepository { … }          ← le port
ONTData       fournit   DiskCorpusRepository: CorpusRepository   ← l'adaptateur
ONTFeatures   demande   un CorpusRepository, sans savoir lequel
Sources/App   branche   DiskCorpusRepository(dossier: …) dans l'écran
```

C'est l'architecture hexagonale (*ports & adapters*). Trois conséquences
concrètes :

- **un écran s'éprouve sans bundle ni disque** : on lui branche une doublure ;
- **l'atelier ne demande aucun code d'écran** : l'app branche les mêmes dépôts
  sur un autre dossier (`atelier/actif/`), et tous les onglets le lisent ;
- **le Mac et l'iPhone partagent les écrans** : seule la racine change.

Le branchement vit dans `Sources/App/Composition.swift`.

---

## 3. Ce que contient chaque paquet

### ONTKit — le domaine

| dossier | ce qu'il porte |
|---|---|
| `Corpus/` | `Inline`, `Block`, `Corpus`, `BookNaming` (nom court ou complet), `Registre` (les ponts) |
| `Glossary/` | le lexique, les noms propres, l'index alphabétique |
| `Reader/` | surlignages, position, onglets de lecture, verset du jour, partage, Bible externe |
| `Account/` | compte, profil, droits, capacités du serveur, nom d'usage |
| `Navigation/` | le routeur, la sélection |
| `Search/` | la recherche |
| `LanguesSources/` | les témoins hébreux |
| `Text/` | l'isolation bidirectionnelle |
| `Ports/` | **les protocoles de dépôt** — ce que les adaptateurs implémentent |

Des structures et des protocoles. Aucun `import SwiftUI`, aucun accès disque,
aucun réseau — comme le domaine du backend Rust, dont les épreuves tournent
sans AWS.

### ONTData — les adaptateurs

| dossier | ce qu'il porte |
|---|---|
| `Bundle/` | le corpus embarqué ; `SchemaMapping` traduit les DTO engendrés en types du domaine |
| `Local/` | le disque — corpus mis à jour, profil, lecteur, onglets récents |
| `Remote/` | le réseau — `CorpusUpdater`, `AtelierUpdater`, `SourcesUpdater`, l'API, le trousseau |

C'est **le seul endroit** qui connaît le format JSON du pipeline, un chemin de
fichier ou une URL.

### ONTDesignSystem

| dossier | ce qu'il porte |
|---|---|
| `Tokens/` | `ONTColors`, `ONTGamme`, `ONTMetrics` |
| `Typography/` | `ONTTypography` (le texte de lecture), `ONTUI` (l'interface) |
| `Theme/` | `ONTTheme` — Parchemin, Clair, Sombre, Mystique |
| `Text/` | **`ONTTextRenderer`** — le rendu des trois niveaux |
| `Surfaces/` | cartes, feuilles, bandeaux, le fond vivant du verset du jour |
| `Components/`, `Motion/`, `Share/` | composants, mouvement, image de partage |
| `Catalog/` | `DSCatalog` — le catalogue vivant, en build de développement |

`ONTPlateformes`, qui y vit aussi, porte les écarts entre plateformes : une vue
déclare une intention — « ce titre est compact » —, jamais un système.

### ONTFeatures — un module par onglet

`QahalFeature`, `ReadingFeature`, `LexiconFeature`, `SearchFeature`,
`ChuqqotFeature` (l'onglet Ḥuqqot), `YouFeature`. Chacun en deux couches :

```text
ReadingFeature/
  Application/    les modèles @Observable — ils orchestrent les ports
  Presentation/   les vues SwiftUI
```

Le domaine et les données sont **partagés**, pas dupliqués par onglet : Bible,
Lexique et Recherche lisent **le même corpus**. Le dupliquer créerait trois
vérités.

---

## 4. Le design system

### La couleur

`ONTColors.swift` fait foi — chaque jeton y porte sa valeur, sa source et son
contraste mesuré. Les repères :

| jeton | valeur | d'où |
|---|---|---|
| bordeaux | `#421B26` | relevé au pixel sur le logo |
| or | `#CDBE83` | l'or du logo — texte sur bordeaux, numéros de verset |
| nuit | `#18090D` | le fond d'ontbible.com |
| surface de nuit | `#261016` | `--color-surface` du site |

**La référence de la nuit est le site** : une teinte se retouche dans
`ONTBibleWebapp/style/`, puis se reporte ici — jamais l'inverse.

**Le contraste vise au-dessus d'AA**, et le motif est écrit : la liseuse est
pensée pour un lecteur atteint de kératocône. `app/Tests/ThemeContrastTests.swift`
mesure chaque thème. Une exception est assumée par l'auteur : l'or des
intraduisibles sur parchemin, à 3,11:1.

### La typographie

Chaque niveau du texte a son style, adossé au `CLAUDE.md` du vault (§2.1). Les
niveaux se distinguent par **la couleur, la taille et l'espace**, jamais par
l'italique seul. Tout suit Dynamic Type ; aucune vue ne porte de taille en dur.

### Le catalogue

**Un composant ajouté sans sa ligne de catalogue est un composant qu'on
oubliera.** `DSCatalog` s'ouvre depuis l'onglet « Vous » en build de
développement.

---

## 5. Le Mac : ce qui lui est propre

`ONTMac` monte les mêmes écrans que l'iPhone : `RacineMac` appelle `BibleTab`,
`QahalTab`, `LexiconTab` comme le fait `RootView`. Ce qui diffère est la
coquille — une `NavigationSplitView` et sa barre latérale d'un côté, une
`TabView` de l'autre.

### L'échelle de l'interface, et le piège des listes

⌘= grossit l'interface (`ONTEchelleUI`), puisque Dynamic Type est inerte sur
macOS. Deux chemins mènent au texte :

- **déclarer la fonte** — `ONTUI.body`, `ONTUI.points(14)` — marche partout ;
- **s'en remettre à l'environnement** marche partout **sauf dans une `List`**.

Une `List` de macOS ne transmet pas `\.font` à ses lignes : elle leur pose la
fonte système de son style. Mesuré au pixel, facteur forcé à 1,5 :

| ce qu'on pose | dans une `List` |
|---|---|
| rien, ou `.font()` sur la `List` ou une `Section` | ne suit pas |
| `.font()` sur un `Text` de ligne | suit |
| `.font()` sur un `Label` de ligne | ne suit pas |
| un `LabelStyle` | suit |

D'où `FonteDesListes`, deux styles posés une fois sur le détail
(`MacSources/RacineMac.swift`, éprouvé par `MacTests/EchelleDeLInterfaceTests.swift`).

---

## 6. D'où vient ce découpage

Il reprend les frontières de **Pinkha** — paquets SPM, catalogue vivant — et le
découpage en couches de **Coco** (`domain`, `data`, `application`,
`presentation`). Il a remplacé, en août 2026, un premier jet où une même classe
chargeait les fichiers, les mettait en cache et répondait aux requêtes, et où
les vues appelaient le corpus directement.

Jusqu'au 16 décembre 2026, ce document était resté la **proposition** de ce
découpage, avec son schéma d'origine — qui reliait `ONTData` à `ONTFeatures`.
Le `Package.swift` ne le fait pas, et c'est lui qui fait foi.
