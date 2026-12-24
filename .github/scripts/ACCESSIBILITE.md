# L'étiquette d'accessibilité — ce qui est mesuré, et ce qui ne l'est pas

Apple montre depuis le 5 octobre 2026 une **Accessibility Nutrition Label** :
neuf cases sur la fiche, qui disent si l'on peut se servir de l'app avec
VoiceOver, en gros texte, à fort contraste, et le reste.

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

### ⚠️ Reduced Motion — câblé, épreuve à l’écran en cours

`ONTMouvement.avec(reduit:_:_:)` : `withAnimation` qui s'efface quand le
système le demande. Une seconde surcharge porte la clôture de fin
(`completion:`) ; en mode réduit elle exécute le corps **et appelle la clôture
elle-même** — le pli de `ChapterSwipe` y rend un verrou (`enTransition`), et
une clôture jamais appelée tuerait le glissement pour la séance, chez ceux-là
seuls qui ont activé le réglage.

> **Une règle qu'il faut se rappeler à chaque appel n'est pas une règle,
> c'est un pari répété.** Le paramètre est obligatoire, donc l'oubli devient
> une erreur de compilation.

**L'état, mesuré le 24 décembre 2026 sur `device`** — les appels de
`withAnimation` qui ne lisent pas le réglage, hors commentaires :

| où | appels | état |
|---|---|---|
| `BibleTab`, `ChapterSwipe`, `ChapterView`, `FeuilleDuVersetSource`, `AvecOuverture`, `BarreLateraleONT` | 0 | câblés (PR #407 puis sa reprise) |
| `FeuilleDuVersetSource` — agrandir, réduire | 2 | **déjà conformes** : un `guard !reduceMotion` les court-circuite |
| `ONTRevealDrawer` | 1 | **déjà conforme** : la courbe devient un fondu de 0,2 s |
| `RecentsTab` | 0 | câblés (30 appels), et `GroupsList` lit désormais le réglage |
| `GroupSwitcher` | 0 | 3 câblés ; les 3 autres passaient déjà par `spring`, nulle en mode réduit |

`AvecOuverture` lisait le réglage pour **raccourcir l'attente** de l'écran
d'ouverture, pas pour éteindre sa fermeture : `fermetureDeLOuverture`, le seul
mouvement long de l'app (0,45 s), jouait à chaque lancement. ==Consulter le
réglage n'est pas le respecter.==

**Ce que les épreuves de Récents ont mesuré, le 24 décembre** : les 15
épreuves de cartes et de groupes passent, réglage allumé et relu à 1 pendant
toute la série. Elles prouvent que **les gestes tiennent sans mouvement** —
aucune clôture perdue, aucun verrou resté pris. Elles ne prouvent pas que
rien ne glisse : ça se regarde à l'image.

> **Le simulateur efface le réglage juste après son démarrage.** Écrit par
> `defaults write com.apple.Accessibility ReduceMotionEnabled` dans les
> premières secondes, il retombe à 0 avant la première épreuve — et la série
> tourne en mouvement normal sous un titre qui dit le contraire. L'écrire une
> fois le simulateur posé, et le relire pendant la série.

**La catégorie reste non déclarée** : plus aucun `withAnimation` n’échappe au réglage, mais
la compilation ne dit rien des transitions implicites —
`.animation(_:value:)`, `.transition(_:)`. Il faudra allumer « Réduire les
animations » et parcourir les tâches principales.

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

**Il ne crée pas la première déclaration.** Il en faut une par famille
d'appareils, et leurs valeurs ne sont pas documentées non plus. La première se
fait en un clic : `App Store Connect → App Accessibility → le questionnaire`.

> **Un geste manuel qu'on fait une fois vaut mieux qu'un geste automatique qui
> se trompe à chaque fois.**
