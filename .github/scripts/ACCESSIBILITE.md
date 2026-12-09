# L'étiquette d'accessibilité — ce qui est mesuré, et ce qui ne l'est pas

Apple montre depuis le 5 octobre 2026 une **Accessibility Nutrition Label** :
neuf cases sur la fiche, qui disent si l'on peut se servir de l'app avec
VoiceOver, en gros texte, à fort contraste, et le reste. **Neuf sur iPhone et
iPad, huit sur Mac** — le détail est sous `Larger Text`, et il n'est pas de
notre fait.

Sa barre n'est pas « l'app en a un peu » :

> *« users must be able to complete **all** of the app's primary tasks with
> that feature »* — Apple

> **Une étiquette fausse trompe exactement les gens qui en dépendent.** Et
> elle se vérifie en revue. On ne déclare que ce qui est mesuré, et la mesure
> vit ici pour que le prochain n'ait pas à la refaire.

Les tâches principales de l'ONT, qui servent d'étalon : **lire un verset**,
**chercher**, **ouvrir une fiche d'intraduisible**, **surligner**.

---

## Déclarées — mesure à l'appui

### ✅ Dark Interface

    Color(.white) / Color(.black) en dur        0
    UIUserInterfaceStyle dans le plist          absent
    NSRequiresAquaSystemAppearance              absent

Rien ne force le thème clair : l'app suit le système.

### ✅ Larger Text

    @ScaledMetric(relativeTo: .body)            21 emplois
    .font(.system(size:)) figé                   27, décoratifs

`ONTMetrics`, `ONTTheme`, `ONTDailyCard` mettent tous leurs espacements à
l'échelle du curseur système.

⚠️ `dynamicTypeSize` est **inerte sur macOS** — ce n'est pas un oubli, et
`ONTNavigationChrome` le documente. `@ScaledMetric(relativeTo: .body)` est ce
qui marche des deux côtés.

#### La case n'existe pas sur Mac — et le champ, lui, existe

**Mesuré le 9 décembre 2026**, run Fiche `48278744384` sur `device` @ `f34e398`,
après que #406 eut fait imprimer ce qu'Apple rend. Il rend **une déclaration par
famille d'appareils**, et elles n'ont pas le même nombre de drapeaux :

| famille | drapeaux booléens | `supportsLargerText` |
|---|---|---|
| `IPHONE` | 9 | `true` |
| `IPAD` | 9 | `true` |
| `MAC` | **8** | **`None`** |

Le champ **est bien là** dans la ressource `accessibilityDeclarations` du Mac ;
c'est sa **valeur** qui est nulle. Apple ne retire pas l'attribut, il le laisse
**non applicable** — Dynamic Type n'existant pas sur macOS.

> **« Absent » et « non applicable » ne se répondent pas de la même façon.**
> Un `if "supportsLargerText" in attributs` serait **vrai** sur Mac et poserait
> une question qui n'a pas de réponse. C'est `isinstance(v, bool)` qui trie — et
> c'est pourquoi le script dit « 8 drapeaux » puis « hors drapeaux » à côté.

Ce qui tient lieu de curseur sur le Mac est l'échelle d'interface de l'app
elle-même — `ONTEchelleUI`, ⌘+ / ⌘−, sept crans de **0,85 à 1,5**
(`TaillesAuClavier.interface`). Elle est **distincte** du corps du texte
biblique (⌘⇧=), et ni l'une ni l'autre n'est Dynamic Type : les trois réglages
ne se confondent pas. La formulation « macOS n'a pas la case Larger Text » était
juste côté interface web, et incomplète côté API.

**Reste à mesurer** : les libellés composés du Mac au dernier cran, 1,5×. La
marge est de 1,66× au cran par défaut ; l'estimation donne ~1,11× à 1,5×, et
elle est optimiste, `ONTSpacing` grandissant du même facteur.

### ✅ Sufficient Contrast

Rapports WCAG calculés sur la palette réelle (`ONTColors.swift`) :

| paire | rapport | niveau |
|---|---|---|
| texte or `#CDBE83` sur fond profond `#18090D` | **10,42:1** | AAA |
| texte or `#CDBE83` sur bordeaux `#421B26` | **7,97:1** | AAA |
| or sombre `#A68750` sur fond profond | **5,72:1** | AA |

WCAG exige 4,5:1 pour le texte courant. Les trois passent.

---

## Non déclarées — et ce qui manque pour les tenir

### ⚠️ VoiceOver

    accessibilityLabel et consorts              41 occurrences
    fichiers couverts                            9

Insuffisant pour affirmer que **les quatre tâches principales** passent sans
l'écran. À tenir : étendre les étiquettes, puis **tester VoiceOver allumé**,
et consigner le résultat ici.

### ✅ Reduced Motion — les douze sont câblés

`ONTMouvement.avec(reduit:_:_:)` remplace `withAnimation` partout : l'animation
s'efface quand le système la refuse.

> **Une règle qu'il faut se rappeler à chaque appel n'est pas une règle,
> c'est un pari répété.** Le paramètre est obligatoire, donc l'oubli devient
> une erreur de compilation.

**L'état, mesuré le 8 décembre 2026** — plus aucun `withAnimation` nu dans
`app/Sources`, `app/MacSources` ni `app/Packages`, hors la primitive elle-même :

| fichier | paquet | appels |
|---|---|---|
| `FeuilleDuVersetSource` + `CarteDuMot` | ONTFeatures | 5 |
| `ChapterSwipe` | ONTFeatures | 3 |
| `ChapterView` → `VerseActionBar` | ONTFeatures | 1 |
| `BibleTab` | ONTFeatures | 1 |
| `BarreLateraleONT` | app/Sources | 1 |
| `AvecOuverture` | app/Sources | 1 |
| `ONTInteraction` → `ONTApparition` | ONTDesignSystem | 1 |
| `ONTSegments` | ONTDesignSystem | 1 |

Compilé **pour les deux plateformes** : `ONTMac` sur macOS, `ONT` sur iOS
Simulator, à neuf dans un worktree propre.

#### Trois corrections au relevé précédent

**`FeuilleDuVersetSource` en comptait 5, pas 6.** La sixième occurrence est un
**commentaire** qui cite `withAnimation` en prose, ligne 530. ==Un compte de
chaînes attrape ce qui parle du code autant que le code.==

**`AvecOuverture` n'était pas « déjà conforme ».** La vue lit bien
`accessibilityReduceMotion` — mais pour **raccourcir l'attente** de l'écran
d'ouverture, pas pour éteindre son animation :

    duree = reduireLeMouvement ? 1.2 : total                    ← le réglage sert ici
    withAnimation(ONTMouvement.fermetureDeLOuverture) { … }     ← et pas ici

C'est le piège que les chuqqot du dépôt nomment : ==écrire la justification
donne le sentiment d'avoir fini==. La vue consultait le réglage, donc le sujet
paraissait clos — et la seule chose qui bougeait ne le consultait pas. C'était
le pire endroit possible : `fermetureDeLOuverture` dure 0,45 s, c'est **le seul
mouvement long de l'app**, et il joue **à chaque lancement**.

**Le geste n'était pas mécanique.** SwiftUI a **deux** `withAnimation`, et le
pli de `ChapterSwipe` emploie celui qui porte une clôture de fin
(`completion:`). D'où une seconde surcharge, `avec(_:_:_:completion:)`.

Elle ne se contente pas de passer `nil` : en mode réduit elle exécute le corps
et **appelle la clôture elle-même**. La raison tient en une phrase — ==ce qui
est en jeu là n'est pas du décor, c'est la remise d'un verrou==. Si la clôture
ne se déclenchait pas, `enTransition` resterait vrai et le glissement serait
mort pour le reste de la séance ; **uniquement** chez les gens qui ont activé
le réglage, et sur un chemin qu'aucune épreuve ne parcourt par défaut.

#### Ce qui reste avant de déclarer la catégorie

La compilation prouve que **plus aucun appel n'échappe au réglage**. Elle ne
prouve pas que l'app *paraît* immobile : restent les transitions implicites —
`.animation(_:value:)`, `.transition(_:)`, les changements animés par défaut
d'une `List` ou d'une `NavigationStack`.

> ==Un contrôle qui ne peut regarder qu'un seul mécanisme ne dit rien des
> autres.== Le câblage ferme la porte des `withAnimation` ; il ne dit pas
> combien il y a de portes.

À tenir avant de cocher la case : relever les `.animation(` et `.transition(`,
puis **allumer « Réduire les animations » et parcourir les quatre tâches
principales** — c'est la seule mesure qui porte sur ce que l'on voit.

### ✅ Differentiate Without Color — corrigé

`ONTColors.highlight(_:_:)` disait lui-même le problème :

> *« La saturation est conservée : c'est elle qui fait qu'on reconnaît « le
> bleu » et « le rose » l'un de l'autre à travers cinq surlignages. »*

C'était exactement la dépendance que la catégorie demande de retirer.

`ONTColors.highlightSymbole(_:)` donne à chaque teinte une **silhouette** :

| couleur | forme | contour |
|---|---|---|
| `gold` | `circle.fill` | sans angle |
| `olive` | `square.fill` | quatre angles droits |
| `sky` | `triangle.fill` | trois angles, pointe en haut |
| `rose` | `diamond.fill` | quatre angles, pointes aux axes |
| `violet` | `hexagon.fill` | six côtés, facetté |

Posée partout où il faut les **séparer** :

    le sélecteur de couleur     ChapterView, sur chaque pastille
    « Mes surlignages »         au-dessus du filet de chaque ligne

Trois épreuves le tiennent (`ThemeContrastTests`) : chaque couleur a sa
forme, aucune forme n'est partagée, et toutes sont pleines — un contour fin à
9 points disparaît.

> **Une information portée par la seule couleur n'est pas portée pour tout
> le monde.**

⚠️ **La catégorie n'est pas déclarée pour autant** : le voile sur le verset
lui-même reste une teinte seule. Cinq surlignages dans un même chapitre ne se
séparent donc pas encore à la lecture — seulement dans le sélecteur et dans
la liste.

### ❓ Voice Control

Non mesuré. Dépend de ce que les contrôles standards donnent gratuitement, et
d'un test réel.

### ➖ Captions · Audio Descriptions

Sans objet : l'app ne porte ni vidéo ni audio.

---

## Pourquoi `accessibilite.py` lit avant d'écrire

**Les noms des neuf attributs ne sont documentés nulle part** — ni dans la
référence d'Apple, ni dans la spec OpenAPI. Les implémentations tierces
parlent de « tous les `supports*` » sans les lister.

> **On ne devine pas un nom de champ.** Un nom deviné passe la requête,
> l'attribut inconnu est ignoré en silence, et l'on croit avoir déclaré.

Le script demande la déclaration existante, lit les noms qu'Apple rend, et
n'écrit que ceux qu'il reconnaît. Ce qu'il ne reconnaît pas, il le nomme à
l'écran.

**Et il trie sur le type, pas sur la présence** — `isinstance(v, bool)`. Un
attribut peut être rendu avec la valeur `None`, ce qui se lit « cette famille
d'appareils ne connaît pas cette fonctionnalité » et non « on ne l'a pas
déclarée ». Le Mac est exactement ce cas pour `supportsLargerText`. Un tri sur
`in attributs` l'aurait pris pour une case à cocher, et un `PATCH` à `true`
aurait affirmé du Mac ce qu'Apple n'y mesure pas.

**Il ne crée pas la première déclaration.** Il en faut une par famille
d'appareils, et leurs valeurs ne sont pas documentées non plus. La première se
fait en un clic : `App Store Connect → App Accessibility → le questionnaire`.

> **Un geste manuel qu'on fait une fois vaut mieux qu'un geste automatique qui
> se trompe à chaque fois.**
