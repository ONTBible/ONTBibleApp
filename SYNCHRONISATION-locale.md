# Les entrées locales de ONTBibleApp

Ce fichier porte ce que **ce dépôt seul** a appris : une barre latérale qui ne
se ferme pas, un test qui rougit chez lui. Il ne voyage jamais.

`SYNCHRONISATION.md`, à côté, est une **copie engendrée** du tronc commun, qui
vit dans `ONTBible/ONTBibleTranslation`. Le workflow Journal la réécrit en
entier : une entrée locale écrite là-bas disparaîtrait au prochain passage.
Elle s'écrit donc ici, avec la marque `*(local)*` dans son titre.

Les vingt-sept premières entrées ont déménagé du journal le 23 décembre 2026,
le jour où le receveur est arrivé dans ce dépôt.

---

## 31 décembre 2026 — la Bible imprimée en 3D, et un dos qui étirait sa marque *(local)*

**Vous → La Bible imprimée** montre le livre à venir, qu'on tourne du doigt
(iOS seulement ; ni le Mac ni Android n'ont la vue). Tout est calculé :
géométrie, cuir et tranches dans `PrintedBibleFeature`, sans fichier 3D.

`scripts/render-printed-bible.sh <dossier>` en tire cinq images sur le Mac, en
quelques secondes et sans simulateur : c'est par là qu'on juge une retouche.

Le dos se paramètre **par la longueur**, pas par l'angle (`BookShape.spineArc`).
Par l'angle, ce qui est marqué au milieu d'un dos bombé s'élargit d'un tiers, et
la montagne sortait écrasée alors que son dessin était juste.

## 3 septembre 2026 — une feuille du Mac ne se ferme pas d'un clic à côté *(local)*

Deux captures, deux griefs : « le bas de l'interface est pas ouf, en plus cliquer
à l'extérieur ne ferme pas la modal ». Les deux sortent de la **présentation**,
et aucun n'est réparable depuis le contenu.

- **Le bandeau gris.** Un `ToolbarItem(.confirmationAction)` posé dans une
  `.sheet` du Mac descend dans une barre qu'**AppKit** dessine, en gris du
  système, sous une carte qui porte l'aubergine. Ni `presentationBackground` ni
  le thème ne l'atteignent : la barre est hors de la vue.
- **Le clic à côté.** Une feuille du Mac est modale à sa fenêtre par
  construction. Il n'existe pas d'API pour la refermer d'un clic dehors — ce
  n'est pas un réglage manquant, c'est ce qu'est une feuille.

D'où `ONTFeuille` : sur iOS `.sheet` reste `.sheet`, à l'identique ; sur le Mac
l'app dessine la carte, avec le voile, la croix et ⎋.

### Ce qui traverse

**La règle vaut pour les trois plateformes, pas seulement pour le Mac** : une
modale se ferme au clic à côté. iOS l'a par le glissement, le Mac vient de
l'avoir — **et Android l'avait déjà**, vérifié plutôt que supposé : ses trois
modales (`MainActivity.kt:961`, `:976`, `:987`) sont des `ModalBottomSheet` de
Material 3, dont le tap sur le voile appelle `onDismissRequest`, et les trois y
vident bien leur état.

Rien à porter, donc. Ça méritait d'être écrit quand même : le jour où l'une
d'elles deviendrait une `Surface` posée à la main, elle perdrait le geste sans
que rien ne le dise — c'est un défaut de la présentation, invisible dans le
contenu, exactement comme celui qu'on vient de corriger ici.

### La surimpression est la sœur, pas la fille

Posée **après** `.ontTheme(from:)`, la carte sortait en clair sur une app en
aubergine, et son voile — dont l'opacité dépend du mode — devenait invisible.
Le contenu d'un `.overlay` est le frère de la vue à laquelle on l'attache : il
ne voit pas l'environnement que les modificateurs d'avant ont posé.

Vu à la capture, invisible à la lecture. C'est aussi pourquoi la carte se rend à
la **racine** et non au point d'appel : dans un `NavigationSplitView`, un voile
posé dans `ChapterView` s'arrêterait au bord de la barre latérale, qui resterait
allumée et cliquable sous une modale.

### Ce qui n'a pas pu être éprouvé, et pourquoi c'est écrit

**Le clic dans le voile lui-même ne l'a pas été.** Un poseur d'événements
CoreGraphics a été écrit ; il ne passe pas — l'accessibilité est refusée sur
cette machine, comme à `osascript`. Les captures d'avant et d'après le clic sont
identiques au bit près, y compris en visant la croix : cela ne prouve rien sinon
que l'événement n'arrive pas.

Les trois épreuves gardées portent donc sur ce que le clic **appelle** : que le
geste déposé est bien celui qu'on rend, que retirer n'enlève que la sienne, et
que c'est la dernière posée qui se dessine. Chacune a été retournée contre son
propre défaut — geste jeté, `removeAll()`, `.first` au lieu de `.last` — et
rougit sur lui seul.

---

## 3 septembre 2026 — le tour des quatorze vues, et le crasheur que la veille avait posé *(local)*

« L'app macOS paraît rigide, formes strictes ; iOS est fluffy, rebondie. » Le
constat de l'auteur, vérifié en capturant **chaque vue** du Mac — quatorze — et
quatre références iPad, en planche-contact.

### Ce que la planche a montré

- **le mouvement d'abord** : tout le Mac bougeait en `easeOut` 0,12–0,18 s, une
  rampe qui s'arrête net ; l'iPhone bouge en ressorts. Aucune animation du Mac
  ne rebondissait, pas une. D'où `ONTMouvement` — trois ressorts nommés
  (`ressort`, `ressortVif`, `arrivee`) au lieu de valeurs posées sur place ;
- **les formes** : cartes à 22 pt + liseré d'1 px + Divider sec, contre la
  feuille iPad à ~40 pt sans bordure. D'où `ONTRadius.feuille` (34), l'ombre
  seule, le filet du thème ;
- **la taille figée** : la carte faisait 66 % × 84 % de la fenêtre quel que soit
  le contenu — la note flottait dans 500 pt de vide. Le plafond se pose
  **après** la peinture : `frame(maxHeight:)` s'étire jusqu'à sa borne (la
  règle du `maxWidth: .infinity`), et peint avant lui, le fond suivait.

### Trois défauts fonctionnels, qu'on ne voit qu'en regardant chaque vue

- la **note** : « Annuler / Enregistrer » projetés dans la barre de la
  *fenêtre*, à 400 pt de la carte. Sur le Mac elle a maintenant sa mise en page
  propre, boutons dans la carte ;
- la **recherche** : son *champ* projeté pareil — `.searchable` est un vœu
  adressé à la barre d'outils la plus proche, et dans une surimpression c'est
  celle de la fenêtre. D'où `ONTChampDeRecherche`, le champ des cartes ;
- le **sélecteur** : trois captures identiques — l'app *morte*. Un
  `NavigationStack` qui pousse une étape inscrit son bouton retour dans le
  `NSToolbar` de la fenêtre ; dans une surimpression, l'insertion lève une
  exception en plein layout et AppKit abat le processus
  (`AppKitToolbarStrategy.update` sous `_insertNewItemWithItemIdentifier:`).

### Le crasheur venait de la veille, et la leçon est là

La migration `.sheet` → carte (la veille au soir) avait éprouvé quatre modales
et pas le sélecteur — le seul dont la pile **pousse** à l'ouverture. La règle
qui en sort : **dans une carte du Mac, pas de `NavigationStack` qui navigue**.
Le sélecteur garde son modèle d'étapes (`chemin`) et le rend à la main,
transitions au ressort, retour dans la carte. Ce qui projette vers la barre de
fenêtre — toolbar, searchable, bouton retour — n'a rien à faire dans une
surimpression.

### Ce qui traverse

Rien de `dist/` ni du schéma. Android : ses modales sont des `ModalBottomSheet`
Material, le système y tient la chrome — la classe de défaut n'existe pas
là-bas. Le chantier suivant est décidé avec l'auteur : micro-animations
(survol, pression) sur tout ce qui se clique, et la palette en **gammes
50→900** à la Tailwind avec les rôles sémantiques (accent, danger…) par-dessus
— ancrée sur les couleurs relevées du logo et du site, pas redessinée.

---

## 3 septembre 2026 — la refonte du mouvement, couche des fondations *(local)*

L'auteur, designer : « en termes d'UI/UX motion design on est loin, je veux une
refonte ». Ses références : Craft, CleanMyMac pour la densité de micro-
animations, ChatGPT iOS pour la tenue du branding. Sa signature, choisie sur
deux options : **rebond assumé** (amortis 0,66–0,78, dépassement visible). Sa
dose : « limite trop — si y en a trop c'est moi qui te dirai ».

### La gamme, générée et ancrée

`ONTGamme` — six teintes × onze crans (50→950), interpolées en **OKLCH** autour
des couleurs relevées : `#421B26` **est** `aubergine800`, `#CDBE83` **est**
`or300`, la nuit du site **est** `aubergine950`, au bit près. Trois teintes
fonctionnelles accordées à la DA : `braise` (danger — terre cuite qui penche
bordeaux), `cedre` (succès — sauge boisée), `ambre` (avertissement). Le
générateur vit hors dépôt ; ses contrastes sont vérifiés à la génération **et**
re-vérifiés par `GammeContrastTests`, qui a refusé le cèdre 600 (4,4:1 sur
parchemin) avant qu'il ne soit committé — le rôle prend le 700.

Les rôles passent par le thème : `theme.danger`, `theme.succes`,
`theme.avertissement` + leurs surfaces, et deux voiles d'interaction nommés
(`voileSurvol` 7 %, `voilePression` 13 % d'encre).

### Les états d'interaction, qui n'existaient pas

Vingt-quatre `buttonStyle(.plain)` dans l'app du Mac, **aucun état de
pression**. `ONTInteraction` pose : `ONTPresse` (l'échelle cède, l'encre se
voile, le ressort ramène — `.ontPresse` / `.ontLigne`), `ontSurvol(dans:)` (le
voile épouse la forme, levée optionnelle), `ontApparition(_:)` (la cascade de
Craft — huit points plus bas, remonte au `pop`, décalée par le rang, bornée au
douzième).

Appliqué : cases du sélecteur (survol levé + pression + cascade des grilles
d'unités et de versets), segments (pression + glissement du choisi au ressort),
barre latérale (pression rejoint le survol), boutons de cadre des fiches, croix
des feuilles, balai du champ de recherche.

### Ce qui traverse

**iOS reçoit les mêmes jetons** — la gamme, les rôles, `ONTMouvement` — mais la
cascade et les survols sont posés là où iOS a déjà ses réponses système ; rien
ne double. Le site : sa palette CSS et la gamme partagent les ancres — le jour
où `ontbible.com` veut ses crans, la gamme se transpose en variables CSS depuis
le même générateur. Android : les initiatives restent à iOS ; le portage des
jetons attendra que la refonte soit arbitrée ici.

### Reste à faire, dit à l'auteur

Les listes en cartes par ligne (corpus, lexique, Vous, résultats), les rangées
restantes (NavigationLink du corpus), l'orchestration d'arrivée des écrans, le
survol des intraduisibles dans le texte, la pastille de la barre. Vue par vue,
planche à l'appui.

---

## 4 septembre 2026 — la reprise sans geste, et deux écrans passés en cartes *(local)*

### « Impossible de swiper » — les deux chemins, encore

L'auteur, depuis la vue Reprendre : ni la traîne au clic maintenu, ni le
glissement à deux doigts. `RepriseDeLecture` rendait **`ChapterView` nu**, quand
le chemin du sommaire rend `ChapterSwipe` — l'enveloppe qui porte le geste
horizontal. La même unité glissait par une porte et pas par l'autre. C'est le
motif « deux chemins, une vue » du 30 août, revenu par une porte de plus ; le
balayage n'a trouvé aucun autre `ChapterView` nu.

L'audit demandé (« scrute tout ») sur la classe cible-partielle : les rangées du
lexique et les cases de versets portaient déjà leur `contentShape` ; les
`DisclosureGroup` ont tous quitté le Mac ; les `onTapGesture` restants couvrent
leur boîte entière.

### Lexique et Vous en cartes par ligne

La leçon du lexique : deux `listRowBackground` sur la même rangée, c'est
**l'intérieur** qui gagne — le `clear` posé par-dessus n'éteignait pas la
surface d'`ontRow`, et les cartes se noyaient dans un bloc. D'où
`ontLigneDeCarte()`, un seul appel qui choisit par plateforme, au lieu de deux
qui s'empilent. Et le style : la `List` était déjà `.plain` — le bloc n'était
pas le style groupé, c'était nous.

Vous : chaque rangée sa carte, l'échec de connexion en **braise dans sa
pastille** (`theme.danger` sur `dangerSurface`) au lieu du `.red` système,
« Supprimer mon compte » teinté braise, capsules de connexion avec levée au
survol et pression. Les capsules ont servi le soir même : l'auteur s'est
connecté avec Apple sur le Mac — première connexion réussie de la plateforme.

---

## 4 septembre 2026 — la barre qui flotte pour de vrai, et l'interface qui répond au doigt *(local)*

« Tu te moques de moi pour la sidebar ? » — et le reproche était juste : le
panneau flottant avait été posé, mais la barre peignait encore son fond opaque
par-dessus la vitre. Un demi-pas livré comme un pas. La leçon est celle
d'`implementer-plutot-que-declarer`, version visuelle : une translucidité
annoncée dont rien ne traverse.

### La vitre, la vraie

`NSVisualEffectView` en `.behindWindow` — pas un matériau SwiftUI, qui ne
floute que ce que la fenêtre dessine : la translucidité de Craft traverse la
**fenêtre**, c'est le bureau qu'on devine. Voile aubergine à 0,65 par-dessus
(à 0,5, mesuré sur capture, la barre tirait au gris du système), coins 18,
marges 12, filet qui prend la lumière. La barre elle-même ne peint **plus
rien** — quatre jours de `background(theme.surface)` retirés.

### L'anneau qui se déplaçait

Le focus initial de la fenêtre a montré l'anneau du système sur la carte
« Reprendre », puis — celle-ci l'ayant décliné — sur le bouton de barre
d'outils, cerceau mauve au lancement sur les captures de l'auteur. Éteindre
l'anneau élément par élément ne faisait que le déplacer : la fenêtre s'ouvre
maintenant **sans premier répondeur**.

### Le ratio volé par les captures

`defaultSize` portait déjà le 1,29 relevé sur la référence de l'auteur — mais
chaque campagne de captures forçait 1440 × 900, et la restauration d'état le
gardait : les lancements normaux rouvraient au format App Store. Le mode
capture pose désormais `isRestorable = false`. Un outil de mesure qui modifie
l'état qu'il mesure — la troisième fois que ce motif coûte, après la vignette
de Stage Manager et le garde-fou qui mesurait la fenêtre d'avant.

### Les haptiques et le verre

`ONTHaptique` — tic (pression), cran (plis, segments), palier (cartes) — sur
le moteur que `ChapterSwipe` éprouvait déjà. Câblé dans `ONTPresse` même :
tout bouton au style de la maison sonne, sans site à instrumenter.
`ontVerre(dans:)` pose le verre du système (macOS 26, matière fine en repli)
sur ce qui flotte au-dessus du texte — la pastille de lecture d'abord. Sur
iOS, les deux ne font rien : le système y donne déjà ses retours.

---

## 4 septembre 2026 — le survol par mot, et l'attribut qui ne voyageait pas *(local)*

La table d'un livre et les résultats de recherche ont rejoint les cartes par
ligne — même recette, cascade comprise ; la carte du Qahal a pris la pression.
Le morceau qui se raconte est ailleurs : **le survol des intraduisibles**, mot
à mot, dans un `Text` de SwiftUI qui n'offre rien pour ça.

### Le mécanisme

`TextRenderer` (macOS 15) : le point du curseur descend dans le rendu, chaque
run du layout expose ses indices de caractères, et le run marqué qui contient
le point reçoit son voile avant d'être dessiné. Pas de relayout — du dessin.
Posé sur le mode étude seulement : sur la prose continue, chaque mouvement de
souris redessinerait le chapitre entier, et c'est le canon de performance.

### L'attribut qui ne voyageait pas — l'épreuve l'a tué avant un lecteur

Premier essai : une double conformité `TextAttribute` + `AttributedStringKey`,
en espérant que la marque voyage de l'`AttributedString` jusqu'aux runs du
layout. **Elle ne voyage pas.** Et rien ne l'aurait dit : un attribut perdu
donne exactement l'écran d'un survol au repos.

D'où le mode **sonde** — tous les runs marqués voilés, sans curseur — et une
épreuve de pixels : sonde et repos doivent différer sur un texte qui porte un
terme, et rester identiques sur un texte qui n'en porte pas. Elle a rougi du
premier coup sur la double conformité, et c'est elle qui a imposé le chemin
qui marche : des **plages de caractères** extraites de la chaîne finale
(césures comprises), passées au rendu comme données, recollées aux runs par
`CharacterIndex` — opaque, mais `Strideable` : le minimum du layout est le
caractère zéro, `distance(to:)` rend chaque index absolu. Le minimum et non le
premier run : l'hébreu en RTL réordonne les runs visuellement.

---

## 4 septembre 2026 — la barre flottante, construite puis écartée en main *(local)*

Trois états en une soirée : la barre opaque, la barre flottante à la Craft
(coins, marges, ombre, sol unifié), puis — l'auteur l'ayant prise en main —
le retour au **bord à bord** : « on voit que ce rendu est pas natif, ça fait
bizarre ». Il avait raison sur la sensation : les barres du Mac sont des
colonnes, pas des cartes.

Ce qui reste du voyage est le morceau qui comptait : la **translucidité** —
`NSVisualEffectView` en `.behindWindow`, le bureau qui se devine, le voile
aubergine à 0,65 — et une barre qui ne peint plus son propre fond. Le détour
n'était pas gratuit : c'est en la voyant flotter qu'on a su que ce n'était pas
elle. Décision d'auteur, consignée pour que personne ne la reconstruise.

---

## 4 septembre 2026 — la toile et les deux panneaux : Craft, lu pour de bon *(local)*

« Non, la sidebar Craft elle flotte, mec. » Exact — et la relecture de sa
capture a montré ce que la première tentative avait raté : **ce n'est pas la
barre qui flotte, c'est tout ce que la fenêtre porte**. Chez Craft, la fenêtre
est une toile plus sombre, et DEUX panneaux y sont posés — la barre *et* le
contenu — coins ronds fins, retraits de ~8 pt, ni bordure ni ombre : la
séparation se fait au ton.

C'est pour ça que la version « carte flottante » sonnait faux : un panneau
seul contre une page pleine est un objet collé sur un mur. Le flottement est
un écosystème, pas une propriété d'objet.

Construit : `Toile` (marge 8, coin 12), `PanneauDeBarre` (vitre arrière +
voile 0,65, découpé), `PanneauDeContenu` (la page de lecture, découpée),
`CouleurDeToile` (le fond du thème sous un voile noir à 0,35). Deux pièges
mesurés au passage : la matière-système de la colonne remplissait les marges
avec la même vitre que le panneau — marges posées, marges invisibles — et il
faut recouvrir son sol comme pour la page ; et une prévisualisation réduite
écrase un écart de ton réel (14,6,8 contre 48,37,40 au pixel) — juger les
retraits fins à l'échelle 1.

---

## 4 septembre 2026 — la mesure a clos le débat de la barre *(local)*

L'entrée précédente (« deux panneaux sur une toile ») était la **troisième
lecture fausse** de la même capture. L'auteur a corrigé une fois de plus — « les
trois boutons sont dans la sidebar chez Craft » — et cette fois la capture a été
**balayée au pixel** au lieu d'être relue à l'œil :

    bord gauche   : fenêtre → barre (76), sans gouttière
    zone des feux : posés SUR la barre — elle monte jusqu'au bord
    barre→contenu : 76 → 59 sur ~20 pt → 35
    bord droit    : 35 → 59 sur ~23 pt → fenêtre

**La barre est soudée ; c'est la page qui flotte**, posée sur une toile visible
en gouttière, et la hiérarchie des tons est barre > toile > page. Transposé
dans la peau : 48 > 30 > 22, vérifié sur notre propre capture au même balayage.

Quatre allers-retours pour une capture qui était là depuis le début. La leçon
est celle de toute la semaine : **une référence visuelle se mesure, elle ne se
relit pas** — l'œil a affirmé trois architectures différentes du même écran,
le balayage en a établi une en trente lignes.

---

## 4 septembre 2026 — la bidouille retirée : la barre est celle du système *(local)*

Fin du feuilleton de la barre, sur l'ordre de l'auteur : « enlève la bidouille ».
`PanneauFlottant.swift` est supprimé — vitre à la main, voile, toile, page en
panneau — et le `NavigationSplitView` rend sa colonne au système, qui la fait
translucide tout seul depuis que la barre ne peint plus son propre fond.

Le solde net de l'aller-retour tient en deux lignes de vrai : **la barre ne
peint plus rien** (c'était l'opacité d'origine, le seul vrai défaut), et la
fouille — SDK balayé, web croisé, deux sondes — a établi qu'il n'existe pas
d'API « barre flottante » : sur cette machine, la forme native est la colonne
de verre pleine hauteur, et ce qui flotte chez Craft est leur page. Quatre
constructions écrites, une gardée : celle du système.

---

## 11 septembre 2026 — le contrôle lisait ce que le pipeline venait d'écrire *(local)*

Une session voisine a rapporté que `origin/device` cassait déjà `scripts/corpus.sh`,
et a nommé le coupable : `android/app/build.gradle.kts` porte
`exclude("prononciation.json")`, et le contrôle des émissions compterait cette
**exclusion** comme une **mention** — donc comme la preuve qu'Android lit le
fichier. La cause était fausse. Le symptôme ne l'était pas.

### Ce que `.kts` ne fait pas

`Liseuse::extensions()` rend `["kt"]` pour Android, et `aspirer` compare
l'extension **entière**, par `Path::extension`. `build.gradle.kts` a pour
extension `kts`, qui n'est pas `kt` : il n'entre jamais. Un
`chemin.contains(".kt")` l'aurait laissé passer, et c'est bien le piège que le
module documentait — mais il l'avait évité. La mesure le confirme : sur un
worktree neuf de `25c219f`, `build.gradle.kts` présent avec ses deux lignes,
`corpus.sh` rend **0** et le rapport dit « Aucun écart bloquant ».

### Ce qui cassait vraiment

Le second `corpus.sh`. Pas le premier.

`Schema.swift` et `Schema.kt` ne sont pas committés : le pipeline les engendre
depuis `schema.rs`, à l'étape qui suit le relevé des émissions. Sur un arbre
neuf ils n'existent pas encore, et le contrôle ne les voit pas. Au passage
suivant ils sont là — avec la bonne extension, au milieu du source de la
liseuse, et leurs commentaires de documentation nomment les fichiers de `dist/`
qu'ils décrivent.

    run 1   Schema.kt absent    → exit 0, aucun écart
    run 2   Schema.kt présent   → exit 1, `prononciation.json` × Android

Le tableau dit, avec raison, qu'Android **ignore** `prononciation.json`. Le
contrôle trouvait le jeton dans un fichier que le pipeline avait écrit lui-même,
et accusait le tableau d'avoir tort.

C'est pour cela que la CI restait verte, et qu'elle l'est : ses deux jobs
partent d'un checkout neuf et lancent le relevé **avant** `engendrer`. Le
dernier passage sur `device` est au vert. Le défaut n'était visible que sur une
machine de travail, au deuxième geste — la forme d'intermittence qui se range en
« c'était sûrement autre chose ».

### Le faux rouge n'était pas le pire

`Schema.swift` nomme **sept des neuf jetons** du tableau. Chaque
`Lecture::Lit` d'iOS pouvait donc être satisfait par le schéma engendré seul —
c'est-à-dire satisfait *aussi* le jour où le vrai lecteur disparaît. Un faux
rouge se voit et fâche ; ==un contrôle qui ne peut plus rougir ne mesure plus
rien, et ne fâche personne==.

### Le correctif

`aspirer` refuse tout fichier dont la première ligne est la marque
`// ENGENDRÉ PAR LE PIPELINE — NE PAS MODIFIER À LA MAIN.` La marque est hissée
en `schema::MARQUE_ENGENDRE`, seul exemplaire, écrite par `codegen::swift` et
`codegen::kotlin`, lue par `emissions::aspirer` — le compilateur tient les trois
ensemble, et un fichier engendré demain sera écarté sans que personne n'y pense.
Les octets émis sont inchangés, vérifiés par `diff`.

La règle générale, qui manquait à côté de celle sur la configuration :

    la configuration de build n'est pas un lecteur
    un fichier engendré par le pipeline non plus

### L'épreuve, retournée contre le code d'avant

Trois tests, dont une paire discriminante. Garde retirée, mesurée test par test
et **nommée** — un filtre `cargo test aspirer` ne correspondait à aucun nom et
rendait « ok. 0 passed », ce qui est exactement le défaut qu'on chassait, une
couche plus haut :

    un_schema_engendre_ne_prouve_aucune_lecture   sans la garde → FAILED
    un_vrai_lecteur_kotlin_compte_toujours        sans la garde → ok
    un_gradle_kts_n_est_pas_du_source_kotlin      sans la garde → ok

Le premier rougit sur le code fautif ; les deux autres interdisent de sur-exclure
— écarter *tous* les `.kt` passerait le premier test et casserait le contrôle.
Le troisième fige la comparaison d'extension entière, que la relecture ne
distingue pas d'un `contains`.

Un piège de mesure au passage : restaurer le fichier par `mv` lui a rendu un
mtime plus ancien que le dernier build, et `cargo` a réutilisé l'objet périmé —
la suite rougissait sur un code déjà corrigé. **Un `touch` avant de conclure**,
comme pour toute vérification qui remet un fichier en place.

### Pourquoi cette entrée est locale

Rien ne traverse, et il faut le dire plutôt que de le laisser supposer. Le
tableau des émissions n'a pas bougé d'une ligne, aucun nom JSON ne change,
`dist/` sort octet pour octet identique — `diff` le vérifie sur `Schema.swift`
et `Schema.kt`. Ce qui a changé est ce que le contrôle accepte comme **preuve**,
et ce contrôle vit dans le pipeline, chez nous.

Le site est mesuré par ses `.rs`, dont aucun n'est engendré par le pipeline : sa
colonne ne pouvait pas porter ce défaut. Le vault n'entre pas dans le relevé.

Ce qui vaut ailleurs est la leçon, pas le correctif : ==un contrôle qui lit un
artefact de sa propre construction se croit informé==. Elle est ici, et elle
attendra d'avoir coûté quelque chose chez un voisin pour y monter au tronc.

---

## 10 décembre 2026, après-midi — la bibliothèque App Store Connect retirée, la flèche retournée *(local)*

PR #431 remplace les neuf scripts de `.github/scripts/` (et `exigences.txt`)
par `pommier`, un binaire Rust statique, épinglé par commit et vérifié par
SHA-256. Il ne reste dans le dossier qu'`ACCESSIBILITE.md`.

**Ce qui change de sens.** L'app fournissait du code à deux lecteurs du
dehors ; elle consomme maintenant un outil du dehors. La section « Ce qui
consomme ces dépôts du dehors » est réécrite en ce sens, et
`consommateurs-des-scripts.yml` retiré — dans la même PR, pour qu'aucune
fenêtre ne laisse `device` décrire un dossier disparu.

**Ce que la fusion avec `device` a demandé.** `eprouver-les-dependances-python.sh`
exemptait `.github/scripts/` tant qu'`exigences.txt` y déclarait, et rougissait
si le fichier disparaissait. L'exemption part avec son motif.

**Ce que la relecture d'iOS a trouvé**, sur la garde du numéro public :

- `pommier available` rend 2 sur un appel mal formé. Rangé avec « Apple n'a pas
  répondu », un drapeau renommé aurait fait de la garde un avertissement pour
  toujours. Désormais : 1 avertit, tout code inconnu **rougit**.
- le numéro était lu par `head -1` — la cible ONT — y compris dans le job macOS.
  Les trois `CFBundleShortVersionString` sont maintenant relevés, et des valeurs
  différentes arrêtent la livraison.

    Un rang là où un nom est promis : le défaut qui a fait naître `pommier`
    s'était glissé dans le workflow qui l'appelle.

**Une référence laissée telle quelle.** L'entrée « Et l'adresse est posée »
nomme `ADRESSE` dans `.github/scripts/accessibilite.py` comme la tenue de
l'adresse d'accessibilité côté app. Elle vit désormais dans `fiche.yml`
(`pommier accessibility --url …`). L'entrée est datée, on ne la réécrit pas ;
le geste qu'elle décrit — corriger l'adresse, puis relancer `fiche.yml` — reste
juste.

---

## 16 décembre 2026 — Android, Récents à la Safari, R4a : rechercher dans les onglets *(local)*

Première moitié de R4 (iOS #636, issue #629) ; le glisser-déposer suit.

- **La loupe** dans la capsule du haut, avant « … », éteinte sur un groupe
  vide.
- **En recherche** : les boutons du haut et le ☰ s'en vont (flous, remontés,
  0,12 s) ; la barre des groupes cède au champ « Rechercher dans les
  onglets », avec son effacement et un rond ✕ qui referme ; la carte « + »
  se cache.
- **Tant que rien n'est tapé**, la grille est floutée (16 dp) et voilée
  (noir à 35 % en sombre, 15 % en clair) ; toucher le voile referme. Dès le
  premier caractère, elle se montre, filtrée par tous les noms du livre :
  ONT, français, pont, nom court (`searchableNames` d'iOS).
- Quitter Récents referme la recherche.
- Le champ de filtre de l'onglet reste : c'est l'équivalent, sur Android,
  du champ de la barre d'onglets d'iOS.
- Deux textes de plus en sept langues, depuis le catalogue d'iOS.

---

## 16 décembre 2026 — Android, « ḥuqqah » dans son seul texte (iOS #668, issue #667) *(local)*

- Android n'a ni onglet ni écran Ḥuqqot : l'import du catalogue après #668
  ne change rien. Seul `chuqqah_not_readable`, propre à Android, portait le
  mot. Il passe à « ḥuqqah » en fr, en, es (ḥ U+1E25) et « Ḥuqqah » en de
  (U+1E24), avec les formes de l'assistante iOS ; ja, he et zh-Hans gardent
  フッカー, חקה, 胡卡. La clé ne change pas : c'est un identifiant.

Pour les voisins : rien.

---

## 16 décembre 2026 — Android, les noms courts des livres (iOS #674, issue #673) *(local)*

- **La règle**, dans le domaine : `BookNaming` (ontkit, `corpus/BookNaming.kt`),
  avec les huit épreuves d'iOS. Le nom affiché vaut le nom court du vault,
  ou le titre ; le titre seul en « Noms complets ». En chiffres, le numéro
  final (Alef, Bet, Gimel, Dalet, « alef » compris) passe devant.
- **Les préférences** `fullBookNames` et `bookNumbering`, décodées avec leur
  défaut : un `lecteur.json` d'avant se relit avec le nom court et l'hébreu.
- **Partout où un nom ONT de livre s'affiche**, par `LocalBookNaming`, posé à
  la racine : le sommaire et son filtre, le sélecteur et sa recherche (qui
  trouve aussi le nom affiché), l'en-tête et la pastille du chapitre, les
  Récents (cartes, pastilles, références copiées), la recherche. Pont allumé,
  le français reste en titre : c'est le nom ONT dessous qui suit.
- **Les réglages**, section « Noms des livres », sous la langue du pont :
  « Noms complets » et « Numérotation des livres » (« Alef, Bet » ou
  « 1, 2 », non traduits, exemptés au cliquet avec leur raison).
- **Hénoch** perd son « 1 » sans rien faire : Android copie `Ponts.xcstrings`
  d'iOS à la compilation.

Vérifié sur l'émulateur, en chiffres et pont éteint : « qor » trouve
« 1 El ha-Qorintiyim » et « 2 El ha-Qorintiyim ». Ce sont des titres
complets, puisque le Vault n'a pas encore écrit la colonne `Court`.

---

## 16 décembre 2026 — Android, le surlignage replié et « la Torah » (iOS #677, #679) *(local)*

- **Le surlignage des résultats** suit le repli de la recherche :
  `SearchEngine.rangeOfMatch` (ontkit) replie le texte caractère par
  caractère, et garde pour chacun la plage d'origine. « malakhi » surligne
  donc *Malʾakhi* et « hanokh » *Ḥanokh*. Avant, le surlignage repliait à
  part, sans ʾ ni ʿ : le résultat était trouvé mais pas marqué.
- **« la Torah »** : le registre retire l'article du pont avant de le
  comparer au nom ONT (`withoutArticle`). « Torah » ne se lit plus sous
  « La Torah ». L'épreuve d'iOS est portée, et elle rougit sans le
  correctif.

---

## 16 décembre 2026 — Android, Récents : glisser-déposer les cartes (R4b, issue #629) *(local)*

- **L'appui long ouvre le menu de la carte ; si le doigt part, le menu se
  referme et la carte suit**, comme le `CardHost` d'iOS. La vignette, à
  pleine taille, est dessinée par-dessus les pages ; sa case reste vide.
- **La case la plus proche du centre de la vignette lui revient** (pas du
  doigt), au plus un échange toutes les 250 ms ; les autres cartes glissent
  en 0,3 s sans dépassement (`animateItem`).
- **La grille défile au bord** : bande de 72 dp, vitesse quadratique jusqu'à
  1 200 dp/s. L'échange est retenté à chaque image, pour qu'une grille en
  butée ne garde pas la carte au-dessus de la dernière.
- **Au lâcher**, la vignette rejoint sa case en 0,3 s ; le titre revient
  250 ms après le lâcher.
- Pas de glisser en sélection ni sous un filtre (iOS `canReorder`). La carte
  tenue est épinglée dans la grille paresseuse (`LocalPinnableContainer`) :
  défilée hors de l'écran, elle garde son geste.
- Reste à faire : le réordonnancement des groupes au doigt, dans la feuille.

---

## 16 décembre 2026 — Android, Récents : réordonner les groupes au doigt (R4b, issue #629) *(local)*

- En mode Modifier, la feuille « Groupes d'onglets » porte une **poignée**
  (iOS `.onMove`). Tirée, la rangée suit le doigt, avec une ombre, et prend la
  place de sa voisine dès qu'elle en a franchi la moitié. Le groupe principal
  reste en tête.
- Les flèches ↑↓ visibles sont retirées. **Pour TalkBack**, la rangée se lit
  d'un bloc et propose « Monter » et « Descendre » (`move_up`, `move_down` :
  libellés propres à Android, valeurs de l'assistante iOS).

---

## 16 décembre 2026 — Android lit enfin le corpus téléchargé (issue #696) *(local)*

- **Le défaut** : les dépôts disque d'Android décodaient avec un `Json` par
  défaut, qui cherche le discriminant `type` quand le schéma écrit `t`. Les
  livres, le glossaire, les occurrences, les Shemot et la recherche échouaient
  donc, et `runCatching` retombait **en silence** sur le corpus embarqué. Une
  correction publiée n'atteignait pas le texte sur Android ; seul le plan
  (`corpus.json`, sans polymorphisme) passait.
- **Le correctif** : une seule fonction, `lireDuDisque`, décode tout le disque
  avec `ontJson`. Un dépôt de plus ne peut plus choisir son propre réglage.
- **L'épreuve** (`LireDuDisqueTest`) donne au décodeur les vrais fichiers du
  pipeline ; elle rougit avec l'ancien décodeur.
- iOS et le site ne sont pas concernés : ils décodent par `Codable` et par
  `serde`, avec le même schéma.

---

## 16 décembre 2026 — Android, les noms hébreux en Literata (iOS #690, issue #689) *(local)*

- **Literata remplace Jost** pour : le nom de livre en étiquette, les
  en-têtes de corpus (Bible et sélecteur), les titres de mode, l'adresse d'un
  résultat de recherche, le titre d'unité et les intertitres `##`. Jost ne
  dessine ni ʾ, ni ʿ, ni Ḥ ; Literata dessine ʾ ʿ Ḥ ḥ, et ḇ retombe sur la
  fonte système, qui l'a.
- **Les tailles** sont corrigées à hauteur d'x égale. Là où Jost était, ×0,90
  (Literata 0,507, Jost 0,460, mesurés avec fontTools). Là où la fonte
  système était, la taille ne change pas (Roboto 0,528 : un écart de 4 % qui
  ne se voit pas). Le nom de livre en ligne était déjà en Literata sur
  Android.
- **Défaut trouvé en chemin** : les intertitres de lecture sortaient dans la
  fonte et à l'encre du corps, parce que les fragments composés l'emportent
  sur le style du `Text`. `ONTTypography.enIntertitre()` donne au moteur son
  fond, comme le `fond:` d'iOS.

---

## 16 décembre 2026 — Android, l'écran Ḥuqqot (issue #273) *(local)*

- **Cinquième onglet**, entre le Lexique et la recherche, comme sur
  l'iPhone. Il montre l'index des ḥuqqot dans l'ordre de leur rang, puis la
  page d'une ḥuqqah, rendue en blocs de fiche ; le retour du système ramène à
  l'index. Quand aucune n'est publiée, il montre l'état vide « Rien à lire pour
  l'instant », avec les textes du catalogue d'iOS.
- **`chuqqot.json`** entre dans le paquet : l'exclusion de Gradle est retirée,
  et le manifeste du corpus le télécharge (`"chuqqot"`). Il est relu à chaque
  arrivée sur l'onglet.
- **Un renvoi `((cible))`** ouvre la page de la ḥuqqah si elle est publiée,
  sinon il garde le message « pas encore lisible ici ».
- Le dépôt disque des ḥuqqot lit par `lireDuDisque`, le décodeur unique
  posé par #697 (issue #696).
- Le titre d'une page de ḥuqqah est en Literata, comme les noms hébreux
  (#698) : c'est une phrase pleine de ʾ et de ʿ, que Jost ne dessine pas.
- **Le tableau des émissions du pipeline** (`pipeline/src/emissions.rs`)
  passe `chuqqot.json` à `Lit` pour Android. Sa `Lacune` a fait ce qu'elle
  promettait : la trace a paru, et le contrôle a refusé la PR tant que le
  tableau n'était pas à jour. L'épreuve qui servait de cobaye vise
  maintenant la lacune du site, la suivante.

---

## 16 décembre 2026 — Android, l'onglet Bible garde sa page (issue #699) *(local)*

- **La barre d'onglets reste pendant la lecture**, comme sur iOS. C'est par
  elle qu'on passe à Récents ou au Lexique, puis qu'on revient lire.
- **L'onglet Bible tient une pile** d'une page, comme celle d'iOS :
  - changer d'onglet en lisant la garde, et toucher Bible la rend, à la même
    hauteur ;
  - toucher Bible pendant qu'on lit, le retour ou « Terminé » ramènent au
    sommaire ;
  - une carte de Récents ouverte la remplace.
- **La lecture suit le groupe** (iOS e4a049d3) : changer de groupe dans
  Récents prépare la Bible sur l'onglet actif du nouveau groupe, ou sur le
  sommaire s'il est vide.
- **La garde d'iOS `Router.admits`** a son pendant : pendant le chargement
  d'une unité, la page à l'écran est l'ancienne, et `retenir` ne l'écrit
  plus. Sans quoi l'ancienne page s'écrirait dans l'onglet actif du nouveau
  groupe.

---

## 16 décembre 2026 — Android, l'hébreu translittéré en Literata Italic (iOS #705, issue #704) *(local)*

- **Un seul jeton** : `ONTFonts.hebreu`, une famille à une seule coupe,
  Literata Italic. Il remplace les `FontStyle.Italic` posés sur des familles
  complètes.
- **Dans le texte** : `term`, `shem` et `translit` le prennent, à la taille
  apparente de la fonte de lecture (`xHeight(face) / 0,507`). Georgia vaut
  0,536 ici : sur Android, c'est Noto Serif qui la rend (mesuré).
- **Dans l'interface** : `hebreu(RoleDHebreu…)`, pour les cas suivants.
  - Noms de livres et seconds noms.
  - En-têtes de corpus et de conteneur, titres de mode.
  - Sélecteur et son fil d'Ariane (« Parashah N » quand `n > 0` et que le
    pont est éteint).
  - En-tête et pastille de lecture, cartes de Récents.
  - Termes du lexique, titres des fiches de terme et de Shem.
- **Pas d'équivalent Android** pour l'écran des surlignages d'iOS : rien à
  porter là pour l'instant.
- L'hébreu carré garde Ezra SIL.

---

## 16 décembre 2026 — Android, gloses traduites et compte sur la ligne (iOS #710, issue #709) *(local)*

- **Les gloses se traduisent.** `Registre.gloss` lit `Gloses.xcstrings`,
  copié d'iOS comme `Ponts.xcstrings` : `copierLesDonnees`, et une entrée
  déclarée des épreuves de `ontdata`. Une glose absente de la table reste en
  français.
  - `second()` et `subtitle()` l'emploient.
  - Android n'a pas d'atelier : il n'y a donc pas d'étape « ponts du paquet »
    avant la table publique.
  - `GlossLanguageTest` lit la table réelle. Il rougit si `second()` reprend
    la glose brute.
- **Ligne de livre** : le compte (ou « à venir ») reste à droite et ne se coupe
  pas. Le nom se replie, et les trois éléments s'alignent sur la première ligne
  du nom.

---

## 16 décembre 2026 — Android a son README *(local)*

- `android/README.md` est fait sur le modèle de #702. Il décrit :
  - les modules, avec un schéma D2 (`docs/diagrams/modules-android.d2`, rendu
    sombre et clair) ;
  - ce que le build copie d'ailleurs ;
  - le corpus recouvert, la typographie ;
  - les épreuves, comptées le 16 décembre, après #711 : 328 dans 55 suites ;
  - la boucle sur l'émulateur et la livraison.
- Le README du dépôt y renvoie depuis sa section Android.
- Rien à porter chez les voisins.

---

## 16 décembre 2026 — Android, les noms de livres en Jost dans Récents (iOS #714, issue #713) *(local)*

- Sur la ligne de référence des cartes, le nom du livre est en Jost. C'est
  l'exception voulue par Gloire à l'hébreu en Literata Italic : « remets en
  Jost dans la tab Récents les noms des livres ».
- La relance au toucher de la notification d'atelier neuf est sans objet sur
  Android, qui n'a pas d'atelier. Sa seule notification est le verset du jour.

---

## 16 décembre 2026 — Android lit l'atelier (décision de Gloire) *(local)*

- Android ne recevait pas l'atelier, faute de client, et non par décision : le
  backend le sert à tout compte qui a le droit. Gloire a choisi de le porter.
- `AtelierUpdater` (ontdata) reprend le contrat d'iOS :
  - le manifeste d'abord, puis le corpus si l'empreinte change ;
  - le compte d'unités vérifié, les chemins gardés, le gzip défait ;
  - `401` et `503` valent « pas concerné ».
- **La bascule est un pointeur.** Chaque génération a son dossier, et le
  fichier `actif` la désigne. Linux ne remplace pas un dossier non vide d'un
  seul geste.
- **La déconnexion** suit #717 : la déconnexion voulue et un `403` posent
  `atelier-a-oublier`, et le lancement suivant efface l'atelier.
- **Le toucher de la notification relance vraiment l'app**, ce qu'Android
  permet : une tâche neuve, et l'ouverture rejouée.
- **Les ponts de l'atelier** passent avant la table publique, pour les noms
  comme pour les gloses.
- **La purge ne touche jamais la génération désignée**, même incomplète.
  Si le pointeur est illisible, elle ne purge rien. La marque d'oubli
  s'applique avant elle (contrat vérifié avec iOS).
- Épreuves : `AtelierUpdaterTest` (15), `PontsDeLAtelierTest` (4), avec des
  noms fictifs.

## 24 décembre 2026 — le Lexique montre l'hébreu des noms propres, et la feuille Compte ne se répète plus (iOS #923 et #952, Android #924 et #947) *(local)*

Deux retouches d'interface, sans contrat ni donnée nouvelle. Elles ne
concernent que les deux apps.

- **L'hébreu des noms propres.** Dans la liste du Lexique, les rangées des noms
  ne montraient que la translittération, alors que celles des termes portaient
  l'hébreu à droite et leur compte de passages. `RangeeDeNom` reprend la forme
  d'`EntryRow` : hébreu en police d'interface, puis le nombre de passages en
  chiffres tabulaires. Un nom sans hébreu dans les données reste sans hébreu :
  il en manque 40 sur 218, et c'est au vault de les fournir, pas à l'app de les
  deviner. Android a la même rangée (#924).
- **« Compte » une seule fois.** La feuille Compte disait son nom en titre de
  navigation, puis en en-tête de la section de connexion juste dessous, dans
  ses trois états. L'en-tête est retiré ; le pied de section reste. Relevé par
  Android, qui a fait de même (#947).

### Pourquoi cette entrée est locale

Le site a son propre lexique et sa propre page de compte, et aucune des deux
retouches ne change ce que le backend ou `dist/` lui donnent.

## 24 décembre 2026 — Android : les feuilles passent par `ONTModalSheet`, le code mort de la barre part, deux épreuves de plus (Android #939, #946, #949, #945) *(local)*

Quatre PR de la refonte Android (#788), fusionnées dans `device` au dégel.

- **#939, toute feuille passe par `ONTModalSheet`.** Un `ModalBottomSheet`
  sans `contentColor` calcule l'apparence des icônes de la barre d'état sur
  sa couleur de contenu par défaut : en thème nuit, l'heure et la batterie
  devenaient noires sur fond sombre, et rien d'autre ne le trahissait. Les
  six feuilles y passent. L'état de la feuille est créé par
  `rememberBottomSheetState(Hidden, {Hidden, Expanded})` à la place de l'API
  dépréciée. `FeuillesTest` lit les sources et refuse tout `ModalBottomSheet(`
  posé ailleurs, avec un témoin.
- **#946, `BarreDesGroupes.kt` retiré** (676 lignes de code mort depuis la
  barre flottante). Ce qui servait encore part dans `BarreDeRecherche.kt`.
- **#949, une épreuve garde l'isolement du sous-titre de chapitre.**
  `sousTitreDuChapitre()` est extraite de `ChapterScreen`, et
  `SousTitreDuChapitreTest` vérifie avec `java.text.Bidi` que le nom hébreu
  reste isolé (FSI … PDI). Le correctif d'origine date du 23 décembre (#831) ;
  il n'avait pas d'épreuve.
- **#945, le README d'Android** décrit l'atelier sous ses noms `workshop`,
  avec la table des tolérances aux deux noms. Il compte 67 suites et
  419 épreuves au 24 décembre, et dit que `CollisionDesVersetsTest` rougit sur
  un corpus local périmé : il faut le régénérer par `scripts/corpus.sh` avant
  d'accuser le code.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. Le motif de
#939, une couleur de contenu non posée qui retourne la barre d'état, est propre
à Material 3. Le site n'a pas de barre d'état, et iOS règle la sienne
autrement.

## 24 décembre 2026 — Android : l'estampille ne se pose que sur un corpus entier, et le corpus se rafraîchit en fond (Android #980, #997) *(local)*

Deux PR de parité avec iOS, fusionnées dans `device`.

- **#980 : l'estampille du corpus ne se pose que si le manifeste est
  entièrement posé.** C'est la règle d'iOS depuis l'audit externe du
  8 septembre. Android posait l'estampille même après un téléchargement
  partiel : le corpus se déclarait alors à jour avec des fichiers manquants,
  et rien ne les redemandait. `CorpusUpdater.entierementPose()` compare chaque
  empreinte du manifeste, dans la langue des fiches, à ce qui est posé.
  `EstampilleSiEntierTest` (5 épreuves) rougit si `all` devient `any`, ou si
  la langue est ignorée.
- **#997 : le corpus et les sources se rafraîchissent en fond, toutes les
  12 h.** C'est le pendant de `CorpusRefresh.swift`.
  - Un `CorpusRefreshWorker` (WorkManager) tourne avec réseau exigé,
    `KEEP`, et un premier passage à 12 h : sans ce délai, il partirait en même
    temps que la synchronisation du lancement.
  - Les 7 dépôts disque vivent dans un `ViewModel`, `CorpusReaders`, qu'un
    registre de processus retrouve. `reload()` fait `oublier()` sur chacun,
    puis la composition prévient les modèles sur le fil principal. C'est
    l'ordre d'iOS.
  - Le lancement recharge aussi à chaud quand il pose du neuf, comme
    `Composition.swift`.
  - Des verrous sérialisent les deux écrivains, le lancement et le Worker.
  - Trois écarts avec iOS sont assumés :
    - les sources posées au lancement font tout oublier ;
    - la prononciation est oubliée elle aussi ;
    - la notification de parution n'est pas portée, faute de textes
      d'interface décidés.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. Les deux PR
changent la façon dont Android consomme ce que le serveur publie déjà ; le site
ne télécharge pas de corpus, et le vault n'a rien à émettre de plus.

## 24 décembre 2026 — iOS : les sources se téléchargent enfin, une épreuve nommait un livre, et le Lexique range ʾ, ʿ et ə (iOS #963, #995, #1000, #1022) *(local)*

- **#963 : `SourcesUpdater` n'était appelé par personne.** Écrit et éprouvé en
  septembre, avec son cahier des charges (génération complète, bascule
  atomique), il n'était branché dans aucune composition. L'app lisait les
  langues sources du paquet, et aucune correction du vault ne l'atteignait
  avant la version suivante. C'est Android qui l'a vu, en portant la couche :
  il a cherché l'appel, pas le type. `Composition` lance maintenant le
  téléchargement au démarrage, lit le dossier `actif`, et recharge à chaud
  quand une génération est installée. `SourcesFolderTests` garde le choix du
  dossier.
- **#995 : une épreuve nommait un livre que le vault pouvait changer.**
  « La cause accentuée tombe sur le bon cas » visait `chazon-barukh`. Le jour
  où le vault lui a donné son témoin syriaque, l'épreuve a rougi sur `device`,
  sur `dev`, et elle a bloqué la promotion vers les testeurs : rien n'était
  cassé dans le code. Elle cherche désormais, dans le manifeste, un livre dont
  la cause vaut « témoin », et rougit avec un message clair s'il n'y en a plus.
  Android a fait le même geste (#993).
- **#1000 : la prononciation n'était pas rechargée.** Trois listes d'oubli
  recopiées (le lancement, `CorpusRefresh`, l'atelier), et aucune ne contenait
  `DiskPrononciationRepository`. `DiskReaders.forgetAll()` les remplace toutes
  les trois. #1003 a fait de même pour l'aperçu du Mac (`watchAll`).
- **#1022 : le rail du Lexique portait des lettres « ʾ » et « ʿ ».** Unicode
  tient les demi-anneaux pour des lettres (catégorie Lm) : un repli des seuls
  accents les laisse. 44 noms et 33 mots d'or se rangeaient en fin de rail, et
  les titres en ə après z. Le rail et la clé de tri passent par
  `SearchEngine.fold`, qui les repliait déjà pour la recherche.

### Ce qui se retient

- **Un type éprouvé n'est pas une fonctionnalité branchée.** Chercher qui
  l'appelle avant d'écrire « l'app fait X ».
- **Une épreuve qui nomme une donnée du vault la fige.** Chercher la donnée par
  sa propriété, pas par son nom.
- **Deux replis pour un même titre divergent.** Un seul repli, celui de la
  recherche, sert maintenant au classement.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. Android et le
site ont été prévenus du repli du rail, pour qu'ils vérifient leur propre tri.

## 25 décembre 2026 — Android : le retour prédictif des ḥuqqot, la sélection revenue à un verset, et deux gardes (Android #1025, #1027, #1033, #1035) *(local)*

Quatre PR, fusionnées dans `device` après le dégel de la promotion aux testeurs.

- **#1033 : la page d'une ḥuqqah se quitte d'un geste suivi au doigt**
  (refonte #788). Elle employait `BackHandler` : rien ne se voyait avant
  d'aboutir, et l'index revenait en haut à chaque ouverture, parce que la liste
  sortait de la composition. Désormais la page recule, l'index se dévoile
  dessous, et son `LazyListState` vit dans `ChuqqotTab`. La forme du geste
  (90 %, décalage, arrondi de 32 dp, voile à 0,32, sortie en 160 ms) est
  passée dans `ontdesignsystem` (`leavingOnBack`, `revealedOnBack`) ;
  `EcransEmpiles` l'emploie aussi, elle ne s'écrit plus qu'une fois.
- **#1035 : une sélection revenue à un seul verset le pose au-dessus de la
  carte**, pendant d'iOS #1032. La règle est `versetARemonter(avant, apres)` :
  une première sélection remonte son premier verset ; plusieurs → un seul
  remonte celui qui reste ; étendre ou réduire à plusieurs ne bouge pas la
  page. iOS #1030 (la page qui sautait en haut à la sélection) ne touche pas
  Android : la branche du titre porte sur l'écran, pas sur la sélection.
- **#1027 : une épreuve garde le rang de ʿĀdāh sous A et de Bəʾer avant
  Bina** (iOS #1022). Android rangeait déjà juste par `foldForSorting`, qui
  retire ʾ et ʿ (lettres Lm pour Unicode) et rend ə par e ; rien ne le gardait.
- **#1025 : AboutLibraries reste en 14.0.0.** La 15.3.0 écrit `maxLines = 1`
  en dur sur le nom de chaque bibliothèque, dans ses deux rangées. Un nom long
  au texte agrandi serait de nouveau tronqué. La raison est écrite à côté de la
  version.

### Un échec de CI qui n'en était pas un

La nuit du 24 au 25, la machine a dépassé une charge de 250 pour 16 cœurs.
Quatre jobs `tests` de suite sont morts au bout de 10 minutes tout rond, avec
l'annotation « self-hosted runner lost communication with the server ». Ils
n'avaient rien testé : leurs étapes n'avaient pas de conclusion. Le rouge
d'une PR se lit dans ses annotations avant de se lire comme un défaut, et une
PR rouge ne se fusionne pas pour autant : elle se relance à la décrue.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. Les quatre PR
touchent l'interface d'Android et ses épreuves ; le site n'a ni retour
prédictif, ni carte des actions, ni écran de licences.

## 25 décembre 2026 — Android : le retour d'une ḥuqqah dans la barre, et le verset du jour lu du vivier reçu (Android #1044, #1048) *(local)*

Deux PR, fusionnées dans `device`.

- **#1044 : le retour d'une ḥuqqah est dans la barre** (refonte #788, suite de
  #1033). Le bouton était posé en haut de la page et partait au premier
  défilement, pendant que la barre gardait un ☰ sans objet. Une ḥuqqah ouverte
  met désormais le retour à la place du ☰, sans titre à côté (Gloire,
  16/12/26), sur téléphone comme sur tablette.
- **#1048 : le verset du jour vient du vivier reçu**, pendant d'iOS #1047.
  `CorpusUpdater` téléchargeait `daily.json` à chaque parution, mais la carte
  du Qahal, le widget, la notification et l'aperçu du réglage lisaient tous le
  paquet, figé à la compilation, avec ses anciennes translittérations et sans
  la correction des sauts de ligne de #1037. `DiskDailyVerseRepository` lit
  dans l'ordre de Gloire (25/12/26) : l'atelier lu, sinon le publié, sinon le
  paquet. Un vivier vide ou illisible passe au suivant.

### Ce qui diffère d'iOS, et pourquoi

Le widget d'Android tourne dans le processus de l'app : il lit `files/`
lui-même, sans recopie dans un groupe d'apps. Il ignore un atelier marqué à
oublier (`WorkshopUpdater.estMarqueAOublier`), puisque seul le lancement
efface. Et une parution le **redessine** : son `updatePeriodMillis` est à
zéro, et sans ce geste il gardait l'ancien vivier jusqu'à minuit.

### Éprouvé

- `DiskDailyVerseTest`, 6 épreuves. Retirer la lecture du disque en rougit 5.
  La sixième, « rien sur le disque, le paquet », reste verte, comme attendu.
- Émulateur, réseau coupé, un vivier d'un seul verset posé sur le disque : la
  carte et l'aperçu montrent Bəřéʾshīth 3:1 au lieu de 18:26. Le vrai fichier
  a été remis ensuite.
- La garde de #1044 rougit si la barre reprend sa condition d'avant.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. Le site n'a
ni barre de ḥuqqah à la façon d'Android, ni widget, ni notification.

## 25 décembre 2026 — Android : l'aperçu du verset du jour se calcule hors du fil principal (Android #1053) *(local)*

Fusionnée dans `device` au dégel, pendant d'iOS #1052. Le vivier de l'atelier
grandit à environ 4 700 versets (1,4 Mo). L'aperçu du réglage
« Verset du jour » décodait ce vivier dans un `remember`, donc sur le fil
principal, à chaque composition du Compte. Il passe par `produceState` et
`Dispatchers.IO`. `VersetDuJourWorker.apercu` prend désormais le vivier en
argument : l'app lui passe celui qu'elle tient déjà, au lieu d'en relire un.

### Ce qui diffère d'iOS, et pourquoi

iOS calculait au lancement, sur le fil principal, les références qu'il
partage avec son widget (session iOS, 25/12/26). Android n'a pas ce calcul : son widget tourne
dans le processus de l'app et choisit le verset du jour à la demande
(`DailySelection.verse`, fonction pure de la date et du vivier). Seul l'aperçu
lisait sur le fil principal.

### Éprouvé

- `DailyPreviewOffMainThreadTest` refuse un retour au `remember` et exige le
  passage par `Dispatchers.IO`.
- Décodage de 4 700 versets sur la JVM : 75 ms à froid, environ 10 ms à chaud.
- Émulateur, réseau coupé, 4 700 versets posés sur le disque : l'aperçu
  montre Bəřéʾshīth 6:4, 0 FATAL. Le vrai fichier a été remis ensuite.
- Aucune mesure d'à-coups : le rendu logiciel de l'émulateur marque toutes les
  images comme lentes, donc la mesure ne vaut rien. Elle reste à faire sur le
  Galaxy S20+.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. La taille du
vivier vient du pipeline, et c'est la ligne d'iOS #1052 qui la porte.

## 25–30 décembre 2026 — iOS : la page de lecture, la session, le verset du jour, le Lexique *(local)*

Tout est dans `device`. Ce qui touche les trois dépôts est au tronc.

### La page de lecture tenait mal sa place

Trois défauts distincts, le même symptôme : la page saute.

- **Une branche de modificateur rebâtit la vue** (#1030). Le titre hébreu
  branchait sur `isHebrewName && !titre.isEmpty`, et le titre change dès qu'un
  verset est choisi. Le contenu changeait d'identité, SwiftUI refaisait la page
  et la restauration repartait du haut. Une branche ne porte que sur ce qui ne
  bouge pas pendant la vie de l'écran.
- **Revenir à un seul verset le repose** au-dessus de la carte (#1032).
- **Une ancre de défilement est retenue** (#1072). SwiftUI garde la dernière
  ancre de `scrollTo` en fraction de la hauteur visible. La carte des actions
  prenait sa place par `safeAreaInset` : à son départ, la page était replacée
  d'un coup, de 63 px à l'avant-dernier verset. La carte est maintenant posée
  par-dessus, et sa place est une marge au bout du texte. Au bas d'un chapitre,
  la page redescend en 0,7 s avant de rendre la marge : « un scroll inversé »
  (Gloire).
- **Deux pièges de mesure.** `ScrollGeometry.containerSize` exclut déjà les
  barres, `visibleRect` les compte. Et le soulignement pointillé qui s'efface se
  lisait comme un déplacement de 5 px : l'épreuve ne compte plus que le texte.

### Une session perdue se dit

Le serveur retirait l'ancien jeton avant que le nouveau soit arrivé (#1065). Il
reste désormais valable jusqu'à ce que son remplaçant serve. L'app annonce une
session perdue une fois, et l'écran du compte la garde (#1068). En service
depuis le 25 décembre : 6 renouvellements au nouveau format relevés le 30, aucune
erreur.

### Le verset du jour et les notifications

- L'app et le widget lisent la liste **reçue**, plus celle de la compilation
  (#1047). Un saut de ligne y rend un espace (#1037).
- Deux mois préparés au lieu de tous les versets, hors du fil principal (#1059).
- Toucher une notification fermait l'app (#1046) : la forme `async` de
  `didReceive` rappelle UIKit hors du fil principal. Employer celle à
  `completionHandler`.

### Le Lexique et le corpus embarqué

- Lettres, clés de tri et filtres se préparent une fois, hors du fil principal
  (#1071).
- **#1078 ne sautait rien** (#1091, corrigé par #1092). Elle cherchait les
  fichiers embarqués dans `data/`, un dossier que le paquet n'a pas : `books/`
  y est aplati, `shemot/` et `glossary/` sont à leur nom. L'épreuve injectait
  ses empreintes, donc passait. Elle interroge maintenant le vrai paquet.
- Un dossier à index se tient en entier : une part descendue sans son index ne
  serait jamais lue. Android recopie le paquet sur le disque et n'a pas ce cas.

### La CI

Une interface Swift périmée, laissée dans le DerivedData du runner par un autre
schéma, faisait échouer l'app. Elle est retirée avant chaque compilation (#1042).

### Ce qui n'est pas vérifié

- Choisir un autre verset pendant la redescente de la page.
- L'alerte de session perdue, vue à l'écran.
- Le temps gagné au lancement par #1059, et la fluidité du Lexique : non mesurés.

### Pourquoi cette entrée est locale

Rien n'y change la forme de `dist/`, ni la marque. Côté serveur, la forme des
réponses de session est la même pour l'app et pour le site.

## 30 décembre 2026 — iOS : Récents, la reprise d'une ḥuqqah, et la file des tests *(local)*

Quatre défauts de Récents, tous trouvés sur un film ou une capture après que
les épreuves étaient vertes :

- **un nom de groupe long couvrait le `+` et le `✓`**. Les épreuves
  s'arrêtaient à 110 points ; elles vont maintenant à 400. Et une barre dont les
  noms ont une taille fixe doit avoir des marges fixes, sans quoi le plus grand
  réglage de texte ne laisse plus de place au nom ;
- **la fin déclarée d'un ressort UIKit arrive bien après son arrivée visible**.
  Lancer un fondu dans son `completion` laissait la carte figée 0,4 s. On compte
  depuis le toucher ;
- **deux textes de tailles différentes ne se fondent pas l'un dans l'autre** :
  l'ancien s'efface, puis le nouveau paraît ;
- **une position posée pendant la poussée d'une pile est défaite à la fin**.
  `ChapterView` le savait déjà et s'y reprend en deux passes ; la page d'une
  ḥuqqah l'a appris à son tour, après un relancement seulement.

**La file des tests.** Un passage dure neuf minutes et en attendait jusqu'à
quarante-deux : dix-neuf des cinquante et un de la journée éprouvaient une
version déjà remplacée. `cancel-superseded-tests.yml` les annule (#1121).

**La charge du Mac se lit mal.** 420 de charge et la moitié du processeur libre
au même instant : les simulateurs font des centaines de petits processus. C'est
la file qui ralentissait, pas le processeur.

## 30 décembre 2026 — Android : le corpus vérifié à la réception, la session perdue, la recherche grecque et la lecture sans gloses (Android #1085, #1087, #1090, #1094, #1107, #1115) *(local)*

Six fusions dans `device`, du 25 au 30 décembre. Cinq portent une règle déjà
décidée sur iOS ; #1094 est de la refonte Android (#788).

- **Le Lexique** (#1085, #967) plie chaque titre une fois par lecture, et non à
  chaque comparaison. « Vocabulaire fixé » exige une section du document de
  référence : un mot courant n'en a pas.
- **Le corpus** (#1087, #1077) recopie du paquet les fichiers dont l'empreinte
  est celle du publié, au lieu de les retélécharger. Un fichier reçu dont
  l'empreinte ne correspond pas est refusé et signalé.
- **Le lexique grec** (#1087, #1063) a sa couche de lecture. Le disque n'est lu
  que s'il porte l'index et toutes les parts ; sinon le paquet répond entier.
- **Une session perdue** se dit au lecteur (#1090, pendant de #1068).
- **Le choix du témoin** (#1094, #788) passe en colonne quand les libellés ne
  tiennent plus côte à côte.
- **Le sigma final** vaut sigma dans la recherche (#1107, pendant de #1088).
- **Sans les gloses**, un retour du vault ne coupe plus une phrase (#1115,
  #1101, pendant de #1103). La règle est de Gloire.

### Ce qui diffère d'iOS, et pourquoi

iOS saute les fichiers identiques au paquet, par lots entiers pour les dossiers
à index. Android les **recopie** sur le disque : l'index et ses parts y sont
donc toujours ensemble, et une part corrigée seule paraît.

### Éprouvé

- Chaque règle a une épreuve, et la CI des six est verte.
- 31 des 34 fichiers français publiés étaient identiques au paquet le
  25 décembre : 7,4 Mo qui ne se retéléchargent plus.
- #1094 vue sur l'émulateur, texte à 2,0, **avant** son rebase.
- `device` @ a1e76598 lancé sur l'émulateur le 30 décembre, sans plantage : le
  corpus reçu est complet sur le disque, et 1:27 se lit d'une traite sans les
  gloses. La passe a trouvé un défaut plus ancien, #1120 : un lien vers un
  verset laissait la page en haut du chapitre.
- **Pas vu à l'écran** : la session perdue, le choix du témoin depuis son
  rebase, et la recherche « λογοσ ». À faire avant que `dev` les reçoive.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. Le contrat du
lexique grec vient du pipeline, et ses propres lignes le portent.

## 30 décembre 2026 — Android : le lexique grec, « Annuler », la fin d'un chapitre et la section Interface (Android #1118, #1126, #1128, #1132, #1136) *(local)*

- **Un lien vers un verset** amène la page à ce verset (#1126, #1120).
- **Le lexique grec** a son écran (#1118, #1063, #1064) : une seule liste avec
  l'hébreu, et des filtres par nature, langue et thème.
- **Un message bref avec « Annuler »** suit un surlignage, un surlignage retiré,
  des onglets fermés ou un groupe supprimé (#1128, #1102, #1123).
- **La suite d'une parenthèse de niveau 3** se lit après l'hébreu, à la voix de
  l'apparat (#1132, #1129, pendant de #1130).
- **Le Compte porte « Interface »** : le thème et la langue (#1136, #1099,
  pendant de #1110). Avant Android 13, la rangée « Langue » n'est pas montrée.
- **La fin d'un chapitre** fait place à la carte des couleurs, et rend la place
  sans saut quand la carte repart (#1069).

### Deux pièges, et ce qui les évite

- **Un parent qui lit un jeton de rafraîchissement ne réveille pas la page.**
  « Annuler » enregistrait le retrait et laissait la couleur à l'écran : Compose
  sautait la page, dont les paramètres n'avaient pas changé. Chaque lecture du
  surlignage lit maintenant le jeton elle-même.
- **Un message posé en bas cache la barre flottante.** Il se place au-dessus de
  la hauteur mesurée de la barre ou de la carte, jamais d'une valeur fixe.

### Éprouvé

- La CI de #1118, #1126, #1128, #1132 et #1136 est verte.
- Vu sur l'émulateur, en sombre, sans plantage : le lexique et ses filtres,
  « Annuler » (le fichier du lecteur redevient identique), « Interface » avec le
  texte à 2,0, et le dernier verset d'un chapitre au-dessus de la carte.
- L'app a téléchargé seule le grec publié : 169 fichiers.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. Le champ
`trailing` vient du pipeline (#1130), et ses propres lignes le portent.

## 30 décembre 2026, soir — Android : la « Bible externe », la langue des fiches et le titre vide (Android #1144, #1151, #1161) *(local)*

- **« Ce qu'il signifie »** ne se montre plus quand le corps d'une fiche commence
  par son propre titre (#1144). iOS a la même règle.
- **La Bible externe** (#1151, #1145) : YouVersion ou Bible Strong, pour les
  renvois vers un livre pas encore traduit. Elle manquait sur Android alors que
  la 1.1.0 l'annonce.
- **La ligne de langue d'une fiche** dit ce que la fiche montre ou déclare, et
  un mot que le grec seul écrit montre son grec (#1161, #1147, pendant de #1149).

### Ce qui diffère d'iOS, et pourquoi

Bible Strong absente, Android garde « pas encore traduit » : leur site répond 404
sur une adresse de verset. iOS applique la même règle depuis #1146.

### Deux pièges, et ce qui les évite

- **Android 11 et plus dit absente une app qu'on n'a pas déclarée.** Les deux
  paquets sont sous `<queries>` dans le manifeste, et une épreuve compare la
  liste à l'énumération.
- **Une nouveauté annoncée n'est pas une nouveauté portée.** Les notes de la
  1.1.0 ont été relues contre le code d'Android ; la « Bible externe » y
  manquait depuis le 16 décembre.

### Éprouvé

- La CI des trois PR est verte.
- Vu sur l'émulateur, en sombre, sans plantage : la section à la taille normale
  et à 2,0 ; « Ésaïe 45:18 » avec chacune des deux apps absentes ; malkhūth,
  Naqdimon et « L'aveugle de Béth-Tsaydāʾ » avec un corpus du nouveau pipeline.
- **Pas vu** : l'ouverture dans les apps YouVersion et Bible Strong installées.

### Pourquoi cette entrée est locale

Rien ne change dans `dist/`, dans le backend ni dans la marque. Le code USFM des
renvois et le champ `greek` viennent du pipeline, et leurs lignes sont les siennes.

## 30 décembre 2026, soir — Android : la feuille de filtre du Lexique en pastilles (Android #1166) *(local)*

- Des pastilles par groupe, chacune avec son nombre de fiches compte tenu des
  autres choix ; « Voir N fiches » hors du défilement ; « Réinitialiser ».
- À partir de 1,5 fois la taille du texte, une pastille par ligne, le nombre
  sous le nom, et la coche grandit avec le texte.
- Les heros Lexique et Bible partagent `ONTRadius.hero`, 26, comme iOS (#1163).

### Un piège, et ce qui l'évite

**Un nombre écrit sur un choix peut mentir sans que rien ne tombe.** Une épreuve
compare, pour chaque combinaison de filtres et de recherche, le nombre de chaque
pastille à la longueur de la liste qu'elle montrerait.

### Éprouvé

Sur l'émulateur, en sombre, à la taille normale et à 2,0 : « Grec » puis
« Verbes », « Hébreu » puis « Réinitialiser ». Aucun mot coupé, aucun plantage.

### Pourquoi cette entrée est locale

L'écran est celui de l'app Android ; rien ne change dans `dist/`, dans le backend
ni dans la marque.

## 30 décembre 2026, soir — Android : mot grec touchable, nouvel ordre des onglets (Android #1178, #1181) *(local)*

- Un mot d'or dont la clé commence par `grc-` ouvre la fiche grecque (#1176).
- Les onglets se suivent Bible, Ḥuqqot, Récents, Lexique, comme sur iOS (#1181).

### Un fait à connaître, sur la capture défilante

**Android propose « Capturer plus » sur une ḥuqqah, mais s'arrête avant la fin
d'une longue page.** Mesuré sur une ḥuqqah d'essai : arrêt vers 6 600 pixels, soit
un peu plus de deux écrans. Avec le plafond système `screenshot.scroll_max_pages`
relevé, la même page est capturée jusqu'à la dernière ligne : l'app se laisse
défiler, la limite est celle du système, et une app ne peut pas la changer.

### Éprouvé

- Sur l'émulateur, en sombre : un mot d'or remis sur une clé grecque ouvre
  « ἄμαχος » ; les cinq onglets sont dans le nouvel ordre ; aucun plantage.
- **Pas vu** : la capture défilante du Galaxy S20+, qui est celle de Samsung.

### Pourquoi cette entrée est locale

Ce sont deux écrans de l'app Android qui rattrapent iOS ; rien ne change dans
`dist/`, dans le backend ni dans la marque.

## 30 décembre 2026, nuit — Android : « Nouvelles fiches » et pastille « Nouvelle » (#1190) *(local)*

- Lexique : un filtre « Nouvelles fiches » ; Ḥuqqot : une pastille « Nouvelle ».
  Mêmes règles qu'iOS (#1191), un mois à partir de l'arrivée sur l'appareil.

### Un piège, et ce qui l'évite

**Recopier iOS tel quel aurait daté la visite, pas l'arrivée.** Sur iOS les deux
onglets se chargent au lancement ; sur Android ils attendaient qu'on les ouvre.
Un lecteur qui n'ouvrait le Lexique qu'au bout de deux mois n'y aurait rien vu de
nouveau. Les deux sont désormais relevés au lancement.

### Éprouvé

- Les épreuves d'iOS sur la règle, reprises ; le relevé relu depuis le disque.
- Sur l'émulateur, en sombre : au premier lancement rien n'est nouveau ; avec
  deux fiches et une ḥuqqah arrivées ensuite, la pastille, le compte et la liste
  concordent ; à 2,0, rien n'est coupé.
- **Pas vu** : les fiches grecques, absentes du corpus de l'émulateur.

### Pourquoi cette entrée est locale

Le relevé vit sur l'appareil ; rien ne change dans `dist/`, dans le backend ni
dans la marque.

## 31 décembre 2026 — Android : l'écran « Nouveautés » (#1195) *(local)*

- Une fois par version, après une mise à jour et après l'ouverture ; relisible
  depuis Compte. Lien « Toutes les mises à jour » vers le site.
- Cinq nouveautés sur les six d'iOS : « la fiche entière en une capture » n'est
  pas vraie ici, Android coupe après un peu plus de deux écrans (#1183).

### Un piège, et ce qui l'évite

**Aucune version n'était retenue avant cet écran.** Ne regarder qu'elle aurait
traité tous les lecteurs déjà là comme de nouveaux venus. Les dates
d'installation et de mise à jour du paquet les séparent.

### Éprouvé

- Épreuves du modèle, et une qui rougit si la version courante n'a pas de notes.
- Sur l'émulateur, en sombre : après mise à jour l'écran paraît, et la demande
  de notifications attend « Continuer » ; il ne revient pas au lancement
  suivant ; à 2,0 rien n'est coupé ; une installation neuve ne le voit pas.
- **Pas éprouvé** : TalkBack, et un appareil réel.

### Pourquoi cette entrée est locale

Un écran de l'app Android qui rattrape iOS ; rien ne change dans `dist/`, dans
le backend ni dans la marque.

## 31 décembre 2026 — Android : l'or du Lexique suit la règle d'iOS (#1212) *(local)*

- La rangée dorait tous les mots. Elle ne dore plus que les intraduisibles et
  les noms de YHWH ; les mots courants passent à l'encre.
- Le défaut vu sur iPhone (*Yāh* à l'encre) n'existait pas ici : l'écart était
  dans l'autre sens.

### Éprouvé

- Une épreuve sur les quatre cas de la règle.

### Pourquoi cette entrée est locale

Une couleur de rangée de l'app Android ; iOS porte déjà la règle, le site la
suit de son côté, et rien ne change dans `dist/`.

## 31 décembre 2026 — Android : la roue du Qahal, pleine et à l'encre *(local)*

- Le texte du panneau se lisait au travers du bouton pendant le défilement : son
  fond est désormais plein.
- La roue passe de l'or à l'encre, comme sur iOS : l'or reste aux intraduisibles
  et aux noms de YHWH.

### Pourquoi cette entrée est locale

Un bouton de l'app Android ; iOS a déjà l'encre, et rien ne change dans `dist/`.

## 31 décembre 2026 — Android : un nom de YHWH dit sa langue (#1217) *(local)*

- Sous le titre de sa fiche : « Nom de YHWH en hébreu », « en araméen » ou « en
  grec », et « Nom de YHWH » seul sans forme d'origine.

### Pourquoi cette entrée est locale

La parité d'un libellé d'iOS ; rien ne change dans `dist/`.

## 31 décembre 2026 — Android : les textes d'origine sont crédités (#1222) *(local)*

- Compte, « Textes d'origine », au-dessus des licences : une carte par témoin
  qu'un livre emploie, avec son attribution mot pour mot.
- Les éditions sous CC BY l'exigent, et l'app ne la montrait nulle part.

### Pourquoi cette entrée est locale

La parité d'un écran d'iOS ; l'attribution vient du manifeste, déjà publié.

## 31 décembre 2026 — Android : le slavon et les manuscrits d'origine (#1215) *(local)*

- Un nom montre sa forme slavonne (Monomakh), « Nom en slavon » ; filtre
  « Slavon » quand le corpus en porte ; crédit de la fonte dans Compte.
- Verset d'origine : un bloc nommé par le vault remplace « Chapitre N » ; la
  feuille s'ouvre sur le témoin qui répond au verset et tait ceux qui ignorent
  l'unité.

### Pourquoi cette entrée est locale

La parité d'iOS ; le format de `dist/` vient du pipeline, déjà changé (#1219).

## 31 décembre 2026 — Android : la Bible imprimée en 3D (#1227) *(local)*

Compte → « La Bible imprimée » : le même livre que sur iPhone, à tourner au
doigt. OpenGL ES 3.0, **sans bibliothèque 3D** — le paquet ne grossit que du
code.

| iOS | Android |
|---|---|
| `BookShape`, `BookMesh`, `MountainMark`, `CoverArtwork`, `BookMotion` | transposés en Kotlin, mêmes cotes |
| noyaux Metal (`BookShader`) | fragment shaders GLSL, cuits à l'ouverture, mêmes constantes |
| `RealityRenderer` et image d'environnement (`BookStudio`, `BookLight`) | `BookRenderer` : une lumière rasante avec ombre, et les cinq fenêtres calculées dans le shader |

**La limite à connaître** : la lumière n'est pas la même machine des deux côtés.
La matière et la forme se correspondent ; les reflets, non au pixel près. Une
retouche du cuir ou de l'or chez iOS (`BookShader.swift`) se recopie dans
`BookShaders.kt`.

### Pourquoi cette entrée est locale

Seule l'app Android est touchée : ni format, ni route, ni texte nouveau (les
phrases viennent du catalogue d’iOS). Le Mac a la sienne depuis #1228.

## 31 décembre 2026 — Android : les titres récurrents des fiches dans la langue de l'app (#1255) *(local)*

La liste d'`EntryHeading.swift` est reprise dans `EntryHeadings.kt` : dix-huit
titres, et « Le **Shém** » dont seul l'article change. Fiches seulement, ni les
ḥuqqot ni la feuille de prononciation. **Un titre ajouté chez iOS s'ajoute
aussi dans `EntryHeadings.kt`** : rien ne le signale.

Android décide par l'écran appelant et non par `titresPleins`, que la fiche d'un
terme emploie ici aussi.

### Pourquoi cette entrée est locale

Seule l'app Android est touchée : ni format, ni route, ni texte nouveau (les
traductions viennent du catalogue d'iOS). Le site a sa case sur #1255.

## 31 décembre 2026 — Android : un terme touché dans une fiche ouvre la sienne (#1258) *(local)*

`LinkedEntries` enveloppe chaque fiche présentée et empile la suivante
par-dessus, comme `ontEmpilerLesFiches` chez iOS. `BlocDeFiche` lit
`LocalEntryLinks` : absent (ḥuqqot, prononciation), rien n'est touchable ; un
mot sans fiche garde sa teinte sans lien. **Une fiche présentée à un nouvel
endroit doit être enveloppée**, sans quoi ses mots redeviennent muets.

### Pourquoi cette entrée est locale

Rattrapage d'un comportement d'iOS : ni format, ni route, ni texte.

## 31 décembre 2026 — Android : les titres resserrés dans la fiche d'un terme (#1261) *(local)*

`titresPleins` ne sert plus qu'aux ḥuqqot et à la feuille de prononciation, comme
chez iOS. La traduction des titres récurrents n'en dépend pas sur Android : elle
se décide à l'écran appelant.

### Pourquoi cette entrée est locale

Rattrapage d'une hiérarchie d'iOS : ni format, ni route, ni texte.

## 1er janvier 2027 — Android : les tableaux des ḥuqqot en un seul bloc (#1263) *(local)*

`ProseTable.kt` suit `ProseTable.swift` : un bloc par tableau, la première
cellule titre la rangée, le libellé à gauche de sa réponse. Sous seize fois le
corps en largeur, il passe au-dessus. Le fond propre suit `titresPleins`
(ḥuqqot, prononciation) ; dans une fiche, pas de fond. Les tableaux des
chapitres ne changent pas.

Au même passage, le corps d'une fiche prend seize points sous son en-tête quand
rien ne l'en sépare (`LexiconBodyGap`).

### Pourquoi cette entrée est locale

Rattrapage d'une forme d'iOS : ni format, ni route, ni texte.

## 1er janvier 2027 — Android : Récents garde son tri, groupe par groupe (#1270) *(local)*

Quatre tris avec une coche, comme iOS : « Dernière ouverture » par défaut (aussi
pour un `recents.json` d'avant), « Date d'ajout », « Ordre du canon »,
« Manuel » dès qu'une carte est déplacée. `recents.json` gagne `order` et
`reopenedAt`, sous les noms d'iOS.

Propre à Android : la grille reste accrochée à la clé de sa première carte. Un
tri choisi, ou une carte passée en tête, la ramène donc en haut, sans quoi les
nouvelles premières sont hors champ.

La chaîne « Ordre d'ouverture » quitte `Localizable.xcstrings` et
`interface-strings.json` ensemble, comme iOS l'a demandé.

### Pourquoi cette entrée est locale

Rattrapage d'un comportement d'iOS ; le fichier reste sur l'appareil, sans
synchronisation.

## 1er janvier 2027 — Android : la place retenue est celle du milieu de l'écran (#1274, #1277) *(local)*

Comme iOS : on retient le verset que traverse la ligne de lecture (45 % sous la
barre du haut), avec `depth`, l'endroit du verset où elle tombe, et la page se
rouvre à l'identique. Une page restée en haut garde le premier verset. Une
introduction n'a pas de versets : sa place est un rang de bloc compté depuis 1,
dans le même champ, et ne s'écrit nulle part. `depth` vit dans `lecteur.json` et
`recents.json`, sans être synchronisé.

À la fusion des positions, une date égale garde désormais la position locale,
comme iOS : sans cela, chaque synchronisation effaçait `depth`.

### Pourquoi cette entrée est locale

Rattrapage d'un comportement d'iOS. Aucun format partagé ne change : `verse`
était déjà synchronisé, `depth` ne l'est pas.

## 1er janvier 2027 — Android : une carte n'avance que si sa page est à l'écran (#1281) *(local)*

« Dernière ouverture » datait tout enregistrement de la place : la position
relue au lancement faisait passer la carte en lecture devant une carte ouverte
depuis, et « Mettre en lecture » la faisait avancer sans ouvrir de page. Suivre
la lecture écrit désormais la place, jamais la date ; `enterActiveTab` date la
carte quand le chapitre arrive à l'écran, comme iOS.

### Pourquoi cette entrée est locale

Correction d'un comportement, sur des fichiers qui restent sur l'appareil.

## 1er janvier 2027 — Android : la nature « figure » et son filtre (#1279) *(local)*

Comme iOS : `ShemNature.FIGURE` (« figure » dans les fiches), le libellé
« Figure » sur la fiche et le filtre « Figures » après « Personnes ». Le filtre
reste caché tant qu'aucune fiche ne porte la nature.

### Pourquoi cette entrée est locale

Rattrapage d'iOS ; la valeur vient du pipeline, déjà changé côté iOS (#1280).

## 1er janvier 2027 — Android : les ḥuqqot ont leur carte dans Récents (#1288) *(local)*

Comme iOS : une carte par ḥuqqah et par groupe, qui retient le bloc en haut de
la page et y rouvre ; jamais la carte active, donc pas de « Mettre en
lecture » ; elle ne se duplique pas non plus (#1290). Rangée dans `recents.json` sous le livre `chuqqot`, le bloc dans
`verse`. La carte montre le début du texte à partir de ce bloc ; le sélecteur
Corpus / Ḥuqqot (#1286) attend l'avis de Gloire.

### Pourquoi cette entrée est locale

Rattrapage d'iOS ; les cartes restent sur l'appareil, sans synchronisation.

## 1er janvier 2027 — Android : la carte épinglée en lecture porte son repère (#1294) *(local)*

Le liseré ne regardait que la grille : une carte épinglée et active n'avait
aucun repère. Sa capsule porte désormais un anneau doré, autour d'elle pour
rester visible sur son fond clair, et se dit « En lecture ». Sur la capsule, l'icône et l'adresse prennent la couleur
du nom : l'or n'y était pas lisible (#1297). Le sélecteur
accroché en haut attend le sélecteur lui-même (#1286).

### Pourquoi cette entrée est locale

Correction d'affichage, sans format ni texte neuf.

## 1er janvier 2027 — Android : Récents choisit entre Corpus et Ḥuqqot (#1286, #1292, #1294) *(local)*

Sous le titre, le groupe de boutons connectés de l'app. Le côté choisi est
retenu ; fermer tout ou les autres, sélectionner, copier, partager, chercher et
trier ne touchent que les cartes montrées. Côté Ḥuqqot, « + » ouvre leur liste,
« Terminé » rend leur onglet, et la dernière ouverte porte le liseré doré. Le
sélecteur est hors de la grille : le titre se replie dans la barre, lui reste. Les
épinglés défilent avec les cartes ; la recherche reste en haut.

### Pourquoi cette entrée est locale

Rattrapage d'iOS ; les textes viennent de son catalogue, rien ne change de
format.

## 1er janvier 2027 — Android : le nom du livre n'est plus coupé aux grandes tailles (#1304) *(local)*

À partir de 1,3 fois la taille de texte, sous une carte de Récents, le nom a sa
ligne et « 7 : 17 » passe dessous ; un nom encore trop long rétrécit un peu, un
titre de ḥuqqah prend deux lignes. Rien ne change en dessous.

### Pourquoi cette entrée est locale

Affichage seulement ; iOS fait la même correction de son côté.

## 1er janvier 2027 — Android : la carte de Récents est la page en petit (#1274) *(local)*

La vraie page est composée derrière Récents, sans être dessinée, et enregistrée
en image : une par carte, dans le cache, reprise quand la place, les réglages ou
le thème changent. Introductions et ḥuqqot comprises. La carte qui s'ouvre fait
grandir cette même image. Un téléphone couché ne photographie pas (#1299).

### Pourquoi cette entrée est locale

Rattrapage d'iOS ; les images sont un cache de l'appareil.

## 1er janvier 2027 — Android : l'image couvre la page jusqu'à ce qu'elle soit posée (#1274) *(local)*

À l'ouverture d'une carte, on entrevoyait le haut du chapitre avant le saut au
verset. L'image reste désormais au-dessus de la page, qui se pose sans
mouvement puis le dit ; le verset ne s'allume qu'ensuite. Passé 1,5 s, l'image
part de toute façon.

### Pourquoi cette entrée est locale

Rattrapage de la règle d'iOS (#1272), affichage seulement.

## 1er janvier 2027 — Android : glisser d'un groupe à l'autre, 1:1 sous le doigt (#1305) *(local)*

La page suit le doigt, part au lancer, se rattrape en vol ; le groupe courant
ne change qu'une fois la page posée, et le nom dans la barre suit la même
position. Les photos des groupes voisins sont prises d'avance. Au premier
groupe, le geste arrière ouvre toujours Qahal. En hébreu, fermer une carte et
glisser se retournent. La création d'un groupe par ce geste vient après
(#1311).

### Pourquoi cette entrée est locale

Rattrapage du geste d'iOS (#1308), affichage seulement.

## 1er janvier 2027 — Android : adresses et photos de cartes en hébreu *(local)*

Dans une interface en hébreu, « 7 : 19 » s'affichait « 19 : 7 » : l'adresse est
isolée de gauche à droite (U+2066 … U+2069), dans `ReferenceStyle`, donc sur
tous les écrans. Les photos des cartes composaient le texte français de droite
à gauche, alors que la page de lecture se lit de gauche à droite.

### Pourquoi cette entrée est locale

Défauts d'affichage propres à Android.

## 1er janvier 2027 — Android : renommer un groupe en balayant sa ligne (#1319) *(local)*

Dans la liste des groupes, balayer vers la droite renomme, vers la gauche
supprime. iOS range les deux du même côté ; Android, une action par sens.

### Pourquoi cette entrée est locale

Rattrapage d'iOS (#1320), affichage seulement.

## 1er janvier 2027 — Android : un groupe naît en tirant après le dernier (#1311) *(local)*

Sur la page comme sur la barre des groupes : la carte « Nouveau groupe » se
découvre, le cran attire à 80 % et lâche sous 77 %, le nom s'écrit avant que
rien ne soit créé.

### Pourquoi cette entrée est locale

Rattrapage d'iOS (#1314) : aucune donnée ni texte neuf. Écarts voulus : pas de
loupe sur la barre d'Android, et la carte reste sous la barre du haut.

## 1er janvier 2027 — Android : revenir à un groupe retrouve son défilement (#1322) *(local)*

La grille de chaque groupe, corpus et ḥuqqot à part, est gardée pour la séance ;
le retour en haut ne joue que si le tri change ou si une carte passe en tête.

### Pourquoi cette entrée est locale

Rattrapage d'iOS (#1323), affichage seulement.

## 2 janvier 2027 — Android : la pastille des groupes répond au doigt (#1328) *(local)*

Gonflement dès le contact, lueur dorée, étirement, vibrations à 0,12 s puis au
menu à 0,5 s ; icônes du menu en or. Animations réduites : la lueur seule.

### Pourquoi cette entrée est locale

Rattrapage d'iOS (#1329), affichage et gestes seulement. La loupe de verre n'a
pas d'équivalent sur Android : une pastille teintée en tient lieu.

## 2 janvier 2027 — Android : le cadre doré suit la carte de la lecture en cours (#1334) *(local)*

Au repos, la carte porte elle-même son liseré : il la suit sous l'appui long, le
balayage et le déplacement. La page ne le dessine que d'une carte à l'autre.

### Pourquoi cette entrée est locale

Même défaut qu'iOS, corrigé à l'affichage.

## 2 janvier 2027 — Android : les passages d'une fiche se lisent et s'ouvrent (#1333) *(local)*

La même ligne que dans la recherche ; toucher un passage referme les fiches et
ouvre le verset ; un verset ne paraît qu'une fois par niveau.

### Pourquoi cette entrée est locale

Rattrapage d'iOS (#1335), affichage et navigation seulement.
