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

### ⚠️ Reduced Motion

    @Environment(\.accessibilityReduceMotion)    2

Seulement `ONTSplash` et `AvecOuverture`. Toute animation qui ne le consulte
pas rend la déclaration fausse.

### ❌ Differentiate Without Color

    accessibilityDifferentiateWithoutColor       0

**Les cinq couleurs de surlignage ne se distinguent que par leur teinte.** Qui
ne les perçoit pas ne peut pas les séparer. À tenir : une forme, un motif ou
un liseré par couleur.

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
