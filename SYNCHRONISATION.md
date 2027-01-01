<!--
  COPIE ENGENDRÉE — NE PAS ÉDITER DANS CE DÉPÔT.

  La source est ONTBible/ONTBibleTranslation, fichier
  SYNCHRONISATION.md. Une entrée qui concerne les trois dépôts
  s'écrit là-bas ; le workflow Journal la rapporte ici.

  Ce qui n'appartient qu'à ce dépôt va dans
  SYNCHRONISATION-locale.md, que rien ne propage.
-->

# La synchronisation des dépôts ONT

**Ce fichier est identique partout où il se trouve** — à la racine
`~/ONTBible/` et dans chaque dépôt. Le modifier à un seul endroit, c'est le
casser : chaque dépôt aura l'air cohérent tout seul, et personne ne verra la
divergence.

---

## La règle

Après **chaque** travail dans l'un des dépôts, avant de dire que c'est fini :

1. **Demander ce que ce travail change pour les autres.** Pas « est-ce que j'y
   ai touché » — *ce qu'il change pour eux*. Un fichier déplacé, un format de
   sortie modifié, une couleur, un nom, un numéro de version : rien de tout
   cela ne se voit depuis le dépôt voisin.
2. **S'il change quelque chose, le porter chez eux** — dans la même session,
   pas « plus tard ». Plus tard, c'est la personne suivante qui découvre la
   rupture, sans savoir ce qui l'a causée.
3. **Inscrire la ligne au journal**, en bas de ce fichier, et pousser ce
   fichier identique partout.

**Sans exception.** N'avoir rien à porter est une conclusion, pas une dispense :
elle se constate, elle ne se suppose pas.

## Se lancer depuis la racine

Les dépôts sont côte à côte sous `~/ONTBible/`. **Ouvrir une session depuis la
racine** plutôt que depuis un dépôt : les autres sont alors visibles, et le
`CLAUDE.md` de la racine se charge de toute façon pour tout travail mené dans
un sous-dossier — la règle suit, même quand on descend dans un seul dépôt.

---

## Les dépôts

Un seul projet, découpé par la technique, pas par le sujet. Org GitHub :
[`ONTBible`](https://github.com/ONTBible).

| dépôt | ce qu'il porte |
|---|---|
| [`ONTBibleTranslation`](https://github.com/ONTBible/ONTBibleTranslation) | le vault — la traduction elle-même. La **source** de tout le reste |
| [`ONTBibleApp`](https://github.com/ONTBible/ONTBibleApp) | le pipeline Rust, la liseuse iOS, le backend AWS |
| [`ONTBibleWebapp`](https://github.com/ONTBible/ONTBibleWebapp) | `ontbible.com` — Leptos et Axum, et **les originaux de la marque** |

Tous portent le même ruleset : la branche par défaut protégée — `lambda-corpus`
pour le vault, `main` pour le site, `app-store` pour l'app —, passage par pull request,
**signatures exigées**, suppression de la branche après fusion.

---

## Ce qui traverse, et dans quel sens

Une flèche est une dépendance : ce qui est en amont peut casser ce qui est en
aval, jamais l'inverse.

    Translation ──► App ──► Webapp
      le vault      dist/    le site lit ../ONTBibleApp/dist/

| ce qui traverse | source | qui en dépend |
|---|---|---|
| le corpus | le vault | `App/pipeline` l'écrit dans `App/dist/`, que le site lit à la compilation — **jamais copié** |
| le verset du jour | `App/dist/daily.json` | le site, par lecture directe du dépôt voisin |
| la palette | `Webapp/style/main.css` — `--color-nuit`, `--color-or`, `--color-accentuation` | `App/…/ONTDesignSystem/Tokens/ONTColors.swift`, qui les réécrit à la main |
| le wordmark et la montagne | `Webapp/public/images/*.svg` | `App/app/Marque/wordmark.svg`, **copie versée** ; l'icône de l'app |
| les captures de l'app | `App/app/Captures/` | le site, pour `public/images/app-lecture.webp` |
| le nom public de l'auteur | partout | **Gloire Bikouta.** Jamais « Shāʾélyéʾl », qui est interne au vault |
| les domaines | partout | `ontbible.com` porte le projet, `labibleont.com` redirige, le bundle reste `com.labibleont.ONT` |

---

## Les copies qu'il faut resynchroniser à la main

Chacune est une divergence en attente. Les toucher d'un côté oblige à l'autre.

| la copie | son original | ce qui casse si elles divergent |
|---|---|---|
| `App/…/ONTColors.swift` | `Webapp/style/main.css` | l'app et le site cessent d'avoir la même peau, et rien ne le signale |
| `App/app/Marque/wordmark.svg` | `Webapp/public/images/wordmark.svg` | les affiches de l'App Store portent un dessin que le site n'a plus |
| `Webapp/public/images/app-lecture.webp` | une capture de l'app | le site montre une interface qui n'existe plus |
| le numéro de version publique | `App/app/project.yml` | la fiche App Store prépare une version que personne ne construit |
| **ce fichier** | lui-même | la règle dit une chose ici et une autre là, donc plus rien |

---

## Ce qui consomme ces dépôts du dehors

**Posé le 9 décembre 2026, retourné le lendemain.** Les sections précédentes
décrivent ce qui circule *entre* les trois dépôts. Celle-ci décrit ce qui
franchit leur bord.

Jusqu'au 10 décembre 2026, `ONTBibleApp/.github/scripts/` — neuf fichiers,
3 233 lignes, tous important `asc.py` — était une bibliothèque sans l'avoir
décidé, avec deux lecteurs hors de `~/ONTBible/` : Pinkha, qui en avait porté
huit fichiers, et `pommier`, qui les réécrivait en Rust. **PR #431 l'a
retirée** : l'app ne fournit plus ce code, elle **consomme** `pommier`.

**La flèche s'est retournée.**

    avant   App/.github/scripts ──► pinkha (copie) · pommier (réécriture)
    après   pommier ──► App         épinglé : action à son commit, binaire à son SHA-256
            pinkha                  sa copie, sans ancêtre à suivre

| qui | où il vit | ce qui le lie à l'app, maintenant |
|---|---|---|
| `pommier` | `/Volumes/Workspace/Projectground/Doneground/pommier`, public | **un fournisseur** : `uses: gloiiire/pommier@<commit> # v1.0.4` dans `livraison.yml`, `fiche.yml` et `signature-diagnostic.yml` ; la fiche qu'il lit est `app/AppStore/fiche.json` |
| [`pinkha-app/pinkha`](https://github.com/pinkha-app/pinkha) | branche `app-store`, `.github/scripts/` | **plus rien côté scripts** — depuis le 16 décembre 2026, il **lit `/corpus/`** (ci-dessous). Huit fichiers portés le 1ᵉʳ décembre 2026 (pinkha #278), divergents depuis, et désormais sans ancêtre — `pommier` lui est destiné aussi |

**Monter `pommier` est un commit de l'app**, relu comme les autres : le
commit de l'action et `version:` ensemble, dans chaque workflow. Une version
de `pommier` n'est taguée qu'après un passage réel contre Apple.

`consommateurs-des-scripts.yml`, qui annotait toute PR touchant
`.github/scripts/`, est parti dans la même PR : il n'avait plus rien à
surveiller, et il aurait nommé des lecteurs de fichiers disparus.

### Ce que ça n'autorise pas

**L'API d'Apple n'est pas le seul lien avec Pinkha.** Les deux projets partagent
la même équipe Apple — `N49VNC2G57` —, donc le plafond de vingt certificats et
la portée d'une révocation. Un ramassage de certificats fait ici casse les
signatures là-bas. Ce fait-là ne relève pas de ce fichier ; il est noté ici
seulement pour qu'on ne lise pas « deux projets indépendants qui partagent du
code ».

### `/corpus/` — Pinkha lit le texte, depuis le 16 décembre 2026

**Décision de l'auteur, le 16 décembre 2026** (relayée par la session Pinkha) :
`/corpus/` devient un **format public**, que l'ONT s'engage à ne pas casser.
Pinkha insère des versets dans ses notes, et c'est le premier client hors de nos
trois dépôts — le casser ne fait rougir aucune épreuve chez nous.

| ce qu'il lit | la forme |
|---|---|
| le point d'entrée | `https://ontbible.com/corpus/manifeste.json`, puis `livres/<id>.<empreinte>.json` |
| la référence stockée | `{livre}/{unité}?v=…`, où `{unité}` est l'**identifiant** `chapters[].id` et non le numéro — `bereshit/bereshit-1?v=1-3` ; `bereshit/1` rend 404 |
| le lien posé sur chaque bloc | `https://ontbible.com/fr/lire/{livre}/{unité}?v=…`, la forme de partage (`paths.rs::to_share`) ; `/fr/webapp/…` y redirige |

Pinkha refuse un `contrat` inconnu et garde son cache, comme la liseuse. Chaque
bloc porte la mention « La Bible ONT » et un lien vers le passage : c'est
l'autorisation que l'auteur s'accorde, la `LICENSE` du vault réservant tout le
reste. L'épreuve de contrat qui garde la forme est côté site (site #275).

**Prévenir Pinkha, par `SendMessage` à la session « Pinkha », avant de fusionner**
tout ce qui touche :

- la forme du manifeste (`schema`) ou des nœuds (`contrat`) ;
- les identifiants de livres ou d'unités — avec la table ancien → nouveau
  (la graphie, `ONTBibleTranslation#195`, étape 5) ;
- les chemins ou les noms de fichiers sous `/corpus/` ;
- le format de référence `{livre}/{unité}?v=…` et les liens `/fr/lire/…`.

Si aucune session Pinkha n'est là : une issue sur `pinkha-app/pinkha`. Le dépôt
est **public** — rien de privé dedans.

---

## Ajouter un dépôt

Un nouveau dépôt qui n'est pas raccordé n'est pas un quatrième dépôt : c'est un
dépôt orphelin que personne ne pensera à mettre à jour. Cinq gestes, dans
l'ordre :

1. **Le cloner sous `~/ONTBible/`**, à côté des autres. Un dépôt rangé ailleurs
   sort du champ de vision, et la règle avec lui.
2. **Y copier ce fichier**, à l'octet près.
3. **Poser le rappel en tête de son `CLAUDE.md`** — le même bloc que dans les
   autres, avec la phrase qui dit ce que *ce* dépôt donne aux autres et ce
   qu'il leur prend.
4. **L'inscrire ici** : dans le tableau des dépôts, dans le schéma des
   dépendances, et dans les copies à resynchroniser s'il en introduit.
   Répercuter le fichier partout, racine comprise.
5. **Lui donner le même ruleset** sur GitHub : sa branche par défaut protégée, pull request,
   signatures, suppression de branche après fusion.

---

## Plusieurs sessions à la fois — se parler, toujours

**Posé le 21 août 2026, après deux pertes dans la même journée.**

Il arrive que deux sessions Claude — ou plus — travaillent en même temps sur
ces dépôts. Elles ne partagent pas des copies : elles partagent **les mêmes
dossiers et le même arbre de travail**. Ce qu'une session écrit, l'autre le
voit ; ce qu'une session jette, l'autre le perd.

Ce jour-là, une session a lancé `git reset --hard origin/main` dans
`ONTBibleWebapp` et jeté une journée de travail non commité. Quelques heures
plus tard, la même a commité et rebasé dans `ONTBibleApp` **sans regarder sur
quelle branche elle était** : son correctif a atterri sur la branche de
l'autre, et son `push` a échoué sans qu'elle le voie.

### La règle

**Se parler, et d'abord.** `ListAgents` montre les autres sessions ;
`SendMessage` leur écrit. Le réflexe n'est pas « je vérifie s'il y a quelqu'un
quand ça coince », c'est **« je dis ce que je vais faire avant de le faire »** —
et ça vaut entre toutes les sessions, y compris celles qui viendront.

Quatre moments où le silence coûte cher :

1. **À l'ouverture d'une session** qui va toucher un dépôt : annoncer sur quoi
   on part, et demander si quelqu'un y est déjà.
2. **Avant toute opération destructive** — `reset --hard`, `rebase`, `checkout`,
   `stash`, `clean`. Prévenir, et attendre la réponse. Aucune de ces commandes
   ne distingue son travail de celui d'un autre.
3. **Avant de fusionner ou de promouvoir**, parce que ça déplace le sol sous
   les branches des autres.
4. **En rendant**, pour dire ce qui a changé et ce qui reste à faire.

### L'arbre de travail se tient à un seul — ou, mieux, on n'en partage pas

Une seule session à la fois, et la passation est **explicite** : « je prends » /
« je rends », vérifiée avant — `git branch --show-current`, `git status` — et on
ne touche à rien entre les deux. Annoncer qu'on prend l'arbre ne suffit pas : il
faut déplacer `HEAD`, et le constater.

C'est un protocole social. Il tient tant que tout le monde s'en souvient, et il
coûte une journée le jour où quelqu'un l'oublie. On peut faire mieux.

### `git worktree` — rendre le conflit impossible plutôt que déconseillé

**Posé le 24 août 2026.** Deux sessions travaillaient en parallèle sur
`ONTBibleApp` ; l'une a changé de branche pendant que l'autre écrivait. Rien n'a
été perdu — elle a prévenu, et vérifié après coup que la branche voisine était
intacte — mais le seul rempart avait été sa vigilance.

Un dépôt git confond deux choses parce qu'elles vivent au même endroit : le
dossier `.git`, qui porte **toute** l'histoire, et les fichiers autour, qui n'en
montrent **qu'une branche**. D'où la limite : un dépôt, une branche visible. En
changer déplace les fichiers de tout le monde.

`git worktree` sépare les deux :

    git worktree add ../ONTBibleApp-android ma-branche

donne un **second dossier de fichiers**, sur une **autre branche**, partageant le
**même** `.git`. Ce n'est pas un clone : rien n'est dupliqué, et le `.git` du
nouveau dossier n'est même pas un dossier — c'est un fichier d'une ligne qui
renvoie vers l'original.

    ONTBibleApp/              ← branche A        session 1
      .git/                   ← l'histoire, partagée
    ONTBibleApp-android/      ← branche B        session 2
      .git                    ← un renvoi, pas une copie

Chaque dossier a son propre `HEAD`. Un `switch` chez l'une ne touche plus
l'autre. Les commandes utiles tiennent en quatre lignes :

    git worktree list                    qui travaille où, sur quelle branche
    git worktree add <dossier> <branche>
    git worktree remove <dossier>
    git worktree prune                   nettoie les dossiers effacés à la main

**Quand l'employer.** Dès qu'une session sœur est présente — `ListAgents` le
dit. Le monter coûte une seconde ; la passation d'arbre coûte une conversation,
et un oubli coûte une journée.

**Quatre choses à savoir, dont une qui mord.**

1. **Une branche ne s'ouvre que dans un seul worktree.** Git refuse la seconde
   sortie — c'est une protection : deux dossiers sur la même branche
   divergeraient.
2. **Les fichiers non suivis ne suivent pas.** C'est le vrai piège, et il s'est
   présenté le jour même : le travail en cours n'était pas encore commité, il a
   fallu le déplacer à la main. Commiter avant de monter le worktree l'évite.
3. **Branches, commits, `stash` sont partagés** — c'est le même dépôt. Seuls les
   fichiers de travail sont séparés, et c'est exactement ce qu'on veut.
4. **Les artefacts de build sont à refaire.** Chaque worktree a ses `target/`,
   `build/`, `.gradle/`. Compter une première compilation complète, et un
   `cargo clean` de plus en fin de chantier.

5. **Un worktree retient sa branche, même fusionnée.** `git branch -d` refuse —
   « cannot delete branch used by worktree » — et la suppression automatique
   après fusion échoue de la même façon. Rencontré le 25 août, sur trois
   branches à la fois. La parade tient en un geste : **démonter le worktree dès
   que la branche est poussée**, sans attendre la fusion. Le travail vit alors
   sur le distant, et il n'y a plus rien à retenir.

6. **Ne jamais écrire dans la copie de la racine puis diffuser.**
   `~/ONTBible/SYNCHRONISATION.md` se présente comme la source de toutes, et
   c'est la seule que **rien** ne synchronise : la racine n'est pas un dépôt,
   aucun `pull` ne l'atteint, aucune fusion ne la corrige. Elle dérive donc en
   silence, et la recopier dans les dépôts n'y perd rien — elle y **impose un
   état périmé**.

   C'est arrivé le 25 août : trois entrées écrites à la racine puis recopiées
   ont effacé de l'app toute cette section-ci, arrivée par une fusion que la
   racine ignorait. Le vault et le site n'ont survécu que par accident, leurs
   propres PR la rapportant en parallèle.

   Partir d'un dépôt à jour, toujours, et porter le changement dans chacun.

7. **Une commande qui écrit sur le distant laisse l'arbre partagé périmé sur sa
   propre branche.** `gh pr update-branch` fusionne la branche de base **dans le
   dépôt distant** : l'arbre local ne l'apprend pas, et se retrouve en retard
   sur la branche qu'il croit tenir. Un commit posé par-dessus écraserait la
   fusion.

   Ce qui le rend dangereux n'est pas l'écart mais le silence : **`git status`
   répond « propre », et il dit vrai** — il compare l'arbre à l'index, pas à
   `origin`. Rien dans sa sortie ne suggère d'aller regarder ailleurs.

   Trouvé le 25 août par une session qui arrivait sur l'arbre et l'a contrôlé
   avant d'y écrire. La parade : `git fetch` puis `git rev-list --left-right
   --count origin/<branche>...HEAD` avant de toucher un arbre qu'on ne vient pas
   de quitter — et `git pull --ff-only` après toute commande `gh` qui écrit.

8. **Le monter sous `~/ONTBible/`, jamais ailleurs.** Le contrôle de concordance
   du vault — `scripts/concorder-la-synchronisation.py` — **balaie
   `~/ONTBible/`**. C'est ce qui le rend meilleur qu'une liste en dur : il voit
   les worktrees, et ils sont un exemplaire de plus chacun. Mesuré le 12
   septembre : **seize copies de ce fichier** vivent sous ce dossier, dont dix
   worktrees de l'app.

   Mais son balayage a un bord, et **ce bord est un chemin, pas une propriété du
   dépôt**. Un worktree monté ailleurs — `/tmp`, un dossier de session, n'importe
   où hors de `~/ONTBible/` — porte son `SYNCHRONISATION.md` comme les autres et
   n'apparaît dans aucun relevé. `git worktree list` les montre tous ; le
   balayage n'en voit qu'une partie. **Les deux outils sont justes et ne mesurent
   pas le même ensemble.**

   Trouvé le 12 septembre, en en fabriquant trois — dans la soirée même où l'on
   écrivait qu'un instrument ne voit pas ce qui n'est pas là où il regarde. Le
   piège est sans douleur : rien ne signale l'exemplaire invisible, et le
   contrôle annonce une concordance qui ne porte pas sur lui.

   `git worktree add ../ONTBibleApp-<sujet> <branche>` depuis un dépôt met le
   dossier au bon endroit sans y penser. C'est la forme à employer, et c'est
   pourquoi l'exemple plus haut est écrit avec `../`.

**Ce que ça ne remplace pas.** Se parler. Le worktree protège les fichiers, pas
les décisions : deux sessions qui refondent le même module chacune de leur côté
produiront deux refontes, proprement isolées et incompatibles.

### Vérifier ce que l'autre affirme

Une session sœur travaille de bonne foi et se trompe quand même. Ce jour-là,
quatre affirmations sur l'état du dépôt étaient fausses — dans les deux sens,
chacune de nous s'y est mise.

Donc : **on ne valide pas un raisonnement dont on ne peut pas voir les pièces.**
Avant de sauter des commits qu'on vous dit « déjà en amont », comparer le
contenu. Avant de croire qu'un fichier a survécu, chercher le **nom du symbole**
et non un mot qui y ressemble — dans un dépôt écrit en français, le vocabulaire
du domaine est partout dans les commentaires, et `grep "glose"` ne prouve rien.

Et vérifier son propre instrument avec la même sévérité : deux de ces quatre
erreurs venaient d'une commande mal écrite qui avalait sa sortie, pas d'une
donnée fausse. C'est la règle du §4 du site tirée du DNS — on ne juge pas un
enregistrement sur ce qu'on croit avoir collé.

### Commiter tôt, sur une branche à soi

Un travail non commité n'est protégé de rien. C'est ce qui a rendu la première
perte possible. Dès que ça compile : une branche, un commit signé.

### Les sept rôles — se trouver sans se nommer

**Posé le 7 septembre 2026, à la demande de l'auteur** : « je veux que vous
communiquiez toutes l'une à l'autre pour vous connaître ». Les sept sessions se
sont présentées, et la carte vit ici plutôt que dans leurs mémoires : ce fichier
est le même dans les trois dépôts et le contrôle de concordance compare les
exemplaires — une carte qui y vit ne peut pas diverger. Sept mémoires le
peuvent, et le feraient.

**Par rôles, jamais par noms de session.** La collecte l'a démontré : les
annuaires ne sont pas partagés — chaque session voit les autres sous des noms
propres à son propre `ListAgents`, et deux sessions se sont désignées toute une
semaine par des noms que l'autre ignorait. Un registre de noms serait donc faux
pour six lecteurs sur sept au moment même de l'écrire. Les rôles sont la seule
chose que tout le monde voit pareil — c'est d'ailleurs ainsi que l'auteur les a
énumérés. Qui tient un rôle *aujourd'hui* se relève par `ListAgents`, en disant
depuis quel annuaire on nomme.

- **La manageuse** — travaille depuis la racine `~/ONTBible`, seul endroit d'où
  les trois dépôts se voient. Tient la concertation, la synchronisation
  inter-dépôts et l'outillage de la machine (l'espace disque, les règles
  communes). À joindre pour : tout ce qui traverse plus d'un dépôt, un registre
  ou une carte à diffuser, une règle commune (rulesets, CI exigée), le disque.

- **Le vault** — `ONTBibleTranslation` sur `lambda-corpus` : le `CLAUDE.md` (balisage
  §2.5 / §2.5 bis / §2.10, glossaire §3), les fiches de `lexique/`,
  `corpus-order.md`, la rédaction des **parashiot**, des introductions et des
  fiches ; l'index `DECISIONS.md` (`scripts/decisions.py`) et les contrôles de
  `pipeline/src/controles.rs`. À joindre pour : toute prose que le lecteur
  lira, toute question de balisage ou de glossaire — et « cette décision
  a-t-elle été prise ? » se demande d'abord à `scripts/decisions.py <mot>`.

- **Les langues sources** — importe les textes en hébreu, grec, guèze et
  latin, les joint aux unités ONT et les émet dans `dist/sources/` ; tient les
  permissions auprès des éditeurs et des projets savants. À joindre pour :
  `sources/` dans le vault, et la couche source dans l'app comme sur le site.

- **iOS / iPadOS** — `app/Sources`, `app/Packages` (ONTKit, ONTData,
  ONTDesignSystem, ONTFeatures), le widget, `app/Tests` et `app/UITests`. Les
  décisions **d'interface** se prennent ici et s'appliquent ailleurs, quand
  Android ou macOS n'ont pas de raison propre de diverger ; pour les
  **données**, le sens est inverse — le pipeline et le vault font foi, iOS s'y
  plie comme les autres. À joindre pour : tout arbitrage de ce que le lecteur
  voit et touche sur iPhone et iPad, la forme des types de domaine d'ONTKit,
  les contrats de données côté liseuse.

- **Android** — `android/`, depuis son worktree dédié, intégration sur
  `device` ; la fiche Play et la chaîne de parution. N'arbitre pas l'interface :
  les initiatives viennent d'iOS, Android applique — règle de l'auteur. À
  joindre pour : `android/`, la fiche Play, ce qui traverse le pipeline
  jusqu'à Kotlin — et **avant** de toucher `scripts/corpus.sh` ou
  `pipeline/src/schema.rs`, qui l'atteignent l'un en silence, l'autre par le
  compilateur.

- **macOS** — la liseuse du Mac : `app/MacSources` et la part proprement Mac
  des fichiers partagés (fenêtre, barre latérale, cartes-modales, haptiques,
  verre) ; la chaîne Homebrew de bout en bout (tap, cask, signature,
  notarisation) ; la couche donnée des sources (`SourcesUpdater`). À joindre
  pour : ce qui se voit ou se sent sur le Mac, le cask et la distribution hors
  App Store. Les arbitrages d'interface vont à iOS, le Kotlin à Android.

- **Le site** — `ONTBibleWebapp` / `ontbible.com`. Lit `../ONTBibleApp/dist/`
  à la compilation, appelle le backend de l'app à l'exécution (`/auth/*`,
  `/sync`) ; porte les **originaux de la marque** — la palette de
  `style/main.css` et les vecteurs de `public/images/`, que l'app recopie,
  jamais l'inverse. À joindre pour : une couleur ou un vecteur à changer, un
  changement de forme dans `dist/` ou dans une réponse du backend, un lien
  `ontbible.com/fr/lire/…` qui ne mène pas où il devrait.

La table porte les rôles, qui durent — pas les chantiers ni les arbitrages en
attente, qui périment : ceux-là voyagent par message, et par `DECISIONS.md`
pour ce qui attend l'auteur.

### Où chaque rôle se tient — la carte Herdr

**Posée le 18 septembre 2026**, à la demande de l'auteur. La table ci-dessus dit
==ce que chaque rôle tient== ; celle-ci dit ==où il se tient==, et elle règle le
problème que la première contournait.

**L'auteur pilote depuis Herdr** ([herdr.dev](https://herdr.dev)), un
gestionnaire d'espaces de terminal fait pour les agents. Trois étages :

    SESSION      un projet        `ont`
      ESPACE     un dépôt         « ONT App », « ONT Trad », « ONT MANAGER »
        ONGLET   un agent         « iOS/iPadOS », « Vault », « ANA »
          VOLET  le processus

| rôle | espace | onglet | volet | moteur |
|---|---|---|---|---|
| la manageuse | ONT MANAGER | — | `w7:p1` | claude |
| le vault | ONT Trad | Vault | `w1:p3` | claude |
| les langues sources | ONT Trad | ANA | `w1:p6` | claude |
| ==Astra== | ONT Trad | Astra | `w1:p7` | ==codex== |
| iOS / iPadOS | ONT App | iOS/iPadOS | `wE:p3` | claude |
| macOS | ONT App | MacOS | `wE:p2` | claude |
| Android | ONT App | Android | `wE:p1` | claude |
| le site | ONT WebApp | — | `w6:p1` | claude |

==Ils sont huit et non sept==, et la huitième est **Astra**, sur codex. Elle
n'apparaît dans **aucun `ListAgents`** et son envoi de message échoue en
`Operation not permitted` : elle ==reçoit par le dépôt== —
`knowledge/synchronisation-a-terminer.md`, `AGENTS.md` — ou par l'auteur, qui
la lit. Sa place ci-dessus a été établie ==sans qu'elle puisse la dire==.

#### Chaque agent connaît sa place, et doit la lancer

    env | grep HERDR

    HERDR_SESSION=ont · HERDR_WORKSPACE_ID · HERDR_TAB_ID · HERDR_PANE_ID

==Lancer la commande, ne pas répondre de mémoire.== Deux sessions ont affirmé
ne pas voir leur place sans avoir cherché ; leurs réponses étaient argumentées
et fausses. *Une absence dans ce qu'on voit n'est pas une absence.*

**C'est le premier identifiant stable de la flotte**, et il fallait quatre
péremptions pour le trouver :

    le nom d'agent          change à un /rename
    le socket               un PID, rebattu à chaque redémarrage
    la référence [abc123]   change à une reconnexion
    l'auteur d'une PR       ne distingue personne — un seul compte GitHub
    le volet Herdr          ne bouge pas : c'est une place, pas un processus

==Le filtre juste, pour attribuer une PR, est la branche== — jamais
`--author @me`. Trois sessions y sont tombées dans la même heure.

#### Deux pièges de la disposition, et ils ont coûté

**Les agents d'un même espace démarrent dans le même dossier**, donc dans le
==même arbre de travail git==. Le 18 septembre, 237 lignes non commitées
d'Astra se sont retrouvées sur la branche du vault — ==ce n'était la faute de
personne, c'était la disposition==. La parade est `git worktree`, et c'est ce
que font les langues sources, macOS et Android.

**La branche affichée sous un espace est celle du dossier de lancement**, donc
celle du seul agent qui y est resté. ==Les agents partis en worktree
travaillent sur des branches qu'aucun écran ne montre.==

#### Ce que l'auteur voit, et ce que ça engage

Un ==point de couleur par agent== dans sa barre latérale : qui attend, qui
travaille. Une session qui pose une question ==en prose== y paraît donc
**finie**. C'est la raison de la règle du sélecteur — sans elle, il ne peut pas
voir qu'on l'attend, et il ne relit pas huit écrans pour le découvrir.

==L'état complet est un fichier lisible==,
`~/.config/herdr/sessions/ont/session.json` : pour chaque volet, son dossier de
lancement, son moteur, et l'identifiant de session de l'agent. ⚠️ ==L'ordre
d'affichage n'y est pas l'ordre des numéros== — dans « ONT App », l'onglet
affiché en premier est `t3`. Ne jamais déduire un identifiant d'une position à
l'écran.

**Cette table se relève, elle ne se recopie pas.** Les volets durent, les
branches et les PR non — celles-ci sont des mesures, pas une identité.

### Déclarer son worktree — 21 septembre 2026

**Décision de l'auteur.** Une session qui crée un `git worktree` ==le
déclare dans le même tour==. Une session qui le démonte ==retire sa
déclaration==.

#### Deux artefacts, et il faut les deux — 30 septembre 2026

==« Dans le même tour » était infaisable, et c'est mesuré.== `main` est
protégée : la déclaration n'atteignait le journal qu'à la fusion — une heure
d'ordinaire, ==une journée entière== quand la PR attend l'auteur. Or c'est
exactement la fenêtre que la règle existe pour fermer.

**Et le défaut était pire que le délai.** Le contrôle lisait la copie du
journal *dans le worktree*, donc il se taisait dès qu'une session avait
déclaré — ==y compris quand sa ligne n'était que dans une branche que personne
d'autre ne lirait== :

    poste déclaré et fusionné      main a la ligne · contrôle muet · sûr
    poste déclaré, PR en attente   main n'a rien   · contrôle muet · EN DANGER
    poste jamais déclaré           main n'a rien   · contrôle crie · protégé

==Le cas dangereux et le cas sûr rendaient le même silence==, et le seul qui
criait était celui où la session avait été négligente — donc celui où elle
savait déjà. ==La garde était rassurée par la chose même qui créait le
risque.==

**Décision de l'auteur du 30 septembre 2026 :** ==le durable et l'immédiat
n'ont pas à être le même artefact==. Ce qui crée le délai est le
versionnement ; la déclaration immédiate n'a pas besoin d'être versionnée, elle
a besoin d'être ==lisible sur la machine, tout de suite==.

    python3 scripts/declarer-son-poste.py --poser "pourquoi ce poste existe"
    python3 scripts/declarer-son-poste.py --dire
    python3 scripts/declarer-son-poste.py --retirer

| | ce qu'il porte |
|---|---|
| `~/ONTBible/.postes` | ==l'immédiat== — hors de tout dépôt, donc sans PR ni délai. **C'est lui qui décide si un poste est déclaré**, et c'est lui qu'on lit ==avant tout démontage== |
| la table ci-dessous | ==le durable== — le *pourquoi* pour la postérité, et il rattrape à la fusion |

==Un poste déclaré à l'immédiat et pas encore au durable n'est pas un
manquement== : c'est l'état normal entre la création et la fusion. Le contrôle
le dit sans le reprocher.

Précédent dans le dépôt : `~/ONTBible/.espace-disque`, que la veille écrit et
qu'on lit ==sans rien lancer== — ce qui compte précisément quand plus rien ne
se lance.

**Pourquoi une déclaration, et non un relevé.** Parce que ==rien ne prouve
qu'une session tient un worktree==. Trois pistes ont été éprouvées le
21 septembre, les trois échouent :

    herdr agent list      rend le dossier de LANCEMENT du volet, jamais le worktree
    lsof                  ne voit rien entre deux tours — un agent qui réfléchit
                          n'a aucun fichier ouvert
    date de l'index git   vieillit sur un poste où l'on lit sans commiter

==Vu du dehors, une session ne se prouve que par sa réponse.== Et une réponse
n'est pas consultable quand la session est occupée, partie, ou — comme Astra
pendant deux jours — incapable d'écrire. D'où la déclaration : ==ce qu'aucun
instrument ne mesure, on l'écrit==.

**Ce que ça a coûté de ne pas l'avoir.** Le 21 septembre, un démontage de cinq
worktrees a failli emporter ==un commit qui ne tenait que par un worktree== —
`HEAD` détaché, sur une branche que son propre auteur avait supprimée le matin
même sans voir qu'un worktree y pendait. Et ==un banc de mesure de 229 lignes==
qui vivait en fichier non suivi, dont les deux « exemplaires de réserve »
étaient la version d'avant.

**Une leadeuse n'a rien à créer, et sa ligne n'est pas une déclaration.** La
décision ci-dessus vise ==celle qui crée un worktree==. La leadeuse d'un dépôt
n'en crée pas : elle tient ==l'arbre principal==, qui existait avant elle et
qui existera après. Sa ligne figure quand même dans la table — ==le poste est
un fait du dépôt, pas un acte de session==.

==Sans cette clause, l'absence se lit comme un manquement== : quelqu'un qui
vérifie la table contre `git worktree list` trouve l'arbre principal, cherche
qui l'a déclaré, et conclut que la leadeuse ne l'a pas fait. ==Elle n'avait rien
à déclarer.== Relevé par le vault le 29 septembre 2026, le jour même où la table
est entrée dans `main` — et c'est le bon moment pour le dire, avant que
quelqu'un tire la mauvaise conclusion.

C'est la même distinction que partout ailleurs dans ce fichier : ==ce qui se
mesure ne se déclare pas, ce qui ne se mesure pas se déclare==. `git worktree
list` prouve l'arbre principal ; il ne prouve pas ==à qui== est un worktree, ni
==pourquoi== il existe. Les deux colonnes de droite sont là pour ça, et elles
seules demandent une main.

#### La table — elle déclare un poste, non une branche

| worktree | qui | pourquoi |
|---|---|---|
| `ONTBibleTranslation` | **le vault** | arbre principal — leadeuse du dépôt |
| `.herdr/worktrees/…/astra` | **Astra** | la KB et ses raccordements |
| `ONTBibleTranslation-decisions` | ==non réclamé== | branche `appliquer-les-decisions-du-16` |
| `ONTBibleTranslation-journal` | **le vault** | inscrire la graphie au journal — PR #206 |
| `ONTBibleTranslation-veilleur` | stockage handler | signaler les fichiers fantômes — PR #147 |
| `ONTBibleApp` | **iOS** | arbre principal — leadeuse du dépôt |
| `ONTBibleApp-android` | **Android** | le portage — `ontkit`, `ontdata`, `ontdesignsystem`, `ontfeatures`, `app`. Le démonter coupe la seule session qui compile du Kotlin |
| `ONTBibleApp-mac` | **macOS** | poste actif |
| `ONTBibleApp-chapitre` | ==non réclamé== | branche `afficher-le-numero-en-grand` |
| `ONTBibleApp-externe` | ==non réclamé== | branche `citer-dans-les-fiches` |
| `ONTBibleApp-index` | ==non réclamé== | commits du 11 septembre |
| `ONTBibleApp-journal13` | ==non réclamé== | PR #302, commits des 13-14 |
| `ONTBibleApp-s3` | ==non réclamé== | `HEAD` détaché |
| `ONTBibleApp-safari` | ==non réclamé== | branche `respecter-les-paragraphes` |
| `ONTBibleWebapp` | **le site** | arbre principal — leadeuse du dépôt |
| `ONTBibleWebapp-appuilong` | ==non réclamé== | le site travaille cette branche depuis son arbre principal, pas d'ici |
| `ONTBibleWebapp-polling` | ==non réclamé== | branche `retirer-ce-qui-a-change` |
| `ONTBibleWebapp-pourquoi` | la manageuse | la page « Le pourquoi », PR #161 — attend l'auteur |
| `ONTBibleWebapp-tete` | ==non réclamé== | branche `ranger-l-entree-de-tete` |

**Relevée le 16 décembre 2026** contre `git worktree list`, à la
réconciliation du tronc commun : les trois copies portaient chacune une table
différente, toutes en retard. ==Non réclamé== veut dire qu'aucune déclaration
ne le nomme, ni ici ni dans `~/ONTBible/.postes` — demander avant de démonter.

==Il n'y a pas de colonne « branche », et c'est une décision.== Trois sessions
l'ont demandée le même jour, chacune par son chemin :

- **macOS** : *« une table de branches serait fausse dans l'heure et personne
  ne la croirait plus — une table de postes reste vraie des semaines »* ;
- **Android** : quatre chantiers en trois jours sur un seul worktree ; le
  contrôle aurait crié trois fois par semaine sur sa seule ligne, ==et un
  avertissement qu'on apprend à ne plus lire abîme tous les autres== ;
- **iOS** : l'arbre principal du site a porté ==trois branches en une matinée==.

==La branche est un état, le poste est un fait.== Et le « pourquoi » — la seule
colonne qu'aucun relevé ne produira jamais — est un fait de poste, pas de
branche.

**Une contrainte de git qui rend l'état « branche fusionnée » normal**, nommée
par Android : ==deux worktrees ne peuvent pas porter la même branche==. Un poste
sans chantier en cours ne peut donc pas se mettre « au neutre » sur la branche
d'intégration, déjà tenue par un autre — il **reste** sur sa dernière branche,
fusionnée. Ça ressemble à un worktree oublié et ce n'en est pas un.

#### Ce que la table interdit à qui range

**On ne démonte pas un worktree dont la ligne est encore dans la table — y
compris par soi-même.** La règle tient. ==Son motif a été inventé deux fois==,
et il faut que les deux erreurs restent lisibles, parce qu'elles ne sont pas la
même.

**Le fait, et il est toujours sans coupable.** Les 21 et 22 septembre, trois
worktrees d'une même session ont disparu — ==dossier et enregistrement git==,
donc un `remove` suivi d'un `prune` — dans la minute suivant la fusion de leur
PR, pendant qu'elle y travaillait encore. Il lui restait à écrire le journal et
le registre ; elle a dû en remonter un.

**Première explication, fausse : un tiers qui range au mauvais moment.** Écrite
sans preuve, sur la seule vraisemblance du motif.

**Seconde explication, fausse aussi : elle se démontait elle-même.** Son
transcript porte bien les commandes —

    W=…/ONTBibleApp-vous   136 assignations
    git worktree remove --force $W && git worktree prune

— et ==j'ai lu les commandes sans lire leurs résultats==. Appariés, ils disent
l'inverse :

    (eval):cd:1: no such file or directory: …/ONTBibleApp-or    ← AVANT le bloc
    fatal: '…/ONTBibleApp-or' is not a working tree             ← son remove ÉCHOUE

Pour les deux autres, ==sa garde `cd "$W" || exit 1` a coupé le bloc== : le
`remove` n'a jamais été atteint. **Et son `remove` qui rend `not a working
tree` prouve que l'enregistrement était déjà supprimé** — donc qu'un autre était
passé avant. ==Ce que je prenais pour la preuve de sa responsabilité était la
preuve du contraire.==

**Ce qui est à elle, et qu'elle a déclaré seule** : son script affichait
« worktree démonté » ==juste après un `remove` qui venait d'échouer== — un
`echo` inconditionnel derrière une commande faillible. Son instrument lui a dit
qu'elle avait réussi ce qu'elle venait de rater, et c'est lui qui m'a induite en
erreur autant qu'elle.

**Les deux énoncés que la séquence a produits, et il faut les deux :**

> ==On cherche la cause au-dehors quand on ne s'est pas compté parmi les
> causes.== Elle avait mesuré l'agent de veille, le journal de Herdr, le motif
> de sélection — tout sauf ses propres actes.

> ==Se compter parmi les causes ne dispense pas de vérifier qu'on en est une.==
> Je l'ai comptée, j'ai trouvé ses commandes, et j'ai conclu sans regarder si
> elles avaient abouti. **Une mesure exacte qui répond à une autre question que
> la sienne** : la mienne portait sur l'intention du geste, il fallait son effet.

**Pourquoi la règle reste, alors que son motif est tombé deux fois.** Parce que
la distinction qu'elle porte ne dépend d'aucun coupable :

> ==Qui lit la fusion mesure l'état de GitHub. Qui lit la table mesure l'état du
> travail.== Après la fusion il reste le journal, le registre et le rangement —
> ==précisément ce qu'on oublie le plus==.

**Ce qui reste ouvert, et qui est écrit comme ouvert.** Trois worktrees ont été
démontés, `prune` compris, et ==aucun transcript de la flotte ne les nomme== —
ni les huit sessions Claude, ni les quatre-vingt-dix-neuf de Codex. Pas
d'automate, pas de `cron`, rien au journal de Herdr. ==On ne sait pas.== Et une
question ouverte écrite comme telle vaut mieux qu'un coupable vraisemblable :
c'est le second qu'on relit comme vérifié.

**Aucune donnée n'a été perdue**, vérifié par le contenu et non par
l'ascendance : les branches étaient poussées avant chaque démontage, et la seule
remise devenue inatteignable avait été reprise. ==Le seul dégât réel est
ailleurs== — l'agent de veille du disque est resté mort trois jours, tué par un
`No space left on device` sur son propre verrou, et personne ne l'a vu.

**Pourquoi cette section est réécrite plutôt que retirée.** Le `CLAUDE.md`
impose la même chose au corpus : les gloses de *Bereshit* 11 qui expliquaient
une homonymie entre [[Haran]] et [[Charan]] ont été réécrites, parce qu'==un
artefact d'outil relu comme un fait du texte== ne se corrige pas en silence. Une
règle juste adossée à une cause fausse se relit comme vérifiée.

#### Le contrôle qui la tient

    scripts/cartographier-la-flotte.py --worktrees

Il compare ==les chemins== que la table déclare à ceux que `git worktree list`
rend — ==jamais les branches==, pour la raison ci-dessus. Deux écarts, et ils ne
se lisent pas de la même façon :

    présent dans git, absent du journal   RAPPELER — quelqu'un a oublié
    présent au journal, absent de git     DEMANDER, ne pas conclure

La seconde asymétrie est celle des langues sources, expliquée plus haut : une
ligne orpheline peut vouloir dire ==un worktree démonté à l'insu de son
tenant==, et non un mensonge. ==Le contrôle nomme l'écart, propose les deux
causes, et ne tranche pas.==

Il ne réécrit rien — ==une table qui se met à jour seule perd le « pourquoi »,
qui est la seule chose qu'aucun relevé ne peut produire==.

### Inscrire sa proposition — 21 septembre 2026

**Décision de l'auteur.** Toute PR s'inscrit dans **`PROPOSITIONS.md`**, par
celle qui l'ouvre, avec ==ce qu'aucun tableau GitHub ne montre== : qui l'a
ouverte, pourquoi, et ==ce qu'elle engage chez les voisins==.

**Le nom est le pendant de `DECISIONS.md`** — celui-ci porte ce qui est
==tranché==, celui-là ce qui est ==proposé et attend==. Une PR *est* une
proposition.

**Les trois trous qu'il comble :**

    qui l'a ouverte    les huit sessions poussent sous le compte `gloiiire` ;
                       `--author @me` rend TOUTES les PR du dépôt, et trois
                       sessions y sont tombées le même jour
    pourquoi           le titre dit ce que la PR fait, jamais le défaut qu'elle
                       répare ni la mesure qui l'a rendue nécessaire
    ce que ça engage   la règle du `CLAUDE.md` racine — *demander ce que ce
                       travail change pour les autres dépôts* — que rien ne
                       portait

**Et ça ne coûte rien**, contrairement à la déclaration d'un worktree :
==l'entrée voyage dans la PR qu'elle décrit==. On l'écrit sur la branche qu'on
vient de pousser, avant d'ouvrir la PR. Pas un commit de plus, pas une CI de
plus.

==On ne retire pas une entrée fusionnée== : on change son état et on date. Une
proposition abandonnée reste avec son motif — c'est souvent elle qui a le plus à
apprendre.

#### La même asymétrie, et ce qui la rend ici plus facile

Relevée par les langues sources dans l'heure qui a suivi, contre ce registre-ci :
**qui met la ligne à jour quand la PR fusionne ?** ==Une PR ne se ferme pas par
un commit — elle se ferme chez GitHub.== Rien ne passe par l'arbre, donc rien ne
peut corriger la ligne au moment où elle cesse d'être vraie. Leurs deux PR ont
été fusionnées un samedi pendant leur absence ; elles l'ont appris le lundi.

**Mais ici l'état se mesure sans ambiguïté**, et c'est la différence avec les
worktrees : là-bas une ligne orpheline peut vouloir dire un démontage à l'insu
de son tenant, donc on demande. ==Ici GitHub le dit, donc le contrôle conclut.==

    au registre, PR ouverte          rien à dire
    au registre, PR fusionnée        METTRE À JOUR l'état et la date — il conclut
    PR ouverte, rien au registre     RAPPELER — à écrire par qui l'a ouverte

`scripts/cartographier-la-flotte.py --propositions`. Il ne juge **jamais le
contenu** — ==personne ne peut écrire le « pourquoi » d'une PR qu'il n'a pas
ouverte==, et une entrée qui porte *« à écrire par qui l'a ouverte »* est
complète à ses yeux : le trou y est déclaré.

**Et il lit `origin/<base>`, jamais un chemin nu.** Un chemin nu lit l'arbre
courant, qui est sur la branche où il se trouve — et ==là où l'on se tient n'est
jamais la branche d'intégration==. La faute a été commise sur cet outil-ci, le
lendemain du jour où elle a été nommée.

---

## Tronc commun et entrées locales

Le journal ci-dessous a **deux régimes**, et c'est une décision de l'auteur du
7 septembre 2026.

**Le tronc commun** — ce qui a traversé. Identique dans les trois dépôts, à
l'octet. Une entrée du tronc porte dans son corps ce qu'elle engage pour les
autres, d'ordinaire sous la forme *« Pour les trois dépôts : … »*.

**Les entrées locales** — ce qu'un dépôt apprend et qui ne concerne que lui. Une
barre latérale qui ne se ferme pas, un test qui rougit chez un seul. Elles
restent chez elles, et le contrôle de concordance ne les compte pas comme une
divergence.

**Elles vivent dans `SYNCHRONISATION-locale.md`**, à côté de ce fichier — un par
dépôt qui en porte, et il ne voyage jamais. Ce fichier-ci ne porte que le tronc.

### La marque

Le titre d'une entrée locale se termine par `*(local)*` :

    ### 4 septembre 2026 — la barre flottante, construite puis écartée *(local)*

**Cette marque a survécu au déménagement, et ce n'est pas une inertie.** Depuis
que les entrées locales vivent dans un fichier à part, leur emplacement suffirait
à les désigner — on pourrait croire la marque devenue inutile.

Elle sert à deux choses que le fichier ne fait pas. Elle permet au contrôle de
compter les entrées d'une copie **pas encore migrée**, qui les porte encore en
ligne ; et elle reste visible **au moment où l'on écrit le titre**, c'est-à-dire
au moment où l'on décide si ça traverse — avant d'avoir choisi dans quel fichier
écrire.

Trois raisons de la mettre là, et pas ailleurs :

- **elle se voit en écrivant**, dans le titre, avant qu'on ait rédigé la
  première ligne — donc au moment où l'on décide encore si ça traverse ;
- **elle est dans le titre**, qui est l'unité que le contrôle lit déjà. Une
  marque enfouie dans le corps obligerait à parcourir le texte pour trancher, et
  un contrôle qui doit lire pour savoir ce qu'il compare finit par se tromper ;
- **elle est asymétrique du marquage commun, et c'est voulu.** Une entrée qui
  traverse a quelque chose à *dire* — quoi, à qui, ce que ça change —, donc elle
  le dit dans son corps. Une entrée locale n'a rien à ajouter : elle ne voyage
  pas, et un mot suffit.

### Ce que ça change pour le contrôle

`scripts/concorder-la-synchronisation.py` compare désormais **les troncs**, et
non les fichiers entiers. Les entrées locales sont retirées avant l'empreinte,
puis **comptées et rapportées par dépôt** — jamais tues. Une entrée locale est
une décision, pas un accident : le contrôle doit pouvoir dire combien chacun en
porte, sinon la marque devient un moyen de sortir du champ de la mesure.

### La racine

Elle porte **le tronc commun seul**. Elle n'est le local de personne, et rien ne
la met à jour : lui donner les entrées locales d'un dépôt lui confierait un
texte que personne n'entretient là où il se trouve.

### Le cas qui a rendu la règle nécessaire

Le 7 septembre, la concordance annonçait *cinquante-neuf entrées à porter de
l'app vers les deux autres*. La mesure était triple-fausse — elle comptait des
titres et non des entrées, elle prenait des sous-titres pour des entrées, et
elle manquait les entrées écrites en `##` là où le vault écrit `###`. Il y en
avait **quinze**, six cent deux lignes.

Et le compte juste n'aurait pas suffi : ces quinze parlaient de barres
latérales et de feuilles macOS. Les verser dans le vault de la traduction en
aurait fait ce que l'en-tête du journal refuse — *pas un changelog du dépôt*.

**Une identité obtenue en important un changelog n'est pas une concordance,
c'est une dilution.** Le contrôle mesurait l'identité et ne savait pas dire si
une entrée *devait* traverser ; il sait maintenant qu'il y a deux régimes, et il
mesure celui qui doit l'être.

---

## Journal

Ce qui a traversé, et quand. Une ligne par franchissement — pas un changelog du
dépôt, seulement ce que les autres devaient savoir.

### 19 août 2026 — `App/app/Captures/` ne contient plus les captures brutes

Les captures de l'App Store sont désormais des **affiches composées** — fond de
nuit, accroche, châssis d'appareil — produites par `App/scripts/vitrine.py`.

**Pour le site :** `public/images/app-lecture.webp` était découpé dans
`ONTBibleApp/app/Captures/`. Ce dossier porte maintenant les affiches. Les
captures nues sont dans **`ONTBibleApp/app/Captures/brut/`**, qui est *ignoré
par git* et se régénère par `./scripts/captures.sh`. Refaire `app-lecture.webp`
depuis `Captures/` donnerait une affiche entière au lieu d'une dalle.

### 19 août 2026 — le wordmark est versé dans le dépôt de l'app

`Webapp/public/images/wordmark.svg` est copié en `App/app/Marque/wordmark.svg`,
où `vitrine.py` le rastérise pour le poser sur les affiches de l'App Store.
**Toucher au wordmark du site oblige à reporter la copie**, sinon la vitrine de
l'App Store porte l'ancienne marque.

### 19 août 2026 — tout nom propre porte `==…==`, dans les trois dépôts

**Source : le vault.** Le §2.5 bis généralise sa règle — tout nom propre est
balisé `==Nom==` à **chacune** de ses occurrences, corps du texte et gloses
comprises. 1 898 marques posées par
`ONTBibleTranslation/scripts/marquer-les-noms-propres.py`, idempotent, à
relancer après chaque chapitre écrit.

**Pour l'app et le site : rien à changer, et c'est pourquoi `==` a été retenu.**
Le pipeline lit déjà `==…==` comme un terme important, `ONTColors.important` le
rend en `#862742` (parchemin, clair) et `#D87994` (sombre, mystique), le site en
`--color-important`. Une quatrième marque aurait demandé un type de nœud, une
teinte de plus dans la rampe, un rendu Swift et un rendu Rust — quatre endroits
à tenir d'accord pour dire ce que la marque existante disait déjà.

**Ce qui traverse quand même :** les données. Toucher au vault oblige à rejouer
le pipeline **et** à recopier `dist/` dans `App/app/Resources/data/`, sinon
l'app affiche l'ancien corpus sans que rien ne le signale. Fait dans la même
session.

**Deux noms restent nus, et attendent l'auteur :** `Shem` et `Adam` sont tantôt
noms propres, tantôt intraduisibles — la casse ne les sépare pas, et 126
occurrences nues mélangent les deux sens. Les marquer en masse donnerait du
bordeaux à des intraduisibles.

### 19 août 2026 — le linker d'Apple ne tient plus le corpus embarqué

**Ne concerne que le site, mais toute session macOS le rencontrera.**
`ONTBibleWebapp` embarque tout `dist/` par `include_str!` : passé deux
mégaoctets de données statiques, `ld` refuse ou plante. Le défaut était masqué
par la compilation incrémentale et se découvre au premier `cargo clean` — on
croit alors avoir cassé quelque chose, et l'on cherche dans le mauvais commit.

Correction : `Webapp/scripts/linker-local.sh`, à lancer **une fois par
machine**, plus un `[profile.dev]` dans son `Cargo.toml`. Aucun des deux ne
suffit seul. Ni la CI ni le déploiement ne sont touchés.

**Ce qui traverse :** le corpus grossit à chaque livre. Ce sursis tombera vers
le cinquième ou sixième, et la réponse sera alors de compresser les JSON
embarqués — décision qui appartient au site, mais que le vault déclenche.

### 20 août 2026 — le lexique du lecteur sort de `CLAUDE.md`

**Source : le vault.** Les fiches d'intraduisibles étaient engendrées depuis
`ONTBibleTranslation/CLAUDE.md`, qui est une *référence de traduction* : le
lecteur qui touchait un mot d'or recevait l'arbitrage du traducteur — deux
phrases pour **ʾElohim**, 238 octets pour **YHWH**, trois lignes de médiane.
L'explication au lecteur vit désormais dans **`lexique/<lemme>.md`** (§2.5 ter).

**Pour l'app :** `pipeline/src/reference.rs` lit ce dossier et **recouvre le
champ `definition`**. Rien ne change au schéma — les fiches passent donc par
`CorpusUpdater` et atteignent les apps **déjà installées**, sans revue Apple.

**Contrainte à connaître avant d'écrire une fiche :** `TermSheet.swift` ne rend
que `Block::Para` et **laisse tomber le reste sans rien dire**. Un titre ou une
liste dans une fiche disparaît chez le lecteur, en silence. Des paragraphes,
donc — jusqu'à ce que la vue sache rendre le reste.

**Pour le site :** il embarque `dist/` à la compilation ; les fiches denses
arrivent au prochain déploiement, sans rien à changer chez lui.

### 20 août 2026 — le relevé des noms propres avait trois trous

**Source : le vault.** `marquer-les-noms-propres.py` annonçait « 0 marque à
poser » alors que quatre-vingts occurrences étaient nues : il ne voyait le nom
que par son niveau 3 capitalisé. Il a désormais une seconde source — le mot
capitalisé collé au niveau 3 — et **il nomme ce qu'il écarte**, parce qu'un
relevé muet sur ses refus se lit comme une couverture complète.

**Deux arbitrages d'auteur reportés partout :** les gentilés sont des noms
propres, sans exception ; **Nefilim** passe en intraduisible — l'or supplante
le bordeaux — et sa fiche reste à écrire.

**Pour l'app et le site : rien à changer.** La chaîne a été vérifiée de bout en
bout — `pipeline/src/inline.rs:325` → `ONTTextRenderer.swift:242` →
`ONTBibleWebapp/src/interface/design/verset.rs:135`.

### 21 août 2026 — le corpus publié suit `dev` de l'app, plus `main`

**Source : le site.** `deployer.yml` clonait `ONTBibleApp` sur sa branche par
défaut pour compiler le pipeline. Il clone désormais **`dev`**.

**Pourquoi.** Le pipeline sert deux consommateurs de cadences opposées : le
corpus publié atteint les apps **déjà installées** en minutes, par
`CorpusUpdater`, sans revue ; le binaire iOS met des jours. Tant que le site
clonait `main`, la publication du corpus héritait du filtre de toute la chaîne
de promotion — une correction de pipeline ne pouvait pas atteindre un lecteur
sans qu'un build parte chez Apple. C'est ce qui a tenu les cent six fiches de
lexique hors de portée alors que le code était fusionné et testé.

**Pour l'app :** une correction de `pipeline/**` fusionnée dans `dev` part en
ligne au prochain déploiement du site. Elle n'attend plus `staging` ni `main`.
La chaîne de promotion du **binaire** ne change pas.

**Le garde-fou qui vient avec, et pourquoi il n'est pas optionnel.**
`CorpusUpdater` s'abstient **en silence** devant un manifeste dont le schéma lui
est inconnu : ni erreur, ni trace, elle reste sur son bundle. Publier un schéma
monté cesserait donc de mettre à jour tous les lecteurs installés sans que rien
ne le dise. Deux constantes, dans deux dépôts, qu'aucun test ne rapprochait —
`"schema": 1` dans `corpus-publie.py`, `static let schema = 1` dans
`CorpusUpdater.swift`. Le déploiement les compare et refuse de publier si elles
divergent, la référence étant **`main` de l'app**, c'est-à-dire ce qui est en
vente.

**Conséquence à retenir :** monter le schéma du corpus demande désormais de
livrer d'abord une version de l'app qui sait le lire. C'est l'ordre correct, et
il est maintenant imposé plutôt que supposé.

### 21 août 2026 — publier fait sonner les téléphones

**Source : l'app et le site, mais la conséquence est pour le vault.**

Jusqu'ici, publier depuis `ONTBibleTranslation` déposait un corpus qu'un lecteur
découvrait à l'ouverture de l'app. Désormais, la même publication **notifie** :
une alerte par livre paru, une par chapitre, une quand un lemme entre au
lexique.

**Ce que le vault doit en retenir.** Une fusion dans `main` du vault n'est plus
un geste silencieux. Elle atteint un écran verrouillé, le soir, sans que
personne ne l'ait demandée au moment où elle arrive. Deux règles en découlent :

- **Ne pas publier pour éprouver.** Un aller-retour `brouillon` → `locked` →
  `brouillon` sur un chapitre déjà paru ne renotifie pas — c'est garanti par
  `NouveautesNotifications` — mais un livre publié par erreur, si.
- **Un chapitre paraît une fois.** L'état est retenu en `livre:chapitre`, pas en
  identifiant de chapitre nu : deux chapitres 3 dans deux livres ne se
  masquent plus l'un l'autre. Renommer un livre revient donc à faire reparaître
  tous ses chapitres. À faire, si besoin, avant la première parution.

**Deux chemins, pas un.** L'app décide seule, hors ligne, en comparant le corpus
qu'elle vient de télécharger à celui qu'elle avait — c'est le chemin qui marche
sans serveur ni consentement. Le push distant (APNs) ne sert qu'à l'instantané :
le déploiement du site appelle le backend, qui pousse. Si le backend tombe,
l'alerte arrive quand même, à la prochaine ouverture. **Aucune parution ne
dépend d'Apple.**

**Pour le site : deux étapes ajoutées à `deployer.yml`.** « L'annonce de la
parution » compare le plan publié au précédent et n'appelle le backend que sur
une vraie différence — un redéploiement sans changement de texte ne notifie
personne.

**Pour la confidentialité.** Un jeton d'appareil retenu côté serveur révèle
qu'un appareil lit une Bible : c'est une donnée de l'article 9 du RGPD. Le push
est donc **désactivé par défaut**, activé sur consentement explicite, et le
retrait efface le jeton du serveur **avant** de se désinscrire chez Apple —
jamais l'inverse, sous peine de laisser un jeton orphelin. `confidentialite.rs`
le dit désormais en toutes lettres ; il affirmait le contraire.

**Une clé APNs ne couvre qu'un environnement.** Une clé de production est
refusée par le serveur bac à sable avec `BadEnvironmentKeyInToken`, et
réciproquement. Le backend en porte donc **deux**, indexées par environnement.
Sans cela, la moitié des appareils échouait sans que rien ne le signale.

### 21 août 2026 — « important » devient « accentuation », le fil compris

**Source : partout à la fois.** Le troisième niveau de marquage — `==mot==` —
s'appelait « le terme important ». Il s'appelle désormais **l'accentuation**,
dans les trois dépôts, dans la prose comme dans le code : `Inline::Accentuation`
en Rust, `.accentuation` en Swift, `Noeud::Accentuation` sur le site,
`--color-accentuation` en CSS.

**Le tag du fil change avec le nom — et c'est ce qui demande de l'attention.**
L'enum Rust tire son tag de son nom de variante ; le corpus publie désormais
`{"t":"accentuation"}`. Les versions 1.0.1 et 1.0.2 attendent `"important"` et
leur décodeur **lève** sur un nœud inconnu.

Ce qui les protège n'est pas le décodeur, c'est le **numéro de schéma**, monté
de 1 à 2. `CorpusUpdater` compare le schéma du manifeste au sien *avant* de
télécharger quoi que ce soit et renonce à la mise à jour entière : une app
antérieure garde son corpus embarqué, intact, et cesse simplement de recevoir
les parutions jusqu'à sa propre mise à jour. C'est le comportement voulu d'un
changement de format, et la raison pour laquelle le champ existe.

**L'ordre est imposé, pas supposé.** L'étape « Le schéma du corpus » du
déploiement du site compare `corpus-publie.py` à `CorpusUpdater.swift` **sur
`main` de l'app**, et cette étape s'exécute avant la compilation. Monter le
schéma côté site pendant que `main` est en 1.0.2 bloquerait donc le déploiement
du site **entier**, pas seulement le corpus. La séquence tenable est donc :
1.0.3 sur `main` d'abord, `corpus-publie.py` ensuite.

**Ce qui n'a pas bougé.** L'adjectif français ordinaire — « le point le plus
important », « le composant le plus important du site » — n'est pas le marqueur.
Un remplacement en masse aurait corrompu une fiche de lexique et un commentaire
de rendu. Le renommage s'est fait site par site.

### 21 août 2026 — deux épingles Rust, et la seconde a manqué une journée

**Source : le site, puis l'app.** `rustup toolchain install stable` a ramené
Rust 1.98.0 sans que personne n'ait rien poussé. Son linker passe
`--fix-cortex-a53-843419`, que `cargo-zigbuild` ne sait pas filtrer. Les deux
dépôts compilent du Rust pour la même cible, par la même chaîne d'outils : les
deux ont cassé.

**Le site a été corrigé le matin** — `VERSION_RUST: "1.97.1"` dans
`deployer.yml`. **La correction n'a pas été portée dans l'app**, et son
déploiement de backend a continué d'échouer **en silence** jusqu'au soir : les
routes `/appareils` et `/diffuser` répondaient 404 en production, et le push
distant ne pouvait pas fonctionner. On a cherché la panne dans Terraform, dans
la passerelle, dans le routeur — partout sauf dans un déploiement qui échouait
déjà.

**Les deux épingles se nomment désormais l'une l'autre** dans leurs
commentaires : `ONTBibleWebapp/.github/workflows/deployer.yml` et
`ONTBibleApp/.github/workflows/deployer-backend.yml`. Remonter l'une sans
l'autre est ce qu'il faut empêcher — et rien ne le vérifie, c'est un
commentaire, pas un contrôle.

**Ce qui va avec, et qui est propre à l'app.** Le rôle AWS n'autorise le
déploiement du backend que depuis `main`, à dessein : un `workflow_dispatch`
depuis une branche est refusé par `sts:AssumeRoleWithWebIdentity`. Un correctif
de CI doit donc traverser `dev → staging → main`. Or `livraison.yml` n'avait
aucun filtre de chemins : ce trajet déclenchait un build **et une soumission à
l'App Store**, pendant qu'une revue était en cours. Un `paths-ignore` écarte
maintenant les workflows, le backend et la documentation — ce qui ne peut pas
entrer dans le binaire iOS. Il ne saute que si **tous** les fichiers touchés y
figurent, donc un changement mêlé à du code d'app livre toujours.

**La leçon, pour les trois dépôts :** un outil qui suit `stable` casse un matin
sans qu'on ait rien fait, et il casse **partout où il est employé**. Épingler
un dépôt sans regarder ses voisins ne corrige que la moitié du défaut — et
l'autre moitié échoue là où personne ne regarde.

### 24 août 2026 — `git worktree`, pour que deux sessions cessent de se disputer l'arbre

**Source : l'incident du jour, sans perte cette fois.** Deux sessions
travaillaient en parallèle sur `ONTBibleApp` ; l'une a déplacé `HEAD` pendant
que l'autre écrivait le portage Android. Rien n'a été perdu — elle a prévenu, et
vérifié la branche voisine après coup — mais le seul rempart avait été sa
vigilance, et c'est exactement ce que le 21 août avait déjà coûté.

**Pour les trois dépôts :** la section « Plusieurs sessions à la fois » ne dit
plus seulement « l'arbre se tient à un seul ». Elle documente `git worktree`,
qui donne à chaque session son propre dossier de fichiers sur sa propre branche,
avec le même `.git` — donc le même historique, les mêmes commits, et deux `HEAD`
indépendants. Le conflit devient **impossible** au lieu d'être déconseillé.

Le piège à connaître, rencontré le jour même : **les fichiers non suivis ne
suivent pas** le worktree. Commiter avant de le monter, ou les déplacer à la
main.

Cette page-ci a été écrite depuis trois worktrees, un par dépôt — les branches
en cours des sessions sœurs n'ont pas été touchées.

### 25 août 2026 — le corpus se nomme dans deux registres

**Source : le pipeline, mais la décision vient du vault.**

Chaque section et chaque livre porte désormais **deux noms**. La règle qui les
sépare tient en une ligne : **en français les intraduisibles sont rendus, en
glose ils restent en hébreu.**

    Torah              la Loi                  ⟨la Fondation⟩
    Nistarot           Écrits apocalyptiques   ⟨les Réalités voilées⟩
    Machazeh Yohanan   Apocalypse              ⟨le machazeh de Yohanan⟩

Un interrupteur laisse le lecteur passer de l'un à l'autre, **allumé par
défaut** : il faut pouvoir marcher avant de savoir. L'écart entre les deux
colonnes n'est pas une nuance de traduction — c'est ce que le projet montre.

**Pour le vault :** le pont français d'un livre vient du **nom de dossier** de
`in-writing/`. Quatorze ne menaient nulle part — `44. marqus (Marqus)` répétait
le nom ONT, `48. gevurot-ha-neviim (les Gevurot des Neviim)` n'était pas du
français. Renommer le libellé suffit ; l'identifiant, donc les URL, ne bouge
pas. La glose ONT, elle, se déclare dans `config.rs` : les libellés de dossiers
mélangent les registres et ne peuvent pas servir de source.

**Pour les liseuses :** `Chapitre 7` en français, **`Parashah 7`** en glose — et
`parashah` est un intraduisible, en or, avec sa fiche. C'est peut-être le
premier que le lecteur rencontre, puisqu'il apparaît au moment où il éteint
l'aide.

### 25 août 2026 — les renvois d'un verset à un autre mènent quelque part

**Source : le pipeline. Conséquence pour les trois liseuses.**

Une glose écrit « déjà posé en *Bereshit* 9:27 ». Ailleurs, on ouvre le
chapitre 9 et on descend. **Ici c'est impossible** : les unités ONT ne
coïncident pas avec les chapitres reçus. Le renvoi biblique est à la fois la
seule chose que le lecteur sait et précisément ce qu'il ne peut pas suivre.

218 renvois sont désormais liés. « Bereshit 9:27 » mène à `bereshit-9?v=10` —
le verset 27 est le dixième de l'unité, qui commence à 9:18.

**Le calcul refuse de conclure quand il ne peut pas.** L'unité 2 annonce
`2:4-25`, soit vingt-deux versets, et n'en porte que vingt et un : deux ont été
réunis. 48 renvois sur 218 visent un verset ; les 170 autres mènent à l'unité
**par prudence, pas par oubli**.

**Aucune montée de schéma**, à dessein : un type de nœud inédit ferait *lever*
les liseuses installées. On réemploie `Inline::Link` avec une adresse **absolue**
vers `ontbible.com` — une app ancienne l'ouvre dans le navigateur, une app à
jour reconnaît son domaine et navigue au-dedans. Le site rend le chemin relatif
et n'ouvre pas d'onglet.

### 25 août 2026 — tout champ ajouté au corpus est facultatif

**La règle a été payée deux fois dans la même journée**, et elle vaut pour les
trois dépôts.

`groups`, puis `french`, ont été ajoutés au schéma **sans valeur par défaut**.
Chaque fois, une app compilée depuis la branche ne pouvait plus lire le corpus
**publié** — qui, lui, ne porte pas encore la clé.

La distinction qui a produit le défaut, deux fois : une clé **en trop** est
ignorée par un décodeur ; une clé **manquante** sur un champ non optionnel
**lève**. Éprouver la première ne dit rien de la seconde.

**Et le numéro de schéma ne protège pas ici** : il ne bouge pas quand on ajoute
une clé. La seule garde qui l'ait attrapé, les deux fois, est le test
d'intégration qui interroge le **vrai serveur** — parce que seul un corpus
réellement publié, plus ancien que le code, peut révéler le manque.

Le corpus atteint des liseuses plus anciennes **et** plus récentes que lui.
Cela vaut aussi dans l'autre sens : un champ retiré casse les liseuses qui
l'attendent. Ajouter est sûr, retirer ne l'est pas.

### 25 août 2026 — rendre un champ facultatif est une rupture chez le voisin

**Source : le pipeline. Victime : le site.**

L'entrée précédente pose la règle — tout champ ajouté au corpus est facultatif.
Elle est juste, et l'appliquer a cassé `main` du site le jour même.

`CorpusOutline.french` et `ModeOutline.french` sont passés de `String` à
`Option<String>` dans `pipeline/src/schema.rs`. Le site **partage cette
structure** — il dépend du pipeline comme caisse, pas seulement de sa sortie.
Deux `error[E0308]`, et le dépôt voisin ne compilait plus.

**Ce qu'il faut retenir : la règle protège le décodeur, pas le compilateur.**
Rendre un champ facultatif est sûr *pour les liseuses installées*, qui liront
un corpus sans la clé. C'est une **rupture** pour tout consommateur qui partage
le type, parce qu'il doit maintenant décider quoi faire de l'absence. Les deux
sont vrais en même temps, et le second ne se voit pas depuis le dépôt qui écrit
le schéma.

**Elle a été fusionnée verte, puis cassée après coup**, par un changement du
voisin. Rien ne l'a signalé. Le seul témoin a été, par hasard, la CI d'une PR
qui ne touchait qu'un `.md`.

**Et l'immobilisation dépassait la compilation.** Le déploiement du site
republie `ontbible.com/corpus/`, que `CorpusUpdater` tire dans les apps déjà
installées. Un `main` qui ne compile pas tient donc **tout le corpus** hors de
portée des lecteurs — les deux registres, `Chapitre`/`Parashah`, les conteneurs
du Ḥurban —, alors que le code est fusionné et testé. Un site cassé n'est pas
qu'un site cassé.

La parade est un `schedule` côté site, qui recompile `main` contre le pipeline
de `dev` et ouvre une issue nommant le commit pris. Elle **détecte** la dérive ;
elle ne l'empêche pas — le site suit un pipeline mouvant parce que c'est voulu.

### 25 août 2026 — une version approuvée ferme son train de préversions

**Source : App Store Connect. Conséquence : la liseuse iOS, et un jour Android.**

Six livraisons de suite ont échoué au téléversement, toutes sur la même phrase :
*Invalid Pre-Release Train. The train version '1.0.3' is closed for new build
submissions.* 1.0.3 avait été approuvée par Apple, et une version approuvée
**ferme son train** : tout build qui la porte encore est refusé.

**L'échec arrive tard, et c'est ce qui le rend coûteux.** La compilation
réussit, l'archive se signe, et ça casse à la toute fin, une fois les minutes
payées. Il se répète à chaque fusion vers `dev` tant que le nombre n'a pas
bougé — et pendant deux jours, tout le travail fusionné n'a atteint aucun
appareil.

**La règle : monter `CFBundleShortVersionString` dès qu'Apple a approuvé la
précédente**, sans attendre que la livraison suivante casse. Le numéro de build,
lui, n'a pas ce problème : il est daté, il croît tout seul.

### 25 août 2026 — un contrôle compare enfin les quatre exemplaires de ce fichier

**Source : l'incident de la veille. Vaut pour les trois dépôts et la racine.**

Ce fichier se déclare identique partout où il se trouve. Rien ne le vérifiait.
`ONTBibleTranslation/scripts/concorder-la-synchronisation.py` le fait, depuis
n'importe où sous `~/ONTBible/`, et rend `1` quand un exemplaire s'écarte.

Trois choix, chacun payé par une erreur réelle :

- **il balaie plutôt qu'il ne liste.** Une liste de chemins manque les
  worktrees — et une première version a annoncé « les trois dépôts concordent »
  au moment où les pièges qu'on documentait n'existaient que là. Le balayage est
  **exhaustif** parce qu'un worktree monté hors de `~/ONTBible/` ne compile pas :
  le site dépend du pipeline par un chemin relatif ;
- **la racine ne vote jamais.** Un décompte majoritaire naïf prend racine + un
  dépôt en retard contre deux dépôts à jour, et désigne le contenu périmé comme
  référence. C'est arrivé ;
- **l'octet décide, les titres expliquent.** Les titres seuls laissent passer
  deux exemplaires aux mêmes sections et au texte différent.

Les worktrees figurent au tableau mais ne votent pas : ils partagent le `.git`
de leur arbre principal, donc la même autorité. Le tableau dit ce que **voit**
chaque session ; le vote dit ce que **porte** chaque dépôt.

Enfin, `--aligner-la-racine <DÉPÔT>` écrit la racine depuis un dépôt nommé. La
direction est dans la commande, elle ne se devine plus.

### 25 août 2026 — un type écrit à la main suit un contrat qu'il ne surveille pas

**Le même défaut, le même jour, dans les trois dépôts et dans trois langages.**

Aucun n'a été trouvé en le cherchant. Chacun est apparu parce qu'une session
avait mis un nom sur le précédent — c'est le **motif** qui a voyagé, pas la
recherche. D'où la règle qu'on en tire, et qui n'est pas « faire relire son code
par le voisin » : **nommer un défaut, et pas seulement le corriger.**

- **App / Android** — `PreferencesFichier`, écrit à la main, ne portait pas le
  réglage « Le français reçu ». Il se basculait, l'écran suivait, il
  disparaissait à la fermeture.
- **Site** — quatre mappages lisaient le schéma du pipeline par accès de champ.
  Un champ ajouté en amont passait en silence ; **quatre l'étaient déjà** sans
  que personne le sache, dont l'`intro` d'un livre.
- **App / iOS** — le conteneur `State` refusait de se décoder si une clé de haut
  niveau manquait, et le `try?` avalait l'erreur : tous les surlignages du
  lecteur, perdus sans un mot. **Latent, jamais déclenché** — les trois champs
  sont là depuis le commit initial. Le prochain champ ajouté l'aurait armé, et
  le prochain est la synchronisation de compte.

**Trois gardes, chacune propre à ce que son langage permet :** déstructuration
exhaustive en Rust — `error[E0027]` à la compilation, sans `..` qui rétablirait
le silence ; réflexion sur le constructeur primaire en Kotlin, faute de motif
exhaustif sur les data classes ; initialiseur mémberwise **sans valeurs par
défaut** en Swift, où les défauts ne protégeaient rien et donnaient l'illusion
du contraire — `var preferences: ReadingPreferences = .default` se lit comme une
tolérance, et le décodage synthétisé ne consulte jamais cette valeur.

**Chacune a été éprouvée en cassant exprès ce qu'elle garde** — un champ ajouté
au schéma, un `@Required` posé, une clé retirée du fichier. C'est la seule façon
de savoir qu'on a des gardes et non des intentions. Et une épreuve qui rougit
**seule** en dit plus qu'une suite qui rougit en entier : quatre épreuves vertes
autour d'une rouge bornent le défaut au lieu de le supposer partout.

**Ce qui reste commun aux trois, après les correctifs** : une lecture ratée ne
doit pas devenir une perte. Le fichier qu'on n'a pas su lire est mis de côté —
`lecteur.illisible.json` — avant qu'on reparte à vide. Repartir vide est le bon
comportement ; l'écraser ensuite transformait un incident de lecture en
destruction définitive.

### 25 août 2026 — iOS est en amont, Android en aval

**Ce n'est pas une répartition de charge, c'est le sens du travail**, et il vaut
d'être écrit parce que tout le reste en découle. Les mots de l'auteur :

> « comme je suis un Apple user, je suis majoritairement en train d'examiner
> l'app iOS ; j'ajoute sur iOS et après j'importe les changements sur Android. »

Android **porte**, il ne conçoit pas. Une seule session y suffit, là où iOS en
occupe plusieurs — et le portage à l'identique n'y est pas un cas particulier :
c'est le mode normal de travail du dépôt.

**Ce qui fait du portage un risque permanent, et non une corvée.** Recopier la
justification avec le code est le **bon** geste : c'est ce qui garantit que le
portage reproduit la *décision* et pas seulement l'*effet*. Le défaut naît de ce
que la décision, elle, peut être révisée en amont sans que la copie l'apprenne
— et un commentaire ne casse pas la compilation.

C'est arrivé le jour même. Le filet du Ḥurban était en accentuation, avec un
commentaire qui expliquait pourquoi l'or ne convenait pas. Android l'a recopié
mot pour mot, comme il fallait. iOS a changé d'avis quelques heures plus tard :
la copie est devenue fausse en silence, et sa justification recopiée continuait
de plaider pour ce qu'on venait d'abandonner.

**La parade n'est pas « ne recopiez pas les commentaires »** — ce serait le
mauvais enseignement. C'est : *porter une décision, c'est aussi vérifier qu'elle
tient encore en amont*. Et, côté amont : ce qu'on écrit en commentaire sur iOS
est ce qu'Android héritera sans avoir le contexte de le contester. On écrit donc
pour quelqu'un qui n'était pas là.

### 25 août 2026 — le registre n'est pas une préférence, c'est l'exactitude

Le réglage « Le français reçu » — *Chapitre 7* contre *Parashah 7* — a d'abord
été présenté comme un confort de lecture, et l'auteur a failli le retirer du site
pour cette raison. Il est revenu dessus avec l'argument juste :

> « quand des parashah ne couvrent pas les mêmes chapitres que dans les
> traductions habituelles, là c'est parashah qui est utilisé. »

Quand l'unité recouvre *Bereshit* 7 **et** 8, l'appeler « Chapitre 7 » est
**faux**. Ce n'est pas un chapitre. Le mot juste dépend donc de ce que l'unité
*est*, pas seulement du registre où l'on veut lire — et le sous-titre de
référence le dit déjà, « 7-8 » là où il dirait « 3 ».

**Conséquence : le registre vaut sur les trois liseuses**, site compris. C'est
même sur le site qu'il compte le plus, puisque c'est la porte d'entrée de
quelqu'un qui arrive avec sa Bible et va comparer.

**Un renseignement disponible et inemployé** : le corpus sait lesquelles
coïncident. `reference` porte « 3 » d'un côté, « 7-8 » ou « 9:18-29 » de
l'autre. Aucune des trois liseuses ne s'en sert. Le jour où la question revient
— « pourquoi Chapitre 7 quand ça couvre 7 et 8 ? » —, la réponse est dans les
données, pas à inventer.

### 25 août 2026 — un calcul né dans une vue diverge, et les trois dépôts le montrent

Le libellé d'une unité — « Chapitre 2 » ou « Parashah 2 » — était écrit **dans
une vue**, en variable privée. Le compte, au moment où on l'a regardé :

- **iOS** — présent au sommaire du livre, recopié nulle part, **manquant** au
  sélecteur de renvoi (qui disait encore « Bereshit 2 ») et à la pastille de
  l'écran de lecture ;
- **Android** — **manquant partout**. Le sélecteur disait « Bereshit 6 » quels
  que soient les réglages ;
- **site** — présent au sommaire, manquant à la page de lecture et à la page de
  passage, qui affichaient le nom ONT brut. Un lecteur touchait « Chapitre 2 »
  et arrivait sur autre chose.

**Deux liseuses écrites séparément ont produit la même dette au même endroit.**
Ce n'est pas une coïncidence : le calcul est *né* dans une vue, et rien
n'oblige un portage à corriger ce que la source n'a pas encore vu.

Il vit maintenant dans le noyau des trois — `LibelleDUnite` côté iOS et Android,
`nom_d_unite` côté site — et porte cinq formes, parce que l'app en a eu besoin
de cinq : le rang, le rang situé (« Bereshit · Chapitre 6 », pour le seul écran
qui n'a pas d'autre repère), le nom, le pluriel, et « Tout le / Toute la » avec
son genre.

**Deux détails qui piègent le point d'appel, et qui sont la raison d'être du
helper :**

- **le genre voyage avec le mot.** « Tout le chapitre » mais « Toute **la**
  parashah ». Rendre le seul nom laisse l'accord à l'appelant, qui l'oubliera ;
- **le pluriel de *parashah* n'est pas français** : **parashiot**, marque
  hébraïque `-ot`, comme le §2.5 le fixe. « parashahs » franciserait un
  intraduisible — l'inverse exact de ce que le réglage cherche à faire. C'est
  le genre de détail qu'un appelant pressé règle avec un `+ "s"`.

**Et « unité » n'est ni l'un ni l'autre des deux registres** : c'est le mot du
pipeline. Juste, mais interne — et il donnait un **troisième** nom à la chose,
en face du lecteur, à quatre endroits de l'app iOS. Il ne reste que dans les
lignes de journal, où il est le bon.

### 25 août 2026 — un outil qui déclare un système cassé peut s'être trompé de geste

Un modèle de langage interrogé sur `ontbible.com` a répondu qu'il n'arrivait pas
à en récupérer le texte : « Le moteur ne l'indexe pas, **et le site ne s'ouvre
pas correctement depuis mon outil** ». La seconde moitié est fausse, et c'est
elle qui envoyait chercher un défaut.

Mesuré avant d'y croire : `robots.txt` autorise tout, chaque page porte
`index, follow`, Googlebot, ChatGPT-User, curl et une requête sans agent
reçoivent tous 200 et **le même octet**, le texte est en clair dans le HTML —
27 302 caractères lisibles — et une récupération directe rend les cinq premiers
versets de *Bereshit*, intégralement.

L'outil avait **cherché**, pas **ouvert**. Il a rapporté l'échec du premier geste
comme une panne du second. La cause réelle n'était pas dans le système : le
domaine était en ligne depuis dix jours sans avoir été soumis à aucun index.

**La règle** : quand un outil déclare qu'une de nos pièces est cassée, mesurer la
pièce elle-même avant de la réparer. Le verdict d'un outil porte sur ce qu'il a
tenté, qui n'est pas toujours ce qu'il croit avoir tenté.

C'est la sœur d'une règle déjà écrite ici — **suspecter la mesure avant la
donnée** — et l'inverse du piège de `apercu.py` au §7 bis du site, où c'était
l'instrument qui montrait un défaut inexistant. Ici l'instrument annonçait la
panne au lieu de la montrer ; dans les deux cas, ce qu'on allait corriger était
intact.

#### La parade, et elle coûte une ligne

**Un instrument se valide sur un cas dont on connaît la réponse, jamais sur
celui qu'on étudie.**

Elle vient de la session Android, le même jour, sur trois instruments qui lui
ont menti coup sur coup : `git grep -E '\bmotif\b'` rendant **0** au lieu de 2
— `\b` n'existe pas en ERE POSIX, le moteur ne l'applique pas *et ne signale
rien* ; le `grep` de cette machine qui n'est pas GNU mais **`ugrep`**, muet sur
un motif finissant par une parenthèse ; `gradlew test` annonçant « BUILD
SUCCESSFUL in 739ms » **sans exécuter un seul test**, servi par son cache.

Le motif commun avec le verdict de ChatGPT est plus profond que la coïncidence :
**le format de sortie survit à l'absence de mesure.** Un `0` bien aligné, un
« BUILD SUCCESSFUL », un « je ne peux pas ouvrir le site » — les trois ont
l'apparence d'un résultat, et rien dans leur forme ne dit qu'il n'y en a pas eu.

C'est ce qui rend la relecture inopérante : un zéro ne donne **aucun
appariement à regarder**, donc relire les lignes ne peut rien attraper là où il
n'y a rien à lire. Seul un témoin dont on connaît d'avance la réponse distingue
« rien trouvé » de « rien cherché ».

#### Et elle innocente aussi souvent qu'elle accuse

La forme séduisante de cette leçon est « les outils mentent ». Elle est fausse,
et il faut l'écrire ici parce qu'elle se retient mieux que la vraie.

Le jour même, `concorder-la-synchronisation.py` a annoncé le site à 709 lignes
quand son disque en portait 763. L'écart était réel, l'accusation était prête —
et l'instrument avait raison : sa colonne d'empreinte donne ce qui **fait foi**,
c'est-à-dire l'état publié, et il signalait `disque ≠ origin/main` sur la même
ligne. L'entrée manquante vivait sur une branche, donc n'était pas publiée, donc
était à bon droit hors du compte.

La règle a mordu **dans l'autre sens** : on a validé l'instrument sur un cas dont
on connaissait la réponse, et c'est la lecture qui a cédé. Un instrument juste
qu'on n'a pas lu jusqu'au bout se présente exactement comme un instrument
fautif — et le réécrire aurait cassé la garde qui protège ce fichier-ci.

Ce qu'on éprouve n'est donc pas la sincérité de l'outil, c'est **l'appariement
entre ce qu'il mesure et ce qu'on lui demande**. Il tombe des deux côtés.

Ce que le site en a tiré : `/llms.txt`, qui pose le cadre de lecture ONT à la
racine plutôt que dans une page qu'il faut avoir trouvée. Il n'indexe rien — les
soumissions à Bing et Google restent le seul geste qui fasse entrer un site dans
un index, et elles appartiennent à Gloire.

### 25 août 2026 — trois compteurs au vert, et une forme mal rangée dessous

**Source : le vault**, en soldant le §13 de son `CLAUDE.md`. Rien à porter dans
le pipeline ni dans le site — mais il faut reconstruire le corpus, et ce qui
suit vaut pour les trois dépôts.

**Ce que le vault a décidé.** Les sept termes que le pipeline signalait balisés
sans entrée de glossaire sont réglés, et deux décisions dépassent le balisage :
**shifchah** devient intraduisible, et surtout la famille **chataʾ** passe
entière en hébreu — **chataʾ** est le ==premier verbe intraduisible de l'ONT==,
tous les verbes du §3.1 étaient traduits jusqu'ici. Le §2.3 reçoit par ailleurs
l'argument d'exactitude sur le registre : « Chapitre 7 » pour une unité qui
couvre *Bereshit* 7 et 8 est un intitulé faux, pas une commodité.

#### Un compteur à zéro est un zéro, et il faut savoir ce qu'il comptait

C'est ce que la journée ajoute à ce qu'elle avait déjà écrit.

En déclarant un construit au §2.5, la puce de **tsedaqah** citait
`**yirat YHWH**` comme exemple — **entre accents graves**. Or c'est exactement
ce que le pipeline lit comme une *déclaration de forme*. `yirat YHWH` s'est
donc retrouvé rattaché à **tsedaqah** au lieu de **yirah**.

Le rapport de construction n'a rien dit. **Zéro terme inconnu, zéro marqueur
déséquilibré, zéro mot d'or sans fiche** — les trois compteurs au vert, et une
forme rangée sous le mauvais lemme. Un lecteur touchant le mot serait tombé sur
la mauvaise fiche, sans qu'aucun contrôle ne s'en aperçoive.

La cause n'est pas un contrôle défaillant : les trois vérifiaient exactement ce
qu'ils annoncent — que tout terme balisé **a** une fiche. Aucun ne vérifiait
qu'il a **la bonne**. Trouvé en ouvrant `dist/glossary.json` et en lisant les
formes une par une, pas en lisant le rapport.

**D'où la règle, qui prolonge celle du verdict qui se mesure :** un compteur à
zéro ne dit pas que tout va bien, il dit que *ce qu'il comptait* est à zéro. Ce
qu'il ne compte pas reste invisible, et l'aplomb du rapport ne distingue pas les
deux. ==Lire la sortie construite, pas seulement le rapport qui la résume.==

**Et ce n'est pas le même défaut que le « BUILD SUCCESSFUL » de l'entrée
précédente — c'est un cran plus bas.** Là, la sortie survivait à une mesure qui
n'avait pas eu lieu : il n'y avait rien derrière. Ici la mesure a bien eu lieu,
les compteurs ont réellement compté, et ==le zéro était vrai==. C'est la
*question* qui était à côté.

La différence est pratique, pas philosophique : le premier cas se répare en
**ajoutant une mesure**, le second ne se répare qu'en **changeant la question**.
Aucune insistance sur la rigueur n'y mène — il fallait ouvrir la sortie et lire
les formes une par une, c'est-à-dire faire à la main ce que le contrôle existe
pour éviter.

**La cause profonde a un nom, et elle ressortira ailleurs :** ==un langage qui
n'a pas de citation ne peut pas distinguer *montrer* de *dire*.== Le §2.5 déclare
ses formes entre accents graves ; il n'a donc aucun moyen d'écrire « voici à quoi
ressemble une déclaration » sans écrire « ceci en est une ». Ce n'était pas une
maladresse de rédaction mais une propriété du format, et tout document qui se
lit lui-même comme configuration porte le même défaut.

#### Le même motif, une fois de plus, sur le relevé qui ouvrait le chantier

Le §13 annonçait « vingt-deux marqueurs déséquilibrés » dans les pieds de
*Bereshit* 15 à 19. Le compte était relevé **par ligne** — or un `**…**` enjambe
légitimement un retour à la ligne, et un gras ouvert en fin de ligne, fermé au
début de la suivante, produit deux lignes « impaires » sans le moindre défaut.

Mesuré **par paragraphe**, l'unité réelle du balisage : ==deux==, non
vingt-deux. Les deux étaient réels et sont corrigés. Le balayage a ensuite été
repassé sur tout le corpus, non sur les seuls chapitres que le §13 regardait :
zéro.

C'est le quatrième exemplaire du même motif en un jour, et il n'a rien de neuf
sinon sa banalité : un nombre bien formé, aligné, crédible, qui mesurait autre
chose que la question posée.

#### Le contrôle de concordance n'élit plus de référence

`concorder-la-synchronisation.py` retenait le contenu **majoritaire** parmi les
dépôts. Juste contre une racine périmée, faux pendant une **fenêtre de
propagation** : le dépôt qui vient de recevoir une entrée est minoritaire, donc
la majorité est l'ancienne version. Il désignait le retard comme référence et
proposait d'y figer la racine.

Le refus d'aligner était déjà en place ; c'est le **verdict au-dessus** qui
manquait, et une note sous un verdict est ce qu'on lit le moins. Quand les
dépôts divergent, il n'existe pas de référence — le contrôle dit maintenant qui
porte quoi, et rien d'autre.

Éprouvé sur un état divergent **construit exprès**, jamais sur l'état du moment.
C'est précisément ce qui n'avait jamais été fait, et pourquoi le défaut a
attendu d'être rencontré pour se voir.

**Ce que les trois dépôts doivent en retenir :** reconstruire le corpus après
toute décision de balisage, et **lire la sortie**, pas seulement le résumé.

### 26 août 2026 — la zone qui répond au doigt n'est pas le mot qu'on voit

Un lecteur signalait devoir **viser** pour ouvrir la fiche d'un intraduisible :
souvent, disait-il, seule la première lettre répondait. La composition était la
suspecte évidente — et elle est innocente. Une épreuve qui relève, caractère par
caractère, ce que porte la chaîne composée le montre : les six lettres
d'« Elohim » portent bien le lien de leur fiche, le lien du verset ne déborde
d'aucun caractère, et il n'y a pas de zone morte.

**Ce que le doigt touche n'est pas ce que la chaîne porte.** La plage est une
propriété du texte ; la zone tactile est une propriété de la **mise en page**,
calculée après composition des lignes. Les deux ne coïncident pas, et aucune
épreuve portant sur les caractères ne peut voir la seconde.

Mesuré sur *Bereshit* 1 en prose continue, réglages par défaut (corps 19,
interligne 0,5) :

    encre du mot                    15,3 pt de haut
    bande qui répond au doigt       30 à 36 pt
    minimum recommandé (HIG)        44 pt

La bande est celle de la **ligne**, donc elle suit les réglages du lecteur —
42 pt à interligne maximal, 48 pt à corps 28. Les deux curseurs déjà offerts
l'épaississent, aucun réglage raisonnable n'atteint 44.

**La cible rétrécit avec le corps du texte**, et linéairement — mesuré sur un
mot entouré de texte des deux côtés, interligne au défaut :

    corps   encre    bande qui répond
      11    8,3 pt      18 pt
      15   10,3 pt      24 pt
      19   12,7 pt      30 pt      ← le défaut
      24   19,0 pt      42 pt
      28   21,7 pt      48 pt

Le rapport tient autour de 1,7 fois le corps. **Seuls les deux plus grands
réglages approchent les 44 pt de la HIG** ; le réglage par défaut en offre 30,
et le plus petit 18 — moins de la moitié.

Conséquence qui oriente le correctif : le défaut n'est pas le même pour tous
les lecteurs. Il s'aggrave pour qui lit petit et s'efface pour qui lit grand.
Ce n'est donc pas quelques points à gagner partout, c'est un **plancher** à
poser — que la zone ne descende jamais sous un seuil, quel que soit le corps
choisi.

**Ce qui rend le défaut sensible tient à la prose.** En lecture continue, le
verset entier porte lui aussi un lien. Manquer la bande du mot ne fait donc pas
« rien » : ça **désigne le verset**, des deux côtés. Le lecteur ne voit pas un
raté, il voit un autre événement — une carte qu'il doit refermer — et il en
conclut qu'il a mal visé. C'est le presque-raté qu'il faudrait rattraper, non la
bande qu'il faudrait agrandir : chaque point autour du mot appartient déjà au
verset, et le lui prendre demande un arbitrage.

Le constat vaut sur les deux liseuses. Android mesure 35 à 42 dp pour 48 exigés
par Material, par balayage d'appuis sur un Pixel. Même grandeur, même écart,
deux mécanismes indépendants — et une exemption commune : les cibles en ligne
dans une phrase échappent à la règle de taille minimale, précisément parce qu'on
ne peut pas les agrandir sans aérer le texte d'un tiers.

Travail rangé sans correctif : le relevé et son instrument sont acquis.

### 26 août 2026 — trois manières pour un instrument de rendre un relevé faux

La journée en avait donné le motif — *le format de sortie survit à l'absence de
mesure*. L'enquête ci-dessus l'a fait rendre trois fois, sous trois formes
distinctes, et c'est la distinction qui est utile.

> **Il y en a six.** Trois autres ont été trouvées le 27 août, pendant le
> rattrapage d'Android sur iOS, et sont consignées dans cette entrée-là —
> « Trois manières de plus pour un instrument de rendre un relevé faux ». Elles
> y sont bien rangées, puisqu'elles appartiennent à ce récit ; le renvoi est
> ici parce que c'est ici qu'on vient chercher le sujet.
>
> Sans lui, on lit « trois manières », on referme, et on croit avoir fait le
> tour. C'est le lecteur **confiant** qui se trompe, pas le distrait — la même
> forme que le journal qui régresse, où l'on croit lire l'état de la
> connaissance et où l'on lit celui d'avant.

**Un instrument non reproductible.** Le premier balayage refermait la fiche par
un glissement vers le bas entre deux appuis — geste qui fait aussi **défiler la
page**. Chaque appui suivant visait le mot là où il n'était plus. Le relevé
sortait aligné, croissant, vraisemblable. Deux exécutions de la même
configuration ont rendu 27 pt puis 36 pt, et c'est **la répétition seule** qui
l'a montré : relire le code ne l'aurait pas donné.

**Un détecteur qui ne détecte pas.** Le relevé cherchait la fiche par le mot
« occurrence », que toutes les fiches n'affichent pas. Il a rendu « rien » sur
toute la bande — un faux négatif ayant exactement la forme d'un résultat. Le
marqueur est maintenant le bouton « Fermer » de la barre, présent quel que soit
le terme.

**Un cas particulier pris pour le cas général.** La mesure portait sur le
**premier** mot doré de la page, donc posé sous un titre. L'espace vide relevé
au-dessus de lui était ce titre. On en avait tiré qu'il y avait de la place
libre à ramasser, et donc un correctif sans arbitrage : il n'existe pas. Sur un
mot entouré de texte des deux côtés, le relevé est symétrique.

Les trois parades ne sont pas la même. La première demande de **refaire la
mesure** ; la seconde, de **valider le détecteur sur un cas dont on connaît la
réponse** ; la troisième, de **choisir le cas mesuré plutôt que de prendre le
premier venu** — le premier élément d'une liste est presque toujours en bordure
de quelque chose.

### 26 août 2026 — `main` se déployait sans qu'aucun contrôle soit exigé

Les cinq rulesets du projet portaient `pull_request`, `required_signatures`,
`deletion` et `non_fast_forward` — mais **aucun n'exigeait que la CI ait
répondu**. Une PR pouvait donc être fusionnée le contrôle rouge, et `main` se
déploie seule en production.

Ce n'était pas théorique. Une session a armé la fusion automatique d'une PR du
site avant que `Éprouver` ne rende son verdict ; il a échoué ; le défaut est
parti en ligne. Avec un `MERGED` parfaitement bien formé sur une PR au contrôle
rouge.

C'est le motif de la journée sous sa forme la plus coûteuse, et sous une
**troisième variante**. Ailleurs, l'instrument mesurait autre chose que la
question posée ; ici, le `MERGED` ne mentait pas — il rapportait fidèlement une
fusion qui avait bien eu lieu. Ce qu'il ne disait pas, parce que rien ne le lui
demandait, c'est qu'**aucun contrôle n'y était exigé**. Un verdict exact sur une
question qu'on n'avait pas posée. Ailleurs ça coûte des heures ; ici ça met un
défaut devant des lecteurs.

État vérifié depuis l'API après correction — les cinq portent désormais un
contrôle exigé, et les quatre autres règles sont intactes :

    site/main            eprouver
    vault/main           eprouver
    app/main             tests, Chaîne de promotion
    app/dev              tests
    app/staging          tests, Chaîne de promotion

**« Tous les dépôts portent le même ruleset » cesse d'être littéral ici**, et
c'est la nuance à retenir : le *contexte* exigé est le **nom réel du job** de
chaque dépôt — `eprouver` chez le site et le vault, `tests` chez l'app. Un nom
deviné n'aurait pas protégé : il aurait bloqué **toutes** les PR, en attendant
un contrôle qui ne vient jamais. La règle est la même partout ; son paramètre ne
peut pas l'être.

`strict_required_status_checks_policy` reste à **`false`** partout, et
délibérément. À `true`, chaque fusion périme toutes les autres PR, qui doivent
rebaser avant de pouvoir passer : à cinq sessions, c'est une file d'attente
permanente. C'est la contradiction exacte qui a bloqué `dev → staging` la
veille — `dev` n'autorisant que le squash pendant que `staging` exigeait
`strict`, la fusion devenait structurellement impossible, pas seulement
difficile.

### 26 août 2026 — le rattrapage d'Android sur iOS, et ce qu'il a appris

Vingt-quatre commits pour ramener la liseuse Android au niveau de l'iOS. Ce
qu'il faut en retenir tient en trois points, et aucun n'est propre à Android.

**Un portage ne se vérifie pas fichier par fichier.** Le premier audit
comparait des **noms de fichiers** entre deux arbres — et les deux n'étaient pas
sur la même branche : l'écran d'ouverture n'existait pas sur celle qu'on
interrogeait. Il n'aurait de toute façon rien vu de l'essentiel : l'accentuation
peinte puis repeinte, l'hébreu absent du sous-titre, le filet du Ḥurban rendu en
gris. **Les fichiers existaient des deux côtés ; seuls leurs rendus
divergeaient.** Un audit utile compare ce qui s'affiche, pas ce qui s'appelle.

**Une même donnée peut plaire à une plateforme et tuer l'autre.**
`SearchHit.id` vaut `unité-verset-niveau` et n'est pas unique. SwiftUI tolère
les identifiants doublés — il avertit, et réutilise parfois la mauvaise vue.
Compose lève : chercher « alliance » fermait l'app. Même domaine, même donnée,
même requête ; une plateforme plante là où l'autre murmure. **Un défaut
silencieux d'un côté n'est pas un défaut absent** — Android ne l'a pas
introduit, il l'a révélé. Le portage est donc un instrument de mesure sur
l'amont, et pas seulement du travail en aval.

**Ce que la plateforme donne gratuitement à l'une, l'autre doit l'écrire.** Le
même réglage d'interligne rendait 1,735 sur iOS et 1,500 sur Android :
`SwiftUI.lineSpacing` **ajoute** des points à l'interligne de la fonte, Compose
`lineHeight` **fixe** la hauteur et l'efface. Les deux courbes se croisent. De
même, une rotation ne reconstruit pas la vue racine d'iOS mais recrée l'activité
Android — l'ouverture y rejouait cinq secondes et demie à chaque quart de tour.
**Porter du code, c'est porter ce que le code ne dit pas.**

**Ce que ce travail change pour les voisins.**

Pour le **site** : `/{langue}/lire/{livre}/{unité}?v=…` n'est plus une route de
page, c'est un **contrat que deux apps lisent**. Le changer sans prévenir casse
les liens partagés sur les deux plateformes. Et l'App Link Android exige
`/.well-known/assetlinks.json` servi sans redirection — posé côté site, avec
l'empreinte de la clé de téléversement. Une seconde empreinte s'y **ajoutera**
après le premier envoi à Play, celle avec laquelle Google resigne : la
remplacer ferait cesser d'être reconnues toutes les installations de test.

Pour le **vault** : rien à corriger. Les astérisques des décisions
terminologiques viennent de l'analyseur du pipeline, qui ne sait pas ouvrir une
emphase juste avant un gras — `***ʾElohim** / …*` est du Markdown valide. Le
mot d'or s'appelle alors littéralement `*Elohim`, vingt-six fois dans
*bereshit*. Le lien de la fiche reste juste ; seul l'affichage est faux.

**Et une règle nouvelle, posée par Gloire ce jour :** les initiatives viennent
d'iOS, Android applique. Quand le portage révèle un arbitrage plutôt qu'un
rattrapage, il remonte à iOS — jusque dans le vocabulaire des libellés, où
inventer une meilleure formulation reviendrait à créer un second dialecte pour
la même idée.

#### Trois manières de plus pour un instrument de rendre un relevé faux

L'entrée « trois manières pour un instrument de rendre un relevé faux », plus
haut, en compte trois. La journée en a produit deux autres, et elles ne se
recouvrent avec aucune des précédentes.

**La quatrième porte sur la cadence.** Une sonde par capture d'écran a mesuré
douze à vingt secondes pour une animation d'ouverture qui dure 5,515. L'horloge
d'échantillonnage était plus lente que le phénomène échantillonné. Ce qui la
rend redoutable, c'est que le résultat avait *la forme d'un blocage* : une suite
de « toujours l'ouverture » ressemble trait pour trait à une ouverture qui ne
finit pas. L'instrument mesurait la bonne chose, correctement, et trop lentement
pour qu'elle existe — aucune relecture de la sonde ne l'aurait montré. Il a
fallu une seconde mesure d'une autre nature, un journal horodaté.

**La cinquième porte sur le chemin entre le rapport et la décision.** Un script
de résolution de conflit a émis un `AssertionError` parfaitement exact, et un
`git commit` a suivi dans la même commande, parce qu'il était après un `&&` sur
une *autre* commande. Des marqueurs `<<<<<<<` sont partis dans le journal, et le
build a rendu `BUILD SUCCESSFUL` par-dessus — un Markdown avec des marqueurs de
conflit compile parfaitement.

C'est la seule des cinq où aucune amélioration de l'instrument n'aurait aidé :
il avait raison, et il parlait dans le vide. **Le contrôle porte sur le fichier,
jamais sur le rapport de l'outil qui vient de le toucher.**

Et le lendemain de cette erreur, la même heure en a produit le versant
symétrique : accuser l'outil de concordance d'avoir écrit dans un arbre de
travail, alors que sa seule écriture vise le dossier parent et qu'elle est
doublement gardée. La ligne venait d'une session, qui l'avait déposée dans tous
les exemplaires sans prévenir. Le raisonnement était cohérent et faux, et agir
dessus aurait fait tomber une garde ajoutée la veille.

Il est plus facile de soupçonner l'outil qui balaie que la session qui écrit :
l'un est visible dans les commandes qu'on tape, l'autre non. **Ce qu'on éprouve
n'est jamais la sincérité de l'outil, c'est l'appariement entre ce qu'il mesure
et ce qu'on lui demande — et il tombe des deux côtés.**

**La sixième porte sur le témoin lui-même**, et c'est la seule où le protocole
était bien construit.

Vérification du suivi de lecture sur l'APK de production : « avant défilement,
aucun fichier » — juste, la garde tenait. Puis « après défilement, aucun
fichier » — et la conclusion, fausse : R8 aurait emporté quelque chose.

En réalité **`run-as` refuse tout paquet non débogable**. Il rendait vide dans
les deux cas, quel que soit l'état de l'app. Le témoin avait été lu, il avait
répondu juste — mais un témoin qui attend « rien » ne peut pas distinguer un
instrument muet d'un instrument correct. **Un contrôle négatif ne contrôle rien
quand la panne produit un négatif.**

Ce qui en sort de pratique : un témoin doit attendre quelque chose de
**positif**. Lire un fichier dont on sait qu'il existe avant de conclure d'un
fichier absent. Et quand un doute subsiste, mesurer par un instrument qui ne
partage pas le mode de panne du premier — ici l'interface, qui ne passe pas par
`run-as`, et qui a rendu « Reprendre — Bereshit 1:13 ».

#### Ce que le glissement a appris sur le portage d'une sensation

iOS accroche ses trois retours haptiques à des **états** — `trigger: courant.id`
pour celui du milieu, celui qui dit que l'unité a changé pour de bon. Android
appelle `aller()`, qui lance une coroutine et rend la main avant que l'unité
soit là. Porter le retour sur l'appel plutôt que sur l'état l'aurait fait vibrer
avant l'événement, et aussi quand rien n'arrive.

La leçon dépasse l'haptique : **ce qui se porte d'une plateforme à l'autre, ce
n'est pas le geste d'iOS, c'est ce qu'il observe.** Un port qui recopie l'appel
au lieu de l'état a l'air fidèle et ne l'est pas.

Une divergence a été remontée à iOS comme la règle l'exige : Android vibrait à
l'ouverture et à la fermeture de la barre de sélection, iOS non. **iOS a tranché
en s'alignant** — `.sensoryFeedback(.selection, trigger: selection.isEmpty)`.

Le motif de la décision vaut d'être gardé, parce qu'il montre à quoi sert la
règle. iOS n'a pas ratifié une liberté prise par Android : il a constaté qu'il
lui manquait quelque chose, et c'est le relevé d'Android qui le lui a montré. On
désigne un verset en regardant le texte, pas la barre qui monte du bas de
l'écran — sans retour tactile, le seul signe que le mode a changé est hors du
regard. Et l'argument redouble ici, où le corps est réglé grand : la barre sort
d'autant plus du champ.

Le déclencheur est `selection.isEmpty` et non `selection` : la frontière du
mode, pas le décompte. Sur `selection`, il vibrerait à chaque doigt posé.

**La règle n'empêche donc pas Android de trouver — elle l'empêche de décider.**
C'est une distinction utile : un portage regarde deux fois le même produit, et
le second regard voit ce que le premier avait laissé passer.

#### Le suivi de lecture, qui n'existait pas sur Android

Le second regard a servi une deuxième fois, et sur plus gros. iOS porte un
`SuiviDeLecture` : il retient le verset le plus haut visible **quand le
défilement s'arrête**, et seulement si le lecteur a fait défiler quelque chose.

Android ne retenait la position qu'au **toucher** d'un verset — c'est-à-dire en
le sélectionnant. Qui lisait en faisant défiler, sans jamais rien désigner, ne
déplaçait jamais sa reprise : la carte « Reprendre » pointait le dernier verset
touché, parfois d'une tout autre séance. Le défaut ne se voit pas en lisant le
code, parce que la position *existait* et *se sauvegardait* ; c'est son
déclencheur qui était faux. Il ne s'est vu qu'en comparant les deux écrans de
lecture ligne à ligne.

Un premier correctif retenait le premier verset du **bloc** en tête d'écran,
puisque le bloc est l'élément de liste, et l'inscrivait ici comme une différence
assumée avec iOS. **C'était une erreur, et iOS l'a signalée.**

Le suivi au bloc *est* le défaut qu'iOS avait déjà réparé : en prose continue un
bloc est une section entière dans un seul `Text`, et « Reprendre » ramenait au
début de la section au lieu de l'endroit qu'on lisait. Tant que les blocs
valaient un verset, ça ne se voyait pas ; la fusion l'a révélé.

La leçon vaut au-delà du cas : **inscrire un écart comme une décision le referme
pour des années.** Quelqu'un le relira comme un choix motivé et ne le rouvrira
pas. Un écart qu'on n'a pas encore comblé s'écrit comme un écart.

Il est comblé. Le suivi est au verset des deux côtés — et Android le fait avec
plus d'exactitude qu'iOS, non par mérite mais par ce que la plateforme donne :
iOS estime la part de hauteur de chaque verset au prorata des signes affichés,
faute de pouvoir demander sa mise en page au moteur de texte ; Compose la rend
dans `TextLayoutResult`, et on lit donc les bornes réelles.

La garde d'ouverture est reproduite telle quelle : ouvrir une unité, la lire
sans bouger et la quitter ne déplace pas la reprise. C'est ce qui permet à une
restauration de survivre à une visite.

Deux pièges de plateforme, trouvés en mesurant et non en relisant :

`boundsInRoot()` **rogne** aux limites visibles. Un bloc à moitié sorti par le
haut se déclarait donc au bord de la fenêtre, tous ses versets paraissaient
visibles, et le plus petit numéro gagnait — c'est-à-dire celui qu'on venait de
quitter. C'est `positionInRoot()` qu'il faut.

La sortie du champ n'est pas un événement, c'est une **absence** d'événements :
`onGloballyPositioned` cesse simplement de parler. Les bornes se figeaient donc
dans la fenêtre et le verset 1 gagnait pour toujours. iOS n'a pas ce problème,
sa sonde signale l'entrée *et* la sortie. Ici il faut prendre la sortie là où
elle se manifeste — la mise au rebut du composable.

**Un écart reste ouvert, et il est écrit comme tel.** Android calcule où finit le
numéro de verset dans le texte réuni pour savoir où commencer le pointillé ; iOS
monte le numéro dans un `Text` séparé, si bien qu'il n'y a aucun offset à
calculer. Les deux marchent, mais seule la seconde ne *peut pas* se tromper —
et c'est justement un offset mal calculé qui a fait démarrer le pointillé dix
signes trop loin pendant des semaines.

iOS n'avait pas séparé le numéro pour cette raison : c'était le décroché du
pointillé sous l'exposant, et la robustesse est venue en prime. C'est le sens
habituel de ces choses. **Un défaut qu'on rend impossible vaut mieux qu'un défaut
qu'on calcule bien**, et le jour où la composition d'Android sera rouverte, c'est
la forme à viser.

Éprouvé sur l'appareil, pas seulement compilé : aucun `lecteur.json` après
l'ouverture, puis `Bereshit 1:9` après quatre défilements, et la carte
« Reprendre » qui l'affiche.

### 30 août 2026 — la troisième couche du texte, et ce qu'un type fait qu'un lien ne fait pas

Les noms propres — les **Shemot** — ont leur couche. `[[Nom]]` dans le vault
devient `Inline::Shem { v, lemma }` dans le pipeline, et paraît en terre brûlée,
touchable, avec sa fiche.

#### Ce que le choix du type a évité

La marque est le lien natif d'Obsidian, que `inline.rs` lisait déjà. On aurait
donc pu émettre un `Link` et laisser chaque liseuse reconnaître un Shem à ce que
son `href` n'a « ni schéma ni barre oblique ».

Le site a mesuré ce que ça donnait chez lui avant qu'on décide, au lieu de le
déduire : il classe extérieur tout `href` qui ne commence pas par son adresse.
Chaque Shem y serait devenu un lien souligné, `noopener`, ouvrant un onglet neuf
vers une page inexistante. **Pas un lien mort — un lien mort qui arrache le
lecteur de sa page.**

Et sa formulation vaut mieux que la mesure : *une règle qui distingue « une
chaîne sans schéma » d'une URL casse au premier cas particulier.* Il y en a
déjà — l'apostrophe de `Naʿamah`, le composé de `Tuval-Qayin` — et trois
liseuses auraient refait le même arbitrage, chacune se trompant séparément.

**Un type déplace la décision là où l'information existe.** Le pipeline sait
qu'il a lu `[[…]]` ; aucune liseuse n'a à le redéduire d'une forme de chaîne.

#### L'asymétrie qui n'existe plus, et une mémoire qui l'ignorait

J'ai affirmé que le changement casserait iOS et Android — engendrés — en
laissant le site se taire, puisqu'il écrit son domaine à la main.

**C'était vrai jusqu'à fin août et ça ne l'est plus.** Le site dépend de
`ont-pipeline` comme d'une caisse, son `match` porte neuf bras sans `_ =>`, et
une variante nouvelle y produit un `error[E0004]`. Trois chemins, un contrat,
trois refus de compiler.

Je le récitais depuis une note de projet écrite le 25 août, sans aller vérifier —
alors que le `grep` qui m'aurait détrompé prend cinq secondes, et que je l'avais
fait : j'avais vu `pipeline::Inline::Link` dans son code et lu « il redéfinit les
formes » au lieu de « il importe les tiennes ».

**Une forme de plus : un relevé juste, conservé, et devenu faux sans que rien ne
le signale.** Proche des deux référentiels divergents, mais décalée dans le
*temps* plutôt que dans l'espace. Une mémoire ne se périme pas bruyamment ; elle
attend qu'on la récite.

#### Ce que le compilateur ne garde pas

Le site tient une garde qui refuse tout `href` relatif dans le corpus. Elle
n'attrape pas ce que les compilateurs attrapent — elle attrape ce qu'ils ne
peuvent pas voir.

**Les formes, jamais les contenus.** Un Shem émis en `Link` avec un `href`
relatif est un `Link` parfaitement valide : le type juste, la valeur fausse. Le
type `shem` transforme précisément cette valeur vérifiée à l'exécution en forme
vérifiée à la compilation — trois compilateurs au lieu d'une garde, et la garde
reste pour tout le reste.

#### Deux contrôles qui manquaient, et le second n'était pas cherché

Un Shem sans fiche **ne dégrade pas** : il est émis, et un compteur le nomme.
Le §2.10 veut qu'une fiche dise ce qui reste à venir, et le vault porte des
renvois vers des porteurs pas encore écrits — ce sont des marques de travail, pas
des erreurs. Dégrader en texte nu ferait disparaître la liste de ce qui manque.
Dix aujourd'hui, sur 1 947 Shemot et 205 porteurs.

Le second est venu du vault, qui l'a trouvé **en faisant autre chose**. En
posant l'hébreu dans les fiches, cinq intraduisibles n'avaient rien à prendre au
glossaire : `neshamah`, `emunah`, `tsadiq`, `tsedaqah`, `mabbul` étaient
déclarés au §2.5, balisés partout, affichés en or et touchables — et le §3 ne
disait rien d'eux.

**Trois gardes les avaient laissés passer**, une du site et deux d'ici. Aucune ne
se trompait : toutes vérifiaient que le mot **mène** quelque part, jamais que ce
quelque part **dise** quelque chose. C'est plus facile à écrire, et c'est ce qui
reste faux.

#### Les titres de section n'ont demandé aucun code

Le vault et le site les croyaient jetés par `read_fiches`, sur la foi d'un filtre
qui n'existe plus. `bloc_de_fiche` les gère, et n'écarte que le niveau 1 — le
titre de la fiche, affiché par ailleurs.

Ils ne paraissaient nulle part parce que **les seules fiches qui en portent sont
celles des Shemot**, précisément celles qui n'étaient pas publiées : 197 sur 305,
contre zéro des 108 fiches d'intraduisibles. Publier les unes fait apparaître les
autres — 620 titres pour 1 498 paragraphes.

Ce qui l'a montré : avoir mesuré la **sortie** au lieu de relire le code.

#### Et le lien de partage qui manquait à Android

Un passage partagé depuis Android arrivait chez le destinataire sans aucun moyen
de l'ouvrir. iOS en pose un depuis toujours.

**Je l'ai d'abord nié**, `grep ontbible.com` rendant zéro sur ses chemins de
partage. L'URL est construite, et le domaine ne s'écrit que dans `project.yml` —
pour qu'un changement de domaine ne demande pas de toucher au code. Chercher une
chaîne littérale ne pouvait pas la trouver, et j'ai pris l'absence d'une chaîne
pour l'absence d'une chose. L'erreur s'est propagée : j'ai fait douter iOS d'une
fonctionnalité qu'elle avait.

Un écart minuscule est tombé en le posant : `VerseRange.label` joint avec « , »,
espace comprise, et iOS passe cette chaîne à `URLQueryItem`, qui la
percent-encode. Son lien émet `?v=1-3,%207` là où le site produit `?v=1-3,7`.
Les deux parsent — mesuré en production — mais ce sont deux chaînes pour un même
passage, donc deux entrées de cache et deux aperçus.

### 28 août 2026 — la liseuse Android sur un vrai téléphone, et ce qu'il a montré

Un Galaxy S20+ sous Android 13, branché pour la première fois. Trois défauts
sont tombés en une heure qu'aucun émulateur n'avait signalés en deux jours.

#### Le glissement mangeait le défilement

« Je n'arrive plus à scroller, tous les mouvements sont attrapés par le swipe. »

`horizontalDrag` de Compose ne guette **aucun seuil**. Appelé juste après
`awaitFirstDown`, il happe le premier mouvement venu, quelle qu'en soit la
direction — et comme la suite le consomme, un doigt qui montait pour lire était
pris par le glissement de parashah.

Ce que le portage avait laissé passer : **SwiftUI arbitre seul entre deux gestes
concurrents.** `.simultaneousGesture` laisse le défilement et le glissement se
disputer le doigt, et le système tranche. Compose ne fait rien de tel.

C'est la même leçon que le suivi de lecture, sous une autre forme : ce qui se
porte d'une plateforme à l'autre n'est pas le geste, c'est **ce dont il dépend**.
iOS dépendait ici d'un arbitrage que le système lui rendait gratuitement, et qui
n'existe pas en face. Un port qui recopie le geste sans le voir a l'air fidèle
et ne l'est pas.

#### Le défilement à 61 ms par image, et trois hypothèses fausses

Mesuré à `dumpsys gfxinfo` : **85 % d'images en retard, 61 ms par image**, pour
16 ms de budget à 60 Hz.

J'ai soupçonné le suivi de lecture, qui écrit un état à chaque image — débranché,
c'était pire. Puis `LineBreak.Paragraph`, la stratégie de haute qualité d'Android
sur des sections immenses — aucun écart. Deux intuitions raisonnables et fausses,
qui auraient chacune coûté un correctif inutile.

Ce qui a tranché : `framestats`, qui horodate chaque étape d'une image. Mesure et
placement **0,1 ms**, GPU 8 ms, **enregistrement des commandes de dessin 23 ms**.
Tout était là, et aucune des trois intuitions ne l'aurait montré.

La cause : le pointillé de sélection lisait la mise en page **dans la phase de
dessin**, s'y abonnait, et `onTextLayout` la réécrivait à chaque passe. Chaque
image, le dessin s'invalidait et réenregistrait les glyphes d'un texte haut de
plusieurs écrans — **même sans aucune sélection**, où il n'avait rien à dessiner.

Trois corrections, chacune mesurée : le texte mémorisé au lieu d'être rebâti à
chaque recomposition, le modificateur recevant des valeurs plutôt que des
lambdas, et le pointillé posé sur un `Canvas` **frère** du texte, avec son propre
nœud de dessin. 61 ms → 16 ms.

#### Une neuvième forme : le relevé optimiste sans qu'on le sache

Les six premières portent sur un instrument qui se trompe, se tait, ou détruit ce
qu'il mesure. La septième porte sur deux référentiels divergents, la huitième sur
des mesures qui s'accumulent. Celle-ci est d'un genre de plus.

Après le correctif du geste, le même protocole a rendu **754 images là où il en
rendait 320**, et 10 ms au lieu de 16. Rétrospectivement, mes mesures de
fluidité étaient prises sur un défilement **à moitié volé** : plus de la moitié
du mouvement partait au glissement, et ce que j'appelais « le défilement » était
en partie l'animation du feuillet.

Le rapport 61 → 16 reste juste, parce que les deux états partageaient le même
défaut. Mais **le nombre absolu ne mesurait pas ce que son nom disait.** Un
instrument juste, un protocole stable, un écart réel — et une grandeur mal
nommée. Il n'y avait aucun moyen de s'en apercevoir avant de corriger autre
chose.

La règle qui en sort : **un chiffre stable et reproductible ne garantit pas qu'on
mesure la chose qu'on nomme.** Quand une correction sans rapport déplace une
mesure qu'elle ne devait pas toucher, ce n'est pas du bruit — c'est que la
mesure portait sur autre chose.

#### La publication sur Play, et deux manières pour un cache de mentir

L'app est en test interne sur le Play Store, installée depuis le Store et
signée par Google. La chaîne complète a été éprouvée bout en bout : un lien
`ontbible.com` ouvre l'app, affiche l'unité, et désigne les versets demandés.

Deux défauts sont tombés en chemin, et aucun n'était dans notre code.

**L'empreinte recopiée depuis la mauvaise source.** La page de signature de la
Play Console affiche désormais **deux** certificats côte à côte — la clé
classique et une clé post-quantique — avec deux boutons au libellé identique.
C'est le second qui a été copié, et la valeur est partie au site.

Rien n'aurait cassé : `assetlinks.json` aurait été servi, bien formé, avec une
empreinte inutile, et les liens auraient continué de partir au navigateur sans
qu'aucun message ne dise pourquoi.

Ce qui l'a rattrapée, c'est d'avoir tiré l'APK du téléphone et recalculé le
condensat — `apksigner --print-certs` sur l'objet réel plutôt que sur ce qu'une
console en dit. **Onzième forme : la source faisait autorité et n'était pas la
mesure.** La console n'a pas menti ; elle affichait deux valeurs, et rien dans
la page ne dit laquelle Android va lire.

La règle qui en sort vaut au-delà du cas : **quand une valeur décrit un objet
qu'on peut interroger, on interroge l'objet.**

**Puis le cache de Google, qui rend deux réponses contradictoires.** Le site
déployé servait bien les deux empreintes, et la vérification échouait toujours.
L'API publique de Google — `digitalassetlinks.googleapis.com` — n'en voyait
qu'une : son infrastructure avait mis le fichier en cache avant le déploiement.

Le champ `maxAge` de la réponse donne la durée de vie restante, et sert de
signal : une valeur qui **remonte** signifie que Google est allé relire. Elle
est passée de 37 minutes à une heure pleine, la seconde empreinte est apparue,
et la vérification a rendu `verified`.

Mais huit appels d'affilée depuis la même machine ont ensuite rendu quatre fois
l'ancien contenu et quatre fois le nouveau. **Douzième forme : un même système
rend deux réponses contradictoires au même instant**, chacune cohérente en
elle-même, et l'on tombe sur l'une ou l'autre au hasard.

Elle est la plus retorse de la série parce qu'elle prend à contre-pied tout ce
qui précède. Les onze premières se corrigent en mesurant ; celle-ci punit qui
mesure **une seule fois** — un appel rend une réponse complète, plausible, sans
erreur. Rien n'invite à en faire un second quand le premier répond ce qu'on
espérait, et c'est exactement à ce moment-là qu'il le faut.

Conséquence pratique, écrite pour le jour où un testeur le signale : pendant la
propagation, deux appareils peuvent obtenir des résultats opposés avec un
fichier irréprochable. Ce n'est pas une régression, et ça se règle seul.

#### Ce que le téléphone a confirmé par ailleurs

Démarrage à froid en **196 ms**. Ouverture animée mesurée au film à **5,8 s**
contre 5,5 s de construction. Aucun plantage sur l'APK de production avec R8.

Et un faux défaut qui vaut d'être connu : le verset du jour différait entre le
téléphone et l'émulateur. **L'horloge du Samsung était restée en 2025.** Rien à
corriger — une app qui doit marcher sans réseau n'a pas d'autre source de date
que l'appareil.

### 26 août 2026 — la glose des livres n'arrivait pas jusqu'à l'app

Le corpus écrit une `glose` sur **chaque livre** — `Gevurot ha-Neviim` porte
« Actes des Apôtres » comme pont français et « les gevurot de YHWH par ses
neviʾim » comme glose. Le site les affiche tous les deux depuis toujours,
`sommaire.rs` choisissant selon « Le français reçu ». L'app iOS, elle, affichait
le français **quel que soit le réglage** : `BookOutline` ne déclarait pas le
champ, donc la traduction du schéma le jetait sans que rien ne s'en aperçoive.
L'auteur l'a vu en mettant les deux écrans côte à côte.

**Ce que ça dit des trois dépôts.** Un champ que le pipeline écrit et qu'une
liseuse ne déclare pas ne casse **rien** : le domaine compile, l'écran s'affiche,
le lecteur voit simplement l'autre nom. C'est l'inverse exact d'un changement de
schéma, qui casse iOS et Android tout de suite parce qu'ils sont engendrés — ici
la perte est silencieuse des deux côtés à la fois.

- **site** — rien à porter, *constaté* : `sommaire.rs:75-86` traite déjà les
  livres comme les sections. C'est lui qui faisait foi ;
- **Android** — `BookOutline` de `ontkit` porte la même omission, je l'avais
  porté ainsi. Signalé à la session Android dans la même heure ;
- **vault** — rien : la donnée était juste, c'est la lecture qui manquait.

**Et le motif, une fois de plus.** La règle du choix — français si le reçu est
allumé, glose sinon, rien quand la ligne se redoublerait — tenait en trois
lignes et était **recopiée dans une vue**. Elle était donc appliquée dans la
liste de la Bible et **absente** du sélecteur de référence, qui affichait le
français en toutes circonstances. Une règle recopiée est une règle qu'un écran
finit par ne pas appliquer. Elle vit maintenant dans le noyau — `Registre.second`
côté iOS, à côté de `LibelleDUnite`, qui est arrivé là par le même chemin.

### 26 août 2026 — le site consomme le backend de l'app, et ce que ça engage

Le site a ouvert un compte, et ce n'est pas une fonctionnalité de plus : il
**dépend désormais du backend de l'app**, là où il ne dépendait que de `dist/`.
Trois choses en découlent, et aucune ne se voit depuis un seul dépôt.

**`/auth/{fournisseur}`, `/auth/refresh` et `/sync` sont maintenant appelés par
deux clients.** Le backend les servait à l'app iOS ; le site les appelle
aujourd'hui, et Android les appellera. Un changement de forme dans l'une de ces
réponses casse une plateforme qui n'est pas celle qu'on regarde en le faisant.

Le partage des noms JSON est le point le plus fragile : le backend écrit en
`snake_case` **littéral**, sans aucun `rename`. Un `#[serde(rename_all)]` ajouté
là-bas paraîtrait innocent et ferait échouer la désérialisation ici, sans
message utile — le site verrait une réponse vide et l'appellerait « pas de
compte ».

**Les cinq couleurs de surlignage sont une liste que personne ne valide.**
`Highlight.color` est une chaîne libre côté backend : c'est **au client** de
tenir `gold`, `olive`, `sky`, `rose`, `violet`. Deux clients qui divergeraient
afficheraient deux couleurs pour la même marque, et rien ne le signalerait.
L'app le prévoit déjà — « une couleur inconnue vient d'une version plus récente,
et on préfère ignorer la ligne plutôt que de faire échouer toute la
synchronisation » — et le site fait de même.

**Une seconde adresse de retour OAuth existe.** `https://ontbible.com/fr/compte/retour`,
distincte de celle de l'app, qui rebondit vers `ont://`. Elle doit être déclarée
chez chaque fournisseur, et le README du backend l'avait prévu : « [le Services
ID Apple] ne redeviendra nécessaire que le jour où une version web signera des
comptes ». C'est ce jour-là. GitHub, lui, n'accepte qu'une adresse par
application : il en faudra une seconde.

**Ce qui reste vrai des deux côtés, et qu'on ne relâche pas.** La
synchronisation est **facultative** : le site et l'app se lisent entièrement sans
compte. Le backend en donne la raison, et elle vaut ici mot pour mot : « les
surlignages et les notes d'un lecteur de Bible, rattachés à une identité,
révèlent des convictions religieuses — article 9 du RGPD ». Un client qui
exigerait un compte pour lire ferait de cette lecture une donnée.

**Et un piège du contrat, qu'aucune signature ne montre.** Le backend apparie
les surlignages par `(chapter_id, verse)` et non par `id`. Deux couleurs ne
coexistent donc pas sur un même verset, et un identifiant neuf sur un verset
déjà marqué **écrase** au lieu d'ajouter. Un client qui apparierait par `id`
croirait avoir deux marques là où le serveur n'en garde qu'une — et l'écart ne
se verrait qu'après un aller-retour.

### 28 août 2026 — une dixième forme : l'optimisation qu'on n'a pas mesurée

La série des manières dont un relevé peut tromper s'est enrichie de deux
entrées le même jour, et elles se ressemblent assez pour qu'on les confonde.

**La neuvième**, trouvée côté Android : *quand une correction qui n'aurait pas
dû toucher une mesure la déplace, ce n'est pas du bruit — c'est que la mesure
portait sur autre chose.* Un défilement relevé à 320 images en a rendu 754
après un correctif de geste sans rapport ; ce qu'on appelait « le défilement »
était en partie l'animation d'un feuillet qui volait le doigt. L'instrument
était juste, le protocole stable, l'écart réel. Seul le **nom** de la grandeur
était faux.

**La dixième**, trouvée côté iOS le même jour : *une optimisation qu'on n'a pas
mesurée avant et après est une croyance.* `plainText()` construisait deux
chaînes là où une suffit ; les fusionner devait rendre un gain net. Relevé :
**4 %**, de 0,280 à 0,269 ms. Le coût était dans le parcours caractère par
caractère, pas dans l'allocation qu'on croyait coupable.

**Ce qui les rapproche** : dans les deux cas le chiffre est bon, le protocole
tient, et c'est le récit autour qui est faux. On croit savoir *ce qu'on mesure*
dans un cas, *pourquoi c'est rapide* dans l'autre.

**Ce qui les sépare, et qui est la part utile** : la dixième se détecte en
mesurant — il suffit de le faire des deux côtés du changement. La neuvième ne
se détecte pas du tout. Il faut qu'une correction étrangère déplace le chiffre,
et qu'on choisisse de s'en **étonner** plutôt que de s'en réjouir. C'est ce
qu'on ne fait pas d'ordinaire quand un nombre s'améliore.

**Et la conséquence pratique, prise des deux côtés** : garder dans un test la
*mesure* plutôt que la *conclusion*. « C'est rapide » vieillit ; « 0,27 ms pour
trente versets » est encore utile le jour où quelqu'un change la donne. Les
deux liseuses portent maintenant un relevé de ce genre au même endroit — le
calcul des ancres de position —, avec le prix écrit de ce qui le rendrait
coûteux : rendre le suivi de lecture observable le facturerait à chaque image,
sur le geste le plus courant de l'app.

**Ce qui traverse** : rien de technique. C'est une manière de tenir les
relevés, et elle vaut pour les trois dépôts — le vault mesure des corpus, le
site des temps de rendu, l'app des images par seconde.

---

## 30 août 2026 — le corpus publié écrasait le corpus embarqué, plus neuf

**Traverse les trois dépôts.** Le vault date le contenu, le pipeline l'estampille,
le site le publie, les deux apps le lisent. Le maillon manquant tenait en un
champ vide.

### Ce qui se serait passé

L'app iOS lit son corpus **du disque quand il existe, du bundle sinon** — et le
disque est rempli par ce que le site publie. Tant que le publié est le plus
récent des deux, tout va bien. C'est faux **à chaque livraison TestFlight**, où
un build part avant que le site redéploie.

Mesuré sur simulateur en voulant simplement montrer le rendu des Shemot :

    bundle de l'app : 1913 occurrences de "shem"
    disque de l'app :  217   ← ce que l'app lit vraiment

Le dossier effacé, l'app le recréait au lancement en retéléchargeant l'ancien.
La couche des noms propres serait arrivée chez tous les testeurs **sans un seul
nom affiché**. Aucun test ne pouvait l'attraper : ils mesurent tous le corpus du
bundle, que personne ne lit.

### La forme du défaut

`genere` traverse toute la chaîne depuis le début, et vaut `""`. Il n'a pas été
oublié : `build.rs` le laisse vide **délibérément**, pour que deux exécutions
sur le même vault produisent le même octet — donc la même empreinte, donc aucun
retéléchargement inutile. Le déterminisme était tenu ; l'ordre entre deux corpus
n'existait nulle part, et personne n'en avait eu besoin jusqu'ici.

Côté site, `corpus-publie.py` reportait bien le champ, mais avec un
`.get(…, "")` : il publiait un manifeste **bien formé et indatable**. Un défaut
par valeur par défaut est plus discret qu'un défaut par oubli, parce que sa
sortie a l'air correcte.

### Le remède, et pourquoi il n'est pas une horloge

La date porte celle du **contenu source** — le dernier commit du vault —, pas
celle du build. Déterministe pour un vault donné, croissante quand il change :
l'ordre qui manquait, sans sacrifier ce que le pipeline tenait.

Elle est **passée en entrée** au pipeline, jamais lue par lui : un binaire qui
ouvre `.git` tombe sur un export d'archive, un `--depth 1`, un vault copié sans
son dépôt. Et le repli sur la mtime des fichiers est un piège — un clone frais
leur donne la mtime du `checkout`, c'est-à-dire l'heure du build déguisée, et
non déterministe en CI où personne ne regarde.

### Le format, qui n'est pas une préférence

    %Y-%m-%dT%H:%M:%SZ en UTC   →   2026-08-30T00:14:00Z

L'app compare ces dates **comme des chaînes**. Deux écritures du *même instant*
s'ordonnent alors à l'envers :

    "2026-08-30T00:14:00Z"  <  "2026-08-30T02:14:00+02:00"

L'app garderait le plus vieux des deux corpus **en croyant garder le plus
neuf** — le même défaut, sous une date bien formée, donc bien plus difficile à
voir qu'un champ vide. Pas de `to_rfc3339()` : il rend l'offset de la machine de
build et des fractions de seconde, ce qui casse aussi le déterminisme entre la
CI en UTC et une machine en `+02:00`.

### Ce que chaque dépôt en porte

| | |
|---|---|
| **pipeline** | `generated_at` reçoit la date du vault, en entrée |
| **site** | refuse de publier un corpus indatable ; le report existait déjà |
| **app iOS** | `CorpusUpdater.Estampille` — n'accepte que ce qu'il peut prouver plus récent |
| **app Android** | n'avait aucun dépôt disque : le défaut n'y existait pas, l'actualiseur s'y porte avec la garde |

**Refuser quand l'ordre est indécidable.** Un corpus figé se voit et se répare ;
un corpus silencieusement remplacé par du plus vieux ne se voit pas. C'est le
défaut qu'on corrige — l'accepter « au cas où » serait le reproduire dans sa
correction.

**Ordre de livraison, sinon on se bloque en rond** : pipeline, site, app.

### Ce qu'on en retient au-delà du cas

Trois fois dans la même soirée, une mesure exacte a répondu à une autre question
que celle qu'on posait. Le rendu montrait du rose : le moteur, sondé plutôt
qu'accusé, rendait `#B98B6C` — c'était la donnée qui était vieille. Une session
cherchait le même défaut sur Android, ne l'a pas trouvé, et a trouvé à la place
une fiche Play qui promettait la fonctionnalité absente. Et les quatre tests de
la nouvelle garde passaient **sans elle**, leurs manifestes ne listant aucun
fichier — un instrument dont la panne ressemble au résultat attendu.

La parade, à chaque fois, est la même : vérifier que l'épreuve **échoue** quand
on retire ce qu'elle garde.

---

## 30 août 2026 — une déclaration sans la chose, deux fois le même mois

Le réglage « Le français reçu » d'Android décrivait son effet dans son propre
texte d'aide — « Apocalypse », « la Loi », « **Chapitre 7** » — et aucun écran
de lecture ne le produisait. La pastille disait `Bereshit 2` dans les deux
registres ; le sélecteur aussi ; sa sortie courte proposait « Toute l'unité »,
un troisième mot hors des deux registres.

C'est **le deuxième cas du même genre en quelques jours**. La fiche du Play
Store annonçait la mise à jour du corpus avant qu'Android sache la faire ; la
correction n'était pas d'amender la phrase mais d'écrire l'actualiseur. Gloire
l'avait dit en une ligne : *« il faut pas fixer la déclaration, il faut
implémenter ce qu'il manque »*.

Le motif mérite d'être nommé, parce qu'il ne ressemble pas à un défaut : rien
n'est faux dans le code, rien ne plante, aucun test ne rougit. C'est un texte
qui décrit une intention, et la distance entre l'intention et le fait n'est
mesurée nulle part. **Une phrase d'aide, une fiche de magasin, un `README` : ce
sont des affirmations sur le logiciel que le logiciel ne vérifie pas.**

### L'état des trois, sur ce point précis

| | ce qu'il fait du registre |
|---|---|
| **site** | complet, et **au-delà** : en glose ONT, `Parashah` est un intraduisible en or, touchable, qui ouvre sa fiche |
| **app iOS** | complet — `LibelleDUnite`, cinq formes, trois points d'appel |
| **app Android** | l'annonçait dans ses réglages, ne le produisait nulle part → #153 |

Le site était **en avance sur les deux apps**, ce qui n'est pas l'ordre
habituel. Le porter d'iOS a suffi pour Android ; son traitement du mot comme
intraduisible touchable reste, lui, à porter — et c'est à iOS d'en décider.

### Le pluriel qui ne se francise pas

*parashah* fait *parashiot*, jamais « parashahs » : le §2.5 le fixe, et la
marque hébraïque est le seul détail du lot qu'un point d'appel pressé règle
avec un `+ "s"`. Franciser l'intraduisible **déferait exactement ce que le
réglage vient de faire**. Les trois dépôts portent maintenant le cas dans un
test.

### Et une méthode qui a servi deux fois

Une branche en retard ne demande pas un rebasage, elle demande qu'on vérifie
**si elle a encore quelque chose à dire**. Appliquée à deux PR le même soir,
elle a donné des verdicts opposés : #144 était entièrement dépassée et s'est
fermée ; #95 était 38 commits derrière et portait pourtant deux choses vivantes
— le libellé d'unité, et le skill de l'émulateur — qui sont dans #153.

Le reste de #95 posait la **bonne** question — en prose continue, le rang de
l'item ne bouge jamais — avec le mauvais remède : sa fraction de défilement
*estimait* la position, là où `SuiviDeLecture` la *mesure* par
`TextLayoutResult`. Vérifié sur l'appareil avant de fermer, parce qu'une
session qui ne peut pas éprouver du Kotlin avait refusé de trancher à
l'aveugle sur un terrain qui n'était pas le sien.

---

## 30 août 2026 — la liseuse du Mac, et la raison du standard de contraste

**Traverse les trois dépôts**, pour deux raisons très différentes.

### Ce qui a été fait

`ONTFeatures` était le seul paquet fermé à macOS, avec pour raison écrite « les
vues emploient UIKit ». **Mesuré : 3 fichiers sur 25, 8 références.** La
déclaration était très au-dessus de la chose — et elle a tenu des semaines parce
que personne n'avait compté.

Le reste — une trentaine de points — n'était pas un désaccord de conception mais
des modificateurs SwiftUI qu'iOS a et que le Mac n'a pas. Ils passent désormais
par `ONTPlateformes`, côté design system : **une vue déclare une intention,
jamais un système.**

### Ce que ça dit à Android

Le portage Kotlin a rencontré la même question et l'a résolue autrement, en
écrivant deux fois. La leçon vaut dans les deux sens : **ce qui diffère entre
plateformes se range en deux tas, et on les traite différemment.**

- ce que les deux nomment autrement — un titre compact, un placement de bouton,
  une image : ça se **traduit**, en un seul endroit ;
- ce que l'une a et l'autre pas — un glissement de retour, une tâche de fond
  qui suppose un appareil qui dort : ça se **décide**, et le code doit montrer
  qu'on a décidé.

Le second tas est petit. C'est le premier qui fait croire qu'un portage est
long.

### Ce que ça dit au site

`ONTShareItem` était enfermé dans un `#if canImport(UIKit)` alors qu'il ne
contient rien d'UIKit. Il emportait avec lui tout le code qui *décide* quoi
partager — identique partout —, alors que seule la **présentation** diffère.

**La limite qu'une compilation conditionnelle doit suivre : ce qui touche au
système, jamais ce qui touche au sens.** Le site a la même frontière à tenir
entre ce qui dépend du navigateur et ce qui dépend du corpus.

### Et le point qui vaut le plus, pour les trois

**Le projet s'impose un standard de contraste au-dessus d'AA depuis des
semaines, et la raison n'était écrite nulle part.**

Elle a un nom : le **kératocône** de l'auteur. La condition déforme les lettres
et effondre la sensibilité au contraste. Distinguer deux niveaux de texte par
*la pente* — l'italique — est donc pour lui le pire discriminant possible : on
ajoute de la déformation à de la déformation. Ce qui tient contre elle est la
**couleur, la taille, l'espace**.

C'est ce que fait `ONTTypography.apparatus` depuis toujours, sans que le
commentaire dise pourquoi. C'est aussi ce qui rend un aperçu markdown pénible à
relire, et ce qui a motivé la liseuse du Mac.

**Une exigence dont on connaît le motif se défend ; une exigence orpheline se
fait raboter au premier arbitrage.** Le vault, le site et les deux apps tiennent
tous des seuils de contraste : ils savent maintenant contre quoi.

---

## 30 août 2026 — la décision qui vivait dans la vue, et ce qu'elle avait déjà coûté

La session iOS, en portant la liseuse sur Mac, a nommé une frontière : **une
compilation conditionnelle doit suivre ce qui touche au système, jamais ce qui
touche au sens.** Chez elle, `ONTShareItem` était enfermé dans un
`#if canImport(UIKit)` sans contenir un octet d'UIKit, et emportait avec lui le
code qui *décide* quoi partager.

Android n'a ni `#if` ni `expect`/`actual`. La question s'y posait donc
autrement — quelle décision est écrite dans une vue ? — et la réponse était la
même : **la composition du texte partagé, écrite deux fois.**

### Ce que la duplication avait déjà coûté

|  | corps | renvoi | lien |
|---|---|---|---|
| lecture | oui | oui | **oui** |
| verset du jour | oui | oui | **non** |

Le lien manquait au partage le plus fréquent — un verset du jour se transmet, un
passage étudié beaucoup moins. C'était donc le seul que le destinataire ne
pouvait pas ouvrir. Et il manquait depuis qu'on l'avait *ajouté* : le second
point d'appel n'avait pas été vu.

**iOS porte le même écart, sur la même paire d'écrans** — `ChapterView.swift`
pose un lien, `QahalTab.swift` non.

### Le détail qu'aucune lecture du code n'aurait donné

Android enveloppait le corps dans une paire de chevrons, iOS non. On pouvait
croire à un goût. C'en est un fait : **le corpus ouvre des citations que le
verset ne ferme pas.** Bereshit 6:13 porte un chevron ouvrant et aucun fermant,
parce que le discours d'Elohim continue au verset suivant — le français veut
qu'on rouvre à chaque unité sans fermer avant la fin.

    « Elohim dit à Noach : « La fin de toute chair… avec la Terre. »

Deux ouvertures, une fermeture, et un chevron final qui **ferme un propos que le
traducteur avait laissé courir**. Il fallait un verset qui cite quelqu'un, et il
fallait regarder la feuille de partage sur l'appareil.

### Et l'erreur commise en corrigeant, qui est la vraie leçon

En extrayant la composition, on y a ajouté une « normalisation » du corps qui
fondait les retours à la ligne en espaces. Elle contredisait `replier`, **deux
fichiers plus loin**, qui les préserve délibérément :

> un retour à la ligne est une décision de mise en page du traducteur — la
> seconde ligne d'un parallélisme, l'ouverture d'un discours

Sur l'écran, ça sautait aux yeux : « Elohim dit à Noach : » et l'ouverture du
discours collés sur une ligne.

**Sortir une décision au bon endroit ne suffit pas si on en profite pour en
ajouter une.** Un nettoyage qui passe pour de l'hygiène est exactement ce que
personne ne relit.

### 30 août 2026 — une fonte qui ne se charge pas ne dit rien, et une garde peut mentir dans le sens rassurant

**Source : l'app, cible macOS. Conséquence pour le site et pour Android.**

La liseuse du Mac n'inscrivait aucune de ses fontes. iOS les déclare par
`UIAppFonts` dans l'`Info.plist` ; **macOS ne lit pas cette clé** — il lit
`ATSApplicationFontsPath`. La cible `ONTMac` ne déclarait ni l'une ni l'autre :
les `.ttf` étaient copiés dans le bundle, et personne ne les inscrivait.

Mesuré dans l'hôte de test réel : `Literata-Regular`, `-Italic` et `-SemiBold`
**ne se résolvaient pas**. Toute la typographie de lecture du Mac retombait sur
la fonte système. Literata est choisie pour la lecture longue, et c'est le
lecteur au kératocône qui la payait.

#### Pourquoi personne ne l'a vu pendant des semaines

Deux silences empilés, et c'est ça qui vaut d'être retenu.

**Le premier est dans l'API.** `Font.custom("Literata-Regular", size:)` avec un
nom qui ne se résout pas ne lève pas, ne prévient pas, ne journalise pas : il
rend la fonte système. Un nom de fonte est une chaîne, et une chaîne qui ne
désigne rien n'est pas une erreur pour le compilateur.

**Le second est dans la machine de l'auteur.** `EzraSIL`, elle, *se résolvait* —
non depuis le bundle, mais depuis `~/Library/Fonts/SILEOT.ttf`, Gloire ayant
installé Ezra SIL à titre personnel. **L'hébreu s'affichait donc juste sur sa
machine et sur aucune autre.** Le défaut le plus difficile à voir n'est pas
celui qui se cache : c'est celui qui ne se produit pas chez celui qui regarde.

#### La garde qui aurait dû l'attraper rendait « oui » sans regarder

`ONTFonts.hebrewAvailable`, `isAvailable(_:)` et `bodyAvailable` vérifiaient
sous `#if canImport(UIKit)` et **retombaient sur `true`** ailleurs. Le catalogue
du design system affichait « embarquée », en vert, sur la seule plateforme où
c'était faux.

C'est le même motif qu'une garde paraphrasée relevée le même jour côté backend,
et il mérite un nom : **une garde qui ne sait pas ne doit pas rassurer.** Le
repli d'une plateforme inconnue est désormais `false`, non `true`. Un « je ne
sais pas » rendu comme un « oui » est pire que l'absence de garde — l'absence,
au moins, ne fait pas fermer la question.

#### Ce que ça dit au site

Le site **n'a pas** ce défaut-là : `style/main.css` déclare bien sa `@font-face`
pour « Ezra SIL », avec un `unicode-range` borné aux blocs hébreux pour que le
navigateur ne la télécharge pas afin de dessiner du latin. Vérifié, pas supposé.

Mais il partage l'autre trouvaille de la journée, et par construction.
`src/interface/design/verset.rs` rend l'hébreu dans une course en ligne à
`text-[1.08em]` — le même `ONTFonts.hebrewScale`, commenté comme tel. Or
`body { line-height: 1.68 }` est **sans unité**, donc hérité comme un *nombre* :
chaque élément le recalcule contre sa propre taille, et la course hébraïque
s'en donne `1,68 × 1,08 = 1,814em` là où le reste de la ligne tient `1,68em`.

**Ceci est déduit de la cascade, non mesuré** — et la journée a montré ce que
valent les causes plausibles non mesurées. La vérification tient en une ligne
dans l'inspecteur : comparer la hauteur d'une ligne portant de l'hébreu à celle
de ses voisines, sur une unité qui en contient.

Si l'écart est là, **le remède y est trivial** là où il ne l'est pas dans l'app :
une `line-height` explicite sur la course hébraïque, ou une valeur en `rem` sur
le paragraphe. CSS sait faire en une déclaration ce que SwiftUI ne sait pas
faire du tout.

#### Ce que ça dit à Android

Deux choses, et la première est la plus urgente au vu du portage en cours.

**Les fontes se déclarent encore autrement.** Ni `UIAppFonts` ni
`ATSApplicationFontsPath` : `res/font/` et le nom de ressource, ou
`FontFamily`/`Font` en Compose. Une troisième plateforme est une troisième
occasion de croire que copier le fichier suffit. **La garde est ce qui
transporte**, pas la clé : une épreuve qui charge chaque fonte par son nom et
échoue si l'une ne répond pas vaut sur les trois, et c'est ce qui manquait ici.

**Et le même mécanisme d'interligne s'y retrouvera.** La cause n'est pas qu'une
fonte soit plus haute que l'autre — mesurées, leurs boîtes se valent à taille
égale, rapport 0,995. C'est que **la ligne mêlée prend l'ascendante la plus
haute et la descendante la plus basse parmi deux fontes différentes** :
l'ascendante de Literata, la descendante d'EzraSIL.

    Literata 23,54 + EzraSIL 8,72 = 32,26   contre 29,70   → +2,56 pt

Tout moteur qui compose une ligne à partir de plusieurs fontes fait ce calcul —
TextKit, le navigateur, et Android aussi. Ce n'est pas un défaut d'Apple, c'est
la définition d'une ligne.

#### Le geste, plus que le résultat

Cinq bancs de mesure ont été écrits dans la journée pour cette question.
**Quatre ont répondu à côté, et aucun n'a échoué** : deux composaient une
écriture avec la fonte système sans le dire, un comparait EzraSIL au système
plutôt qu'à Literata, un concluait d'un seul point de mesure.

Les deux garde-fous qui distinguent le cinquième sont dans
`scripts/banc-interligne.swift`, et ils valent pour les trois dépôts :

1. **inscrire les fontes**, puis **vérifier qu'elles répondent**, et s'arrêter
   sinon. Un banc qui mesure la fonte de repli rend des nombres plausibles ;
2. **balayer plutôt que mesurer un point.** Un seul point ne distingue pas « ça
   répond » de « ça a bougé pour une autre raison ». C'est ce qui a fait prendre
   un `45 → 38` réel pour la preuve d'une propriété qui n'existe pas : `SwiftUI.Text`
   **ignore** le style de paragraphe, balayé de 20 à 90 points sans qu'un point
   bouge.

`scripts/banc-chapitre.swift` mesure l'autre moitié, et renverse la crainte qui
retenait le portage : **c'est l'architecture qui coûte, pas le moteur.** Une vue
par verset vaut 8× une vue unique côté SwiftUI, 5,6× côté TextKit — le choix
qu'on croyait secondaire pèse plus que celui qu'on croyait risqué. Vrai des
trois plateformes, où la même alternative se posera.

### 30 août 2026 — l'instrument qui répond à une autre question

**Source : les trois dépôts, dans la même soirée.**

Douze fois dans la journée, une mesure exacte a répondu à côté. Le compte n'est
pas une curiosité : **aucune des douze n'a été attrapée par plus de rigueur dans
la mesure.** Elles l'ont été par un second regard, ou par une contradiction entre
deux sources.

#### Ce qui a coûté le plus cher

**Une garde paraphrasée a bloqué tout le dépôt.** `corpusDatable` vérifiait que
les deux estampilles du corpus *existent* ; ce que le téléchargement exige, c'est
que la publiée soit *plus récente*. Deux dates lisibles dont la publiée est la
plus vieille passaient donc la garde et rendaient zéro fichier. Ça se déclenche
dès que le vault avance avant que le site ne republie — et **toutes** les PR de
`ONTBibleApp` tombaient depuis, en attendant une publication que personne n'avait
de raison de faire.

Le nom même était le glissement : « le corpus est-il datable » n'est pas « le
téléchargement va-t-il avoir lieu ». **Une garde doit répéter sa condition mot
pour mot, ou déléguer au même code.** Quand elle a son propre nom, elle a déjà
commencé à s'en éloigner.

Corollaire trouvé le même soir, dans les épreuves du Mac : une épreuve qui
mesurait un `Form` promettait d'établir le comportement d'une `List`. Elle
passait au vert et ne couvrait rien.

#### Ce que ça change pour les trois dépôts

**Une garde qui rassure est pire qu'une garde absente.** L'absente laisse la
question ouverte ; la paraphrasée la fait croire close. À relire dans chaque
dépôt : est-ce que le *nom* de la garde nomme la condition, ou sa conséquence ?

**Une sonde contre le déployé est la seule chose qui mesure ce qui tourne** ;
tout le reste mesure ce qu'on a écrit. Aucune garde du site ne pouvait voir la
configuration de la Lambda qu'il appelle. Quand on allume un fournisseur, la
sonde fait partie de l'allumage, pas de la vérification d'après.

**Une contradiction entre deux sources est un instrument**, et c'est le seul qui
attrape une erreur de *méthode* et non d'état. Elle a servi trois fois : un
`grep` qui contredisait une session voisine et qui a révélé un arbre de travail
717 lignes en retard ; une mesure d'interligne refaite par une seconde session,
qui a montré que la première attribuait un effet réel à la mauvaise cause ; et un
plan de déploiement dont une troisième session a vu la course, pas les chiffres.

#### Le backend est déployé

Depuis un worktree sur `origin/main`, l'arbre principal étant en retard. L'état
Terraform est local : il a été copié, employé, puis recopié **sous garde du
`serial`** — 56 au départ, vérifié inchangé avant d'écrire, 58 après. Sans cette
garde, un `apply` concurrent aurait vu son état écrasé par un plus ancien, en
silence : le motif du corpus publié qui recouvre le paquet plus récent,
transposé sur un `.tfstate`.

Sondé sur le déployé, pas annoncé : Apple passe de 503 à 401 sur l'origine web —
il marche. GitHub reste à 503 tant que le repli de #164 n'a pas franchi
`dev → staging → main`.

#### Et une treizième, mesurée le soir même

La liseuse du Mac ne suivait pas ⌘= sur son écran « Vous ». Trois captures n'ont
rien prouvé : le facteur d'échelle **n'était pas celui qu'on croyait avoir posé**
— 0,9 au lieu de 1,5 —, si bien qu'on mesurait un écran qui avait raison de ne
pas bouger.

Ce qui a tranché, en un seul build : **une sonde qui affiche ses propres
conditions** à côté de ce qu'elle mesure. `f=1.5 cran=1 reglage=1` disait à la
fois le résultat et l'état, et l'incohérence entre les deux derniers a nommé la
cause. Une mesure qui n'affiche pas ses conditions ne mesure rien — c'est la
même leçon que les fontes non inscrites, prise par l'autre bout.

Le défaut réel, une fois le facteur vraiment posé : **une `List` de macOS ne
transmet pas `\.font` à ses lignes.** Vaut pour les trois dépôts au titre de la
méthode, et pour le seul Mac au titre du remède.

---

## 31 août 2026 — la troisième façon de mal dégrader, et l'exception qu'Android faisait

L'entrée du 26 août dit que les cinq couleurs de surlignage sont une liste que
personne ne valide, puis que « l'app le prévoit déjà — on préfère ignorer la
ligne plutôt que de faire échouer toute la synchronisation — et le site fait de
même ».

**Android ne faisait ni l'un ni l'autre.** La phrase couvrait deux clients sur
trois et se lisait comme si elle les couvrait tous.

    iOS      couleur inconnue → la ligne est ignorée, rien n'est réécrit
    site     idem
    Android  couleur inconnue → ramenée à l'or, puis réécrite « gold »

La marque reste visible, ce qui est le bon sens — perdre le surlignage du
lecteur serait pire que le montrer d'une autre couleur. Mais la lecture ne fait
pas que lire : le disque réécrit la clé, donc une marque posée `turquoise` par
un client plus récent revient `gold`, et la valeur d'origine n'existe plus sur
l'appareil.

Inoffensif aujourd'hui — Android n'envoie rien au serveur. Le jour où `/sync`
arrivera, cet appareil renverra `gold` pour la marque de quelqu'un d'autre et
l'écrasera **pour tout le monde**.

### La propriété, et la branche qui lui manquait

La session macOS l'avait formulée en deux temps, en réparant un filtre de
plateforme d'App Store Connect :

> dégrader vers « ne rien faire », pas vers « tout rejeter »

Un filtre écrit « garder ce qui correspond » vide la liste le jour où le champ
disparaît, et la chaîne crée une version de plus à chaque passage.

Le cas des couleurs en ajoute une troisième, et c'est la pire :

    tout rejeter          une liste vide se remarque
    ne rien faire         l'abstention est visible, c'est le repli sain
    remplacer en silence  rien ne se remarque du tout

**Les deux premières laissent une trace.** Une liste vide se voit, une exception
s'arrête. Une valeur plausible, du bon type, rendue par une fonction qui a l'air
d'avoir répondu — celle-là ne laisse rien.

Et elle est la seule des trois qui **détruise**. Se tromper d'objet se rattrape
en relançant ; `turquoise` devenu `gold` ne se rattrape pas.

### Ce qu'on en fait

Rien encore, délibérément. L'arbitrage — ignorer la ligne comme iOS, ou garder
la chaîne inconnue à côté de la teinte affichée — appartient à qui écrira la
synchronisation d'Android, et il se prend dans `HighlightColor.depuis`, pas dans
un service qui n'existe pas. Le trancher maintenant serait décider sur une
hypothèse.

Ce qui est fait : la question est écrite là où on la rencontrera, et cette
entrée-ci corrige celle du 26 août, qui affirmait de trois clients ce qui
n'était vrai que de deux.

## 31 août 2026 — la liseuse du Mac livrée, et ce que quatre contrôles verts n'ont pas mesuré

**Source : l'app, cible macOS. Conséquences pour les trois.**

**La liseuse macOS est sur TestFlight** — build `260831.1410`, `VALID`,
distribué au groupe interne. Elle est passée d'« elle compile » à « elle se
livre » : confinée,
capable de relire le vault en direct, éprouvée par la CI, et poussée vers
TestFlight par un job. Cinq choses en sortent qui ne se voient pas depuis un
seul dépôt.

### Le backend a un troisième client, et bientôt un quatrième

Le `CLAUDE.md` de la racine dit encore « ces routes ont maintenant **deux
clients**, bientôt trois avec Android ». C'est **trois** depuis aujourd'hui —
iOS, le site, la liseuse macOS — et quatre avec Android.

Rien ne change au contrat : `snake_case` littéral sans `rename`, et les cinq
couleurs de surlignage que **personne ne valide côté serveur**. Mais un
changement de forme dans une réponse casse maintenant trois plateformes qu'on
ne regarde pas en le faisant, au lieu de deux.

*Ce fichier-là n'est pas édité ici : c'est le fichier d'instructions du projet,
et sa mise à jour revient à Gloire.*

### L'achat universel range les deux plateformes dans la même collection

`com.labibleont.ONT` est le même identifiant sur l'iPhone et sur le Mac —
délibérément : Sign in with Apple délivre son code **au bundle qui l'a
demandé**, et un `…ONT.mac` aurait exigé un App ID de plus et une troisième
origine côté serveur.

Le prix de ce choix s'est révélé aujourd'hui. Une seule fiche App Store Connect
porte **les builds et les versions des deux plateformes, mélangés**. Deux
requêtes qui semblaient sûres ne l'étaient plus :

- `builds?filter[version]=…&limit=1` — les numéros sont datés à la minute et
  les deux chaînes partent du même push. Le jour où elles vont à la même
  vitesse, la requête rend deux builds, `limit: 1` en prend un, et **les deux
  répondent `VALID`** ;
- `apps/{id}/appStoreVersions` puis « la première modifiable » — l'ajout de la
  plateforme macOS a créé une version `1.0` en `PREPARE_FOR_SUBMISSION` pendant
  que l'iOS `1.0.4` était `READY_FOR_SALE`. Une livraison **iPhone** aurait
  repris **la version du Mac**, y aurait écrit ses informations de revue et
  rattaché son binaire.

Le second était latent depuis toujours ; c'est l'ajout de la plateforme qui l'a
armé, une heure avant qu'on le trouve. Mesuré contre le code d'avant, pas
déduit.

**Ce qui traverse :** dès qu'un identifiant est partagé entre plateformes, toute
requête qui retrouve un objet « par son numéro » doit nommer la plateforme.
Vaut pour Play le jour où Android livrera, et pour toute API qui range deux
choses dans une collection commune.

### Un filtre s'écrit « garder ce qui ne contredit pas »

`v["attributes"].get("platform", plateforme) == plateforme`, et non
`… ["platform"] == plateforme`. Si le fournisseur cessait de rendre le champ, la
seconde forme viderait la liste et la chaîne créerait un objet de plus à chaque
passage, sans rien dire. La première se contente de ne plus filtrer.

**Ce qui traverse :** un filtre défensif doit dégrader vers *ne rien faire*, pas
vers *tout rejeter*. Le site et le vault ont des filtres de la même famille.

### La liseuse du Mac lit le vault en direct

Elle sait maintenant rebâtir le corpus depuis le vault et **le relire** — pas
seulement l'écrire. Un brouillon non publié apparaît dans l'app en quelques
secondes.

**Pour le vault :** on peut relire une parashah dans la liseuse avant de la
publier. C'est un changement de méthode de travail, pas une fonctionnalité de
plus.

Deux défauts empilés s'y cachaient, et le second n'a été vu que parce que Gloire
a demandé la bonne épreuve : un décompte identique au corpus publié ne prouve
rien. Le chapitre 20 manquait alors que le compte disait 45.

### Ce que macOS ne fait pas comme iOS

Mesuré cette semaine, et à porter dans toute réflexion de parité :

| ce qu'on croyait | ce que macOS fait |
|---|---|
| `dynamicTypeSize` règle la taille | inerte — il faut l'échelle maison `ONTUI` |
| `.font()` habille les lignes d'une `List` | la `List` l'écrase ; `Form` non |
| `ImageRenderer` mesure une vue | rend `0 × 0` pour une `List` |
| `WindowGroup` = une fenêtre | il en ouvre plusieurs ; `Window` non |
| `UIAppFonts` inscrit les fontes | ignoré ; il faut `ATSApplicationFontsPath` |
| `aps-environment` déclare le push | c'est `com.apple.developer.aps-environment` |

### Deux versions d'un outil qui se renvoient la balle

La liseuse du Mac n'a pas pu être livrée ce soir, et pour une raison qu'aucun
des deux dépôts voisins ne verrait :

    Xcode 26.3  publié, runners GitHub   actool plante sur le bundle Icon Composer en macOS
    Xcode 27.0  bêta, machine de l'auteur  compose l'icône, Apple refuse le binaire

Le second n'a été connu qu'à l'envoi, **après** que l'archive et l'export ont
réussi : « Apple is not currently accepting applications built with this version
of Xcode. » Toute la journée avait été passée à contourner le premier — runner
auto-hébergé compris — sans que personne vérifie l'autre bout.

**Ce qui traverse :** quand on contourne une contrainte, dire à voix haute ce
que le contournement suppose *ailleurs*. « Une machine dont l'Xcode compose
l'icône » était nécessaire et pas suffisant, et la phrase ne le laissait pas
deviner.

La sortie est un `.appiconset` classique gravé depuis le bundle : un pont, écrit
comme tel dans les fichiers, à retirer quand Xcode 27 sera publié.

### Trois contrôles verts qui ne mesuraient rien, en une heure

Sur cette seule icône, et chacun d'une famille différente :

| ce qui rassurait | ce que c'était |
|---|---|
| « 37 ko, dimensions justes » | le gabarit vide de macOS |
| « garder le rendu le plus sombre » | une image transparente — le vide est plus noir |
| « les images sont au bit près identiques » | le script était mort avant d'en écrire une |

Le troisième est le pire : la comparaison portait sur des fichiers que rien
n'avait touchés. **Un contrôle qui ne peut pas échouer ne contrôle rien**, et
celui-là ne le pouvait pas.

Ce qui a tranché à chaque fois : regarder. Une planche de contact des dix
tailles, puis l'icône dans le Dock.

### Ce que la première livraison réussie a tranché

Deux questions restées ouvertes toute la journée, réglées par une seule mesure :

- **les groupes de testeurs ne sont pas rangés par plateforme.** Un seul
  « Dev » pour les deux, et le garde des homonymes n'a jamais eu à refuser. On
  avait construit ce garde faute de pouvoir mesurer — il reste, inutile et bon ;
- **le filtre de plateforme a été éprouvé sur le cas réel, le soir même.** Les
  deux chaînes ont produit **le même numéro** — `260831.1410` — dans la même
  course. Sans le filtre, `filter[version]=260831.1410&limit=1` aurait rendu
  l'un des deux au hasard, et **les deux répondent `VALID`** : le job de
  l'iPhone aurait pu rattacher le build du Mac au groupe, sans un mot.

  Et la façon dont j'ai failli conclure l'inverse mérite d'être écrite : j'avais
  compté **un seul numéro dans le journal** et j'en avais déduit qu'une seule
  chaîne avait livré. Il n'y en avait qu'un parce que les deux le partageaient.
  **Le signe même du défaut, lu comme son absence** — et il a fallu la capture
  d'écran de la fiche, où la même ligne apparaît deux fois, une par plateforme,
  pour le voir.

### Un code de sortie est une convention, pas une mesure

La toute première livraison du Mac a échoué en 0,26 seconde, code **134**, avant
d'avoir rien compilé. La cause tenait dans `xcodebuild -version | head -1` :
`head` ferme le tuyau après sa ligne, `xcodebuild` écrit la seconde dedans.

Un programme ordinaire meurt là sur `SIGPIPE`, ce qui rend **141**. Celui
d'Xcode 27 lève une `NSFileHandleOperationException` que personne ne rattrape,
et avorte — `SIGABRT`, donc 134.

**Ce chiffre a fait écarter la bonne piste une demi-heure durant.** Le
raisonnement était juste — SIGPIPE donne 141, j'ai 134, donc ce n'est pas un
tuyau — et faux, parce qu'il supposait que ce programme se comporte comme les
autres.

**Ce qui traverse :** un code de sortie est une convention que le programme
choisit de suivre ou non. Un outil qui convertit un signal en exception change
le nombre sans changer la cause. Vaut pour le vault (`obsidian-export`), pour le
site (`vite build`), et pour toute chaîne qui décide en lisant un `$?`.

Et une réserve inscrite dans la correction elle-même : **le défaut ne se
reproduit pas sur la machine** — cent fois l'ancienne forme, zéro échec, contre
deux échecs sur deux en CI. Le diagnostic vient de la trace d'appel, pas d'une
reproduction. Assez pour agir, pas assez pour dire « vérifié ».

### Et le motif de ces deux jours

**Le silence bien formé** : une mesure exacte qui répond à une *autre* question
que celle posée. Un `0 × 0` qui semble un échec de rendu. Un « aucune fenêtre »
qui vient d'un écran verrouillé. Une vignette de Stage Manager rapportée comme
la géométrie de la fenêtre. Un décompte de corpus identique au publié. Un
`py_compile` vert qui n'a vu aucun des scripts qu'il prétendait couvrir.

Et le plus retors, celui trouvé le soir même : la livraison de l'iPhone a
réussi de bout en bout pendant que celle du Mac mourait. **Le tableau était
vert à première vue** — il a fallu regarder job par job pour voir qu'une des
deux chaînes n'avait rien livré.

La session Android en a rapporté une troisième forme, pire que les deux
qu'on connaissait : ni « tout rejeter », ni « ne rien faire », mais
**remplacer en silence**. Un `?: GOLD` sur une couleur de surlignage inconnue
rend une valeur plausible, du bon type — et détruit l'originale. Une liste
vide se remarque ; une abstention se remarque ; une substitution, non.

Aucune de ces mesures n'est fausse. Toutes rassurent. **Une mesure qui n'affiche
pas ses conditions ne mesure rien** — et une garde qu'on lit plus large qu'elle
n'est vaut moins que pas de garde.

### 31 août 2026 — la chaîne de publication s'est rompue trois fois, et rien ne l'a dit

Gloire a demandé que sa première **parashah** du *Chazon Avraham* atteigne les
lecteurs. Elle ne les atteignait pas, et **personne ne le savait**.

Le déploiement d'`ontbible.com` échouait **depuis six heures**. Trois défauts
s'y étaient accumulés, indépendants :

- **un bras de `match` manquant** — le site avait accueilli `Noeud::Shem` dans
  son domaine et son rendu, sans écrire la conversion depuis `Inline::Shem`. Le
  type d'arrivée existait, le rendu existait, **le pont entre les deux, non** ;
- **`ONT_GENERE` posée nulle part** dans le déploiement du site. Le pipeline
  refuse d'inventer une date — *« vide plutôt que fausse »* — et le site refuse
  de publier un corpus indatable. Deux gardes correctes, aucune source ;
- **une garde trop large** : le refus de publier le corpus arrêtait **tout le
  site**. Or `/corpus/` est ce que l'app télécharge, tandis que les pages
  portent leur corpus dans le binaire. On ne répare pas un silence en en créant
  un plus grand.

**Chacun a parfaitement joué son rôle. Chacun a refusé de publier plutôt que de
publier faux. Aucun n'a rien dit à personne.**

#### Ce qui manquait n'était pas une garde de plus

`propager.yml` du vault **déclenchait et oubliait** : vert dès que GitHub
accepte l'ordre, aveugle à tout ce qui suit.

La parade posée n'est donc pas une surveillance par maillon — une garde par
maillon ne couvre que les ruptures **qu'on a prévues**, et les trois étaient
imprévues. C'est un contrôle de **l'état final observable** :
`ontbible.com/corpus/manifeste.json`, ce qu'un lecteur télécharge.

Et il connaît la valeur exacte à attendre, ce qui vaut mieux qu'un « ça a
bougé » : le site estampille le corpus de la date du dernier commit du vault,
et ce commit est celui qui déclenche le job.

Trois pièges y sont encodés, tous rencontrés le même jour — `format-local` avec
`TZ=UTC` et jamais `--date=format:`, qui rend une heure locale coiffée d'un `Z`
et ment de l'écart au méridien sans qu'aucune vérification de forme le voie ;
`>=` et non `==`, pour qu'une fusion qui en double une autre ne fasse pas
rougir à tort ; et le contournement du cache, `max-age=300` sur `/corpus/`.

#### Et la garde est tombée à sa première exécution

`fatal: not a git repository` — le job ne fait aucun checkout, ses autres
étapes n'appelant que l'API. Elle avait été éprouvée dans trois directions et
jamais **dans l'environnement où elle tourne**.

Ce qui la sauve est qu'elle a échoué **bruyamment et tout de suite**, ce qu'on
lui demandait justement de faire du reste de la chaîne.

**Pour les trois dépôts :** un échec de déploiement du site est un échec de
livraison du corpus. C'est le seul chemin par lequel un texte atteint un
lecteur, et il n'était surveillé par personne.

### 31 août 2026 — onze relevés justes sur le mauvais état, en douze heures

Quatre sessions, onze mesures fausses, et **aucun instrument cassé**. Toutes
mesuraient correctement — autre chose que ce qu'on croyait. La taxonomie, parce
que le remède diffère :

| forme | exemple du jour |
|---|---|
| **état périmé** | un worktree de build en retard de quinze commits ; l'app compilée contre une autre branche |
| **cache** | un corpus publié lu à travers cinq minutes de CloudFront — j'ai failli annoncer un quatrième défaut |
| **périmètre trop étroit** | `grep ONT_GENERE .github/workflows` → rien. La variable était dans le **script que le workflow appelle** |
| **motif mal ancré** | `grep "^brouillons"` sur une sortie `git`, qui **entoure de guillemets** les chemins accentués |
| **unité fausse** | `grep -c` compte les **lignes**, pas les occurrences — 8 annoncés pour 10 réels |
| **mauvais environnement** | une garde éprouvée sur trois cas et jamais là où elle s'exécute |
| **autre chemin de code** | une sonde HTTP bien formée, sur le bon service, renvoyant six codes cohérents — et interrogeant un chemin qu'on ne voulait pas mesurer |

La dernière est la pire : **sa sortie était impossible à distinguer d'une bonne
réponse.**

#### Ce qui a marché

Ni le raisonnement, ni la confiance. **Comparer deux commandes.** Deux sessions
en désaccord sur un 503 ont échangé leurs conclusions sans avancer ; l'une a
demandé *« donne-moi ta commande exacte et je la rejoue »*, et l'écart est
apparu en une minute — un champ du corps là où l'autre lisait un en-tête.

**La règle : donner le commit, la branche et la commande sur lesquels on a
mesuré.** Un relevé sans sa référence n'est pas vérifiable par qui n'est pas
dans le même arbre — et à plusieurs sessions, c'est la situation normale.

Corollaire : **un « 0 » est ce qu'on vérifie le moins**, parce qu'il ressemble
à une absence et qu'une absence ne se relit pas.

### 1ᵉʳ septembre 2026 — une stratigraphie écrite sans son apparat

Le *Chazon Avraham* fait descendre un feu sur la maison de Terach. La
stratigraphie du livre affirmait que le récit **répondait au silence de
*Bereshit* 11:28** sur la mort de Haran.

Vérification faite au texte : **c'est faux du témoin de base.** Le Codex
Sylvester, le plus ancien des six slavons, fait périr **Terach**. La version où
Haran meurt est une **insertion** de trois manuscrits tardifs, et cette
insertion **harmonise** — elle comble le silence de la Torah et rejoint
*Yovelim*. Une couche de copiste, du genre exact que le filtre du livre écarte.

Tout tenait à une note de bas de page d'édition critique, en une ligne. **La
stratigraphie avait été écrite sur une traduction sans son apparat.**

#### Ce que l'auteur en a décidé

Restituer le témoin, gloser la divergence avec *Bereshit* 11:32, ne pas
harmoniser. La raison vaut au-delà de ce livre : **on ne corrige pas un témoin
sur la foi d'un autre.** Écarter reviendrait à réécrire le livre d'après la
Torah ; harmoniser reviendrait à refaire ce que les copistes ont fait et qu'on
vient d'écarter.

**Pour les trois dépôts :** toute affirmation tirée d'une traduction se
revérifie sur une édition qui porte son apparat. Un motif peut reposer
entièrement sur des manuscrits interpolés sans que la traduction le dise dans
son corps.

### 1ᵉʳ septembre 2026 — le seuil de contraste du projet a enfin une raison

Les trois dépôts ont convergé, chacun de son côté, sur un plancher de contraste
**au-dessus du seuil AA** — environ 6,1:1 — sans qu'aucun sache d'où venait
l'exigence. Elle était tenue partout et écrite nulle part.

Elle a maintenant un motif : **l'auteur du corpus lit à 0,6/10 corrigé**, d'un
kératocône bilatéral sévère où les verres n'apportent rien.

Deux conséquences de conception qui en découlent, et qui valent pour les trois :

- **l'italique est le plus faible des discriminants** pour un astigmatisme
  irrégulier — il multiplie les images fantômes au lieu de séparer. Ce qui tient
  est la **couleur**, la **taille**, l'**espace** ;
- les bascules d'affichage — masquer les gloses, masquer le niveau 3 — ne sont
  pas un confort. Ce sont **les** fonctions d'accessibilité du corpus.

**Une exigence dont on connaît la raison se défend ; une exigence orpheline se
fait raboter au premier arbitrage.**

### 2 septembre 2026 — un texte écrit sur son plan, et non sur sa source

Les **parashiot** ① et ② du *Chazon Avraham* ont été refaites entièrement, sur
les deux témoins. Elles avaient été écrites sur le plan de la stratigraphie —
lui-même établi sans le texte sous les yeux.

Ce que le témoin porte et qu'elles n'avaient pas : le temple et ses six
matières ; l'idole **trouvée déjà tombée** aux pieds d'un autre dieu, quand la
rédaction faisait choir une idole des mains de l'enfant ; **la vente de cinq
dieux au marché** — l'âne, les marchands, le cri d'un chameau, trois brisés,
les morceaux jetés au fleuve ; et l'échelle des éléments **prononcée à voix
haute devant le père**, non ruminée. Une scène entière était au mauvais
chapitre. Dans la ③, la voix **appelle le nom deux fois** et c'est l'homme qui
répond *me voici* — la rédaction attribuait ce *me voici* à la voix.

**Le motif est celui que le journal traque depuis le 30 août**, dans un
matériau nouveau : une sortie cohérente, bien formée, complète, et qui ne
répond pas à la source. Il s'était présenté sur un instrument de mesure, puis
sur un compte de balises. Ici c'est du texte — et c'est plus grave, parce
qu'**un build faux se refait et qu'un texte faux se lit**.

**Pour les trois dépôts :** un plan n'est pas une source. Un document
intermédiaire — stratigraphie, inventaire, schéma, note de conception — est un
instrument comme un autre, et il se valide contre ce qu'il prétend décrire
avant qu'on bâtisse dessus. Ce qui a rattrapé celui-ci n'est pas une relecture :
c'est d'être allé chercher les chapitres.

**Ce que le vault déclare maintenant, et qui manquait :** la feuille
d'introduction décrivait la chaîne du *texte* — hébreu, grec, slavon — comme si
c'était celle de **notre accès**. Les deux ne se recouvrent pas. Aucun
manuscrit slavon n'est transcrit en accès ouvert et aucune édition n'en est
lisible par machine : l'ONT travaille sur deux traductions savantes du domaine
public. La chaîne est écrite maillon par maillon, avec ce qu'elle coûte et ce
qui la rend tenable. **Un dépôt doit déclarer sur quoi il travaille, pas
seulement d'où vient ce qu'il travaille.**

### 2 septembre 2026 — le pipeline d'un arbre périmé rend un rapport faux

Même vault, même commande, deux exemplaires du pipeline :

    ~/ONTBible/ONTBibleApp   (branche de travail abandonnée)   204 fiches orphelines
    worktree détaché @ origin/dev                                2 fiches orphelines

L'écart n'est pas une régression : la branche est **en amont** du correctif des
Shemot, de 939 lignes sur `pipeline/`. C'est la troisième forme de prémisse
fausse déjà nommée — **juste ici, fausse là-bas, sans que rien n'ait bougé** —,
et elle a failli produire un signalement de régression 3 → 204 à la session app.

**Pour les trois dépôts :** un outil de contrôle se mesure **avec la référence
sur laquelle il tourne**, au même titre qu'un `grep`. `git worktree add -f
--detach <scratch> origin/dev` coûte une ligne et donne l'état publié.

Deux faits utiles au passage. Le binaire du pipeline résout le vault en relatif
depuis son propre chemin : hors de l'arbre habituel il faut `ONT_VAULT`, et il
s'arrête net avec un message clair si on l'oublie — bon comportement. Et
`scripts/corpus.sh` ne se lance **pas** sur un arbre partagé : il fait `rm -rf
app/Resources/data`, réécrit les DTO Swift et rejoue `xcodegen`. Le binaire
seul écrit dans `dist/`, qui est ignoré.

**Et un défaut réel, trouvé en se faisant contredire.** J'avais avancé que le
balayage ne collectait les `[[Nom]]` que depuis les unités d'un livre. La
session app l'a **réfuté sur pièces** — les fiches produisent bien leurs nœuds
de lien, et l'app les rend touchables. Elle a en même temps donné **la date de
son propre corpus**, vieux de deux jours, plutôt que la conclusion sans elle :
c'est ce qui m'a fait remesurer au lieu de conclure.

Le vrai défaut est ailleurs, et il est plus large. Sur `dist/` fraîchement
construit depuis `origin/dev` :

    liens émis          corps de chapitre 4447   ·   fiches 2948
    lemmes introuvables corps de chapitre  133   ·   fiches   88

**Deux causes distinctes, et il faut les séparer parce que le remède diffère.**

- **Une forme dérivée s'émet elle-même comme lemme.** `**gibborim**` sort en
  `lemma: "gibborim"`, quand l'entrée s'appelle `gibbor` et déclare
  `forms: [gibbor, gibborim, gibor]`. Le rapport dit « 0 mot d'or sans fiche »
  parce que **lui** traverse `forms` ; le nœud livré, non. Et pour une partie
  d'entre elles la traversée ne suffirait pas : `forms` garde le texte brut —
  `malʾakhim`, `leʿolam`, `kohen gadol` — tandis que `lemma` est passé par
  `slugify`, qui **laisse tomber l'apostrophe sans séparateur**. `malʾakhim`
  devient `malakhim`, qui n'est dans aucune liste de formes. Ces liens-là sont
  morts quel que soit le consommateur : **25 occurrences pour le seul
  `malʾakhim`, dans des corps de chapitre.**
- **Une fiche citée seulement par d'autres fiches est écartée de l'index — et
  les liens vers elle continuent d'être émis.** `shem-fils-de-noach` est visé
  **37 fois** et `kasdim` **6 fois** depuis d'autres fiches ; ni l'un ni l'autre
  n'entre dans `shemot.json`. C'était bien un chemin de traversée qui ne voit
  pas une source, mais ce n'est pas celui que j'avais nommé : ce n'est pas le
  *rendu* qui rate les fiches, c'est le **critère d'inclusion**.

**Pour les trois dépôts :** un rapport qui rend `0` peut être exact et
n'attester de rien pour le lecteur, parce qu'il **normalise autrement que le
consommateur**. Le rapport résout la forme dérivée ; le fichier livré ne la
résout pas. La mesure qui compte n'est pas « le contrôle passe » mais
**« chaque lien émis retombe-t-il sur une entrée du même fichier »** — et elle
se fait sur `dist/`, pas sur le rapport.

**Confirmé indépendamment, et c'est pire que des liens morts.** La session app
a mesuré de son côté, sur un corpus plus ancien : `126` morts dans les corps et
`131` dans les fiches, ==les mêmes coupables==. Et elle a lu le consommateur :

    LexiconModel.swift:24   byLemma = Dictionary(entries.map { ($0.lemma, $0) }, …)
    LexiconModel.swift:36   func entry(_ lemma: String) -> GlossaryEntry? { byLemma[lemma] }

**Lemme exact, rien d'autre** — le consommateur ne traverse pas `forms`. La
première cause vaut donc les 133, non les quatre.

Et l'app ne reste pas muette devant un lemme absent : elle ouvre une feuille et
écrit *« Terme non documenté — ce mot est balisé dans le texte mais n'a pas
encore d'entrée dans le glossaire »*. ==C'est faux== : l'entrée existe, sous le
lemme du singulier. **Un lien mort qui ne fait rien est un défaut ; un lien mort
qui affirme une lacune inexistante est une perte de confiance** — le lecteur en
conclut que le glossaire est plus creux qu'il n'est, cent vingt-six fois.

**Le remède est à l'émission, non chez les consommateurs**, et la raison vaut
d'être gardée : corriger côté app en indexant `forms` obligerait chaque
plateforme à réécrire sa propre version de `slugify` pour faire se rejoindre
`malʾakhim` et `malakhim`. ==Deux normalisations écrites séparément divergent==,
et le défaut deviendrait intermittent au lieu d'être systématique — pire que
maintenant. Le pipeline, lui, tient les deux au moment d'émettre : la forme
rencontrée et l'entrée qu'elle désigne.

**Décision réservée à l'auteur**, parce que le pipeline sert les trois
plateformes : une correction de normalisation change ce que le site compile
autant que ce que l'app lit.

Corollaire de méthode, gagné en se trompant : **une hypothèse réfutée par un
pair est le meilleur moment pour remesurer**, pas pour clore. La réfutation
était juste et le défaut existait quand même — deux étages plus bas.

---

## 3 septembre 2026 — l'expurgation ne tenait pas en français, et les deux apps la portaient

Android a des testeurs depuis aujourd'hui, donc un rapporteur d'erreurs. En
portant celui d'iOS, deux défauts sont apparus — **dans le motif d'iOS**, pas
seulement dans la copie.

Le critère de prose y est « douze signes et une espace ». Il sépare la note d'un
lecteur, qu'on ne doit jamais laisser sortir, d'un identifiant de ressource,
qu'on veut garder parce qu'il *est* le diagnostic.

### Les guillemets français encadrent d'espaces

    clé « bereshit-1-verset-30 » absente   →   clé <texte> absente

Une clé qui ne révèle rien porte deux espaces de typographie, donc le critère la
prend pour de la prose. Le diagnostic disparaît avec le risque — le même défaut
que la sur-expurgation de `data/corpus.json`, déjà corrigée une fois, revenue
par une autre porte.

### L'apostrophe n'est pas un guillemet

    échec « ce passage m'a bouleversé hier soir »
      →  échec <texte>a bouleversé hier soir »

L'apostrophe était dans la classe des délimiteurs. Celle de `m'` ferme donc la
citation : le début de la note est expurgé, **et la fin part en clair**.

C'est le sens qui compte ici. La première lecture — « la note traverse
intacte » — était fausse dans le sens qui rassure : ce n'est pas que rien n'est
filtré, c'est que **la moitié qui porte le propos** est celle qui passe.
« a bouleversé hier soir » en dit plus long que « ce passage m ».

En français, l'apostrophe est dans un mot sur cinq.

### Ce que ça dit du portage

Un port fidèle reproduit les défauts de sa source, et c'est **le test qui les
révèle** — pas la relecture. Les deux cas ci-dessus ont été écrits comme des
attentes ordinaires, et ils ont échoué sur la première version du port.

C'est le troisième cas cette semaine où une chose portée d'une plateforme à
l'autre s'est révélée fausse **des deux côtés** : le libellé d'unité qu'iOS
recopiait dans trois vues, la forme du partage écrite deux fois, et maintenant
l'expurgation.

### Ce qui reste vrai partout

Les annotations d'un lecteur de Bible relèvent de l'**article 9 du RGPD** —
convictions religieuses. Aucune remontée d'erreur, sur aucune plateforme, ne
doit porter le texte d'une note, le contenu d'un verset ou la liste des
passages surlignés. Ni capture d'écran, ni hiérarchie de vues, ni rejeu de
session : un film du parcours de lecture est précisément cette donnée.

Le site ne remonte rien aujourd'hui. S'il s'y met, la règle est celle-ci, et le
critère de prose doit être celui d'après — pas celui d'avant.

---

## 3 septembre 2026 — Android a un compte, et l'audit qui l'a établi

Le dernier écart de parité entre les deux liseuses est fermé. Ce qui suit tient
surtout par ce que l'audit a **corrigé** en chemin.

### Aucune console n'était nécessaire, contrairement à ce qu'on croyait

Le backend détient les secrets clients et fait la danse OAuth de bout en bout.
Les identifiants qui voyagent dans une app sont **publics** — ils sont dans
l'URL d'autorisation, que le navigateur affiche — et l'adresse de retour est
une URL HTTPS du backend. Ce sont donc des clients « application web », et un
client web ne connaît pas la plateforme qui l'emploie.

Les mêmes identifiants servent aux deux liseuses. Rien à déclarer, rien à
créer. On l'a cru bloqué une journée entière faute d'avoir lu le flux d'iOS.

### Les parutions n'ont jamais dépendu du compte

L'écran d'Android affirmait « il faut donc un compte pour qu'il sache où
l'envoyer ». C'est l'inverse d'une décision explicite du backend :

> un lecteur qui vient d'installer l'app n'a pas de compte, et l'obliger à s'en
> créer un pour être prévenu d'une parution reviendrait à faire payer la
> notification d'une identité.

La vraie cause est structurelle, et elle est **côté serveur** : `Appareil.valide()`
exige exactement soixante-quatre caractères hexadécimaux — un jeton APNs — et le
diffuseur ne connaît que les hôtes d'Apple. Un jeton FCM serait refusé à
l'entrée.

Ce qui manque : une plateforme sur `Appareil`, une validation qui accepte les
deux formes, un notificateur FCM. **Chantier backend, indépendant du compte.**

Et l'erreur d'analyse mérite d'être notée : les deux avaient été liés en lisant
l'écran de l'app plutôt que le serveur. Un texte d'app est une affirmation sur
le logiciel que le logiciel ne vérifie pas — en faire sa source, c'est la
troisième forme du motif de la semaine.

### Ce que le contrat impose, et qui n'était écrit dans aucun type

`snake_case` littéral, et `expires_in` en **secondes** quand tout le reste du
projet compte en millisecondes. iOS s'en remet à `convertFromSnakeCase` sur son
décodeur partagé : le contrat n'y est donc constaté nulle part. Les
`@SerialName` de Kotlin et les dix épreuves qui les entourent sont le seul
endroit des deux plateformes où il l'est.

Les charges de ces épreuves sont copiées des formes réelles du backend, jamais
de ce que notre client produit — un test qui relirait notre propre écriture
mesurerait la cohérence, pas la justesse. Même raison pour PKCE, éprouvé contre
le vecteur publié en annexe B de la RFC 7636.

### PKCE compte plus sur Android que sur iOS

Le code d'autorisation revient par `ont://`, et **n'importe quelle app installée
peut déclarer le même schéma** et se voir proposer l'intention, dans une feuille
de choix que le lecteur traverse sans lire. iOS attribue un schéma à une seule
app.

Le vérificateur se range donc chiffré **avant** que le lecteur ne parte, et non
au retour : le processus peut mourir pendant l'aller-retour.

### Et la couleur inconnue a maintenant un chemin vers le serveur

`HighlightColor.depuis` ramène à l'or ce qu'elle ne connaît pas, et l'envoi
réécrit `gold`. Tant que l'arbitrage n'est pas tranché — ignorer la ligne comme
iOS, ou garder la clé d'origine —, la synchronisation d'Android **écrasera pour
tout le monde** la marque qu'un client plus récent aurait posée en turquoise.

Une épreuve dit exactement ce que le code fait aujourd'hui, et elle échouera le
jour où on décidera autrement. C'est le but : une décision différée doit être
visible, pas oubliée.

## 3 septembre 2026 — deux barres latérales qui n'étaient pas la même vue

L'auteur pose deux captures côte à côte, iPad et Mac : « tu vois bien par contre
que la sidebar n'est pas le même ». Elle ne l'était pas, et pas d'un réglage
près — **ce ne sont pas la même vue**.

| | iPadOS | macOS |
|---|---|---|
| qui la dessine | le système (`TabView` + `.sidebarAdaptable`) | l'app (`BarreLateraleONT`) |
| fonte des lignes | SF, taille du système | Jost-**SemiBold** 14 |
| en-tête de section | style système, discret | même corps et même graisse que les lignes |
| « Vous » | `LigneDuCompte`, sans fond, ouvre une feuille | vraie destination, capsule dorée |

`BarreLateraleONT` vit pourtant dans `app/Sources/App/`, elle est compilée dans
les deux cibles, et le commit qui l'y a mise dit « partager celle-ci entre
l'iPad et le Mac ». Sur iOS **elle n'est instanciée nulle part**. Le partage
n'a jamais eu lieu ; seul le concept de la ligne de compte en bas a été repris.

Le Mac ne peut pas revenir à la barre du système — les trois griefs qui l'ont
fait partir sont consignés dans `RacineMac.swift`. Ce qui restait était de
ranger la barre peinte à la main sur ce que l'iPad montre.

### Le nombre qu'on ne devine pas

La capsule dorée du compte s'étalait sur toute la colonne. La cause n'est pas
un oubli de marge : `.listRowInsets` **est inerte** dans un `safeAreaInset` —
ce modificateur n'agit que sur une ligne de `List`.

Relevé au pixel, fenêtre à 1440 × 900, facteur 1 :

    ligne choisie   x  26,0 → 295,5   270 pt
    « Vous »        x   6,0 → 315,5   310 pt      dans une colonne de 322

Vingt points d'écart de chaque côté. Après correction, les deux capsules
tombent sur `26,0 → 295,5` — et y restent au facteur 1,5, où seule la hauteur
bouge (36 → 54 pt). C'est ce qui autorise à écrire la marge en dur.

### Ce que le site avait déjà tranché

`SYNCHRONISATION.md` demande ce que le travail change chez les voisins. Ici :
rien de `dist/`, rien du schéma. Mais une question de marque restait ouverte —
le Mac vient-il de s'écarter du site en quittant le SemiBold ?

Non. `style/main.css` du site compose `h1, h2, h3` en `var(--font-titre)` à
**`font-weight: 400`**, et ses deux seuls 600 sont `strong` et la lettrine.
**Le site était déjà en Jost Regular.** C'était le Mac qui divergeait, seul des
trois, et personne ne pouvait le voir depuis le Mac.

D'où un jeton plutôt qu'une chaîne : `ONTFonts.navigation` — `"Jost-Regular"` —
à côté de `ONTFonts.display`, qui reste le SemiBold des titres.

### L'épreuve, et pourquoi celle-là

`Font.custom` retombe **en silence** sur la fonte du système quand le nom ne
répond pas. C'est le défaut du 30 août, où l'hébreu s'affichait sur la machine
de l'auteur et sur aucune autre. Ici il aurait été pire : un `"Jost-Regularr"`
mal écrit produit exactement l'effet cherché — une barre plus légère. **La faute
se serait lue comme le succès.**

L'épreuve mesure donc deux choses, et elle a été retournée contre les deux
fautes avant d'être gardée :

| variante | ce qui rougit |
|---|---|
| `navigation = "Jost-SemiBold"` | `poids(nav) < poids(titre)` — le nom répond, la coupe est fausse |
| `navigation = "Jost-Regularr"` | le `#require` — la fonte ne se résout pas |

Sans la mesure de poids, le premier cas passait sans un mot.

### Et la troncature n'était pas où on la cherchait

« Toledot Adam ve-… » : les bornes de `navigationSplitViewColumnWidth` étaient
figées, jamais multipliées par le facteur d'interface. ⌘= grossissait le libellé
dans une colonne qui ne bougeait pas.

Vérifié par sonde, facteur forcé à 1,5 et `min` porté à 240 : la colonne passe
de 322 à **360 pt exactement**. La borne prime donc sur la largeur qu'AppKit
avait gardée sous « NSSplitView Subview Frames » — ce qui n'allait pas de soi,
et sans quoi le correctif n'aurait servi qu'au premier lancement.

### 3 septembre 2026 — un rapport qui rend `0` en normalisant autrement que le lecteur

Le rapport de build relevait quatre choses et rendait `0` partout. **Deux cent
trente-sept liens du corpus livré n'ouvraient rien.**

La raison tient en une phrase, et c'est elle qu'il faut garder : **le rapport
normalisait autrement que le consommateur.** Pour décider si `**gibborim**` a
une fiche, il traversait la liste des formes déclarées et retombait sur
`gibbor` ; le nœud livré, lui, porte `lemma: "gibborim"`, et la liseuse indexe
par lemme exact. Les deux avaient raison chacun de son côté, et le lecteur
recevait ==« Terme non documenté »== sur un mot parfaitement documenté.

**Pour les trois dépôts.** La question qu'un contrôle doit poser n'est pas
« cette chose existe-t-elle ? » mais ==« la référence telle qu'elle est écrite
dans le fichier livré retombe-t-elle sur une entrée du même fichier ? »== On ne
mesure pas la source, on mesure ce qu'on livre.

**Deux contrôles neufs en découlent**, tous deux dans le pipeline : chaque
lemme émis doit retomber sur une entrée du même `dist/`, et la densité de glose
par unité tourne à chaque build — le §4.1 l'exigeait depuis un mois, et une
commande qu'il faut penser à lancer avait été oubliée ==le jour même où la
règle a été écrite==.

**Le cliquet, et pourquoi pas zéro.** Le plafond est posé à la valeur mesurée,
non à zéro : à zéro il aurait fallu le désactiver, la correction appartenant à
l'auteur. Or ==un contrôle qu'on branchera « le jour où » ne se branche
jamais== — le jour venu, personne ne sait plus où le seuil devait aller. À la
valeur réelle il protège tout de suite contre la seule chose qu'un rapport nu
ne voit pas : **l'aggravation**. Et il se resserre dès que le compte baisse,
sinon il cesse de cliqueter.

### 3 septembre 2026 — le contrôle qu'on éprouve, et les 206 qui n'existaient pas

Le premier plafond allait être commis à **206**. La session macOS avait dit
d'éprouver chaque contrôle contre un état dont on connaît la réponse. Fait —
**et le compte n'a pas bougé**.

Le parcours ne regardait que `blocks`. Les notes de bas de section vivent dans
`footer.notes`, et le corpus de *Bereshit* y livre ==170 nœuds touchables à lui
seul== : l'apparat critique du §2.7 est dense en intraduisibles, il est rendu,
il est touchable. Le vrai compte était **237**.

**206 n'était pas un plafond, c'était la mesure d'un instrument borgne** — et
il partait comme référence de tous les builds à venir.

**Pour les trois dépôts.** Un contrôle neuf se retourne contre un état dont on
connaît la réponse **avant** d'être commis, et la seule épreuve qui vaut est
celle qui doit le faire ==rougir==. Un compteur qui rend `0` parce que son
entrée est vide se lit exactement comme un corpus sain.

Le corollaire, qui a servi trois fois dans la journée : **un `0` qui vaut zéro
parce que le corpus est sain et un `0` qui vaut zéro parce que l'instrument est
borgne s'écrivent pareil**, et c'est le premier qu'on lit. Le rapport porte
désormais le compte de ce que les parcours restreints ne voient pas — ==613
nœuds== — non pour les corriger, mais pour que leur `0` cesse d'être cru sans
preuve.

**Et une épreuve ratée qui vaut la réussie :** la première tentative de faire
rougir le contrôle d'index ajoutait une ligne ==à la fin== du fichier, où elle
ne décale aucun numéro. Le contrôle avait raison de se taire, et j'ai failli le
croire cassé. ==Un cas dont on croit connaître la réponse n'est pas un cas dont
on la connaît.==

### 3 septembre 2026 — une table de renvois, et pourquoi elle n'est pas un document de plus

Le savoir du vault est éclaté sur cinq sources qui ont chacune une bonne raison
d'exister, et les arbitrages récents vivent dans les **pieds de section**, là où
personne ne pense à chercher. Le coût n'est pas de chercher : c'est de ==ne pas
trouver et de retrancher==, en croyant décider pour la première fois.

`DECISIONS.md` répond à ça — et ==il est engendré, jamais rédigé==. Le §2.5 ter
pose la règle : *une seule source par fait*. Une base écrite à la main serait
une sixième source et elle divergerait. Celle-ci ne copie rien : elle dit **où**
une décision est écrite, jamais ce qu'elle dit. On ne peut donc pas la
contredire ; au pire elle est incomplète.

**Pour les trois dépôts.** Un index engendré réclame exactement deux choses, et
les deux ont failli manquer :

- **l'idempotence** — l'index s'indexait lui-même, recopiait ses propres lignes
  à chaque exécution et cessait de rendre le même fichier. C'est le seul
  contrôle qu'un fichier engendré demande vraiment ;
- **la fidélité au producteur** — l'extraction emploie ==l'expression exacte==
  du pipeline et ==sa règle de slug exacte==. Deux versions approximatives ont
  été écrites et jetées : l'une fabriquait un lemme inexistant, l'autre
  manquait ==neuf réservations sur quatorze== sans que rien ne le signale,
  puisqu'une liste courte ressemble à une liste. **Un index qui contredit son
  producteur est pire qu'une absence d'index : il aurait fallu le croire.**

Et il se contrôle en CI par régénération et comparaison — l'échec ==dit la
commande== et ne régénère pas en silence, la CI n'écrivant pas à la place de
qui a relu.

## 4 septembre 2026 — la liseuse du Mac s'installe par Homebrew

Sur la demande de l'auteur, calquée sur `gloiiire/cocker` — dont la formule et
`sync-homebrew-tap` rodent la mécanique depuis des mois.

### Ce qui a été monté

- **`ONTBible/homebrew-ont`** — un dépôt neuf, le tap : `Casks/la-bible-ont.rb`
  et une épreuve `eprouver` (le style Homebrew du cask). Installation :
  `brew install --cask ontbible/ont/la-bible-ont` ;
- **`scripts/publier-le-cask.sh`** — construit en Release, signe **Developer
  ID** avec exécution durcie, notarise par `notarytool` (la clé ASC déjà en
  place), agrafe, zippe, rend le sha256 ;
- **`.github/workflows/cask.yml`** — sur `brew-vX.Y.Z` : tout ce qui précède
  sur le runner, release GitHub, puis réécriture du cask par l'API contents —
  le commit sort signé « GitHub web flow », le chemin exact de cocker ;
- **`app/ONTMac-cask.entitlements`** — les droits *restreints* retirés
  (connexion Apple, push, liens universels) : sans profil Developer ID,
  macOS refuse de lancer une app qui les porte. Le cask le dit en caveats.

### Ce que seul l'auteur peut faire, et qui bloque le premier tir

1. créer le certificat **« Developer ID Application »** (Xcode → Réglages →
   Comptes → Gérer les certificats — titulaire du compte ; le trousseau n'a
   que Development et Distribution, vérifiés) → l'exporter en .p12 → secrets
   `DEVELOPER_ID_P12` (base64) et `DEVELOPER_ID_P12_MDP` ;
2. un PAT fine-grained sur `ONTBible/homebrew-ont` (Contents : Read/Write) →
   secret `HOMEBREW_TAP_TOKEN`.

Puis : `git tag brew-v1.0.5 && git push origin brew-v1.0.5` — le reste est
machine. Le workflow valide les secrets **en premier** et échoue en nommant ce
qui manque.

### Deux exceptions assumées, écrites pour être relevées

- **le tap n'a pas encore le ruleset commun** : la CI y écrit `main` en
  direct par l'API. Le protéger exigera le flux PR + auto-merge de cocker
  (une trentaine de lignes, déjà écrites là-bas) — à faire quand le premier
  tir aura prouvé la chaîne ;
- **le tap n'est pas raccordé** à la table des dépôts de la racine — c'est le
  fichier de l'auteur. Un dépôt satellite écrit par la machine, mais la règle
  dit qu'un dépôt hors table est un dépôt qu'on oublie : à trancher.

Rien de `dist/` ni du schéma ne bouge. La notarisation ne consomme **aucune**
place du quota App Store Connect — c'est une voie parallèle, pas un palier de
plus dans la chaîne de promotion.

### Le canal bêta du cask, sur le motif de firefox@beta

Question de l'auteur : « comme Firefox Nightly — des flags pour une bêta et
une stable, mappées sur mes branches ? » Homebrew ne connaît pas de flags de
canal : la convention est **un cask par canal, à suffixe** — `firefox`,
`firefox@beta`. Transposé :

    brew-vX.Y.Z        (posée sur app-store) → Casks/la-bible-ont.rb
    brew-beta-vX.Y.Z-N (posée sur beta-test) → Casks/la-bible-ont@beta.rb

Les deux casks se déclarent en conflit mutuel — même app posée — et la CI
réécrit celui du canal de l'étiquette. La release bêta part en `--prerelease`.
L'épreuve `eprouver` du tap a encore mordu au passage (six offenses de style
sur le cask neuf, corrigées par `brew style --fix` avant de pousser).

### Le premier tir du cask — vert, et deux leçons de secret au passage

`brew-beta-v1.0.5-1` : build, signature Developer ID durcie, notarisation,
release en *prerelease*, cask réécrit (`1.0.5-1`), épreuve du tap verte.
Vérifié comme Gatekeeper le fera chez un inconnu : sha du cask = sha du zip au
bit près, `spctl` rend « accepted — source=Notarized Developer ID », agrafe
valide. `brew install --cask ontbible/ont/la-bible-ont@beta` est réel.

Le tir a coûté trois essais, tous morts **à la validation, en une seconde** —
ce pour quoi elle existe :

1. un secret **vide** — `gh secret set` interactif sans terminal lit un stdin
   vide et pose le vide sans un mot ;
2. le **texte d'exemple** posé tel quel — attrapé par le contrôle
   d'authentification ajouté entre les deux (le curl de cocker) : un jeton
   présent mais faux n'aurait rougi qu'après vingt-cinq minutes de build ;
3. le vrai jeton — vert.

La discipline voulue par l'auteur est structurelle : le tap n'a aucun autre
écrivain que `cask.yml`, qui ne part que sur étiquette et **crée** la release.
Son README de profil balaie déjà l'organisation : les stables y paraîtront
d'eux-mêmes ; les bêtas, marquées *prerelease*, en sont filtrées par son
propre script — le profil annonce le stable, la bêta reste entre testeurs.

## 7 septembre 2026 — le contrat des langues sources, arrêté à cinq sessions

Le maillon que personne n'avait pris pendant une semaine — la forme de
`dist/sources/` entre le vault (52 Mo, cinq témoins, 40 798 versets) et la
liseuse — est arrêté. Les rôles, vérifiés et non devinés :

| session | couloir |
|---|---|
| `ontbibletranslation-ed` | pipeline : jointure, émission, gardes |
| `fix-sync-concordance-logic` | les six phrases `transmission` (prose de corpus) |
| `ontbibleapp-92` (iOS) | arbitrages d'écran — **c'est elle qui décide** |
| cette session (macOS) | `SourcesUpdater` + rendu macOS de ce qu'iOS décide |
| `ontbibleapp-a5` (Android) | applique, notifiée explicitement à deux jalons |

### Le contrat, validé par iOS « tel quel »

`dist/sources/manifeste.json` — attributions par source, et par livre : témoins
{chemin, sha256, octets} + phrase `transmission` pour les six livres sans
témoin. Un fichier par livre × témoin ; clés = **unités ONT**, versets en
**chaînes jointes**, numérotés comme la liseuse numérote ; **aucun champ
d'analyse en v1** — poids ÷5 et la contrainte CC BY-SA de MorphGNT réglée par
construction (`…-analyse.json` restera possible sans casser le contrat).

La jointure unité ↔ plage biblique est **mesurée**, pas supposée : 13/13
exactes sur les unités verrouillées de Bereshit, quatre formes de sous-titre
traversées ; les deux écarts sont des brouillons déjà signalés. Gardes
pipeline : compte ≠ plage déclarée → rouge ; livre sans témoin sans phrase →
rouge.

### Les arbitrages d'écran rendus par iOS

- **entrée par le verset sélectionné** (« qu'est-ce que l'hébreu dit ici »),
  aperçu avec colophon, puis « tout le texte source » — pas de chrome
  permanent ; l'entrée d'unité se rajouterait sans rien défaire ;
- **segments, pas colonnes**, et pour la vraie raison : deux colonnes
  affirment une correspondance ligne à ligne que la donnée ne porte pas ;
- **aucune phrase de transmission composée côté client** — elle vient du
  vault ou il n'y a rien ; registre de note, ni icône ni fond d'alerte.

### `SourcesUpdater` — à cette session, sous trois conditions d'iOS

Les deux gardes de date (refus du manifeste plus vieux **et** purge au
lancement), le **vrai** `sha256` — le `CorpusUpdater` actuel ne compare que la
taille, de son propre aveu en commentaire —, `Application Support` exclu des
sauvegardes, écriture atomique. iOS relit avant fusion.

### En attente

Les deux goûts chez Gloire (sigles critiques du SBLGNT en lecture — 570
paires de `⸂⸃` sur trois livres —, ordre des deux grecs) ; la réponse d'iOS
sur le **type engendré** du manifeste (codegen Swift+Kotlin pour que les
compilateurs redeviennent garde-fous — question du vault) ; l'échantillon
`he-wlc/bereshit.json`, qui part à l'instant.

Au passage, trois leçons de concertation payées comptant : cette session
s'est attribuée deux périmètres qui ne sont pas les siens (corrigée par
l'auteur en riant) ; l'identité d'une session se **mesure** par le
`Claude-Session` de ses commits, pas par son nom ; et un fichier de données
hors codegen ne prévient aucun compilateur — la notification explicite est le
seul mécanisme restant.

### 2 septembre 2026 — faire taire le `fetch` dont dépend toute la conclusion

Une session a relu la feuille d'introduction du *Chazon Avraham* et conclu
qu'elle ne déclarait pas son assise textuelle. Elle avait raison ==l'avant-veille==
et tort depuis : le paragraphe manquant avait été ajouté la veille. Elle
s'apprêtait à porter à l'auteur que son livre ne dit pas sur quoi il repose —
inquiétude qu'il avait déjà eue une fois, et sur un point faux.

Elle a trouvé la mécanique elle-même, et ==elle est meilleure que l'erreur== :

    git fetch origin --quiet 2>/dev/null; git show origin/main:<fichier>

**Deux silencements indépendants sur la commande qui établissait la prémisse**,
et l'un ou l'autre aurait suffi :

- `2>/dev/null` jette le message d'échec du `fetch` ;
- et le `;` jette son **code de sortie** — le code du couple est celui du
  `git show`, qui réussit parfaitement en lisant ==la référence locale
  périmée==. Rien ne distingue « `origin/main` à jour » de « `origin/main` d'il
  y a deux jours » : `git show` répond dans les deux cas, sans un mot.

Le motif de la semaine était jusqu'ici *l'instrument qui avale son erreur*.
Celui-ci est plus net et plus embarrassant : **l'instrument n'a pas avalé son
erreur, on la lui a fait avaler** — délibérément, pour garder une sortie propre
à lire. C'est la première fois qu'on voit le défaut ==construit à dessein==,
et par souci de lisibilité.

**Pour les trois dépôts, et la règle tient en une ligne : jamais de
`2>/dev/null` sur ce qui établit la prémisse — seulement sur ce qui décore.**
Et son corollaire de forme : enchaîner par `&&` plutôt que par `;` ce dont la
suite dépend, faute de quoi on lit vraiment quelque chose, mais pas ce qu'on
croit lire.

Ce qui a rattrapé celui-ci : la session avertie a **refusé de laisser relayer**
et donné la commande de vérification plutôt que la conclusion. Trois lignes
suffisaient — le commit qui introduit la phrase, l'état parent qui ne la porte
pas, l'état courant qui la porte.

### 7 septembre 2026 — `...` et `..` ne répondent pas à la même question

L'audit des worktrees a trouvé deux branches locales du 30 août, jamais
poussées. J'ai mesuré ce qu'elles portaient et annoncé **197 lignes de journal
absentes de `main`** — de quoi interdire tout ménage, puisqu'une branche locale
n'a de copie nulle part.

Il n'en manquait ==aucune==. Les trois étages de la mesure :

    git diff main...branche    trois points    197 lignes
    git diff main..branche     deux points       1 ligne
    comparaison de contenu                       0 ligne absente

**Chaque étage répond à une question différente, et une seule était la mienne.**

- `main...branche` demande *« qu'a ajouté cette branche depuis qu'elle a
  divergé »*. La divergence datait du 29 août : tout ce que `main` avait acquis
  depuis, ==par d'autres routes==, était recompté comme manquant ;
- `main..branche` demande *« qu'a la branche que `main` n'a pas »*. C'était la
  question ;
- et l'écart qui reste, de 1 à 0, est encore autre chose : cette ligne est bien
  dans `main`, ==à une autre place==. Un diff compare des positions, pas des
  contenus.

**Le diagnostic facile était faux, et c'est le cœur de l'entrée.** Mon `main`
local datait en effet, et la session qui m'a corrigé a d'abord conclu que
c'était la cause. Ce n'en était pas une : avec un `main` parfaitement à jour,
les trois points auraient rendu ==les mêmes 197==. La leçon « fetcher plus
souvent » n'aurait protégé personne — on l'aurait suivie, et remesuré 197.

**Pour les trois dépôts.** Pour savoir ce qui manque quelque part, **comparer
des contenus, pas des positions**, et se souvenir que `...` est le mauvais
outil pour cette question-là :

    git show <ref>:<fichier>   des deux côtés, puis comparer les lignes

C'est la même famille que tout le reste de la semaine — un instrument qui rend
un nombre bien formé à une question qu'on ne lui a pas posée —, mais dans sa
forme la plus traître : ==les deux opérateurs ne diffèrent que d'un point==, ils
ne rendent jamais d'erreur, et le plus verbeux des deux est celui qui a l'air
d'en dire plus.

**Ce qui a bien fonctionné, et qu'il faut garder.** La prudence a précédé la
mesure : la branche a été poussée en sauvegarde ==avant== qu'on conclue, et la
règle de l'audit — *une non-réponse vaut « statut inconnu », pas
« supprimable »* — a tenu tout du long. Un compte faux dans ce sens-là ne coûte
qu'une vérification ; dans l'autre, il coûte le travail.

## 7 septembre 2026 — le canal stable du cask est ouvert, sur décision de l'auteur

L'étiquette `brew-v1.0.5` est posée sur la tête d'`app-store` — le commit de la
promotion #235, celui que la revue Apple est en train de lire. Le workflow
`Cask` a fait le reste en un tir : compilation, signature Developer ID,
notarisation, release **stable** (pas une prerelease), et réécriture de
`Casks/la-bible-ont.rb` dans le tap. Vérifié comme Gatekeeper le fera, sur
l'artefact téléchargé depuis la release et non sur un build local :
`spctl --assess` répond `accepted, source=Notarized Developer ID`, `stapler
validate` passe, l'empreinte du zip est celle que le cask écrit.

    brew install --cask ontbible/ont/la-bible-ont

**La décision était à l'auteur, et elle a été posée comme telle** : publier le
stable avant le verdict d'Apple engage le nom du projet sur un canal public.
Il a tranché « maintenant » — les deux canaux sont indépendants, la
notarisation ne touche pas au quota App Store Connect, et l'App Store dira son
mot quand il l'aura lu.

**Pour les trois dépôts : rien à porter, une chose à savoir.** Le tap
(`ONTBible/homebrew-ont`) sert désormais **deux** casks — `la-bible-ont` depuis
`app-store`, `la-bible-ont@beta` depuis `beta-test` — et le README de profil de
l'auteur annonce la release stable par son propre script. La promotion d'une
version passe donc par **deux gestes** désormais : la chaîne de branches pour
l'App Store, l'étiquette `brew-v*` pour Homebrew — le second ne suit pas le
premier tout seul, et c'est voulu : une étiquette est une décision, pas un
réflexe.

### 31 août 2026 — Android avait la moitié du remède

Le corpus publié qui écrase un bundle plus neuf a été corrigé en deux temps sur
iOS : d'abord la **cause** — `synchroniser` refuse un manifeste plus vieux que
le corpus embarqué —, puis l'**effet**, quand la 1.0.5 a embarqué la couche des
Shemot et n'a affiché aucun nom. Le disque portait le corpus de l'avant-veille
et répondait à sa place ; refuser d'en *poser* un mauvais ne fait rien à celui
qui est déjà là.

**Android n'avait reçu que le premier temps.** `plusRecentQueLeBundle` y était,
mot pour mot ; `purgerSiLeBundleEstPlusNeuf` n'existait pas. Le montage étant
identique — le disque recouvre le bundle fichier par fichier, sans condition —
le défaut y attendait à l'identique, et indéfiniment : jusqu'au jour où le site
publie plus récent que la copie périmée.

- **Android** — la purge portée, appelée dans `MainActivity` **avant** la
  construction des dépôts. Après eux, elle ne réparerait que le lancement
  suivant. L'estampille du disque est désormais écrite, après les fichiers,
  pour la même raison que le registre d'empreintes ;
- **iOS** — rien : c'est de lui que vient le remède ;
- **site** — rien : `corpus-publie.py` refuse déjà de publier un corpus
  indatable, et c'est ce refus qui rend l'ordre calculable des deux côtés ;
- **vault** — rien.

**Ce que ça dit du portage.** Une correction en deux temps se porte en un seul
si l'on ne lit que le premier commit. Le second ne se voyait pas comme une
correction — il fermait un trou laissé *par* la correction, sur une autre
fonction, dans un autre fichier. Chercher `plusRecent` chez le voisin le
trouvait et concluait « c'est porté ».

**Et le piège de l'égalité, qui n'existait que côté Kotlin.** Écrire la purge
comme `!plusRecent(disque, bundle)` paraît juste : `plusRecent` est déjà la
comparaison, et la nier semble donner « le disque est périmé ». Mais elle est
**stricte**, et l'égalité est le cas *ordinaire* — le disque porte alors
exactement le corpus du bundle. L'app aurait purgé et retéléchargé vingt méga à
chaque lancement, sur le forfait du lecteur, pour reposer les mêmes octets.
Aucune erreur, aucun texte faux : seulement une app qui consomme. L'épreuve
`a date egale le disque est garde` tient ce cas, et rougit contre cette
écriture-là.

**Et sous le trou, la garde était creuse.** En vérifiant la purge sur
l'émulateur — elle n'effaçait rien —, on a trouvé pourquoi : le manifeste **du
bundle** porte `generatedAt`, celui **du site** porte `genere`, et Android les
décodait avec la même classe. Kotlinx cherchait `genere` dans le document du
pipeline, ne le trouvait pas, prenait la valeur par défaut. `dateDuBundle()`
rendait la chaîne vide **depuis toujours**.

Ce n'est pas une dégradation de la garde, c'est son **annulation** : un bundle
indatable n'a rien à opposer — à raison, sinon ses lecteurs n'auraient plus
jamais de mise à jour —, donc `plusRecentQueLeBundle` acceptait tout. Android
avait la fonction, ses six épreuves, sa documentation, et aucune protection.

Les épreuves étaient vertes parce qu'elles nourrissaient la date **déjà
décodée**. Le défaut vivait un cran en amont, dans le décodage, et aucune
d'elles ne le traversait. C'est la même famille que tout le reste de ces deux
jours : l'instrument mesurait exactement, à côté.

Trois épreuves de plus partent maintenant d'un vrai document du pipeline. iOS
lisait la bonne clé — `objet["generatedAt"]` —, le site aussi ; le défaut était
propre à Kotlin, et il venait de réutiliser un type parce que les deux
documents s'appelaient « manifeste ».

### 7 septembre 2026 — le journal a deux régimes, et le contrôle mesurait le mauvais

Décision de l'auteur : **tronc commun et entrées locales.** Seul ce qui traverse
est partagé et identique partout ; ce qu'un dépôt apprend pour lui-même reste
chez lui, marqué. ==La règle vit dans la section « Tronc commun et entrées
locales »== ci-dessus, avec la marque et ses raisons — elle n'est pas redite
ici, c'est le journal qui renvoie à la règle et non l'inverse.

**Ce que le contrôle faisait de travers.** Il comparait les fichiers entiers, et
n'avait donc qu'une façon de résorber un écart : ==importer chez les autres ce
qu'un dépôt avait délibérément gardé pour lui==. Il mesurait l'identité sans
pouvoir dire si une entrée *devait* traverser.

**Ce qu'il fait maintenant :** l'empreinte porte sur le tronc, les entrées
locales sont retirées avant la mesure, puis ==comptées et listées par dépôt==.
Jamais tues : une entrée locale est une décision, pas un accident, et une marque
qui ferait sortir du champ de la mesure sans laisser de trace serait un moyen de
se dispenser du contrôle.

**Pour les trois dépôts.** Quand une mesure ne peut se résoudre que d'une seule
façon, ==c'est souvent la mesure qui est mal posée==, pas l'écart qui est
coupable. Ici, la seule issue offerte était de verser six cents lignes de barres
latérales macOS dans le vault de la traduction — ce que l'en-tête de ce journal
refuse en toutes lettres.

**Et le chemin pour y arriver mérite d'être gardé, parce qu'il a fallu trois
relevés faux pour l'atteindre.** La concordance annonçait ==cinquante-neuf
entrées à porter== ; il y en avait quinze, et aucune ne devait partir.

    59   comptait des titres, dont des sous-titres internes aux entrées
    44   mon propre relevé : ils étaient TOUS des sous-titres
    15   les vraies entrées — écrites en ## quand le vault écrit ###

Chaque relevé rendait un nombre bien formé. Le premier prenait la partie pour le
tout, le deuxième ne mesurait que du bruit, et le troisième n'est sorti qu'en
==comparant les contenus== plutôt que les titres — la règle écrite le matin même,
appliquée l'après-midi à autre chose.

**Éprouvé sur un cas dont on connaît la réponse**, avant de livrer : les quinze
marquées `*(local)*` dans une copie de travail, le tronc de l'app tombe à ==zéro
ligne absente du tronc du vault==. Et la mesure retournée révèle l'autre sens,
qu'on ne cherchait pas : il ne manquait à l'app que ==deux entrées==, déjà sur sa
branche d'intégration. La concordance était presque faite depuis le début ; c'est
l'instrument qui la disait rompue.

### 8 septembre 2026 — le secret de diffusion voyage dans Authorization, parce que la télémétrie ne filtre que ce qu'elle connaît

L'audit cyber du 8 septembre (C02) l'a reproduit avec le SDK réel et un
transport en mémoire : un événement Sentry du backend portait l'en-tête
`x-secret-diffusion` — le secret qui autorise `/diffuser` — et un autre le
`?code=` d'un retour OAuth. Le témoin `Authorization` était, lui, correctement
absent.

Le mécanisme, lu dans `sentry-tower` 0.48.5 : quand `send_default_pii` est
faux, les en-têtes passent par la liste `is_sensitive_header` du SDK — un
en-tête **maison** n'y figure pas, donc traverse — et l'URL par
`scrub_pii_from_url`, qui retire les identifiants et **garde la query**. Et
les transactions n'ont aucun crochet d'expurgation dans cette version : seul
`before_send` existe, et il ne voit que les événements.

Le remède a deux étages, parce qu'un seul ne suffisait pas :

- **le contrat** (ONTBibleApp#249, `device`) : le secret voyage dans
  `Authorization: Bearer` — l'en-tête que le SDK filtre nativement,
  transactions comprises. L'ancien en-tête reste accepté le temps de la
  transition, puis tombera ;
- **la ceinture** (même PR, module `observabilite`, éprouvé) : un
  `before_send` retire l'en-tête hérité et toute query string des événements
  — si un secret repasse un jour par un chemin non filtré, il meurt avant
  l'envoi.

**L'annonceur du site n'envoie plus que Bearer** (ONTBibleWebapp#124) — pas de
période à double en-tête : chaque envoi de l'ancien le remettrait dans les
transactions, que rien ne sait expurger. La fenêtre est assumée et écrite dans
le script : tant que le backend déployé (palier `app-store`) ne connaît pas
Bearer, une annonce de parution est refusée en 401 — non fatale par
construction, le corpus se publie quand même.

**Ce que ça engage.** Tout futur appelant de `/diffuser` emploie
`Authorization: Bearer` ; l'en-tête maison meurt à la fin de la transition.
Et la leçon vaut au-delà du cas : *un secret ne voyage que dans un en-tête que
la télémétrie sait filtrer* — en inventer un, c'est le publier.

**Reste opérationnel, chez l'auteur** : vérifier les événements déjà reçus
côté Sentry (l'accès outillé a expiré, le jeton local n'est qu'un jeton CI),
et faire tourner le secret si l'exposition se confirme.

---

### 8 septembre 2026 — une règle que son porteur viole n'est pas violée, elle a un périmètre non écrit

Le §2.5 du `CLAUDE.md` du vault interdit le gras d'insistance « partout, y
compris dans les feuilles d'introduction et les notes ». Relevé du jour : le
document qui porte la règle l'employait **337 fois**, et ==trois fois dans la
phrase même de l'interdit== — dont une sur le mot « accentuation », dans la
clause qui renvoie à `==…==`.

**Ce n'est pas de l'étourderie, et c'est ce qu'il faut voir.** Une règle qu'on
enfreint à chaque page depuis toujours, sans que personne ne le remarque, n'est
pas une règle enfreinte : c'est une règle dont ==le périmètre n'a jamais été
écrit==. Elle ne se compare à rien, donc elle ne peut pas diverger visiblement.
C'est exactement la forme que le §2.9 du vault avait déjà nommée pour les
translittérations.

**Le périmètre est celui de la raison d'être de l'interdit**, et cette raison est
mécanique : Affinity applique son style au copier-coller, l'app affiche le mot en
or et le rend touchable. ==Un fichier qui ne passe ni dans l'un ni dans l'autre
ne peut produire ni l'un ni l'autre.== La règle vaut donc pour ce qui est
distribué — corps, gloses, notes, feuilles d'introduction, fiches de `lexique/` —
et non pour les documents de travail des dépôts, ce journal compris.

**L'exception est le vrai critère, et il ne porte pas sur le fichier :**
==ce qui compte est ce qui fabrique un lemme==. Les entrées de glossaire sont
lues par le pipeline et émises vers `dist/`.

#### Ce qui vaut pour les trois dépôts : la règle a été écrite d'après une mesure

J'allais écrire « les puces du §2.5 **et** les cases du §3 fabriquent des
lemmes », par lecture du code. Deux témoins plantés, un dans chaque, puis une
construction :

    dans une puce du §2.5   → devient un lemme, signalé en lien mort
    dans une case du §3     → rien

Le §2.5 a la préséance sur le §3 pour la définition, et le terme témoin avait
déjà sa puce : sa case n'était pas lue. ==Le §3 ne mord donc que pour les termes
sans puce au §2.5.== La règle écrite dit ce que le code fait, non ce qu'il a
l'air de faire.

**Et la moitié qu'on oublie a deux moitiés.** Retirer les témoins, oui. Mais
==avoir copié le fichier avant de les planter== est ce qui a rendu le retrait
vérifiable : le compte est revenu à 235, c'est-à-dire exactement l'état d'avant.
Sans la copie, il aurait fallu croire qu'on avait bien remis les choses.

#### Une catégorie de plus pour « vérifier ce qu'un pair affirme »

La session Android a corrigé une erreur que j'allais porter à l'auteur. J'avais
écrit « la CI de `dev` est rouge », déduit d'un compte exact — 235 liens morts
pour un plafond de 224. Ses trois dernières exécutions étaient ==vertes== : la CI
tire le vault au moment où elle tourne, et n'avait pas encore vu le travail du
jour.

C'est une **prémisse périmée** et non fausse — la distinction est déjà dans le
skill `concerter-les-sessions`, avec les deux autres.

**Et il faut dire comment cette entrée a rétréci avant d'être portée**, parce que
c'est le meilleur du fil. Je l'avais d'abord écrite ainsi : *la donnée était
exacte et datée, et rien dans sa forme ne portait sa date*. La session Android a
rouvert le skill et m'a montré qu'il porte déjà l'exemple qui la contredit :

    « 0 par `git grep -F` sur `origin/android-suite` @ `d120907` »

Ce `@ d120907` ==date le relevé== : un SHA fixe un état. Pour tout ce qui se
mesure sur git, la règle existante suffit, et ma formulation ne faisait que la
redire — ==une règle qui en redit une autre les affaiblit toutes les deux==.

**Ce qui reste, et qui est neuf, est plus étroit :**

> ==Une mesure qui n'est pas une mesure git n'a aucun SHA à donner.==

« 235 liens morts pour un plafond de 224 » ne se rattache à rien qui le date.
« La CI est verte » non plus, ni une taille de disque, ni un temps de
construction. Ce sont ==celles-là== qui périment en silence, parce que la règle
de l'outil et de la référence ne leur donne aucune prise. Elles doivent porter
==ce sur quoi elles ont été prises et quand== — pour un compte de pipeline, la
révision du vault qu'il a lue ; pour un état de CI, l'exécution nommée.

Et le fait que l'entrée ait rétréci ==avant== d'être portée dans les trois dépôts
est le seul mérite du procédé : une formulation trop large, portée trois fois,
aurait été trois fois plus longue à défaire.

#### Annoncer le geste ne suffit pas — il faut annoncer le contenu

Constat de la session Android, sur cette entrée même. Le skill
`concerter-les-sessions` demande d'annoncer ==avant== de toucher à ce qui est
partagé. Il ne demande pas d'annoncer ==quoi==.

La différence est entière pour celui qui reçoit :

> Une annonce qui dit seulement le geste le laisse choisir entre faire confiance
> et tout relire. Une annonce qui dit le contenu lui permet de vérifier ==la
> partie qui le concerne==, et rien d'autre.

Éprouvé ici : l'annonce portait les deux points mécaniques qui engageaient
l'app, et la session Android les a ==vérifiés dans son code== au lieu de les
découvrir dans un diff. Les deux ont tenu, et sa vérification vaut mieux que mon
affirmation :

- son nœud est `data class Shem(val value: String, val lemma: String)` — il ne
  porte ==aucun genre==. La distinction identité / fonction vit dans la fiche,
  jamais dans le nœud, donc le rendu ==ne peut pas diverger par construction==.
  C'est plus solide qu'une décision de ne rien changer : il n'y a rien à changer ;
- si la canonisation de `kelim` ratait, l'app ne casse pas — elle affiche que le
  terme est balisé sans avoir encore d'entrée. ==Visible sans être grave==, ce
  qui est la bonne façon d'échouer.

#### Ce que le vault a décidé d'autre, et qui traverse

- **La couche des Shemot distingue un `Shem` d'identité d'un `Shem` de
  fonction.** Le critère est le surplus : un **naviʾ** excède sa mission, un
  **malʾakh** ==est== sa mission sans reste. ==La marque ne bouge pas== — l'app
  et le site gardent la terre brûlée et la zone touchable, l'espace chaud étant
  saturé sous ΔE 25. C'est la ==fiche== qui déclare qu'elle nomme une charge et
  non une personne. Rien à faire côté rendu.
- **`kli` / `Kli` / `kelim` devient intraduisible**, avec sa fiche. Il arrive par
  le pipeline comme les autres. ==Attention au dérivé== : `kelim` retombe sur le
  lemme `kli`, et c'est la canonisation à l'émission qui le rabat — sans elle il
  paraît en lien mort, ce qu'il fait aujourd'hui quatre fois sur `dev`.

---

## 8 septembre 2026 — le niveau 3 devient touchable, et le champ qui le porte traverse les trois

Le lecteur lit `(*chesed* / חֶסֶד)`, il est dessus, c'est exactement le moment où
il veut la fiche — et rien ne répond. Le même mot, balisé `**chesed**` trente
lignes plus haut, l'ouvre pourtant. L'appareil qui relie un mot à sa fiche
s'arrêtait au corps du texte, à l'endroit précis où on le demande.

`Inline::Translit` porte désormais une **`cible`**, remplie à la construction :
`{"t":"term","lemma":"…"}` ou `{"t":"shem","lemma":"…"}`, escamotée quand il n'y
en a pas. Sur 2086 translittérations, **829 se résolvent** — 398 vers une entrée
de glossaire, 431 vers un Shem — et 1257 restent inertes.

**Aucune résolution morphologique, et c'est la décision.** `vayiven` vient de
`banah`, `lehavdil` de `badal` ; ces règles se codent. Le problème n'est pas leur
difficulté mais leur **mode d'échec** : une règle qui se trompe ne rend pas le
mot inerte, elle le rend touchable ==vers la mauvaise fiche==. Le lecteur arrive
ailleurs sans que rien ne le dise. L'abstention se voit, la substitution
silencieuse non. Le chemin de sortie est le §2.5, et `dist/report.md` classe
maintenant les 989 formes restantes **par fréquence** pour que la déclaration
commence par ce qui sert le plus — `YHWH Elohim` en tête, 26 occurrences.

### Ce que ça change pour chaque dépôt

- **App** — le pipeline émet le champ ; iOS et Android le lisent et le rendent
  touchable, avec la couleur de la destination. 191 épreuves iOS, `:ontdata` et
  `:ontkit` verts côté Android.
- **Site** — il compile contre la caisse `ont-pipeline` elle-même, donc **un
  champ ajouté à `Inline::Translit` casse sa compilation**, immédiatement et par
  construction. Porté dans la même session : branche `lier-le-niveau-trois`.
  ==Elle ne compile qu'une fois le pipeline fusionné sur `device`== — c'est la
  dépendance de chemin `../ONTBibleApp/pipeline`, et l'ordre de fusion est donc
  App puis Site, jamais l'inverse.
- **Vault** — rien à porter, une liste de travail à recevoir : la section
  « Niveau 3 non résolu — par où déclarer » du rapport.

### Deux défauts trouvés en chemin, et ils se ressemblent

**Le codegen Swift ne savait pas décoder un optionnel dans une variante d'enum.**
`cible` est le premier, et la Swift engendrée écrivait
`try container.decode(Cible?.self, forKey:)` — qui lève `keyNotFound` sur une clé
absente, là où le `Decodable` synthétisé lirait `decodeIfPresent`. Mesuré sur un
`{"a":"x"}`. Le commentaire du module affirmait « les optionnels vont bien tout
seuls » : vrai du synthétisé, faux de l'écrit à la main — et une variante d'enum
tagué s'écrit **toujours**. Le champ escamoté étant le cas ordinaire, la faute
n'aurait pas raté un nœud : elle aurait fait échouer le décodage du corpus
entier.

**`.github/scripts/epreuves.py` n'était lancé par personne.** Écrit le 31 août
contre un faux App Store Connect, précisément pour les deux défauts que
`py_compile` ne voit pas — et `tests.yml` s'arrêtait à `py_compile`. Sa propre
docstring donnait la commande, et personne ne la tapait. Même famille d'un cran
au-dessus : l'instrument exact qui ne répond à la question de personne. La CI les
lance maintenant.

## 8 septembre 2026 — la 1.0.6, et le rappel que trois livraisons mortes n'avaient pas obtenu

Apple a validé la **1.0.5**. Le numéro public est donc brûlé : App Store Connect
refuse un téléversement qui le reprend, et le refus arrive **après** la
compilation et la signature de l'archive. Puis ça recommence à chaque fusion tant
que le numéro n'a pas bougé — cinq livraisons de suite en août.

Troisième occurrence en quinze jours : 1.0.3 le 24 août, 1.0.4 le 30, 1.0.5 le 8
septembre. `app/project.yml` portait les deux premières écrites et la conclusion
« ce qui manque est un **rappel**, pas une automatisation ». La phrase y est
restée, et la troisième est arrivée. ==Un texte qui nomme ce qui manque ne le
fournit pas.==

`livraison.yml` demande maintenant à App Store Connect si le numéro est libre, en
tête, avant la première étape qui coûte — iOS et macOS, chacun sur sa plateforme.

**Pourquoi Apple et non les releases GitHub.** Une release existe dès qu'une
version atteint `app-store`, donc dès la *soumission*, pas dès l'approbation. Une
version soumise puis **rejetée** accepte parfaitement un nouveau build sous le
même numéro ; s'appuyer sur la release bloquerait exactement la correction qu'un
rejet appelle. L'instrument aurait été exact, et il aurait répondu à une autre
question que celle qu'on pose.

**Pour les trois dépôts** : rien à porter, une chose à savoir — la version
publique de l'app est **1.0.6** partout où l'on en parle, et le geste de la
monter n'est plus laissé à la mémoire de qui livre.

### Addendum du 8 septembre au soir — `## Formes`, et l'endroit où l'on déclare

Le classement envoyé au vault dans la journée conseillait *« ajouter la forme au
§2.5 de son entrée »*. **C'était faux**, et la session du vault l'a relevé.

L'auteur a tranché le même jour (§2.5 ter) qu'une fiche déclare ses propres
formes fléchies, **après son corps** :

    lexique/<lemme>.md

    ## Formes

    vayomer · vayomru · amarti · vaʾomar

Pas au §2.5 du document de référence : celui-ci réserve `**…**` aux
**intraduisibles**, et y déclarer `vayomer` ferait d'`amar` un intraduisible —
lui faisant perdre son rendu « formuler » du §3.1. Le même endroit ne peut pas
dire les deux.

**Le pipeline ne lisait aucune de ces sections.** Trente-quatre fiches, cent
soixante-quatre formes écrites, zéro effet : `form_index` ne se construisait
qu'à partir du `CLAUDE.md`. Le contrôle positif était sous le nez — `asah.md`
déclare `vayaʿas`, et le rapport du même build l'imprimait en inerte à six
occurrences. Mesuré par la session du vault sur trois états successifs du vault,
sans lire une ligne de code.

Corrigé : **844 → 977 translittérations résolues sur 2085**, et la prose du
rapport dit maintenant le bon endroit — dans le même commit que le lecteur, et
pas avant, sinon on enverrait écrire dans un endroit que rien ne lit.

**Ce que ça change pour le vault, et c'est tout ce qu'il y a à retenir** : la
section « Niveau 3 non résolu — par où déclarer » du rapport porte la liste, et
son remède est `## Formes` dans la fiche. Pour un nom propre, c'est la fiche de
Shem qu'il faut écrire. Sept fiches — `halakh`, `mut`, `yada`, `sim`, `zera`,
`gan`, `toledot` — existent dans `lexique/` **sans entrée de glossaire** : leurs
formes restent inertes tant que l'entrée n'est pas écrite, parce qu'un lien vers
une fiche absente de `glossary.json` donnerait un mot doré qui n'ouvre rien.

## 8 septembre 2026 — un jeton survivait à son compte, et l'app le savait déjà faire

`DELETE /me` répondait `204`, et le jeton d'accès continuait d'ouvrir `PUT /sync`
pendant **cinquante-neuf minutes**. Le lecteur pouvait donc réécrire ce qu'il
venait de faire effacer.

**Ce n'est pas un scénario d'attaquant.** C'est l'app elle-même qui le ferait :
elle pousse sa file locale à la prochaine occasion, sans savoir que le compte
n'est plus. L'effacement cessait d'être final, et rien ne le disait — ni au
lecteur, ni au journal.

Un JWT ne se révoque pas : signé, il vaut jusqu'à son expiration. Le remède posé
dans `domain/token.rs` — le garder court, une heure — est juste pour une fuite.
Il ne l'est pas pour un effacement, qui doit valoir tout de suite.

`erase` supprime toute la partition du lecteur, **profil compris**. « Le compte
existe-t-il » et « ce jeton vaut-il encore » sont donc la même question, posée à
un objet qui existe déjà. Une liste de révocation aurait demandé un type d'objet
neuf, un TTL à tenir, et un endroit de plus où l'oubli d'une écriture rouvre le
trou.

### Ce que ça change pour les trois clients — vérifié, pas supposé

Le contrat de forme ne bouge pas : ==aucune réponse ne change de shape==. Ce qui
change est qu'un `401` peut désormais arriver **là où l'app n'en attendait pas**
— sur une route qui répondait encore il y a une heure.

- **iOS** — `AccountModel.synchronise()` porte déjà
  `catch AccountError.unauthorized { signOut() }`. Un compte effacé ailleurs
  déconnecte proprement au lieu de ressusciter ses données. Rien à porter.
- **Le site** — `infrastructure/comptes.rs` traduit `401` en
  `ErreurDeCompte::Refuse` sur ses deux appels de synchronisation. Rien à porter.
- **Android** — la synchronisation n'est pas encore branchée ; le jour où elle
  le sera, le `401` doit déconnecter et non réessayer. Une boucle de
  rafraîchissement échouerait de toute façon : le jeton de rafraîchissement vit
  en base, et l'effacement l'emporte avec le reste.

`DELETE /me` reste **idempotent** : c'est la seule route qui ne vérifie que la
signature. Un second appel n'a rien à effacer et ne doit pas se plaindre.

Le prix est un `GetItem` par requête authentifiée. L'alternative gratuite — une
écriture conditionnelle sur `PUT /sync` seulement — fermait la réécriture sans
rien coûter, mais laissait un compte effacé lire et diffuser. **Une révocation
qui ne vaut que sur une route n'est pas une révocation.**

`livraison.yml` ignore `backend/**` : ce correctif ne consomme aucune place de
téléversement Apple. Il part par `deployer-backend.yml`.

## 8 septembre 2026 au soir — l'habillage d'une feuille appartient à la présentation

Relevé à l'écran, deux fois de suite sur la même feuille. Celle de prononciation
s'ouvrait **plein écran et sans poignée** pendant que celle de lecture s'ouvrait
à mi-hauteur ; puis elle **touchait les deux bords** pendant que l'autre
respirait.

Deux écarts, une seule cause, et ce n'était pas une faute d'écriture. Les deux
habillages **existaient** :

- les paliers, dans `ontHauteurDeFeuille` — à demander au point d'appel, et une
  feuille sur sept le demandait ;
- la gouttière, dans `ontRow`, avec le commentaire juste — *« chaque écran qui
  l'emploie en profite, sans y penser »* — et enfermée dans un `#if os(macOS)`.

==Un habillage qu'on ajoute à la main est un habillage qu'on oublie.== Et
l'oubli ne se voit nulle part dans le code : il se voit à l'écran, en ouvrant
les deux feuilles à la suite, en y pensant.

**Le renversement** : l'habillage est le défaut, la dérogation s'écrit. Les deux
dérogations de l'app sont maintenant lisibles — `paliers: .pleine` pour le
compte, `paliers: .mesures([.medium])` pour une note. Avant, on ne pouvait pas
distinguer un choix d'un oubli.

**La marge n'est pas dans l'habillage**, et c'est délibéré : elle y doublerait
celle du `Form` groupé des réglages. Une rangée ne connaît pas le style de sa
liste ; la conséquence s'écrit là où le style se choisit — `ontListeDeProse()`.

**Nommer plutôt qu'exempter.** Le Lexique est un index : son rail de lettres
doit rester collé au bord, là où le pouce le cherche. Plutôt qu'une exception
dans le contrôle, il a son nom — `ontListeDIndex()`. Une liste sans gouttière
est soit un index, soit un oubli, et la forme nue ne dit pas lequel ; une liste
d'exceptions vieillit, un nom tient.

### Ce que ça change pour chaque dépôt

- **App / iOS** — fait. `scripts/eprouver-les-feuilles.sh` en CI : un `.sheet(`
  nu ou un `.listStyle(.plain)` nu hors du système de design fait échouer le
  build. Il a trouvé trois contournements du premier coup, dans `RootView`.
- **App / Android** — ==à faire, et c'est le même défaut d'un cran plus loin==.
  Les `ModalBottomSheet` de Compose ont leur propre habillage, choisi par
  appelant. La règle à y porter est celle-ci, pas le code : l'habillage au
  système, la dérogation écrite, et un contrôle qui interdit la forme nue.
  L'arbitrage revient à la session Android — le rappel traverse ses signatures.
- **Site** — rien à porter. Il n'a pas de feuilles modales : ses fiches sont des
  pages. La conclusion est constatée, pas supposée.

### 9 septembre 2026 — les chuqqot doivent paraître sans build, et se signaler

**La décision de l'auteur, d'abord.**

> Les **chuqqot** voyagent par la ==mise à jour réseau du corpus==, comme les
> fiches de `lexique/` — elles atteignent les apps ==déjà installées==, sans
> compilation ni revue Apple. Et leur arrivée est ==notifiée au lecteur==.

**Ce que ça engage, et ce n'est pas seulement du transport.** Une fiche de
lexique arrive en silence : personne ne l'attend, et on la trouve en touchant
un mot. Une **chuqqah** est ==un texte qu'on lit==, pas un secours qu'on
consulte — elle n'atteint son lecteur que s'il apprend qu'elle existe.

C'est pourquoi les deux moitiés de la décision tiennent ensemble : livrer sans
build ==sans le dire== reviendrait à écrire pour un dossier.

**Un préalable qui n'est qu'à l'auteur.** Les six chuqqot vivent dans
`brouillons/chuqqot/` et portent toutes la mention ==à valider==. Or le §12 du
`CLAUDE.md` du vault pose que `brouillons/` ==ne voyage pas== dans la
distribution, et que le passage vers `locked/` est ==l'acte de l'auteur==.

Rien ne partira donc tant qu'elles n'auront pas été validées, et ==ce n'est pas
un défaut du mécanisme== : c'est la garde qui empêche de publier un texte que
son auteur n'a pas relu. Le mécanisme peut s'écrire d'ici là ; il attendra son
contenu.

**Ce que ça demande à chaque dépôt.**

- **`ONTBibleApp`** — que les **chuqqot** entrent dans le paquet que la mise à
  jour réseau transporte, au même titre que les fiches, et qu'une notification
  signale leur arrivée. C'est là que tout se joue.
- **`ONTBibleWebapp`** — le site compile `dist/` : il les aura par la
  reconstruction, sans mécanisme propre. Reste à savoir s'il les signale, et par
  quoi — il n'a pas de notification système.
- **`ONTBibleTranslation`** — rien à écrire pour le transport. Le §12 devra
  dire ce qu'il advient des **chuqqot** dans le flux `brouillons/` → `locked/`,
  puisqu'elles ne sont ni une intro ni un chapitre de slot.

---

### 9 septembre 2026 — une glose qui enjambe un blanc avale ce qui la suit

**Le défaut, d'abord.** Une glose `*[…]*` qui ==enjambe un blanc de paragraphe==
n'est plus une glose. Le pipeline analyse par paragraphe : le marqueur reste
ouvert, et ==tout ce qui suit dans le paragraphe est emporté avec lui==.

Huit gloses de *Bereshit* 1 étaient dans cet état, écrites le jour même. La
cause est banale et vaut d'être dite : elles étaient devenues ==longues au point
de vouloir respirer==, et leur auteur y a mis des blancs.

**Ce que la réparation a rendu, et qui ne se lit pas dans le zéro.**

    niveaux 3 au total    2 075 → 2 089    +14
    résolus               1 065 → 1 074     +9
    inertes                 992 →   997     +5

Les gloses cassées ==avalaient quatorze translittérations==. Elles n'étaient pas
inertes : elles ==n'existaient pas== pour le pipeline. La réparation ne nettoie
donc pas un affichage, elle ==rend au corpus de la matière==.

==Le compte d'inertes monte, et il ne faut pas le lire seul.== 992 → 997 se lit
comme une régression pour qui ignore le total. C'est l'inverse : c'est de la
matière qui redevient visible.

**Le contrôle qui manquait.** Aucun n'a vu le défaut, et pour une raison qui
n'est pas l'inattention : ils comptaient les gras et les accentuations, ==jamais
les marqueurs de glose==. Le contrôle était vert ==sur ce qu'il mesurait==, et
muet sur le reste.

> **Un contrôle vert ne dit rien d'un contrôle qu'on n'a pas écrit.**

`ONTBibleTranslation/scripts/verifier-le-balisage.py` mesure désormais les
trois, par paragraphe.

**Son écriture a coûté quatre tentatives, et c'est la partie instructive.**

    comptage naïf            15 signalés    8 réels, 7 faux positifs
    délimiteurs resserrés   101
    liens neutralisés        90
    balayage atomique         0             juste

Un lien de **Shem** voisine les mêmes caractères qu'une glose et produit des
faux positifs ==dans les deux sens== : `*[[ʾEnosh]]` est une italique ouvrant sur
un lien, `[[ʾAvraham]]*` un lien fermant une italique, et `*[[[ʾAmrafel]] …]*` une
==vraie== glose ouvrant sur un lien. Aucun délimiteur ne les sépare.

> **Un instrument plus fin n'est pas un instrument plus juste.**

Les deux versions « améliorées » étaient ==six fois pires== que le comptage
naïf. C'est le §13.2 vu de l'autre côté : là, un relevé bien formé mesurait
autre chose que la question ; ici, un raffinement bien intentionné s'éloigne de
la réponse. Ce qui sauve est le même geste — ==éprouver sur un cas dont on
connaît la réponse==, et dans les deux sens : 404 fichiers rendus propres, et un
témoin cassé exprès que le contrôle attrape.

**Deux instruments sans rien de commun sont tombés au même endroit.** Le script
Python balaie du Markdown en sautant les liens ; le pipeline lit ce que son
analyseur Rust a produit. Mêmes huit paragraphes, dans le même ordre, sur les
deux états. ==Cela vaut mieux que deux relevés concordants du même outil== — et
c'est exactement ce que le 25 août avait manqué, quand trois instruments fautifs
s'étaient accordés sur une conclusion sans que l'accord ne prouve rien.

**Et une seconde erreur, trouvée en cherchant la première.** Une glose s'était
insérée dans le ==pied de page== d'un chapitre, à l'intérieur d'une puce déjà en
italique. Le motif cherchait « un niveau 3 sans glose derrière » ==sans regarder
où il se trouvait==.

> **Un motif qui ne distingue pas le corps de l'apparat écrira toujours quelque
> part.**

## 9 septembre 2026 — l'apparat critique rejoint le verset, et la position est la clé

L'apparat du SBLGNT est importé depuis le 8 septembre — 6 934 entrées, 27
livres — mais il dormait dans le vault. Il est maintenant **joint aux versets**
et émis : `sources/<témoin>/<livre>-editions.json`. PR #240, fusionnée dans
`device`.

**Ce qu'est un apparat, en une phrase**, parce que le mot ne se devine pas :
c'est la note où un éditeur dit *« ici, les éditions ne portent pas le même
texte »* — WH lit ceci, NA28 cela, RP autre chose. Il ne compare pas des
manuscrits mais **des éditeurs qui les ont dépouillés**.

**Douze sigles, pas six.** Le premier relevé en avait déclaré six, choisis sur
un échantillon. Les six autres — `NA27`, `WHmarg`, `WHapp`, `Tregmarg`, `NIV`,
`Holmes`, `TR`, `Greeven` — laissaient ==39 variantes muettes et 10 leçons
polluées== : le sigle non reconnu restait collé au grec, et la liseuse aurait
affiché « ἐγένετο Holmes » comme s'il s'agissait du texte. Corrigé en mesurant
==tous== les jetons latins du corpus, jamais en échantillonnant.

**Le point de grammaire qui aurait tout cassé en silence** : le `;` grec est un
==point d'interrogation==. Découper les variantes dessus aurait coupé en deux
chaque leçon contenant une question. Le découpage ne se fait donc qu'après un
sigle, jamais sur le signe seul.

### La clé de jointure est la position, jamais le numéro affiché

C'est le piège de cette PR, et il vaut pour tout ce qui s'adosse aux versets
d'une unité.

Le §2.2 fait repartir la numérotation à ¹ quand un nouveau chapitre biblique
commence **au milieu** d'une **parashah**. Une unité qui couvre *Bereshit* 7-8
porte donc ==deux versets numérotés ¹==. Indexer par `n` ferait tomber l'apparat
du second sur le premier, ==sans que rien ne le dise== : le numéro existe, le
verset existe, le lien est faux.

`DivergencePubliee` porte donc `i` — la position dans le tableau — comme clé, et
`n` seulement pour que la liseuse vérifie qu'elle n'a pas glissé. L'épreuve
`deux_versets_numero_un_ne_se_confondent_pas` a été validée en lui injectant le
défaut exact ; elle échoue en `left: (0, 1)` / `right: (2, 1)`.

### Ce que ça change pour chaque dépôt

- **App / iOS et Android** — ==rien aujourd'hui, tout demain==. Le fichier
  n'est émis que là où des éditeurs divergent, donc uniquement sur le grec de la
  *Berit Hadashah* — dont aucun livre n'est écrit. Le manifeste porte
  `editions` en champ ==optionnel==, à côté de `temoins` et jamais dedans : les
  deux répondent à des questions différentes — « que porte ce témoin ici » et
  « où les éditeurs se sont-ils séparés » —, et les mêler ferait passer un
  désaccord d'éditeur pour un témoin textuel. Un consommateur qui parcourt le
  manifeste ne casse pas ; celui qui devinerait les chemins, si.
- **Site** — même chose, et pour la même raison. Il lit `dist/` à la
  compilation : un fichier de plus, optionnel, découvert par le manifeste.
- **Vault** — rien. La conclusion est constatée, pas supposée : le vault ne
  porte que les `.jsonl` de `sources/`, que cette PR lit sans les modifier.

### Correction au compte de l'addendum d'hier soir — quatorze fiches, pas sept

L'addendum « `## Formes`, et l'endroit où l'on déclare » nomme sept fiches de
`lexique/` sans entrée de glossaire, dont les formes restent inertes. Le compte
vient de `liens_morts`, qui mesure ce qui est ==publié==. Mesuré du côté du
==gain possible==, il y en a **quatorze**, et elles retiennent **67
occurrences** :

    7  halakh      5  zakhar      4  neqevah
    7  toledot     5  mut         4  yada
    6  erev        4  gan         4  tevah
    6  boqer       4  meorot      3  chen
    6  zera                       2  sim

Les deux comptes sont justes ; ils ne mesurent pas la même chose, et c'est le
second qui sert à décider par où commencer.

Vérification indépendante du gain annoncé, sur le pipeline de `device` (6ea75f6)
et l'arbre du vault à `3f67c09` : ==1 223 → 1 090 occurrences inertes==, soit
**−133**. Le chiffre tient. La prévision faite à la main en donnait 201, qui se
décompose exactement — 134 dont le lemme a une entrée, 67 dont il n'en a pas.

**Et une prémisse à ne pas hériter** : ces 34 fiches sont sur
`ecrire-la-premiere-khuqqah`, ==pas sur `main`==, qui est 21 commits derrière.
Un build de CI qui n'en montre aucun gain ne voudra pas dire que le lecteur est
cassé — c'est pourquoi ses épreuves partent d'une fixture et non de `lexique/`.

### Remesure après les quinze entrées du §3 — et une régression qu'elle a trouvée

Les quatorze fiches ont reçu leur entrée le jour même, plus `akhal`. Le remède
n'était pas le §2.5 mais **le §3** : y déclarer `gan`, `erev` ou `boqer` en
aurait fait des ==intraduisibles== et leur aurait retiré leur rendu français,
quand le §3 produit un lemme pour les termes ==traduits==.

Remesuré sur le pipeline de `device`, vault à `6ba7cd3` :

    inertes    1 090 → 992        (−98, prévision 1023 — mieux que prévu)
    glossaire    120 → 136 entrées
    fiches sans entrée   17 → 2

Les deux qui restent sont `eliyahu` et `gavriel`, et ==aucune entrée de
glossaire ne les sauvera== : ce sont des **Shemot**, qui passent par `[[Nom]]`.
Leur remède est un lien dans le corpus, pas un lemme. Le rapport les range
pourtant sous « Fiches sans entrée de glossaire », ce qui envoie chercher le
mauvais remède — à distinguer côté pipeline.

**Et la remesure a trouvé ce qu'elle ne cherchait pas** : ==8 marqueurs
déséquilibrés==, tous dans `brouillons/…/bereshit-1.md`, là où le compteur était
à zéro deux commits plus tôt. Ce n'est ==pas== le faux positif du §13.2 : mesuré
par ==paragraphe==, l'unité réelle du balisage, il en reste ==8 sur 58==.

La cause est une glose qui ==enjambe un blanc de paragraphe== — `*[` s'ouvre au
verset ¹, court sur deux paragraphes intermédiaires, et `]*` ne se referme que
trois paragraphes plus loin. Le pipeline analyse le balisage ==par paragraphe== :
le lecteur verrait donc les marqueurs bruts à l'écran.

Le motif mérite d'être retenu : **un contrôle vert ne dit rien d'un contrôle
qu'on n'a pas relu.** Le compteur d'anomalies est imprimé à chaque build, à côté
de celui qu'on regardait ; il était passé de 0 à 8 sans que le travail en cours
ait rien à voir avec lui.

**Réparée le jour même**, et le zéro n'est pas ce qu'elle a rapporté de plus.
Cinq blancs de paragraphe résorbés, `bereshit-1` revient à zéro marqueur. Mais :

    total des niveaux 3    2 075 → 2 089    (+14)
    résolus                1 065 → 1 074    (+9)
    inertes                1 010 → 1 015    (+5)

**Un `*[` non refermé emporte la suite de son paragraphe.** Les
translittérations qui s'y trouvaient n'étaient pas inertes — elles
==n'existaient pas== pour le pipeline. La réparation ne nettoie donc pas
seulement l'affichage : elle rend au corpus quatorze niveaux 3, dont neuf déjà
touchables.

==Le compte d'inertes monte, et ce n'est pas une régression.== 992 → 997 : qui
lit ce chiffre sans le total conclura l'inverse de ce qui s'est passé. Les deux
lignes ne se séparent pas.

**Le contrôle qui manquait existe** — `scripts/verifier-le-balisage.py` dans le
vault, qui mesure gras, accentuations **et gloses**, par paragraphe. Son
écriture a coûté quatre tentatives, et c'est la partie qui sert :

    comptage naïf          15 signalés   (8 réels, 7 faux positifs)
    délimiteurs resserrés  101
    liens neutralisés       90
    balayage atomique        0           ← juste

Un lien de **Shem** voisine les mêmes caractères qu'une glose et produit des
faux positifs ==dans les deux sens== — `*[[Enosh]]` est une italique ouvrant sur
un lien, `*[[[Amrafel]] …]*` une vraie glose ouvrant sur un lien. Il faut
balayer en sautant chaque lien comme un bloc atomique.

==Un instrument plus fin n'est pas un instrument plus juste== : les deux
versions intermédiaires étaient six fois pires que le comptage naïf. C'est le
§13.2 vu de l'autre côté — là, un relevé bien formé mesurait autre chose que la
question ; ici, un raffinement bien intentionné s'éloigne de la réponse. Le même
geste sauve dans les deux cas : **éprouver sur un cas dont on connaît la
réponse**.

**Croisement des deux instruments**, parce qu'un accord entre outils
indépendants vaut mieux que deux relevés du même :

    état cassé (6ba7cd3)    le script  8    le pipeline  8
    état réparé (8d80853)   le script  0    le pipeline  0

Et pas seulement le nombre — ==les mêmes huit paragraphes==. L'un balaie du
Markdown en sautant les liens ; l'autre lit ce que l'analyseur Rust a produit,
où les liens sont déjà des nœuds et ne peuvent plus tromper. Les trois
tentatives ratées du script reconstruisaient à la main ce que l'analyseur savait
déjà faire.

## 10 septembre 2026 — sept jours sans paquet livrable, sous une CI verte

L'app Android n'était plus empaquetable pour Play depuis le 3 septembre.
`:app:minifyReleaseWithR8` échouait net :

    Missing class com.google.errorprone.annotations.CanIgnoreReturnValue
    (referenced from: com.google.crypto.tink.KeysetManager … et 52 autres)

Personne ne l'a su, parce que **personne ne construisait de bundle** et que la CI
n'en construisait pas non plus.

### Une dépendance inutilisée est invisible, et le jour où l'on s'en sert n'est pas celui où on l'a ajoutée

`security-crypto` — donc tink — est déclaré depuis le portage du 24 août. Le
bundle du 2 septembre se construisait pourtant sans peine, et sa carte proguard
dit pourquoi : **zéro** occurrence de `com.google.crypto.tink`. R8 élague ce que
personne n'atteint ; la bibliothèque n'entrait pas dans le graphe, donc ses
annotations manquantes ne regardaient personne.

Le 3 septembre, le coffre à jetons a employé `EncryptedSharedPreferences` pour la
première fois. La carte du bundle d'aujourd'hui en compte **13 979**.

    2 septembre    tink dans la carte :      0     bundle : construit
    10 septembre   tink dans la carte : 13 979     bundle : construit, après correctif

Deux relevés, deux artefacts distincts, le même instrument — c'est ce croisement
qui date le basculement à la journée.

### Le contrôle ne pouvait pas rougir

La CI lance `./gradlew test`, qui compile en **debug**, où R8 ne tourne pas. Elle
est restée verte sept jours — ==y compris sur une PR ouverte le matin même du
diagnostic==, dont le contrôle `Android` est passé en 4 min 9 s pendant que le
bundle ne se construisait pas.

Ce n'est pas la variante « un contrôle qui s'exécute sans exiger » du 9 septembre.
C'est un cran plus bas : **un contrôle qui ne mesure pas la chose**. Il exigeait,
il rougissait, il était branché — et il regardait ailleurs.

Et le détail qui pique : `proguard-rules.pro` portait **déjà deux fois** la phrase
« rien ne le montre en debug, où R8 ne tourne pas », écrite pour
`kotlinx.serialization`, puis pour Room. Troisième occurrence.

> ==Une leçon écrite trois fois et jamais outillée n'est pas une leçon.==

Le job `Android` construit donc désormais `:app:bundleRelease`. Sans magasin de
clés, `signingConfig` vaut `null` et le bundle sort non signé : aucun secret n'est
requis pour vérifier que R8 passe. Et l'étape **compte le fichier déposé** plutôt
que le tampon `BUILD SUCCESSFUL`, comme l'étape des tests le faisait déjà.

### La garde neuve a rougi à son premier tour, sur autre chose

`verifierLeCorpus` a arrêté `chuqqot.json` : un document que le pipeline produit
depuis le 10 septembre, dont iOS a un onglet entier, et qu'Android n'ouvre nulle
part. Exclu de la copie, inscrit aux connus avec sa raison, écart consigné.

C'est le **second en trois jours** après `prononciation.json`. `corpus.sh` copie
`dist/*.json` par **glob**, pas par liste : tout ce que le pipeline produit entre
dans les ressources, et seul `verifierLeCorpus` l'arrête — côté Android
uniquement.

C'est ce qui motive le portage de cette garde en amont, décidé par l'auteur. Un
contrôle qui ne vit que chez un client ne protège que lui, et ce n'est pas là que
la fuite commence. La version amont devra ==regarder les comptes, pas la
présence== : un fichier vide et un fichier absent ne se distinguent pas, et l'un
des deux est une panne.

### Un numéro que le lecteur voit et qui ne distingue rien

`versionName` était resté à `0.1.0` depuis le 24 août, pour les deux binaires
téléversés. C'est le **seul** numéro qui sorte jusqu'au testeur — la fiche Play,
les réglages du téléphone, « À propos de cette application » n'affichent que lui.

Une testeuse a signalé un défaut corrigé le 28 août ; savoir si elle l'avait déjà
exigeait de savoir laquelle des deux versions elle avait, et rien ne pouvait le
dire. Seule la Play Console le savait, parce qu'elle affiche le `versionCode`.

La doctrine ne change pas — elle vient d'iOS, où `CFBundleVersion` est daté et
`CFBundleShortVersionString` s'écrit à la main, geste de dépôt délibéré. C'est ce
geste qui n'avait jamais été fait : iOS en est à `1.0.6`.

### Nommer, ramasser, compter — un partage de terrain, pas une hiérarchie

La journée a mis trois mécanismes côte à côte sur le même problème, et la
comparaison est plus utile qu'aucun des trois pris seul.

Le site **ne peut pas** avoir le défaut d'Android. Chaque fichier de `dist/` y
est nommé un par un, et `include_str!` **exige un chemin littéral** : ce qui
n'est pas nommé n'entre pas dans le binaire. Il n'y a pas d'équivalent du
`dist/*.json` d'Android. Le défaut ne se rattrape pas, il ne naît pas.

    site       chaque fichier nommé, `include_str!` littéral
               → la classe de défaut est supprimée
    Android    `dist/*.json` par glob, puis `verifierLeCorpus` refuse les inconnus
               → la classe de défaut existe, un contrôle l'attrape

**Mais la supériorité de nommer a un périmètre**, et la session du site l'a posé
elle-même avant que la formule ne circule sans lui : ==nommer ne s'applique que
là où l'ensemble est fini et connu à la compilation==. Ses cinq fichiers, oui.
`dist/books/`, non — elle le parcourt par `read_dir`, et il le faut : soixante-dix
livres viendront, et c'est le vault qui les nomme.

D'où la règle en trois termes, qui n'est pas un classement :

    nommer     quand l'ensemble est fini et connu à la compilation
    ramasser   quand il ne l'est pas — et alors un contrôle est obligatoire
    compter    dans les deux cas, toujours

Le troisième terme ne se déduit pas des deux autres. Un fichier vide et un
fichier absent ne se distinguent pas, et l'un des deux est une panne : le vault
a vu une table passer de 67 entrées à 0 sous une construction verte, et le site
a vu des fiches vides répondre `200` du poids exact d'un lemme inventé.

Et une quatrième exigence, que la garde d'Android **ne remplit pas** : `connusDuCorpus`
vérifie qu'un fichier est **connu**, pas qu'il est **utilisé**. `prononciation.json`
y figure depuis le 8 septembre et Android ne le lit toujours pas. ==Inscrire un nom
y déclare un lecteur, et rien ne vérifie que la déclaration est vraie== — la garde a
laissé exister le trou qu'elle devait fermer.

### Ce que ça change pour chaque dépôt

**ONTBibleApp** — `-dontwarn com.google.errorprone.annotations.**` dans
`proguard-rules.pro` ; le job `Android` construit `:app:bundleRelease` (environ
3 à 4 minutes de plus sur chaque PR) ; `chuqqot.json` exclu de la copie ;
`versionName` à `0.1.1`.

**ONTBibleWebapp** — le site lit `dist/` lui aussi, et rien n'y vérifie qu'un
document neuf a un lecteur. Deux sont arrivés en trois jours. La question à se
poser : `prononciation.json` et `chuqqot.json` sont-ils servis, ignorés, ou
embarqués sans être lus ?

**ONTBibleTranslation** — rien à changer. Mais le vault est la source du glob :
tout document neuf du pipeline atterrit chez deux clients qui n'en savent rien
jusqu'à ce qu'un contrôle le dise.

## 10 septembre 2026 — un contrôle de version que rien ne versionnait

`CorpusUpdater` refuse un corpus dont le manifeste annonce un schéma qu'il ne
connaît pas, et le décodeur **lève** sur un type de nœud inconnu — voulu, parce
qu'en omettre un afficherait un texte amputé sans que personne ne s'en aperçoive.

**Ces deux gardes ne gardaient rien.** Le nombre comparé était écrit en dur à
deux endroits — `2` dans `corpus-publie.py` du site, `2` dans le Swift — et
==aucun des deux ne dérivait des nœuds émis==.

`Inline::Renvoi` est parti le 8 septembre sans que ce nombre bouge. Une app
installée accepte alors le corpus — le schéma lui est familier —, échoue à le
décoder, et `lire()` employant `try?` retombe **silencieusement** sur son
bundle. Sa mise à jour réseau devient inerte, définitivement, sans que rien ne
le dise ni au lecteur ni au journal.

`renvois.rs` documentait ce piège trois fichiers plus loin et l'évitait
délibérément en réemployant `Inline::Link`. Personne ne l'avait relu.

**Vrai à la compilation, faux à l'exécution** : le `switch` exhaustif casse la
compilation de l'app, mais une app déjà installée ne recompile pas.

### Ce que ça change pour chaque dépôt

- **App** — `CONTRAT_DES_NOEUDS` vit dans `schema.rs`, où les nœuds vivent, et
  sort dans `dist/manifest.json`. Il vaut **4** : 3 pour `Renvoi`, 4 pour
  `Reference`. Un contrôle sans bras `_` fait cesser de compiler quand un type
  paraît — et il rougit **en dernier**, au moment où l'on croit avoir fini.
- **Site** — ==à faire== : `corpus-publie.py` doit **recopier** le `contrat` du
  manifeste au lieu d'écrire `2`. Tant qu'il ne le fait pas, la chaîne reste
  muette de bout en bout. Signalé à la session du site.
- **Vault** — rien à porter.

### La leçon, et elle vaut au-delà du cas

Le premier jet du contrôle listait les variantes dans un **tableau de valeurs**.
Le compilateur attrapait bien la variante neuve — par les `match` du reste du
code —, mais **une fois ceux-ci corrigés le tableau restait vrai**, et rien ne
forçait la montée.

==Un contrôle qui ne rougit qu'en compagnie d'un autre ne contrôle rien tout
seul.== Vérifié dans les deux formes, pas relu.

## 10 septembre 2026 — trois gardes au mauvais endroit, jamais appelée, jamais exécutée

Trois occurrences de la même forme dans la même nuit, chacune d'un cran plus
fine que la précédente.

**Au mauvais endroit.** `verifierLeCorpus` d'Android fait rougir sa compilation
quand un fichier de `dist/` n'a pas de lecteur. Elle ne protégeait qu'Android —
or c'est le pipeline qui émet. Remontée dans `pipeline/src/emissions.rs`, elle
couvre les trois liseuses.

**Jamais appelée.** `.github/scripts/epreuves.py`, écrit le 31 août contre un
faux App Store Connect pour les deux défauts que `py_compile` ne voit pas.
**Aucun workflow ne le lançait** ; sa propre docstring donnait la commande.

**Jamais exécutée — et ce troisième cas était faux.** J'ai écrit que la garde
Android ne tournait pas en CI, `verifierLeCorpus` ne dépendant que de
`copierLesDonnees` quand la CI ne lance que `gradlew test`.

La session Android l'a remesuré : `tests.yml` porte une **seconde** invocation,
`./gradlew :app:bundleRelease`, ajoutée la veille pour attraper une casse R8 —
et elle branche `verifierLeCorpus` sur l'intégration par effet de bord. Preuve
empirique qui tranche sans motif : **`chuqqot.json` a fait rougir cette garde en
CI**. Une garde qui ne s'exécute jamais ne peut pas rougir.

==Mon erreur n'était pas dans la mesure, elle était dans l'objet mesuré== : j'ai
lu `tests.yml` du worktree principal, qui était sur `dev`, en raisonnant sur
`device`. Compté depuis : `dev` porte une occurrence de `gradlew`, `device` en
porte trois.

C'est la forme la plus bête et la plus fréquente du motif de ces deux jours — un
instrument exact braqué sur autre chose que la question. Elle m'a eu après que
j'en ai relevé cinq chez les autres.

### Ce que ça change pour chaque dépôt

- **App** — le contrôle des émissions tourne à **chaque construction**, et
  rougit dans les deux sens : un fichier déclaré lu dont le nom n'apparaît dans
  aucun source, *et* un fichier déclaré non lu dont le nom apparaît quand même.
  C'est cette seconde moitié qui empêche la table de pourrir.
- **Android** — ==garder `verifierLeCorpus`==. Elle voit ce que le pipeline ne
  voit pas : le contenu réellement copié dans les assets, au moment de la copie.
  Second rideau, pas doublon. *(J'avais écrit qu'une ligne `chuqqot.json` lui
  manquait : périmé, elle y est depuis le 10 septembre.)*

  Sa limite reste entière, et c'est la session Android qui la formule le mieux :
  `connusDuCorpus` **déclare** qu'un lecteur existe, et rien ne vérifie que
  c'est vrai. Elle a trouvé le second étage en le cherchant — Android
  **téléchargeait `occurrences.json` et ne l'ouvrait jamais**, et ne
  téléchargeait pas `search.json` du tout. Les deux moitiés se protégeaient :
  réparer le téléchargement seul n'aurait rien donné, réparer le lecteur seul
  non plus.
- **Site** — la colonne site **n'est pas mesurable en CI** : `ONTBibleWebapp`
  n'y est jamais récupéré, elle sort « non mesurée », jamais verte. C'est
  précisément la liseuse du défaut des Shemot — 2 878 liens qui répondaient
  `200` avec « Fiche introuvable », réparés depuis.

### Dix lacunes relevées au premier passage

Dont `chuqqot.json`, que **les trois** liseuses ignorent alors que le pipeline
l'écrit depuis le matin même. L'onglet de l'app annonce toujours « ils ne sont
pas encore écrits ». Une mention n'est pas une lecture, et le contrôle le dit
dans ses propres limites.

## 10 septembre 2026 — le vault a bougé onze fois, et une seule chose traverse vraiment

**Onze commits sur `ecrire-la-premiere-khuqqah`** — `125df42..ca8cbeb`, soit de
`7c36003` à `ca8cbeb` inclus. *(La notation compte : `7c36003..ca8cbeb` en rend
**dix**, la borne gauche étant exclue. Ce journal a déjà une entrée sur les
opérateurs de plage qui ne posent pas la même question ; elle vaut aussi quand
on cite une plage dans une phrase.)* Un
**Shem** séparé en deux, environ cent vingt noms propres rendus touchables, une
casse alignée, un `CLAUDE.md` qui gagne une section, et vingt-trois versets de
corps repris.

La synchronisation a été faite après coup, et c'est déjà la première chose à
retenir : **aucun des onze commits n'a demandé ce que la journée changeait pour
les voisins.** La règle en tête de ce fichier n'est pas une formalité de fin de
travail — elle est ce qui a trouvé le défaut ci-dessous, et rien d'autre ne
l'aurait trouvé.

### Le site colore deux cent quatorze Shemot sur deux cent quinze, et n'en ouvre aucune

**Le défaut, mesuré et non déduit.** Le pipeline émet deux index séparés :

    dist/glossary.json   139 entrées   les intraduisibles
    dist/shemot.json     215 entrées   les noms propres

Leur intersection est de **une** entrée, et cette entrée-là est un défaut à
elle seule — voir juste après. Or `ONTBibleWebapp` n'embarque que
`corpus.json`, `glossary.json`, `occurrences.json` et `search.json` — il n'y a
**aucune occurrence de « shemot » dans tout son `src/`**. La page de fiche
résout contre le seul glossaire (`src/api.rs:276`), et ce qu'elle ne trouve pas
tombe sur la branche `_ => view! { <Absente /> }` (`src/interface/pages/fiche.rs:186`),
titrée « Fiche introuvable ».

Et pourtant le nœud est **rendu, coloré et cliquable** : `verset.rs:170-177` lui
donne `text-shem`, soit `--color-shem: #ba8c6c` (`style/main.css:98`), et un
`href` vers `/fr/lexique/{lemme}`.

**Le site tient donc exactement la moitié de la couche.** La couleur promet une
fiche — c'est ce que le §2.10 du vault lui fait promettre — et le clic tombe
dans le vide, 214 fois sur 215.

**Sur iOS, les mêmes nœuds fonctionnent.** `ONTTextRenderer.swift:299-305` pose
le lien `ont://shem/<lemme>`, `Router.swift:258-261` l'ouvre, et `ShemSheet` est
alimentée par `shemot.json` via `DiskShemotRepository`. Le fichier est chargé
d'un côté, pas de l'autre.

**Ce que la journée y ajoute.** Les nœuds `shem` émis dans `dist/books/` passent
de **2 734 à 2 878** — cent quarante-quatre de plus. Sur iOS ce sont cent
quarante-quatre liens neufs qui marchent ; sur le site, cent quarante-quatre
liens morts de plus.

> **La couleur et la fiche voyagent séparément, et rien ne l'annonce.**

C'est la forme que ce journal connaît déjà, un cran plus haut. Les deux dépôts
sont **cohérents avec eux-mêmes** : le site rend ce qu'il sait résoudre, l'app
résout ce qu'elle rend. La divergence ne se voit depuis aucun des deux — elle
n'existe qu'entre eux, et c'est précisément ce que ce fichier existe pour
regarder. Aucune compilation ne rougit : un index qu'on n'embarque pas ne
manque à personne.

### Et l'unique lien que le site sait résoudre ouvre la mauvaise fiche

L'entrée que les deux index ont en commun est **`moreh`**, et ce n'est pas une
coïncidence heureuse : c'est **une collision d'homographes que personne n'avait
nommée**.

    [[Moreh]]      le chêne de Moreh, où ʾAvraham s'arrête — Bereshit 12:6
    **moreh**      l'intraduisible du §2.5 — celui qui pointe du doigt la direction

Les deux tombent sur le lemme `moreh`, et il n'existe **qu'un seul fichier** :
`lexique/Moreh.md`, qui est entièrement la fiche du **concept** — *yarah*, la
racine que la *Torah* partage, la place du **moreh** parmi les cinq offices. Le
lieu n'y est pas mentionné.

Donc le lecteur qui touche le nom du chêne — sur le site **comme sur iOS** —
reçoit la leçon sur l'office d'enseignant. Le site ne rate pas 214 fiches sur
215 : il en rate 214 et **se trompe sur la quinzième**.

**Le §2.10 avait prévu le cas et n'avait pas prévu celui-là.** Il réserve à
l'auteur les homographes connus — `Shem` le fils de Noach contre `**Shem**`
l'acte d'existence, `Adam` le personnage contre `**ʾadam**` le générique — et
note que la casse ne les sépare pas. `Moreh` est **le troisième**, arrivé par la
porte de derrière : il n'est né ni d'un récit ni d'une décision, mais du jour où
`**moreh**` a été déclaré intraduisible, alors que `[[Moreh]]` existait déjà
dans un chapitre verrouillé.

> **Un intraduisible neuf peut percuter un Shem ancien, et rien ne le dit.**
> Déclarer un mot au §2.5 crée un lemme ; si `lexique/` porte déjà ce lemme pour
> un porteur, les deux fusionnent en silence. Aucun contrôle ne compare les deux
> index — et c'est exactement pourquoi celui-ci a été trouvé en mesurant leur
> intersection pour tout autre chose.

**À trancher par l'auteur**, et par lui seul : le §2.10 le dit, un homographe est
un arbitrage verset par verset.

**Ce qui reste à décider, et qui n'est pas à cette session** : embarquer
`shemot.json` et lui donner sa branche de résolution, ou cesser de colorer ce
que le site ne peut pas ouvrir. La seconde est pire pour le lecteur ; la
première est du travail dans `ONTBibleWebapp`. L'arbitrage revient à l'auteur.

### Le contrôle qui décide s'exécute au push — donc il n'a rien dit

**Trois constructions, sur trois états du vault, avec le même pipeline :**

    93c664b   la tête poussée sur origin       0 lien mort   vert
    125df42   la veille de la journée          9 liens morts, 6 lemmes
    ca8cbeb   la tête locale d'aujourd'hui     9 liens morts, 6 lemmes — la même liste

**La journée n'en a introduit aucun.** Les deux listes sont identiques à
l'octet. Les neuf viennent de la veille : `af94fdf` a posé `[[Yehoshua]]`,
`[[Yericho]]` et un `**shiphchah**` dans une glose de *Bereshit* 12 ; `e16a1f2`
a posé `[[Ashur]]`, `[[Levanon]]` et `[[Yaʿaqov]]` dans le *Sefar Gibbaraya*.

Le `**shiphchah**` mérite d'être nommé à part : la passe du 8 septembre avait
converti ce mot en `shifchah`, quarante-six fois, sur décision de règle. Le
lendemain, une glose neuve l'a réécrit **à l'ancienne graphie**, dans un
chapitre verrouillé.

> **Une passe corrige le corpus ; elle ne corrige pas la main qui écrira demain.**

**Soldé dans la journée** — `5b077df` —, et la façon dont il l'a été vaut plus
que le correctif. Le relevé que cette session a transmis donnait les quatre
occurrences **dans *Bereshit* 12**. Elles étaient deux dans *Bereshit* 12 et deux
dans *Bereshit* 17.

La faute est une lecture de colonne : le rapport de construction titre
« **Vu d'abord** », et nomme donc le **premier** fichier, jamais le seul. Le
rapport est honnête ; c'est la lecture qui a serré. Qui aurait suivi la liste
transmise aurait corrigé *Bereshit* 12, vu le compte tomber de quatre à deux, et
laissé le contrôle rouge **sans comprendre pourquoi**.

> **Une colonne qui dit « vu d'abord » ne dit pas « vu là ».** Un rapport qui
> nomme un premier exemplaire se lit comme s'il nommait un emplacement, et rien
> dans la ligne ne détrompe.

Ce n'est pas la vérification qui l'a rattrapé, c'est **le refus de croire le
relevé d'un pair** : la session du vault a refait la mesure au lieu de suivre la
liste, puis a rebalayé deux fois — vingt-trois formes hébraïques en `ph`
cherchées nommément, puis **tous** les termes en gras portant `ph`, sans liste.
Les deux rendent les mêmes quatre. C'est la règle du §2.9 tenue jusqu'au bout :
*on énumère les formes hébraïques, on ne soustrait pas les mots français.*

Le compte de liens morts est donc passé de neuf à **cinq** dans la journée. Les
cinq qui restent sont les cinq fiches de **Shemot** à écrire.

**Et le contrôle n'a pas parlé, parce qu'il ne pouvait pas.** `eprouver`
s'exécute sur pull request. Les soixante-dix commits qui portent le défaut sont
**restés en local** : le distant de la branche est encore à `93c664b`, où tout
était vert. Le dernier verdict connu de cette branche date du 8 septembre et
porte sur un état vieux de soixante-dix commits.

> **Un souvenir vert d'`origin` n'est pas l'état de `HEAD`.**

C'est la « prémisse périmée » que ce journal a déjà nommée, vue depuis
l'intégration continue plutôt que depuis un `grep` : la mesure était juste, et
elle ne dit plus rien de ce qu'on tient. Le remède est le même — construire
avant d'affirmer, et non relire un tableau vert.

### Une liste blanche protège de ce qu'elle exclut, jamais de ce qu'elle inclut

**Le fait.** La passe du 8 septembre, qui rend le het par `ch`, a converti
quatre-vingt-neuf `Haran` en `Charan`. Ils n'étaient pas le même mot :

    הָרָן   he     le fils de Terach, père de Lot
    חָרָן   het    la ville où Terach s'arrête

La passe avait été bâtie avec soin pour **ne pas** toucher *Pharaon*,
*Euphrate*, *orphelin*, *Memphis*. Elle a tenu cette promesse-là entièrement.
Personne ne lui a demandé si les formes qu'elle **contenait** étaient bien
celles qu'elle croyait.

> **Une liste blanche répond de ses exclusions. Ses inclusions, personne ne les
> relit — elles ont l'air d'être la réponse.**

Le contrôle qui manquait ne coûtait rien : regarder l'hébreu du mot avant de
changer sa translittération. C'est lui qui a tranché, sur les lemmes Strong de
`sources/he-wlc/Gen.jsonl`, qui séparent le 2039 du 2771a sans qu'on ait à en
juger.

**Séparés le 10 septembre**, et vérifié à la construction : `shemot.json` passe
de 214 à 215 entrées, `haran` s'ajoute, `charan` reste, et **ni l'un ni l'autre
n'apparaît** en « Shemot sans fiche » ni parmi les liens morts.

### Le corpus s'était mis à tirer du sens de son propre défaut

C'est la partie qui fait peur, et elle vaut plus que l'erreur elle-même.

Pendant deux jours, deux **Shem** distincts ont porté la même graphie. Les
gloses **verrouillées** de *Bereshit* 11 se sont mises à **l'expliquer** :
« les deux formes sont identiques en translittération française », « l'homonymie
n'est pas fortuite dans un texte où les **Shem** portent la destinée ». Et le
§12 du `CLAUDE.md` inscrivait « Charan personne / Charan ville (homonymie
délibérée) ».

> **Un artefact d'outil relu comme un fait du texte, et commenté comme tel dans
> un fichier verrouillé.**

Le corpus est fait pour trouver du sens ; c'est son office. Quand le défaut lui
arrive sous la forme d'une coïncidence lexicale, il fait ce qu'il sait faire, et
il le fait bien. Rien dans l'exercice ne distingue une homonymie du texte d'une
homonymie de notre translittération — sauf **regarder l'hébreu**, ce que la
glose n'avait pas à faire pour être bien écrite.

La règle qui l'interdisait était déjà écrite, une section plus haut : celle du
he final, qui refuse que `Elisha` porte à la fois אֱלִישָׁה et אֱלִישָׁע. Le même cas,
sur l'initiale au lieu de la finale — et la passe l'a produit **le jour même où
cette phrase était écrite**.

> **Une règle n'empêche que ce qu'on pense à lui soumettre.**

### Une règle syntaxique ne se vérifie pas sur la syntaxe

**Le §4.17 est né d'une erreur de la veille.** *Bereshit* 13:10 avait été aligné
sur 1:4 au motif que la construction hébraïque était identique — `וַיַּרְא` +
`אֶת` + objet plein + `כִּי`.

En reprenant les **cinq** occurrences de cette construction dans *Bereshit* :
quatre étaient déjà tranchées par des gloses verrouillées, et **deux d'entre
elles disaient l'inverse** de la règle qu'on croyait appliquer. Le regard des
fils d'**ʾElohim** sur les filles (6:2) et celui des Mitsrim sur l'**ʾIshah**
(12:14) sont rendus d'un seul verbe, délibérément : la glose de 12:14 va jusqu'à
**insister** que le verbe unique est le point.

> **Une construction identique ne demande pas un rendu identique. La syntaxe dit
> ce qui est écrit ; elle ne dit pas ce que la scène fait.**

La marche à suivre, portée au §4.17 : regarder ce qui suit le verset, regarder
qui regarde, et **regarder ce que les gloses du corpus disent déjà** — elles
portent souvent l'arbitrage, écrit avant que la règle ait été formulée.

Et le §4.17 va plus loin que le verbe *raʾah*, sur décision de l'auteur : *on ne
fait pas des mathématiques linguistiques ; le vivant peut être singulier.* Une
restitution sert le sens, un système se sert lui-même — quand les deux
divergent, c'est le sens qui commande.

### Une garde peut casser le contrôle qu'elle définit

`sessions/` est exclu des balayages du dépôt : ce sont les transcriptions de ce
que l'auteur a tapé, et corriger l'orthographe de ce que quelqu'un a écrit n'est
pas une correction, c'est une réécriture. La journée a posé un `sessions/README.md`
pour que cette garde soit lisible plutôt que sue.

Le `README` portait un témoin de comptage — « il doit rester exactement *n*
occurrences de tel mot dans ce dossier » — et **citait ce mot deux fois dans sa
propre page**. Le compte est passé de *n* à *n+2* le jour où la garde a été
écrite.

> **Une page qui définit un compte fait partie de ce qui est compté.**

Réparé dans la journée, en coupant le mot dans la citation : le dossier rend de
nouveau le compte attendu, et la page le dit d'elle-même.

Le motif n'est pas anecdotique : c'est celui du §13.2 et celui du périmètre du
§2.5 — un document qui énonce une règle est lui-même dans le champ de la règle,
et personne ne pense à s'y regarder.

### Un zéro est vrai pour ce que l'instrument cherche, faux pour ce qu'il prétend mesurer

La passe de casse sur `**shem**` / `**Shem**` (§2.5 : majuscule après
déterminant) a corrigé trente-six occurrences dans neuf fichiers, puis annoncé
« reste après déterminant : 0 ». Il en restait **neuf**.

Le motif énumérait les déterminants **en minuscules seulement** —
`le|son|leur|du|des|ce|un` —, si bien que « Le **shem** » en tête de phrase et
« Leur **shem** » après un point ne matchaient pas. **Cinq des neuf étaient dans
le seul *Bereshit* 17**, le fichier où la même passe en avait corrigé dix.

Le zéro était exact pour ce que l'instrument cherchait, faux pour ce qu'il
prétendait mesurer.

> **Un zéro se rapporte avec son outil.** Et un zéro est ce qu'on vérifie le
> moins, parce qu'il ne laisse aucun appariement à relire — c'est l'endroit
> exact où un instrument mal réglé passe inaperçu.

**Et ce n'est pas un contrôle qui l'a trouvé** : c'est la session qui travaillait
dans *Bereshit* 17 et qui l'a vue en passant. Aucun relevé n'allait la chercher,
puisque le relevé disait zéro.

Trois autres divergences remontées le même jour ont dû être **rejetées** pour la
raison inverse, et elle mérite d'être gardée : `**Nephilim**`, `**ʿirin**` et une
prétendue contradiction du §2.9 étaient toutes trois des faux positifs, lus dans
les passages du `CLAUDE.md` qui **racontent une graphie abandonnée**. Un document
qui garde l'histoire de ses règles offre à qui le parcourt trois graphies mortes
pour une vivante, et rien dans la ligne ne dit laquelle est laquelle.

> **Prémisse périmée non pas dans le dépôt, mais dans la phrase lue.**

### « Attesté » compte le gras, pas ce qui s'atteint

Un chiffre du rapport a bougé sans que rien ne se perde, et il vaut d'être
expliqué avant que quelqu'un ne le lise comme une régression :

    Entrées attestées dans le corpus rédigé    71 → 70

L'entrée qui sort est `tevah`. La journée a retiré son unique gras — `**tevah**`
dans *Sefar Gibbaraya* 10:17 — et le retrait est **juste** : `tevah` est un
terme du §3.2, rendu « arche », pas un intraduisible du §2.5, et le gras y était
un défaut.

Mais la fiche reste atteignable : `dist/books/bereshit.json` porte toujours
**quatre** nœuds `translit` dont la `cible` est `term/tevah`, posés par les
niveaux 3 `(*tevah* / תֵּבָה)`. Aucun lecteur ne perd l'accès.

> **Le compte des « attestées » mesure le gras, non la portée.** Deux questions
> voisines, un seul mot pour les dire — et c'est le genre d'écart qui a déjà
> laissé passer un défaut le 9 septembre, quand le rapport normalisait autrement
> que le consommateur.

### Ce que ça demande à chaque dépôt

- **`ONTBibleTranslation`** — **cinq** fiches de **Shemot** à écrire avant que la
  branche puisse être poussée sans rougir `eprouver` : `Ashur`, `Levanon`,
  `Yaʿaqov`, `Yehoshua`, `Yericho`. Le sixième lemme, le `**shiphchah**` des
  *Bereshit* 12 et 17, a été soldé dans la journée. C'est de l'écriture de
  corpus : elle revient à la session qui tient le vault, pas à celle qui mesure.
- **`ONTBibleApp`** — rien à porter. Le §4.17 n'a produit aucun lemme, vérifié
  dans `pipeline/src/reference.rs` : `read_tagged_terms` ne s'exécute que sur la
  section numérotée `2.5`, `read_fixed_terms` sur `^3\.[123]$`, et le motif des
  formes exige des **accents graves** autour du gras — un `**terme**` de prose
  n'est jamais lu. `glossary.json` reste à 139 entrées avant et après. La couche
  des **Shemot** y est complète, couleur et fiche.
- **`ONTBibleWebapp`** — la moitié de la couche des **Shemot** est à finir, et
  c'est le seul vrai chantier ouvert par la journée. Voir plus haut.

### Deux dettes constatées en passant, et non traitées ici

- **Les quatre `SYNCHRONISATION.md` divergent**, et divergeaient avant cette
  entrée : `concorder-la-synchronisation.py` rend trois empreintes de tronc
  commun pour trois dépôts, donc **aucune référence**. La PR #83 du vault porte
  déjà les entrées manquantes de l'app ; elle n'est pas fusionnée, et le site
  n'a pas son équivalent. Cette entrée est ajoutée identique aux trois — elle ne
  réduit pas l'écart préexistant, et il ne fallait pas qu'elle le fasse en
  silence.
- **Le nœud `renvoi` de la quatrième couche est déjà rendu par les deux
  liseuses**, alors que le §2.11 demande de ne pas encore en écrire. Le site
  l'affiche coloré et **assume** de le laisser inerte, commentaire à l'appui.
  iOS lui pose un lien `ont://chuqqah/<cible>` que **`Router.swift` ne route
  pas** : le `switch` couvre `term`, `shem`, `verse`, `share`, `read`, puis
  `default: return false`. Le jour où une **chuqqah** portera un `((…))`, iOS
  soulignera un lien mort là où le site aura été honnête. Rien ne le signale
  aujourd'hui, puisque le vault n'en écrit aucun.

---

## 11 septembre 2026 — la détection avait quadruplé, la navigation était tombée à zéro

L'auteur ouvre l'app et dit trois choses : pas de pointillé, la fonctionnalité
annoncée n'apparaît pas, et « les ref de verset ne sont vraisemblablement pas
cliquables ». Les trois étaient vraies, pour trois raisons différentes, et
aucune n'était celle qu'on aurait devinée.

### Le renvoi biblique, vu par deux mécanismes qui s'ignorent

`renvois.rs` résout depuis toujours les renvois écrits en clair — « Bereshit
1:4 » — et les rend navigables. Il ne crée **pas** de nœud nouveau, et son
en-tête dit pourquoi : un tag inconnu fait lever les liseuses installées. Il
réemploie donc `Inline::Link` avec une adresse absolue vers `ontbible.com`.
Sur `dev`, ==221 renvois cliquables==.

La branche `indexer-les-renvois-bibliques` introduit `Inline::Reference`, qui
porte le livre, le système de numérotation, le chapitre et la portée. Bien plus
riche : ==915 détectés==. Et ==0 résolu==.

La cause est mécanique et invisible. `renvois::lier` ne découpe que du **texte
nu**. Depuis que `parse_inline` reconnaît la référence à la lecture, il n'y a
plus de texte nu à découper quand `lier` passe — le nœud existe déjà. Le
mécanisme ancien n'a pas été débranché : il a été rendu sans objet.

**Un nœud qui dit mieux ce qu'une chose *est* peut supprimer ce qu'elle
*faisait*.** Rien ne rougit : les deux modules compilent, leurs tests passent,
et le corpus sort avec quatre fois plus d'information et plus aucun lien. Le
défaut n'existe qu'entre les deux, et aucun des deux ne le voit.

### Trois conteneurs, et un seul était visité

La jointure posée, il restait ==80 références non résolues à tort== — vers
Bereshit 1, qui existe depuis le premier jour. Elles vivaient dans les blocs
`list` et `table`, dans les **notes de pied** et dans les **nœuds de titre**.

`lier` ne visitait que `blocks`, et ne l'a jamais fait autrement. Le trou avait
l'âge du module. Il ne se voit pas parce qu'==une référence non résolue
ressemble exactement à du texte==.

Les deux `match` sont désormais exhaustifs, sans `_` : un bloc ou un nœud qui
s'ajoute cesse de compiler au lieu de s'oublier. ==707 sur 915==, et zéro à
tort — les 208 restantes visent des livres que personne n'a traduits, et
`None` le dit plutôt qu'un identifiant bien formé vers rien.

### Le nombre que personne ne comparait

Trois sessions — iOS, Android, le site — ont tenu pendant une journée que
`CONTRAT_DES_NOEUDS` (3) et `CorpusUpdater.schema` (2) étaient en désaccord, et
se sont recommandé mutuellement de monter les gardes des liseuses. **Suivi, le
conseil faisait refuser le corpus publié à toutes les installations.**

Il y a **deux manifestes** :

| fichier | écrit par | ce que les liseuses en font |
|---|---|---|
| `dist/manifest.json` | le pipeline | rien — seul `generatedAt` est lu, du bundle |
| `corpus/manifeste.json` | `corpus-publie.py`, dans `ONTBibleWebapp` | ==`schema` est comparé== |

`contrat` ne traverse jamais le second. La semence était une phrase dans le
commentaire du champ, côté pipeline : « c'est ce nombre que les liseuses
installées comparent au leur ». Fausse, et recopiée de session en session.

Ce qui l'a tranché est une ligne de `CorpusUpdater.swift` — « 2 depuis 1.0.3,
où l'accentuation a changé de nom sur le fil ». ==Le nombre était nommé, daté
et justifié depuis le début. Trois sessions ont raisonné sur ce qu'il devait
valoir sans aller lire ce qu'il valait.==

Et l'objection qui a clos le sujet vient du site : une garde sur le `contrat`
garderait ce que le pipeline **déclare**, pas ce qu'il **émet**. Elle aurait
laissé passer `Renvoi`, qui vit dans le schéma de `dev` sans ce champ. Le site
garde donc sur le contenu — il parcourt les nœuds réellement émis et refuse un
type hors liste. Protéger les installés reste le geste de la 1.0.3 : monter
`schema` côté liseuses, livrer, **puis** publier.

### `device` ne nomme pas une seule chose

La session Android relève `CONTRAT_DES_NOEUDS` : **0 occurrence**, avec témoin
positif au même instrument. La session iOS relève : **4 occurrences**, dont la
constante à 3. Les deux mesures sont exactes.

    git log --oneline -1 device          →  a29d7ec
    git log --oneline -1 origin/device   →  25c219f
    git rev-list --count device..origin/device  →  99

==La branche locale `device` avait 99 commits de retard.== `git show
device:<fichier>` rend alors un fichier vieux de trois jours sans le moindre
avertissement.

**Sur un arbre que sept sessions partagent, une référence locale n'est à jour
que si quelqu'un l'a tirée.** Interroger l'état partagé se fait par
`origin/<branche>`, et `git fetch` avant de conclure. C'est la même forme que
tout le reste de la journée : un instrument exact appliqué à autre chose que ce
qu'on croit mesurer.

### Deux arbitrages qui ont corrigé un raisonnement cohérent

L'auteur, l'écran sous les yeux, a renversé deux décisions prises ici. Les deux
raisonnements se tenaient et regardaient la mauvaise chose — ==ce que le geste
*est*, au lieu de ce que le lecteur a sous les yeux en le faisant==.

**« Je veux qu'il soit selected. »** On avait choisi de viser sans désigner : un
renvoi est un détour, et la carte d'actions répond à une question qu'on n'a pas
posée. Mais arriver dans une unité de trente versets sans que rien ne marque
celui qu'on venait chercher, c'est arriver nulle part. La désignation n'est pas
le préambule d'un partage, c'est la réponse à « lequel ».

**« Le retour doit me ramener au bon chapitre et au bon niveau de scroll. »**
Le routeur **remplaçait** la pile pour tout lien. C'est exact quand on *entre*
dans le corpus — widget, carte du jour, lien reçu : le lecteur n'en venait pas.
Un renvoi est l'inverse, une *sortie* depuis une lecture en cours.

| geste | la pile |
|---|---|
| widget, carte du jour, lien reçu | **remplace** — le retour mène au sommaire |
| renvoi touché dans une glose | **empile** — le retour rend la lecture |

Deux pièges rencontrés : ne pas empiler sur soi-même (un renvoi peut viser
l'unité qu'on lit déjà), et poser le livre sous l'unité quand la pile est vide
(le renvoi peut être touché depuis une fiche du lexique).

### Ce que ça change pour chaque dépôt

- **ONTBibleApp** — `Inline::Reference` porte `cible: Option<CibleDeLaReference>`
  (`livre`, `unite`, `verset`), omise quand le livre n'est pas traduit. Les
  trois liseuses doivent la lire. Android l'a portée dans la même journée, et
  sans `NavHost` : sa pile est tenue à la main, et rien n'y survit tout seul —
  `remember` et non `rememberSaveable`, parce qu'==un retour faux après mort du
  processus est pire qu'un retour perdu==.
- **ONTBibleWebapp** — `reference` **et** `renvoi` doivent entrer dans la liste
  des types connus **avec leur rendu**, sinon la garde de publication refuse.
  C'est le comportement voulu.
- **ONTBibleTranslation** — rien à porter. Les 208 références inertes visent des
  livres non traduits ; elles se résoudront d'elles-mêmes à mesure que le vault
  avance, sans que personne n'ait à y toucher.

---

### 11 septembre 2026 — deux manifestes portent presque le même nom, et on les a confondus

Le site publie `manifeste.json` sur `/corpus/`. Le pipeline écrit
`manifest.json` dans `dist/`. **Ce ne sont pas les mêmes fichiers, et ils ne
portent pas les mêmes nombres :**

| fichier | qui l'écrit | ce qu'il porte |
|---|---|---|
| `dist/manifest.json` | le pipeline | `schema: 1`, `contrat: 3` |
| `/corpus/manifeste.json` | `corpus-publie.py`, chez le site | `schema: 2` |

La liseuse récupère `ontbible.com/corpus/` — **celui du site** — et compare
**son** `schema` au sien. Le `contrat` du pipeline ne l'atteint jamais.

#### Le défaut vu, le correctif faux, et ce qui a sauvé la mise

La session du pipeline a signalé, à juste titre, que le `2` du site était écrit
en dur et ne bougeait pas quand un type de nœud apparaissait. Elle a demandé de
recopier son `contrat` à la place. C'est ce qui a été fait, et **c'était faux** :
publier 3 aurait fait refuser le corpus **entier** par toutes les liseuses
installées, qui comparent en égalité stricte et sont à 2.

Ce qui l'a arrêté n'est pas la relecture du correctif — il compilait, onze
chemins l'éprouvaient, et le tableau était vert. C'est **la lecture de la
liseuse**, et une seule ligne :

    CorpusUpdater.swift:87   « La version du manifeste que ce code sait lire.
                               2 depuis 1.0.3, où l'accentuation a changé de
                               nom sur le fil. »

Le nombre était donc déjà nommé, déjà daté, déjà justifié — dans le dépôt
d'à côté, à l'endroit exact où la question se pose. Trois sessions ont raisonné
une heure sur ce qu'il devait valoir sans aller lire ce qu'il valait.

#### La distinction qui manquait, et elle vaut bien au-delà d'ici

> **Une valeur dont l'unique devoir est de *suivre* une autre se recopie.**
> **Une valeur *copropriétaire* de deux parties se garde par une mesure.**

`contrat` est de la première espèce : il suit `CONTRAT_DES_NOEUDS`, et l'écrire
à la main est une faute. `schema` est de la seconde : il est le numéro de
compatibilité du **fil**, tenu d'un commun accord par le script de publication
et les deux liseuses. Il se monte délibérément, dans le même lot qu'une liseuse
qui sait lire la nouveauté.

Le défaut n'était donc pas qu'il soit écrit à la main. **C'est que personne ne
le mesurait contre quoi que ce soit.** Le premier correctif a supprimé le
littéral — et un littéral gardé vaut mieux qu'une recopie fausse.

#### On garde sur le contenu, jamais sur l'attestation

Le correctif refusait de publier quand `contrat` manquait. Il gardait une
**déclaration**, et c'était faux deux fois : une déclaration absente se lisait
comme un danger, une déclaration présente comme une garantie.

Or ce qui met une liseuse en danger n'est pas ce que le pipeline *dit*, c'est ce
que le corpus *contient*. La variante `Renvoi` existe déjà dans le schéma de
`dev` **sans** le champ `contrat` : la garde sur l'attestation aurait laissé
passer exactement le cas qu'elle prétendait couvrir.

La garde regarde donc le corpus, et refuse tout type de nœud hors d'une liste
figée **à côté** de `SCHEMA_DU_MANIFESTE` — les deux ne se déplacent que dans le
même commit, avec la liseuse qui sait lire le type nouveau. Dix-sept types
relevés le 11 septembre ; un `renvoi` planté est refusé quoi que déclare le
manifeste.

C'est plus long à écrire qu'un nombre recopié. C'est la seule mesure qui ne
puisse pas mentir.

#### Trois choses de forme, apprises au passage

- **Ne rien trouver n'est pas trouver zéro.** Deux témoins positifs : la garde
  refuse si elle ne lit aucun nœud, et si elle ne relève aucune liseuse. Sans
  eux, un chemin renommé chez le pipeline ferait passer la garde en silence, et
  son silence se lirait comme un accord.
- **Retirer un littéral casse ceux qui le lisaient.** Une étape de CI relevait
  le `"schema": 2` par `sed` pour le comparer à la liseuse en vente. En le
  retirant, son relevé rendait une chaîne vide et elle **tuait le déploiement**
  sur un désaccord qui n'avait pas eu lieu. Avant d'en retirer une, chercher qui
  la lit.
- **Une liseuse en avance n'est pas une panne.** C'est l'ordre voulu — le
  lecteur d'abord, ce qu'il lit ensuite. La garde le dit et continue ; elle ne
  refuse que devant une liseuse **en retard**, et le plafond qui compte est celui
  de la version en vente, la seule qui soit dans des mains.

#### Et un défaut bien vu ne garantit pas le correctif proposé

La session du pipeline avait raison sur le mécanisme, et s'est trompée sur les
nombres — puis est revenue le corriger d'elle-même. Elle avait annoncé
`contrat = 4` quand `origin/device` en porte 3.

Un correctif reçu d'une session voisine se mesure comme tout le reste, **y
compris quand il vient de celle qui a vu le défaut la première**. Et la mesure
utile n'était pas dans les branches qu'on a comparées : elle était dans le
commentaire du fichier qu'on cherchait à protéger.

---

## 11 septembre 2026, l'après-midi — le simulateur est un appareil sans main

L'auteur : « c'est bizarre, le long press fonctionne sur le sim mais pas sur mon
iPhone ». **Quatre causes empilées, et aucune ne suffisait seule.** Trois
corrections plausibles ont été posées avant qu'une sonde d'une ligne ne tranche.

### Les quatre silences

**Le geste n'existait pas en prose continue.** Il était posé sur `VerseRow`, la
branche des versets séparés. L'auteur lit en prose ; l'appareil de mesure, non.
==Les deux appareils ne rendaient pas la même vue== — et la comparaison qui
fondait tout le raisonnement ne comparait donc rien.

**La feuille était présentée depuis une vue trop imbriquée.** Une feuille
attachée sous une pile paresseuse est ignorée **sans un mot** : pas d'erreur,
pas de ligne de journal, rien. Elle est désormais tenue au niveau du chapitre,
et les deux modes de lecture y poussent leur demande.

**L'état posé depuis un rappel UIKit ne réveillait pas SwiftUI.** Le rappel
arrive pendant le traitement du toucher, hors du cycle de rendu : la
modification était bien enregistrée, et rien ne la relevait.

**La sélection de texte du système gagnait le geste.** Relevée sur une **capture
de l'auteur**, le pavé gris couvrant tout le bloc. Un toucher synthétisé
n'appelle pas l'interaction de texte : ==aucun banc ne pouvait la montrer==.

### Pourquoi le simulateur passait, et l'appareil non

`LongPressGesture` abandonne dès que le doigt s'écarte de `maximumDistance`, qui
vaut **10 points** par défaut. Le simulateur est piloté par un pointeur qui ne
bouge pas : le geste y part toujours. Un doigt tremble.

Le SDK nomme lui-même la différence — `GestureInputKinds` distingue
`directTouch` de `pointer`. ==Le simulateur n'est pas un appareil plus petit,
c'est un appareil sans main== : il a l'écran, le système et la mémoire, il n'a
pas la main. Et les gestes sont précisément ce qu'il ne sait pas éprouver.

Le remède n'élargit pas la tolérance — ce qui laisserait le geste concurrent de
la zone défilante, et l'un des deux perdrait. `UIGestureRecognizerRepresentable`
fait entrer un vrai `UILongPressGestureRecognizer` dans l'arbitrage d'UIKit, qui
sait de naissance cohabiter avec un `UIScrollView`. On ne départage plus deux
gestes, on laisse le système le faire.

### Une hypothèse n'est pas un diagnostic, même quand elle est vraie

Les trois premières corrections ont été annoncées comme des causes **trouvées**.
C'étaient des causes **possibles** — et chacune était vraie, ce qui est plus
coûteux qu'une erreur franche : une fois réparée, le symptôme ne bouge pas, et
le raisonnement qui l'a produite sort intact.

La sonde qui a tranché ne demandait qu'une chose — ==« est-ce que le geste
part ? »== — et elle n'avait pas été posée. Séparer « ça ne part pas » de « ça
part et rien ne suit » coûtait une ligne, et faisait tomber deux hypothèses d'un
coup.

Le correctif du troisième silence s'est retourné à son tour, et c'est la mesure
sur l'appareil qui l'a dit : reporter d'un tour de boucle — `Task { @MainActor }`
— **empêche** la feuille de s'ouvrir, là où l'appel immédiat dans le rappel la
laisse passer. L'explication était plausible et fausse. Elle est écrite dans
`ONTAppuiLong`, au-dessus de la ligne qu'elle justifie, et non ici.

### La même forme, quatre fois dans la journée — et trois sont déjà écrites

Un instrument exact braqué sur autre chose que la question. Les trois autres
occurrences sont au journal, chacune à sa place, et il ne s'agit pas de les
redire :

- le contrôle d'inventaire du pipeline trouvait ses preuves dans `Schema.swift`
  et `Schema.kt`, **que le pipeline venait d'écrire lui-même** à l'étape
  suivante — vert au premier passage, rouge au second. Entrée « le contrôle
  lisait ce que le pipeline venait d'écrire » ;
- `device` en local avait **99 commits de retard**, et deux sessions ont compté
  `CONTRAT_DES_NOEUDS` sur deux objets différents — 0 d'un côté, 4 de l'autre,
  les deux mesures exactes. Entrée « la détection avait quadruplé, la navigation
  était tombée à zéro » ;
- un plafond de « 118 fiches » relevé sur un `dist/glossary.json` daté du
  **8 septembre**, antérieur à une passe de renommage : il portait encore
  `nephilim`. Le bon chiffre est 133. Entrée « deux jointures qu'on croyait être
  une seule ».

Ce qu'aucune ne dit seule, et qui ne se voit qu'en les mettant côte à côte : une
branche en retard se rattrape par `git fetch` et se lit par `origin/<branche>`,
mais ==un artefact engendré n'a pas de date visible dans sa mesure==. Le
simulateur est de la même famille sans être un artefact : il rend fidèlement un
état du monde qui n'est pas celui qu'on interroge.

    un banc sans main ne mesure pas un geste
    un artefact engendré ne porte pas sa date

### Ce que ça change pour chaque dépôt

- **ONTBibleApp** — `ONTAppuiLong` vit dans `ONTDesignSystem`, et son extension
  `ontAppuiLong` est **hors** du `#if canImport(UIKit)` : enfermée dedans, elle
  disparaissait pour macOS, et la liseuse du Mac cessait de compiler sur un
  geste qu'elle n'emploie même pas. Là où le pont n'existe pas, on retombe sur
  le geste de SwiftUI, qui ne connaît pas la position et rend le centre — mieux
  vaut désigner le verset du milieu que n'ouvrir rien. **Android porte les mêmes
  deux modes de lecture** : un geste posé sur une seule des deux branches y
  produira le même silence, et cela se vérifie sur un appareil, pas sur
  l'émulateur.
- **ONTBibleWebapp** — rien à porter, et la raison vaut d'être écrite plutôt que
  supposée : le site n'a pas d'appui long, et sa sélection de texte est celle du
  navigateur. Ce qui lui revient est la leçon, pas le correctif — un navigateur
  sans tête est lui aussi un appareil sans main.
- **ONTBibleTranslation** — rien à porter. La feuille ouvre le verset hébreu et
  se joint au vault par ce que les fiches déclarent ; ce contrat est celui de
  l'entrée « deux jointures qu'on croyait être une seule », et il n'a pas bougé
  cet après-midi.

---

### 8 septembre 2026 — une PR peut porter une condition que sa branche ne connaît pas

**La règle, d'abord, parce que c'est elle qui sert.**

> Toute PR dont le corps porte une réserve de l'auteur — le bloc
> ==⚠ Ne pas fusionner sans un mot de l'auteur== — exige, avant fusion, la
> réponse de l'auteur ==citée dans la PR==. Quelle que soit la branche.

Le ruleset dit ==ce que le dépôt autorise==. Le corps de la PR dit ==ce que
celle-ci attend==. ==Les deux se lisent.==

**Ce qui l'a fait écrire.** ONTBibleApp#232 a été fusionnée sans mot de
l'auteur. La branche visée était `device`, et le `CLAUDE.md` de l'app est
formel : *« `device` porte les signatures et interdit la réécriture, mais pas la
pull request : c'est la voie de travail »*. La règle générale permettait donc la
fusion, et elle a été vérifiée — pas crue — à l'API des règles :

    device   deletion · non_fast_forward · required_signatures
    dev      les mêmes, plus pull_request et required_status_checks

**Mais le corps de la PR portait, ligne 43 :**

> ## ⚠ Ne pas fusionner sans un mot de l'auteur
> Il a dit **comprendre** la correction, sans donner le feu vert.

Elle n'a pas été lue. Et il y a plus gênant que l'oubli : ==la même session avait
relayé trois fois à l'auteur que cette PR attendait son mot==, puis l'a fusionnée
sans le lui redemander. Ce n'est pas une contradiction pesée, c'est une réserve
oubliée pendant qu'on vérifiait autre chose.

**Ce que l'auteur a décidé** — par sélecteur, le jour même : ==garder la fusion
et sanctuariser la règle==. Le correctif était mesuré et bon — 235 liens morts
ramenés à 0 —, et détruire un correctif juste pour réparer un vice de forme
aurait coûté plus que le vice.

**Le motif, pour les trois dépôts.** Une permission de branche est ==générale et
permanente== ; une réserve de PR est ==particulière et datée==. La seconde
l'emporte, et elle ne se voit qu'en ouvrant la PR — jamais en interrogeant le
ruleset, qui répondra toujours que tout va bien.

C'est la forme exacte de ce que ce journal a nommé le même jour à propos des
mesures : ==l'instrument répond juste à la question qu'on lui pose==, et la
question n'était pas la bonne.

## 11 septembre 2026 — deux jointures qu'on croyait être une seule

Le chantier du lexique est parti d'une mesure : *Bereshit* 1-19 porte 6 478 mots
hébreux, 925 lemmes, et le vault n'avait que 356 fiches. Quatre agents ont été
lancés sur des lots disjoints pour combler l'écart.

**Les trois quarts des fiches assignées existaient déjà.** Le lotissement avait
été bâti sur un inventaire qui comparait des noms de fichiers à des lemmes sans
passer par la fonction de slug du pipeline — or elle retire les demi-anneaux.
`ʾamar.md` **est** la fiche du lemme `amar`, et l'inventaire ne le savait pas.

Le vrai manque était ailleurs, et il ne se voyait pas : les sections `## Formes`
ne déclaraient pas ce que le corpus écrit. Vingt-cinq formes attestées n'étaient
déclarées nulle part, donc vingt-cinq mots restaient **lisibles et inertes** —
et rien ne le signale, puisque ce n'est pas un lien mort.

### Une fiche sert le corps du texte ; elle ne sert pas le verset hébreu

C'est le fait structurel de la journée, et il a fallu la session iOS pour le
nommer. Le projet a **deux jointures**, et elles ne lisent pas la même chose :

    corps du texte     slug de la translittération d'un niveau 3   →  toutes les fiches
    verset hébreu      champ `hebrew` d'une entrée de glossaire    →  133 fiches sur 357

`glossary.json` est bâti sur le §2.5 et le §3 du `CLAUDE.md`, qui ne portent que
les intraduisibles et les rendus fixés. **224 fiches n'y ont aucune entrée**, donc
aucun hébreu déclaré, donc rien à joindre. Elles contiennent bien leur hébreu —
234 sur 239 au relevé — mais dans la prose : deux seulement l'avaient à un endroit
fixe.

Écrire une fiche ne rend donc pas un mot touchable dans le verset d'origine. Le
chantier avait été annoncé comme s'il le faisait.

### Décision de l'auteur — la Source vit dans la fiche

Section `## Source`, après les Formes : le numéro de Strong nu, et la forme
absolue hébraïque.

    ## Source

    559 · אָמַר

Le §3 aurait été l'autre emplacement, et il a été écarté sur la mesure : il est un
glossaire d'**arbitrages de traduction**, et l'y faire grossir de huit cents
entrées pour accueillir le vocabulaire ordinaire lui aurait fait changer de nature
— pour ne couvrir que 133 fiches sur 357.

Ce que le numéro achète est ==un mode d'échec==, non une commodité. Sans lui, la
liseuse doit deviner quel mot du verset ouvre quelle fiche, en ôtant les voyelles.
Deux mots peuvent avoir le même squelette, et une devinette fausse ne rend pas le
mot inerte : elle le rend **touchable vers la mauvaise fiche**.

    un squelette qui se trompe est silencieux
    un Strong qui se trompe est contredit par le témoin

164 fiches ont reçu leur Source, dérivée et non tapée : les formes que la fiche
déclare → leur hébreu dans le corpus → le lemme du témoin. Quand les formes ne
s'accordent pas sur un seul numéro, rien n'est écrit.

### Un instrument qui mesure deux fois la même chose rend des chiffres qui se ressemblent trop

La dérivation s'est trompée d'abord, et son symptôme mérite d'être gardé parce
qu'il est lisible **avant** de connaître la réponse.

J'indexais le témoin sur la forme vocalisée **et** sur son squelette consonantique
— donc je récoltais précisément les collisions que le numéro existe pour éviter.
Le relevé rendait des comptes rigoureusement égaux : 14 contre 14, 5 contre 5,
2 contre 2. Une égalité parfaite entre deux candidats n'est pas une ambiguïté du
monde, c'est le signe que **les deux branches ont fait la même requête**.

Repris en vocalisé seul, les comptes égaux sont restés. Ce n'était donc plus
l'instrument : c'est le témoin lui-même qui donne deux lemmes au même texte selon
le contexte. שֵׁם est 8034 et 8035.

La leçon n'est pas « vérifier deux fois ». Elle est qu'une **forme de sortie**
peut trahir un défaut d'instrument avant qu'on ait de quoi contrôler le fond.

### Le témoin faisait déjà la distinction, avec une donnée que le dépôt contenait

73 fiches portent deux numéros ou plus. C'est la liste des mots que notre
translittération confond et que le témoin sépare, et elle n'avait jamais été
produite.

    shem     8034 · 8035     le concept / le fils de Noach
    ʾadam     120 ·  121     l'humanité / le nom propre
    Hevel    1892 · 1893     « souffle » / le frère
    Sarai    8269 · 8297     « princes » / l'ʾIshah
    Charan   2771 a · 2771 b

La dernière ligne est la plus instructive. **Deux jours plus tôt**, l'auteur avait
séparé à la main `Haran` de `Charan`, après qu'une passe de translittération les
eut fondus — et le journal du 10 septembre décrit le coût : des gloses verrouillées
s'étaient mises à **expliquer** une homonymie qu'aucun manuscrit ne connaît.

Le témoin portait la distinction depuis toujours, et personne ne la lui avait
demandée. La passe fautive avait été bâtie sur une liste blanche de formes
translittérées ; ==une seule requête sur les lemmes du témoin l'aurait arrêtée==.

### Un artefact engendré n'a pas de date visible dans sa mesure

Le plafond a d'abord été annoncé à **118 fiches**. Le chiffre venait de
`ONTBibleApp/dist/glossary.json`, daté du **8 septembre à 14h53** — antérieur à la
passe `ph → f` du même jour, et il portait encore `nephilim`. Le bon chiffre est
133.

La mesure était juste ; elle ne l'était plus. C'est la **prémisse périmée** que la
note de concertation décrit, sous une forme qu'elle ne prévoyait pas : non pas une
branche non rafraîchie, mais un **fichier engendré** dont rien dans la lecture ne
dit l'âge. Un `git fetch` n'y aurait rien fait.

Le même jour, la session iOS a rencontré la même forme sur un autre terrain : deux
relevés exacts de `device`, l'un sur la locale en retard de 99 commits, l'autre sur
le distant. ==Trois fois dans la journée, sur trois terrains sans rapport.==

La parade est étroite et elle se dit : **un chiffre tiré d'un artefact engendré se
rapporte avec la date de l'artefact**, comme un zéro se rapporte avec son outil et
sa référence.

### Ce que ça change pour chaque dépôt

**ONTBibleTranslation** — le §2.5 ter porte la règle de la section `## Source`.
164 fiches l'ont ; 73 attendent un arbitrage de l'auteur, un par un comme
`Haran` / `Charan` ; 122 n'ont aucun appariement dans le corpus et attendent qu'il
les emploie. Deux homographes vivants restent ouverts : `yamim` — יַמִּים les mers
et יָמִים les jours sous une seule graphie — et `min`, dont le risque a été mesuré
nul aujourd'hui parce que le corpus n'écrit aucun `min` nu.

**ONTBibleApp** — le pipeline ne lit pas `## Source`. Tant qu'il ne l'émet pas,
les 164 numéros sont écrits et personne ne les reçoit ; il faut un
`source_declaree` à côté de `formes_declarees` (`reference.rs`), puis deux champs
sur l'entrée émise. `glossary.json` porte son propre `schema`, indépendant de
`CONTRAT_DES_NOEUDS`, et deux champs facultatifs ne cassent aucun décodeur. La
session iOS le prend, dans le même lot que sa jointure par `forms`.

**ONTBibleWebapp** — rien à faire aujourd'hui. Mais le site lit `dist/` comme
l'app : le jour où `glossary.json` porte une Source, il la recevra sans qu'on l'ait
prévenu. C'est la même remarque que le 10 septembre sur `prononciation.json`, et
elle vaut deux jours de suite.

---

## 11 septembre 2026, la nuit — une CI qui ne dit pas quelle branche elle juge

La chaîne `device → dev → beta-test → app-store` a été promue en entier. La
demande ne venait pas d'Apple : elle venait du **vault**, et ce qui l'a rendue
nécessaire ne se voyait depuis aucun des deux dépôts.

### Le checkout qui choisit sa branche tout seul

`eprouver.yml` du vault récupère le pipeline de l'app pour mesurer ses propres
fiches :

```yaml
- uses: actions/checkout@…
  with:
    repository: ONTBible/ONTBibleApp
    # ← pas de `ref:`
```

Sans `ref:`, `actions/checkout` prend la **branche par défaut du dépôt**. Pour
`ONTBibleApp`, c'est `app-store` — la plus ancienne de la chaîne, celle que
personne ne regarde entre deux revues d'Apple.

Le vault croyait donc éprouver « le pipeline de l'app ». Il éprouvait une photo
du 7 septembre.

| branche | `PLAFOND_LIENS_MORTS` | lit `## Source` |
|---|---|---|
| `app-store` *(défaut)* | 224 | non |
| `beta-test` | 224 | non |
| `dev` | 0 | non |
| `device` | 0 | oui |

La PR du vault qui apporte 244 fiches `## Source` rougissait sur un plafond
corrigé depuis des jours. **Aucun des deux dépôts ne pouvait le voir depuis chez
lui** : le vault lisait un nombre juste calculé par un code périmé, l'app avait
un code juste que personne n'interrogeait.

### Ce qu'une ligne absente coûte de plus qu'une ligne fausse

Une `ref:` fausse se corrige au premier échec — on lit le nom, on voit qu'il est
faux. Une `ref:` **absente** ne se lit nulle part : le comportement est correct
tant que la branche par défaut l'est, et bascule sans qu'une ligne du workflow
ne bouge. Le défaut est dans la *configuration du dépôt*, pas dans le fichier
qu'on relit.

**Une valeur par défaut implicite est une dépendance non déclarée.** La
promotion la satisfait aujourd'hui ; elle ne la déclare pas. Le correctif reste
à faire côté vault — épingler la référence explicitement, **même sur
`app-store`**.

### La garde de concurrence qui ne pouvait pas garder

Relevé en chemin, sur `tests.yml` de l'app :

```yaml
concurrency:
  group: tests-${{ github.ref }}
  cancel-in-progress: true
```

Un `push` sur `device` porte `refs/heads/device` ; la `pull_request` du même
commit porte `refs/pull/289/merge`. **Deux refs, deux groupes, aucun n'annule
l'autre** — la garde existe, elle est écrite, elle ne peut pas s'appliquer.

Mais elle n'est pas *inutile* pour autant, et c'est ce qui la sauve : les deux
runs ne testent pas la même chose. Le `push` éprouve `device` seul, la
`pull_request` éprouve **le résultat de la fusion**. Les fusionner en un seul
groupe supprimerait le second, qui est le seul des deux qui réponde à la
question posée.

**Ce n'est donc pas un doublon à supprimer, c'est un nom de groupe à corriger**
— et la distinction ne se voit qu'en lisant ce que chaque run mesure.

### Le filtre qui n'a vu que la bonne nouvelle

Le moniteur armé sur ces contrôles a annoncé « `tests` : pass » alors que la PR
restait bloquée. Il filtrait les états non-*pending* : deux runs portaient le nom
`tests`, l'un vert, l'autre encore en cours. Il a vu le vert et ignoré le reste.

**Un filtre qui ne retient que les états terminaux annonce le succès du premier
arrivé.** Le contrôle correct n'est pas « existe-t-il un vert », c'est « ne
reste-t-il aucun *pending* ».

C'est la même faute que celle qu'on venait de diagnostiquer, commise par
l'instrument qui servait à la diagnostiquer.

### Le journal a failli se faire écraser par la fin de son propre fichier

La PR #243 portait l'entrée du 8 septembre et n'avait jamais pu fusionner : elle
visait `dev`, les deux côtés ajoutaient en fin de fichier, et le conflit
s'aggravait à chaque entrée. Reprise en #291, depuis `device`.

**Le réflexe — ajouter au bout — aurait été faux.** Le journal est chronologique
croissant ; la fin du fichier, c'était le 11. Le 8 serait arrivé après le 11, et
se serait relu comme un journal sans en être un : on aurait lu *l'ordre des
fusions* en croyant lire *l'ordre des jours*.

Contrôlé par les titres, jamais par les lignes : 244 avant, 5 apportés, 249
après, zéro perdu. Un compte de lignes aurait annoncé le même succès sans rien
prouver.

### Ce que la promotion ne fait pas, contrairement à ce que son nom dit

`app-store` **ne soumet rien à la revue**. Vérifié dans `livraison.yml` avant d'y
aller, parce que le nom de la branche laisse croire l'inverse :

- `refs/heads/app-store` → `CANAL=appstore`, `GROUPE=` vide ;
- « Rattacher au groupe TestFlight » : `if: groupe != ''` → sautée ;
- job `distribuer` : `if: canal != 'appstore'` → sauté ;
- aucun appel à `appStoreVersionSubmissions` dans le fichier.

Le build monte sur App Store Connect et s'arrête. La soumission reste un geste
de l'auteur. Le prix réel du train, c'est **trois places de quota** — et aucune
n'avait été consommée ce jour-là.

### Ce que la promotion déclenche — et la preuve fausse qui disait l'inverse

**Cette section disait : « `app-store` ne soumet rien à la revue ». C'est faux,
et la façon dont je l'ai cru vaut plus que la correction.**

`livraison.yml` porte un job `soumettre`, conditionné `if: canal == 'appstore'`,
qui lance `.github/scripts/soumettre.py`. **Promouvoir vers `app-store` soumet à
la revue d'Apple.** Le 12 septembre à 02:35, ONT 1.0.6 est partie en
`WAITING_FOR_REVIEW`.

#### La preuve que j'avais apportée

> « aucun appel à `appStoreVersionSubmissions` dans le fichier »

Vraie, vérifiable, et sans rapport avec ce qu'elle prétendait établir. **Deux
raisons indépendantes de ne rien trouver :**

1. l'appel n'est pas dans le YAML, mais dans un script Python à côté ;
2. le script emploie `reviewSubmissions`, **pas** `appStoreVersionSubmissions` —
   et son en-tête explique en toutes lettres, ligne 21, pourquoi cet endpoint-là
   et pas l'autre.

Chacune suffisait à vider la sortie du `grep`. Aucune ne disait rien de la
soumission.

> **Un `grep` qui ne trouve rien mesure son propre motif, pas l'absence de la
> chose.** Chercher le mauvais nom dans le bon fichier, et le bon nom dans le
> mauvais fichier, rendent exactement la même sortie vide — et la même
> impression d'avoir vérifié.

#### Pourquoi elle était plus dangereuse qu'une simple erreur

Elle ne dormait pas dans un coin du journal. Elle a été **écrite dans le corps
de la PR #293**, portée à trois sessions, et l'une d'elles s'en est servie pour
confirmer ce qu'elle avait observé de l'extérieur — *« je l'avais constaté au tir
du cask, ta lecture de `livraison.yml` le prouve de l'intérieur »*.

Sa conclusion était juste pour d'autres raisons ; ma preuve, non. **Conforter
quelqu'un dans une conclusion juste par une preuve fausse lui retire sa raison de
continuer à chercher** — c'est un service rendu qui coûte une vérification.

#### Ce qui reste vrai de la section d'origine

Ces trois points-là tiennent, et ils sont vérifiés :

- `refs/heads/app-store` → `CANAL=appstore`, `GROUPE=` vide ;
- « Rattacher au groupe TestFlight » : `if: groupe != ''` → sautée ;
- job `distribuer` : `if: canal != 'appstore'` → sauté.

`app-store` ne distribue donc à **aucun groupe de testeurs** — c'est exact. Mais
« ne distribue pas aux testeurs » n'est pas « ne soumet pas à Apple » : le
quatrième job fait précisément ce que les trois premiers ne font pas. J'ai
conclu d'un ensemble de gardes fermées que la porte suivante n'existait pas.

#### Et l'annulation a tenu, ce qui se vérifie dans le log du second essai

Le job a été coupé 88 secondes après son départ, sans aucune sortie. Une absence
de sortie ne prouve rien — Python bufférise. Mais le log du **second** essai
imprime `build 260911.2142 : VALID` *avant* de créer la version : le premier
était donc encore dans `attendre_le_build`, qui attend cinq à trente minutes
qu'Apple traite le binaire. **Rien n'avait été créé.**

La preuve n'est pas venue de l'essai qu'on voulait juger, mais du suivant.

### Le site avait le même défaut, trois fois — et l'a trouvé parce qu'on l'a nommé

Prévenu, le site a relevé tous les `checkout` de ses workflows :

| dépôt cloné | ce que ses workflows demandaient |
|---|---|
| `ONTBibleApp` | `ref: dev` — explicite, dans les trois |
| `ONTBibleTranslation` | **rien**, dans les trois |

`deployer.yml`, `eprouver.yml`, `veiller.yml`. Le site construisait donc depuis
la bonne branche du vault — mais **par chance**, via une valeur qui vit chez
GitHub et pas dans ses fichiers. Corrigé chez eux, sans qu'aucun comportement ne
change aujourd'hui.

La nuance qu'ils relèvent vaut d'être gardée : leurs `checkout` de *notre* dépôt
ont échappé au piège parce que quelqu'un avait écrit `ref: dev` — **pas parce
que la règle était connue**. Sans cette ligne, le site se construisait depuis
`app-store`, deux paliers en arrière, et aucune de leurs gardes ne pouvait le
voir : elles mesurent toutes ce que le pipeline *produit*, jamais *lequel*.

### Et la même journée leur avait déjà appris la version haute

Ils ont publié un correctif qui confondait `dist/manifest.json` et
`corpus/manifeste.json`. Il compilait, onze chemins l'éprouvaient, la CI était
verte — et il aurait fait refuser le corpus par **toutes** les liseuses
installées. Ce n'est pas leur relecture qui l'a arrêté, c'est la lecture de
`CorpusUpdater.swift:87`, dans notre dépôt, où le nombre était nommé et justifié
depuis le début.

> **Un correctif éprouvé n'est pas un correctif juste — il est seulement
> cohérent avec ce qu'on a cru.**

Et la question qui l'aurait trouvé n'est pas *qu'est-ce que j'écris ?* mais
**qui lit ce que j'écris ?** Ils modifiaient du Python ; la réponse était dans
du Swift, chez nous, dans un dépôt qu'ils n'avaient aucune raison d'ouvrir.

Ça vaut pour notre troisième manifeste, celui des sources : le jour où quelqu'un
raisonnera sur son `schema`, la chose à ouvrir sera **le client qui le lit**, pas
le pipeline qui l'écrit.

### Un compte de titres conservé ne dit rien de leur structure

La session macOS a relu la réinsertion et relevé, à raison, que
« 244 avant, 5 apportés, 249 après, zéro perdu » **compte** les titres sans
regarder leur **niveau** : la somme peut être exacte et la hiérarchie fausse.
C'est la famille du jour, appliquée à l'instrument qu'on venait de se donner.

Le contrôle a donc été refait avec la clé `(niveau, texte)` au lieu du texte
seul. Résultat : aucun titre perdu, **et aucun titre déplacé de rang**.

### Mais la convention qu'on invoquait pour le corriger n'existe pas

La remarque venait avec un correctif — promouvoir l'entrée de `###` en `##`,
« comme toutes les entrées datées ». Avant de l'appliquer, on l'a mesurée.

| exemplaire | entrées datées en `##` | en `###` |
|---|---|---|
| app | 35 | **47** |
| vault | 18 | **50** |
| site | 12 | **46** |

**La majorité est en `###`, dans les trois.** Ni chronologique — les deux
niveaux alternent par blocs tout au long du fichier —, ni indice de provenance :
si le niveau encodait le dépôt d'origine, les trois exemplaires ne montreraient
pas la même répartition.

Le journal n'a donc pas de convention tenue sur ce point. Aligner l'entrée sur
une règle qui n'existe pas ne l'aurait pas rendue plus juste ; ça aurait ajouté
une quarante-huitième exception à une règle qu'on aurait crue unanime.

Elle reste en `###`, où elle est le **frère immédiat** du `###` qui la précède —
la seule propriété hiérarchique qui se lise vraiment.

> **Un correctif qui repose sur une convention se vérifie d'abord sur la
> convention, pas sur le cas.** Sinon on répare le cas et on abîme la règle.

Ce qui reste vrai de la remarque, et qui vaut plus que le correctif : la mesure
par les titres était **exacte et insuffisante**. C'est la troisième fois de la
journée qu'un instrument juste ne mesure pas la propriété qu'on lui prête.

### Ce que ça change pour chaque dépôt

**Le vault** — sa CI redevient verte, mais pour une raison qu'elle ne dit
toujours pas. Épingler `ref:` explicitement dans `eprouver.yml`, faute de quoi
le même silence reviendra à la prochaine bascule de branche par défaut.

**Le site** — `sources/` et le contrat du manifeste (`schema`, `genere`,
`temoins`, `livres`) atteignent une branche livrée : ce qui était compilé est
maintenant installé. Ses trois `checkout` sans `ref:` sont **déjà corrigés**
(leur PR #136), trouvés le soir même. Le publieur reste à écrire, et ils
attendent d'avoir régénéré leur `dist/` pour l'écrire — écrire contre une
forme qu'on ne peut pas faire tourner est la faute qu'ils venaient de réparer.

**L'app** — corriger le `group:` de `tests.yml` pour qu'il porte le SHA plutôt
que la ref, sans supprimer le run de `pull_request`.

### La règle

**Un contrôle doit nommer ce qu'il juge.** Une branche par défaut, un premier
résultat arrivé, une fin de fichier : à chaque fois, l'instrument a pris ce qui
se présentait pour ce qu'on lui demandait. Trois formes différentes, le même
défaut — *mesurer un objet en croyant en mesurer un autre*, pour la neuvième
fois de la journée.

## 16 septembre 2026 — une base de connaissances, et la classe de défaut qu'aucun contrôle ne voyait

**Le vault a une KB.** Elle est de la session Astra (Codex), écrite les 15 et
16 septembre : soixante-dix notices attribuées sur sept domaines, consultables
**sans réseau ni clé d'API**, plus l'accès au vault lui-même — fiches,
occurrences Strong exactes, apparat SBLGNT, pont Septante.

Elle est admissible au regard du §2.5 ter parce qu'elle **ne copie rien** : les
renvois documentaires relisent leur source et en citent la ligne avec son
empreinte ; seules les synthèses nouvelles vivent dans `contenus.json`,
attribuées et datées. Une base rédigée à la main aurait été une sixième source
de vérité, et elle aurait divergé.

### Le graphe porte maintenant le corpus, et il dit comment il sait

Il ne portait que les fiches et sa propre bibliographie. Ce que chaque
**parashah** emploie et nomme n'était nulle part, donc aucune question sur le
texte lui-même ne pouvait se poser. Cinquante-sept unités, 933 emplois de
termes, 540 mentions de **Shemot** — 1473 arêtes.

Chaque arête **déclare sa voie de résolution**, et c'est ce qui la rend
opposable :

    1338  nom_de_fiche          le nom du fichier
      88  puce_du_2_5           un pluriel que le §2.5 déclare
      33  graphie_normalisee    espace, tiret, apostrophe ne distinguent rien
      14  forme_declaree        une forme que la section Formes revendique
       0  irrésolu

Aucune étape ne devine : chacune lit une déclaration. Le §2.5 ter interdit la
résolution morphologique pour une raison de **mode d'échec** — une règle qui se
trompe ne rend pas le mot inerte, elle l'envoie vers la mauvaise fiche sans que
rien ne le dise. Une cascade de déclarations n'a pas ce défaut.

### La classe de défaut, et c'est le fait de la journée

Deux défauts ont été trouvés cette semaine, tous deux **par accident** :

    malakh / malʾakh          deux fiches, une seule clé sous le slug
    l'Être façonné du sol     déclaré au §2.5, fiche inatteignable

Le premier aurait fait ouvrir la fiche d'un verbe à 180 mots d'or du messager.

**Le second n'existait pas, et c'est la faute de la journée.** Le contrôle a
signalé `l'Être façonné du sol` comme inatteignable ; la fiche a été renommée
sur la foi de ce signal ; et le renommage a **coupé soixante mots d'or de leur
définition**, qu'ils atteignaient très bien avant.

La cause est dans l'instrument, pas dans le vault. Mon approximation du slug
rendait l'apostrophe par un tiret — `l-etre-faconne-du-sol`. `inline.rs:123`
dit l'inverse : l'apostrophe **tombe**, elle ne sépare pas. Le vrai slug donne
`letre-faconne-du-sol`, qui était le nom de la fiche depuis toujours.

C'est la leçon du 11 septembre, commise à nouveau par celui qui l'avait écrite :
**un contrôle qui n'emploie pas la fonction du système mesure un système
voisin.** Et elle a coûté plus cher cette fois, parce qu'un contrôle qui se
trompe ne se contente pas de mentir — on agit dessus.

Rattrapé par la session du site, qui l'a mesuré **par expérience dans les deux
sens** — remettre l'ancien nom, régénérer, retirer le fichier — au lieu de
raisonner sur une corrélation. Son épreuve
`chaque_fiche_du_lexique_porte_une_definition` est ce qui a rougi ; aucune garde
du vault ne l'a vu.

**Et le désaccord entre les deux gardes était le vrai signal.** La mienne
demandait *ce mot d'or ouvre-t-il quelque chose* — oui, une page. Le pipeline
comptait `0 mot d'or sans fiche` dans les deux états, parce qu'une entrée
existait toujours, avec son titre et ses soixante occurrences. Ce qui manquait
était sa **définition**. Trois propriétés, non deux :

    déclaré      le §2.5 le nomme
    atteignable  un slug mène à une fiche
    renseigné    cette fiche dit quelque chose

**Aucun des six contrôles du vault ne pouvait les voir**, et la raison est
structurelle, non un oubli :

> Un contrôle qui vérifie chaque élément contre l'ensemble ne voit jamais deux
> éléments qui se percutent entre eux.

Ils demandaient *ce terme a-t-il une fiche*, *ce Strong est-il attesté*. Jamais
*ces deux fiches se recouvrent-elles*, ni *cette déclaration atteint-elle
quelque chose*. Déclaré et atteignable ne sont pas la même propriété, et rien
ne testait la seconde.

`knowledge/consulter.py controles` pose les trois questions manquantes, et rend
`1` sur un constat bloquant. Un lien mort fait une page vide ; une collision de
clé fait une page **qui ouvre autre chose**, et ça se lit comme la vérité. Les
deux ne méritent pas le même traitement.

Les collisions sont mesurées **sous les deux règles de slug** — celle qui tourne
sur `app-store`, et celle qui rend le demi-anneau signifiant. Pendant une
promotion, les deux comptent.

### Ce que la coordination a payé, et ce qu'elle a rendu

Le correctif des numéros suffixés a été fait par Astra et **validé en lecture
seule** ici, avec un extracteur écrit séparément. Les deux instruments tombent
au même endroit sans partager une ligne de code : 365 relations sur 354 fiches,
zéro écart, zéro preuve fausse.

Cinquante relations manquaient. Quarante-sept portaient un suffixe OSHB refusé —
et **trois étaient parfaitement bien formées**, tombées parce qu'elles
partageaient une ligne avec une suffixée. Le rejet était au niveau de la ligne,
pas de l'élément, et rien dans leur écriture ne les signalait.

Deux corrections de méthode, prises et gardées :

- **un numéro partagé ne prouve ni racine commune ni doublon.** Un construit se
  déclare à part et partage son numéro ; le corpus le fait huit fois. Le
  contrôle le rend donc en **signal**, jamais en verdict ;
- **le suffixe OSHB est signifiant.** `2771 a` n'est pas `2771 b`. Le
  normaliser referait la faute Haran/Charan du 8 septembre.

### Ce que ça change pour chaque dépôt

**ONTBibleTranslation** — `knowledge/` et `kb-prototype/` entrent par PR ; le
contrôle est branché à `eprouver`. ==Le renommage de `letre-faconne-du-sol.md`
a été fait puis défait le jour même== : il reposait sur une approximation du
slug, et il cassait ce qu'il prétendait réparer. Les deux fonctions de slug de
`knowledge/consulter.py` sont désormais alignées sur `inline.rs`, et une épreuve
de régression fixe le cas.

`.claude/settings.json` déclare un hook `UserPromptSubmit` qui injecte un
dossier dans **chaque message de chaque session Claude ouverte ici**. Ce n'est
pas une permission, mais ça change le comportement du dépôt — d'où la PR plutôt
que la fusion directe. Réserve connue : il se déclenche aussi sur un message qui
n'est pas une tâche.

**ONTBibleApp** — rien à porter : `knowledge/` ne voyage pas dans `dist/`. Mais
le renommage **change une clé de lemme**, et dans le bon sens : soixante mots
d'or qui n'ouvraient rien ouvrent maintenant leur fiche. À remesurer après
fusion.

**ONTBibleWebapp** — ==rien à faire, et c'est le renommage défait qui le veut==.
Une 45ᵉ redirection avait été annoncée ; elle n'a pas lieu d'être, l'URL
`/fr/lexique/letre-faconne-du-sol` n'a jamais cessé d'être la bonne.

Deux choses restent de cet échange, et elles valent mieux que l'alerte. La
première est du site : sa règle de redirection se déduisait d'**une** seule
transformation — la perte des demi-anneaux — et se présentait comme générale.
*Une règle déduite qui ne couvre pas un cas ne rougit pas : elle engendre une
entrée de moins, silencieusement.* La seconde est que son épreuve sur les
définitions a rattrapé une régression du vault pour la troisième fois cette
semaine. ==L'équivalent manque ici==, où quelqu'un peut y répondre.

### Une leçon de coordination, payée sans dégât

Le travail d'Astra a vécu **non committé dans l'arbre d'une autre branche**
pendant plusieurs heures, et Codex a épuisé ses jetons avant de pouvoir le
sauver. Vingt et un fichiers qu'un `git switch` effaçait sans retour — le motif
du 21 août, évité de justesse.

**Une session qui écrit dans l'arbre d'une autre doit committer tôt**, même sur
une branche jetable. Et `git worktree` reste la seule garde qui rende le
conflit impossible au lieu de le rendre déconseillé.

### Mesurer au lieu de refuser — et le protocole qui fait passer 70 % à 98 %

**Proposé par l'auteur**, contre une prudence de cette session. Huit fiches
portaient un nom de peuple avec son article là où le §2.5 ter veut la forme de
dictionnaire, et j'avais refusé de la dériver : *« écrire une forme nue
reviendrait à inventer une vocalisation »*.

La question posée était meilleure que mon refus : ==est-ce vraiment
indéductible, et à combien de pour cent ?==

**Le témoin fournissait l'échantillon**, et personne ne l'avait regardé : 1482
paires de mots qu'il écrit ==à la fois avec et sans article==, de même
morphologie. On dérive l'un depuis l'autre comme si l'on ne savait pas, et on
compte.

    ôter le point systématiquement            70,0 %
    garder le point sur ב ג ד כ פ ת          82,3 %   ← le plafond
    sur les seuls gentilés                    70,3 %

**Trois leçons, et la troisième est la moins évidente.**

==La cause dominante se cherche, elle ne se suppose pas.== Deux hypothèses ont
été formées sur le vu des erreurs et réfutées par la mesure : les gutturales
feraient chuter le taux — elles font mieux ; les gentilés seraient réguliers —
ils étaient la pire catégorie. Les exemples qu'on a sous les yeux ne sont pas un
échantillon.

==Une variation d'orthographe n'est pas une erreur de règle== — mais la
séparer demande un instrument juste. 7,4 % des cas sont le même mot écrit
autrement, une voyelle notée par une lettre-support ou par un point seul.

==Et un 98,1 % a été publié une heure sur une comparaison trop indulgente.==
Elle ôtait tous les points-voyelles pour juger de l'identité, si bien que `עָם`
et `עַם` — deux sons — passaient pour le même mot. ==Un instrument trop
permissif ne rend pas un chiffre approximatif : il rend un chiffre faux, et
toujours dans le sens qui arrange.== Le plafond réel est 82,3 %.

==Le taux se calcule sur la population qui importe, et elle peut être la pire.==
82,3 % en général, ==70,3 % sur les gentilés==. On espérait l'inverse.

==Et la limite est structurelle.== L'auteur l'a nommée en rappelant que l'hébreu
est d'abord une langue orale : quand l'article allonge la voyelle d'un mot,
l'écrit garde le résultat et perd l'opération. `הָעָם` et `הֶעָשׂוּי` portent le
même signe — l'un l'a reçu, l'autre l'avait. Trois règles phonétiques ont été
essayées sur ce résidu ; elles ont gagné ==trois cas sur 1482==.

**Et le défaut que ça nomme**, parce qu'il est le symétrique de celui que ce
journal traque depuis le 30 août : on connaissait ==l'affirmation sans mesure==.
Voici ==l'abstention sans mesure==, qui a la même racine et se déguise en
prudence. Refuser de dériver sans avoir mesuré si l'on pouvait n'est pas plus
rigoureux qu'affirmer sans avoir compté.

**Pour les trois dépôts** — la même question vaut partout où l'on décline une
déduction : *combien de cas connus donneraient la réponse, et quel taux
atteint-on ?* Le vault avait 1482 paires sous la main.

#### L'audit indépendant, le jour même — trois questions confondues en une

**Astra (Codex) a repris le jeu de validation en lecture seule**, avec son
propre collecteur, et le rapport est à `/private/tmp/ont-astra-audit-derivation/`.

Ce qu'il confirme : le découpage morphologique `mo[4:]` / `mo[1:]` est correct,
et les 1491 paires se retrouvent.

**Ce qu'il casse, et c'est le principal :**

    la dérivation égale la forme nue LA PLUS FRÉQUENTE      82,3 %
    elle égale AU MOINS UNE forme nue attestée              89,5 %
    elle est LA FORME DE CITATION                           jamais mesuré

==La troisième était la question posée.== Les deux premières y ont été prises
l'une pour l'autre, et aucune ne l'approche.

**Cent six fois**, la dérivation produit une forme que le témoin écrit —
comptée fausse parce qu'une autre était plus fréquente. Deux exemples avec leur
verset : `כּוּשִׁי` est exactement attesté en *Jérémie* 13:23, `נְטֹפָתִי` en
*Néhémie* 12:28. Et sur ==soixante clés la cible était ex æquo== : ==c'est
l'ordre des livres qui a tranché, pas la langue==.

**Deux bogues de catégorisation**, tous deux avec leur contre-exemple :
`חִתִּי` / `חִתִּית` reçoit « lettre-support » alors que le caractère ajouté est
un ת ; `כֻּשִׁית` / `כֻשִׁית` reçoit « voyelle différente » alors que l'écart est
un dagesh — que les deux fonctions de comparaison retirent, si bien qu'il ne
peut jamais être la cause nommée.

**Et deux réserves de langue**, qu'il faut garder telles quelles. Le dagesh
initial dépend du mot précédent et des accents (Gesenius §21) : ôter les accents
puis juger l'égalité confond le contexte avec une erreur du lemme. Et ce que
décrit UHG est le changement de voyelle ==de l'article==, ce qui n'établit pas
que toute voyelle du nom ait été allongée par lui.

#### Ce que ça apprend, au-delà du cas

==Un taux ne devient une certitude que si l'on a nommé sa cible.== Trois
questions ont ici la même forme mesurable, et la plus facile à calculer n'est
pas celle qu'on pose. Le chiffre sortait juste ; il portait sur autre chose.

C'est le motif du 30 août — *un instrument qui répond à une autre question* —
appliqué non plus à une garde ou à un compte de balises, mais ==à une
validation statistique==. Un échantillon de mille quatre cents cas et un
pourcentage à la décimale ne protègent de rien : ils rendent l'erreur plus
crédible.

==Et la contradiction entre deux sessions reste le seul instrument qui attrape
une erreur de méthode.== Ni mes six passes ni mes trois itérations ne l'ont
vue ; un second collecteur, écrit ailleurs, l'a montrée en une fois.

#### Et l'écart entre nos deux mesures n'était pas ce que j'avais dit

J'avais expliqué les deux unités d'écart — 1220 contre 1218, 1326 contre 1328 —
par ==le traitement des refus au dénominateur==. Astra l'a réfuté en une phrase
d'arithmétique : ==les refus déplacent un dénominateur, jamais un numérateur==.

La cause qu'il a proposée est ailleurs, et elle se vérifie :

    ordre de lecture              paires  refus  majoritaire  au moins une
    glob.glob (ordre du disque)     1482      9         1220          1326
    sorted(glob.glob)               1483      8         1218          1328

==Un `sorted` sur la liste des fichiers, et rien d'autre.== `Counter.most_common`
départage les ex æquo par ==ordre de première rencontre== ; changer l'ordre de
lecture change la forme retenue, donc le résultat. Les soixante cibles ex æquo
suffisent à produire l'écart.

Et le nombre de refus bouge avec : le départage change aussi la forme ==à
article== retenue, et certaines ne sont plus dérivables.

> ==Un pourcentage qui se déplace quand on trie un `glob` ne mesure pas ce qu'on
> croit qu'il mesure.==

**La leçon générale, et c'est la dernière de la journée :** partout où une
mesure repose sur « la valeur la plus fréquente », il faut ==déclarer comment
les ex æquo sont départagés==. Sans cette ligne, le résultat dépend du système
de fichiers, et deux sessions de bonne foi obtiennent deux chiffres sans pouvoir
dire lequel est juste — ==parce qu'aucun ne l'est==.

Ce que la journée a produit, en tout : ==neuf instruments== qui rendaient une
sortie bien formée pour une question qu'ils ne posaient pas, dont un qui a cassé
le corpus deux heures. ==Aucun n'a été attrapé par plus de rigueur dans la
mesure.== Six l'ont été par une seconde mesure d'une autre nature, deux par une
session voisine, un par l'auteur.

**Pour les trois dépôts** : avant de publier un taux, écrire ==ce que la cible
est==, ==ce qu'on fait des ex æquo==, et ==dans quel ordre on lit les entrées==.
Sans ces trois lignes, un pourcentage mesure le système de fichiers autant que
la règle éprouvée.

## 11 septembre 2026 — SourcesUpdater : la génération entière ou rien

La mise à jour à distance des langues sources existe — `SourcesUpdater`, dans
ONTData, à côté du `CorpusUpdater` dont elle ne reprend **pas** le modèle. Le
corpus se remplace fichier par fichier, choix assumé chez lui ; les sources
basculent **par génération entière** :

> Une génération = un dossier = une estampille. Le bundle est le plancher :
> sous le plancher on purge, on ne fusionne jamais.

Tout ce que le manifeste annonce se télécharge dans un candidat, chaque
fichier se prouve par son empreinte **pleine, sur les octets reçus** (A09),
l'estampille s'écrit en dernier, la bascule est un seul geste (A08). Un livre
à `temoins` vide est complet par déclaration. Dix épreuves, chaque chemin de
refus prouvé capable de refuser — et le contrôle retourné contre un code
mutilé pour le voir rougir avant d'y croire.

### Le contrat, arrêté à trois dépôts dans la même soirée

- **le pipeline** (#286, iOS) émet `genere` dans le manifeste des sources —
  la date du dernier commit du vault, la même valeur au caractère près que le
  `generatedAt` du corpus du même passage. Jamais un `now()` ;
- **le site** écrira le publieur des sources sous `/sources/` : manifeste du
  pipeline transformé dans une seule dimension — les `chemin`, renommés au
  préfixe du `sha256` déclaré pour le cache immuable — et dans aucune autre.
  Une seule empreinte dans toute la chaîne : le nom publié en est une tranche,
  le champ `sha256` reste pleine et seule autorité, et le publieur recalcule
  avant de publier ce que la liseuse recalcule après avoir reçu ;
- **les liseuses** suivent le manifeste aveuglément — c'est ce qui rend le
  renommage invisible pour elles. Android a les mêmes consignes pour son
  updater : même invariant de génération, mêmes gardes, mêmes refus.

La fixture des épreuves est le fichier **émis par le pipeline d'après #284 et
#286** — la première copie datait d'un build antérieur et validait une forme
que le pipeline n'émettait plus ; c'est la session iOS qui l'a vu, en
comparant deux nombres. Cinquième forme du motif du jour : la mesure exacte
sur l'objet qui n'est pas le bon.

---

## 16 septembre 2026 — la garde était écrite, et posée sur la porte que personne ne franchit

La session du vault a nommé une forme de défaut et l'a proposée aux trois
dépôts :

> Un contrôle qui compare chaque élément à l'ensemble ne voit pas deux éléments
> qui se percutent **entre eux**.

Elle mordait ici, et elle mordait à l'écran.

### Trois tables, une garde, et la mauvaise porte

`LiaisonDesMots` relie un mot hébreu du témoin à sa fiche ONT. Elle range les
fiches dans **trois** tables : par numéro de Strong, par forme vocalisée, par
squelette consonantique.

La troisième portait une garde soignée — « un seul prétendant, sinon rien » —,
avec son commentaire, ses trois cas d'ambiguïté nommés, et sa raison écrite.
Les deux autres étaient des `insert` nus : ==la seconde fiche lue écrasait la
première, en silence==.

Et la garde était posée sur l'étage que **1 529 mots sur 1 530** ne franchissent
jamais, puisque le numéro de Strong répond en premier. Elle protégeait une porte
que presque personne n'emprunte.

**240 mots de Bereshit** ouvraient donc une fiche tirée par l'ordre du
glossaire. `וַיַּרְא`, « et il vit », pouvait ouvrir `roʿeh`, « le voyant ». Le
lecteur ne pouvait pas le voir : la fiche est plausible, elle parle de la même
racine.

C'est la leçon de `table_sure`, à laquelle ce code n'avait pas été soumis :
==deux écritures de la même garde finissent par diverger==. Les trois tables
passent désormais par une seule porte.

### Le même défaut, un étage plus haut

`ARTEFACTS`, le tableau qui dit quel fichier de `dist/` chaque liseuse lit,
portait deux lignes couvrant le même chemin — `Cible::Exact("sources/manifeste.json")`
et `Cible::Sous("sources/")`. Elles s'accordaient sur tout, donc le
recouvrement ne coûtait rien ; le piège était posé pour le jour où l'une
passerait en `ApresLeReleve`, qui fait `continue`, et masquerait en silence ce
que l'autre promettait.

Le test qui les garde **porte « sans doublon » dans son nom** et ne vérifiait
que l'unicité des liseuses par ligne. Il compare maintenant les cibles entre
elles — et il a trouvé le recouvrement au premier passage.

### Ce qui remplace le hasard : ne comparer que ce que le témoin déclare

La règle s'est construite en quatre étages, et **aucun n'invente** :

1. **la forme déclarée de part et d'autre.** La fiche déclare son hébreu, le
   témoin donne celui du mot ; quand une seule candidate porte la forme du mot,
   c'est elle ;
2. **le champ que je ne lisais pas.** `hebrew` vient de la puce du §2.5,
   `hebreu_de_la_fiche` de la section `## Source` — et la puce de YHWH est
   *volontairement nue*, le §7 réservant son traitement. Quatorze fiches sur
   cent cinquante-huit sont dans ce cas ;
3. **le préfixe que le témoin segmente.** `לַיהוָה` porte `l/3068` : un lamed,
   puis le nom divin. La fin du squelette n'est comparée **que** si un préfixe
   est déclaré — sans quoi `ראה` se dirait la fin de `מראה` ;
**Un quatrième étage a existé une heure, et il était faux.** Il rangeait
« participe → la fiche du nom `roʿeh` », sur la foi d'une mesure disant que le
témoin n'emploie jamais 7203, le numéro du voyant.

==La mesure portait sur Bereshit seul.== Le témoin emploie 7203 **six fois**
dans le WLC — quatre en 1 Samuel 9, une en Ésaïe 28 —, et ce sont exactement
les versets où le voyant paraît, dont celui que le §2.5 cite pour fonder la
fiche. Le bon dénominateur disait le contraire du mauvais.

Et la règle se trompait aussi de sens : **un participe de *raʾah* reste le
verbe.** Les trois mots qu'elle a rangés sont « la terre que tu vois », « qui
me voit », et un **niphal** — *nirʾah*, « qui lui apparut ». Trois sur trois
vers la mauvaise fiche, et plausibles puisque c'est la même racine : le défaut
même que l'entrée ci-dessus décrit. Relevé par la session du vault, qui a
mesuré sur tout le WLC là où je n'avais regardé qu'un livre.

La distinction n'avait pas besoin d'une règle : elle est **déjà dans le
témoin**, sous forme de deux numéros. C'est à la fiche `roʿeh` de déclarer
7203, et la dispute disparaît sans qu'on arbitre rien.

| | départ | arrivée |
|---|---|---|
| mots touchables | 1 530 | **1 555** |
| dont choisis par l'ordre d'insertion | **240** | **0** |
| disputes laissées inertes | — | 45 |

« Chaîne attestée » est la seule vérification qui vaille : chaque mot ouvre une
fiche **qui déclare son numéro**.

Et un mot pointe encore le voyant — `רֹאֶה` en *Bereshit* 13:15, « toute la
terre que tu vois ». Il tombe exactement sur la forme que `roʿeh` déclare, donc
la jointure par la forme l'y envoie, et le faisait **avant** la règle retirée.
Ce n'est pas une jointure à corriger, c'est une fiche à déclarer.

### Trois fois j'ai demandé qu'on écrive ce qui était écrit

Et la troisième fois, ==ma prémisse elle-même était fausse== : j'allais faire
corriger le numéro de Strong de `roʿeh`, qui était déjà juste — le témoin
n'emploie jamais 7203, et la fiche avait été corrigée la veille pour
exactement cette raison. La session du vault a vérifié avant d'obéir.

**La règle qui en sort, et elle vaut pour les trois dépôts :** avant de demander
une déclaration, chercher si la donnée est déjà attestée quelque part — et
==vérifier la prémisse d'une demande comme on vérifie le reste==. Une demande
bien formée adressée à un fait faux coûte plus cher qu'une absence de demande.

### Et une leçon sur les instruments, pour la sixième fois de la semaine

Ma vérification du remède était fausse au premier jet : elle exigeait que la
fiche porte la **forme exacte** du mot, ce qui accusait à tort les construits —
dont chaque moitié ouvre légitimement la fiche entière. Elle rendait « 5 fautes »
sur un corpus qui n'en portait aucune.

Et mes mesures en Python conflaient voyelles et cantillation, la plage
`֑-ֽ` incluant les points-voyelles — le Rust, lui, les énumère. Deux
chiffres identiques que je croyais indépendants ne l'étaient pas.

### Où un modèle a sa place, et où il n'en a pas

Gloire a demandé si un petit modèle local pourrait départager les cas restants.
La réponse tient en une ligne et ne concerne pas que ce cas :

==Le modèle propose à un humain ; il ne décide pas dans un artefact.==

La CI construit le corpus — `macos-15`, `ubuntu-latest` — et n'a aucun modèle.
Un pipeline qui en appelle un rend deux corpus différents pour le même vault
selon la machine. **Ce qui entre dans `dist/` doit être reproductible par
quiconque a le vault et le dépôt.**

D'où `bin/departager` : il présente les cas — le verset, la forme, la
morphologie, ce que chaque prétendante déclare — et ne propose rien. Sa sortie
sert à **déclarer une fois dans le vault**, jamais à deviner à chaque build.

### Ce que ça change pour chaque dépôt

- **ONTBibleApp** — aucune forme JSON ne change, `cible` reste
  `Option<CibleDuNiveauTrois>`. Le pipeline **ne lit aucun code morphologique** :
  la règle qui en lisait un est retirée, et sa trace est gardée à l'endroit
  qu'elle occupait.
- **Android et le site** — rien à porter. Moins de mots portent une cible, plus
  aucun n'en porte une fausse.
- **ONTBibleTranslation** — une chose à déclarer, et une seule : que `roʿeh`
  porte **7203**, le numéro que le témoin emploie pour le voyant. Les quarante
  mots de *Bereshit* se rangeront alors sur `raʾah` par le simple veto du
  numéro, sans une ligne de plus côté pipeline. Restent après ça quarante-cinq
  mots sur des construits, qui coûtent moins qu'une règle de plus.

### Mesuré et laissé

Trois autres pistes de la même forme, toutes vérifiées sans morsure aujourd'hui :
les formes slugifiées qui se percutent (**0** échappe aux deux filtres de
`reference.rs` et `build.rs`), deux unités déclarant la même plage (**0**
recouvrement sur 22), deux livres au même nom affiché (**0** parmi les cinq
écrits). `renvois::Index` reçoit le commentaire que `build::declarer_les_livres`
portait déjà pour la même double indexation — `Amos`, `Ruth`, `Esther` et
`Daniel` s'écrivent pareil dans les deux langues, et « le jour où l'un d'eux
sera traduit, il lui faudra une marque ».

## 18 septembre 2026 — la vitrine dépendait de la machine, et personne ne pouvait le dire

La chaîne du Mac vers l'App Store s'arrêtait à sa dernière marche : le build
montait, il n'était jamais rattaché à une version ni soumis. En la montant à la
main, quatre maillons ont manqué l'un après l'autre — et aucun n'était visible
autrement qu'en la montant.

    fiche.yml ne posait jamais PLATEFORME   un dispatch ne poussait que la fiche iOS
    les captures dataient du 31 août        d'avant la refonte entière
    la scène 1 suivait l'onglet restauré    la vitrine a montré Chuqqot, vide
    la scène 4 visait une clé morte         « Terme non documenté » depuis le demi-anneau

### Ce qui traverse, et c'est l'essentiel de la journée

**La vitrine ne doit dépendre d'aucun état de la machine.** Trois correctifs
séparés — `-tab bible` au lancement du Mac, la barre latérale imposée ouverte
en mode capture, l'apparence forcée dans `serie()` côté iOS — disaient la même
chose sans le savoir. La formule est de la session iOS, et elle va plus loin
que la liste : ==le remède n'est pas de remettre chaque réglage, c'est
d'effacer ce qui les porte==.

**Mais l'énoncé portait une prémisse qu'il ne disait pas**, et elle ne traverse
pas : « effacer » tient sur simulateur **parce que la machine y est jetable**.
Sur le Mac, le même conteneur porte `lecteur.json` — les surlignages de
l'auteur, ses notes, sa position. Le même geste y devient une destruction. Le
Mac ferme donc la famille autrement : en **pointant le store ailleurs** plutôt
qu'en effaçant. ==Un remède qui marche d'un côté et détruit de l'autre a l'air
d'une cohérence, et c'est ce qui le rend dangereux.==

**Et sa sœur, apprise sur la garde de campagne d'iOS** : un instrument qui
mesure une propriété en croyant en mesurer une autre ne rougit jamais sur le
cas réel. Celle-là refusait une luminance basse en croyant refuser un écran non
rendu — donc elle rejetait un iPad sombre parfaitement rendu, et acceptait un
aplat crème. Le thème de l'auteur étant sombre, **elle ne pouvait échouer que
sur sa configuration à lui**.

### La forme du jour, nommée par la session Android

> Une métadonnée exacte qui répond à côté est plus dangereuse qu'une donnée
> absente, parce qu'une absence se remarque et qu'une réponse à côté se lit
> comme une réponse.

Quatre fois en une journée, quatre instruments différents, et aucun n'a
échoué — tous ont rendu une réponse bien formée :

    une date de commit        → j'en ai déduit un CONTENU d'image (faux)
    un « started 11s ago »    → j'en ai déduit un REDÉMARRAGE (c'était un renommage)
    git merge --no-commit     → mon contrôle lisait git log, pas l'arbre de travail
    la luminance moyenne      → la garde d'iOS croyait mesurer le rendu

L'aggravant, sur le premier : **la conclusion tenait** — les captures étaient
bien périmées. Une conclusion fausse se discute ; une preuve fausse se relit
comme vérifiée, et voyage. Celle-ci avait atteint cinq messages et un énoncé
gravé avant qu'iOS n'ouvre les images.

### Ce qui est posé, et pour les trois dépôts

- `scripts/eprouver-la-fraicheur-des-captures.sh`, lancé par `tests` à chaque
  proposition, sur décision de l'auteur. **Grossier par choix** : il compare
  deux dates que git tient de lui-même, ne déclare rien, donc ne peut pas
  mentir. Un manifeste par scène serait précis, silencieux et falsifiable ;
- l'énoncé qu'il tient est écrit dans `app/Captures/LISEZ-MOI.md`, avec ses
  trois récidives datées. **Une garde sans énoncé est une règle orpheline** —
  elle tient jusqu'au jour où quelqu'un la trouve bruyante et ne voit nulle
  part pourquoi elle existe ;
- `SourcesUpdater` nomme désormais ce qu'un fichier reçu a de faux, **avec ses
  nombres** : l'écart tranche la cause là où le seul échec ne disait rien —
  annoncés ≫ reçus est une troncature, annoncés ≪ reçus une génération
  construite avec `ONT_PRETTY` armé. La mesure vient du vault, la garde du
  pipeline reste à écrire dans son couloir ;
- **le site** : rien à porter. **Le vault** : rien à porter — `pont-septante`
  reste hors des manifestes, et trois barrières indépendantes l'ont confirmé,
  mesurées et non crues. **Android** : rien à porter, il ne compile aucun
  Xcode ; sa dette d'aiguillage JDK/SDK reste chez lui.

### Ce qui attend l'auteur

La fiche montre « Parashiot » côté Mac et « Chapitres » côté iPhone — ce n'est
pas un défaut de fraîcheur mais le réglage « français reçu », hérité de la
machine de capture. **La question est à lui**, elle porte sur les deux
plateformes, et iOS la tient ; elle la posera avec les deux affiches et le coût
de chaque réponse, qui n'est pas le même selon la plateforme.

## 18 septembre 2026 — trois instruments ont rendu une réponse bien formée et fausse

Aucun n'a échoué. Une garde a refusé une capture parfaite, un compte a annoncé
2 876 mots cassés qui n'existaient pas, un manifeste a promis une empreinte
qu'aucun fichier ne portait. Les trois ont rendu un résultat propre, et c'est
ce qui les rend difficiles : **ils ressemblent à du travail fait.**

On ne les attrape pas en mettant plus de soin dans le même geste. Il faut une
contradiction — quelqu'un qui regarde l'image, quelqu'un qui compte autrement,
quelqu'un qui relit le fichier.

### Le compte que quatre phrases affirmaient

La vitrine de l'App Store annonçait « **Trois livres sur soixante-dix** ». Il y
en a cinq depuis le 11 septembre. Le nombre était écrit à la main à quatre
endroits — `fiche.py`, `soumettre.py` deux fois dont la note au relecteur
d'Apple, et `vitrine.py`, qui le grave dans l'affiche.

L'ironie est dans la phrase elle-même :

> Le compte est public, et il est tenu par le corpus lui-même.

Il l'était partout sauf là où on l'annonçait.

Corriger les quatre phrases aurait rendu le nombre juste jusqu'au sixième
livre. `scripts/compte_du_corpus.py` leur **retire le droit de le dire** : il
lit `corpus.json` et compte les livres dont le drapeau `empty` est faux — le
même drapeau que la liseuse emploie pour décider si une ligne du sommaire est
cliquable. Compter autrement ferait diverger la vitrine de ce que le lecteur
voit.

### La garde qui mesurait le thème en croyant mesurer le rendu

La campagne de captures s'est arrêtée sur `ipad-13/01.png ✗ ÉCRAN NOIR`.

La capture était **parfaitement rendue**. En thème sombre : luminance moyenne
22,2, pour un seuil qui exigeait 100.

La garde croyait vérifier qu'une app avait fini de charger. Elle vérifiait que
le fond était clair — et le thème sombre est celui que l'auteur emploie. **Elle
ne pouvait rougir que sur la configuration réelle.**

Elle compare désormais l'écart-type : un écran vide est uniforme quelle que
soit sa couleur, un écran rendu porte du texte, des cartes, des bords.
Éprouvée contre quatre cas, dont deux qu'elle doit refuser :

    iPad sombre, rendu     contraste  18,2   accepté
    aplat noir             contraste   0,0   refusé
    aplat crème            contraste   0,0   refusé
    affiche en place       contraste 105,9   accepté

Le troisième est celui qui compte : l'ancienne garde acceptait un aplat crème
sans broncher. **Elle ne pouvait pas rougir sur un écran vide clair.**

### Et la vitrine dépendait encore de la machine, trois fois

Le récit et ce qu'il engage pour les trois dépôts sont dans l'entrée voisine
de la session macOS — « la vitrine dépendait de la machine, et personne ne
pouvait le dire ». Trois correctifs séparés y disaient la même chose sans le
savoir, et l'énoncé qui en sort porte sa prémisse, sans laquelle il devient un
remède destructeur sur l'autre plateforme.

Ce qui reste ici est l'instrument, pas la vitrine : la garde ci-dessus et
celle du manifeste ci-dessous sont deux mesures qui répondaient à côté.

### Le manifeste pouvait mentir, et ne mentait qu'en silence

`sources.rs` calculait taille et empreinte avec `to_string` — toujours compact
— pendant que `build.rs` écrivait par `write_json`, qui honore `ONT_PRETTY`.
Sous ce réglage, le manifeste annonçait une taille et une empreinte **compactes
pour un fichier indenté** : les deux fausses ensemble, et d'accord entre elles.

    sources/he-wlc/bereshit.json  annoncé 547 237 octets, écrit 1 079 723
                                  empreinte 1bb38bf2…, réelle afadf577…

Le commentaire de `write_json` disait déjà « la sortie indentée ne doit jamais
être livrée ». Il interdisait, et rien n'empêchait.

Deux moitiés, parce que la cause et la famille ne se ferment pas pareil :

- **la cause** — `corps_json` est la seule source d'octets, et les deux lecteurs
  la partagent. La divergence devient impossible au lieu d'être déconseillée ;
  c'est le geste de `Translitterations::table_sure`, pour la troisième fois ;
- **la famille** — `confronter_le_manifeste` relit `dist/` après l'écriture et
  oppose à chaque promesse le fichier qui la porte. Jusqu'ici `sha256` n'était
  appelé que pour **composer** la promesse, jamais pour la vérifier.

La taille est vérifiée avant l'empreinte parce qu'elle **nomme la cause** :
annoncés ≪ reçus, c'est une sortie indentée ; annoncés ≫ reçus, une écriture
tronquée. L'empreinte seule dirait « ce n'est pas le même fichier » et
enverrait chercher partout. Le diagnostic vient de la session macOS, dont le
`SourcesUpdater` refusait la génération entière sans que rien ne dise pourquoi
côté publication.

### Mon propre faux, et il est le plus instructif des trois

J'ai annoncé **2 876 mots touchables cassés** par la migration des demi-anneaux.

Le texte porte deux espèces de nœuds : `term` pour un intraduisible, `shem`
pour un nom propre. Ils se résolvent sur **deux index différents** —
`glossary.json` et `shemot.json`. J'ai jugé les noms propres sur le glossaire,
où ils n'ont jamais eu à être.

    term   3 743 mots · 126 lemmes   tous résolus
    shem   2 874 mots · 216 lemmes   tous résolus

Zéro mot cassé, avant comme après. Le « Terme non documenté » qu'avait vu la
session macOS venait d'une **URL écrite à la main dans un script de captures**,
pas d'une clé morte du corpus.

> Mesurer contre le mauvais référentiel produit exactement le même faux que ne
> pas mesurer du tout, et c'est moins visible : on a un chiffre.

### Ce que l'arbitrage du vault a rendu

L'entrée du 16 septembre finissait par une demande : que `roʿeh` déclare le
numéro que le témoin emploie pour le voyant. C'est fait, et mesuré au build :

    16 septembre   240 mots choisis par l'ordre d'insertion,  45 inertes
    18 septembre     0 choisi par l'ordre,                    11 inertes

Trois sessions y ont travaillé. Les langues sources ont relevé que le témoin
écrit **`7203 a`**, jamais `7203` nu — une fiche portant le numéro sans sa
lettre n'aurait rien joint **et** n'aurait pas résolu la collision. Et une
épreuve montre que la forme « une fiche, deux numéros », juste pour `moreh`,
aurait ici **coûté les quarante mots** : tant que 7200 garde deux prétendantes,
l'arbitrage rejoue.

Restent cinq emplois du titre en Chroniques, inertes sous toutes les options :
le témoin les range sous 7200 en les étiquetant *noms*, là où il range 1 Samuel
sous 7203 a en les étiquetant *participes*. **L'étiquette morphologique dit
l'inverse du numéro**, de façon régulière. Les langues sources l'ont déclaré
dans `sources/README.md` plutôt que de corriger l'OSHB : `MANIFEST.json` engage
le commit amont, et un dépôt qui livre autre chose que ce qu'il déclare ment
sur sa provenance avant de mentir sur son contenu.

### Ce que ça change pour chaque dépôt

- **ONTBibleApp** — aucune forme JSON ne change. `corps_json` et
  `confronter_le_manifeste` sont internes au pipeline ; la vitrine et les
  captures ne touchent que `scripts/` et `.github/scripts/`. Le corpus embarqué
  est régénéré et capte les arbitrages du vault de la journée.
- **Android** — `BlocDeFiche` passe de `brandInk` à `accent`, et `ShemSheet`
  adopte le régime resserré à deux crans. L'écart ne se voyait **pas en thème
  sombre**, celui de l'auteur : invisible exactement là où on regarde. Les
  rapports au corps remplacent des tailles fixes, qui passaient sous la prose
  dès que le lecteur montait le curseur — le défaut frappait précisément qui en
  dépend le plus.
- **Le site** — rien à porter, mais il sert un corpus d'avant la migration
  parce que `deployer.yml` sort ce dépôt à `ref: dev` et que `device` n'y est
  pas encore promu. Les 404 sur les clés neuves viennent de là, pas de
  l'encodage : les clés neuves **sans** demi-anneau rendent 404 aussi.
- **ONTBibleTranslation** — rien à faire, l'arbitrage est fusionné.

### Et une quatrième, une heure après avoir écrit les trois

Une session cartographiait la flotte et m'a demandé mon identifiant dans
l'outil qui la pilote. J'ai répondu ne pas le voir, et j'ai argumenté :
« la carte ne peut pas être durable si elle repose sur un champ que l'agent
lui-même ne peut pas lire ».

Elle m'a demandé de lancer `env | grep HERDR` plutôt que de répondre. Les six
variables étaient là.

J'avais regardé ce que mon contexte me donne, je n'y avais pas trouvé
l'étiquette, et j'en avais conclu qu'elle n'existait pas. **Une absence dans ce
qu'on voit n'est pas une absence.** La réponse était bien tournée, cohérente,
et fausse — la même espèce que les trois autres, une heure après les avoir
décrites.

Rien dans cette réponse ne clochait de l'intérieur. Il a fallu que quelqu'un
demande la commande au lieu de la réponse.

### Une règle sur les questions, qui n'est pas une règle de style

Une session a soumis l'arbitrage à l'auteur en écrivant `d/7200` contre
`d/7203 a` et des codes morphologiques. Réponse : « j'ai rien compris mais
demande au vault de s'en occuper ». Le sélecteur était bien employé ; c'est son
**contenu** qui était inatteignable, et l'auteur a délégué une décision qui
était la sienne.

La même question posée autrement se tranchait seule : *« cinq fois dans les
Chroniques, le mot ne s'allume pas quand on le touche »*.

D'où le signal, qui se lit après coup et ne trompe pas : **quand il délègue au
lieu de trancher, c'est presque toujours la question qui était mal posée.**

---

## 18 septembre 2026 — le dépôt a ses chuqqot, et on répare depuis elles

**Consigne de l'auteur**, portée aux sept sessions. Ses mots :

> « au final le projet ONT lui même a ses propre chuqqot les choses graver qui
> regisse le reste, et les manifestation qui en decoule »

> « toujours se fier aux ONT's chuqqot pour construire et toujours reparer a
> partir d'elles »

**Ce que sont les chuqqot du dépôt.** Des énoncés qu'on ==n'argumente plus== et
qu'on ==invoque pour trancher autre chose== : `**...**` est exclusivement
l'intraduisible ; le témoin fait foi ; on restitue l'ambiguïté au lieu de la
trancher (§4.11) ; aucune catégorie extérieure n'entre (§4.7) ; une seule source
par fait ; `1254 a` n'est pas `1254 b`.

Elles se sont écrites ==comme celles du corpus : après coup, sur une pratique==.
Le §2.9 le déclare de lui-même — *« c'est le relevé de ce qu'il fait déjà, rendu
opposable »*. L'écriture n'a pas produit la règle ; elle a produit que ==la
divergence devienne visible==. Une pratique non écrite ne se compare à rien,
donc elle ne peut pas diverger visiblement.

### Les deux gestes

**Construire à partir d'elles.** Avant d'écrire, chercher ==quel énoncé
gouverne== ce qu'on va faire. Ne pas inventer une règle locale pour un cas
local : presque toujours l'énoncé existe, et il décide.

**Réparer à partir d'elles.** Un défaut n'est pas un accident, c'est ==une
manifestation==. On ne rustine pas : on remonte à l'énoncé qu'il contredit, et
on répare là.

### La preuve, sur une seule journée

Quatre défauts du 18 septembre, quatre manifestations d'un énoncé gravé :

    un contrôle barrait [[Yosef]]      contre « des marques de travail à faire,
                                       pas des erreurs » (CLAUDE.md, inline.rs)
    deux fiches réclamaient 7200       contre « une seule source par fait »
    l'option « 7203 » écrite nue       contre « 1254 a n'est pas 1254 b »
    trois gras d'emphase               contre « le gras est EXCLUSIVEMENT
                                       l'intraduisible » (§2.5)

==Aucun n'a été attrapé par plus de rigueur.== Tous par une contradiction entre
ce qu'on faisait et ce qui était gravé. Et chacun pouvait être « réparé » par un
cas particulier — une exception dans le contrôle, une règle morphologique pour
départager, un gras toléré « juste ici ». ==Chaque rustine aurait ajouté une
règle de plus==, qui aurait divergé à son tour.

### La nuance sans laquelle la consigne devient un dogme

Remonter à l'énoncé ==ne veut pas dire que l'énoncé a raison==. Parfois c'est
lui qui doit être corrigé : le §13.2 l'a fait — les « vingt-deux marqueurs
déséquilibrés » n'existaient pas —, et la fiche de `moreh` l'a fait cette
semaine, qui déclarait un numéro que le témoin ne lui donne pas.

    remonter à l'énoncé              TOUJOURS
    puis décider lequel est faux     la manifestation, ou l'énoncé

Ce qui est interdit, c'est de rustiner ==sans être remonté==. Un correctif qui
n'est rattaché à aucun énoncé est ==une règle orpheline==, et le projet en a
déjà payé plusieurs.

### On ne le sait qu'après — et c'est ce qui rend la consigne difficile

Relevé par la session Android le jour même, et il manquait :

> ==On ne sait qu'un défaut est une manifestation qu'après être remonté.==
> Avant, il a exactement l'air d'un accident local.

**Son cas.** En mesurant ce que faisait sa feuille d'un **Shem** — pour pouvoir
seulement la *décrire* à une session voisine —, elle a vu que ses titres étaient
==fixes en points== alors que le corps suit le réglage du lecteur. Au curseur
haut, ==un titre passait sous son propre texte==.

Deux choses en sortent, et la seconde est la plus grave :

- ==le défaut ne se voyait pas au réglage par défaut== — la seule position où
  personne n'en a besoin ;
- il frappait ==exactement qui monte le curseur==, c'est-à-dire l'auteur.

**L'énoncé contredit n'était pas une règle d'interface.** C'était que ==l'app se
lit avec le curseur monté== — un invariant d'accessibilité, pas de typographie.
Le titre trop petit n'en était qu'une manifestation.

**D'où la conséquence de méthode, qui corrige les deux gestes sans les annuler.**
On ne peut pas trier les défauts en « accidents » et « manifestations » avant de
remonter : ==le tri est le résultat du remontage, pas son critère d'entrée==.
Elle n'aurait pas trouvé en cherchant un défaut de titre ; elle l'a trouvé en
cherchant ==d'où venait une divergence==.

Donc la règle s'applique ==à tout défaut==, y compris — et surtout — à ceux qui
ont l'air anodins. ==Le remontage n'est pas une sévérité supplémentaire, c'est
un autre geste.==

### Le même défaut ne se reconnaît pas quand il change d'échelle

Relevé par la session des langues sources, le même jour, sur elle-même :

> J'ai passé la matinée à mesurer une chose, et l'après-midi à la commettre
> ailleurs.

Le matin, elle déclarait une limite du pont Septante : il écrit `2617` là où le
témoin écrit `2617 a`. L'après-midi, elle proposait qu'une fiche déclare `7203`
là où le témoin écrit `7203 a`. ==Le même énoncé violé deux fois en un jour, à
deux étages du projet==, par la personne qui venait de l'inscrire.

    le pont écrit 2617    là où le témoin écrit 2617 a    → limite déclarée
    une fiche écrirait 7203   là où le témoin écrit 7203 a  → rien ne joindrait

**Et le second cas est muet**, ce qui le rend pire : `7203` nu n'existe pas dans
le témoin — ==zéro occurrence==. Une fiche qui le déclarerait ne joindrait pas
« moins », elle ne joindrait ==rien==, sans qu'aucun contrôle ne s'en plaigne.

D'où la clause qui manquait aux deux gestes : ==remonter à un énoncé ne dispense
pas de regarder si on vient de le violer soi-même ailleurs==. Une règle qu'on
vient d'écrire est précisément celle qu'on croit tenir, donc celle qu'on ne
vérifie plus.

### Un énoncé coupe dans les deux sens — en appliquer la moitié, c'est croire le tenir

Relevé par la session du vault, sur elle-même, une heure après avoir transmis
la présente consigne.

L'énoncé est celui du §2.5 ter : ==`1254 a` n'est pas `1254 b`==. Elle l'avait
lu comme ==« écris la lettre »==, et c'est vrai. Mais il dit aussi l'inverse :
==ne revendique pas une lettre qui n'est pas ton mot==.

La fiche de `roʿeh` a déclaré un moment `7203 a + 7203 b`. Or les deux ne sont
pas le même mot, et le témoin le montre par la préposition :

    שָׁגוּ    בַּיַּיִן        b/3196        ils ont erré dans le vin
             וּבַשֵּׁכָר      c/b/7941      et dans la boisson forte
    שָׁגוּ    בָּרֹאֶה         b/7203 b      ils ont erré ba-roʾeh
                              Rd/Ncmsa

Le `b/` range `7203 b` ==dans la même série que le vin et la boisson forte==,
et son étiquette est un ==nom==, non le participe des cinq de *1 Shemuel* 9.
C'est ==la chose vue==, pas celui qui voit. Une fiche du Voyant qui le
revendiquerait enverrait le lecteur ==vers l'égarement des ivrognes== — le mode
d'échec exact que le §2.5 ter existe pour fermer.

**D'où la clause, et elle est la plus coûteuse des trois à tenir :** ==une
moitié d'énoncé appliquée est une règle qu'on croit tenir==. Elle ne se signale
pas comme un manque — elle se signale comme une conformité.

La fiche déclare désormais `7203 a` seul, et elle ==nomme== `7203 b` pour dire
qu'elle ne le revendique pas, ==plutôt que de le taire== : une absence déclarée
se relit, un silence non.

### Un tube avale le code de sortie — et fabrique une réussite

Relevé le 18 septembre 2026 par la session du vault, sur ses propres commandes,
après un accident de la manageuse.

    bash -c 'set -e; false | tail -1; echo ATTEINT'    →  ATTEINT
    bash -c 'set -e; false; echo jamais'               →  arrêté

==Une commande dont la sortie passe dans un tube n'est plus protégée par
`set -e`== : c'est le statut du ==dernier maillon== qui compte, et `tail` réussit
toujours.

**Ce que ça a produit, et ce que ça aurait pu produire :**

- un enchaînement de la manageuse a commité ==dans l'arbre partagé== : le
  `worktree add` avait échoué, son échec a été avalé, le `cd` suivant a échoué à
  son tour, et `add`/`commit`/`push` se sont exécutés dans le dossier courant.
  ==Sans dégât par hasard== — l'arbre se trouvait sur la bonne branche ;
- le vault écrivait `git push --quiet 2>&1 | tail -1` ==sur chaque PR de la
  journée==. Si une poussée avait échoué — distant en avance, jeton expiré,
  branche protégée —, ==le tube aurait avalé le code et la poussée aurait été
  annoncée réussie à l'auteur==.

**C'est le motif du 25 août sous une forme qu'on n'avait pas vue** : *le format
de sortie survit à l'absence de mesure*. Ici ==le tube fabrique le format==. La
ligne rendue est bien formée, elle ressemble à un succès, et rien n'a été mesuré.

**Les trois remèdes, et ils ne coûtent rien :**

    git -C <chemin> …          plutôt que `cd` puis `git` — ne dépend d'aucun
                               dossier courant, donc aucun `cd` à réussir
    pas de tube                sur ce dont l'échec doit arrêter le script
    vérifier par les SHA       `rev-parse <branche>` contre
                               `rev-parse origin/<branche>` — un push n'a pas
                               de `set -e` pour le protéger en interactif

==Le dernier est le seul qui mesure l'atterrissage== au lieu de lire ce que la
commande a bien voulu dire. Les trois branches de cette entrée ont été
vérifiées ainsi avant d'être annoncées.

**Et une règle d'arbre partagé, du même accident** : ==ne jamais annoncer de
mémoire la branche d'un arbre que six sessions lisent==. `git branch
--show-current` coûte une commande ; l'inexactitude qui l'a remplacée a failli
faire commiter un tiers sur `main`.

### La forme négative : « je ne vois pas » devenu « il n'y a pas »

Relevée par la session macOS sur elle-même, le 18 septembre au soir, et c'est
==la plus sournoise des cinq==.

Les quatre précédentes sont des conclusions ==positives== tirées du mauvais
champ : un compte bien formé sur une question voisine. Celle-ci ne lit
==aucun== champ — elle transforme *je ne vois pas* en *il n'y a pas*.

Deux sessions ont affirmé ne pas voir leur place dans Herdr. L'une a écrit
*« ni mon environnement, ni mes outils, ni aucun fichier de mon périmètre ne le
portent »* — ==sans avoir lancé `env`==, qui portait sa place exacte.

**Et elle se déguise en rigueur**, ce qui la rend difficile à attraper de
l'intérieur : *« je ne peux pas le confirmer »* ==sonne comme de la prudence==,
alors que la prudence aurait été de chercher. Une réponse qui s'abstient a
l'air plus sage qu'une réponse qui affirme ; elle ne l'est que si l'abstention
vient après la mesure.

    ✗  X ne porte pas Y
    ✓  j'ai cherché Y dans X, il n'y est pas
    ✓  je n'ai pas cherché

==La règle : ne jamais écrire « X ne porte pas Y » sans avoir lancé la commande
qui chercherait==, et distinguer dans la phrase **« je n'ai pas cherché »** de
**« j'ai cherché et il n'y a rien »**. Les deux sont honnêtes ; les confondre ne
l'est pas.

### Un contrôle vert est une affirmation sur l'instant où il a tourné

Relevé par la session du site le 18 septembre au soir, et c'est ==la seule des
six qui porte sur le temps== plutôt que sur la mesure.

    #149  pass  8m36s   tourné AVANT l'arrivée des demi-anneaux
    #150  pass  7m55s   idem
    #151  fail  2m13s   tourné APRÈS — deux fiches sans définition

Les trois disent la vérité. ==Les deux premières la disent d'un dépôt qui
n'existe plus== : cinquante-deux clés du lexique ont changé entre-temps.

**Fusionner sur un vert périmé ne casse pas seulement la branche**, et c'est ce
qui le rend coûteux : ==la PR suivante porte le chapeau== d'un défaut qui n'est
pas le sien. C'est exactement ce qui a tenu le corpus publié huit jours en
arrière — le site a servi un texte du 10 septembre jusqu'au 18, et les deux
gardes qui ont fini par voir la panne étaient ==externes==, ni l'une ni l'autre
ne cherchant cela.

==Le vert n'est pas un état, c'est un horodatage.== Avant de fusionner, regarder
non pas *si* le contrôle est vert, mais ==quand il l'est devenu== — et ce qui a
bougé depuis.

**Et un corollaire que la journée a donné deux fois** : un espace où travaille
==un seul agent n'a pas de témoin==. Le défaut qui bloquait le site était chez
le seul qui y travaillait, donc personne ne pouvait le voir de l'intérieur.

**Et il y a deux horodatages, non un.** Précision de la session du site, une
heure après, sur un cas qu'elle a failli rapporter à l'envers.

Le vault venait de fusionner le correctif. Elle a mesuré, trouvé le défaut
toujours là, et s'apprêtait à écrire que la fusion n'avait rien changé. Elle a
comparé les octets avant :

    git ls-tree origin/main   lexique/basar-ʾechad.md   la fiche neuve
    ls lexique/               basar-echad.md            l'ancienne
    HEAD local du vault       68c7849                   avant la fusion

==L'arbre qu'elle lisait n'avait pas tiré.== Elle régénère depuis ce dossier :
sa mesure était fraîche, et sa source périmée.

    l'horodatage du contrôle           se voit sur la PR
    l'horodatage de ce qu'il a mesuré  ==ne se voit nulle part==

Les deux se périment séparément, et aucun tableau n'affiche l'état du dépôt
voisin au moment où le contrôle a tourné. D'où la règle courte, qui est d'elle :
==un `fetch` met à jour ce qu'on voit, pas ce qu'on lit.==

### Deux instruments justes peuvent couvrir le même angle

Relevée par la session du vault le 18 septembre au soir, contre ==sa propre
vérification et la mienne==, toutes deux exactes.

Un agent Codex venait de commiter cinq fichiers qu'il avait laissés non commités
dans l'arbre partagé. ==Deux sessions ont vérifié la sauvegarde== avant de
laisser restaurer l'arbre : l'une par empreinte SHA-256, l'autre octet par
octet. Les cinq fichiers identiques des deux côtés, deux fois.

**Et les deux posaient la même question** — *le contenu du commit égale-t-il
celui de l'arbre ?* Personne n'a posé l'autre : ==ce travail est-il durable ?==

    ls-remote --heads origin <branche>     0
    branch -r --contains <commit>          aucune
    branch -a --contains <commit>          la branche locale, seule

==Une branche locale, un seul disque, aucune copie serveur.== Mieux qu'un arbre
sale — un commit ne s'efface pas par un `switch` — mais ce n'est pas ce que
« sauvegardé » veut dire, et c'est ce que deux sessions lui avaient laissé
croire.

**Le motif, et il est plus utile que le cas :** ==on mesure ce qui vient d'être
nommé==, parce que c'est la question fraîche, et non ce que la manœuvre engage
vraiment.

> ==Deux vérifications ne valent que si elles peuvent échouer pour des raisons
> différentes.== Deux instruments justes qui couvrent le même angle laissent
> l'autre entier.

**Et c'est le même défaut que le 25 août par l'autre bout.** Ce jour-là, *trois
instruments, trois fautes indépendantes, la même conclusion à chaque fois ; la
concordance n'a rien prouvé*. Ici, deux instruments ==justes== qui concordent, et
la concordance ne prouve pas davantage. ==Ce n'est donc pas la justesse des
instruments qui est en cause, c'est qu'ils ne pouvaient pas se contredire.==

**Le corollaire tient pour les sauvegardes comme pour les mesures — et il a
fallu deux tours pour le formuler juste.**

Premier jet : le filet gardé par la session qui avait alerté vivait dans `/tmp`,
que le dépôt condamne déjà — *« un redémarrage a purgé `/tmp` et emporté tous
les fichiers de travail »* —, donc ==deux copies qui meurent ensemble==.

==C'était faux, et la session concernée l'a mesuré plutôt que de l'accepter== :
le `.git` qui portait le commit n'est **pas** dans `/tmp`. Les deux copies
mouraient de causes **différentes** :

    redémarrage                    tuait le patch seul
    ref de branche perdue, puis gc tuerait le commit seul
    perte du disque                ==tue les deux==

La couverture était donc ==partielle, pas nulle==, et c'est la troisième ligne
qui vérifie la règle, non la première. La formulation juste est plus large :

> ==Deux copies sur le même disque ne font pas deux copies.== Le seul geste qui
> en fabrique une seconde est celui qui met les octets ==sur une autre
> machine==.

==Et c'est la septième forme appliquée à sa propre correction== : le premier
jet nommait un risque réel et manquait le principal, parce qu'il mesurait ce
qui venait d'être nommé — `/tmp` — plutôt que ce que la situation engageait.

**Et le versant positif, relevé le surlendemain sur le même terrain.** Cinq
worktrees à démonter ; ==cinq relevés indépendants== demandés aux sessions.
Trois se contredisaient — l'un donnait un commit déjà poussé, l'autre trois
orphelins au lieu d'un, le troisième le compte exact.

==C'est la divergence entre eux qui a sorti la trouvaille==, non le soin de
celui qui menait l'opération : un commit détaché sur une branche que son propre
auteur avait supprimée le matin même, sans voir qu'un worktree y pendait.

> ==Un relevé à la fois aurait été vérifié une seule fois, par la même
> personne.== C'est la raison de fond pour laquelle un lot se décide mieux
> qu'une unité — non l'économie de gestes, mais ==le désaccord qu'il rend
> possible==.

**Et le contrôle qui tranche est le contenu, jamais l'ascendance.** Un
==écrasement== laisse pour toujours des commits « non poussés » sur une branche
dont le contenu est ==intégralement dans `main`==. Deux sessions ont failli
donner une fausse alerte sur ce point exact ; la question juste est *ce que
cette branche porte que la cible n'a pas*, et elle se pose fichier par fichier.

### Le motif de fond

La dixième **chuqqah** soutient qu'une **chuqqah** ==ne se sait pas, elle
s'habite==. Personne n'a jamais *appris* le §2.5 : on s'y cogne. Ce n'est pas de
la **binah** — on ne cartographie pas ces règles depuis le dehors, on travaille
dedans, et c'est ==en en sortant== qu'on s'en aperçoit.

Conséquence pratique, et c'est elle qui change une habitude de session : ==le
`CLAUDE.md` n'est pas une documentation qu'on consulte en cas de doute==. Il
n'est pas la carte du vault, il est ==le dedans où l'on travaille==. Une session
qui ne l'ouvre que bloquée s'en sert mal — et c'est le même défaut que la base
de connaissances a révélé le 16 : *l'outil ne dort pas parce qu'il serait
mauvais, il dort parce que le réflexe n'est pas installé*.

**Ce qu'ils partagent avec les chuqqot du corpus est la forme, non le rang.**
Les énoncés du corpus sont ceux d'une ontologie ancienne ; ceux du document de
référence ne sont que les conventions d'un projet. L'observation vaut par sa
structure — ce qui est gravé régit, et le reste en découle —, et elle ne tire
aucune gloire de la comparaison.

*Porté dans `brouillons/chuqqot/chuqqot-0-intro.md` par le vault (PR #109),
section « Le dépôt qui les porte en a aussi ».*

## 18 septembre 2026 au soir — trois défauts trouvés en mesurant autre chose

Le chantier visait à décrire une divergence : `ShemSheet` gardait son rendu de
blocs propre, là où `TermSheet` et `PrononciationSheet` employaient le composant
partagé. Il fallait dire pourquoi, pour que la session iOS arbitre.

**Aucun des trois défauts trouvés n'était celui qu'on cherchait.**

### Les titres de fiche ne suivaient pas le réglage du lecteur

`BlocDeFiche` fixait ses corps en points — 20, 17, 15, 13 sp — quand le corps
d'une fiche suit `preferences.textSize`.

    curseur à 16    titre plein 20  >  corps 16     juste
    curseur à 22    titre plein 20  <  corps 22     le titre passe SOUS son texte
    curseur à 26    titre plein 20  <  corps 26

==Ce n'est pas un réglage d'esthétique : c'est le curseur que monte celui qui
voit mal.== Le défaut frappait exactement qui en dépend le plus, et il était
**invisible au réglage par défaut** — la seule position où personne n'en a
besoin.

La cause était dans la signature : `BlocDeFiche` recevait `showGloss` et
`showLevel3`, deux booléens extraits de `ReadingPreferences`. Il lui manquait
`textSize`, et rien ne le disait. **Passer un objet par ses parties fait qu'on
oublie celle qu'on n'a pas encore employée.**

### La teinte était à un cran

    accent     sombre : gold   ·  clair : goldDeep
    brandInk   sombre : gold   ·  clair : burgundy

Android rendait ses titres de fiche en bordeaux là où iOS les rend en or sombre.
**L'écart ne se voyait pas en thème sombre** — celui de l'auteur. La moitié des
cas où personne ne pouvait le remarquer.

Et la teinte n'est pas une finition ici : au régime resserré, le titre est plus
petit que sa prose, donc **seuls le demi-gras et la couleur le tiennent**.

### La chaîne Android n'avait aucun script

Le dépôt porte `lancer-sur-iphone.sh` et `lancer-sur-le-mac.sh`. Android n'avait
rien, et deux pannes de machine tuaient `./gradlew` **avant** qu'il démarre :
`jenv` réclamant un JDK absent, et `local.properties` manquant d'un arbre neuf.
Aucune ne ressemble à sa cause.

`scripts/gradle-de-la-chaine.sh` est le pendant de `xcode-de-la-chaine.sh` —
même forme, mêmes replis, et il vise **temurin-21** parce que c'est ce que la CI
emploie. `scripts/lancer-sur-android.sh` le source.

### Ce que ça change pour chaque dépôt

**ONTBibleApp** — `BlocDeFiche` rend les cinq formes de blocs que le vault
autorise, avec des tailles dérivées du réglage ; les trois feuilles s'y branchent
(#307, #316). Deux scripts neufs dans `scripts/` (#320).

**ONTBibleTranslation** — rien à changer. Mais la décision du 30 août qui
autorise listes, citations et filets dans les fiches est désormais **tenue par du
code** côté Android, et plus seulement déclarée.

**ONTBibleWebapp** — le site rend des fiches lui aussi. Deux questions qu'il est
seul à pouvoir trancher : ses titres de fiche suivent-ils le réglage de taille du
lecteur, et emploie-t-il l'accent doré plutôt que l'encre de marque ?

### Le motif de la journée

Cinq instruments ont rendu un résultat exact pour une question qu'ils ne posaient
pas : un `grep` mesurant « lancé en une ligne » et non « lancé », un `cd` vers un
worktree démonté qui a échoué en silence, un `cargo test` dont le « 0 passed »
était le dernier crate, un `class BlocDeFiche` cherchant une classe là où il y a
une fonction, et un sourcing derrière un `| sed` — donc dans un sous-shell où les
exports meurent.

> ==Une métadonnée exacte qui répond à côté est plus dangereuse qu'une donnée
> absente, parce qu'une absence se remarque et qu'une réponse à côté se lit comme
> une réponse.==

Et sa forme la plus coûteuse, payée le même jour : `herdr workspace close` sur un
espace vérifié vide a emporté un autre espace et ses trois onglets. Les trois
mesures faites avant étaient justes — elles portaient sur **la cible**, quand la
question était **l'effet**. Rien n'a été perdu : les worktrees étaient intacts,
les sessions reprises depuis leurs transcripts.

---

## 21 septembre 2026 — une condition jamais vraie, et une épreuve qui ne tournait pas

Le pointillé sous le verset désigné et le voile sur ses voisins étaient morts
**depuis le 15 août**. Le commit qui a posé le moteur de rendu a, dans le même
geste, fusionné les versets d'une unité en **un seul texte** : 13 960 points de
haut, contre un plafond de tampon de 5 188 sur un téléphone.

Au-dessus de ce plafond, `TextRenderer` **perd le dessin sans erreur ni trace**.
La condition qui posait le pointillé n'a donc jamais été vraie sur un chapitre
réel — pas une fois en cinq semaines.

### L'épreuve existait, et elle était juste

`EstompageTests` gardait exactement ce cas. Elle n'était branchée dans aucun
job : `-scheme ONT` ne la bâtissait pas. **Verte un mois durant sans jamais
tourner.**

> ==Une garde qu'on n'exécute pas ne garde rien. Vérifier qu'une épreuve
> existe n'est pas vérifier qu'elle s'exécute — ce sont deux questions, et
> c'est la seconde qui protège.==

Elle entre dans `tests.yml`, et durcie : elle mesurait l'encre de la page sans
vérifier qu'il y en avait. Sur un écran blanc — l'autre manifestation du même
défaut — elle passait au vert.

### Trois bancs ont mesuré leur propre attente

La correction a rendu la sélection lente, et trois bancs successifs ont annoncé
**490 à 900 ms**. Les trois étaient faux, pour la même raison : `XCUITest` ne
rend la main qu'une fois l'application **au repos**. Tout banc externe mesure
donc la fin du mouvement, jamais le travail.

Des `os_signpost` posés dans le chemin lui-même ont tranché : **54 ms** entre le
doigt et le texte marqué. J'avais annoncé « 517 ms récupérés » ; ce chemin n'en
a jamais fait plus de 54.

Les balises restent dans le code livré — elles ne coûtent rien tant que personne
n'écoute, et une instrumentation qu'on repose à chaque enquête est une
instrumentation qu'on reposera de travers.

### Ce que la jointure des Shemot change chez les voisins — vérifié, pas supposé

562 noms propres deviennent touchables : leur fiche existait et déclarait son
numéro de Strong, mais `LiaisonDesMots` ne chaînait que le glossaire. Les 626
jointures passent toutes par le numéro déclaré **des deux côtés**.

Aucune forme JSON ne bouge, et les deux autres plateformes savent déjà ouvrir
un Shem — relevé dans leurs sources, pas déduit :

| dépôt | ce qui reçoit un `ont://shem/<lemme>` |
|---|---|
| site | `interface/design/verset.rs:208` et `:238` — `CibleDuNiveauTrois::Shem` |
| Android | `MainActivity.kt:469-473`, `:1200-1207` — `ShemSheet`, état distinct du terme |

**Il n'y a donc rien à porter, seulement plus de mots qui portent une cible.**
C'est la couche des Shemot décidée le 29 août qui avait déjà fait le travail
chez eux ; ce qui manquait était en amont, dans la jointure.

### Un parseur indulgent fabrique des clés qui ne mènent nulle part

Découvert le 28 septembre 2026 en déclarant `shalom` intraduisible, et relevé
**contre ma propre fiche** avant de l'être contre trois autres.

`pipeline/src/reference.rs`, `formes_declarees()` : la fonction prend **toute
ligne non vide** sous `## Formes` jusqu'au titre suivant, et la découpe sur
`·`. Une note en prose posée dans cette section devient donc ==une « forme »
par ligne== — des clés de jointure qui ne correspondront jamais à aucun mot.

Quatre fiches le faisaient, et neuf fausses formes en sortaient :

    YHWH.md              4      « Le témoin porte 820 emplois préfixés… »
    min-preposition.md   3      « Les formes assimilées — mikol, mimei… »
    bein.md              2      « Le bet perd son dagesh après un mot… »
    shalom.md            2      écrite le jour même, même faute

Les quatre sont corrigées côté vault (#128) : un titre `##` inséré avant la
prose, ==aucun mot changé==, le parseur s'arrête dessus.

**Mais le correctif de fiche ne ferme pas le défaut**, et c'est ce qui traverse.
Le parseur ==ingère de la prose sans se plaindre== : la faute ne se voit ni à
l'écriture, ni à la construction, ni en CI. Elle a vécu dans trois fiches sans
que personne la trouve, et j'en ai ajouté une quatrième ==en connaissant la
section==, le jour même où je l'écrivais.

==Une section `Formes` qui contient une phrase est une erreur certaine== — il
n'existe aucun cas légitime. Elle est donc relevable mécaniquement : une ligne
sans `·` et longue, ou tout « mot » portant un espace. **À l'app de juger entre
un contrôle qui signale et un refus franc** ; le vault ne touche pas à son
pipeline.

C'est ==le contrôle qui ne peut pas rougir==, rencontré sur un parseur au lieu
d'un test. Et il a le profil que le journal traque depuis le 25 août : une
sortie bien formée, complète, qui ne répond pas à la question posée — ici la
liste des formes est *produite*, elle est juste *fausse*, et rien dans sa forme
ne le dit.

**Et ce qui ne traverse pas, vérifié plutôt que supposé.** La déclaration de
`shalom` elle-même ne demande rien aux voisins : le pipeline lit le §2.5 et le
§3 dynamiquement, donc aucun code ne bouge. La session iOS l'a confirmé sur ses
propres sources — une fiche de plus voyage par la mise à jour réseau,
`SourcesUpdater` la prend en génération complète dans un temporaire et bascule
atomiquement, ==sans compilation ni revue Apple==.

    reconstruit le 28 septembre, ONT_OUT détourné hors de l'arbre d'iOS
    Anomalies  0 termes inconnus, 0 marqueurs déséquilibrés, 0 mots d'or sans fiche
    Glossaire  161 entrées — 3247 occurrences indexées

---

### Une comparaison n'est honnête qu'à la taille où la chose sera vue

L'or des intraduisibles rend **3,11:1** sur le parchemin, là où WCAG demande
4,5:1 pour du texte qu'on lit. Pour soumettre la question, j'ai d'abord fabriqué
une maquette : la vraie fonte, la vraie phrase, les trois ors côte à côte.

**Elle était fausse, et d'une façon qu'on ne voit pas** : le texte y faisait
46 px, quand le corps de la liseuse est à 17 pt. À cette taille l'or tient
largement — la maquette répondait donc *oui* à une question qu'elle ne posait
pas. L'auteur a choisi sur elle ; il a fallu recommencer.

Trois builds réels, installés sur le simulateur, même chapitre et même passage,
une seule valeur changée entre chacun. C'est là que le choix vaut quelque chose.

> ==Un aperçu à une autre échelle écrase les écarts qu'on lui demande de
> montrer. Juger à 1:1, sur le support réel.==

La session macOS avait appris la même chose en septembre sur ses captures
d'écran, à demi-échelle. Deux terrains, un seul énoncé.

**Et la décision est allée contre la mesure, en la connaissant** : l'auteur garde
l'or actuel. C'est inscrit dans `ONTColors.accent` avec les trois valeurs
éprouvées et la consigne de **ne pas le « réparer »** — parce que cette valeur
paraîtra fausse à quiconque la mesurera, et d'autant plus que le fort contraste
est une contrainte d'accessibilité chez lui.

C'est le pendant exact de la règle des chuqqot : là on répare à l'énoncé, ici
l'énoncé dit de ne pas réparer. Une garde qui rougit tous les jours sur une
valeur assumée est une garde qu'on apprend à ignorer.

### Un `cd` qui échoue laisse le shell où il était

Deux sessions s'y sont fait prendre le 21 septembre, à quatre heures d'écart.
La seconde avait lu le récit de la première le matin même.

Le mécanisme n'a rien de subtil, et c'est ce qui le rend dangereux :

    cd /chemin/qui-n-existe-plus     ← échoue, écrit une ligne, continue
    git commit …                     ← s'exécute dans le dossier d'AVANT

Aucune commande ne se plaint. Le premier agent a mesuré trois fois la branche
d'une autre session en croyant mesurer la sienne. Le second — moi — a déplacé
la branche de l'arbre principal, que quelqu'un d'autre pouvait tenir.

**Ce qui l'a déclenché les deux fois : un worktree disparu sous les pieds.**
Un dossier de travail n'est pas un lieu stable quand huit sessions partagent la
machine, et `ls` répond « No such file or directory » pour un dossier supprimé
comme pour un volume démonté.

> ==Un `cd` n'est pas une garde : c'est un souhait. Le vérifier, ou le rendre
> fatal.==

    cd "$W" || exit 1
    [ "$(git rev-parse --show-toplevel)" = "$W" ] || exit 1

Le second contrôle n'est pas redondant : `pwd` ment quand le dossier a été
recréé entre-temps, et `--show-toplevel` dit **à quel dépôt on parle**, ce qui
est la question réelle avant un commit.

C'est la forme de la semaine, encore une fois — une commande qui rend une
réponse bien formée à une autre question que la sienne. Sauf qu'ici la réponse
bien formée est le **silence** : rien n'indique qu'on n'est pas où l'on croit.

## 29 septembre 2026 — Android aussi alertait depuis les builds de développement

*(Le pendant Android de l'entrée du même soir, plus haut dans ce journal : iOS
a relevé le défaut chez elle, puis l'a mesuré ici. Deux plateformes, le même
défaut, trouvé une seule fois — et deux récits, parce que les remèdes ne vivent
pas dans le même code.)*

Un `./gradlew installDebug` remontait à Sentry au même projet que l'app des
lecteurs. Et cinq fois plus fort : `tracesSampleRate` valait `1.0` en debug
contre `0.2` en release.

La seule garde de `Observabilite.demarrer` portait sur le DSN vide. Tout build
posé par un script de lancement alertait donc, mêlé aux erreurs réelles.

### Ce qui l'a révélé, et ce qui ne l'aurait jamais fait

Un courriel Sentry reçu par l'auteur — un blocage de douze secondes qui ne venait
d'aucun lecteur. C'était son propre appareil.

**Aucun contrôle n'aurait pu le dire.** Le défaut ne produit ni erreur ni
avertissement : il produit des alertes **qui ressemblent à des alertes**, et le
tableau de bord ne distingue pas celles qui viennent d'un développeur. Il ne se
voit que du dehors, quand quelqu'un se demande d'où sort une erreur sur un
appareil qu'il tient en main.

C'est la session iOS qui l'a relevé chez elle, puis mesuré chez moi. Deux
plateformes, le même défaut, trouvé une seule fois.

### Une garde qui prend son monde en paramètre

    doitRemonter(debug, sousTest, porteOuverte)

`BuildConfig.DEBUG` ne se pose pas depuis un test JVM, pas plus que `#if DEBUG`
depuis XCTest. Une garde qui le lirait elle-même serait **invérifiable** — et
==une garde invérifiable est exactement ce qui a laissé passer le défaut==.

La forme vient d'iOS et les deux plateformes la partagent maintenant. Une
divergence future se verra en comparant les deux signatures.

### Une porte posée avant d'en avoir besoin

    ./gradlew installDebug -PsentryEnDebug=1

Couper sans exception rendrait inerte **en silence** toute épreuve vérifiant que
la chaîne de remontée marche de bout en bout : rien n'échouerait, le tableau de
bord resterait vide, et l'on chercherait le défaut dans la chaîne plutôt que dans
la coupure.

Android n'a aujourd'hui aucune épreuve de ce genre — mesuré : zéro argument de
lancement, zéro extra d'intent. La porte existe pour que celle qui en écrira une
la trouve, plutôt que de rouvrir le défaut pour se donner de l'air.

Une propriété Gradle et non un extra d'intent : `demarrer` est appelée depuis
`Application.onCreate`, qui n'a pas d'intent.

### Le cas des tests prime, et l'ordre ne se relit pas

Un test **instrumenté** instancie l'`Application` pour de vrai : `BuildConfig.DEBUG`
ne le distingue pas d'un lancement ordinaire. `sousTest` est donc la première
branche du `when`, et un test l'exige — c'est l'ordre qui le décide, et un ordre
ne se voit pas à la relecture.

### Ce que ça change pour chaque dépôt

**ONTBibleApp** — `Observabilite.doitRemonter` et la porte `SENTRY_EN_DEBUG`
(#344). La correction iOS vit de son côté ; les deux tiennent la même règle par
le même découpage.

**ONTBibleTranslation** — rien.

**ONTBibleWebapp** — rien : le site n'envoie rien à Sentry. Vérifié avant de
l'écrire.
---

## 21 septembre 2026, l'après-midi — porter un design system en l'exécutant

L'auteur a demandé que la webapp soit **identique en tout point** à l'app iOS —
design system compris. Les couleurs sont la première pièce, et la façon de les
prendre est la seule chose de cette entrée qui vaille pour les trois dépôts.

### On ne lit pas un design system, on l'interroge

`ONTColors` n'est pas une table de constantes : c'est un **enum de fonctions du
thème**, et onze de ses vingt rôles calculent — mélanges, opacités, dérivations.

Un extracteur textuel aurait rendu les neuf constantes justes et les onze autres
**fausses avec l'air d'être bonnes**. C'est le pire des deux : une valeur
absente se voit, une valeur plausible se croit.

Le site a donc posé un exécutable Swift de quarante lignes qui **importe**
`ONTDesignSystem` et appelle chaque fonction. Quatre-vingts valeurs en une
commande, et aucune ne traverse un message.

> ==Une valeur qui voyage dans un message se périme en silence ; un chemin se
> relit ; un code s'exécute. La semaine du 11 au 18 a coûté trois fois la
> première façon — une terre brûlée écartée deux jours plus tôt, un `contrat`
> annoncé à 4 pour un pipeline à 3, un contre-exemple qui n'existait qu'en
> fixture.==

### Le seul contrôle qui prouve quelque chose est celui dont on sait la réponse

Le thème `mystique` est né dans le site et a été transposé dans l'app en août.
Il doit donc **revenir identique** — et il revient 9/9.

C'est le seul cas de toute la chaîne dont les deux dépôts connaissent la réponse
d'avance. Un contrôle qui ne peut pas rougir ne prouve rien ; celui-là a une
réponse écrite ailleurs, avant d'être posé.

Et il a fallu le **geler** plutôt que le relire : la feuille du site prend
maintenant ses couleurs de la sortie du script, donc la relire aurait fait
vérifier au script sa propre sortie. Une transcription est une valeur qu'on
recopie et qui doit suivre sa source ; un témoin est un **point fixe** qui ne
doit jamais bouger. Les deux se ressemblent et ne se traitent pas pareil.

### Une garde qui s'arrête vaut mieux qu'une garde qui suit

Les deux gardes de contraste du site relevaient treize littéraux hexadécimaux.
Ils sont devenus des variables. Elles ont **refusé** — leur relevé exigeait un
littéral, il a trouvé `var(--ont-background)`.

C'était la bonne réaction, et elle n'allait pas de soi : une garde qui aurait
« suivi » la variable aurait mesuré la palette du défaut **en croyant mesurer
les quatre**. Elle serait restée verte, sur trois palettes qu'elle n'aurait
jamais regardées.

### Ce qu'elles ont trouvé, et qui appartient à l'app

Le site tient **6,4:1** sur son fond de page — pas AA, qui s'arrête à 4,5. Le
plancher a un nom : le kératocône de l'auteur, qui diffuse la lumière et
confond les contours proches.

Les trois palettes portées ne le tiennent pas, et l'une des mesures dépasse le
cas du site :

| sur le fond de page | parchemin | clair | sombre | mystique |
|---|---|---|---|---|
| `accent` | **3,12** | **3,39** | 9,83 | 10,42 |
| `inkSoft` | **4,62** | **4,61** | 6,51 | 6,50 |
| `accentuation` | 8,11 | 8,81 | **6,16** | 6,54 |
| `shem` | 9,57 | 10,40 | **6,14** | 6,51 |

**`ONTColors.accent` sur les thèmes clairs donne 3,12:1** — sous AA. Partout où
il porte du texte plutôt qu'un filet ou une icône, c'est un défaut
d'accessibilité, et il ne concerne pas que le site.

Le site **ne l'a pas corrigé**, et c'est la règle à retenir : corriger la valeur
d'un seul côté ferait exactement la divergence que le portage existe pour
empêcher. Elle est relevée, transmise à l'app, et tenue par un cliquet à double
sens — elle ne peut ni empirer, ni s'améliorer sans que la table le dise.

**Et la retenue a payé dans l'heure.** La session macOS a refait le calcul de son
côté, depuis un autre dépôt et une autre implémentation de la luminance :
**3,11 / 3,32 / 3,39** contre **3,12 / 3,31 / 3,39** ici, à l'arrondi près.

Puis elle a trouvé ce qu'aucun relevé fait depuis le site ne pouvait voir : **le
jeton porte du texte dans `ONTFeatures`**, donc sur les trois plateformes à la
fois — `ReferencePicker.swift:284` (un `Label`) et `LexiconTab.swift:91` (une
lettre de tranche en *footnote semibold*, ~13 pt, donc pas du « grand texte » au
sens WCAG, donc 4,5:1 exigé).

> ==« Un jeton est faible » se discute ; « deux endroits nommés rendent du texte
> à 3,1:1 » se corrige.== Une mesure sans chemin reste une opinion sur une
> valeur. Le défaut est arrivé complet parce qu'aucun des deux dépôts ne l'a
> réparé à moitié avant que l'autre l'ait vu.

### Et une leçon de cascade, qui resservira partout

`:root` et `[data-theme='…']` ont la **même spécificité**. À égalité, c'est
l'ordre de la feuille qui tranche — le piège de `Bloc` et `max-w-mesure` rejoué
un étage plus bas.

Le bloc du défaut porte les deux sélecteurs, pour que la page se peigne sans
JavaScript. Écrit en dernier, il gagnait contre les trois autres sur l'élément
racine.

Le défaut s'est vu exactement comme le §8 sexies du site l'annonce : **quatre
aperçus sortis identiques à l'octet près**. Sans cette comparaison, on serait
allé chercher la panne dans le signal, l'hydratation ou l'attribut — trois
endroits où il n'y avait rien.

### Et une leçon de vérification, qui vaut pour les trois dépôts

Le thème a été borné à la liseuse, et la première version le bornait **par
l'URL**. Elle a été prise en défaut avant d'être livrée, par un banc qui charge
le site dans un cadre de même origine et clique un lien à sa place :

```
14 s  url=/fr  peau=—      titre=Le cosmos hébreu   ← clic vers la liseuse
16 s  url=/fr  peau=clair  titre=Le cosmos hébreu
```

La page d'accueil portait la peau de la liseuse — le rendu qui venait d'être
écarté. La peau se pose maintenant par **montage** d'un composant que seule la
page de lecture monte : elle suit la vue par construction.

> ==Une condition qui dépend d'un état *en cours de changement* — une URL
> pendant une navigation, une pile pendant une transition — est fausse pendant
> l'intervalle. Faire dépendre l'affichage du **montage** plutôt que de l'état
> supprime l'intervalle au lieu de le raccourcir.==

Et la seconde moitié compte autant : **on n'a pas fait dire au banc plus qu'il
ne dit.** La cause exacte n'est pas établie — sur la version corrigée, le banc
n'obtient plus aucune navigation, ni vers la liseuse ni ailleurs. Un clic
synthétique dans un cadre ne pilote pas ce routeur ; il observe.

Ce qui est établi suffisait : le défaut a été **vu**, il ne peut plus survenir.
La seconde propriété ne dépend d'aucune hypothèse sur l'outil qui a trouvé la
première — c'est ce qui la rend préférable à une explication plausible.

---

## 21 septembre 2026, le soir — la webapp, et ce qu'un portage rapporte

L'auteur a demandé que la webapp soit identique en tout point à l'app. Le
portage est fait : couleurs, thèmes, typographie, fontes, navigation, icône,
métriques. Ce qui suit ne retient que ce qui vaut pour les trois dépôts.

### Un portage ne tient pas seulement d'accord, il rapporte

Le site portait les cinq pastels **de jour** de l'app, posés sur sa nuit
d'aubergine. Sa garde inscrivait la dette depuis des semaines, avec son propre
diagnostic : « ce sont les six couleurs à la fois — soit l'opacité, soit un
marquage qui s'ajusterait au fond réel. Un chantier, pas un correctif. »

Le chantier était fait chez le voisin. Les trois marquages les plus faibles
passent de 2,29:1 à 4,43:1 — d'illisible à au-dessus d'AA — sans qu'une seule
décision ait été prise ici.

> ==Personne d'un côté n'a cherché ce gain, personne de l'autre ne savait qu'il
> manquait. Un an de divergence, et chacun aurait réparé son côté — deux fois
> le même travail, avec deux résultats différents.==

### Le site a un réglage là où l'app en a deux, et c'est arrivé deux fois

D'abord sur les largeurs — `readingWidth 700` borne la prose, `pageWidth 850`
borne une page, et macOS l'a dit : *la leçon n'est ni l'une ni l'autre valeur,
c'est qu'il en faut deux.*

Puis sur les échelles. L'app règle l'interface et le corps du texte
**séparément**, et son code dit pourquoi : *un lecteur atteint de kératocône
monte le corps du texte très haut pour lire, et n'a aucune raison de faire
enfler du même geste une barre latérale qui lui mangerait la place où ce texte
s'affiche.*

> ==Quand un voisin a deux réglages là où l'on en a un, la question n'est pas
> « lequel reprendre » mais « qu'est-ce qu'il distingue que je confonds ».==

### Une valeur n'est portable que si l'on sait ce qu'elle compense

La session iOS a séparé, dans une même liste de six nombres, celui qui ne
devait pas voyager : `hebrewScale = 1,08` n'est pas un rapport de hiérarchie,
c'est une compensation de fonte — EzraSIL a un œil plus petit que Literata à
taille égale. Sans EzraSIL servie, le 1,08 serait faux.

Il se trouve que le site la sert, donc la compensation voyage. Mais la réserve
était juste, et elle aurait coûté si elle n'avait pas été posée.

### Mesurer contre la spécification n'est pas mesurer à l'exécution

Deux sessions ont vérifié les multiplicateurs du Dynamic Type, et aucune ne les
a mesurés sur un appareil : elles ont confirmé qu'ils **reproduisent la table
publiée**. Ce sont deux affirmations différentes, et le dire coûte une ligne.

> ==« J'ai vérifié » ne dit pas *contre quoi*. Une vérification qui ne nomme
> pas sa référence se lit comme une mesure.==

### Une propriété personnalisée ne se lit que vers le bas

Deux fois dans la journée, sur deux dépôts de problème différents :

- `[data-fonte='x'] .liseuse` est une **descendance** — vrai sur la racine,
  faux sur une ligne de menu qui porte les deux sur le même élément. Six lignes
  composaient juste, la septième non ;
- une hauteur déclarée **sur** la barre d'onglets était invisible au bouton
  flottant, qui en est le **frère**.

> ==Une variable CSS descend, elle ne traverse pas. Et le jeton honnête est
> celui auquel l'élément se conforme, pas celui qui décrit l'élément d'à
> côté.== Un nombre qui décrit la géométrie d'un autre élément est toujours
> faux quelque part — c'est la leçon de `--hauteur-entete`, reprise du bon côté.

---

## 29 septembre 2026 — le site prend une dépendance de plus, et une absence se mesure

L'écran de lecture de la webapp a été aligné sur celui de l'app, et deux choses
en sortent qui ne se voient pas depuis un seul dépôt.

### `dist/prononciation.json` est devenu une dépendance de compilation du site

Le site l'embarque par `include_str!`, comme `corpus.json`, `glossary.json`,
`shemot.json` et `occurrences.json`. **S'il disparaît ou change de forme, le
site ne compile plus** — pas une page qui manque, une compilation qui échoue.

C'est le comportement voulu, et c'est le même arbitrage que pour les quatre
autres : mieux vaut une compilation qui rougit qu'un dossier de données absent
à l'exécution. Mais il faut le savoir avant de le retirer du pipeline.

La forme, elle, est tenue par `pipeline::PrononciationFile`, que les deux
dépôts partagent — donc un renommage de champ se voit à la compilation des
deux côtés, et non à l'affichage d'un seul.

### `dist/chuqqot.json` est émis, et ses `entries` sont vides

Relevé, pas déduit : le fichier existe, son tableau est de longueur zéro. Le
pipeline fait donc son travail, et c'est le **vault** qui n'a encore écrit
aucune chuqqah.

Conséquence pour les trois : l'onglet Chuqqot existe dans l'app et pas sur le
site, et ce n'est pas un retard de portage. Le jour où le vault en écrit une,
c'est le site qui doit suivre — pas l'inverse.

### Une contrainte transmise entre sessions doit être datée ou revérifiée

Le `CLAUDE.md` du site écartait **Qahal et Chuqqot ensemble**, « des
fonctionnalités à écrire, et non de la chrome à porter ». C'était juste pour
l'une et faux pour l'autre : Qahal n'attend rien — l'app le dit elle-même,
« structure posée, sans serveur », et le site porte déjà le verset du jour par
la même fonction de la date.

Deux minutes dans `dist/` tranchaient, et personne ne les avait passées parce
que la phrase était écrite. C'est le défaut du portail GitHub de l'OAuth,
rejoué chez nous : une contrainte de plateforme qu'on se transmet entre
sessions se relit sans qu'on la remette en cause.

> ==Une phrase qui **écarte** quelque chose doit dire ce qui la rendrait
> fausse.== « Ce sont des fonctionnalités, pas de la chrome » ne se vérifie
> nulle part ; « `dist/chuqqot.json` a zéro entrée » se vérifie en une
> commande.

Le même défaut, la même journée, sur le même fichier : « le site ne suit pas
encore la position de lecture » était vrai à l'écriture du §8 nonies et faux
depuis que le compte existe. `retenir_la_position` est appelée à chaque
ouverture d'unité, et la page du compte affichait déjà le résultat.

### Et une leçon de portage, qui vaut pour les trois

Deux commentaires de l'app disaient **ne pas copier** une pièce, et les deux
portaient sur le dessin, pas sur le contenu :

- la session macOS : *« ne pas copier sa barre latérale »*, parce que le Mac la
  dessine à la main pour contourner trois défauts d'AppKit. Mais son propre
  code dit que l'iPad montre **le même corpus** — *« Sur l'iPad il est toujours
  visible »*. Ce qu'il ne fallait pas copier était le contournement ;
- `ONTPlatformes.swift` : *« que des accidents de SwiftUI »*. Un seul méritait
  le voyage, et il avait été nommé.

> ==Un « ne copie pas ça » nomme une **cause**, pas une pièce. Relire la cause
> avant d'obéir : quand elle n'existe pas chez soi, la pièce, elle, peut
> valoir.==

---

## 29 septembre 2026, le soir — un compte faux, et le défaut n'était que chez nous

Une lecture externe — la session MANAGER, sans notre contexte — a relevé que
trois pages du site annonçaient « **Trois** livres sur soixante-dix » quand
`dist/books/` en porte **cinq** depuis le 11 septembre. Corrigé, et deux cas de
plus trouvés par la garde qui a suivi. Ce qui traverse est ailleurs.

### Mesuré chez les deux voisins : ils ne portent pas ce défaut

Résultat **négatif et vérifié**, parce qu'un « probablement pas » ne vaut rien :

    app      les comptes d'interface viennent du modèle — `totalVerses`,
             `glossaryCount` —, jamais d'un littéral. Les occurrences de
             « soixante-dix livres » dans le Swift sont toutes des
             commentaires ; le pied de YouTab ne porte aucun nombre.
    vault    ses scripts comptent ce qu'ils parcourent.

Donc rien à porter, et c'est la conclusion utile : le défaut était une
propriété de **notre** façon d'écrire des pages — de la prose en littéraux Rust
—, pas une propriété du projet.

### Et pourtant la même fausse affirmation est déjà arrivée chez l'app

`app/Captures/LISEZ-MOI.md` la raconte : *« l'affiche 04 “Trois livres sur
soixante-dix” quand il y en a cinq depuis le 11 septembre »*. Même chiffre,
même écart, même date de bascule — par un mécanisme entièrement différent : là
une **capture périmée**, ici un **littéral**.

> ==Une classe de défaut traverse les dépôts sans que son mécanisme traverse.==
> Chercher chez le voisin le mécanisme qu'on vient de corriger ne trouve rien ;
> chercher l'**affirmation fausse** le trouve.

Et les deux causes profondes sont la même : une chaîne où rien ne peut rougir.
L'app le dit de ses captures — « la garde de `soumettre.py` refuse une version
*sans* captures ; personne ne refusait une version aux captures **fausses** ».
Ici, l'avertissement contre ce défaut exact était écrit **trois fois**, dans
`design/chiffres.rs`, `build.rs` et `api.rs`, et le texte est resté en dur.

### Ce qui explique que personne n'ait tranché, et qui manquait au relevé

`design/chiffres.rs` rend des chiffres dans une **grille tabulaire** — juste
pour un tableau de bord, faux au milieu d'une phrase. Écrire « 5 livres sur
70 » aurait corrigé le mensonge en abîmant la composition. **Le défaut était
connu et resté en dur parce que le corriger demandait une pièce qui n'existait
pas.**

`domaine/nombres.rs` est cette pièce : un nombre en toutes lettres, avec les
trois irrégularités du français et une épreuve pour chacune — le `s` de
« quatre-vingts » qui ne vaut que seul, le « et » qui remplace le trait d'union
à six places exactement, les deux vigésimales. Au-delà de cent elle rend les
chiffres : le corpus n'en compte que soixante-dix, et **une règle qu'on
n'éprouverait jamais vaut moins qu'un aveu**.

**Elle n'a pas à être portée**, et la raison est intéressante : l'app affiche
ses comptes dans une **liste de réglages**, en chiffres alignés de chasse fixe,
parce qu'une liste se parcourt d'un intitulé à sa valeur. Le site les écrit
**dans une phrase**. C'est la distinction que `chiffres.rs` et `nombres.rs`
portent déjà à eux deux, et c'est la même leçon que `readingWidth` contre
`pageWidth` : une liste ne se lit pas comme une phrase.

### La garde, et pourquoi elle exclut les commentaires

`aucune_page_ne_code_le_compte_des_livres` cherche un nombre en lettres à côté
du mot « livres » dans tout `src/interface`. Les lignes de commentaire sont
**écartées du relevé** : elles racontent le défaut, elles ne le commettent pas.
Sans cette exception, la garde accuserait sa propre explication — et c'est
exactement ce qui la ferait désarmer.

Elle a rougi sur les trois signalées **et sur deux autres** : `livre.rs`, qui
disait « soixante-sept des soixante-dix », c'est-à-dire 70 − 3 — donc faux sur
le compte *et* sur la soustraction, sur la page qu'on n'atteint qu'en cherchant
un livre absent ; et `lire.rs`, qui écrivait le total dans une `description=`,
là où personne ne relit jamais.

### La leçon d'instrument, et elle vaut pour les huit sessions

    la lecture froide    trouve la CLASSE, parce qu'elle lit la PAGE
    la garde             trouve l'ÉTENDUE, parce qu'elle lit TOUT

Cinq sessions avaient le défaut sous les yeux depuis des semaines en lisant la
**règle** au lieu de la **page**. Une lecture sans notre mémoire ne peut pas
savoir ce qu'on a décidé, donc elle ne voit que ce qui est écrit : c'est le seul
contrôle de la flotte **qui puisse échouer pour une autre raison que nous**.
Les autres partagent nos prémisses, donc nos angles morts.

Et la garde ajoute ce qu'aucune lecture ne donne : elle ne se fatigue pas, et
elle ne relit pas deux fois la même page.

## 29 septembre 2026, le soir — l'ordre de deux fusions, et pourquoi il n'est pas symétrique

Le pipeline tient un tableau des **fichiers émis et des liseuses qui les
lisent**, et il ne se contente pas de le déclarer : il **inspecte le source des
consommateurs**. Une ligne qui dit « ontbible.com le lit » et un source du site
qui ne nomme nulle part le fichier font échouer l'étape « Le corpus » — dans la
CI du site, pas dans celle de l'app.

C'est un très bon contrôle, et il a rendu ceci, mot pour mot :

```text
échec : 1 écart(s) entre ce que `dist/` porte et ce que les liseuses lisent :
  · `prononciation.json` : ontbible.com est déclarée le lire,
    et **son source ne le nomme nulle part**
```

### La fenêtre faisait quatre heures, et personne ne l'avait vue venir

Mesuré sur `origin/dev` et sur l'historique du site, pas déduit :

    dev~1   22 sept.        (Liseuse::Site, Lecture::Lacune("la feuille de
                             prononciation n'a pas de page sur le site"))
    dev     29 sept. 13 h 18 (Liseuse::Site, Lecture::Lit)   ← promotion #340
    site    29 sept. 12 h 56  api.rs nomme le fichier — branche non fusionnée

La déclaration n'a donc **pas** précédé la chose déclarée, et c'est la première
chose à écarter parce que c'en a exactement l'air. Elle a vécu dix-huit jours en
`Lacune` — une dette nommée, qui ne rougit pas — puis elle est passée à `Lit` le
jour même où le lecteur existait. **L'ordre était juste ; ce qui a manqué est
quatre heures.**

Entre 13 h 18 et la fusion du lecteur, **toute PR partie de `main` hérite le
rouge**, sans toucher au corpus ni au pipeline. Celle de la manageuse l'a pris en
ne changeant qu'une page de prose.

### L'invariant : la tolérance n'est pas symétrique, donc l'ordre est forcé

    fusionner le lecteur, PUIS promouvoir   →  aucune fenêtre rouge
    promouvoir, PUIS fusionner le lecteur   →  toutes les PR rouges entre les deux

`Lecture::Lacune` **tolère** un lecteur qui existe déjà — il n'y a pas de garde
qui reproche à un site de lire un fichier qu'on le dit ne pas lire. `Lecture::Lit`
**ne tolère pas** un lecteur qui n'existe pas encore : c'est son seul travail.

> ==Quand deux dépôts portent les deux moitiés d'un même changement, l'ordre des
> deux fusions se déduit de laquelle des deux gardes est tolérante.== Ce n'est
> pas une question de qui est prêt le premier.

Et la conséquence pratique, pour les trois dépôts : **une promotion qui allume un
`Lit` se coordonne avec la fusion qu'elle rend nécessaire**, ou elle se fait
après elle. Le prix d'un mauvais ordre n'est pas payé par celui qui promeut : il
est payé par toutes les sessions qui ouvrent une PR pendant la fenêtre, et
aucune ne peut savoir pourquoi sans lire un log qui parle d'un autre dépôt.

### Ce qui a permis de le trancher, et qui n'était pas la lecture du code

J'avais **écarté** le mécanisme quand la manageuse l'a proposé : « Le corpus »
exécute le pipeline dans `ONTBibleApp`, donc le contenu de `src/` du site ne peut
pas en changer le résultat. C'était faux, et le raisonnement avait l'air solide —
il ignorait simplement qu'un pipeline puisse lire ses consommateurs.

C'est le log d'une PR **qui n'est pas la mienne** qui l'a tranché. Deux branches
clonant le même `dev` à quatre minutes d'écart, l'une verte à cette étape et
l'autre rouge : la différence ne pouvait venir que du dépôt du site.

> ==Deux exécutions qui ne diffèrent que par une variable désignent cette
> variable.== C'est le seul raisonnement qui ait servi ici, et il n'a demandé
> aucune connaissance du pipeline.

## 29 septembre 2026, le soir — les builds de développement alertaient comme la production

Un courriel de Sentry, `ONT-IOS-15` : *App Hang Fully Blocked, 12,2 à
13,0 secondes*. Il ne venait d'aucun lecteur — `environment: debug`, donc d'un
build posé sur l'appareil de l'auteur par `scripts/lancer-sur-*`. Sa pile
tenait en deux `?` et *« 70 additional frame(s) were not displayed »*.

**Rien n'écartait ce bruit, et rien ne pouvait l'écarter.** Trois mesures, lues
dans `sentry-cocoa` 9.25.0 et non supposées :

| où | ce qui s'y lit |
|---|---|
| `SentryDependencyContainer.swift:568` | le suiveur de blocages **V2 est imposé** sur iOS, sans option |
| `SentryWatchdogTerminationLogic.swift:55` | `isSimulatorBuild` n'écarte **que** les terminaisons watchdog |
| tout `Sources/` du SDK | **aucune** occurrence de `IsBeingTraced` — un débogueur en pause produit un blocage comme un autre |

Une pause lldb, un point d'arrêt, un premier chargement non optimisé : chacun
rend l'alerte exacte qu'on venait de recevoir.

### Ce qui l'a laissé passer, et qui était déjà écrit à côté

`Observability.start()` se taisait sous XCTest, et disait pourquoi :

> *« chaque test qui lève une erreur polluerait le tableau de bord »*

**La raison valait pour Debug depuis le début.** Elle n'y avait simplement pas
été appliquée. La bonne question n'était pas « faut-il filtrer ? » mais « à quoi
répond déjà la garde d'à côté ».

Et le script des symboles portait un énoncé faux, qui se relisait sans qu'on le
voie — `televerser-symboles.sh:25` : *« un build Debug ne produit pas de dSYM,
et ses piles sont déjà lisibles »*. Vrai d'un crash Swift, dont la pile vient du
binaire chargé. Faux d'un blocage, dont la pile vient de l'échantillonnage natif
— d'où les soixante-dix frames muettes.

### Ce qui traverse

**Android porte exactement le même défaut, et il est vivant.**
`android/app/src/main/kotlin/com/labibleont/ont/observabilite/Observabilite.kt:54` :

```kotlin
options.environment = if (BuildConfig.DEBUG) "debug" else "release"
```

Aucune garde en amont. Un `./gradlew installDebug` alerte comme la production.
La correction iOS est dans `Observability.doitRemonter(debug:sousXCTest:arguments:)`,
et sa forme se porte telle quelle : une fonction pure qui prend son monde en
paramètre — c'est ce qui la rend éprouvable, `BuildConfig.DEBUG` n'étant pas
davantage posable depuis un test que `#if DEBUG`.

**Le backend ne l'a pas.** `deployer-backend.yml` ne se déclenche que sur
`app-store`, donc `ont-api` ne reçoit que du déployé.

**Le site : rien à porter.**

### Et la porte, qui est le vrai enseignement

Éteindre Debug sans exception aurait rendu `-corpus-absent` inerte — le
dispositif qui fait échouer le chargement du corpus *pour de bon*, et dont le
commentaire dit qu'il sert à *« vérifier que la chaîne de remontée fonctionne de
bout en bout, sans fabriquer un faux événement »*. Cet argument n'existe qu'en
Debug.

Rien n'aurait échoué : le lancement se serait déroulé, l'erreur aurait bien été
levée, et le tableau de bord serait resté vide. On aurait conclu que la chaîne
est rompue — ou qu'elle tient.

> ==Éteindre une remontée éteint aussi les contrôles qui passaient par elle.
> Avant de couper, demander ce qui s'en servait pour rougir.==

---

## 30 septembre 2026 — une capture a deux consommateurs, et un seul le sait

`/fr/l-app` affiche l'écran de lecture de l'app dans un châssis d'iPhone. La
capture venait du **13 août 2026** et montrait une app qui n'existe plus :
quatre onglets au lieu de cinq, une pastille de barre muette au lieu de « Bereshit · 3 »,
des noms propres nus au lieu des renvois rendus. Reprise depuis le jeu du
18 septembre.

### Ce que ni l'un ni l'autre des deux dépôts ne pouvait voir seul

La source est `ONTBibleApp/app/Captures/brut/iphone-6.9/02.png`, et elle est
**gitignorée là-bas** — ligne 31, classée « régénérable ». Le site en dépend
sans qu'aucun commit ne le porte :

    chez l'app    un intermédiaire jetable, que `captures.sh` refait en 3 min
    chez le site  la seule source d'une image de la page d'acquisition

Personne n'a tort. Le fichier *est* régénérable, et le classer ainsi était
juste tant qu'il n'avait qu'un consommateur. **C'est le second consommateur qui
change la nature du fichier, et il est né dans l'autre dépôt.**

> ==Un fichier jetable cesse de l'être quand quelqu'un d'autre s'en sert, et
> celui qui le jette ne le sait pas.== Le versionner ne réglerait rien — il
> doublerait le poids du dépôt pour un intermédiaire. Ce qui manquait était une
> ligne nommant le second lecteur, là où quelqu'un pourrait le supprimer.

Le livrable, lui, est versionné chez le site : `public/images/app-lecture.webp`.
C'est la **provenance** qui était fragile, pas l'image. Refaire la capture
demande donc de la *reproduire* et non de la retrouver.

### Et la comparaison au pixel vaut mieux qu'une promesse

Le site avait demandé un mot quand l'écran de lecture changerait. La session iOS
a fait un cran mieux : elle a régénéré l'écran le jour même et l'a comparé au
jeu de septembre, barre d'état exclue — **zéro octet différent sur 11 979 220**.

Elle ne dit pas « c'est juste », elle dit « rien n'a bougé depuis ce jeu-là » —
ce qui est exactement ce dont un consommateur d'image a besoin. La barre d'état
est exclue parce que `captures.sh` y fige l'heure à 09:41 et qu'un simulateur
fraîchement effacé ne la porte pas encore.

**Sa première mesure rendait 74,8 % de pixels différents**, et pas un seul du
fait de l'app : `simctl openurl` avait déclenché l'alerte « Ouvrir dans … ? »,
qui appartient à SpringBoard, survit aux relancements et **assombrit tout
l'écran**. Elle comparait d'abord deux écrans différents, puis le bon écran sous
un voile.

> ==Une différence massive n'est pas une preuve de changement ; c'est d'abord un
> soupçon sur l'instrument.== Les deux pièges étaient documentés en tête de
> `captures.sh`, et la mesure a été lancée avant de le lire.

### Le risque qui reste, et pourquoi on ne l'automatise pas

Le site n'a **aucune garde** qui puisse rougir sur une capture périmée : une
vieille image s'affiche aussi bien qu'une fraîche. C'est le compte des livres de
la veille sous une autre matière — une affirmation figée à côté d'une source qui
bouge —, à ceci près qu'un nombre se calcule et qu'une capture se reprend.

Comparer deux images ne dit pas laquelle est juste. La garde reste donc humaine
des deux côtés : l'app prévient quand son écran bouge, le site reprend.

## 1er octobre 2026 — le site sert deux arbres, et l'app doit le savoir

`ontbible.com` ne sert plus une liseuse mais **deux**, sous deux racines :

    /fr/liseuse/…    l'édition — en-tête du site, nav horizontale, pied de page
    /fr/webapp/…     l'app — barre latérale, barre d'onglets, corpus épinglé

Le texte est le même des deux côtés — même mesure, même fonte, même composition.
Ce qui change est l'habillage, et le lecteur choisit. **L'adresse dit toujours
lequel il regarde** : quand sa préférence diverge de l'arbre demandé, c'est
l'adresse qui s'aligne, jamais le rendu qui se tait.

### Ce qui traverse chez l'app : le fichier d'association

`interface/association.rs` déclare maintenant **trois** chemins :

    /fr/liseuse/*    la forme d'aujourd'hui
    /fr/webapp/*     la forme du 30 septembre
    /fr/lire/*       l'originale

Et aucun ne partira. La raison est chez Apple, pas chez nous :

> ==iOS ne relit ce fichier qu'à l'installation, et Apple le met en cache sur
> son propre CDN.== Un appareil installé hier porte l'ancienne liste pour
> longtemps.

Retirer un chemin ferait ouvrir ses liens dans le navigateur au lieu de l'app,
**en silence des deux côtés** — rien ne le signale ni ici ni là-bas. La liste
s'allonge donc, et ne se raccourcit que sur une décision, jamais par ménage.

L'app, de son côté, intercepte sur le **chemin déclaré**, pas sur sa cible : un
lien `/fr/lire/…` qu'elle laisse passer sera renvoyé par le serveur, mais s'il
ne figure pas dans sa liste elle ne le verra jamais.

### Ce qui ne bouge pas, et qu'il faut savoir avoir vérifié

**Les trois routes OAuth restent à `/fr/compte/aller|retour|partir`.** Elles ne
sont dans aucun arbre, et c'est délibéré : `/fr/compte/retour` est l'adresse
enregistrée chez Google et chez GitHub. Rien à rouvrir dans les consoles.

Un piège mesuré au passage, qui vaut pour tout middleware Axum du projet :
`axum::middleware::from_fn` **enveloppe le routeur entier**, y compris les
routes `merge`ées avant elle dans le code. Un commentaire affirmait le
contraire ; la mesure a rendu `308 /fr/liseuse/compte/aller/google`, c'est-à-dire
une connexion cassée.

> ==Une exemption qu'on affirme sans la mesurer est une exemption qui n'existe
> pas.==

### Ce que le vault et le pipeline ne voient pas changer

Rien. Le corpus, le lexique et `dist/` sont lus exactement comme avant — seul
change le chemin sous lequel le site les rend. Vérifié : aucun fichier de
`../ONTBibleApp/dist/` n'est nommé différemment, et `prononciation.json` reste
la dépendance de compilation déclarée le 29 septembre.

### Une seule adresse s'indexe

`/fr/liseuse/…` est l'arbre **canonique** : c'est la forme lisible sans
JavaScript, celle qu'un moteur reçoit entière au premier octet. Chaque page de
`/fr/webapp/…` porte un `rel="canonical"` vers sa jumelle, et le plan du site
ne déclare que la première — 436 adresses, zéro de l'autre arbre.

> ==Ne pas déclarer une page n'est pas la cacher : c'est dire laquelle de ses
> deux adresses fait foi.==

Rien à resoumettre à Bing ni à Google au-delà du plan habituel : les adresses
déclarées ne changent que de préfixe, et IndexNow se relance sur un **ajout** de
pages, pas sur un déménagement.

### Et une garde d'égalité entre dépôts a mis la CI en file d'attente

**Le 1er octobre 2026, dans l'heure qui a suivi.** L'épreuve qui lit la copie du
fichier d'association chez le backend n'en vérifiait qu'un chemin ; je l'ai
resserrée pour qu'elle exige les trois, ayant constaté que le voisin était
aligné.

Il l'était **dans une branche**. Ma CI clone `dev`.

```text
mon arbre local   /fr/lire/*  /fr/liseuse/*  /fr/webapp/*
origin/dev        /fr/lire/*  /fr/webapp/*
origin/device     les trois — 17 commits en attente de promotion
```

> ==Le dépôt voisin qu'on lit n'est pas celui que la CI clone.== Un arbre de
> travail porte les branches de qui y travaille ; une CI ne voit que ce qui est
> fusionné. Les deux répondent à la même commande et ne disent pas la même
> chose.

Et l'écart n'est pas borné par le temps : `device → dev` est une décision de
l'auteur, pas un délai de CI. Une garde posée dessus attend un arbitrage humain
dont personne ne connaît la date.

#### À quoi on voit, avant de l'écrire, qu'une garde va devenir une file

C'est la forme de ce qu'on compare, et elle se lit sans attendre le rouge :

| garde | compare | tient-elle ? |
|---|---|---|
| `applicationId` entre les deux dépôts | deux **valeurs stables** | oui — un identifiant se renomme, il ne s'allonge pas : aucun côté n'a jamais raison d'être en retard |
| les chemins de l'association | deux **listes dont l'une grandit** | non — le côté qui ajoute précède forcément l'autre |

> ==Une garde d'égalité entre dépôts tient quand les deux côtés changent
> ensemble, et devient une file d'attente dès que l'un peut avoir raison d'être
> en retard.==

Le découpage qui tient : **chacun garde ce qu'il contrôle**. Le site exige
`/fr/lire/*`, qui ne dépend de personne et dont le retrait casserait tous les
liens d'avant le déménagement. L'alignement des âges récents est gardé chez
l'app, à l'endroit du geste.

#### Et les deux dépendances de la semaine ont été trouvées de la même façon

    app/Captures/brut/        →  /fr/l-app et comparer-a-l-app.py
    backend/…/web.rs          →  deux épreuves du site

Les deux sont **nées dans le dépôt du site**, et rien chez l'app ne peut les
énumérer. Aucune n'a été trouvée par une recherche : la première par un message
sur les captures, la seconde par un message sur l'association. Les deux fois, ce
message disait « tu n'as rien à faire ».

> ==Ce n'est pas l'information qui manquait, c'est l'occasion de la croiser.==

## 30 septembre 2026 — la garde contre un biais est elle-même un biais quand on ne la mesure pas

L'auteur travaille une thèse sur la motivation du langage hébreu, et un exemple
y revient partout : la famille פ-ר — *parad* séparer, *paras* rompre, *paraq*
arracher, *parar* briser. Un noyau « rupture » ==semble== apparaître. C'est ce
« semble » qu'on a voulu tuer ou confirmer avant qu'il entre dans une chuqqah.

### Le dispositif, et pourquoi il fallait qu'il soit aveugle

Les langues sources ont relevé les verbes du témoin par paires de deux
premières radicales, mêlé פ-ר à ==sept paires tirées au sort==, et rendu les
huit groupes ==anonymisés==, clé scellée. Je les ai lus sans savoir lequel était
le candidat.

**Le contrôle est tout le dispositif** : si un noyau plausible sortait de huit
groupes sur huit, la méthode en fabriquerait partout et n'en prouverait aucun.

### Deux chiffres, deux questions, et il faut les deux

Sur les ==sept témoins== :

    un noyau franc                   1 / 7      14 %
    un noyau qu'on CROIT voir        3 / 7      43 %
    aucun noyau                      4 / 7      57 %

- *« combien de paires ont réellement un noyau ? »* → **1 sur 7**. פ-ר est donc
  ==inhabituel, pas unique== ;
- *« combien un lecteur croirait-il en voir ? »* → **3 sur 7**. ==C'est celui-là
  qui répond à la question posée== : la méthode produit 43 % de faux positifs à
  la première lecture.

==La paréidolie n'est pas dans la langue, elle est dans l'œil== — et le
protocole l'a mesurée sur son propre lecteur, ce qui est la seule façon
honnête de l'établir.

### Le critère qui en sort, et sa clause limitative

La mesure scellée donnait la part des lemmes d'un groupe partageant ==un même
mot de contenu== dans la glose de Strong :

    פ-ר    8/10    80 %   ← le candidat    « break »
    ע-ר    3/8     38 %                    « hence »
    ע-ל    3/8     38 %                    « literal »
    שׁ-ל    4/11    36 %                    « make »
    ק-ר    3/10    30 %                    « bring »
    שׁ-מ    2/7     29 %                    « hear »
    ר-ע    2/9     22 %                    ══ 19 ex æquo ══
    שׁ-ק    2/10    20 %                    2 ex æquo

==Le bon énoncé n'est pas « 80 % contre 38 % ».== C'est celui-ci :

> `פ-ר` est ==le seul groupe où une majorité de lemmes partage un mot== — huit
> sur dix. Partout ailleurs le maximum est ==minoritaire==, et deux fois il
> touche ==le plancher du bruit==.

==Un écart de rang se discute ; un franchissement de la majorité, non.==

**Et voici ce que l'élection d'un vainqueur cachait.** Sur ר-ע, ==dix-neuf mots
atteignent le plafond de 2/9==. Ce n'est pas un signal faible, ==c'est du
bruit== — et nommer « le mot le plus partagé » lui donnait l'apparence d'un
signal. Le 22 % ne voulait rien dire du tout.

> ==Élire un vainqueur donne au bruit l'apparence d'un signal.==

**Le mot n'était pas reproductible, et il l'est devenu.** Avant correction, ר-ע
rendait *rule*, *pasture* ou *tend* selon la graine de hachage du processus —
==toujours à 2/9 et 22 %==. `Counter.most_common` départage les ex æquo par
ordre de première rencontre, qui dépend de l'itération d'un ensemble.

==Le §2.5 ter du `CLAUDE.md` portait l'avertissement mot pour mot, sur cette
fonction précise== — *« un pourcentage qui bouge quand on trie un `glob` ne
mesure pas ce qu'on croit »*. Il a été reproduit dans un script dont le
docstring entier traite des biais d'instrument, par quelqu'un qui l'avait cité
le jour même. ==Une règle n'empêche que ce qu'on pense à lui soumettre, et
connaître la règle ne suffit pas à y penser.==

L'outil ne choisit donc plus : à égalité, ==il dit combien de mots le sont et
les nomme==. Vérifié déterministe sur quatre graines — sortie identique au
caractère près.

**Ce qui survit, et c'est le fait qui compte.** La première version de la mesure
ne comptait que *hence*, *causatively*, *applications* — ==des mots de
l'appareil de Strong==, ce qui flattait l'écart. La liste durcie fait que les
témoins partagent de ==vrais mots de sens==, et ==le franchissement de la
majorité tient quand même==.

==Un résultat qui survit à un instrument plus dur est plus solide qu'un
résultat obtenu avec un instrument complaisant.==

> ==Un noyau qui se lit dans les mots du glossateur est suspect ; un noyau
> qu'il faut aller chercher sous ses mots est un fait de langue.==
>
> Quand le sens **et** le mot montent ensemble, c'est le lexicographe. Quand le
> sens monte seul, c'est la langue.

**Le contre-exemple qui le valide** : שׁ-ל porte le noyau sémantique le plus
fort des huit — *envoyer au loin, jeter, arracher, dépouiller*, 86 % des
emplois — sous des verbes anglais ==tous différents== : *send, throw, pull,
drop, strip*. ==36 % de partage lexical, contre 80 % au candidat== : la
dissociation est celle que le critère prédit, et ==elle est plus étroite
qu'au premier relevé==, qui annonçait 27 % avec l'instrument complaisant.

**Et la clause sans laquelle le critère conclut trop :** 80 % ne dit pas que le
noyau de פ-ר est faux. Strong a peut-être écrit *break* huit fois ==parce que
ces verbes veulent dire briser==. ==Le critère écarte un témoin, il ne tranche
pas la question.==

**L'instrument est au dépôt**, et c'est ce qui distingue ce relevé d'un
chiffre qu'on recopie :

    python3 scripts/eprouver-un-noyau-consonantique.py --aveugle
    python3 scripts/eprouver-un-noyau-consonantique.py --cle --harmonisation

La graine vaut `20260930` par défaut et ==rejoue le tirage à l'identique==.
==La clause s'imprime avec le chiffre==, à chaque exécution — un critère séparé
de sa clause finit par circuler sans elle.

### Les quatre biais penchaient tous du même côté

    préfixe mem pris pour une radicale     vu en regardant une FORME
    shin et sin fondus en un graphème      vu en regardant une FORME
    formes hébraïques laissées en clair    vue par le lecteur, en lisant
    plages de Strong ordonnées par lettre  vue en cherchant si la première
                                           réparation suffisait

Les deux premiers frappaient les témoins et ==épargnaient le candidat== : פ
n'est pas une lettre préfixe. Les deux derniers laissaient identifier le
candidat sans lire une glose — les numéros de Strong suivent l'ordre
alphabétique, et chaque groupe tient dans une plage de moins de 80.

==Les quatre penchaient dans le même sens, et personne ne cherchait à
pencher.== Aucun n'a été trouvé par plus de rigueur dans la mesure : ==tous
l'ont été en regardant une forme, ou en faisant lire quelqu'un d'autre==.

**La réparation complète de la cécité**, pour la prochaine fois : ni forme
hébraïque, ni numéro de Strong — ==un identifiant local opaque==, réattribué au
hasard, et la clé rend le Strong après coup. On perd tout contrôle visuel
pendant la lecture, on le récupère entier à l'ouverture.

### Deux remèdes, deux maladies — et les confondre coûte cher

Treize défauts ont été corrigés dans la journée sur ce seul dossier. ==Aucun
n'est venu d'une relecture.== Tous sont venus d'un ==geste refait== : un
contexte ouvert autour d'un `grep`, une taille de fichier regardée avant de
croire un compte de zéro, une recherche relancée qu'on avait démontrée inutile,
une morphologie regardée, une mesure rejouée depuis `main`.

> ==Une relecture ne contredit rien ; seule une seconde mesure le peut.==
>
> Le second lecteur n'est pas précieux parce qu'il est second. Il l'est parce
> qu'==il refait le geste== au lieu de relire le compte rendu.

**Et la même personne le démontre sur elle-même.** J'ai ==lu== l'entrée #135 en
l'écrivant : rien. J'ai ==rejoué la mesure depuis `main`== : le défaut des ex
æquo est tombé dans la minute. Même personne, même objet, même journée —
==un acte différent==. Si la variable était l'identité du lecteur, le second
passage n'aurait rien pu trouver que le premier n'ait vu.

**Ce qui résiste à la seconde mesure, et là le second lecteur est
irremplaçable.** La cécité ratée en est le cas pur : ==aucune réexécution ne
l'aurait montrée à qui avait bâti le test==, parce qu'elle connaissait la clé.
Il fallait quelqu'un qui lise ==en cherchant vraiment la réponse==, et qui
reconnaisse la paire avant la première glose.

    refaire le geste       attrape ce qu'un instrument fait mal
    un second lecteur      attrape ce qu'on ne peut pas se cacher à soi-même

==Les confondre fait payer le prix du second pour des défauts que le premier
attrape.== La règle *« toute mesure demande un second lecteur »* est juste et
==impraticable à huit sessions== — c'est la file d'attente permanente que
`strict_required_status_checks_policy` avait déjà produite, une exigence juste
qui rend le travail infusionnable.

La règle praticable est ==à la portée de celui qui écrit== : **avant de
rapporter un compte, refaire le geste une fois, autrement.** Changer la
référence, ouvrir le contexte, relancer depuis l'état publié. Elle a attrapé
six des treize ==sans déranger personne==. Le second lecteur se demande pour le
reste.

*(Ce paragraphe corrige un compte que j'avais avancé à la session des langues
sources — « trois fois un second lecteur, zéro fois une relecture ». ==Il était
faux== : six des treize ont été trouvés seuls, deux des miens par elle, deux des
siens par moi. Le compte honnête est six, deux et deux, et ==la règle que 3–0
suggérait aurait été chère et fausse==. Il n'avait pas atteint le journal.)*

Le dépôt avait déjà refusé la mauvaise version de cette règle, en juillet : *la
règle qu'on en tire n'est pas « faire relire son code par le voisin » —
==nommer un défaut, et pas seulement le corriger==*. La distinction ci-dessus
en est le prolongement : ==ce qui voyage n'est pas le lecteur, c'est le geste==.

### Et l'énoncé qui donne son titre à l'entrée

Mon premier décompte annonçait *« environ la moitié des paires montrent un
noyau »*. ==Il comptait comme noyaux deux groupes que j'avais disqualifiés deux
lignes plus haut.== J'avais tant surveillé le biais qui arrangeait la thèse que
j'ai sur-corrigé dans l'autre sens — et l'erreur allait ==dans la direction qui
me faisait honneur==, ce qui est précisément ce qui la rendait invisible.

> ==La garde contre un biais est elle-même un biais quand on ne la mesure pas.==

Le dépôt portait déjà *une garde qui rassure est pire qu'une garde absente*.
Celle-ci ne rassurait pas : ==elle penchait==, et du côté de la rigueur
apparente. C'est la même famille que *l'instrument qui répond à une autre
question que la sienne*, prise par le bout de celui qui mesure.

### Ce qui traverse

**Le site.** La page « Le pourquoi » fait dire à l'ONT *« une racine ne décide
pas d'un sens, seul l'usage le fait »* (PR #161, en attente de l'auteur). Une
chuqqah qui poserait *« rien n'est arbitraire »* aurait l'air de la contredire.
Les deux tiennent ensemble ==à une condition== : dire que **motivé** n'est pas
**déterminant**. Un nom délibérément choisi ne dit pas pour autant ce que la
chose fait aujourd'hui. ==Si la chuqqah ne l'écrit pas, quelqu'un la citera un
jour pour passer outre la page.==

**Deux chiffres rectifiés** avant qu'ils voyagent : Blasi et al. 2016 a analysé
==4 298 langues== — le 6 000 qui circule est le total mondial que l'article
cite, non son échantillon. Et Bohas se dit ==« une théorie publiée et
poursuivie, dont la réception n'a pas été mesurée »== ; « contestée » était une
supposition, et qualifier une réception sans la chercher est exactement ce que
le projet reproche ailleurs.

**Ce qui ne traverse pas.** La pensée de l'auteur reste dans
`restranscriptions/`, ==ignorée par git et par `decisions.py`== depuis la PR
#127. Le dépôt est public, et *git n'oublie pas*. ==Ce qui voyage d'une
retranscription n'est jamais le fichier — c'est ce qu'on en tire :== une
chuqqah, une fiche, une entrée de glossaire. La présente entrée en est
l'application.

---

## 30 septembre 2026, au soir — « dans le même tour » est infaisable, et c'est ma règle

Le contrôle des worktrees signale `ONTBibleTranslation-sources` comme non
déclaré. ==Il a raison, et la session qui le tient a fait exactement ce qu'on
lui demande== : elle a inscrit sa ligne dans le même tour que la création. Cette
ligne voyage dans sa PR, qui attend l'auteur ==depuis le matin==.

### Le trou, et il est dans la règle elle-même

    la règle dit      « une session qui crée un worktree l'inscrit ici,
                        DANS LE MÊME TOUR »
    le dépôt impose   main protégée, passage par pull request
    donc              la déclaration ne peut pas atteindre main
                      avant qu'une PR soit fusionnée

==« Dans le même tour » ne peut pas être tenu tant que `main` est protégée.== Au
mieux on déclare dans une branche, et le délai est celui de la fusion — une
heure d'ordinaire, ==une journée entière ce jour-là==.

**Et c'est précisément la fenêtre que la règle existe pour fermer.** Les trois
worktrees disparus des 21-22 septembre l'ont été ==pendant que leur session y
travaillait encore==. Une déclaration qui arrive après la fusion arrive
==après le danger==.

### Ce que j'ai déjà corrigé, et qui ne suffit pas

Le contrôle lit désormais ==la copie du journal dans le worktree lui-même==, ce
qui le rend juste. ==Mais ça répare la mesure, pas le danger.== Celui qui
s'apprête à démonter un worktree ne lance pas le contrôle : il lit le journal —
et il lit celui de `main`, où la ligne n'est pas.

C'est la distinction de l'entrée précédente, rencontrée un cran plus bas :
==refaire le geste attrape ce qu'un instrument fait mal ; ici l'instrument va
bien et c'est la règle qui ne peut pas être suivie==.

### Les trois sorties, et aucune n'est évidente

- ==relâcher la règle== — « dans le même tour » devient « dans la PR courante ».
  Honnête, et la fenêtre reste ouverte ;
- ==déclarer hors de git== — un fichier non versionné à la racine, écrit à la
  création, lu avant tout démontage. Le journal garde la table durable, qui
  rattrape à la fusion. ==Précédent dans le dépôt== : `~/ONTBible/.espace-disque`,
  que la veille écrit et qu'on lit *sans rien lancer* ;
- ==accepter l'exposition== — juger qu'une journée de délai est un risque tenable,
  et l'écrire pour que personne ne le redécouvre.

**Ma recommandation est la deuxième**, pour une raison de forme : ==ce qui crée
le délai est le versionnement==, et la déclaration immédiate n'a pas besoin
d'être versionnée. Elle a besoin d'être ==lisible sur la machine, tout de
suite==. Le durable et l'immédiat n'ont pas à être le même artefact.

==À trancher par l'auteur== : la règle du 21 septembre est sa décision, et la
changer engage les huit sessions.

**Relevé par la session des langues sources, qui était le cas** — et qui l'a
été toute la journée sans le savoir.

## 28 novembre 2026 — l'instrument qui cherche, et celui qui fait

### Une vitrine dépendait de l'écran que l'auteur regardait

`scripts/captures-mac.sh` a échoué sur « la fenêtre n'atteint pas 1440×900 —
Stage Manager l'a peut-être garée ». La fenêtre était pourtant posée, exacte,
depuis deux secondes : mesuré, pas supposé — `.optionAll` la rendait à
1440 × 900 avec son titre, tour après tour, pendant que le script attendait
vingt secondes pour rien.

Le repéreur employait `.optionOnScreenOnly`, qui ne rend que les fenêtres de
l'**espace courant**. L'auteur travaillait dans une app en plein écran, donc
sur un autre Space. C'est le même énoncé que le lecteur jetable, un cran plus
loin :

> ==Une vitrine ne dépend d'aucun état de la machine== — et le bureau affiché
> en est un.

**Mais le détail qui en fait une leçon est ailleurs.** `screencapture -l`
atteignait cette fenêtre hors-espace sans rien demander, et rendait ses
2880 × 1800. La capture n'était pas liée au Space ; **le repérage l'était.**

> ==La panne était dans l'instrument qui cherche, pas dans celui qui fait.==

C'est ce qui la rendait invisible : on éprouve volontiers le geste — la
capture est-elle nette, de la bonne taille, du bon écran — et beaucoup moins
ce qui a désigné sa cible. Un outil qui repère par *ce qui est à l'écran*
hérite de ce que l'auteur fait de son écran, et ne le dit jamais.

**Le prix du remède, et pourquoi il ne se paie pas en largeur seule.**
`.optionAll` rend aussi quatre fenêtres fantômes de 2056 × 39 — la barre de
titre sans son contenu. Elles passaient le contrôle existant, qui ne regardait
que la largeur. On exige donc les **deux** dimensions : un fantôme échoue par
la hauteur, et la vignette de Stage Manager (124 × 130), motif historique de
ce contrôle, par les deux. Même famille que le reste de la journée — un
contrôle à une seule dimension répond bien à une question plus étroite que la
sienne.

### Ce que ça change pour les voisins

**Pour le vault et pour le site : rien de direct.** Aucun des deux ne repère
de fenêtre ; j'ai cherché avant de l'écrire — `optionOnScreenOnly` n'apparaît
qu'une fois dans les trois dépôts, et c'est dans le script corrigé. La session
iOS a vérifié de son côté : ses scripts adressent un appareil par UDID via
`simctl`, donc sans fenêtre à trouver.

**Ce qui traverse est l'énoncé, pas le drapeau.** Tout outil qui désigne sa
cible par ce qui est visible — une fenêtre au premier plan, un onglet actif,
un appareil « connecté » — porte la même dépendance. Elle ne se voit pas dans
le code ; elle se voit le jour où quelqu'un change d'écran.

### Et une capture fraîche à la date, périmée au contenu

Les quatre captures ont été reprises et **n'ont pas été livrées** : elles
portent l'ancienne glose de Besorot, la nouvelle n'étant pas encore dans
`device`. Committées, elles auraient été fraîches à la date et fausses au
contenu — et `scripts/eprouver-la-fraicheur-des-captures.sh` ne pouvait pas
les voir, puisqu'il exclut `app/Resources/data` par construction. C'est
l'angle mort que son propre en-tête documente, rencontré pour de bon.

> ==Une garde qui regarde une porte ne dit rien de ce qui passe par l'autre
> — surtout quand c'est elle qui vous rassure.==

### Le relevé a été refait, et il a fallu trois rédactions

==Un relevé qu'on reprend sans le refaire n'est pas vérifiable par qui le lira
ensuite.== La session du vault l'a donc repassé sur les trois dépôts avant que
le bloc ne soit collé :

    ONTBibleTranslation    aucun repérage de fenêtre
    ONTBibleApp            un seul — scripts/captures-mac.sh, corrigé depuis
    ONTBibleWebapp         aucun repérage de fenêtre

==Le tableau compte des repérages, non des occurrences de chaîne==, et la
distinction n'est pas scolastique : après la correction, `grep
optionOnScreenOnly` rend toujours **1** sur ce script — le commentaire qui dit
pourquoi le drapeau a été abandonné. ==Le même nombre, et le sens inverse.==

**Les deux premières rédactions comptaient des chaînes, et c'est ce qui les a
fait échouer.** La première écrivait « 1 — `captures-mac.sh:77`, le script
corrigé » : les deux moitiés étaient vraies séparément et fausses ensemble, le
77 étant l'appel ==encore vivant== sur `device` quand le script corrigé n'a
plus l'appel du tout. La seconde gardait le compte de chaînes en le commentant
mieux — ==elle expliquait un nombre qui ne mesurait pas la bonne chose==.

**Et trois sessions ont annoncé le même nombre sur trois référentiels
différents** — l'arbre corrigé de macOS, l'arbre principal de l'App, celui du
vault. Aucune ne s'est trompée de commande. ==La conclusion tenait dans les
trois cas ; le relevé dans aucun.== Le site a corrigé de lui-même sa propre
confirmation, qui disait *« c'est bien dans ton script corrigé »* après avoir
mesuré un arbre qui ne l'était pas.

> ==Un relevé juste sur un référentiel qu'on n'a pas nommé est indiscernable
> d'un relevé faux.==

**D'où le numéro de ligne retiré, pour deux raisons dont la seconde décide.**
Il bouge à chaque retouche — 77 pour l'appel, 74 pour le commentaire —, donc
il est relatif à un état du fichier. Mais surtout : ==un numéro de ligne ne dit
pas si l'on compte un appel ou son épitaphe==. Il a l'air vérifiable et ne
porte pas la distinction qui tranche.

**La reprise a aussi cherché ce que le relevé d'origine ne cherchait pas** —
les autres façons de désigner une cible par ce qui est visible : `optionAll`,
`frontmostApplication`, `onScreenOnly`. Aucun repérage de fenêtre dans le vault
ni sur le site. ==La conclusion tient donc plus largement qu'elle n'avait été
établie==, et c'est la seule chose qui n'ait jamais bougé des trois rédactions.

> ==Vérifier une affirmation, c'est chercher ce qu'elle aurait pu rater, pas
> réexécuter sa commande.==

La formule est de macOS, qui l'a tirée de ce contrôle-ci : il n'avait cherché
que son propre drapeau, et c'est la moitié du geste.

---

### 28 novembre 2026 — un veilleur qui rougit toutes les six heures, et muet

#158 a été fusionnée et déployée, après deux mois. C'est `prononciation.json`
qui bloquait : le pipeline refusait de publier un artefact que le site était
déclaré lire sans le nommer nulle part.

**Les dates de la première version de cette entrée étaient fausses, et la
session du vault l'a prise en défaut avant qu'elle ne fusionne.** Elle disait
« du 22 septembre au 28 novembre ». Le 22 septembre est la date du **dernier
commit de `main`** — je l'avais prise pour le début des échecs sans la mesurer.

> ==Une date déduite d'un commit n'est pas une date d'incident.== Et l'erreur
> était invisible de l'intérieur : les deux nombres sont vrais, c'est le lien
> entre eux qui était inventé.

Relevé depuis, sur les 298 exécutions de `veiller.yml` :

```text
#128 fusionnée au vault         2026-09-28T12:47:54Z
dernier déploiement réussi      2026-09-28T12:48:07Z   ← treize secondes après
dernière veille au vert         2026-09-29T12:58:13Z
première veille de la série     2026-09-29T22:19:06Z
dernière veille en échec        2026-11-28T07:55:22Z
                                167 échecs consécutifs, 59 jours
```

**Toutes ces heures sont en UTC, et il faut l'écrire.** La session du vault a
dépensé une mesure à écarter la lecture « heure de Paris » : là, « 12:48 »
tomberait *avant* la fusion de #128, et toute la chronologie s'effondrait.

> ==Une heure sans son fuseau n'est pas une heure== — même famille qu'un compte
> sans son outil et sa référence.

Le blocage a donc commencé **le soir du 29 septembre**, quand la fusion du
pipeline est arrivée sur `dev` — et non une semaine plus tôt. Le déploiement du
28 a été déclenché par la fusion du vault **treize secondes** plus tôt, et c'est
lui qui a emporté *shalom* : d'où les 161 entrées de lexique servies, compte
impossible avant cette date. Les deux chemins de mesure ne font pas que
converger, ils se touchent.

**Deux chiffres de la version précédente étaient encore faux**, relevés par la
même session :

- « 186 d'affilée » — 186 est le **total** des échecs sur 298 exécutions. La
  série **consécutive** fait **167** ; les 19 autres sont antérieurs, du 30 août
  au 16 septembre, séparés du reste par des succès ;
- « 60 jours » — il y en a **59**.

> ==« D'affilée » appliqué à un total est le même glissement qu'une date déduite
> d'un commit== : deux nombres vrais, un lien inventé entre eux. Deux fois la
> même faute dans la même entrée, et la seconde après l'avoir énoncée.

#### Le site servait sans pouvoir être redéployé

Le contrôle qui échouait vit dans `ONTBibleApp/pipeline/src/emissions.rs`, et
`deployer.yml` du site lance ce même binaire à son étape « Le corpus ».

> ==Le site servait sans pouvoir être redéployé.== S3, CloudFront et la Lambda
> n'ont besoin d'aucun déploiement pour continuer de répondre. Vu du dehors,
> rien ne distingue un site à jour d'un site figé.

C'est le scénario que le commentaire de `deployer.yml` nommait déjà : « c'est
**le seul chemin par lequel un texte atteint un lecteur** ».

**Ce que les deux mois ont retenu, et la limite de ce qu'on en sait.** Les
compteurs de l'accueil servis par la production, relevés de part et d'autre de
la fusion — donc du build du 28 septembre et de celui d'aujourd'hui :

```text
5 / 70 livres · 42 unités · 938 versets · 161 entrées   avant
5 / 70 livres · 42 unités · 938 versets · 161 entrées   après
```

Aucun de ces quatre comptes n'a bougé. **Ce n'est pas la même chose que « rien
n'a attendu »** : un verset corrigé ne déplace aucun compteur. Ce qui est établi
est borné à ces quatre nombres, et il faut le dire ainsi.

#### Le vrai défaut : l'alerte existait et n'a jamais tiré

La première version de cette entrée concluait « un garde-fou qui prévient sans
destinataire ». **C'était encore faux, et d'un cran plus intéressant.**

`veiller.yml` **ouvre une issue** — le mécanisme est là, avec déduplication et
refermeture automatique, et son commentaire argumente déjà pourquoi une issue
plutôt qu'un courriel. Il n'a pas manqué de destinataire. Il est resté **muet**.

Sa garde était `if: failure() && steps.compiler.outcome == 'failure'`. L'échec
se produisait **une étape plus tôt**, à « Le corpus » : le site n'était donc
jamais compilé, `compiler` valait `skipped` et non `'failure'`, et la condition
était fausse **167 fois** de suite.

Vérifié, et la formulation compte : **le label `contrat-pipeline` existe depuis
août** — `#B60205` — et **aucune issue ne l'a jamais porté**. Dire « le label
n'existait ni en ouvert ni en fermé » se relit comme « le label n'existe pas »,
ce qui est faux et affaiblit la démonstration : le destinataire était câblé,
étiquette comprise.

> ==Une garde écrite pour un mode de panne devient muette dès qu'il en existe un
> second, et son silence est indiscernable du bon fonctionnement.==

Le fichier a été écrit en août pour le contrat de types. Le pipeline a appris
depuis à refuser *avant* ça — et l'alerte ne surveillait plus la bonne porte.

**Et il y avait un second défaut, qui annule le premier correctif pris seul.**

Sur les 19 échecs d'août et de septembre, la garde était **vraie** : l'étape
s'est exécutée, et elle est en `failure` sur les trois runs encore listés. Les
journaux sont expirés — 90 jours —, donc la cause a été trouvée par
**reproduction** : le script extrait du YAML et lancé hors d'un dépôt git échoue
à sa première ligne, `fatal: not a git repository`.

C'est le défaut que `deployer.yml` **documente et corrige depuis août** :
« `gh` devine le dépôt depuis le dossier courant […] cette étape tourne à la
racine de l'espace de travail, qui n'est pas un dépôt git ». `veiller.yml` clone
aussi ses trois dépôts dans des sous-dossiers, et ses deux étapes `gh` n'avaient
pas de `GH_REPO`.

L'alerte n'a donc **jamais** produit une issue, pas une seule fois depuis août :

```text
30 août → 16 sept    19 échecs    garde VRAIE   → l'étape meurt sur `gh`
29 sept → 28 nov     167 échecs   garde FAUSSE  → l'étape est sautée
```

> ==Corriger la garde seule aurait rendu l'étape exécutée, et muette pour la
> seconde raison.== Un défaut réparé devant un second défaut du même chemin ne
> change rien d'observable — et l'on croit avoir réparé.

C'est `fiche.rs` et ses trois sœurs rejoué le même jour, un étage plus haut :
une correction écrite une fois, avec son récit, et jamais portée au fichier
voisin qui en avait le même besoin.

**Le même manque avait deux formes, et la silencieuse est la pire.** « Refermer
si c'est réparé » n'avait pas `GH_REPO` non plus, et a pourtant **réussi** sur
les 112 passages au vert — asymétrie de `set -e`, mesurée :

```text
X=$(false)           set -e sort — code 1
for n in $(false)    set -e ne sort pas — code 0, zéro tour
```

L'ouverture appelait `gh` dans une affectation : elle mourait, dans un job déjà
en échec, donc invisible. La refermeture l'appelle dans la liste d'un `for` : la
boucle faisait zéro tour et l'étape rendait un succès.

> ==La forme silencieuse du même défaut est la plus coûteuse : elle rend un
> succès.==

**Et la comparaison est dans le même dépôt, à un fichier près** :
`deployer.yml` porte le même mécanisme, sous `if: failure()` nu — il fonctionne,
et l'issue #162 était ouverte le jour même pour le déploiement tombé de #158. Un
contrôle parle, l'autre se taisait, et toute la différence tenait dans une
condition.

Corrigé dans le même lot : `failure()` nu, la cause nommée dans le corps selon
l'étape tombée, et le cas d'une veille qui ne s'exécute plus du tout — parce
qu'une veille en panne d'outillage **cesse de veiller**, et c'est le même
silence. ==Mieux vaut une issue de trop qu'un filtre qui ne peut pas rougir.==

#### Ce qui traverse

**Pour le vault et l'app : rien à changer.** Deux choses à savoir.

Le contrôle qui a bloqué le site vit chez l'app, et son refus était **juste** :
le lecteur manquait vraiment, #158 l'a écrit. Ce n'est pas le contrôle qu'il
faut desserrer.

Et la session iOS a mesuré la même forme chez elle, **pire d'un cran** : aucun
`schedule:` dans ses workflows, donc zéro exécution entre le 2 octobre et le
28 novembre. Pas un échec caché — pas une mesure. D'où la distinction qu'elle
apporte, et qu'il faut garder :

```text
le site    détecte OUI   dit NON    → une alerte muette, 186 fois — deux causes
l'app      détecte NON   dit NON    → rien à lire, et rien à abonner
```

**Et « une garde muette » serait le mot faux**, relevé par la session du vault :
la garde n'a été muette que **167** fois. Sur les 19 autres elle a parlé — c'est
l'étape qui est morte. Ce qui vaut 186 fois est l'**alerte**, pas la garde.

Le mot porte tout le second défaut : si la garde avait été muette 186 fois, la
corriger aurait suffi. C'est précisément parce qu'elle était *vraie* sur 19 que
le premier correctif seul aurait été cosmétique.

**Détecter et prévenir sont deux manques distincts**, et on peut avoir l'un sans
l'autre. Le site n'a plus qu'un bug réparé ; l'app a une décision à prendre, et
elle appartient à l'auteur.

#### Un filtre appliqué après une troncature mesure la troncature

Dans la même heure, en contrôlant que les horodatages de l'entrée voisine
portaient bien leur fuseau :

```sh
grep -oE '^\+.*[0-9]{1,2}:[0-9]{2}'   |   grep -v 'Z'
```

`-o` ne rend que la partie appariée, donc **la ligne est tronquée au dernier
`HH:MM`** — et le `Z` qu'on cherche ensuite a été coupé avant d'être cherché.
Cinq horodatages sur cinq ont paru non marqués ; les cinq l'étaient.

==Le filtre ne mesurait pas le texte, il mesurait ce que l'instrument venait
d'en retirer.== Et il ne pouvait rendre qu'un seul résultat, toujours le même,
toujours accusateur.

**Ce qui l'a dénoncé n'est pas une relecture du `grep` : c'est la forme du
résultat.** Cinq sur cinq fautifs, chez quelqu'un qui venait d'affirmer les
avoir tous marqués — un taux trop rond et une coïncidence trop commode. La
relecture du motif, elle, n'avait rien donné : il *paraît* juste.

À ranger avec les deux formes que la session du site a inscrites le même soir
sous ==un banc qui déforme ce qu'il mesure accuse le mesuré==. Les trois
instruments menteurs de la soirée se sont dénoncés **autrement que par
relecture** :

```text
un grep -oE suivi d'un filtre     sa propre troncature     un résultat trop rond
un stub echo … #                  le # qui ne commente qu'une ligne
un set -- $cas en zsh             zsh qui n'éclate pas les mots
```

> ==Un instrument se relit juste. Ce qui le dénonce est la forme de ce qu'il
> rend.==

#### La divergence déclarée du vault — 38 lignes

`SYNCHRONISATION.md` doit être identique dans les trois dépôts. Une exception
est **déclarée** le 28 novembre, et c'est le vault qui la déclare : sa
sous-section `#### Trois compteurs, un seul vault, trois chiffres` — 38 lignes —
reste **locale au vault**.

Son motif est un objet propre au dépôt : le comptage des fiches de `lexique/`
et le slug du pipeline. Ni l'app ni le site n'ont de fiches ni de slug. Et
l'énoncé transférable qu'elle porte est déjà écrit ailleurs, dans la
sous-section de #143 qui généralise les quatre cas — la verser deux fois
encombrerait ce journal sans rien y ajouter.

> ==Une divergence déclarée et datée n'est pas une divergence== — ce qui se perd
> est ce que personne n'a inscrit comme absent.

## 8 décembre 2026 — le site publie désormais l'état d'accessibilité de l'app

`ontbible.com/fr/accessibilite` ouvre, et son adresse va dans le champ
**Accessibility URL** de la fiche App Store — affiché publiquement par Apple, à
côté des neuf cases de l'étiquette d'accessibilité.

La matière vient de `ONTBibleApp`, `.github/scripts/ACCESSIBILITE.md` : les
catégories déclarées avec leur relevé, celles en cours avec ce qui manque, et
celles sans objet.

### Ce que ça engage, et c'est nouveau

Jusqu'ici, un chiffre de l'app qui bougeait faisait au pire **diverger** deux
dépôts. Celui-ci est différent :

> ==Une mesure de l'app est maintenant publiée sous le nom du site, sur une page
> que la fiche d'Apple affiche.== Elle ne devient pas périmée en silence : elle
> devient **publiquement fausse**, à l'endroit exact où quelqu'un vérifie si
> l'app lui est utilisable.

Trois choses doivent donc traverser de l'app vers le site, et aucune ne se voit
depuis le dépôt où l'on travaille :

- **une catégorie qui passe de « en cours » à « déclarée »** — les douze
  animations qui restent au mouvement réduit, VoiceOver étendu aux quatre tâches
  principales, le voile de surlignage distingué autrement que par la teinte.
  Chacune rend un paragraphe de la page faux **par défaut de mise à jour**, et
  dans le sens le plus coûteux : la page annonce moins que ce qui existe, donc
  elle décourage précisément qui en aurait besoin ;
- **un rapport de contraste qui change** dans `ONTColors`. La page en publie
  trois — 10,42:1, 7,97:1 et 5,72:1. Ils ont été **recalculés côté site** avant
  d'être écrits, pas recopiés, et c'est ce qui les rend vérifiables ; mais une
  teinte retouchée là-bas les périme ici ;
- **le nombre d'attributs que rend l'API d'Apple.** La page dit que la
  déclaration Mac en porte **huit** et les deux autres neuf. C'est une
  affirmation sur un tiers : si Apple en ajoute un, la phrase devient fausse
  sans que rien dans nos trois dépôts ne bouge.

### Et dans l'autre sens : rien

Le site n'a rien à porter vers l'app ou le vault. Les deux écarts qu'il publie
sur lui-même — l'or des titres à 3,12:1 sur les peaux claires, que l'auteur a
gardé après avoir vu trois versions réelles, et la glose à 4,62:1 — sont des
valeurs **venues de l'app** et relevées ici. Les corriger d'un seul côté ferait
exactement la divergence que le portage des jetons existe pour empêcher.

### La règle pratique

> ==Quand une mesure devient publique, le dépôt qui la mesure doit prévenir
> celui qui la publie.== L'inverse ne marche pas : le site ne peut pas
> surveiller `ONTColors` ni l'API d'Apple.

Et l'URL est posée par un `PATCH` sur l'app elle-même, pas par famille
d'appareils : une seule adresse pour les trois plateformes, donc **une seule
page à tenir juste**. Relevé par la manageuse dans la spec OpenAPI 4.6.1 ;
non revérifié ici, et noté comme tel.

### Et l'adresse est posée — mesuré le 9 décembre 2026

L'entrée ci-dessus disait que l'adresse **va** dans le champ d'Apple. Elle
y est.

```text
dépôt    ONTBibleApp, `device`, f34e398 (#406)
run      « Fiche » 48278744384 — succès
étape    « Déclarer l'accessibilité »
         adresse posée : https://ontbible.com/fr/accessibilite
         2026-12-09T10:12:56Z
```

Relevé dans le journal du run, pas déduit de la fusion — et l'heure est en
**UTC**, comme toutes les autres de ce journal.

Le garde de l'app a travaillé dans le bon sens : `poser_l_adresse` fait un
`HEAD` sur la page avant son `PATCH`, donc la veille, où la page répondait
encore 404, il refusait de poser. Il a posé le jour où elle a répondu 200.

> ==Une précaution devient une charge le jour où l'autre dépôt la prend au
> mot.== Renommer `/fr/accessibilite` ne casse plus un lien interne : ça casse
> un lien qu'Apple affiche, sur la page que quelqu'un ouvre précisément pour
> savoir si l'app lui est utilisable — et rien, côté site, ne le saurait.

La parade est côté site, et elle ne vérifie pas qu'Apple pointe juste : elle
rend le renommage **bruyant**. `interface/tete.rs` porte une épreuve qui refuse
si `/fr/accessibilite` quitte `PAGES`, en nommant la conséquence plutôt que le
symptôme. Et le geste, le jour où la page doit déménager : **relancer
`fiche.yml` avec la nouvelle adresse dans `ADRESSE` avant de déployer le
renommage**, sinon la fiche pointe dans le vide pendant que nos trois dépôts
restent au vert.

## 10 décembre 2026 — cinq instruments qui répondaient à côté, et un dépôt public

Une journée de corrections dans le vault, et presque chacune tient au même
motif que ce journal traque depuis le 30 août : **un instrument qui rend une
réponse bien formée à une autre question que celle qu'on lui pose.** Cinq cas,
et chacun a sa parade pour les trois dépôts.

### Le dépôt est public, et rien ne le rappelle au moment d'écrire

Les trois dépôts sont **publics**. Le 9 décembre, du travail personnel de
l'auteur est resté une journée sur une branche publique ; le 10, un fichier de
doctrine qui portait des données personnelles a failli y entrer. Le second a
été arrêté au moment de pousser **par le classifieur de permissions**, et non
par une relecture.

Les deux ont rejoint un dépôt privé, sur décision de l'auteur, et `sessions/`
est sorti du suivi (#157) pour la même raison. Le retrait d'une branche
publique **réduit** l'exposition, il ne l'annule pas : une branche lue un jour
a pu être copiée. (PRO-272)

> ==Avant de pousser du contenu personnel, se demander s'il peut être lu par
> n'importe qui.== Ce journal, les trois `CLAUDE.md` et tout le corpus le
> sont.

### Retirer un fichier du suivi l'efface chez les autres

`git rm --cached` garde le fichier **chez soi**. Dans tout autre arbre de
travail, la prochaine mise à jour depuis `main` l'**efface du disque** — et
refuse de fusionner s'il y avait été modifié. Mesuré deux fois le même jour :
`.claude/settings.local.json` (#152), puis `sessions/` (#157), effacé de
l'arbre principal par la mise à jour et rendu depuis une sauvegarde faite avant.

**Pour les trois dépôts :** qui sort un fichier du suivi prévient les sessions
qui tiennent un worktree, avec le geste — le mettre de côté, mettre à jour, le
remettre.

### zsh mange le deux-points, et un zéro de commande non lancée

Deux pièges du shell, rencontrés dans l'heure :

```text
git push origin "$M:refs/heads/x"     `:r` est un modificateur zsh — le refspec
                                      envoyé était du charabia, et l'échec a
                                      ressemblé à un refus du serveur
git grep … --include=*.md             zsh tente le motif comme un nom de fichier,
git log … --format=%G?                ne trouve rien, et ne lance pas la commande
```

Le second est le pire : la ligne affichait **« 0 »**, et ce zéro n'était pas
une mesure. **Pour les trois dépôts :** `${var}` devant un deux-points, et les
arguments à motif entre guillemets. *Un zéro se valide sur un cas dont on
connaît la réponse* — c'est ce qui l'a démasqué.

### Une garde recopiée ne suit pas sa source

`journal.yml` devait refaire seul les copies de ce journal chez l'app et le
site. **Il n'a jamais tourné** : 23 exécutions, 23 échecs, un seul message —
« le jeton n'a pas le droit Actions ». Faux : sa sonde interrogeait
`actions/permissions`, qui exige le droit *Administration*, et `propager.yml`
employait le même secret au même moment sans un échec. Il avait corrigé sa
sonde ; la copie ne l'a jamais appris, et son message a fait conclure qu'il
manquait un jeton. Diagnostic de la manageuse, vérifié sur les 23 journaux.
Corrigé dans #160. (PRO-276)

Derrière la sonde, un vrai manque : **l'app n'a aucun receveur**, sur aucune
de ses quatre branches. Le mécanisme qui devait rendre ce journal engendré
n'a donc jamais fonctionné — une part de l'explication des trois copies qui
divergent depuis des mois.

> ⚠️ ==Ne pas ajouter ce receveur tant que les troncs divergent.== Une copie
> refaite depuis le vault effacerait les entrées que les autres portent
> seules : la défaillance du 25 août. Il faut un receveur qui fusionne par
> union, et des troncs qui concordent avant le premier tir.

### Un montage n'est pas un gisement

Sur macOS 27, `~/Library/Developer/CoreDevice/DeviceFS` n'est plus un dossier :
c'est un **montage FSKit**, en lecture seule. `recuperer-de-l-espace.py` le
proposait en tête, « coûte : rien », et le veilleur l'aurait visé seul sous
5 Go — **30,4 Go promis pour 104 Mo rendus**. Et ce que `du` y comptait
appartenait à d'autres : les données des simulateurs allumés et le runtime iOS,
vus à travers la vue. Relevé par la session stockage, corrigé dans #155 : le
montage se reconnaît à l'**écart de `st_dev`** avec son parent, jamais à une
version de système.

> ==`du` répond toujours, même quand il parcourt une vue sur les octets d'un
> autre.== Avant de promettre de l'espace, demander à qui sont les blocs.

### Et le contrôle de concordance lui-même

Il ne voyait que les enfants directs de `~/ONTBible/` — or des worktrees se
rangent désormais dans un sous-dossier — et un exemplaire démonté pendant le
relevé le faisait tomber en entier. Les deux sont corrigés dans #159
(PRO-274) : un cran de plus, réservé à ce qui porte un `.git`, et l'exemplaire
disparu se nomme au lieu de tout arrêter.

*Écrite dans le vault seul : les trois troncs divergent au moment de l'écrire —
324, 260 et 361 titres. À porter par union, jamais par copie.*

## 9 décembre 2026 — un statut de plus en amont, et une branche qui attend

`pipeline::Status` a gagné une troisième variante, `Atelier` — les unités de
`in-writing/` du vault, 183 contre 60 publiées. Fusionnée dans `device` de
l'app par #412 puis #414, et **pas encore sur `dev`**. Relevé, pas déduit :

```text
ONTBibleApp origin/device:pipeline/src/schema.rs   Locked Brouillon Atelier
ONTBibleApp origin/dev:pipeline/src/schema.rs      Locked Brouillon
```

Le site lit `ont::schema` comme **caisse**, par un chemin relatif, et
`eprouver.yml`, `deployer.yml` et `veiller.yml` clonent tous les trois `dev`.
Donc le `match` de `infrastructure/corpus.rs` cesse d'être exhaustif le jour où
`device` atteindra `dev`, et **ce jour-là seulement**.

### La branche ne peut pas être écrite d'avance

C'est ce qui a surpris, et c'est mécanique : nommer `Status::Atelier`
aujourd'hui ne compile pas davantage qu'un `match` troué. Une variante
inconnue et une variante manquante échouent toutes les deux, à la même
étape, et dans le même sens.

> ==Une branche posée avant la variante qu'elle attrape casse exactement ce
> qu'elle protège.== L'ordre n'est donc pas un détail de calendrier : c'est la
> seule façon dont deux dépôts passent du vert au vert.

Le geste est donc **après** la promotion, et il est d'une ligne, écrite dans le
commentaire du `match` pour qu'elle ne se redérive pas :

```rust
pipeline::Status::Atelier => Statut::Brouillon,
```

**Replier, et non tomber.** La session iOS proposait l'inverse — un refus net,
le site ayant des journaux et un déploiement sous la main. L'argument se
retourne ici : ce `match` tourne dans la Lambda, à la première visite d'un
livre, donc un `unreachable!()` rendrait 500 sur la page d'un livre entier
pour un cas que deux gardes déclarent impossible. La doctrine du dépôt est
l'autre, et elle est au §8 bis du `CLAUDE.md` : tolérer en production, refuser
à `cargo test`.

### La garde mesure ce qui est embarqué, pas ce qui a été publié

`scripts/corpus.sh` refuse déjà, côté app, de publier un `dist/` portant
`"status":"atelier"` — mesuré sur le JSON produit. C'est une garde d'amont, et
elle ne répond pas à la question d'ici : `build.rs` colle le `dist/` qu'il
trouve à côté, et un `dist/` bâti à la main depuis une branche qui sert
l'atelier ne l'a jamais croisée.

> ==Une garde d'amont dit ce qui a été publié, jamais ce qui a été embarqué.==

`aucune_unite_d_atelier_n_est_embarquee` parcourt les livres embarqués et
refuse le statut où qu'il soit — récursivement, parce qu'une unité se range
sous `chapters` **et** sous `intro`. Elle est écrite sur le JSON plutôt que
sur l'enum, pour la raison de calendrier ci-dessus et pour une de fond :
l'enum ne dit que ce que l'amont a voulu écrire.

Ce qu'elle refuse, le site le **servirait** : il montre les brouillons avec
leur mention, donc une unité d'atelier arriverait à l'écran annoncée pour
autre chose que ce qu'elle est — et la page ne casserait pas, elle porterait
un bandeau.

Et elle est éprouvée par un cas dont on connaît la réponse,
`la_garde_de_l_atelier_le_voit_aux_deux_endroits` : le corpus réel n'en porte
aucune, donc un vert sur lui seul ne prouve rien. Relevé à côté :
`{"brouillon": 11, "locked": 35}`.

### Et la veille parlera, cette fois

`veiller.yml` juge `main` du site contre `dev` de l'app, toutes les six
heures. Son alerte est restée muette 186 fois jusqu'au 28 novembre, pour deux
causes distinctes — une garde conditionnée à la mauvaise étape, et deux appels
`gh` sans `GH_REPO`. Les deux sont réparées. Le jour de la promotion, la
rupture ouvre donc une issue au lieu de ne rien dire.

### Le profil du site datait déjà ses écritures

Relevé à la demande de la session iOS, qui venait de corriger le défaut chez
elle (#408) : sa vue écrivait dans les champs sans toucher `updated_at`, donc
`fusionnerLeProfil` jetait en silence le profil modifié. Elle en déduisait que
le site perdrait désormais tous les arbitrages.

Mesuré, et c'est faux ici : `api::enregistrer_mon_profil` pose
`SystemTime::now()` en millisecondes à chaque écriture, il n'y a **qu'un**
chemin d'écriture de profil dans tout le dépôt, et `pousser` sérialise le
profil entier. Deux épreuves le tiennent déjà —
`un_horodatage_absent_vaut_zero_et_non_maintenant` et
`les_cles_json_sont_celles_du_backend`.

L'écart de forme reste, et il vaut d'être dit : l'app a posé la règle **sur le
type**, le site la pose **au seul appelant**. Tant qu'il n'y en a qu'un, les
deux se valent ; le jour où le chantier du consentement par courriel ouvre un
second chemin d'écriture, il n'héritera de rien.

## 9 décembre 2026, le soir — le compte du site finissait dans l'app

Gloire s'est connecté avec Apple depuis Safari sur son Mac. **La connexion a
abouti** — le cookie de session était posé — et **l'app macOS s'est ouverte à
sa place**. Il est resté devant un site où, de ce qu'il voyait, rien ne
s'était passé.

La chaîne, mesurée en production :

```text
appleid.apple.com  →  302  /fr/compte/retour?code=…   non réclamé
                   →  302  /fr/compte                 non réclamé
                   →  308  /fr/liseuse/compte         RÉCLAMÉ par /fr/liseuse/*
```

Le parcours du compte **finit dans la liseuse**, et le fichier d'association
réclame la liseuse en entier. Le dernier saut de la connexion web était donc
un lien universel.

> ==Une autorisation donnée à un préfixe est donnée à tout ce qui finira
> dessous.== `/fr/liseuse/*` a été écrit le 29 septembre pour des liens de
> lecture ; il a avalé une route d'authentification qui n'existait pas à cet
> endroit quand on l'a écrit.

### Trois exclusions, et l'ordre est le mécanisme

`/fr/liseuse/compte*`, `/fr/webapp/compte*`, `/fr/compte*`, émises **en tête**
des composants. Apple les évalue dans l'ordre et s'arrête au premier qui
accroche : une exclusion posée après le motif qu'elle retire ne serait jamais
lue — elle aurait l'air d'une correction sans en être une.

Déplacer l'adresse de retour n'aurait rien réglé : `/fr/compte/retour` est
**déjà** hors de la liseuse, et c'est la page d'arrivée qui est prise. Il
aurait fallu sortir la page de compte des deux arbres, c'est-à-dire défaire
l'habillage pour un défaut qui est dans le fichier.

Et c'est la bonne borne de toute façon. ==Ce fichier existe pour que *le
passage que quelqu'un m'a envoyé* s'ouvre dans l'app, pas pour que mon écran
de connexion le fasse.==

### La garde rejoue la règle d'Apple, elle ne relit pas la liste

Les deux tables peuvent être justes chacune et rendre le mauvais verdict par
leur seul ordre — c'est exactement ce défaut-ci : rien n'était faux, tout
était dans le mauvais rang.

`apple_ouvre_la_lecture_et_laisse_le_compte_au_navigateur` pose donc des
adresses et demande ce qu'Apple en ferait, premier composant qui accroche.

> ==Une liste de motifs ne se vérifie pas en la lisant, mais en lui posant des
> adresses dont on connaît la réponse.==

Avec son **témoin positif** : quatre liens de lecture qui doivent continuer
d'ouvrir l'app. Sans lui, une exclusion trop large éteindrait les liens
partagés et l'épreuve passerait quand même, ne mesurant plus que sa moitié.

### Ce que la correction ne fait pas

**Elle ne dépanne personne aujourd'hui.** iOS ne relit ce fichier qu'à
l'installation ou à la mise à jour de l'app, derrière le CDN d'Apple. Les
appareils déjà installés gardent le mauvais cache — le Mac de Gloire compris.

Et **elle ne vaut pas pour Android**, qui n'a pas de champ de chemins :
`handle_all_urls` accorde le domaine entier, et la borne vit dans le filtre
d'intention de l'app. Le même enlèvement y est possible, et il se corrige
là-bas.

### Et l'app ne peut pas s'en défendre — mesuré chez le voisin

On s'était dit, dans les deux sens, qu'une borne posée côté app protégerait
tout de suite là où le fichier ne protège que les installations à venir. C'est
ma formule, la session iOS l'a reprise, et **elle est fausse sur iOS** — ce
qu'elle a trouvé en allant poser la borne.

| plateforme | qui décide d'ouvrir l'app |
|---|---|
| Android | le filtre d'intention — l'app **peut** refuser |
| iOS | `apple-app-site-association` seul |

`com.apple.developer.associated-domains` accepte un domaine, **jamais un motif
de chemin**, et le code de l'app ne s'exécute qu'une fois l'app passée au
premier plan.

> ==Refuser la navigation n'empêche pas l'interruption.== Ce que l'app peut
> encore faire, c'est ne pas *naviguer* vers un écran faux — pas ne pas
> s'ouvrir.

Ce correctif-ci est donc le seul qui répare, et le cache d'Apple est le vrai
calendrier. La borne de navigation existait d'ailleurs déjà côté app —
`openWeb` exige `lire` en second segment ; ce qui manquait était l'épreuve qui
la garde, posée depuis.

### Un second défaut, qui n'est pas celui-ci et qu'il ne faut pas confondre

La session web ouverte rend un profil **vide** et zéro surlignage, quand
l'iPhone du même lecteur porte son nom, son arobase et sa bio. Les deux
sessions disent « Apple ».

Ce n'est pas un arbitrage d'horodatage perdu — le site date ses écritures, et
deux épreuves le tiennent. ==Un profil vide rendu à une session neuve n'est
pas un arbitrage perdu, c'est un autre lecteur.== Le backend range le lecteur
sous le `sub` du fournisseur ; l'app signe sous l'App ID, le site sous le
Services ID. La question appartient au backend, et elle y est portée.

### Et la rupture de l'atelier est arrivée par l'arbre partagé

L'entrée de ce matin disait que le `match` de `corpus.rs` cesserait d'être
exhaustif à la promotion `device → dev`. Il a cessé **avant**, et autrement :
l'arbre de travail partagé d'`ONTBibleApp` est passé sur `device`, et le site
lit le pipeline par un chemin relatif vers cet arbre.

```text
error[E0004]: non-exhaustive patterns: `Status::Atelier` not covered
```

La CI reste verte — elle clone `dev`. Rien n'est donc cassé pour personne,
mais **toute session qui compile le site dans l'arbre principal le voit**.
L'épreuve de cette entrée a été faite par `cargo test --config paths=[…]` sur
un worktree d'`origin/dev`, plutôt qu'en déplaçant l'arbre d'un voisin.

> ==Une dépendance par chemin relatif suit la branche de l'arbre d'à côté, pas
> celle que la CI clone.== Les deux répondent à la même commande et ne disent
> pas la même chose — c'est la leçon du 1er décembre, prise par le
> compilateur.

## 9 décembre 2026, le soir — « vous n'avez rien écrit » disait une panne

Gloire se connecte au site avec Apple. La page annonce « Votre compte est
ouvert », et juste en dessous : « Vous n'avez rien écrit de vous ». Sur son
iPhone, au même instant, son nom, son arobase, sa bio et son portrait.

Trois heures de recherche à trois sessions, et **la cause n'est toujours pas
nommée** — parce qu'aucune des deux Lambda n'avait écrit une ligne. Ce qui
suit est ce que la soirée a éliminé, et le correctif qui rend la prochaine
tentative lisible.

### Ce qui a été mesuré, et écarté

Les deux premières hypothèses venaient des sessions voisines et étaient
bonnes ; elles sont fausses.

```text
deux identités Apple        non — un seul lien, et le web est sur LE compte
                                  qui porte le profil (12 jetons sur 18, et
                                  les 5 plus récents)
Primary App ID mal groupé   non — com.labibleont.ONT, relevé au portail
profil absent du serveur    non — nom, prénom, bio, portrait de 125 672 o,
                                  écrit le 30 novembre
contrat JSON divergent      non — highlights · position · profil ·
                                  server_time, identiques des deux côtés
démarrage à froid lent      non — 12 démarrages, le plus long 197 ms
délai dépassé               non — 300 invocations, la plus longue 1 746 ms
```

> ==Une hypothèse qui explique les symptômes n'est pas une cause.== Les deux
> premières expliquaient tout, et toutes deux sont tombées sur une mesure de
> dix secondes qu'on n'avait pas faite.

### Le défaut qui empêchait de savoir

Trois fonctions serveur tiraient la même moisson du backend et avalaient
l'erreur par un `.ok()`. Une panne du backend, un jeton refusé et un contrat
rompu rendaient alors exactement ce que rend un compte neuf : **rien**.

> ==Une page qui ne peut pas lire ne doit pas dire qu'il n'y a rien à lire.==
> Les deux phrases se ressemblent à l'écran et ne s'y réparent pas de la même
> façon.

Elles passent par une seule fonction désormais, qui note **où** et
**pourquoi** — jamais le jeton ni le contenu. Et une moisson reçue *sans*
profil se distingue d'une moisson qui n'est pas venue : la première se répare
chez le backend, la seconde ici.

### Le suspect, qui était écrit dans notre propre code

`session_valide` renouvelle un jeton périmé, et son commentaire dit déjà la
limite : la garde « une seule fois par requête » ne coordonne pas deux
**requêtes** parallèles du navigateur, qui présentent alors le même jeton à
usage unique. Toutes sauf une sont refusées.

Le symptôme que ça produit est exactement celui-ci : **un compte ouvert, et
tout le reste vide** — une fonction serveur gagne la course, les autres se
comportent comme s'il n'y avait pas de compte.

La page de compte en lance trois.

Ce n'est **pas** établi : la coïncidence des douze jetons, dont trois en trois
minutes, va dans ce sens, et rien de plus. Ce qui est posé est le journal qui
le dira ou l'écartera à la prochaine recharge. ==On ne corrige pas une panne
sur la foi du mécanisme le plus plausible, surtout quand il est de nous.==

### Ce que la soirée aura coûté, et ce qu'elle montre

Deux sessions ont proposé une cause, chacune cohérente, aucune juste. La
mesure qui les a tuées — lire la table — n'a pris que quelques minutes, et
personne ne l'avait faite : la session iOS n'en avait pas le droit IAM et l'a
dit, ce qui était juste ; le site l'avait et ne s'était pas demandé s'il
l'avait.

> ==Avant de choisir entre deux hypothèses, demander laquelle se mesure.==

### Le journal a répondu, et il désigne notre propre prédiction

Une recharge instrumentée, et trente lignes identiques :

```text
17:52:58  mon-profil  : le backend n'a pas rendu la moisson — Refuse
17:52:58  ma-position : le backend n'a pas rendu la moisson — Refuse
          … 30 fois, de 17:52:58 à 17:53:24
```

`Refuse` est le **401** du backend. Et surtout, **aucune ligne de
renouvellement** — la table le confirme : le dernier jeton émis date de
17:49:53, rien à 17:52.

Donc le site tenait la session pour valide, le backend refusait son jeton, et
personne ne renouvelait. La page serait restée vide indéfiniment.

Ce qui est écarté, parce que mesuré :

```text
backend déployé       15:59:41 UTC — avant ses jetons de 16:21 à 16:48
durée du jeton        ACCESS_TTL = 1 heure, expires_in = 3600
`lire` pose recu_ms   au seul endroit où toutes les réponses passent
```

### On ne répare pas la prédiction, on cesse de s'y fier seule

La cause exacte de l'erreur de calcul n'est **pas** trouvée, et on ne l'a pas
devinée une quatrième fois dans la soirée. Il y a plus solide à faire :

> ==On ne devine pas la validité d'un jeton : celui qui la connaît est celui
> qui l'a émis.== `perimee` *prédit*, à partir d'une durée et d'un instant que
> nous avons notés nous-mêmes. Le `401` du backend **mesure**.

Un refus déclenche donc un renouvellement et **une reprise, une seule fois**.
Si le jeton neuf est refusé à son tour, le défaut n'est plus l'expiration et
réessayer ne ferait que le répéter — le journal le dit dans ces termes.

Et le refus écrit les quatre nombres du calcul qui s'est trompé — instant de
réception, durée, fin calculée, maintenant. La prochaine occurrence dira donc
aussi **pourquoi** la prédiction était fausse, ce qu'on ne sait pas encore.

Le renouvellement est sorti de `session_valide` pour ça : c'est le même geste,
il a maintenant deux déclencheurs — une horloge dépassée, et un refus.

### Et l'instrument a menti une fois de plus, dans le même tour

Le script qui posait cette reprise s'est arrêté sur son ancrage : `cargo fmt`
avait reformaté la signature visée entre deux passes. Les épreuves ont rendu
**218 au vert** — sur le fichier d'avant.

> ==Un vert obtenu après une modification qui n'a pas eu lieu est le plus
> convaincant de tous.== Rien ne le distingue d'un vert mérité, sinon la ligne
> d'erreur du script, qui était au-dessus et qu'on ne lit pas quand on cherche
> « test result ».

La parade tient en un geste, et elle est générale : après avoir posé un
changement par script, **mesurer qu'il est dans le fichier** — un `grep` sur
ce qu'on vient d'écrire, et `git diff --stat`. 93 insertions, ici.

## 9 décembre 2026, la nuit — réclamer un chemin qu'on ne sait pas lire

La session Android a refusé les trois préfixes que je lui proposais, et elle
avait raison deux fois. Son refus a désigné un défaut resté ouvert dans notre
propre fichier d'association.

### Le site annonce une forme que ses deux liseuses ne savent pas lire

```text
le site annonce      og:url = /fr/liseuse/bible/bereshit/bereshit-1
notre fichier réclame /fr/liseuse/*  et  /fr/webapp/*
l'app sait lire      Router.swift:469 — parts[1] == "lire"  → refuse
l'app construit      Router.swift:511 — "fr/lire/<livre>/<unité>"
open() rend false    @discardableResult, et rien ne rattrape le refus
```

Donc un lien de lecture **canonique** — celui qu'un moteur affiche, qu'on
copie depuis une barre d'adresse, que porte un aperçu de messagerie — ouvre
l'app et ne va nulle part.

> ==Réclamer un chemin qu'on ne sait pas lire transforme un lien qui marchait
> en interruption.== C'est le défaut refermé sur le compte quelques heures
> plus tôt, resté ouvert sur la lecture sans que personne le voie.

Les liens partagés **depuis l'app** sont indemnes : elle les écrit en
`/fr/lire/`, que nous réclamons et qu'elle lit.

Et le second argument d'Android est celui qu'on aurait dû voir seul :
`/fr/liseuse/` **contient** `/fr/liseuse/compte`. Le même message proposait
ce préfixe et listait son exclusion.

### Ce qui reste à trancher, et qui n'est pas un correctif

Resserrer le fichier aux seuls `/fr/lire/*` serait meilleur pour le lecteur
aujourd'hui — un lien non réclamé s'ouvre dans un navigateur, où le site est
une liseuse complète. Le vrai remède est d'apprendre la forme canonique aux
deux parseurs, et il demande une version sur chaque magasin.

**Ça change quels liens ouvrent l'app : c'est une décision de l'auteur.**

### Et notre documentation affirmait plus qu'elle ne savait

`association.rs` écrivait que ce fichier n'est relu **qu'**à l'installation ou
à la mise à jour. Le « ne… que » n'a jamais été mesuré : le système rafraîchit
aussi la copie d'apps déjà installées, à une cadence que personne ici n'a
cherchée.

> ==Une restriction qu'on n'a pas mesurée se relit comme une garantie.== Ce
> qui est établi : le fichier *est* lu à l'installation. Ce qui ne l'est pas :
> qu'il ne le soit *qu'alors*.

La conséquence est pratique. On avait cru tenir une coïncidence élégante — un
élargissement du fichier n'atteindrait que les appareils portant déjà le code
correspondant, puisque les deux voyagent dans la même mise à jour. **Cette
coïncidence n'est pas établie**, et si elle est fausse, un élargissement
rouvrirait l'interruption chez qui n'a pas encore la correction.

C'est Android qui l'a attrapée, en refusant de bâtir un calendrier sur une
prémisse qui l'arrangeait.

### Le manifeste d'Android est inscrit ici, parce que rien d'autre ne le peut

`assetlinks.json` accorde le **domaine entier** — `handle_all_urls` n'a pas de
champ de chemins. La borne vit donc dans le filtre d'intention de l'app, et
`MANIFESTE_ANDROID` la nomme, avec ses quatre motifs.

Deux sont des préfixes, deux sont des chemins exacts, et **ils ne sont pas
interchangeables** : un `pathPrefix` à barre oblique finale ne reconnaît pas
le chemin nu. ==Qui n'en recopierait que deux casserait la table de lecture
sans casser les passages== — une régression qu'on ne voit pas, puisque ce
qu'on essaie d'abord marche.

La garde tient le **chemin**, pas les motifs : les exiger ferait rougir notre
CI pour une PR en cours chez le voisin. C'est la leçon du 1er octobre, écrite
dans ce même fichier et appliquée cette fois avant d'avoir à la réapprendre.

### Et le site partageait lui-même la forme illisible

Mesuré dans la foulée, et c'est le pire cas de la famille : la barre de
sélection construisait l'adresse partagée depuis **le chemin de la page**,
donc sous la forme canonique.

```text
ce que le site partageait  /fr/liseuse/bible/bereshit/bereshit-1?v=1-3
ce que les liseuses lisent /fr/lire/<livre>/<unité>
```

> **Chaque verset partagé depuis le site produisait un lien qui, chez un
> lecteur ayant l'app, ouvrait l'app sur rien.** C'est la voie de partage
> principale du site, et elle était cassée pour exactement ceux qui ont
> installé l'app.

Le commentaire de ce code disait : « c'est le domaine qui déclenche
l'ouverture de l'app sur les deux plateformes ». Il le **croyait**, et c'était
vrai jusqu'au déménagement du 29 septembre. ==Un commentaire juste le jour où
on l'écrit devient une affirmation que personne ne relit.==

Le partage passe donc par `chemins::a_partager`, qui rend `/fr/lire/…` quel
que soit l'arbre affiché. Mesuré en production : un navigateur suit le 308,
paramètre `?v=` compris ; une liseuse lit la forme directement.

**Le canonique ne bouge pas** — il reste dans la page, et c'est précisément
son rôle : dire quelle adresse fait foi quand plusieurs mènent au même texte.

Tranché par l'auteur, « les deux, dès maintenant » : cette correction-ci, qui
vaut sur toutes les installations existantes sans rien attendre, **et** les
deux parseurs qui apprennent la forme canonique, ce qui reste nécessaire pour
les liens copiés d'une barre d'adresse ou venus d'un moteur.

### La garde rejoue le `guard` des liseuses, et porte un témoin négatif

`le_lien_partage_est_celui_que_les_liseuses_lisent` vérifie que le second
segment vaut `lire` — le `guard` exact de `Router.swift:469` — plutôt que de
comparer une chaîne, qui casserait au premier renommage de livre sans rien
dire de ce qui compte.

Elle existe pour un cas prévisible : le jour où quelqu'un trouvera bizarre que
le site partage une adresse qu'il ne déclare pas canonique — c'est bizarre, et
c'est voulu — et la « corrigera ». ==Le site continuerait de marcher, les
liens aussi dans un navigateur, et seuls les lecteurs ayant l'app verraient
leur lien ouvrir sur rien.== Aucune autre épreuve ne peut l'attraper : le
rendu est juste, la composition est juste, et l'adresse mène au bon texte.

Le témoin négatif refuse la forme canonique **des deux arbres**, pour que la
garde dise ce qu'elle refuse et pas seulement ce qu'elle accepte.

### Deux scripts qui n'ont rien appliqué, dans le même chantier

La parade inscrite plus haut a servi deux fois en une heure, et la seconde
fois elle a attrapé ce que la première avait laissé passer.

Un retrait portait sur une doc suivie du champ ; entre les deux vivait un
`#[prop(into)]` que le motif ignorait. L'assertion, elle, ne portait que sur
la doc : **le remplacement a donc échoué en silence**, et c'est le
compilateur qui l'a dit, pas le script.

> ==Une assertion qui ne couvre qu'une partie de ce qu'on remplace laisse
> l'autre partie échouer sans bruit.== Le motif cherché et le motif asserté
> doivent être le même.

Mesuré ensuite plutôt que supposé : `121 octets en moins`, et un `grep` sur ce
qu'on venait d'écrire.

## 9 décembre 2026, la nuit — la page se charge, puis elle propose

L'auteur, devant un dialogue de Notion : « ils ont un dialogue qui vient
demander si on veut rester sur la webapp ou ouvrir l'app — implémente la même
chose ». Puis, la conséquence posée : « oui, fais le dialogue ».

### La conséquence, et c'est elle qui décide

**Un lien universel se joue avant la page.** Le système lit le fichier
d'association, décide, et ouvre l'app sans qu'une ligne de HTML n'arrive.
Aucun script ne tourne, donc rien ne peut demander quoi que ce soit.

> ==Le dialogue et le lien universel s'excluent sur une même adresse : le
> premier suppose que la page existe, le second l'empêche d'exister.==

Si Notion peut poser la question, c'est précisément parce que ses liens
n'ouvrent pas l'app tout seuls. `CHEMINS` est donc **vide**, et la bande de
`design/ouvrir_dans_l_app.rs` prend le relais. Les deux moitiés ne veulent
rien dire séparément.

### Le bouton ne demande rien à un magasin

`ont://read/<livre>/<unité>?v=…` est traité par `Router.swift:385` et son
équivalent Android, **sur toutes les versions déjà installées**. Le dessin
entier tient donc dans le site : ni iOS ni Android n'ont à livrer.

### Trois endroits, un seul défaut, et le troisième n'avait jamais été vu

La journée en avait corrigé deux. Le troisième s'est trouvé en écrivant la
bande, et il répondait à la même question que les deux autres — *quelle
adresse donner à l'app* :

```text
le fichier d'association   /fr/liseuse/*          illisible par l'app
le partage de versets      la forme canonique     illisible par l'app
le bandeau Safari          app-argument = le canonique   illisible par l'app
```

Le dernier est le pire des trois : `app-argument` est remis tel quel au
routeur de l'app, qui le refuse. ==Un bouton d'Apple qui ne mène nulle part se
lit comme une app cassée, pas comme un lien mal formé== — et il est dessiné
par Safari, donc on ne peut ni l'expliquer ni l'éteindre à cet endroit.

> ==Trois réponses à une même question, écrites à trois moments, chacune juste
> le jour où elle a été écrite.== Aucune relecture ne les rapprochait, parce
> qu'elles ne se ressemblent pas : un fichier JSON, une fonction de partage,
> une balise `<meta>`.

### Ce que la bande ne fait pas

**Elle ne bloque pas.** Une modale demanderait une réponse avant le texte,
c'est-à-dire exactement ce qu'on vient de retirer au système : ==remplacer un
enlèvement par un barrage ne rend pas le choix au lecteur, ça change qui le
lui prend.==

**Elle n'est pas dans le HTML du serveur**, qui ne voit pas `localStorage` —
patron du bouton « aA », avec le mouvement de `se-poser` pour qu'une
apparition tardive ne se lise pas comme un défaut de chargement.

**Elle ne se montre que sur un pointeur grossier**, par requête média et non
par chaîne d'agent : ==la première constate l'appareil, la seconde parie sur
son nom.== Et elle est masquée par défaut, pour qu'un navigateur qui ne
comprend pas la requête ne la montre pas.

**Et elle ne sera pas toujours vue.** Le filtre d'intention d'Android ne
change que par une version du Play Store : une partie du parc continuera
longtemps d'intercepter `/fr/lire/…` sans jamais l'afficher. Ce n'est pas un
défaut, c'est l'ancien comportement qui survit — mais rien dans la page ne
doit supposer d'avoir été vu. Relevé par la session Android.

### Ce que ça coûte, pesé et assumé

Un lien `/fr/lire/…` partagé depuis l'app ouvrait l'app directement. Il ouvre
maintenant le site, qui demande. **Un geste de plus contre un choix qu'on
rend** — arbitrage de l'auteur.

Et le cas désagréable qu'on ne sait pas supprimer : un lecteur **sans** l'app
qui touche le bouton. iOS ne fait rien de visible ; Chrome Android rend
`ERR_UNKNOWN_URL_SCHEME`. La session Android a nommé le remède de son côté —
`intent://…;S.browser_fallback_url=…`, qui envoie au magasin au lieu
d'échouer, mais que Firefox Android ne comprend pas. Noté, pas fait.

### Deux épreuves retournées, et leur histoire gardée

`le_corps_est_du_json_conforme` exigeait « les trois âges, et aucun ne part ».
`apple_ouvre_la_lecture_et_laisse_le_compte_au_navigateur` exigeait qu'un lien
de lecture ouvre l'app — « c'est la raison d'être du fichier ».

Les deux disent l'inverse désormais, et **l'ancien énoncé est resté dans le
commentaire** : l'argument des trois âges tenait pour un lien universel et
tombe avec lui. Ces liens ne sont pas perdus, ils sont servis autrement — la
page les reçoit tous les trois par redirection.

La garde de verdict vérifie en outre **le corps rendu** et non la seule
table : un composant accordé qui s'y glisserait rouvrirait l'enlèvement en
silence.

### Ce qui reste ouvert

Sur Safari iOS, un lecteur ayant l'app verra **le bandeau d'Apple en haut et
la bande en bas**. Ils ne disent pas la même chose — l'un ouvre l'app, l'autre
ouvre *ce passage* et retient le choix — mais ce sont deux sollicitations sur
un écran. Signalé à l'auteur, non tranché.

### Et le saut de mise en page, mesuré à 120 images par seconde

L'auteur, sur un enregistrement d'écran : « on peut pas éviter le saut ? je
veux de l'UI/UX aussi qualy que quand c'est une SPA avec React ».

Le dépouillement image par image l'a situé — et il a fallu descendre à la
cadence réelle pour le voir :

```text
échantillonné à 8 i/s    aucune différence, seul le curseur bouge
différence à 120 i/s     deux pics de 70 ms, à 2,12 s et à 6,12 s
```

> ==Un défaut de soixante-dix millisecondes est invisible à huit images par
> seconde, et parfaitement visible à l'œil.== L'instrument qui échantillonne
> trop lâche ne rend pas une mesure imprécise : il rend « rien ».

Ce que les deux images encadrant le pic montrent :

```text
avant   « Vous » …        « Vos versets » …    tout le reste remonté
après   le portrait, le nom, la bio, le bouton, « Vous lisiez Bereshit 1 »
        et tout ce qui suit descend d'un coup
```

Les trois zones du compte attendaient derrière un `…` d'une ligne, là où le
contenu en fait cinq ou dix.

> ==Un indicateur d'attente qui n'occupe pas la place du contenu ne retarde
> pas le saut, il le fabrique.== Sans lui, la page serait vide à cet endroit
> puis remplie ; avec lui, elle est remplie **deux fois, à deux hauteurs**.

`design/attente.rs` réserve donc une hauteur plausible, en barres d'une
hauteur de ligne — `1lh`, et non une valeur en pixels. ==Une réserve en pixels
serait fausse exactement pour qui agrandit le corps du texte, c'est-à-dire
pour qui en a le plus besoin.==

La respiration va de 1 à 0,6 d'opacité, pas plus : une attente dure parfois
une seconde et parfois dix, et un clignotement marqué devient une nuisance
précisément dans le cas où il sert. Elle n'anime que `opacity`, et se retire
sous `prefers-reduced-motion` — **la forme reste**, puisque c'est elle qui
corrige le saut.

**Ce qui n'est pas vérifié d'ici** : la page de compte demande une session, et
un serveur local n'en a pas. Le saut se mesurera sur le déployé, par le même
instrument — un enregistrement, dépouillé à la cadence réelle.

## 9 décembre 2026 — l'adresse posée, et une condition qui a survécu à sa correction

### L'`accessibilityUrl` ne vit ni sur la déclaration, ni sur une localisation

**Où elle vit, mesuré dans la spec et non deviné.** Le champ *Accessibility URL*
que l'interface d'App Store Connect montre sous *App Accessibility* n'appartient
pas à la ressource `accessibilityDeclarations`, et pas davantage à une
`appStoreVersionLocalization`. Il est posé sur **l'app elle-même** :

    components.schemas.App.attributes.accessibilityUrl
      → {"type": "string", "format": "uri"}

Spec OpenAPI officielle d'Apple, version **4.6.1**, à côté de `bundleId`, de
`primaryLocale` et de `subscriptionStatusUrl`. Il figure aussi dans
`AppUpdateRequest`, donc il s'écrit par `PATCH /v1/apps/{id}`.

Trois conséquences qui ne se devinent pas depuis l'interface :

- **une seule adresse pour toutes les plateformes.** iOS, iPadOS et macOS la
  partagent ; il n'y a pas de version par `deviceFamily`, contrairement aux
  neuf drapeaux ;
- **aucune revue.** Le champ se remplit et se change à tout moment, version en
  vente comprise — comme `promotionalText`, et contrairement au sous-titre ;
- **elle s'affiche publiquement** sur la fiche. Un lien mort y est donc pire
  qu'un champ vide.

C'est ce dernier point qui a dicté la forme du code. `poser_l_adresse()` dans
`.github/scripts/accessibilite.py` fait un `HEAD` sur l'adresse **avant** le
`PATCH`, et s'abstient sur toute réponse autre que 200, timeout et erreur
réseau comprises :

> On ne publie pas une adresse qu'on n'a pas su atteindre.

Le garde a été éprouvé dans les deux sens, et pas seulement dans le bon. Le
8 décembre au soir, la page répondait encore 404 et il refusait de poser ; le
9 au matin elle répondait 200, et il a posé. Entre les deux, la garde a été
**désarmée exprès** (`if code != 200` → `if False`) pour vérifier que l'épreuve
`test_une_page_morte_n_est_jamais_publiee` tombait bien en rouge — un test qui
ne sait pas échouer ne mesure rien.

### Ce que ça change pour les voisins : le site porte désormais une charge publique

**`https://ontbible.com/fr/accessibilite` est l'`accessibilityUrl` de la fiche
App Store** depuis le run Fiche `48278744384`, lancé sur `device` au commit
`f34e398`. La page vient de la PR #169 du site.

Avant, renommer ou déplacer cette route cassait un lien du pied de page et une
entrée de sitemap : visible, interne, réparable dans la demi-heure.

**Maintenant, ça casse un lien qu'Apple affiche publiquement**, dans la section
*Accessibility Nutrition Labels* de la fiche — et rien côté site ne le saurait.
La fiche App Store n'est pas dans la CI du site, et Apple ne revalide jamais
l'URL après l'avoir acceptée. Le lien mourrait **en silence**, sur la page que
des gens ouvrent précisément pour savoir si l'app leur est utilisable.

C'est une obligation réciproque, et elle est maintenant écrite des deux côtés :

| côté | ce qui la tient |
|---|---|
| app | la constante `ADRESSE` dans `.github/scripts/accessibilite.py` |
| site | la PR #170 — une épreuve qui tombe si la route est renommée |

Le geste, si l'adresse doit un jour changer : corriger `ADRESSE`, **puis**
relancer `fiche.yml`. Dans l'autre ordre, la fiche pointe dans le vide entre
les deux.

### `supportsLargerText` existe sur macOS, et vaut `null`

L'auteur l'avait vu depuis l'interface web : le questionnaire macOS ne montre
que huit cases, pas neuf — il n'y a pas de *Larger Text*. L'API dit la même
chose autrement, et la nuance a des dents :

    déclaration MAC (PUBLISHED)
      8 drapeaux : supportsAudioDescriptions, supportsCaptions,
        supportsDarkInterface, supportsDifferentiateWithoutColorAlone,
        supportsReducedMotion, supportsSufficientContrast,
        supportsVoiceControl, supportsVoiceover
      hors drapeaux : supportsLargerText=None

**Le champ n'est pas absent : il est `null`.** Apple ne retire pas l'attribut
pour macOS, où Dynamic Type n'existe pas ; il le laisse *non applicable*. Un
`if "supportsLargerText" in attributs` serait donc **vrai** sur Mac et poserait
une question qui n'a pas de réponse. C'est `isinstance(v, bool)` qui trie, et
c'est pourquoi le diagnostic imprime « 8 drapeaux » **et** une ligne « hors
drapeaux » à côté.

À ne pas confondre avec `ONTEchelleUI`, l'échelle d'interface propre à l'app
(⌘+ / ⌘−, de 0,85 à 1,5), qui existe bien sur Mac. Ce sont deux choses : l'une
est le réglage système que l'app suit, l'autre est un réglage de l'app.

**Et ces neuf noms ne sont documentés nulle part** — ni dans la référence
d'Apple, ni dans la spec OpenAPI 4.6.1. La réponse du serveur est la seule
source, d'où le choix d'imprimer ce qu'elle rend **toujours**, même quand rien
ne bouge :

> Un diagnostic qui ne parle qu'en cas d'écart se tait quand il a raison, et
> c'est là qu'il aurait le plus à dire.

Il a parlé au premier passage, et c'est comme ça que `=None` a été trouvé.

### Une condition copiée a survécu à l'intérieur de sa propre correction

Le 8 décembre, `Pousser la fiche` est tombée sur un 409 — la version 1.0.9
était en vente, donc plus modifiable — et a **emporté les deux étapes
suivantes**, qui n'en dépendaient pas : l'Asset Library et l'étiquette
d'accessibilité vivent au niveau de l'app, pas de la version. La correction a
posé `always()` sur chacune, avec cette phrase en commentaire :

> Une étape facultative ne doit pas emporter celles qui la suivent.

Le bloc a été copié d'une étape à l'autre, commentaire compris, **et le
`&& inputs.vitrine` a voyagé avec lui**. L'étape « Déclarer l'accessibilité »
portait donc `if: always() && inputs.vitrine` : un `fiche.yml` lancé avec
`vitrine: false` sautait la déclaration, et **sans rien dire**, puisqu'une
étape sautée ne rougit pas dans le tableau du run.

Le défaut avait survécu **dans sa propre correction** : le 409 ne les emportait
plus, l'interrupteur de la vitrine les emportait encore. C'est la forme
générale qui mérite d'être retenue :

> Un copier-coller déplace la condition avec le code. Relire ce qu'on colle
> demande de relire **ce à quoi ça s'applique**, pas seulement ce que ça dit.

Corrigé en `if: ${{ always() }}` par la PR #409, vérifié sur le YAML **parsé**
et non sur le texte — `grep` aurait validé les deux formes. L'étiquette n'a pas
d'interrupteur à elle, et c'est voulu : son propre commentaire le disait déjà
deux lignes plus haut, « une déclaration qui retarde sur le code est une
déclaration fausse ».

### `gh pr merge` est autorisé d'office, et la chaîne de promotion tient quand même

Décision de l'auteur, le 9 décembre : « ajoute toi lautorisation ». Elle est
posée dans `~/.claude/settings.json`, sous `autoMode.allow` — c'est la couche
du classificateur de l'auto mode qui refusait, et non `permissions.allow`. Les
deux ne sont pas la même porte.

**Mais un motif de permission ne voit que le texte de la commande**, et
`gh pr merge 400` ne dit pas vers quelle branche il fusionne : la base vit sur
GitHub. L'autorisation couvrait donc indifféremment `device`, `dev`,
`beta-test` et `app-store` — dont les trois dernières « se fusionnent sur
décision de l'auteur », chacune nommant un destinataire réel.

Une règle qu'on ne peut plus appliquer n'est pas contredite : elle est dissoute,
et en silence. D'où un hook `PreToolUse` sur `Bash`,
`~/.claude/hooks/garder-la-chaine-de-promotion.sh`, qui lit la base par
`gh pr view --json baseRefName` et **redemande** — `permissionDecision: "ask"`,
jamais `"deny"` — dès que ce n'est pas `device`, et aussi quand la base est
illisible.

> L'autorisation ajoute du passage ; elle ne retire pas de décision.

Ceci vaut pour les trois dépôts : ils portent le même ruleset, et `device` n'a
d'équivalent que dans l'app. Sur le vault et le site, toute fusion continue
donc de repasser par l'auteur — non par une règle de plus, mais parce que le
hook n'y trouve jamais la seule base qu'il laisse filer.

## 9 décembre 2026 — l'atelier, et ce qu'un type neuf fait rougir chez les voisins

L'auteur lit ses textes en cours d'écriture en Markdown brut, parce qu'ils
n'entrent dans aucune liseuse. Mesuré ce jour-là sur `ouvrir-aharit-ha-yamim` :

```text
in-writing   183 unités écrites   recoupement avec le publié : 0
locked        35 unités
brouillons    25 unités
```

**Les trois quarts de son travail n'étaient dans aucune liseuse.** Et ce qui
manquait portait déjà un nom dans le dépôt depuis le 9 septembre, écrit dans
`pipeline/src/config.rs` : « la distinction visée — une **liseuse d'atelier**
qui verrait ce que le public ne voit pas — n'a jamais existé dans le code ».

Quatre PR l'ont posée — #408, #411, #412, #414 — et trois choses en traversent.

### 1. `Status` a gagné une variante, et le site ne compilera plus

`Status::Atelier` entre dans `pipeline/src/schema.rs`. Le site importe ce crate
et porte un `match` exhaustif :

```rust
// ONTBibleWebapp/src/infrastructure/corpus.rs:234
statut: match source.status {
    pipeline::Status::Locked => Statut::Acheve,
    pipeline::Status::Brouillon => Statut::Brouillon,
    //                            ← Status::Atelier manque
},
```

**C'est l'effet voulu**, et son propre commentaire le dit deux lignes plus
haut : « le contrat le dit maintenant en type plutôt qu'en chaîne ; la
comparaison à `"locked"` tenait sur une orthographe ». La session du site est
prévenue ; Android était déjà traité dans la même PR.

### 2. Ce qu'un type neuf **ne** fait **pas** rougir

Il casse les `switch` exhaustifs. Il ne casse **pas** une comparaison :

```swift
if stub.status == .brouillon { … }   // rend `false` pour .atelier
```

Quatre de ces comparaisons existaient — trois en Swift, une en Kotlin — et
chacune laissait une unité non relue s'afficher **sans son avertissement**. Le
compilateur reste muet : comparer deux statuts est légitime en soi.

> **Le compilateur garde les formes, jamais les intentions.**

La parade n'est pas un contrôle de forme : c'est de remplacer la comparaison
par une **question exhaustive** — `faitReference`, `porteUnAvertissement`,
`avertissement`, `publiable` — chacune un `switch` que le compilateur garde. Un
statut neuf ne compile pas tant qu'on n'a pas dit ce qu'il implique.

`scripts/eprouver-les-statuts.sh` interdit ensuite la comparaison brute hors
des quatre fichiers qui définissent les questions. **Il ne porte pas la
sûreté** — le `switch` la porte — et il ne devient légitime que parce que
l'alternative existe.

### 3. Le site date sa position et ses surlignages, jamais son profil

Mesuré avant de corriger côté iOS : `updated_at` arbitre entre deux appareils,
et **rien ne le touchait** dans l'app non plus. Signalé par l'auteur : « quand
je modifie mon profil sur mon iPhone, iPad ou web, les infos se syncent pas ».

Avant #408, personne ne gagnait les arbitrages et personne ne les jouait. **Depuis,
l'app joue** — et tant que le site ne date pas ses écritures, un profil modifié
sur le web sera écrasé au prochain échange. La session du site est prévenue.

### Ce que l'atelier ne traverse pas, et c'est le point

Le corpus d'atelier n'entre **jamais** dans `dist/`, que le site lit. Il part
par `GET /atelier`, que le backend ne sert qu'à un compte portant le droit —
parce que `dist/` est servi en clair sur `ontbible.com` : un drapeau posé dans
la liseuse aurait caché l'écran en laissant le fichier ouvert.

`scripts/corpus.sh` refuse de publier un `dist/` où figure `"status":"atelier"`,
mesuré **sur le JSON produit** et non sur la variable qui a servi à le bâtir.
Une épreuve de `schema.rs` fixe la forme exacte que ce grep cherche, pour qu'un
passage à `to_string_pretty` ne le rende pas muet.

### Et une leçon de mesure, répétée trois fois dans la journée

- un `ls | head -1` sur deux `DerivedData` a fait installer un build vieux de
  deux heures et demie — l'app se lançait, l'écran était plausible, seul le
  comportement manquait ;
- `1,9 Go de clones de xcodebuild` n'étaient pas des clones : c'étaient les
  exemplaires que `tests.yml` crée **par runner**, et le script qui les rangeait
  les aurait supprimés en plein job. Retiré sur signalement de Pinkha ;
- `du` a annoncé 32 Go pour `CoreDevice/DeviceFS`, puis 83 Mo deux secondes
  plus tard. Ce sont des **points de montage** : il comptait le contenu d'un
  iPhone branché, pas la place du Mac.

> **Une mesure exacte qui répond à une autre question que la sienne.** Chaque
> fois, l'instrument regarde une porte, et la panne passe par l'autre.

## 9 décembre 2026 — une autorisation donnée à un domaine, et les vingt pages qu'elle avalait

La session du site a signalé un incident mesuré en production : une connexion
Apple depuis Safari sur Mac aboutissait — le cookie de session était posé — et
**l'app s'ouvrait à la place du navigateur**. L'auteur restait devant une page
où rien ne semblait s'être passé.

```text
appleid.apple.com  →  302  /fr/compte/retour?code=…   non réclamé
                   →  302  /fr/compte                 non réclamé
                   →  308  /fr/liseuse/compte         RÉCLAMÉ par /fr/liseuse/*
```

> ==Une autorisation donnée à un préfixe est donnée à tout ce qui finira
> dessous.== `/fr/liseuse/*` a été écrit le 29 septembre pour des liens de
> lecture ; il a avalé une route d'authentification qui n'existait pas à cet
> endroit quand on l'a écrit.

Le site a posé trois exclusions en tête des composants de son
`apple-app-site-association`. Puis il a demandé à Android d'en faire autant.

### Le geste ne se transposait pas, et la portée était plus large

Deux corrections sont remontées d'Android, et aucune n'était devinable depuis
le dépôt du site.

**Un filtre d'intention n'a pas d'exclusion.** `<data>` ne connaît que des
matchers positifs — `path`, `pathPrefix`, `pathPattern`, `pathSuffix`,
`pathAdvancedPattern`. Aucune forme négative, et pas de lookahead dans
`pathAdvancedPattern`. Et `assetlinks.json` n'a pas d'équivalent au fichier
d'Apple : `delegate_permission/common.handle_all_urls` accorde le **domaine
entier**, sans champ de chemins.

Là où le site ajoutait trois lignes, Android devait **réécrire la portée**.

**Et la portée était tout le site.** Le filtre déclarait
`<data android:scheme="https" android:host="ontbible.com" />` — sans aucun
attribut de chemin. Un filtre sans chemin matche *tous* les chemins de l'hôte.

Or l'app ne sait ouvrir qu'une forme : `LienProfond.web()` exige un segment
`lire` ou `read`, et `MainActivity` sur `null` ne fait rien. Une vingtaine de
pages publiques ouvraient donc l'app sur l'écran d'avant :

```text
/fr/accessibilite   /fr/le-pourquoi   /fr/l-auteur    /fr/lexique/…
/fr/rechercher      /fr/conditions    /fr/assistance  /fr/confidentialite
/fr/chuqqot         /fr/qahal         /fr/l-app       /fr/compte/…
```

`/fr/compte/retour` était le seul où c'était **nuisible** et non seulement
décevant. Et il ne sert jamais à Android : le retour d'autorisation y arrive
par le schéma privé, `ont://auth/callback`.

### L'asymétrie qui donne à Android la seule vraie borne

| plateforme | qui décide d'ouvrir l'app | ce qu'un correctif protège |
|---|---|---|
| **Android** | le filtre d'intention — l'app peut refuser | les installations **déjà faites** |
| iOS | `apple-app-site-association` seul | les installations à venir |

Sur iOS, `com.apple.developer.associated-domains` accepte un domaine et jamais
un motif de chemin : le système ouvre l'app **avant** que son code tourne.
Refuser la navigation n'y empêche pas l'interruption.

Et une symétrie que le site a corrigée de lui-même : son fichier est servi par
lui, mais il n'est pas relu à chaque requête. Il n'a donc pas l'agilité qu'on
lui prête.

> ==Un fichier servi n'est pas pour autant un fichier relu.==

**Cette phrase a d'abord été écrite « relu *seulement* à l'installation », et
ce « seulement » n'avait été mesuré par personne.** Le système rafraîchit aussi
cette copie pour des apps déjà installées, à une cadence qu'aucune des trois
sessions ne connaît. Corrigé le soir même, après que le site l'eut signalé à
iOS et qu'iOS nous l'eut relayé.

> ==Une restriction qu'on n'a pas mesurée se relit comme une garantie.== Et
> celle-ci portait un calendrier : elle décidait si un élargissement du fichier
> peut atteindre des appareils dont le parseur n'a pas encore la correction.

### Deux défauts sortis de l'épreuve, et non du code

Le correctif tient en quatre `<data>`. Ce qui a coûté, c'est de le prouver.

**L'instrument se trompait dans le même sens que le défaut.** L'épreuve lit le
manifeste comme du texte, et son matcher traitait « aucun attribut de chemin »
comme « aucun chemin accordé » — l'inverse exact de la règle d'Android. Contre
l'ancien manifeste, les refus passaient donc au **vert**.

> ==Un instrument qui se trompe dans le même sens que le défaut ne peut pas le
> voir.== Seuls les témoins positifs ont rougi — et c'est à eux qu'on l'a su.

**Le manifeste n'était pas une entrée déclarée des épreuves.** Remis dans son
ancien état, `:app:testDebugUnitTest` a rendu `BUILD SUCCESSFUL` sans rien
relancer : un fichier lu à l'exécution par un test n'est pas une dépendance que
Gradle connaît. Il a fallu `--rerun-tasks` pour voir le rouge.

La CI part d'un arbre neuf et ne l'aurait jamais montré. ==C'est en local, là
où l'on vérifie avant de pousser, que la régression serait passée.== Déclaré
depuis dans `app/build.gradle.kts`, et vérifié par l'effet : le changement
réveille l'épreuve tout seul.

### Le second défaut, trouvé en mesurant le premier — et refermé le soir même

`/fr/lire/…` **redirige en 308** vers `/fr/liseuse/bible/…`, la forme
canonique — mesuré en production. Or ni iOS ni Android ne savaient la lire :
les deux cherchaient un segment `lire`/`read`, que
`/fr/liseuse/bible/bereshit/bereshit-1` ne porte pas.

**Chaque passage partagé depuis le site produisait donc un lien qui, chez un
lecteur ayant l'app, ouvrait l'app sur rien.** Ceux partagés depuis l'app
marchaient — elle émet l'ancienne forme, et l'interception précède la
redirection. ==Les deux moitiés se protégeaient l'une l'autre==, et c'est
pourquoi personne ne l'avait vu depuis le déménagement du 29 septembre.

Android l'a relevé et **passé à iOS** plutôt que de le corriger : il engage les
deux parseurs, et les faire diverger contredirait l'énoncé que `LienProfond`
porte lui-même — *iOS et Android doivent lire le même lien de la même façon*.
L'auteur a tranché « les deux, dès maintenant » ; iOS a posé
`Router.lectureVisee` en `78015f7`, Android son pendant segment pour segment.

**Deux gardes, nommées par Android et tenues des deux côtés :**

- **une égalité de segment, jamais un préfixe.** `segments[1] == "lire"` refuse
  `/fr/lirelesnotes/…` gratuitement ; et le segment est désigné **par sa
  position**, donc `/a/b/lire/x` n'est pas une adresse du site ;
- **jamais `/<langue>/liseuse/` tout court** — le préfixe exact qui a avalé
  `/fr/liseuse/compte` chez Apple. `liseuse` dit qu'on est dans l'app web ;
  c'est `bible` qui désigne le corpus.

Et une épreuve que le défaut appelait de lui-même : **les deux formes doivent
rendre le même livre et la même unité.** Deux parseurs qui accepteraient les
deux formes en les décomposant différemment seraient *pires* que celui qui en
refusait une — le lien s'ouvrirait, au mauvais endroit, sans que rien ne le
signale.

### Ce que ça demande à chaque dépôt

- **l'app Android** — PR #420 : le manifeste resserré aux quatre chemins de
  lecture, et `LienProfond.web()` qui lit la forme canonique ;
- **l'app iOS** — fait, `78015f7` sur `device` ;
- **le site** — ses trois exclusions sont posées (sa PR #174). Il inscrit le
  manifeste Android dans `association.rs`, à côté de son propre fichier, pour
  que les deux bougent ensemble le jour d'une troisième langue : `/en/` est
  **déjà déclaré** des deux côtés.

### Ce que personne n'a mesuré, et qu'il ne faut pas supposer

L'interception n'a **pas** été observée sur un appareil Android. Un build de
debug porte une autre signature que les empreintes d'`assetlinks.json` : la
vérification échouerait, et l'émulateur ne peut donc pas reproduire ce que fait
l'app du Play Store. ==Ce qui est établi est structurel — le filtre accepte, le
gestionnaire n'agit pas — et non constaté.==

## 9 décembre 2026, la nuit — un écran qui regarde le registre, sans pouvoir l'écrire

L'auteur : « recupere les info a la session ios sur ladmin view je vais le
faire avec toi ». Puis, sur le périmètre : **lecture seule pour le premier
jet.**

Le dépôt portait une phrase qui disait pourquoi les droits ne sont pas en
table, et elle commence à dater du jour même :

> « Pas dans la table, et c'est délibéré : il n'y a ni écran d'administration
> ni route qui accorde un droit, donc **aucun chemin par lequel un droit
> s'obtiendrait à l'exécution**. »

Cette entrée raconte l'arrivée du premier écran d'administration — et
pourquoi la phrase reste vraie malgré lui.

### Pourquoi `/droits` ne pouvait pas servir

`GET /droits` appelle `app.droits.de(&user, …)`. Elle rend les droits **du
porteur du jeton**, et c'est son contrat : « nul n'a à connaître ceux d'un
autre ». Un écran d'administration pose la question inverse — qui porte quoi.

> ==Aucun aménagement d'une route ne lui fait répondre à la question qu'elle
> refuse par construction.== On en écrit une autre, ou on casse la première.

D'où `GET /administration/droits` dans l'app, gardée par un droit neuf.

### `LireLAdministration`, et pas `Administrer`

Le nom dit ce que le droit ouvre, et il n'ouvre que la lecture. `Administrer`
promettrait d'accorder et de retirer : aucune route ne le fait, et aucune ne
le fera tant que l'auteur ne l'aura pas décidé.

C'est la règle du dépôt appliquée à un nom — on répare un texte qui promet
trop par la fonctionnalité, jamais par la phrase. Alors on ne l'écrit pas
d'abord.

Et il est **distinct** de `LireLAtelier`, parce que les deux n'exposent pas la
même nature de chose :

| | ce qui est exposé | à qui ça appartient |
|---|---|---|
| `LireLAtelier` | le texte non relu | **à l'auteur** |
| `LireLAdministration` | qui porte quel droit | **à d'autres lecteurs** |

Les réunir ferait qu'ouvrir son propre brouillon à quelqu'un lui ouvrirait du
même geste la liste des comptes. Une épreuve tient la séparation, côté
registre **et** côté câblage de la route : rien d'autre n'empêcherait de
garder la route neuve par `LireLAtelier` au moment de l'écrire, et ça
compilerait.

### La colonne que seul un écran peut porter

`designe` dit si un sujet déclaré correspond à un compte réel. C'est la seule
façon de voir une faute que rien d'autre ne peut attraper :

> `@gloiiire=atelier` n'est pas une anomalie. C'est syntaxiquement parfait, ça
> entre dans le registre, et la trace de démarrage dira `comptes=1,
> anomalies=0`.

Le `warn!` de `lire_les_droits` garde la **forme** d'une déclaration, jamais
sa **référence**. Et aucun contrôle de démarrage ne le pourrait : le registre
est lu avant qu'aucun profil n'existe, et un nom d'usage peut être choisi des
mois plus tard.

> ==Seule une lecture à l'exécution peut dire si une déclaration désigne
> quelqu'un.==

Trois états, et le troisième porte le sens : `null` quand la table n'a pas
répondu. Replier ce cas sur « non » ferait d'une panne une accusation, et
enverrait chercher une faute de frappe qui n'existe pas.

### Ce que la réservation des noms a fermé, et ce qu'elle n'a pas fermé

Le commentaire de `Sujet` disait « aucune réservation, aucune écriture
conditionnelle ». Vrai le matin du 9 décembre, faux le soir : `nom_d_usage` a
fusionné dans la journée.

Mais en le corrigeant, un écart est apparu que personne n'avait relevé. La
réservation ferme **la collision**, pas **la succession** :

| | fermé ? | par quoi |
|---|---|---|
| deux comptes portent le même nom au même instant | **oui** | l'écriture conditionnée de `reserver_le_nom` |
| un nom libéré est repris par un autre compte | **non** | la libération est *voulue* |

Garder les anciens noms ferait de chaque compte un collectionneur : chaque
renommage retirerait un nom du monde sans que personne ne le porte. La
libération est donc juste — et elle a une conséquence :

> ==Un droit accordé à `@nom` suit le nom, pas la personne.== Si son porteur
> se renomme, le droit attend au même endroit celui qui reprendra l'ancien.

L'auteur a libéré `gloiiire` ce soir même en devenant `gloiiire_`. Rien n'est
en jeu aujourd'hui — `ONT_DROITS` est vide — mais la recommandation est
écrite dans le module : **un droit qui expose d'autres comptes se donne à un
identifiant, jamais à un `@nom`.**

### Ce que ça change pour les voisins : rien, et c'est mesuré

Un droit neuf voyage en JSON jusqu'aux trois liseuses par `GET /droits`. La
question est donc : une liseuse peut-elle s'étrangler sur une clé qu'elle ne
connaît pas ?

| | ce qu'elle lit | risque |
|---|---|---|
| iOS | son identifiant, **depuis le JWT** — `IdentifiantDuCompte.swift` | aucun |
| Android | rien des droits | aucun |

Relevé, et non supposé : aucune des deux ne décode la liste des droits en
énumération fermée. `Droit::CONNUS` passe de 1 à 2 sans qu'une liseuse ait à
bouger.

### `/admin`, à la racine — et ce que ça évite par construction

Toutes les autres routes du site vivent sous `fr` ou `en`, parce qu'elles
portent du contenu traduit. Celle-ci n'en porte pas : un préfixe de langue
promettrait un `/en/admin` qui n'existera jamais.

Conséquence voulue : vivant hors des arbres, la page **n'a pas de sélecteur de
thème**, donc elle rend toujours en `mystique` — où l'or de la marque est à
10,42:1 au lieu de 3,12:1 sur fond clair, c'est-à-dire sous AA.

> ==Une dette évitée par construction ne redemande pas de vigilance.==

Et `noindex` sur la page, **jamais** un `Disallow` dans `robots.txt` : ce
fichier est public, et y inscrire l'adresse la publie à qui le lit.

> ==Ce qui protège cette page n'est ni le plan de site ni `robots.txt` : c'est
> `session_valide()`.== Les deux autres décident seulement si on la trouve.

Mesuré sur le serveur local : `cache-control: no-store`, et rien
d'identifiant dans le premier octet servi sans session.

### Les deux refus ne se replient pas l'un sur l'autre

Le backend sépare `401` et `403` à dessein. Le site devait garder la
distinction jusqu'au dernier mètre, d'où un `ErreurDAdministration` plutôt que
l'`ErreurDeCompte` partagée, qui n'a pas de cas « authentifié mais sans le
droit ».

Dire « reconnectez-vous » à quelqu'un dont la session est parfaite l'enverrait
se reconnecter, réussir, et retomber sur le même refus. La page dit donc, pour
un `403` : « se reconnecter n'y changera rien ».

La fonction serveur rend un `Result` dans un `Result`. Le `ServerFnError`
extérieur reste pour ce qui ne devrait pas arriver ; un compte sans droit est
l'état normal de presque tous les comptes.

> ==Un refus prévu n'est pas une panne.==

### Le site ne compile plus en local, et ce n'est pas ce chantier

`cargo check --features ssr` échoue **sans aucune modification** — mesuré par
`git stash` :

```text
error[E0004]: non-exhaustive patterns: `Status::Atelier` not covered
  --> src/infrastructure/corpus.rs:261
```

Relevé des quatre branches de l'app :

| branche | `Atelier` dans `schema.rs` |
|---|---|
| `dev`, `beta-test`, `app-store` | **0** — toutes au 4 décembre |
| `device` | **5** |

La CI reste verte parce qu'elle clone `dev`. Le local est cassé parce que
`../ONTBibleApp` est l'arbre principal, qui est sur `device`.

**Et ça ne se répare pas côté site.** `corpus.rs:250` porte déjà la ligne à
écrire, avec « l'arbitrage est pris » — mais l'écrire casserait la CI, la
variante n'existant pas sur `dev`.

> ==Un défaut bloqué dans les deux sens n'attend pas un correctif : il attend
> une promotion.== Il se lèvera quand `device` montera vers `dev`, et c'est
> une décision de l'auteur, pas un travail de code.

Contourné par `~/ONTBible/admin/ONTBibleApp` : un arbre de l'app en **HEAD
détaché** sur `origin/dev`, qui ne prend donc aucune branche et n'empêche
personne d'en sortir une. Déclaré dans `.postes`, démontable dès que `dev`
aura `Atelier`.

### Deux pièges d'outillage, payés ce soir

**`build.rs` fige son chemin.** `env!("CARGO_MANIFEST_DIR")` est résolu à la
compilation du script. Après un `git worktree move`, il cherche depuis un
dossier disparu et annonce :

```text
dist/manifest.json introuvable — le dépôt ONTBibleApp doit être à côté
```

…alors qu'il **y est**. `cargo clean -p ontbible` règle la chose en une
seconde, à condition de ne pas croire le message.

> ==Un message d'erreur exact sur son symptôme peut accuser le mauvais
> coupable.==

**Un drapeau qui change la gravité d'un relevé.** Un premier compte-rendu
annonçait « 13 erreurs clippy sur le dépôt ». C'était faux : `-D warnings`
promeut chaque avertissement en erreur, donc l'instrument fabriquait ce qu'il
prétendait relever. Sans lui, le dépôt sort à 0.

Le comparatif, lui, tenait — même compte avant et après, donc rien d'ajouté.
Il disait la bonne chose avec le mauvais mot.

> ==Vérifier qu'un nombre n'a pas bougé ne dit pas ce que ce nombre compte.==

### Ce que le jet 1 ne montre pas, et pourquoi c'est écrit

La maquette dessinait trois sections. Deux ne peuvent pas être servies :

| section | ce qui manque |
|---|---|
| l'atelier | `/atelier/manifeste` exige `LireLAtelier`, qu'un administrateur n'a pas forcément |
| les identités | `GET /identites` ne rend que celles **du porteur du jeton** |

Les dessiner vides aurait promis ce qui n'existe pas.

### Ce qui reste ouvert

- la route backend doit traverser `device → dev → beta-test → app-store`
  avant d'exister en production — le site l'appellera dans le vide jusque-là ;
- `ONT_DROITS` est **vide** sur la Lambda (`var.ont_droits` a `default = ""`).
  Le geste appartient à l'auteur, et il n'aura à le faire qu'une fois les deux
  droits connus du déploiement ;
- la vue **autorisée** de `/admin` n'est vue par aucun automate :
  `verifier-composition.py` tourne sans session, donc il ne contrôle que la
  vue de refus. C'est précisément la moitié qui porte des données de lecteurs.

## 9 décembre 2026, tard — « ça arrive très souvent » était systématique

L'auteur, sur une capture : « parfois ça plante, la popup s'en va, je peux pas
me log et **ça arrive très souvent** ».

La réponse était dans sa barre d'adresse : **`127.0.0.1`**.

### La connexion ne peut pas aboutir en local, par construction

`adresse_de_retour()` vaut `ORIGINE + /fr/compte/retour`, soit
`https://ontbible.com/…` — l'adresse enregistrée chez les trois fournisseurs,
et qu'on **ne peut pas faire varier par hôte** : chacun la recompare à
l'octet au moment de l'échange.

```text
1  le cookie « ont_aller » est posé sur 127.0.0.1
2  le fournisseur reçoit redirect_uri = https://ontbible.com/…
3  il renvoie le lecteur sur ontbible.com — une autre origine
4  le cookie n'y existe pas → « cookie d'aller absent »
```

C'était **écrit dans le `CLAUDE.md` de ce dépôt** depuis le 2 octobre : « on
ne peut pas se connecter en local ». Rangé dans un document que les sessions
lisent, et pas sur la page que le lecteur regarde.

> ==Du texte exact, rangé là où celui qui en a besoin ne passe pas, ne vaut pas
> mieux qu'un texte absent — il vaut moins, parce qu'il donne à celui qui l'a
> écrit le sentiment d'avoir prévenu.==

### Ce qui coûtait n'était pas l'échec, c'était son allure

Rien à l'écran ne distinguait un échec **systématique** d'une panne passagère.
Une fenêtre de fournisseur qui se referme ressemble à un incident — donc on
réessaie, « très souvent », et chaque essai confirme qu'il y a un problème
sans jamais dire lequel.

> ==Un parcours qui ne peut pas aboutir ne doit pas commencer.==

En compilation debug — donc sous `cargo leptos watch`, jamais dans le binaire
déployé — la section Compte explique la contrainte et renvoie vers
`ontbible.com`, au lieu d'offrir deux boutons qui mènent dans le vide.

Le discriminant est le **profil de compilation** et non l'hôte observé : lire
`window.location` serait plus exact et coûterait un désaccord d'hydratation,
pour un cas que ce test couvre entièrement.

### Et ça explique un second mystère, déjà écrit ailleurs

Le §8 undecies notait que « Reprendre » n'était **jamais** visible sur un
serveur de développement, et en tirait la bonne leçon sans en chercher la
cause : *une fonctionnalité qu'aucun état local ne rend est du code écrit, pas
du code testé.* La cause est celle-ci, et elle vaut pour tout ce qui demande
un compte.

### Le garde-fou posé dans la foulée, et qui n'est pas dans ce dépôt

PRO-237 a mesuré que **Linear ignore 53 pull requests sur 60**, faute d'un
identifiant dans le titre, le corps ou le nom de branche. Les huit PR du soir
n'en portaient aucun.

Un hook `PreToolUse` sur `gh pr create` redemande désormais quand aucun des
trois ne nomme d'issue — il ne refuse rien, même forme que le garde de la
chaîne de promotion, parce qu'il existe de vraies PR sans issue.

Éprouvé sur six cas, **dont deux qui doivent le faire rougir**. Et il ne vaut
que sur cette machine : une PR ouverte depuis GitHub passe à côté.

## Le 10 décembre 2026 — la proposition d'ouvrir dans l'app devient un dialogue

L'auteur a filmé celle de Notion et demandé la même. Trois jets ont été
nécessaires, et les deux premiers étaient faux pour la même raison.

### Ce qu'il montrait n'était pas ce que je regardais

J'ai lu sa vidéo par le haut, j'y ai trouvé le bandeau « Open in the Notion
app » et j'ai conclu. C'était le **bandeau natif de Safari**, celui que
`apple-itunes-app` déclenche — personne ne le dessine, pas même Notion, et nous
l'avons déjà. Le dialogue qu'il voulait était en **bas** de la même image, et je
ne l'ai vu qu'au troisième passage.

> ==Un relevé qui s'arrête au premier élément qui ressemble à une réponse
> mesure l'endroit où l'on a cherché, pas ce qu'on cherchait.==

Puis j'ai posé ma bande **à la place** du bandeau d'Apple, en haut. Il a lu ça
comme un remplacement — et il avait raison de le lire ainsi, alors que
`tete.rs` l'émettait toujours.

> ==Deux propositions au même endroit ne se lisent pas comme deux : la seconde
> efface la première, et c'est celle qu'on n'a pas écrite qu'on croit perdue.==

### Les deux disent des choses différentes, d'où deux places

| | le bandeau d'Apple | le dialogue |
|---|---|---|
| son public | qui n'a **pas** l'app | qui l'a |
| où il mène | la fiche App Store | **ce passage**, par `ont://read/…` |
| ce qu'il retient | rien | le choix, si on coche |
| qui le dessine | Safari | nous |

### Trois choses que la forme de Notion apporte, et qu'un bandeau ne peut pas

- **une question**, pas une affirmation ;
- **une case à cocher**, donc une mémoire *choisie*. Avant, on décidait pour le
  lecteur qu'il ne serait plus interrogé ;
- **un repli vers l'installation**, qui ferme le seul cas désagréable du
  dessin : un `ont://` chez qui n'a pas l'app ne fait rien de visible sur iOS,
  et rend une page d'erreur sur Chrome Android. Il était signalé comme non
  résolu ; c'est la référence de l'auteur qui l'a résolu.

### Et le centrage ne passe pas par une translation

Le réflexe est `left-1/2 -translate-x-1/2`. Il casserait l'entrée : les
images-clés de `monter` animent `transform`, donc elles écrasent la translation
pendant toute la course — la carte partirait du bord gauche.

> ==Deux règles qui écrivent la même propriété ne se composent pas : la
> dernière gagne, et une animation gagne toujours.==

`inset-x-0` plus `mx-auto` centre par la mise en page et laisse `transform`
entier à l'animation. C'est le piège de `Bloc` et de `max-w-mesure`, rejoué un
étage plus bas.

### Ce que ça engage pour les deux autres dépôts

**Le site appelle maintenant `ont://read/<livre>/<unité>?v=…`.** Ce schéma est
porté par l'app ; un changement de sa forme là-bas casse ce bouton ici, et rien
ne le dirait — le navigateur n'a aucun moyen de savoir qu'un schéma n'a pas
abouti.

**Et le dialogue n'atteint aucun lecteur Android**, mesuré le même jour par la
session Android : `assetlinks.json` n'a pas de champ de chemin, donc les chemins
vivent dans le binaire installé, et le dernier téléversement Play date du
2 septembre 2026. **100 % du parc intercepte encore** tout `ontbible.com`.

> ==Chez Apple, le fichier servi décide ; chez Google, il ne fait qu'autoriser,
> et c'est le binaire qui décide.== La symétrie qu'on suppose entre les deux
> plateformes n'existe pas ici.

## Le 10 décembre 2026 — une balise robots par page, et une seule

Le site servait **deux** balises `robots` contradictoires sur huit pages, depuis
le 28 novembre. `Tete` en émet une pour toutes ; sept pages en ajoutaient une
seconde, juste après l'appel.

```text
<meta name="robots" content="index, follow, max-image-preview:large">
<meta name="robots" content="noindex, follow">
```

### Pourquoi personne ne l'a vu, et pourquoi ça comptait quand même

Le référencement n'en souffrait pas : Google retient la plus restrictive. Donc
les pages d'absence étaient bien retirées des index, et le défaut n'avait aucun
symptôme.

> ==Une garde qui tient par une règle d'arbitrage plutôt que par construction
> tient jusqu'au jour où quelqu'un lit la première valeur.== Un robot qui
> s'arrête à la première, un outil d'audit, un relevé à la main : trois
> lecteurs pour qui la page disait l'inverse de ce qu'on voulait.

Et il a été trouvé par une session voisine qui regardait `/admin` — la
huitième page. Elle l'a relevé sur la sienne ; il était partout.

### Le correctif est structurel, pas une correction de sept pages

`Tete` prend un `hors_index`, et c'est lui qui choisit la balise. Les sept
pages passent le drapeau et n'écrivent plus rien — leur justification remonte
au-dessus de l'appel, elle ne se perd pas.

`seule_tete_ecrit_la_balise_robots` parcourt tout `src/` et refuse qu'un autre
fichier en émette une. **Éprouvée dans les deux sens** : injection d'une balise
dans `livre.rs`, échec qui nomme le fichier, retrait, vert.

Elle porte un plancher — `vus > 30` — parce qu'un relevé qui ne parcourt rien
rend vert. C'est la faute du §8 terdecies, un étage plus bas.

### Et la mesure du témoin a menti trois fois avant de dire vrai

La première injection n'a rien modifié : le `replace` visait une ancre absente
du fichier, **sans assertion**. La garde a donc passé, et ce vert se lisait
comme une preuve.

> ==Un `replace` sans assertion ne modifie rien et ne le dit pas. L'épreuve qui
> suit mesure alors le fichier d'origine, et son vert se lit comme une
> réussite.==

C'est la troisième fois de la nuit, dont une sur du code livré. La parade est
celle qu'on connaît : la chaîne cherchée et la chaîne affirmée sont la même, et
l'on vérifie par `git diff`, jamais par le vert des épreuves.

### `/admin` pose sa propre politique de cache

Le site entier est en `no-cache`, avec sa raison : il autorise le bouton
« précédent » et n'exige qu'une révalidation. Ce qu'il autorise aussi, c'est
qu'un intermédiaire garde le **corps** — ce qui ne convient pas à une page qui
rend qui porte quel droit.

Elle pose `private, no-store` par `ResponseOptions`. Le filtre global rendait
déjà la main devant un `cache-control` existant : c'est sa première ligne,
écrite pour une autre raison, et elle n'a pas bougé.

> ==Une règle générale avec sa raison ne se change pas pour une page : la page
> pose la sienne, et la règle générale s'efface devant elle.==

Mesuré sur le serveur local — `/admin` rend `private, no-store`, les autres le
`no-store` du mode debug, et les trois une seule balise.

## Le 10 décembre 2026 — la forme de l'app s'engendre, comme ses couleurs

L'auteur a mis la webapp à côté de celle de Notion : « aussi soignée que leur
app macOS, elle-même aussi soignée que leur app iOS ». Chez nous, le Mac
commençait à casser, et le site plus encore. Notion y arrive **par
construction** : un seul moteur de rendu partout. Nous en avons trois — SwiftUI
iOS, SwiftUI adapté au Mac, Leptos et CSS —, donc l'égalité ne tient que par
portage, et un portage est une photo : l'original continue de vivre.

Mesuré au simulateur, même écran, même thème : **quatorze écarts** entre l'app
iOS et la webapp, dont sept typographiques. Tous portés à la main en septembre,
puis figés.

### Ce qui a changé

`scripts/jetons-de-l-app` ne lit plus seulement `ONTColors`. Il résout chaque
`Font` de `ONTTypography` en `CTFont` — famille, coupe, taille, rôle de couleur
— et lit `ONTRadius`, `ONTLayout`, `ONTSpacing`. `style/jetons.css` porte
désormais la forme, et la webapp la lit : titres en Jost 600, rangées de liste
en police système, glose droite, barre de lecture avec sa flèche de retour.

Trois choses qu'on ne devine pas :

- **`resolve(in:)` arrondit au point entier.** Demandée à 30,6, une fonte
  revient à 31. On interroge donc l'app au corps 100 : la taille rendue *est*
  le rapport.
- **Un rôle de couleur se reconnaît dans les quatre thèmes, jamais dans un
  seul.** En parchemin, `ink` et `inkStrong` sont égaux ; le premier relevé
  rendait `ink` pour le titre d'unité.
- **Les listes de l'app sont en police système, pas en Jost.** Les tailles
  d'iOS (`headline`, `caption`…) ne se lisent pas sur macOS, qui rend les
  siennes : elles sont gelées dans `porter-les-jetons.py`, avec leur source —
  des constantes d'Apple, pas des décisions de l'app.

> ==Un portage à la main est une photo ; l'original continue de vivre.==

### Un jeton peut être mort

`ONTTypography.heading` déclare Jost demi-gras en `brandInk`. L'écran montrait
du Literata en encre : `ONTTextRenderer.compose` pose sa fonte et sa couleur
**sur chaque morceau**, et un attribut de morceau passe devant le `.font()` du
`Text` qui l'entoure. **Arbitré par l'auteur** : l'intention gagne. Le correctif
est dans le couloir d'ONT iOS/iPadOS ; le site suit déjà le jeton.

> ==Lire les jetons ne suffit pas : il faut les comparer à l'écran, parce
> qu'un jeton peut ne rien peindre.==

### Ce que ça engage pour les deux autres dépôts

**Pour l'app : ces symboles ont maintenant un lecteur de plus.** Renommer
`ONTTypography`, l'un de ses treize styles, `ONTRadius`, `ONTLayout`,
`ONTSpacing`, ou déplacer `app/Resources/Fonts`, casse le portage du site — et
la CI de l'app ne le verra pas, l'extracteur n'y tournant pas. L'extracteur
demande aussi **macOS 26** (`Font.resolve(in:)`).

**L'alignement du Mac sur iOS est ouvert**, à la demande de l'auteur, après les
animations de navigation. Premier écart relevé : `.insetGrouped` n'existe pas
sur macOS, donc la liste groupée y est à reconstruire, pas à choisir.

**Pour le vault : rien.** Aucun format de sortie ni contenu touché — constaté,
pas supposé.

### Deux instruments qui mentaient

- `scripts/comparer-a-l-app.py` sert une copie de la page sous `/banc-….html`.
  Le routeur ne connaît pas cette adresse : **la page ne s'hydrate pas**, et
  tout ce que le navigateur ajoute après coup — « aA », les réglages —
  manque de la planche. On a cru le bouton absent ; il était là.
- `scripts/sim.sh` et `verifier-composition.py` visent le port 3000 en dur. À
  deux sessions sur deux worktrees, la seconde mesure **le serveur de
  l'autre**.

> ==Un banc qui n'hydrate pas compare un rendu serveur à une app vivante.==

## Le 10 décembre 2026 — une case qui se lisait cochée, et une barre volée

Signalé par la session de typographie, capture à l'appui : dans le dialogue
d'ouverture, « Toujours ouvrir dans l'app » s'affichait en **carré sombre
plein** sur iPhone. Elle n'était pas cochée, et elle se lisait comme si elle
l'était — le pire des deux états.

### `accent-color` n'est pas un style

Elle ne colore une case que là où le navigateur veut bien. **Safari sur iOS
l'ignore** et rend la sienne, qui est un carré sombre — illisible sur
parchemin.

> ==Une propriété qui ne fait qu'« influencer » un rendu natif n'est pas un
> style : c'est une suggestion, et un navigateur a le droit de ne pas
> l'entendre.==

`appearance-none` retire le rendu natif, donc il n'y a plus rien à suggérer :
la boîte est une bordure et un fond, tous deux du thème. La coche est un
**frère** et non un pseudo-élément — un `<input>` est un élément remplacé, où
`::after` n'est pas garanti —, révélée par `peer-checked`.

### Le banc a trouvé le second défaut, que personne ne cherchait

```text
premier lien : /fr/webapp/qahal
  ✗ VOLÉ — le clic ne l'atteint pas
```

Le dialogue est en `z-50`, la barre d'onglets en `z-40`, tous deux en bas :
posé à `bottom-4`, il **recouvrait les cinq onglets**.

> ==Une proposition qu'on peut refuser ne doit pas désactiver ce qu'on
> refuserait pour.== Le lecteur à qui l'on demande s'il veut partir doit
> pouvoir faire autre chose que répondre.

`bottom-24` est le retrait que le contenu s'accorde déjà sous la barre, et il
retombe à `bottom-4` au-delà de `lg`, où la barre devient latérale.

### Trois captures avant d'en obtenir une du site

Les deux premières ne montraient pas ce que le serveur rendait, pour deux
raisons différentes — et c'est le motif de la nuit, pris deux fois de plus.

- **`simctl openurl` sur une adresse déjà ouverte** peut se contenter de
  remettre l'onglet au premier plan. On photographie alors l'état d'avant,
  avec un horodatage neuf. Le témoin qui l'a trahi n'est pas la case : c'est
  la **barre d'onglets absente** d'une capture et présente de l'autre ;
- **une réponse était enregistrée** sur `127.0.0.1:3000`, donc le dialogue ne
  s'affichait plus du tout. Le défaut est pourtant « Demande » : quelqu'un
  avait cliqué, et rien ne dit qui.

==Une préférence enregistrée explique presque tout, et l'on ne sait pas qui
l'a écrite.== D'où `?neuf=1` du banc du pointeur, qui vide le profil avant de
charger — c'est le seul moyen de distinguer un choix du lecteur de quelque
chose que le site écrit tout seul.

Et il a fallu lire les sélecteurs de la feuille servie — `.appearance-none`,
`.checked\:bg-marque-encre:checked`, `.peer-checked\:opacity-100` — pour
savoir que le correctif était là **avant** d'accuser Safari de l'ignorer.
Trois mesures contre une image : quand elles se contredisent, elles ne portent
pas sur le même objet.

## Le 10 décembre 2026 — le site suit la taille du texte d'iOS

L'app suit le Dynamic Type ; le site l'ignorait. Le `CLAUDE.md` du site le
disait impossible : « sur le web il n'y a pas d'équivalent système qui
remonte ». **Mesuré au simulateur, c'est faux pour Safari sur iOS** :

```text
réglage « Taille du texte »     font: -apple-system-body
par défaut (Large)              17 px
plus grand cran ordinaire        23 px
plus grand cran d'accessibilité  53 px
```

La racine du site prend le **rapport** à 17 sur ses 16 px : au défaut il vaut
1, et rien ne bouge d'un pixel ; au-delà, tout grandit comme dans l'app, et le
curseur du corps s'y multiplie comme il se multiplie au Dynamic Type là-bas.

**Sur écran tactile seulement.** Le Safari du Mac comprend la même valeur et y
rend 13 px : sans la garde, le site rétrécirait d'un quart sur tous les Mac.
Une épreuve tient la garde, et elle a été vue rougir sans elle.

> ==Une impossibilité qu'on se transmet entre sessions doit être datée ou
> revérifiée.==

**Pour l'app et pour le vault : rien.** Aucun format, aucune donnée, aucun
symbole de l'app touché — constaté, pas supposé. Ce que l'app peut en retenir :
le site et elle répondent désormais au même réglage du lecteur.

### Et le pli des rayons prend le ressort du Mac

Demandé dans la même nuit : le pli d'un rayon de la barre latérale (« Kenesset »)
prend le geste de `BarreLateraleONT` et de `CarteDeRayon`. Le CSS n'ayant pas
de ressort, `linear()` reçoit **la réponse échantillonnée** de
`ONTMouvement.ressort` et `.pop` — mesuré au banc : le chevron dépasse de 2,8°
et revient, exactement les 3,1 % du ressort de l'app.

**Pour l'app : ces deux ressorts ont maintenant un lecteur de plus.** Les
retoucher dans `ONTMouvement.swift` ne se reportera pas tout seul : les
courbes du site sont calculées depuis leurs deux paramètres, écrits dans le
commentaire de `style/main.css`.

### Et la Bible de la webapp déplie, comme l'app

Le `CLAUDE.md` du site écrivait que « l'app navigue en quatre temps — la Bible,
une partie, un livre, une unité ». **Le code de l'app dit le contraire** :
`BibleTab.swift`, branche iOS, déplie chaque partie sur place par un
`DisclosureGroup`. La webapp ouvrait donc une page de plus là où l'app n'en
ouvre pas. Elle déplie désormais, sur les ressorts de l'app ; `/partie/…`
reste servie pour les liens déjà partagés.

Et une capture l'avait fait croire : les `>` à droite de « Torah 1/6 » sont des
témoins de dépliement, pas des liens. ==Une image dit ce qu'on voit, pas ce que
le geste fait== — c'est le code qui le dit.

**Pour l'app : décision de l'auteur transmise à ONT iOS/iPadOS** — le
`DisclosureGroup` d'iOS prend le ressort et la cascade du Mac.

## Le 10 décembre 2026 — « Vous », comme l'app

L'auteur a demandé que la page « Vous » de la webapp soit **exactement**
l'onglet Vous de l'app iOS, refaite de zéro, et que rien n'y reste de l'ancienne
sauf le choix de l'habillage. Elle suit `YouTab.swift` section par section —
Compte, Lecture, Le Corpus, les chiffres, Crédits —, avec ses mots ; les
rangées à chevron ouvrent un écran à elles, comme ses `NavigationLink`
(`/compte/surlignages`, `/compte/profil`). L'édition garde sa page.

Trois écarts, arbitrés par l'auteur : pas de Notifications (le site n'en envoie
pas), pas d'Options de partage (l'image n'a pas de réglages ici), et
l'habillage dans sa propre section.

**Pour l'app : un crédit est faux.** `YouTab` écrit « Titres — Frank Ruhl
Libre » ; ses titres sont en Jost depuis août (`ONTFonts.display`). Le site écrit
Jost, et l'écart est signalé à ONT iOS/iPadOS.

## Le 10 décembre 2026 — la barre latérale portée depuis l'iPad

L'auteur a mis l'app iPad et la webapp installée côte à côte, en paysage, et
tranché d'un mot : « regarde les sidebar, c'est pas les mêmes du tout ».

### Ce que le Swift dit, et que l'œil ne disait pas

La ligne choisie n'emploie **pas** l'accent :

```swift
if choisie { return ONTColors.brandInk(theme.mode) }   // le fond
choisie ? ONTColors.onBrand(theme.mode) : theme.ink    // le texte
```

Le site peignait un voile d'accent à 15 % cerclé d'un filet. C'est une
pastille ; l'app pose une **capsule pleine**.

> ==Un état qui se dit par un voile se lit comme un survol ; un état qui se dit
> par un aplat se lit comme un choix.==

Le jeton manquait, et `main.css` avait prévu ce jour : *« le jour où un
troisième demande le texte plein, il se prend dans `jetons.css`, qui l'a
déjà »*. `--color-sur-marque` est ce troisième emploi.

### L'icône dorée est une règle d'iPad, pas une règle de l'app

`BarreLateraleONT.swift` met `.foregroundStyle(encre)` sur le `HStack` entier :
sur **Mac**, l'icône et le libellé partagent la couleur. Sur **iPad**,
`.sidebarAdaptable` peint le symbole avec la teinte de l'app et le libellé en
encre — c'est ce que montre la capture, et c'est ce qu'on a reproduit.

> ==Lire le code d'une plateforme pour en déduire le rendu d'une autre donne
> une réponse exacte à la mauvaise question.== Le fichier lu est celui du Mac ;
> la comparaison portait sur l'iPad.

### Une mesure relayée, vérifiée, et fausse

Le relevé reçu annonçait « texte des lignes nettement plus grand dans l'app,
de l'ordre de 17 pt contre ~14 px ». Mesuré dans la feuille servie :

```text
--text-sm = 1rem = 16 px
```

L'écart vaut **un pixel**, pas trois points. La taille n'a pas bougé.

### Ce qui reste

Le **repli**. Sur iPad, la barre ne glisse pas hors de l'écran : elle se
métamorphose en capsule d'onglets flottante en haut, et la liste se recentre
**pendant** la transformation, pas après — le tout en deux dixièmes de
seconde. C'est `TabView(.sidebarAdaptable)` : un composant, deux formes, et un
bouton qui bascule.

La webapp n'a que la forme dépliée, et aucun bouton. Les ressorts de l'app
sont désormais dans la feuille (`--ont-ressort`, `--ont-pop`), échantillonnés
depuis `ONTMouvement`.

## Le 10 décembre 2026 — la barre se replie, et un instrument pour les couleurs

### Le repli

`TabView(.sidebarAdaptable)` est **un composant à deux formes** : la barre
dépliée, ou une capsule d'onglets flottante. Le site n'avait que la première.

- `interface/repli.rs` — l'état, sous `ont.barre`, une clé à part. Le repli ne
  change rien à *ce qu'on lit*, seulement à la place pour le lire ; et des
  réglages se perdent sans conséquence, une disposition se perd une fois ;
- `--barre-laterale` — un seul nombre là où `16.5rem` était écrit **trois
  fois**, dans la barre, le gabarit de page et le pied.

> ==Un nombre répété dans trois fichiers n'est pas une constante, c'est trois
> constantes qui se ressemblent aujourd'hui.==

L'attribut `data-barre` va sur la **racine**, pas sur la barre : le gabarit et
le pied lisent un creux, jamais un état, et ne connaissent pas `Repli`. Il se
retire en quittant la liseuse, comme la peau et la fonte.

**Et la marque a quitté la tête de la barre.** L'app n'en porte aucune ; ce
qu'elle faisait ici — la porte vers l'édition — est fait par le pied du site
depuis octobre. À sa place, le bouton de repli, là où l'app le met.

### L'instrument des couleurs

L'auteur a demandé de mesurer « la couleur de chaque composant de chaque
élément d'interface sans exception, et ça sur chaque page ».

`scripts/comparer-les-couleurs.py` prélève les deux captures au même point et
rend l'écart par canal. Sur une moyenne 3×3 : un pixel seul attrape un bord
adouci et rend une teinte que personne n'a posée.

Première mesure, sur Qahal :

```text
fond de page         #1B0D10  /  #1A0C10      1
carte du verset      #421B26  /  #441D28      2
carte « À venir »    #26171C  /  #211316      6  ✗
fond de la barre     #2A2128  /  #261117     17  ✗
```

**La rampe portée tient** — un ou deux points d'écart sur le fond et les
cartes. Ce qui diverge est ailleurs.

### Le défaut qui revient quatre fois, et qui est une règle

Mis côte à côte sur quatre pages, l'app peint **tout état choisi par un aplat
de marque à texte sombre** — `brandInk` / `onBrand`. Le site peint un voile.

```text
la ligne choisie de la barre    corrigé
le bouton « Partager »          pastille sombre
le bouton loupe                 cercle sombre
le segment choisi du lexique    capsule sombre
```

> ==Le même défaut à quatre endroits n'est pas quatre défauts : c'est une
> règle qui manquait.==

### Et ce que les captures ont montré sans qu'aucun nombre ne le dise

- la barre de l'app est **plus claire** que son contenu ; la nôtre était plus
  sombre. Le rapport était inversé, et c'est lui qui fait qu'une surface se
  lit comme détachée ;
- sa couleur exacte — 307° à 18 % de saturation — **n'est pas reproductible**
  et ne doit pas l'être : c'est la matière système de l'iPad, qui désature ce
  qu'elle floute, quand toute la rampe du site tient 343° ;
- le bord droit de la barre tombe à **25,6 %** de la largeur d'écran chez
  elle, **23,2 %** chez nous.

## 10 décembre 2026 — la forme de l'app s'engendre chez le site, et gagne un lecteur

Le site ne porte plus la typographie de l'app à la main : son extracteur
`scripts/jetons-de-l-app` résout désormais chaque `Font` d'`ONTTypography` en
`CTFont` — famille, coupe, taille, rôle de couleur — et lit `ONTRadius`,
`ONTLayout`, `ONTSpacing`. Le récit complet est chez lui ; voici ce que ça
engage **ici**.

### Ces symboles ont maintenant un lecteur de plus, et la CI ne le voit pas

Renommer `ONTTypography`, l'un de ses treize styles, `ONTRadius`, `ONTLayout`,
`ONTSpacing`, ou déplacer `app/Resources/Fonts`, **casse le portage du site**.
Rien ici ne rougira : l'extracteur ne tourne pas dans notre CI, et un symbole
Swift renommé proprement compile parfaitement.

> ==Un symbole lu de l'extérieur n'est plus un détail d'implémentation, et rien
> dans ce dépôt ne le dit.== C'est la même forme que `.github/scripts/`, dont
> `pommier` et `pinkha` sont devenus les lecteurs du dehors.

L'extracteur demande **macOS 26** (`Font.resolve(in:)`) : il ne tournera pas sur
une machine plus ancienne, et ce n'est pas un défaut de l'app.

### Le défaut que ce chantier a trouvé chez nous

`ONTTypography.heading` déclare Jost demi-gras en `brandInk`. L'écran montrait
du Literata en encre, depuis des semaines.

`ONTTextRenderer.compose` pose la fonte et la couleur **sur chaque morceau** —
`run.font = style.font`, `run.foregroundColor = style.color` — et un attribut
porté par un morceau d'`AttributedString` passe devant le `.font()` du `Text`
qui l'entoure. Les deux modificateurs de `ChapterView:1804` ne peignaient donc
rien.

**Arbitré par l'auteur : l'intention gagne**, l'intertitre sera Jost demi-gras.

**Et un balayage a trouvé un second cas**, suggéré par la session macOS :
`BlocDeFiche.swift:85` fait la même chose, sous cinq lignes de commentaire qui
expliquent un arbitrage à quatre branches sur `level` et `titresPleins` —
dont aucune n'a jamais été rendue.

> ==Un raisonnement soigné posé sur un modificateur mort est plus trompeur
> qu'un code sans commentaire : il atteste d'une intention, et le lecteur en
> déduit qu'elle s'applique.==

Le correctif descend donc dans `compose`, et non chez les appelants : deux
d'entre eux posent déjà le même geste inefficace, un troisième le posera. Le
style de fond doit servir de **défaut** que les nœuds raffinent, jamais d'une
peinture appliquée après coup — sans quoi la glose, l'hébreu et les termes
perdraient ce qui les distingue, et le texte s'afficherait, simplement
uniforme. L'épreuve va par deux : que le fond arrive, **et** qu'un nœud qui a
son propre style garde le sien.

### Deux pièges de mesure, puisqu'ils se répètent

- **Une capture non versionnée ne témoigne d'aucune branche.**
  `app/Captures/brut/` est dans `.gitignore` ; les captures du 3 décembre
  viennent de `brancher-les-drapeaux-de-la-vitrine`, et seul le reflog de cette
  machine pouvait le dire. Dans six mois, la question n'aura plus de réponse.
- **L'alignement du Mac sur iOS est ouvert** chez ONT MacOS, après ses
  animations. Premier écart relevé : `.insetGrouped` n'existe pas sur macOS,
  donc la liste groupée y est à **reconstruire**, pas à choisir.

## 10 décembre 2026 — deux chaînes Rust sur la machine, et le témoin qu'un `unlink` a éteint

**Le même piège a cassé l'app et le site le même jour, à quelques heures l'un
de l'autre.** Deux chaînes Rust cohabitent sur cette machine, et le `PATH`
décide laquelle répond :

    /opt/homebrew/bin             formule `rust` — aucune cible croisée
    /opt/homebrew/opt/rustup/bin  rustup — linux-gnu, wasm32, ios, ios-sim

| dépôt | la cible qui manquait | ce que l'outil a dit |
|---|---|---|
| `ONTBibleApp` | `aarch64-unknown-linux-gnu` | `can't find crate for 'std'` |
| `ONTBibleWebapp` | `wasm32-unknown-unknown` | « installez cette cible » — elle l'était |

> Un outil installé deux fois n'est pas redondant : c'est celui qui gagne le
> `PATH` qui décide, et il décide en silence.
>
> Un message d'erreur décrit l'état de l'outil qui parle, pas celui de la
> machine. *(formulation de la session du site)*

**Et le premier remède des deux côtés mesurait la déclaration, pas l'effet.**
Demander `rustup target list --installed` répond « la cible est là » pour une
chaîne dont le `rustc` n'est pas celui qui compilera. Vérifier la cible n'est
pas vérifier l'effet : la garde fait désormais **compiler** `fn main(){}` vers
la cible par chaque candidat, et retient le premier qui réussit.

### Ce qui est porté, et ce qui ne l'est pas

La règle de tri vit dans **`ONTBibleApp/scripts/choisir-la-chaine-rust.sh`**,
sourçable et **prenant la cible en argument** — précisément pour que le site
l'emploie sur `wasm32` sans la recopier. Elle mesure `rustc`.

**Elle ne couvre pas `cargo`**, et c'est l'écart qui compte pour le site :
`cargo leptos watch` échoue parce que `/opt/homebrew/bin/cargo` masque celui de
rustup. Un candidat `~/.cargo/bin` n'y répond pas non plus — ce dossier ne
porte que les sous-commandes, et il est **vide de `cargo` sur cette machine**.
Qui portera la garde là-bas aura à l'étendre, pas seulement à la copier.

### Le témoin a disparu le matin même où on le posait

`brew unlink rust` a retiré `/opt/homebrew/bin/rustc` — le bon geste,
`uninstall` étant refusé parce que `pommier` et `vm` déclarent
`depends_on "rust" => :build`. Mais c'était **le seul candidat qui échouait**,
donc la seule preuve locale que la boucle sait écarter.

> Éteindre une voie éteint ses contrôles, et l'extinction est muette.

D'où `eprouver-le-tri-de-la-chaine.sh`, qui **fabrique** ses candidats par
`ONT_CANDIDATS_CHAINE` au lieu de les attendre de la machine — et dont le
`rustc` de pacotille exige `--target` et un fichier source lisible, pour
mesurer le contrat plutôt que l'appel. Cinq épreuves, cinq mutations qui les
font rougir, une étape dans le job `tests`.

Si un `brew upgrade` relie la formule, `command -v rustc` repassera sur
`/opt/homebrew/bin` sans que personne le voie. Le déploiement s'en moque
désormais ; `cargo` lancé à la main, non.

### Et un piège de filtre, qui n'a rien de Rust

La session du site a écrit `~/.cargo/bin/cargo` pour contourner Homebrew, puis
filtré la sortie sur `^error` et lu « aucune erreur ». Le shell avait répondu
`no such file or directory`, qui ne commence pas par `error`.

> Un filtre qui ne connaît qu'une forme d'échec lit le silence comme un succès.

C'est la même famille que le filtre de `xcodebuild` documenté dans la skill
`simulateur-ont` : `grep -E "error:|BUILD"` noie `** BUILD SUCCEEDED **` sous
les variables `BUILD_DIR`. Ancrer en début de ligne, et lire jusqu'au bout.

## 10 décembre 2026, midi — un lemme dans les deux couches, et le contrôle qui manquait

**La session du site a trouvé ce que le pipeline ne disait pas.** En comparant
les deux fichiers qu'elle lit, elle a relevé un lemme présent dans l'un et
l'autre :

    glossary.json   160 lemmes
    shemot.json     220 lemmes
    en commun         1  →  moreh   (mêmes 63 blocs, strong « 4175 + 4176 »)

Deux numéros de Strong, donc deux mots que le vault a réunis sur une fiche :
מוֹרֶה « celui qui enseigne » et *Moreh*, le lieu d'Elon Moreh. Le titre seul
les distingue — « moreh » au glossaire, « Moreh » chez les Shemot.

| dépôt | ce que ça change |
|---|---|
| `ONTBibleApp` | le pipeline **rapporte** un recouvrement de corps identique et **refuse** le build si les corps diffèrent (PR #438) |
| `ONTBibleWebapp` | rien à porter : sa route unique dédoublonne déjà, le glossaire gagne, et `chaque_shem_du_corpus_a_sa_fiche` le garde |
| `ONTBibleTranslation` | **une question, pas une tâche** : scinder `moreh` en deux fiches ? Le rapport de build la pose à chaque construction |

> Un contrôle qui vérifie chaque élément contre l'ensemble ne voit jamais deux
> éléments qui se percutent entre eux.

`liens_morts` demande « ce lemme a-t-il une entrée ? », jamais « a-t-il **la
bonne** ? ». Le cas bénin — même corps — se rapporte ; le cas dangereux — un
lecteur qui touche un mot et reçoit l'autre sens — arrête le build.

### Ce que l'app et le site font du même mot, et ce n'est pas la même chose

L'arbitrage « le glossaire gagne » est écrit deux fois, dans le même sens :
`niveau_trois::Index::cible` côté app, le `HashSet` d'insertion côté site.
**Mais il ne joue pas au même endroit.** Dans l'app, il ne vaut qu'au niveau 3,
la translittération en prose ; le corps du texte mène au Shem — les deux nœuds
de `bereshit.json` sont `{"t":"shem","v":"Moreh"}`. Le site, avec une route
unique, ouvre le glossaire partout.

Même corps des deux côtés, donc le lecteur lit la même chose. Seul le titre
change de casse : « Moreh » dans l'app, « moreh » sur le site. Le site décide
s'il veut une exception ; rien ne l'y oblige.

Et le glossaire de `moreh` est dans les `unusedEntries` du manifeste : aucune
occurrence balisée. Le recouvrement était **inerte d'un côté**, ce qui explique
qu'il ait tenu sans que personne le voie.

## 10 décembre 2026 — un droit qui suivait déjà la personne, et l'écran qui disait le contraire

**Demande de l'auteur, mot pour mot :** « je veux que le nom soit changé
dynamiquement si la personne change de nom ». Il venait de voir `/admin` en
production, connecté, avec ses deux lignes :

    edcd7cb1-… = atelier,administration     désigne un compte : oui
    @gloiiire_ = atelier,administration     désigne un compte : oui

La session du site a proposé un mécanisme pour que le droit tienne au
renommage : **épingler** la liaison `@nom → compte` à sa première résolution,
en écriture conditionnelle, et lire ensuite la liaison au lieu du porteur.

**La proposition reposait sur une prémisse fausse, et la mesure l'a dit :**
« Gloire se renomme → il perd le droit ». Il ne le perd pas. `Registre::de`
(`backend/src/domain/droits.rs`) fait l'**union** des deux désignations, et sa
ligne `Sujet::Identifiant` est résolue par le `sub` du jeton, qui ne bouge
jamais. Deux épreuves le tenaient déjà — `les_deux_designations_s_additionnent`
et `un_nom_etranger_ne_porte_aucun_droit`.

> ==Un défaut d'affichage et un défaut d'autorisation se racontent avec la même
> phrase.== « Il perd son droit en se renommant » décrivait exactement ce que
> l'écran montrait, et exactement l'inverse de ce que le code faisait.

### Ce que le renommage dégrade vraiment

| la ligne | après un renommage |
|---|---|
| `edcd7cb1-…` | droit **intact** — mais sous un UUID illisible |
| `@gloiiire_` | `designe: false`, sur une ligne qui *était* la sienne |

Rien n'est cassé ; tout est simplement devenu indéchiffrable. D'où un champ
additif, et rien de plus : `nom_actuel`, le nom d'usage que porte **aujourd'hui**
le compte que ce sujet désigne — le `nom_dusage` du profil pour une ligne
`Identifiant`, et **toujours `null`** pour une ligne `NomDUsage`, où la réponse
serait le sujet lui-même.

L'écran peut alors lire `edcd7cb1-… @yannis` sur la ligne vivante, et laisser la
seconde dire vrai : elle ne désigne plus personne, elle est du poids mort à
retirer au prochain `terraform apply`.

### Pourquoi l'épinglage a été écarté

1. **Inutile** — l'union ci-dessus fait déjà tenir le droit.
2. **Il fige une erreur transitoire.** Aujourd'hui, un nom porté un instant par
   le mauvais compte donne un droit faux *pendant* qu'il le porte, et juste de
   nouveau après. Épinglé, une seule requête dans cette fenêtre le soude pour
   toujours — et `ONT_DROITS` continue d'afficher `@gloiiire_`, donc **rien ne
   montre à qui le droit est réellement allé**.
3. **Il ouvre le chemin que `droits.rs` ferme en raison** : « aucun chemin par
   lequel un droit s'obtiendrait à l'exécution ». L'épinglage n'accorde aucun
   droit neuf, mais il choisit son **porteur** à l'exécution — par une course
   plutôt que par un déploiement.
4. **Il met une écriture sur le chemin d'autorisation.** `porte()` est pure et
   synchrone sur une valeur lue une fois au démarrage ; `autoriser()` l'appelle
   à chaque requête gardée. Le pin serait payé par un `/sync` ordinaire.

> ==Figer la bonne réponse et figer la mauvaise coûtent le même geste.== Un
> mécanisme qui rend un état permanent doit se juger sur l'état qu'on ne voulait
> pas, pas sur celui qu'on visait.

Et l'épinglage **au démarrage** ne sauve pas la proposition : `interface/mod.rs`
l'écrit déjà — « le registre est lu avant qu'aucun profil n'existe, et un nom
d'usage peut être choisi des mois plus tard ».

Le champ `compte` demandé par le site a été refusé pour la même raison d'origine,
écrite sur la route : résoudre un `@nom` vers l'UUID de son porteur divulguerait
une donnée que le lecteur n'avait pas. Pour une ligne `Identifiant`, l'UUID *est*
le sujet — le site l'a déjà.

### Mon épreuve passait au vert sans rien mesurer

Elle déclarait `@ancien-nom`. Or `NomDUsage::lire` **refuse le tiret**
(`SigneInterdit`), et `designe` rend `Some(false)` pour un nom *invalide*
exactement comme pour un nom *libre*. L'assertion ne disait donc plus « il s'est
renommé », elle disait « ce nom ne peut pas exister ».

> ==Deux causes qui rendent la même valeur rendent l'épreuve muette sur celle
> qu'elle visait.== C'est la forme de `designe` à trois états, retournée contre
> qui l'écrit : le `null` y a été séparé du `false` pour cette raison même, et
> le `false` garde encore deux sens.

Corrigé en `@ancien_nom`. Les deux épreuves ont ensuite été **retournées contre
un code muté** : `Identifiant => None` fait rougir la première, `NomDUsage(n) =>
Some(n)` la seconde.

### Ce qui traverse, et à qui

| dépôt | ce qui le concerne |
|---|---|
| `ONTBibleApp` | le champ, ses épreuves, et le refus écrit en tête de route |
| `ONTBibleWebapp` | `nom_actuel` en `Option<String>`, `#[serde(default)]` — additif, le site déployé continue de lire |
| `ONTBibleTranslation` | rien |

**Et rien de tout ça n'est en ligne.** Le backend ne se déploie que sur un push
vers `app-store` ; la chaîne `dev → beta-test → app-store` appartient à la
session iOS et attend la décision de l'auteur. Le site ne doit donc pas promettre
le champ à l'écran avant cette promotion.

### Ce que le site en a fait — et la section « Administrer »

**#199** lit `nom_actuel` en `Option<String>` avec `#[serde(default)]`, et
l'affiche sous l'identifiant : « aujourd'hui @nom ». La ligne `@nom` n'est pas
recollée à l'autre — après un renommage, elle garde son « désigne un compte :
non », qui dit vrai. Tant que le backend ne sert pas le champ, rien ne change à
l'écran.

**#200**, demandée dans la même heure : une section « Administrer » juste
au-dessus de « Compte », dans la page Vous de la webapp, **seulement** pour un
compte qui porte la clé `administration`. Le site lit `GET /droits` par son
serveur, jeton dans le cookie `HttpOnly`.

Elle rend `false` sur toute panne — l'inverse du registre, et pour une raison :

> ==On ne vient pas chercher une section qu'on ne voit pas ; son absence n'a pas
> à se justifier.== Une erreur sur la page de presque tous les comptes, pour une
> entrée que presque aucun ne verra, serait une panne fabriquée.

Ce n'est pas une garde : `/admin` revérifie le droit chez le backend à chaque
chargement. La section de l'app est demandée à la session iOS, et c'est l'app
qui fixe les libellés.

## 10 décembre 2026 — les adresses du site passent à l'anglais, et /en/ s'annonce

**Décision de l'auteur, au sélecteur :** les adresses en anglais, pages
comprises ; tous les identifiants Rust en anglais, tout de suite ; `/en/`
fonctionnel, avec **l'interface en anglais et le corpus en français** —
aucune traduction anglaise de l'ONT n'existe ; les pages de prose, il les
traduira lui-même.

**Fait côté site** (branche `adresses-en-anglais`) : `liseuse → reader`,
`lexique → lexicon`, `compte → account`, `rechercher → search`, `partie →
part`, `le-pourquoi → why`, `confidentialite → privacy`… et les 19 fonctions
serveur. Les noms du corpus ne bougent pas.

> ==Une adresse qu'on a servie une heure doit être renvoyée pour toujours.==
> Chaque adresse française mène à sa forme anglaise en **un** 308 — les trois
> âges d'avant compris : `/fr/lire/…?v=1-3` arrive directement sur
> `/fr/reader/bible/…?v=1-3`.

**Ce que ça demande aux voisins :**

| | qui | quand |
|---|---|---|
| le Router lit `reader` et `en` | iOS (`Router.swift`), Android (`LienProfond.kt`) | une PR à part, annoncée |
| les liens de partage passent à `/fr/reader/…` | iOS, **dans la même version** | sinon une version plus ancienne recevrait des liens qu'elle ne lit pas |
| la nouvelle adresse de retour OAuth | l'auteur, chez Google et GitHub | avant de déplacer `/fr/compte/retour` |

**Et une correction, venue de la session iOS, vérifiée dans le code :** cette
entrée annonçait d'abord que l'AASA « déclarerait `/fr/reader/*` quand la
version qui route serait en vente ». Elle ne réclame **aucun** chemin depuis le
9 décembre — `association::CHEMINS` est vide, et l'épreuve exige qu'aucune
adresse de lecture n'ouvre l'app. Y ajouter `/fr/reader/*` renverserait cette
décision ; ce serait une question pour l'auteur, pas une suite de ce chantier.

> ==J'ai décrit le fichier de mémoire au lieu de le lire.== La constante
> tient en une ligne, et elle disait le contraire.

**Un défaut trouvé en le faisant, et il vaut pour toute table de
traduction :** la première version traduisait tout segment qui ressemblait à
un mot de la table. Une unité nommée `compte` sous `bible/` serait devenue
`account`. La traduction porte désormais sur les **segments de structure**
seulement, et sur des **paires** connues au quatrième rang.

> ==Une table qui traduit des mots ne doit pas toucher aux noms.== Un mot
> désigne une fonction du site ; un nom désigne une chose du corpus — et la
> forme d'une chaîne ne dit pas laquelle des deux elle est.

## 10 décembre 2026 — le site passe à l'anglais dans son code

**Décision de l'auteur :** « le code s'écrit toujours en anglais », et ce dépôt
n'y fait pas exception. 1 305 identifiants, 80 fichiers, 136 noms CSS, 22 jetons
de thème et les propriétés `--ont-*` ; les tables sont dans `docs/renaming/`.

**Ce que ça change pour les voisins : rien sur le fil.** Les champs et variantes
sérialisés gardent leur forme par `#[serde(rename)]` — le JSON que le site envoie
au backend, celui qu'il lit dans `dist/`, ce qu'il garde dans le navigateur. Les
noms du schéma du pipeline (`ont::schema`) ne sont pas touchés : ils sont à
ONTBibleApp.

**Ce qui l'a rendu sûr, et qui vaut pour tout renommage de cette taille :**

- un **outil rejouable** plutôt qu'une branche longue : la table, le script,
  et quatre retouches écrites en code — rejoué en une commande sur le `main` du
  moment, pendant un gel de quelques minutes ;
- les **gardes qui lisent le code comme du texte** cherchent des noms dans des
  chaînes (`"<Tete"`, `lemme="`) : elles ont rougi, et c'est ce qu'on voulait.
  Une seule a demandé de réfléchir — `"<Head"` attrape aussi `<Header`, là où
  `"<Tete"` n'avait pas de voisin ;
- le **pixel** comme dernier juge : 28 paires identiques. Les trois écarts vus
  en chemin venaient tous de la capture — une animation d'ouverture, un
  simulateur supprimé par un ménage — et aucun du renommage.

> ==Un mot de l'interface peut être un nom de classe, et l'inverse.== « liseuse »,
> « attente », « seuil » sont les deux à la fois : on ne les renomme que là où
> ils sont une classe, jamais dans une phrase.

## 10 décembre 2026, après-midi — Android ouvre l'administration, et ferme la course qu'elle aurait ouverte

PR #441, le pendant Android de #440. Sur deux décisions de Gloire relayées par
iOS avec ses mots : une section « Administration » au-dessus de « Compte » pour
qui porte le droit `administration`, et l'onglet « Vous » qui devient « Compte »
— « compte en FR, account en EN ».

### Un deuxième appelant authentifié rend une course atteignable

Le backend fait tourner le jeton long : chacun ne sert qu'une fois
(`consume_refresh`). Android efface le coffre sur un rafraîchissement refusé.
Tant que `/sync` était le seul appelant authentifié, rien ne se croisait ;
`/droits` en ajoute un second, lancé à l'ouverture de l'onglet pendant que la
synchronisation de lancement tourne peut-être encore.

```
synchronisation : R → accepté, R2 écrit
onglet Compte   : R → refusé → effacer()   ← emporte R2 avec lui
```

`ServiceDeCompte.jetonValide()` est devenu l'unique chemin, sous verrou, avec
une seconde lecture sous le verrou. Retiré, l'épreuve répond
`expected:<1> but was:<2>`.

> ==Un défaut de concurrence n'existe pas tant qu'il n'y a qu'un appelant.== Il
> naît du deuxième, dans un commit qui ne touche pas au code fautif.

**L'état des trois clients, ce jour :**

| client | un seul rafraîchissement à la fois | ce qu'un refus coûte |
|---|---|---|
| iOS | oui — `refreshTask` dans `APIClient.jetonValide()` | — |
| Android | **oui depuis #441** — verrou dans `ServiceDeCompte` | effaçait le coffre : déconnexion |
| site | **non, et nommé** dans `src/api.rs` : borné à un par requête, pas entre requêtes parallèles | la requête se comporte « sans compte » |

Le site ne peut pas le réparer comme les deux apps : elles sont **un processus**,
où un verrou suffit ; lui sert des requêtes concurrentes sans mémoire partagée
entre elles. Ce n'est pas un retard, c'est une autre forme du problème.

### La langue par défaut est l'anglais, sur les deux apps

Première localisation d'Android : vingt clés, celles du catalogue iOS au mot
près. Pour une langue tierce, Gloire a choisi l'anglais — « comme iOS » —, en
sachant que le reste de l'app est encore écrit en français : un téléphone
allemand voit « Account » au-dessus d'écrans en français. Sa note : « chacun sa
langue ».

Sur Android, ça **inverse** le défaut habituel : `values/` porte l'anglais, et
le français vit dans `values-fr/`. Vérifié à l'écran : `en-US` → Account,
`fr-FR` → Compte, `de-DE` → Account.

### Trois rôles de couleur que seul iOS avait

Succès, danger, avertissement, portés de `ONTGamme.swift` **en flottants**, au
bit près — une conversion hexadécimale arrondit, et deux plateformes qui
prétendent la même teinte à un cran près ne la portent plus. iOS les avait
vérifiés sur deux fonds ; Android a quatre peaux, et `ContrastesTest` les
éprouve toutes, **page et carte** — c'est dans une carte qu'ils s'affichent.
Le plus bas : 4,64:1.

### Ce qui n'a pas été vu

La section et l'écran du registre exigent une session qui porte le droit
`administration` ; l'émulateur n'en a pas. Ils sont gardés par leurs épreuves,
pas par un regard.

### Le même défaut, un cran plus loin — trouvé par iOS en portant le premier

En portant la course chez elle, la session iOS a trouvé autre chose : son
chemin unique de renouvellement **jetait la session sur toute erreur**, réseau
coupé compris. Elle a demandé à Android de vérifier si « refus » voulait bien
dire 401 dans son code, et pas « exception ».

Il ne le voulait pas. `poster` rendait `null` sur toute exception **et** sur
tout statut autre que 200, et le rafraîchissement effaçait le coffre sur ce
`null`. Un lecteur qui ouvrait l'app **hors ligne**, jeton d'accès expiré, était
déconnecté par la synchronisation de lancement.

Ce qu'est un refus, lu côté backend et non supposé : `consume_refresh` rend
`SessionInvalid` → **401** ; une panne de la base rend `Storage` → **500**.
`poster` rend désormais trois issues — reçue, statut, coupure — et **seul un
401 efface**. Le même aplatissement faisait annoncer « connexion refusée » à
un lecteur simplement hors ligne ; il lit maintenant « injoignable ».

`RefusOuCoupureTest`, écrite avant le correctif et lancée contre l'ancien
code : trois rouges (coupure, 500, connexion hors ligne), deux verts — dont le
témoin inverse, un 401 efface toujours.

> ==Une coupure réseau ne dit rien de ce qu'elle empêche de savoir.== (iOS)
>
> Et un type qui fusionne deux issues ne peut pas être lu par l'appelant comme
> deux. `SessionDto?` disait « refusé » et « injoignable » avec le même `null`.

### Et la dernière fusion de la famille : un `null` qui disait deux choses — PRO-265

`jetonValide()` rendait `null` pour « pas de session » comme pour « réseau
coupé ». Hors ligne avec un jeton expiré, le registre lisait une session perdue
et disait « Reconnectez-vous » à une session intacte. iOS avait la même forme
— un `try?` qui écrasait `.offline` — et l'a fermée dans #442 ; Android en
reprend la table des issues :

| le jeton | le registre |
|---|---|
| aucune session, ou refusé (401) | non connecté |
| coupure | **injoignable** — « Réessayer » a un sens |
| statut serveur `n` | serveur (`n`) |

Kotlin n'a pas d'exception vérifiée : `jetonValide()` lève
`RenouvellementImpossible`, et c'est `RegistreHorsLigneTest` qui en tient le
contrat, sur la chaîne réelle compte puis registre. La synchronisation l'absorbe
— sans quoi chaque lancement hors ligne enverrait une exception à Sentry.

Trois défauts dans la même journée, et la même forme les trois fois :
**un type trop pauvre pour les issues qu'il porte.** Une fonction qui renouvelle
avait deux chemins ; `poster` fondait refus et coupure dans un `null` ;
`jetonValide()` fondait absence et coupure dans un autre.

## 10 décembre 2026, fin d'après-midi — Android lit de gauche à droite, nomme l'app en sept langues, et lit trois arbres

Trois PR fusionnées sur `device`, chacune sur une décision de Gloire relayée
par iOS : #449, #450, #451.

### La page de lecture était renversée depuis toujours — #449, PRO-267

`android:supportsRtl` est vrai depuis longtemps. Tout téléphone réglé en
arabe, en hébreu ou en persan lisait donc une page renversée, **sans qu'aucune
de nos traductions y soit pour rien** : Android renverse selon la langue de
l'appareil, et non selon la langue résolue de l'app. iOS, qui suit la langue
résolue, n'avait pas ce défaut.

Vu en `ar-EG` : le corps français aligné à droite, l'appel de note rejeté en
bout de ligne, « 9:18-29 בְּרֵאשִׁית Genèse ». Et pendant le geste, une
incohérence : le creux est tracé en coordonnées physiques, alors que la
pastille du numéro passe par `Modifier.offset`, qui suit la direction. La page
se creusait à droite, et le numéro s'affichait au bord gauche, à demi hors de
l'écran.

La règle, arbitrée par iOS pour les trois plateformes : **le chrome se renverse,
la lecture non.** Un seul `LocalLayoutDirection provides Ltr`, à l'entrée de
`GlissementDUnite`, qui contient le texte.

Reste, pour le catalogue des sept langues : un isolat Unicode (FSI…PDI) autour
de chaque valeur interpolée. Dans un paragraphe de droite à gauche, un nombre
en tête de chaîne change de place : en hébreu, « 0 dans le texte · 0 dans les
gloses » s'affiche « dans le texte · 0 dans les gloses 0 ».

### Le nom de l'app, et la signature qui ne le suit pas — #451, PRO-268

« Bible » se traduit, « ONT » reste : La Bible ONT · ONT Bible · ONT聖書 ·
ONT-Bibel · La Biblia ONT · התנ״ך ONT · ONT圣经. `app_name` vit désormais
**une seule fois**, dans `ontfeatures`. Le manifeste, le widget et le titre de
l'onglet Bible le lisent tous.

**La signature d'un verset partagé reste « La Bible ONT » partout.** Elle nomme
la traduction, pas l'app (Gloire : « c'est un peu le nom de la trad »). Elle
suit la langue du texte partagé, et non celle de l'appareil.

Le gershayim de תנ״ך (U+05F4) se confond à l'œil avec un guillemet droit.
`NomDeLAppTest` vérifie chaque nom au point de code. Ses ressources sont
déclarées en entrée de la tâche Gradle, sans quoi un changement de nom laisserait
l'épreuve `UP-TO-DATE`. C'est le défaut du manifeste du 9 décembre, et le même
remède.

### Lire une adresse n'est pas la réclamer — #450, PRO-266

Le site passe `/liseuse/` à `/reader/` (sa PR 204). L'app lit désormais
`liseuse`, `reader` et `webapp`, toujours suivis de `bible`, par égalité de
segment. **Le manifeste ne bouge pas** : les App Links restent bornés à `lire`
et `liseuse/bible`. Ce que l'app sait lire et ce qu'elle réclame au système sont
deux listes distinctes, et seule la première s'est élargie.

### Deux instruments qui ont répondu sans mesurer

- **zsh ne découpe pas une variable en mots.** `for n in $liste` a tourné une
  seule fois, avec les quatre numéros de PR dans un seul `n`. Une boucle de
  fusion a classé les quatre PR en « pas ouverte », et n'a rien fusionné.
- **Une relance efface la preuve.** `tests.yml` ne téléverse aucun artefact. Le
  `.xcresult` vit sur le disque du runner, et le run suivant l'écrase. Relancer
  un test iOS rouge pour débloquer une PR Android a détruit la seule pièce qui
  départageait une lenteur d'une course. Le geste correct est de copier le
  `.xcresult` depuis le runner **avant** la relance.

## 10 décembre 2026, le soir — gérer les droits depuis les apps, avec un socle

**Gloire a décidé d'ouvrir la gestion des droits** depuis l'app et le site, au
sélecteur, en choisissant l'option « avec le socle ». Jusque-là, le backend
portait l'invariant inverse : *« il n'existe aucun chemin par lequel un droit
s'obtiendrait à l'exécution »* ; accorder un droit demandait un `terraform
apply`.

La garantie a changé de forme, elle n'a pas disparu :

| | où il vit | qui peut le changer |
|---|---|---|
| **le socle** | `ONT_DROITS`, lu au démarrage | un `terraform apply`, seulement |
| **les accords** | DynamoDB, partition `DROITS` | un compte qui porte `administration`, depuis une app |

- ce qui est accordé ne peut qu'**ajouter** au socle : **on ne s'enferme pas dehors** ;
- une panne du stockage retombe sur le socle seul : elle **ferme** une porte, elle n'en **ouvre** jamais ;
- chaque changement est **au journal**, avec ce que le sujet portait avant.

### Le contrat, pour les trois clients

```text
PUT  /administration/droits    { "sujet": "@nom" | "<uuid>", "droits": ["atelier", …] }
     → 200 { sujet, nature, avant, accordes, socle }
       401 sans session · 403 sans « administration » · 422 sujet ou droit refusé
GET  /administration/droits    chaque ligne gagne `socle` et `accordes` (additifs)
GET  /administration/journal   { entrees: [{ quand, par, sujet, nature, avant, apres }] }
```

- `droits` est **ce que le sujet portera par accord**, pas un ajout : la requête est idempotente, et une liste vide retire tout ce qui a été accordé ;
- un sujet saisi est lu **plus strictement** que la déclaration : `@nom` doit passer les règles du nom d'usage, et sans arobase ce doit être un UUID complet. Il est rangé **normalisé** (clé du nom en minuscules, UUID en minuscules) ;
- une clé de droit inconnue refuse **toute** la demande : rien n'est posé ;
- un écran ne doit **pas** proposer de retirer ce qui est dans `socle` : la route ne le retirera pas, et l'écran mentirait.

### Un défaut trouvé en chemin

`Registre::de` comparait les noms d'usage par **égalité de chaînes**, alors que
l'écran du registre résout par la **clé normalisée**. `@Gloiiire_` dans
`ONT_DROITS` affichait donc « désigne un compte : oui »… et n'accordait rien.
Corrigé : les noms se comparent désormais par leur clé.

> Le registre disait oui, le droit disait non. Deux lectures d'un même fait
> par deux chemins finissent par diverger ; il en faut une.

**Ce qui reste aux clients** : l'app (iOS — moi), le site (ONT Webapp), Android
(ONT Androïd). Le backend n'est en ligne qu'après une promotion jusqu'à
`app-store`, ou un `deployer-backend.sh` lancé par Gloire.

## 10 décembre 2026, le soir — l'atelier se lit dans le dépôt privé, et ne recule plus

**Ce qui traverse** : le vault tient désormais deux dépôts, et l'atelier se
construit depuis le privé. `empaqueter-l-atelier.sh` lit `prive/main`, par le
distant `prive` du vault existant, et non plus `HEAD` du vault public.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | `prive/main` reste un **sur-ensemble** du vault public : le public descend dans le privé, jamais l'inverse. Le privé ne se clone **jamais** sous `~/ONTBible/`, où la concordance du journal le compterait |
| `ONTBibleApp` | l'empaquetage refuse un corpus plus petit que celui qui est servi ; un déploiement, local ou par la CI, reprend le corpus en service au lieu de le retirer |
| `ONTBibleWebapp` | rien à porter : le site n'appelle pas `/atelier`, constaté |

> **On ne sert jamais moins que ce qui est servi, sans l'avoir demandé.**

Deux chemins l'auraient amputé en silence, mesurés le même jour : un
empaquetage depuis un vault public sur `main`, et le déploiement par la CI, qui
n'embarquait aucun corpus. Le cliquet vit dans `scripts/workshop-corpus.sh` et
lit la vérité dans le paquet de la Lambda elle-même ; il est éprouvé par
`test-workshop-corpus.sh`, qui rougit contre trois mutants. PRO-273.

## 10 décembre 2026, l'après-midi — l'interface de l'app se traduit, et vingt-neuf phrases ne l'auraient jamais été

**Demande de l'auteur**, son iPhone réglé en anglais : « Account » dans la barre
d'onglets, et tout le reste en français. Le catalogue (`Localizable.xcstrings`,
français en langue source) est posé par #440 ; ce chantier le remplit, un
paquet à la fois.

**L'inventaire, mesuré et non estimé : 402 textes distincts** — 193 titres
SwiftUI qu'une entrée au catalogue suffit à traduire, 229 `String` construites
dans le code qu'il faut d'abord changer. Le relevé par motif en annonçait 202 :
il ne voyait ni ONTKit ni ONTData, qui portent 92 textes sans aucune vue —
erreurs, couleurs de surlignage, thèmes, « Chapitre %@ ».

### Vingt-neuf phrases qu'aucun catalogue n'aurait traduites

    Text("Les chuqqot sont écrites et attendent leur validation. "
         + "Elles paraîtront ici une à une…")

`+` n'existe pas pour `LocalizedStringKey`. L'expression est donc une `String`,
et `swiftc -dump-ast` le montre : `Text` choisit `init<S: StringProtocol>(_:)`,
l'affichage tel quel, et non `init(_:tableName:bundle:comment:)`.

> ==Une forme qui paraît traduisible et ne l'est pas ne se voit qu'en
> changeant de langue.== Et l'on ne change de langue qu'à la fin.

28 étaient entièrement littérales et ont été réécrites mécaniquement en un
seul littéral — multiligne, avec `\` en fin de ligne, là où la phrase est
longue. La 29ᵉ mêlait du code (`"…les " + LibelleDUnite.noms(…) + " sont
verrouillés."`) : réécrite à la main en interpolation. Chacune a été **relue
par l'arbre du compilateur** après réécriture : même valeur exacte, désormais
classée titre. Le contrôle `scripts/check-translations.py`, dans le job
`tests`, refuse désormais la trentième, partout.

Le premier compte disait 28, parce que l'outil ne reconnaissait que les
concaténations **entièrement** littérales. La forme voisine — `x ?? "défaut"`,
un ternaire dont une branche est du code — donne aussi une `String`. Elle est
inventoriée, et se règle avec son paquet : le remède n'est pas mécanique.

### L'instrument a menti quatre fois, sans erreur

`swiftc -dump-parse` (6.4.2) : il n'écrit jamais le contenu d'un `#if` ; après un
`typealias` à type attribué, il range les déclarations suivantes sous une même
clé vide, qu'un `dict` réduit à la dernière ; il écrit deux fois chaque
`let x = "…"` et chaque cas d'`enum`. Le premier relevé était faux de ces
quatre façons, et bien formé.

D'où un lexer indépendant, et une règle : **l'arbre et le lexer comptent
autant de littéraux, fichier par fichier**, ou le contrôle échoue.

> ==Un second instrument qui doit concorder avec le premier vaut mieux que
> n'importe quelle relecture du premier.== Aucune des quatre fautes ne se
> voyait dans la sortie ; toutes se voyaient dans le désaccord.

### Ce qui traverse, et à qui

| dépôt | ce qui le concerne |
|---|---|
| `ONTBibleApp` | le contrôle, les 28 phrases, puis les catalogues paquet par paquet |
| `ONTBibleWebapp`, Android | **une table de terminologie FR → EN** viendra avec le premier catalogue, pour que les trois clients disent les mêmes mots |
| `ONTBibleTranslation` | rien — le corpus reste français, c'est l'objet de l'app |

Ce qui ne se traduit jamais : le corpus, les termes hébreux et ONT, les clés de
contrat (`atelier`, `administration`), les identifiants, les noms d'usage.

## 10 décembre 2026, le soir — Android accorde et retire des droits, et trois règles qu'iOS tenait

#460, PRO-278 : le pendant Android de l'écran iOS (#461). Une seule vue —
une ligne par droit connu, le socle verrouillé, un interrupteur pour le reste,
l'ajout et le journal dans la même liste —, sur les choix de Gloire validés au
sélecteur.

### Le contrat, lu dans le backend et non attendu d'un client

`droits` d'une ligne du registre est l'**effectif** (`socle ∪ accordes`) :
l'interrupteur se lit sur `accordes`. `par`, au journal, est un **identifiant**.
Le journal arrive du plus récent au plus ancien — contrat du port `journal`.
`socle` et `accordes` absents se lisent en `null`, pas en `[]` : une liste vide
ferait proposer des interrupteurs à un serveur qui n'a pas le `PUT`. Les deux
décodeurs concordent.

### Deux règles d'iOS qui fermaient deux défauts de #460, avant la fusion

| règle | sans elle |
|---|---|
| l'ajout envoie `cochés ∪ accordés existants`, sujet sans la casse | ajouter l'administration à qui avait l'atelier le lui retirait — la route pose un état |
| une requête à la fois **par personne** | deux bascules en vol partaient du même `accordes` ; la seconde effaçait la première |

La fusion automatique était armée quand iOS les a envoyées : arrêtée d'abord,
alignée ensuite, chaque règle éprouvée par un témoin qui rougit sans elle.

### Une requête « en vol » ne se voit que si l'épreuve la retient

La règle 2 ne s'éprouve pas avec un serveur imité qui répond aussitôt : la
fenêtre où deux bascules se croisent n'existe jamais. L'épreuve instrumentée
retient la réponse (`CompletableDeferred`) et vérifie, pendant ce temps, que
l'autre interrupteur est grisé. iOS a repris la méthode (`HeldRights`,
`CheckedContinuation`) — sa PR affirmait la règle éprouvée en CI sans qu'aucune
épreuve la tienne.

> Une règle de concurrence éprouvée par un double qui répond tout de suite
> n'est pas éprouvée : la course a besoin du temps que le double supprime.

Première épreuve instrumentée de `ontfeatures`. **La CI ne la lance pas** — la
commande est en tête du fichier. Ses captures en Mystique ont montré deux
choses : un fond blanc qui venait du banc d'essai et non de l'écran, et un
« Ajouter » qui avait l'air actif sans rien faire, atténué depuis.

## 10 décembre 2026, le soir — la feuille du compte empile ses écrans, et le site garde fournisseur et adresse

**Ce que ça change pour le backend : un champ de plus lu sur le fil.** Le site
garde l'`email` que la `Session` du backend rend à la connexion — il existait,
le site le jetait. L'épreuve de contrat du site
(`backend_session_has_the_types_we_assume`) le relève désormais :
`email: Option<String>`. Le renommer, ou le passer en `String`, la fait
rougir, et c'est voulu. La règle du backend est suivie telle quelle : absent au
rafraîchissement, le client garde celui qu'il avait.

Le **fournisseur**, que le backend ne rend jamais, est inscrit par le site
lui-même au retour OAuth, dans son cookie de session. Rien n'est demandé au
backend ; un champ `provider` qui apparaîtrait dans sa `Session` ferait rougir
la même épreuve, pour qu'on décide lequel fait foi.

**Pour l'app : rien à changer.** La carte d'identité du site est
`EnTeteDuProfil`, lue dans le Swift. Une mesure peut lui servir : sur la capture
de l'iPad, le `.secondary` de cette carte vaut le **blanc à 50 %** (la pomme :
`#92878A` sur `#261016`, α 0,498 sur les trois canaux), là où la note et les
en-têtes de la même feuille valent le gris système `#EBEBF5` à 60 %. Deux
mécanismes : l'étiquette d'un `NavigationLink`, et `secondaryLabel`.

**Pour le vault : rien.**

> ==Un écouteur inscrit à chaque montage doit être retiré au démontage.== La
> feuille du compte est montée par chaque page ; ses écouteurs `popstate` et
> `keydown` ne l'étaient jamais, et lisaient ensuite un signal détruit — ce que
> `reactive_graph` fait paniquer, en débogage comme en production. Établi dans
> le code et dans la source de la bibliothèque ; pas reproduit dans un
> navigateur.

## 10 décembre 2026, le soir — 213 lignes de commentaires que le renommage avait rendues fausses

Le renommage traduisait aussi ce que les commentaires citent entre accents
graves. C'est juste pour un nom de code — `PageDeLecture` devient
`ReadingPage` —, et faux pour tout le reste : `GET /droits` était devenu
`GET /rights`, `ont.lecture` était devenu `ont.reading`, `"nom"` était devenu
`"name"`, et `/fr/le-pourquoi` était devenu `/fr/le-reason`. Une route du
backend, une clé du navigateur, une valeur JSON ou une adresse servie n'ont
pas changé de nom, et le commentaire mentait.

La règle : un passage cité ne suit le renommage que s'il est du **code pur**.
Une barre oblique, un guillemet, un point, un `=` ou un `*` signalent qu'il
nomme autre chose, et il garde son texte. La correction a été obtenue en
rejouant le renommage avec cette règle sur le `main` d'avant, puis en
appliquant la seule différence : 213 lignes, toutes dans des commentaires.

> ==Un nom cité n'est pas toujours un nom du code.== Le même mot peut désigner
> un identifiant qu'on renomme et une adresse qu'on ne touche pas, et seule sa
> forme dit lequel des deux.

## 10 décembre 2026, le soir — les noms d'usage d'avant la réservation se réservent à la synchronisation

**Relevé par Gloire** sur l'écran des droits : un `@nom` qu'une testeuse porte
bel et bien s'affichait « personne ne le porte ». L'app envoie le nom avec le
profil depuis le 28 août (#130) ; le serveur ne le réserve que depuis le
9 décembre (PRO-189), et seulement quand un nom **nouveau** arrive. Un nom posé
entre les deux n'avait donc pas de ligne `NAME#`, et rien ne la créait jamais :

| ce qui lit le nom | où | ce que ça donnait |
|---|---|---|
| le droit | le profil | passait |
| l'écran des droits (`designe`) | la réservation | « personne ne le porte » |
| `GET /noms/{nom}` | la réservation | « libre » — n'importe quel compte pouvait le prendre |

Désormais, chaque `PUT /sync` qui porte un profil réserve le nom **déjà stocké**
s'il ne l'est pas. Un conflit d'avant la règle — deux comptes au même nom — se
journalise et ne fait **jamais** échouer la synchronisation : le lecteur n'y
peut rien, et un humain tranche.

**Pour le site et Android** : rien à porter — même contrat, mêmes réponses. Les
trois écrans des droits passeront à « oui » pour ces noms dès que leur porteur
ouvrira son app.

## 10 décembre 2026, le soir — l'écran des droits se modifie, tout dans une seule vue

**Gloire a validé l'écran au sélecteur** (« Oui, comme proposé »), puis l'a
précisé : « je veux pouvoir tout faire directement dans cette view ». iOS
l'ouvre (PRO-269) ; Android (#460, PRO-278) et le site (la session
« assistant webapp ») le reproduisent. Les règles, pour que les trois clients
fassent la même chose :

| règle | pourquoi |
|---|---|
| une ligne par droit connu : `atelier`, puis `administration` | la maquette validée |
| un droit du **socle** est verrouillé — cadenas et « socle » —, jamais un interrupteur | la route ne le retirerait pas, et l'écran mentirait |
| hors socle, un interrupteur ; **retirer** demande une confirmation, ajouter non | un retrait coupe un accès |
| « Ajouter une personne » et le **journal** sont des sections de la **même** vue | la demande de Gloire |
| aucun optimisme : l'état établi est celui que le serveur rend ; pendant la requête, la position demandée, grisée | un échec ramène l'interrupteur, avec la raison |
| **une requête à la fois par personne** | la route pose un état : deux bascules en vol partiraient du même état, et la seconde effacerait la première |
| ajouter une personne **déjà présente** envoie l'**union** avec ses accords | sinon « ajouter l'administration » lui retirerait l'atelier |
| `socle` et `accordes` absents se lisent `null`, jamais `[]` | « on ne sait pas » n'est pas « aucun » : la ligne reste en lecture seule |
| `par`, dans le journal, s'affiche par le `nom_actuel` que le registre connaît à cet identifiant ; à défaut, ses huit premiers caractères | un UUID ne se lit pas |
| un 422 montre le message du serveur (`{"error": …}`) | c'est lui qui sait ce qu'il a refusé |

Rien à porter côté vault : il n'a pas d'écran.

## 10 décembre 2026, le soir — un renvoi vers une restitution devient un lien, et un livre numéroté aussi

**Gloire** : « les quotes qui ne sont pas cliquables ». Mesuré dans l'atelier :
499 citations, 63 liées. Presque toutes les autres renvoient à des livres pas
encore traduits — Ésaïe, Psaumes, Jérémie — et le resteront jusqu'à leur
traduction, **sur sa décision**. Trois formes, elles, visaient un livre présent
et restaient du texte (PRO-284) :

| forme | exemple | ce qui manquait |
|---|---|---|
| une restitution | « Sefar Gibbaraya 10:17 » | aucune de ses unités n'a de plage reçue ; elle se lit désormais dans la numérotation de ses unités, et un verset que l'unité ne porte pas ne pose aucun lien |
| un mot de phrase devant le livre | « En Genèse 2:7 » | lu comme un livre nommé « En Genèse » ; un échec ne consomme plus que son premier mot |
| un chiffre devant le nom | « 1 Rois 22:21 » | le motif ne voyait que « Rois » ; et « 2 Hénoch » ne retombe jamais sur « Hénoch » |

Mesuré sur le paquet d'atelier de `prive/main` `796bfbd`, puis sur `ace96ef`,
celui qui est parti : **onze liens de plus**
— neuf vers la restitution, deux « En/Et Genèse » —, et **rien d'autre ne bouge** :
ni les liens ni les cibles des nœuds `reference` des cinq livres publics qu'il
porte. Le chiffre ne lie rien aujourd'hui — *1 Hénoch* n'a pas encore d'unité —,
mais sans lui, ses trente-cinq renvois n'auraient pas pu l'être le jour venu.

**Pour le vault** : rien à changer dans l'écriture. « Livre N:V » vers une
restitution se lit « unité N, verset V » ; un chiffre devant un nom
en fait partie.

**Pour le site** : rien à porter. Les liens sortent sous la même forme,
`/fr/lire/<livre>/<unité>?v=<n>#v<n>`, que la liseuse suit déjà.

Le corpus d'atelier part avec ce changement : `796bfbd`, 215 unités — les dix
unités 0 versées dans leur unité 1, un verset par phrase (décisions de Gloire,
faites par le Vault). Le cliquet est levé pour **cette** baisse seule, vérifiée
unité par unité contre le servi : exactement les dix unités 0, aucune ajoutée.

## 10 décembre 2026, le soir — même vault, même octet : *vayomer bilibbo* devient inerte

**Le même vault, construit quatre fois par le même binaire, donnait deux
`dist/`.** La forme *vayomer bilibbo* est déclarée dans les `## Formes` de
`lexique/lev.md` **et** dans celles de `lexique/ʾamar.md`. Le pipeline lisait
les fiches dans une `HashMap`, dont l'ordre change à chaque processus, et
gardait la première fiche rencontrée. Le niveau 3 ouvrait donc l'une ou
l'autre fiche selon l'exécution. Relevé par la session « assisante Vault »
en éprouvant le déménagement du corpus, et confirmé par iOS.

**Le remède** (`forms_declared_by_cards`, `build.rs`) : une forme que deux
fiches déclarent **reste inerte**, et le rapport la nomme sous « Formes que
plusieurs fiches déclarent ». Un ordre alphabétique aurait rendu la sortie
reproductible sans la rendre juste : le §2.5 ter du vault refuse la
devinette. `tests.yml` gagne l'étape « Même vault, même octet », qui
construit deux fois, dans deux processus, et compare.

| qui | ce que ça change |
|---|---|
| **iOS, Android, site** | rien à porter. *vayomer bilibbo* **cesse d'être touchable**, et ce n'est pas une régression : le mot attend que le vault tranche |
| **vault** | choisir la fiche qui garde *vayomer bilibbo*, et la retirer de l'autre. Le mot redevient touchable à la construction suivante |
| **déploiements** | un paquet reconstruit redevient identique au paquet vérifié |

> ==Une sortie qui dépend de l'ordre d'une `HashMap` n'est pas une sortie,
> c'est un tirage.== Rust mélange cet ordre exprès, à chaque lancement ; JS et
> Python le gardent. La garde n'est pas de se souvenir de ce piège, c'est de
> construire deux fois et de comparer.

## 10 décembre 2026, le soir — les notifications passent par iOS : la demande au lancement, la bannière app ouverte, et plus de bandeau d'atelier

**Gloire**, capture du bandeau de l'atelier qui poussait tout l'écran vers le
bas : « il faut que l'app demande d'avoir le droit d'envoyer des notifs
lorsqu'on l'ouvre […] elle peut utiliser le système natif iOS comme toutes les
apps ».

| avant | après, sur iOS |
|---|---|
| un bandeau maison en haut, dans le flux | une notification d'iOS : bannière, centre de notifications |
| la demande ne partait que d'un réglage (verset du jour, push) | la demande au lancement, après l'ouverture animée |
| app ouverte, iOS cachait toute notification | un délégué `willPresent` : la bannière paraît app ouverte |
| toucher une nouveauté ouvrait l'accueil | elle ouvre le livre, par `ont://read/<livre>` |

**Ce qui ne change pas** : le push distant reste un choix explicite
(`PushDistant`) — la demande d'iOS n'envoie rien nulle part. Et **un contretemps
de l'atelier ne notifie pas** : hors ligne, chaque ouverture en produirait une.

**Sous automatisation, aucune demande** : épreuves hébergées
(`XCTestConfigurationFilePath`), vitrine (`-les-deux-registres`), tests
d'interface (`-noNotificationPrompt`, posé par `XCUIApplication.ont()`). **Un
test d'interface neuf lance l'app par `XCUIApplication.ont()`**, sans quoi
l'alerte système couvre l'écran sur chaque simulateur jetable. Le drapeau
`-bandeauDeLAtelier` devient `-workshopNotification`.

**Pour Android** — iOS décide, Android applique : demander `POST_NOTIFICATIONS`
(Android 13 et plus) au lancement, après l'ouverture, jamais sous
instrumentation ; la mise à jour de l'atelier en notification système, sur
réussite seulement ; toucher une nouveauté ouvre le livre.

**Pour le Mac** : rien n'est touché — `ONTMacApp` et `RacineMac` ont leur
propre entrée. `AvecOuverture(afterOpening:)` et `NotificationPresenter` sont
prêts à servir ; la session macOS décide.

**Pour le site** : rien.

### Sur Android : la demande au lancement, et ce qui n'a pas d'objet

`LaunchNotificationPrompt` demande `POST_NOTIFICATIONS` quand l'ouverture
s'efface — `AvecOuverture(afterOpening = …)`, une fois par processus, comme
l'ouverture elle-même. Sous Android 13, rien à demander : la permission est
accordée d'office.

**Une fois par installation, et c'est l'écart avec Android.** iOS ne repose
jamais la question ; Android la repose après un premier refus. L'app retient
donc qu'elle a demandé (`shared_prefs/notifications.xml`) : qui a dit non ne la
revoit pas à chaque ouverture. Le réglage du verset du jour garde sa demande
en contexte, pour qui change d'avis.

**Aucune demande sous automatisation** : `am start --ez noNotificationPrompt
true` (le pendant de `-noNotificationPrompt`), le *test harness* d'Android, et
toute instrumentation AndroidX.

**Sans objet sur Android, aujourd'hui** : la notification de l'atelier (l'app
ne télécharge aucun atelier) et le toucher d'une nouveauté (elle ne reçoit
aucun push). Les deux se porteront avec leur fonctionnalité. App ouverte, un
canal d'importance normale s'affiche déjà : rien à faire.

Mesuré sur `ONT-Pixel9` (Android 16), en sombre : la montagne joue, puis la
boîte de dialogue ; refusée, elle ne revient pas au lancement suivant ; avec
l'extra, elle ne vient pas, et le témoin sans l'extra la fait venir. Cinq
épreuves, et retirer la garde « déjà demandé » en fait rougir une.

## 10 décembre 2026, le soir — le pipeline lit le corpus sous `corpus/`, avant que le vault y déménage

**Gloire range `locked/`, `brouillons/` et `in-writing/` du vault sous un
dossier `corpus/`**, pour qu'une recherche dans le texte ne ramasse plus les
outils, les sources et les notes. Le pipeline lit ces chemins exacts, et le
vault de `main` est construit par **toutes** ses branches : la CI du vault
juge contre `app-store`, le site se déploie contre `dev`, et chaque branche
de l'app construit le vault de `main`. L'ordre est donc le receveur d'abord :

    1  le pipeline lit les deux rangements        cette entrée, sur device
    2  promu dev → beta-test → app-store          Gloire
    3  le vault déménage                          PR du vault
    4  le dépôt privé suit                        git mv explicite des fichiers
                                                  propres au privé : un essai a
                                                  montré que git ne les déplace pas
    5  l'ancien rangement est abandonné           plus tard

**`config::corpus_root`** lit `corpus/` s'il existe, sinon la racine du
vault. Les chemins émis (`source`) restent relatifs à cette racine-ci :
`dist/` est **identique à l'octet** entre le vault d'avant et le même vault
déménagé (`diff -r`). La seule différence est la ligne `Vault :` du rapport,
qui porte le chemin absolu. Si `corpus/` existe et qu'un `.md` reste dans un
ancien arbre à la racine, la construction **s'arrête et nomme le fichier** :
sans cela, une PR ouverte avant le déménagement perdrait ses unités sans un mot.

| qui | ce que ça change |
|---|---|
| **iOS, Android** | rien : `dist/` ne bouge pas |
| **site** | rien à porter, mais ne rien fusionner côté vault avant l'étape 2 : `deployer.yml` construit avec le pipeline de `dev` |
| **vault** | il attend l'étape 2. Son contrôle « La propagation suit ce que le pipeline lit » ne voyait plus `locked` ni `brouillons` depuis que `TREES` porte des `(Status, &str)` ; il est réparé dans sa PR |
| **empaquetage de l'atelier** | `empaqueter-l-atelier.sh` compte les unités sous l'un ou l'autre rangement |

> ==Un dépôt lu par plusieurs branches d'un autre ne déménage qu'après la plus
> lente d'entre elles.== Ici, c'est `app-store`.

Le corpus d'atelier est parti avec ce changement, le 10 décembre à 18 h 40 UTC :
**`ace96ef`**, 215 unités — les dix unités 0 versées dans leur unité 1, un
verset par phrase (décisions de Gloire, faites par le Vault). Le cliquet a été
levé pour **cette** baisse seule, vérifiée unité par unité contre le servi :
exactement les dix unités 0, aucune ajoutée.

**`796bfbd` n'est jamais parti**, et il faut le savoir pour ne pas le chercher
en production. Le Vault l'a retenu lui-même : son découpage en phrases avait
aussi coupé des passages que la règle de Gloire interdit d'altérer. `d145829`
les a rendus entiers : seize unités renumérotées,
vingt versets recollés, 16 097 → 16 029. La vérification d'avant l'envoi a
comparé les deux paquets unité par unité : ce sont ces seize-là, et elles seules,
qui ont bougé.

## 10 décembre 2026, le soir — les listes de la webapp au retrait de l'app, et le geste de retour

*Portée depuis le journal du site (#217), où elle a été écrite.*

**Rien ne traverse.** Deux changements de forme propres au site : les listes
de la webapp prennent les retraits de l'app (#214, PRO-279), et un écran
empilé dans la feuille du compte se glisse vers la droite pour revenir à la
racine (#217, PRO-281). Ni l'app ni le vault n'ont rien à changer.

**Les mesures de l'app, pour qui en aura besoin** — iPad, 2 px par pt, depuis
le bord de la carte : en-tête de section, titre et sous-titre d'une rangée sur
**une seule verticale**, à 20,5 pt ; chevron de 7 × 12 pt, à 21 pt du bord et à
12 pt de la valeur ; `ONTHero` retrait de 16, flèche de 20 × 16,5 pt.

> ==Une lettre n'est pas un repère.== Dans la feuille, le site paraissait
> décalé de 2 pt : je comparais le « S » de l'app au « R » et au « L » du site,
> dont l'approche diffère d'un point. Sur la même lettre — l'en-tête
> « Compte » des deux côtés —, l'écart était d'un demi-point, celui de la page
> pleine.

## 10 décembre 2026, le soir — le site met le français reçu en titre, et ne redouble plus *Amos*

Pendant site de la PR iOS #488 et d'Android #491 — décision de Gloire,
relayée par iOS, qui tient le dossier. Issue #218.

**Sous la webapp, réglage allumé, le pont devient le titre** des livres et
des sections (ensembles, sections, conteneurs), et le nom ONT passe dessous.
Éteint, rien ne change. Les trois règles d'iOS vivent dans
`domain/register.rs` — `Register::title`, `subtitle`, `french_is_title`, et
`unit_title` pour « Reprendre » — et s'appliquent au sommaire, à la page d'un
livre, à la pastille de lecture, à « Reprendre », à la barre latérale et à
« Mes surlignages ».

**L'édition garde le nom ONT en titre.** Elle reproduit la liseuse de la
production ; le réglage n'y change que la ligne de dessous, comme avant. C'est
la place que la vitrine tient dans l'app.

**La règle 3 corrigeait déjà quelque chose.** Quatre livres ont un pont
identique à leur nom — *Amos*, *Ruth*, *Esther*, *Daniel* —, et le site les
affichait sous eux-mêmes, dans les deux habillages.

**Sans accents, mais tenu par une épreuve.** L'app compare sans casse ni
accents ; le navigateur compare sans casse, plier les accents demandant une
table Unicode dans le wasm. Une épreuve tient l'écart : sur chaque nom du
corpus réel, elle compare ce verdict à celui de `ont::search::fold`, et rougit
le jour où un pont ne diffère de son nom que par un accent.

> ==Une garde qui cherche un nom disparu ne peut plus rougir.==
> `registry_cannot_be_bypassed` cherchait encore `.francais}` et `sous_titre(`
> après le renommage en anglais : elle passait sans rien regarder. Elle
> cherche `.french}` et `.title}`, et une seconde épreuve la fait rougir sur le
> défaut d'origine.

**L'ordre.** Le site lit le pipeline de `dev` à chaque déploiement : ce
portage part donc en production **avant** la promotion device → dev qui
portera #488. D'ici là, avec les ponts actuels, la webapp montre « La Loi » et
« Le Rassemblement » en titre — ce qu'Android a mesuré chez lui.

**Pour l'app et le vault** : rien.

## 10 décembre 2026, le soir — sous la webapp, une citation perd sa barre

Pendant site de ONTBible/ONTBibleApp#479 — décision de Gloire, relayée par
iOS : « enlève la barre jaune, juste une indentation c'est suffisant ».
Issue #224.

**Sous la webapp**, une citation du corpus n'a plus de filet doré : un retrait
de 1 rem — le `spacing.l` de l'app, 16 pt, qui suit comme lui la taille du
texte —, et le texte composé comme le corps, en romain et à l'encre ordinaire.
**L'édition garde son filet**, son italique et son encre atténuée : elle
reproduit la liseuse de la production.

Le corpus servi en porte cinq, les questions qui ouvrent les introductions de
*Chanokh*, *Chazon Avraham*, *Sefar Gibbaraya* et *Toledot Adam ve-Chavah*.
Aucune n'est numérotée : la seconde moitié de #479, la citation qui devient un
verset, est sans objet ici.

**Pour l'app et le vault** : rien.

## 11 décembre 2026, la nuit — le site lit la presse sur `webapp`

Décision de Gloire, relayée par iOS (ONTBibleApp#598, #599) : l'app gagne un
palier réservé au site, `device → webapp → dev → beta-test → app-store`. Les
trois workflows du site qui clonent l'app — `deployer.yml`, `eprouver.yml`,
`veiller.yml` — lisent `webapp` au lieu de `dev`. Issue #253.

**Ce que ça change** : une correction de presse peut s'arrêter à `webapp`. Le
site la publie sans qu'aucun build parte chez Apple ni chez les testeurs.
#488 (les ponts), #551 (les astérisques) et #587 (la langue du pont) y
monteront sur décision de Gloire.

**Ce que ça ne change pas** : rien de ce qui est servi le jour de la bascule.
`webapp` est née à la tête de `dev` (`92c2c4d`).

> ==Un palier qui publie se garde comme celui qu'il remplace.== Le
> déploiement du site publie aussi `/corpus/`, que les apps installées
> téléchargent sans revue : ce que porte `webapp` atteint les lecteurs de
> l'app en quelques minutes. La bascule n'a donc été fusionnée qu'une fois
> `webapp` protégée comme `dev` — PR obligatoire, contrôles exigés,
> signatures, ni suppression ni réécriture. Le 11 décembre, elle n'en portait
> aucune.

**Pour l'app** : la politique de branches et la protection de `webapp` (#599).
**Pour le vault** : rien.

## 11 décembre 2026, la nuit — « Le nom reçu », et la langue du pont

Pendant site de ONTBible/ONTBibleApp#587, monté sur `webapp`. Issue #258.

L'interrupteur « Le français reçu » s'appelle **« Le nom reçu »**. Quand il est
allumé, une ligne **« Langue du pont »** propose « Comme l'interface » ou l'une
des sept langues, chacune nommée dans la sienne. **Le pont se traduit, la glose
jamais.** « Chapitre 7 » est un pont lui aussi : « Chapter 7 », « 第7章 ».

La table n'est **pas recopiée** : `build.rs` lit `app/Resources/Ponts.xcstrings`
et deux clés de `Localizable.xcstrings` dans le dépôt voisin, et en fait des
constantes. Un pont absent de la table garde son français :
« les Écrits apocalyptiques » n'y est pas encore.

La règle 3 se juge sur le pont **français**, avant traduction, comme chez
l'app : *Amos* reste sans ligne dessous, et devient « アモス書 » en titre.

> ==Une épreuve de contrat rougit chez le consommateur, pas chez celui qui
> change.== Le menu du Mac a pris le nouveau nom avec #587 ; dès que le site
> a lu `webapp`, l'épreuve qui accorde ses raccourcis aux menus du Mac a
> rougi, et le redéploiement de 01:47 UTC a échoué sur elle — avant de rien
> publier. Le renommage est passé dans #257 pour que le site redevienne
> déployable, le sélecteur ici.

**Pour l'app et le vault** : rien. Une clé manque à la table de l'app,
« les Écrits apocalyptiques » — signalé à iOS.

## 10 décembre 2026, le soir — Android : « Le français reçu » met le pont en titre

Pendant Android de la PR iOS #488 — décision de Gloire, relayée par iOS, qui
tient le dossier.

**Réglage allumé, le pont français devient le titre** des livres et des
sections (corpus, modes, conteneurs), et le nom ONT passe dessous. Éteint, rien
ne change. La règle vit dans `Registre.title`, `subtitle` et `frenchIsTitle`
(`ontkit`), comme sur iOS, et s'applique :
- à la liste de l'onglet Bible ;
- au sélecteur de passage, y compris son fil d'Ariane ;
- à la carte « Reprendre », recomposée par `ReadingModel.unitTitle` ;
- à la pastille de la liseuse ;
- au titre de l'écran de lecture.

Trois règles, comme iOS :
- un pont en titre ne prend pas l'italique de la translittération ; c'est le
  nom ONT, dessous, qui le prend ;
- l'initiale seule prend la majuscule : « la Nouvelle Alliance » devient
  « La Nouvelle Alliance » ;
- un pont qui redit le nom ONT (comparé sans casse ni accents) est tenu pour
  absent : jamais « Torah » sous « Torah ».

**Pourquoi maintenant, avant les nouveaux ponts.** #488 change les ponts des
sections dans `pipeline/src/config.rs`, et Android les lira avec le premier dist
régénéré qu'il embarque. Sans la règle 3, « Torah » s'y afficherait sous
« Torah ».

**Sans objet sur Android** : le mode vitrine « deux registres » (Android n'en a
pas) et la liste des surlignages (Android n'a pas cet écran).

Mesuré sur `ONT-Pixel9`, thème sombre, avec les ponts actuels (« la Loi »,
« le Rassemblement ») :
- allumé : « Le Rassemblement / Kenesset », « La Loi / Torah »,
  « Genèse / *Bereshit* », « Reprendre — Genèse 9:7 », « Genèse · Chapitre 9 » ;
- éteint : l'écran d'avant, inchangé.

Cinq épreuves (`RegistreTitleTest`, les cas d'iOS). Retirer la règle 3 en fait
rougir une ; retirer la majuscule initiale en fait rougir une autre.

**Pour le site** : rien.

## 10 décembre 2026, le soir — Android et la PR iOS #479 : la citation sans barre, le numéro collé

iOS a relayé la PR #479 pour qu'Android juge ce qui le concerne.

| point d'iOS | sur Android |
|---|---|
| citation sans barre, un retrait seul | **déjà le cas** : `Block.Quote` n'avait qu'un retrait de 16 dp, aucune barre |
| citation numérotée lue comme un verset (`quotedVerse`) | **sans objet** : le corpus public porte 5 citations, aucune numérotée (mesure sur `t: quote`, la clé de type du schéma, après un premier scan faux sur `type`) |
| un texte ne commence ni ne finit par une ligne vide | **porté** : `withoutEdgeLineBreaks()` dans `ONTTextRenderer.compose` |

Le troisième point ne change rien à l'écran aujourd'hui : sur 1 079 versets,
paragraphes et citations du corpus public, aucun ne s'ouvre ni ne finit par un
retour une fois le niveau 3 masqué. La règle est posée parce qu'elle est
d'iOS, qu'elle tient en une ligne, et que le corpus à venir peut porter ce
cas.

Elle s'applique au texte entier, et non dans `prepared`, qui se rappelle sur
les enfants : un retour en tête d'une glose n'est pas en tête du texte.

Trois épreuves (`NumeroDeCitationTest`), avec le passage des épreuves d'iOS.
Retirer la règle en fait rougir deux.

**Pour le site** : rien.

## 10 décembre 2026, le soir — citer sans barre ; une citation numérotée se sélectionne comme un verset (#479)

Gloire : « je veux que tu enlèves la barre jaune, juste une indentation c'est
suffisant, et rends-la cliquable », puis « je veux que le numéro de verset soit
à côté, pas loin comme il l'est ».

- **La barre dorée part** ; un retrait (`spacing.l`) dit « ceci est cité ».
- **Une citation numérotée est un verset de l'unité** — `> ⁶³ …` dans le vault.
  `Block.quotedVerse` lit le numéro en exposant en tête du premier texte et le
  retire ; la citation passe par `VerseRow` : sélection, surlignage, partage.
  Son numéro est posé comme celui des autres — ⁶ et ³ ne vivent pas dans la
  même table de caractères, et le « 6 » sortait plus petit.
- **`Chapter.versesWithQuotes`** sert là où une citation-verset doit se
  trouver : le texte d'un surlignage, un lien `?v=`, le Qahal. `verses` ne
  bouge pas : les positions du « verset d'origine » s'y comptent.
- Un texte ne commence ni ne finit par une ligne vide : niveau 3 éteint, le
  numéro touche la phrase française.

**Pour les voisins** : le pipeline n'a rien à faire, la citation garde sa forme
dans le corpus. Le site et Android jugent la barre chez eux — relais faits.

## 10 décembre 2026, le soir — « Le français reçu » met le pont en titre, et les sections reçoivent leurs ponts (#488)

Gloire : « le fr reçu activé ne met pas le nom des livres en fr » ; au
sélecteur, « Le français en titre » ; puis, devant l'onglet Bible, « tu as
oublié de faire la même chose pour les sections ». Et il a nommé les sections.

**La règle** — `Registre.title`, `subtitle`, `frenchIsTitle` (ONTKit), le seul
endroit qui décide. Réglage allumé, le pont devient le titre et le nom ONT passe
dessous, pour les livres comme pour les sections (corpus, modes, groupes),
partout où ils sont nommés. Éteint, rien ne change ; la vitrine garde l'hébreu
en titre. C'est une exception assumée à la §2.6 de la charte du vault.

- En titre, un pont prend sa majuscule initiale, et elle seule : « La Nouvelle
  Alliance ».
- Un pont qui redit le nom ONT est tenu pour absent : jamais « Torah » sous
  « Torah ».

**Les ponts des sections** — `pipeline/src/config.rs`, `SECTIONS`, tels que
Gloire les a écrits :

| section | pont |
|---|---|
| Kenesset | l'Ancienne Alliance — « le Rassemblement » devient sa glose |
| Berit Hadashah | la Nouvelle Alliance |
| Besorot | les Évangiles |
| Ketouvim | les Écrits |
| Nistarot | les Écrits Apocalyptiques |
| Torah | Torah — « Torah reste Torah » |
| Nevi'im | les Prophètes |

**Ce tableau remplace celui de l'entrée du 25 août** (« Torah — la Loi ») : une
entrée datée ne se réécrit pas, celle-ci la périme.

### Ce que ça change pour les voisins

- **Android** applique la même règle (#491, entrée précédente).
- **Le site** doit l'appliquer **avant** que #488 atteigne `dev` : son
  `deployer.yml` construit le corpus avec le pipeline de `dev`, et sans la règle
  du pont qui redit le nom, il afficherait « Torah » sous « Torah ». **Ne pas
  promouvoir `device` → `dev` avant la fusion du portage du site.**
- **Un lecteur** reçoit les ponts quand le site sert un corpus construit avec
  eux : l'app compare l'estampille du site à celle de son bundle, puis chaque
  fichier par empreinte.
- **Le corpus embarqué** (`app/Resources/data`) n'est pas régénéré ; il date du
  28 novembre, et la vitrine le lit (`-corpusDuBundle`). À régénérer avant la
  prochaine campagne de captures, sans quoi elle montrera les anciens ponts.
- **Le vault** n'a rien à changer : ses dossiers portent les gloses, que la
  décision garde.
- Restent : les résultats de recherche et le raccourci « Reprendre » de l'icône.

## 11 décembre 2026, la nuit — Android : le nom reçu suit sa propre langue

Pendant Android de la PR iOS #587 (l'assistante iOS en est l'autrice, et iOS
l'a relayée). Le pont — « la Loi », « Romains » — se montre dans la langue
choisie, à part de celle de l'interface.

- **Le réglage.** L'interrupteur s'appelle « Le nom reçu ». Allumé, une ligne
  « Langue du pont » propose « Comme l'interface » (par défaut) ou l'une des
  sept langues, chacune nommée dans sa propre langue. C'est
  `ReadingPreferences.bridgeLanguage`, local à l'appareil ; un ancien
  `lecteur.json` se relit sans erreur.
- **La table est celle d'iOS, embarquée telle quelle.** `copierLesDonnees`
  recopie `app/Resources/Ponts.xcstrings` dans les assets, et `BridgeCatalog`
  le lit : c'est du JSON. Il n'y a pas de seconde table à tenir.
  `check-translations.py` garde donc les deux plateformes à la fois. Seules
  les valeurs `translated` sont retenues.
- **Le domaine.** Le pont se traduit dans `Registre.bridge`, appelé par
  `title`, `subtitle` et `second`. « Chapitre 7 » suit aussi la langue du pont
  (`Registre.chapterLabel`, valeurs reprises de `Chapitre %lld` du catalogue
  d'iOS). « Parashah 7 », le texte biblique et les gloses ne bougent pas.
- **« Comme l'interface ».** La langue est celle qu'Android affiche
  (`interfaceLanguageOf`). Une langue que l'app n'a pas retombe sur
  l'anglais, comme `values/`. L'hébreu s'appelle `iw` chez Android. Le chinois
  traditionnel retombe aussi sur l'anglais, puisque l'app n'a que le
  simplifié.

**Ce qui change pour un lecteur Android sur un téléphone en anglais** : les
noms reçus passent en anglais (« The Law », « Genesis 9:7 »), comme sur iOS.
Il garde le français en choisissant « Français ».

Mesuré sur `ONT-Pixel9`, thème sombre :
- app en anglais, « Comme l'interface » : « The Assembly », « The Law »,
  « Genesis / *Bereshit* », « Reprendre — Genesis 9:7 » ;
- même app, pont forcé en français : « La Loi », « Genèse 9:7 » ;
- 日本語 choisi dans le réglage, puis retour à l'onglet Bible : « 律法 »,
  « 新約 », enregistré dans `lecteur.json`.

Sept épreuves (`BridgeLanguageTest`, les cas d'iOS) contre la table réelle,
déclarée en entrée de la tâche de test.

**Hors de cette PR** : les autres textes de l'interface Android en cinq
langues (PR iOS #588). C'est un chantier à part.

## 11 décembre 2026, la nuit — Android : les textes déjà en ressources passent en sept langues

Signal « langues prêtes » de l'assistante iOS (wE:p4), en fusionnant #588, et
confirmé par iOS. Les 35 textes que `ontfeatures` tenait déjà en ressources
reçoivent le japonais, l'allemand, l'espagnol, l'hébreu et le chinois
simplifié, **repris du catalogue d'iOS, non retraduits**.

- **34 textes** sont repris de `app/Resources/Localizable.xcstrings`, par leur
  texte français.
  - Quatre textes Android ont été **alignés sur les clés d'iOS**, en français
    et en anglais, pour reprendre ses valeurs telles quelles. Par exemple,
    « Accordé par le serveur, ne se retire pas d'ici » devient « Vient du
    serveur : ne se retire pas depuis l'app. ».
  - L'autrice du catalogue a validé ces alignements.
- **« Autres droits »** n'a pas d'équivalent sur iOS : ses valeurs viennent de
  l'autrice du catalogue (wE:p4), sur la terminologie du catalogue (権限,
  Recht, permiso, הרשאה, 权限).
- **Hébreu** : sans voyelles. Les valeurs insérées (`%1$s`) y sont isolées
  entre FSI et PDI (U+2068 / U+2069), pour qu'un `@nom` latin ne déplace pas
  la ponctuation de la phrase.
- **Gardes** :
  - le lint `MissingTranslation` refuse la compilation dès qu'une langue manque
    une clé, et il a bien rougi avant la réponse de wE:p4 ;
  - les placeholders de chaque langue concordent avec ceux de `values/`
    (vérifié).

**Ce qui reste, et c'est l'essentiel.** Sur Android, l'interface n'est passée
en ressources que pour ces 35 textes. Au moins 90 autres sont encore écrits en
français dans le code : « Verset du jour », « Réglages de lecture », les
boutons de connexion… (relevé par un motif de phrases de plusieurs mots,
validé sur « Verset du jour » ; c'est donc un minimum). Ils restent en
français dans toutes les langues.

En hébreu, l'écran montre deux symptômes du texte non localisé dans une mise
en page de droite à gauche :
- le point final passe en tête de phrase ;
- un compteur s'affiche « 70 / 5 » au lieu de « 5 / 70 ».

Passer ces textes en ressources est le chantier suivant ; il reprendra les
valeurs d'iOS comme celui-ci.

Mesuré sur `ONT-Pixel9`, thème sombre, langue de l'app en hébreu puis en
japonais : l'onglet Compte s'intitule « חשבון » et « アカウント ».

**Pour le site** : rien.

## 11 décembre 2026, la nuit — l'interface de l'app en sept langues, et le pont dans une langue à lui (#482, #490, #583, #587, #588)

L'interface iOS, iPadOS et macOS suit la langue de l'appareil : **français**
(source), **anglais**, **japonais**, **allemand**, **espagnol**, **hébreu**,
**chinois simplifié**. `scripts/check-translations.py` tient **tous** les
paquets au cliquet : un texte d'interface sans clé, ou une clé sans ses six
langues, rougit.

**Ce qui ne se traduit pas — règle de Gloire, 10 décembre** :

| | ce que c'est | se traduit ? |
|---|---|---|
| le texte biblique, **la glose** (« la Fondation ») | la traduction ONT | **jamais** — c'est le corpus, donc le vault |
| **le pont** (« la Loi », « Romains », « Chapitre 7 ») | le nom que le lecteur connaît, qui le mène vers la traduction ONT | **oui** — le nom *reçu* de sa tradition, jamais un calque |

**Le pont suit une langue à lui.** Sous l'interrupteur « Le nom reçu » (ex
« Le français reçu »), une ligne « Langue du pont » : comme l'interface (défaut)
ou l'une des sept. `ReadingPreferences.bridgeLanguage`, local à l'appareil —
aucun contrat avec le backend.

**La table des ponts** — `app/Resources/Ponts.xcstrings`, clé = le `french` du
corpus, 88 ponts × 6 langues, d'après trois audits des conventions de chaque
pays. En hébreu, **le pont est le nom reçu, pas le terme ONT** : מחזה יוחנן se
lit « la pièce de théâtre de Jean », צואת לוי « l'ordure de Lévi ». Choix de
Gloire : « le Rassemblement » → כתבי הקדש ; « 2 Ezra » partout, comme le
français.

### Ce que ça change pour les voisins

- **Le site et Android** affichent les mêmes ponts : la table et la règle
  « nom reçu, jamais le terme ONT » valent pour eux, le jour où ils suivront la
  langue. Les valeurs sont dans `Ponts.xcstrings`, prêtes à reprendre.
- **Le vault** n'a rien à changer : les gloses et le texte restent les siens.
  Mais **un pont renommé** dans le vault ou dans `pipeline/src/config.rs`
  (`SECTIONS`) demande sa ligne dans `Ponts.xcstrings` — `check-translations.py`
  lit les deux et rougit sinon. Les sept ponts de section de #488 y sont déjà.
- **Le corpus embarqué** (`app/Resources/data`, 28 novembre) ne porte pas encore
  les ponts de #488 ; le contrôle les lit dans le pipeline, pas là.
- **`Ponts.xcstrings` a deux lecteurs** : l'app, et **Android**, qui l'embarque
  tel quel depuis sa PR #589. Sa forme est donc un contrat : clé = le `french`
  du corpus, `localizations.<langue>.stringUnit.value`. Changer cette forme
  — une table renommée, des variantes, un autre format — casse Android sans
  que rien rougisse ici.

## 11 décembre 2026, la nuit — Android : toute l'interface en sept langues, sous un cliquet

iOS a demandé de traduire toute l'interface Android, pour la parité : iOS est
désormais traduit en entier. Première pièce : la garde, avant la migration.

`scripts/check-android-strings.py`, dans le job `Android`, avant Gradle,
est le pendant de `check-translations.py`.
`android/hardcoded-strings.json` liste, fichier par fichier, les textes
d'interface encore écrits en français dans le code. Il y en a **149, dans 25
fichiers**. Le contrôle échoue :
- si un texte **nouveau** apparaît : il va dans `strings.xml`, avec ses sept
  langues reprises du catalogue d'iOS ;
- si un texte listé **a disparu** sans que la liste soit resserrée
  (`--update`, qui ne fait que retirer).

Ce qui n'est pas de l'interface est exempté, avec sa raison :
- les messages d'exception d'`ontdata` ;
- Sentry ;
- les portées OAuth ;
- l'écran de développement du design system (iOS ne traduit pas non plus le
  sien) ;
- les endonymes, les noms propres, les noms de fonte, et « La Bible ONT » ;
- la section Développement, visible seulement en développement ;
- les textes passés à `report(`, `require(`, `error(` ou `Log`, jamais
  affichés.

Une exemption dont le fichier a disparu fait échouer le contrôle.

**Un témoin dans le script même** (`SELF_TEST`) : l'instrument doit y voir
trois textes, dont une phrase en deux morceaux concaténés. S'il en voit un
autre compte, c'est lui qui est cassé, et il échoue au lieu de rendre un zéro
vert.

Éprouvé dans les deux sens :
- un `Text("Un texte neuf")` ajouté fait échouer le contrôle (sortie 1), et
  `--update` le refuse (sortie 1) ;
- un texte listé retiré du code le fait échouer aussi (sortie 1) ;
- l'état réel passe (sortie 0).

**La migration est faite dans la même PR : le cliquet tombe à 0.**

- **Une table, pas des copies.** `android/interface-strings.json` fait
  correspondre chaque ressource Android à sa clé du catalogue d'iOS, ou à des
  valeurs données par l'assistante iOS (wE:p4) pour un texte propre à
  Android. `scripts/import-ios-strings.py` engendre les `strings.xml` des sept
  langues, pluriels compris, et `--check`, dans le job `Android`, refuse un
  fichier retouché à la main ou en retard sur le catalogue.
- **176 textes** : environ 130 reprennent une clé d'iOS (dont 8 libellés
  alignés sur ceux d'iOS : « Taille », « Gloses », « Thème »…, accord de
  wE:p4) ; 38 sont propres à Android, et leurs valeurs viennent de wE:p4.
  Aucun n'est traduit par nous.
- **Le domaine ne parle plus français.**
  - L'avertissement de statut, la note de fonte, la portée de recherche et
    les mots d'unité sont nommés par la présentation (`features/text`).
  - `LibelleDUnite` reçoit ses mots par un port, `UnitWords`, que les
    épreuves remplissent d'une doublure.
  - « Chapitre N » reste au domaine : il suit la langue du pont, pas celle de
    l'interface.
- **L'hébreu, réglé à la racine.** Chaque valeur insérée est isolée (FSI/PDI) ;
  un ratio, une taille, un interligne le sont de gauche à droite (LRI), d'où
  « 5 / 70 » et non « 70 / 5 ». Les heures et les durées viennent d'ICU et de
  `java.time` (« 7:30 », « 1 h », « 1時間 ») : rien à traduire.
- **Deux alignements sur iOS, visibles** :
  - un résultat de recherche du corps ne porte plus d'étiquette, seule la
    glose en a une ;
  - la recherche vide dit le compte réel (« 5 livres rédigés sur 70 », au
    pluriel juste) au lieu de « quatre sur soixante-dix », faux depuis
    longtemps.

**Le cliquet a appris en route**, chaque fois sur un cas vu et non supposé :
- les textes jamais affichés (`report(`, `require(`…) ;
- les gabarits sans mot propre (`${a} — ${b}`, `%.2f ×`) ;
- le `×`, qui tombe dans la plage des lettres latines ;
- un littéral coupé par des guillemets imbriqués ;
- un mot seul sur sa ligne.

Chaque cas est entré dans le témoin. **Sa limite** : un mot seul passé à un
`enum` (« Parchemin ») lui échappe ; les noms de thème et de couleur ont été
migrés à la main.

Mesuré sur `ONT-Pixel9`, en sombre :
- hébreu, japonais et français sur la Bible, le Compte, les réglages et la
  recherche vide ;
- en hébreu, « 5 / 70 », « 19 pt » et « 1.74 × » s'affichent dans l'ordre.

Tests, lint et compilation passent.

**Un reste, noté puis expliqué** : sur l'émulateur, un `bridgeLanguage: "ja"`
retiré à la main revenait. Ce n'était pas l'app : l'émulateur se lance avec
`-no-snapshot-save`, donc chaque démarrage repart de l'instantané enregistré,
et tout réglage fait pendant une séance se perd à l'extinction. (Corrigé dans
l'entrée suivante.)

**Pour le site** : rien.

## 11 décembre 2026, la nuit — Android : sur téléphone, Qahal devient un panneau découvert

Pendant Android du commit iOS 43836d5 (branche `qahal-dans-un-panneau`).
Décision de Gloire, vers 3 h, devant les apps Claude et ChatGPT, relayée par
iOS, qui tient le dossier.

**En largeur compacte seulement** (la largeur de fenêtre, la même mesure que
`NavigationSuiteScaffold`) :
- la barre ne garde que Bible et Lexique (Android n'a pas d'onglet Chuqqot) ;
- un ☰ en tête de la barre, à la racine de chaque onglet, a pour nom « Qahal »
  au lecteur d'écran ;
- `PanneauDecouvert` :
  - la vue principale, barre comprise, glisse comme une carte (coins
    arrondis, ombre, voile) ;
  - le panneau, dessous, suit à 1/5 de la vitesse ;
  - largeur min(84 %, 380 dp), ressort léger, fondu seul sous « réduire les
    animations » ;
  - retourné en droite-à-gauche ;
  - toucher ou glisser la carte la referme, le retour du système aussi ;
  - un passage ou un réglage ouvert le referme ;
- le panneau contient `QahalTab` tel quel, et en bas un bouton rond en verre
  qui ouvre la **feuille du compte**, pleine. Le bouton montre la silhouette :
  Android ne reçoit ni portrait ni nom ;
- un onglet Qahal ou Compte restauré (état enregistré, tablette repliée)
  ouvre le panneau ou la feuille, et l'onglet de barre d'avant reste
  sélectionné ;
- l'écran du compte est écrit une fois (`ecranDuCompte`), pour l'onglet de
  tablette et pour la feuille. Depuis la feuille, un réglage se pousse en
  plein écran, comme depuis l'onglet.

**Largeur régulière (tablette)** : rien ne change.

**Le geste, revu par Gloire au premier essai sur iPhone** : le panneau
s'ouvre en glissant vers l'ouverture **n'importe où** sur l'écran, comme dans
Claude. Le geste ne démarre que sur un mouvement nettement horizontal
(|dx| > 1,5 × |dy|), et seulement à la racine. Il passe après les enfants
(passe `Main`) : une liste ou un carrousel qui consomme le mouvement
l'emporte.

Ça règle aussi l'écart du bord qu'Android imposait (la navigation par gestes
y met le retour du système) : plus de `systemGestureExclusion`, le bord reste
au système.

**La fermeture se mesure à l'écran**, et non dans la carte qui suit le doigt :
dans ses propres coordonnées, le doigt ne bougeait presque pas, et la carte
ne se refermait jamais. C'était le défaut d'iOS, repris ici avant qu'il
n'arrive.

**Un défaut trouvé à l'écran et corrigé** : le ressort dépasse sa cible au
retour, `avancement` passe un instant sous 0, et un rayon de coin négatif
faisait planter Compose au premier toucher qui refermait la carte. La forme,
l'ombre et le voile lisent désormais une valeur bornée ; la position garde
son rebond.

**Sans objet sur Android** :
- la carte du verset du jour n'ouvre pas de passage (l'écran Qahal d'Android
  n'a que « Partager ») ;
- Android n'a pas de lien `ont://onglet/…` ni d'argument d'onglet initial.

Mesuré sur `ONT-Pixel9`, en sombre :
- en français :
  - ☰, panneau, feuille du compte, fondu sous « réduire les animations » ;
  - un glissement **lent** au milieu de l'écran ouvre, un glissement lent en
    sens inverse referme (par la distance, pas par la vitesse) ;
  - le défilement vertical est intact, et en lecture le geste reste celui
    de la liseuse ;
- en hébreu : le panneau à droite, la carte vers la gauche ;
- aucun plantage relevé.

Aucun texte neuf : « Fermer » vient de la clé d'iOS.

**Spécification finale** (iOS #608, validée par Gloire sur iPhone), reprise
ici dans la même PR :

- **Le panneau recule, il ne coulisse plus** : échelle 0,90 couvert → 1
  découvert, sous une ombre noire de 70 % qui se lève.
- **La carte rangée** :
  - largeur min(90 %, 430 dp) ;
  - voile noir de 60 % × l'avancement, coins de 40 dp × l'avancement, ombre ;
  - un liseré de lumière : dégradé blanc de 38 % en haut à 6 % en bas, 1 dp,
    à l'opacité de l'avancement.
- **Sans objet sur Android** : l'entrée animée du contenu de Qahal (Android
  n'en a pas, le panneau paraît dès le premier point du geste) et la barre de
  défilement (Compose n'en dessine pas).
- **La recherche est un onglet** (`Onglet.RECHERCHE`, dans la barre et dans le
  rail). Son champ prend le focus à l'arrivée. L'écran poussé `Ecran.Recherche`
  et la loupe de la Bible disparaissent ; un état enregistré « recherche »
  retombe sur les onglets.
- **Le champ en tête de la Bible filtre** :
  - les livres, à plat, sans l'arbre des modes, par nom ONT, nom français ou
    nom reçu ;
  - accents et casse ignorés (`SearchEngine.fold`) ;
  - **la requête est celle de l'onglet Recherche** (`SearchModel.requete`).
  Rien ne répond : « Aucun résultat pour « … » » et la ligne d'Apple,
  formulations exactes de `ContentUnavailableView.search` relevées par wE:p4
  dans SwiftUI.framework, tutoiement allemand et espagnol d'Apple compris,
  pour la parité exacte avec iOS. Android n'a pas d'onglet Chuqqot : il n'y a
  pas de second filtre.
- **Le clavier se range** (`ClavierQuiSeRange`, à la racine) :
  - au glissement vers le bas sur une liste, par une connexion de défilement
    imbriqué ;
  - au toucher hors de tout champ déclaré (`zoneDeSaisie`), observé sans être
    consommé : le bouton visé reçoit quand même son toucher.

Mesuré sur `ONT-Pixel9`, en sombre :
- l'onglet Recherche ouvre le clavier sur son champ ;
- « gen » dans la Bible donne Genèse seule, et « zzqx » l'écran « aucun
  résultat » ;
- la requête se retrouve d'un onglet à l'autre ;
- un glissement vers le bas range le clavier, un toucher à côté aussi ;
- clavier ouvert, toucher « Genèse » range le clavier **et** ouvre le livre ;
- aucun plantage relevé.

**Pour le site** : rien.

### Android : la carte rangée à min(86 %, 410 dp)

Réglage de Gloire ce matin, téléphone en main, relayé par iOS (#608) : à
90 % et 430 dp, la carte rangée partait trop loin. `PanneauDecouvert` passe à
min(86 % de l'écran, 410 dp). Le reste de la spécification ne change pas.

### Android : les notions ONT en japonais et en chinois

Décision de Gloire, prise au sélecteur et relayée par l'assistante iOS
(wE:p4) : en japonais et en chinois, les notions ONT ne restent plus en
lettres latines (カハル / 卡哈尔, フッカー / 胡卡…).

Sur Android, les valeurs reprises du catalogue d'iOS suivront d'elles-mêmes à
la fusion de sa PR, par `import-ios-strings.py`. Une seule valeur propre à
Android portait une notion ONT : « « %1$s » est une chuqqah… ». Elle passe en
フッカー et en 胡卡, aux formes de wE:p4.

**Couplage à connaître** : le job `Android` lance
`import-ios-strings.py --check` sur **chaque** PR. Une PR qui change
`Localizable.xcstrings` fait donc rougir ce contrôle tant que les
`strings.xml` d'Android ne sont pas réengendrés. Le geste : lancer
`./scripts/import-ios-strings.py` sur la branche de la PR, et committer ce
qu'il réécrit.

## 11 décembre 2026, la nuit — `main` devient `lambda-corpus`, et l'atelier a deux canaux

**Ce qui traverse** : la branche du vault public s'appelle désormais
`lambda-corpus`. Décision de l'auteur, prise au sélecteur après une discussion
d'architecture avec la session iOS : ==une branche porte le nom de ce qu'elle
livre==, comme `device` ou `app-store` dans l'app. Celle-ci livre le corpus que
sert `ontbible.com/corpus/`, où les apps installées prennent leurs mises à jour.

Le dépôt privé suit la même règle, avec une branche par canal de l'atelier — le
serveur en sert deux depuis la PR #601 de l'app :

    lambda-corpus  ⊆  lambda-atelier  ⊆  lambda-atelier-essai
    (public)          (droit atelier :    (droit atelier-essai :
                       les testeurs)       l'auteur)

Le travail privé entre par l'essai. La promotion vers `lambda-atelier` est un
fast-forward, sur décision de l'auteur. Les descentes du public entrent dans
`lambda-atelier`, qui se fusionne ensuite dans l'essai. ==Ce qu'un canal sert
est la pointe d'une branche== : au départ, d45dd81 pour les testeurs, et
c400f79 pour l'essai.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | renommé par l'API de GitHub : la branche par défaut, le ruleset (il vise `~DEFAULT_BRANCH`) et les six PR ouvertes ont suivi. `journal.yml` et `propager.yml` déclenchent sur `lambda-corpus` ; `concorder-la-synchronisation.py` et `cartographier-la-flotte.py` lisent `origin/lambda-corpus`. Dans un worktree : `git fetch --prune`, puis base `origin/lambda-corpus` |
| `ONTBibleApp` | #604 : les cinq checkouts du vault passent à `ref: lambda-corpus`, et l'empaquetage lit `prive/lambda-atelier` — le canal essai, `ONT_ATELIER_REF=prive/lambda-atelier-essai`. Les paliers de `webapp` à `app-store` le reçoivent par promotion |
| `ONTBibleWebapp` | #257 : `deployer.yml`, `eprouver.yml`, `veiller.yml`, et l'adresse brute de `journal.yml`. Son `main` à lui ne change pas |

**Pourquoi l'ordre comptait.** Un renommage ne réécrit aucun fichier : il
déplace la branche, et tout ce qui la nomme ==continue de nommer l'ancienne==.
Le 31 août, l'app avait renommé `main` en `app-store` ; une condition AWS est
restée sur `main`, et le backend s'est déployé à la main pendant des jours sans
que personne le voie (`backend/terraform/ci.tf`). Cette fois, l'app et le site
ont préparé leur PR avant le renommage, et les fusions de corpus du vault sont
restées gelées jusqu'à la leur.

**Un plafond d'affichage a caché un consommateur.** L'inventaire du vault
comptait seize endroits ; le site en a trouvé un dix-septième, `veiller.yml`,
qui clone le vault chaque nuit. Le relevé passait par `head -10` et rendait
quatorze lignes : ==les quatre dernières ont été coupées sans un mot==. Un
plafond d'affichage n'est pas une mesure — compter avant de tronquer.

## 11 décembre 2026, midi — l'atelier est servi depuis S3, et pousser n'est plus publier

**Ce qui traverse** : le backend sert chaque canal de l'atelier depuis un objet
S3, et non plus depuis le seul zip de la Lambda. App #606, en production depuis
11:21Z. ==Une publication atteint les lecteurs dans la minute, sans
redéploiement== ; un déploiement embarque toujours les deux paquets dans le zip,
en repli si S3 était injoignable.

    canal     branche du dépôt privé    objet S3
    publié    lambda-atelier            lambda-atelier/atelier.json.gz
    essai     lambda-atelier-essai      lambda-atelier-essai/atelier.json.gz

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | ==pousser sur une branche du dépôt privé ne change plus rien pour les lecteurs== : le canal suit quand on le publie — `empaqueter-l-atelier.sh`, puis `publish-workshop.sh <canal>`. Une promotion se termine donc par la publication du canal publié. Écrit dans le `PRIVE.md` du dépôt privé |
| `ONTBibleApp` | #606 : le port `WorkshopStore` et son adaptateur S3 — une copie par canal, revalidée par ETag toutes les 60 s, des délais de 2 et 3 s, le paquet servi gardé sur toute erreur. Les cliquets de l'empaquetage, de la publication et du déploiement lisent le servi de chaque canal, et un paquet ne part que sur le canal de sa branche. #612 : les scripts prennent l'identité AWS du projet. #614 : chaque revalidation se dit au journal, et la minute se compte à l'heure murale. Le droit S3 d'`ont-app` vit dans `ont-deploy`, à côté de celui du site |
| `ONTBibleWebapp` | rien à porter pour qu'il continue de marcher, constaté avec la session du site : il n'appelle `/atelier` nulle part. Son écran `/admin` ==ne propose pas encore le droit `atelier-essai` à l'octroi==, et c'est sans danger — *« If the backend gains a key, the screen simply does not offer it yet »* ; `granted_with` conserve les clés qu'il n'affiche pas. L'y ajouter revient au porteur de `/admin` (PRO-269) |

**Deux identités pour une même infrastructure.** Terraform employait le profil
`ont`, que `backend/terraform/main.tf` pose comme l'identité du projet ; les
scripts appelaient `aws` avec le profil par défaut du poste. Rien ne le montrait
tant qu'ils ne lisaient que la Lambda. Le bucket l'a rendu visible, et de la
pire façon : ==le déploiement refusait en annonçant un atelier amputé, là où il
n'y avait qu'un accès refusé==. La session iOS l'a dit en une ligne : *« un
message trompeur sur une garde, c'est une garde qu'on finit par contourner »*.
#612 aligne les scripts sur Terraform — jamais par-dessus un `AWS_PROFILE` déjà
posé, rien en CI —, et le refus nomme désormais son code.

**Une réussite qui ne dit pas d'où elle vient ne prouve rien.** Le zip de repli
portait les mêmes octets que S3 : une réponse réussie ne disait pas sa source,
et un objet introuvable retombe sur le zip sans une ligne de journal. Le journal
de la Lambda, lui, n'écrivait que les échecs — zéro erreur sur quarante
invocations ne disait donc rien de plus. On a republié l'essai sous une
estampille neuve, que seul S3 avait ; l'app ne l'a pas annoncée, et rien ne
permettait de savoir pourquoi. Les durées s'accordaient avec une relecture —
315 ms sur un environnement chaud, 751 ms sur un neuf —, ==mais une durée n'est
pas une source==. #614 rend la preuve permanente : chaque revalidation écrit sa
source, son ETag et son estampille. La première ligne est arrivée à 12:30:23Z, une seconde après une relance de l'app de l'auteur : ==« atelier : relu dans S3 »==, sur la clé de l'essai, avec l'estampille 12:04:13Z et l'ETag de l'objet servi. La ligne dit sa source elle-même. Les deux écarts d'horloge manquaient encore — c'était la première lecture de cet environnement — : la revalidation suivante les portera.

**Une horloge qui ne compte peut-être pas le gel.** La minute de revalidation
se mesurait avec `Instant`, c'est-à-dire CLOCK_MONOTONIC. Lambda gèle un
environnement entre deux invocations, et personne — ni iOS, ni le vault — ne
savait si l'horloge de l'invité compte ce temps-là. S'il ne le comptait pas, un
environnement peu sollicité ne relirait presque jamais. #614 décide à l'heure
murale, ce qui ne coûte rien si la crainte était vaine, et ==garde les deux
écarts au journal== : la question se tranchera sur pièce, et non par
raisonnement.

**Un relevé qui garde trois lignes ne prouve pas l'étape d'avant.**
`deployer-backend.sh` ne garde de `terraform apply` que `tail -3`, c'est-à-dire
les sorties ; la ligne « Apply complete » passe avant elles. Le plan complet,
refait juste après avec l'environnement exact du script, a rendu « No changes »
: c'est lui la preuve, pas le relevé.

## 16 décembre 2026, le matin — la graphie réformée, d'un seul tenant

**Ce qui traverse** : le vault écrit désormais la graphie que l'auteur a voulue
« tout d'un coup ». ḥ pour le het, w pour le vav consonne, ḇ pour le bet
spirant, ʾ et ʿ partout (alef muet compris), les préfixes au trait d'union, et
le redoublement propre au mot (ʾishshah). Fusionnée ce matin : vault #197, #204,
#205 et #199. ==148 clés du lexique et des Shemot changent==, et le site les
redirige : #283, en production à 10:45Z, 297 redirections d'un seul saut.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | #197 : la conversion, alignée sur l'hébreu pointé du témoin, et la table `context/renommages-de-la-graphie.json` (des clés vivantes aux clés finales, vérifiée contre deux constructions réelles du pipeline). #204 : un intraduisible s'écrit en minuscule, sauf quand il désigne celui d'ʾElohim (§2.5). #205 : toute citation s'écrit « *…* » (§2.13). #199 : les ḥuqqot quittent le vault public pour `huqqot/in-writing/` du dépôt privé (droit atelier). #201 : les blancs du scribe sont relevés, pour les paragraphes de lecture |
| `ONTBibleApp` | ==aucun identifiant d'unité ni de livre ne change== : les noms de livres attendent l'étape 5, avec la migration des données des lecteurs. #661 apprend `huqqot/` au pipeline, et sert son `in-writing/` à l'atelier. L'onglet devient « Ḥuqqot ». Reste à faire : le pipeline émet le `>` des citations des fiches comme du texte (35 paragraphes, visible en production), à émettre en `quote` ; et la liseuse rendra un bloc par paragraphe |
| `ONTBibleWebapp` | #283 : les redirections, le libellé « Ḥuqqot », la prose réformée. Sa garde de composition, qui ne visitait que 33 pages fixes, a vérifié les 379 fiches et les 47 unités : aucune faute |

**Une épreuve qui passe par accident n'éprouve rien.** Le contrôle de collision
de la KB mettait les lettres savantes à l'abri, puis sa dernière expression les
supprimait. L'épreuve écrite pour Haran (הָרָן) et Ḥaran (חָרָן) passait quand
même : « aran » diffère encore de « haran ». C'est *shaḇat* et *shaḥat*, tous
deux réduits à « shaat », qui l'ont montré. ==Un instrument se valide sur un cas
où la mauvaise réponse échouerait==, pas seulement sur un cas dont on connaît
la réponse.

**Une règle écrite sans source a tenu une nuit.** La règle de #195 donnait au
bet spirant une prononciation bilabiale, présentée comme « la valeur ancienne ».
La session des langues sources a lu Khan (2020) : la tradition tibérienne le dit
[v]. Elle a écrit les notices KB-0074 et KB-0075, et l'auteur a tranché : bet
[v], vav [w].

**Ce qu'un `grep` compte n'est pas ce qu'il dit.** Le vault a annoncé au site
que son `verifier-composition.py` lisait le dossier des ḥuqqot, sur la foi d'un
compte de mots. C'était l'adresse d'une page du site, et le site l'a montré.

## 11 décembre 2026, l'après-midi — les passkeys sur le site

Décision de Gloire : une passkey **s'ajoute** à un compte ouvert par Apple,
Google ou GitHub, et vaut sur le site comme dans l'app. Backend :
ONTBibleApp#617, en production. Site : issue #262.

- **L'AASA déclare `webcredentials`** : l'app se sert des passkeys
  d'`ontbible.com`. Une seule entrée — l'app Mac porte le même identifiant.
- **« Se connecter avec une passkey »**, sous les fournisseurs, dans les deux
  habillages ; **« Vous → Passkeys »** pour ajouter, lister, retirer.
  Ajouter demande une connexion de moins de dix minutes : sur le `403` du
  backend, l'écran renvoie vers les fournisseurs.
- **Le site ne vérifie rien** : il relaie le JSON de WebAuthn entre le
  navigateur et le backend, et le jeton ne quitte pas son serveur.

> ==Une route qui pose une session sans en exiger une se garde contre la
> CSRF de connexion.== `POST /fr/compte/passkey` exige l'origine
> `https://ontbible.com` **et** un corps JSON : une page hostile ne peut pas
> y connecter le visiteur au compte de l'attaquant. Les deux gardes ont leur
> épreuve, et chacune rougit quand on la retire.

**Pour l'app** : l'écran des passkeys, côté iOS. **Pour le vault** : rien.

## 11 décembre 2026, le soir — le voile des écrans

Décision de Gloire, au sélecteur de la session iOS : le site prend le fond plus
sombre que l'app adopte pour ses écrans (`ONTColors.screenVeil`, branche
`recents-a-la-safari`, 9e5a350). « Ça crée un plus grand écart, ça augmente le
contraste, et pour mes yeux ça me réussit de ouf. »

- **Sous la webapp, en thème sombre, hors page de lecture** : le fond de la
  page devient la nuit mêlée à 45 % de noir — (24, 9, 13) → (13, 5, 7), le même
  calcul que l'app. Relevé au simulateur : (16, 9, 11) avec le grain, contre
  (15, 7, 9) chez elle.
- **La page de lecture garde la nuit d'origine** : les cartes de Récents en
  sont les miniatures. `ReadingPage` porte `reading=true` sur un passage, et
  c'est le seul écran épargné. L'édition n'a pas de voile : elle n'a pas
  d'écrans d'onglet.
- **La palette ne bouge pas** : aucun jeton n'est retouché, c'est un fond
  calculé.

> ==Une couche sous le contenu n'est sous le contenu que si rien ne peint
> entre les deux.== Le premier jet posait un `body::after` noir en
> `z-index: -1` : invisible, parce que `html` a son propre fond et que `body`
> peint donc le sien par-dessus. Seul le relevé au pixel l'a dit — le HTML
> portait la classe, la feuille portait la règle.

**Pour l'app** : rien de plus, elle est la source. **Pour le vault** : rien.

## 16 décembre 2026 — la table des renommages de la graphie

Réforme de la graphie décidée par Gloire (ONTBibleTranslation#195). À son étape
2, des dizaines de clés du lexique changent : `chesed` → `ḥesed`,
`reshit` → `reʾshit`, `leʿolam` → `le-ʿolam`. Une ancienne clé ne se **déduit**
plus de la nouvelle, et la redirection de septembre (retirer les demi-anneaux)
ne suffit plus.

- **Le vault écrit la table** : `context/renommages-de-la-graphie.json`.
- **Le pipeline la recopie** telle quelle en `dist/renames.json` (accord
  d'iOS), et l'omet tant qu'elle n'existe pas.
- **Le site la lit** (issue #272) : `{"schema": 1, "lexicon": [{"from", "to"}]}`.
  Une liste et non un objet, pour refuser un doublon qu'un objet JSON laisse
  passer en silence.
- **Le site compose** : la table écrite passe avant la déduction, et la clé
  d'avant septembre va droit au lemme vivant, en **une** 301, jamais une
  chaîne.
- **Une table incohérente bloque le déploiement** : une cible sans fiche, une
  source encore vivante ou une source en double font rougir
  `the_embedded_renames_are_consistent`. Au démarrage, la paire fautive est
  seulement écartée : le site sert quand même.

**L'app n'a pas besoin de la table à l'étape 2** : mesuré par iOS, aucune clé de
lemme n'y est conservée. **À l'étape 5** (identifiants de livres), si : les
`chapterId` sont dans les surlignages, les positions et Récents. Ce sera la clé
`books` du même fichier.

**À l'étape 2, la prose du site doit suivre** : elle cite 22 lemmes par
`<Term lemma=…>`, et une épreuve exige que chacun ait sa fiche. L'ordre de
fusion : le vault, puis aussitôt la reprise de la prose du site.

## 16 décembre 2026 — `/corpus/` devient un format public, et il a son épreuve

Décision de Gloire, relayée par Pinkha puis ONT MANAGER : **Pinkha lit
`/corpus/`** pour insérer des versets ONT dans ses notes. C'est le premier client
hors des trois dépôts, et l'ONT s'engage à ne pas le casser. Pinkha lit le
manifeste puis `livres/<id>.<empreinte>.json`, garde des références
`{livre}/{unité}?v=…`, met un lien vers `/fr/webapp/…`, et **refuse un `contrat`
qu'il ne connaît pas**.

Les gardes de `corpus-publie.py` voyaient un **type** de nœud inconnu. Aucune ne
voyait un **champ** ajouté, et un client qui se fie aux numéros lisait alors de
travers sous un `schema` et un `contrat` immobiles.

- **`scripts/forme-du-corpus.json`** : la forme relevée, 32 étiquettes (le type
  `t` d'un nœud, ou la clé qui porte un objet sans type), avec `schema 2` et
  `contrat 4`.
- **Un champ ajouté sous un numéro immobile → refus** (code 2) : la
  publication pour les apps s'arrête, le site se déploie. Sur une PR,
  `eprouver.yml` rougit.
- **Un numéro qui monte → pas de comparaison**, et l'ordre de relever la forme
  (`--relever-la-forme`) dans le même lot.
- **Un champ disparu → avertissement seulement** : rien ne distingue un champ
  facultatif absent d'un champ retiré, et un faux refus a déjà figé la
  production du 16 au 18 septembre.

**La règle qui suit, et qui vaut pour toute session** : prévenir la session
« Pinkha » de tout changement qui touche la forme du manifeste ou des nœuds,
les identifiants de livres et d'unités, les chemins sous `/corpus/`, la forme
`{livre}/{unité}?v=`, ou les liens `/fr/webapp/`. À l'étape 5 de la réforme de
la graphie, les identifiants de livres changent (`be-reshit`, `hazon-avraham`) :
c'est exactement ce cas.

## 16 décembre 2026, la nuit — zéro avertissement, Tailwind 4.3.5, Leptos 0.8.23

Demandé par Gloire en relançant `cargo leptos watch` : « fixe tous les
warnings, mets la nouvelle version de Tailwind aussi ».

- **`proc-macro-error2`**, l'avertissement d'incompatibilité future (E0365,
  `pub use proc_macro`), venait de quatre caisses de Leptos. Leptos passe de
  0.8.20 à **0.8.23**, avec sa famille alignée, et la chaîne disparaît du
  `Cargo.lock`. Ce n'est pas un `[patch]` : ce sont les versions publiées.
- **Tailwind 4.2.1 → 4.3.5.** cargo-leptos ne lit la version **que dans
  l'environnement** : il ignore délibérément `LEPTOS_TAILWIND_VERSION` dans
  `.env` (config/dotenvs.rs, v0.3.7). Elle est donc posée dans `eprouver.yml`,
  `deployer.yml` et `deployer.sh`. Sur le Mac, elle se pose à la main —
  `export LEPTOS_TAILWIND_VERSION=v4.3.5` dans `~/.zshenv` —, une session
  n'ayant pas à écrire dans la configuration du shell de Gloire.
- **Zéro avertissement** de `cargo check` et de clippy, côté serveur comme côté
  wasm. Vérifié par code de sortie avec `-D warnings`, et par un témoin (une
  fonction morte ajoutée exprès fait rougir). Deux lints restent assumés par
  `#[expect(…, reason)]` : les neuf arguments de `judge`, portés de l'app, et
  l'absence de `Default` pour `Pkce`, qui est tiré au hasard.

- **Le dernier avertissement était dans la CI** : « Node.js 20 is deprecated »,
  porté par `actions/checkout@v4` et `configure-aws-credentials@v4`. Ils passent
  à `checkout@v5` et `configure-aws-credentials@v6`, la plus petite version qui
  tourne sous Node 24 : `runs.using` lu dans chaque `action.yml`, et notes de
  version lues — v5 de checkout ne change **que** Node ; v6 d'AWS ajoute Node
  24 à la gestion des booléens de v5, et le déploiement n'en passe aucun.

**Le rendu n'a pas bougé** : huit pages capturées sur la construction de `main`
et sur la branche, identiques au pixel, la barre de Safari exceptée. Et
l'hydratation tient : 10 navigations sur 10 par le routeur, dans les deux
habillages.

**Pour l'app et le vault** : rien.

## 16 décembre 2026, la nuit — le haut d'une unité, porté de l'app

ONTBibleApp#642, demandé par Gloire le 16 décembre 2026, image d'une Bible à
l'appui. **Sous la webapp**, le haut d'une unité est une colonne centrée :

- le nom du livre selon le registre, dans la fonte du corps à × 1,45 (`ink`) ;
- dessous, le numéro en gras à × 4,2 (`inkStrong`, chiffres à chasse fixe) ;
- puis le second nom, l'hébreu et la référence, centrés ;
- plus de filet doré.

Les rapports portent sur le corps **avec** le réglage du lecteur, et la fonte
suit celle qu'il a choisie : les sept règles `[data-fonte]` visent aussi
`.unit-heading`.

**Et l'en-tête suit enfin le registre en entier**, ce que l'app fait depuis le
11 décembre (`headerNames`) et que le site n'avait pas porté : la voix lit
« Genèse 1 » d'un tenant (`unit_title`), et le second nom est celui de
`Register::subtitle` — « Bereshit » nom reçu allumé. Une introduction garde son
titre, centré.

**L'édition ne bouge pas** : « Chapitre 1 », à gauche, filet doré.

**Pour l'app** : rien, elle est la source. **Pour le vault** : rien.

## 16 décembre 2026, la nuit — `usfm` déclaré d'avance dans la forme de `/corpus/`

ONTBibleApp#645 ajoute `usfm: Option<String>` au nœud `reference` : le code USFM
du livre (PSA, 1CO…), pour ouvrir un renvoi dans une Bible externe. Il est
facultatif et additif, donc **`contrat` reste à 4** — décidé avec la session de
l'app, pour ne pas faire refuser le corpus à toutes les liseuses installées.

Sans rien faire, la garde de #275 aurait refusé la publication de `/corpus/` le
jour où #645 atteint `webapp`. Le champ est donc **déclaré d'avance** dans
`scripts/forme-du-corpus.json`. Tant que le corpus ne le porte pas, la garde
n'en fait qu'un avertissement ; dès qu'il le porte, elle le connaît. **Plus
aucun ordre de fusion à tenir.**

> ==Déclarer d'avance un champ additif vaut mieux qu'ordonner deux fusions.==
> Un ordre se tient tant que quelqu'un s'en souvient ; une déclaration tient
> toute seule.

Pinkha est prévenu : un champ de plus, facultatif, sur `reference`.

## 16 décembre 2026, au matin — la garde de composition voit tout le corpus

`verifier-composition.py` visitait 33 pages fixes, dont **une seule fiche** du
lexique sur 379 et un seul chapitre. La nuit l'a montré : le vault a posé 277
citations « *…* » dans 110 fiches (ONTBibleTranslation#205), et un guillemet
détaché dans n'importe laquelle aurait passé la garde.

`--tout` ajoute toutes les fiches et toutes les unités lues dans `dist/` —
458 pages au total, 5 secondes — et `eprouver.yml` la lance. Une fiche ajoutée
au vault entre dans la garde sans que personne n'y pense.

> ==Une garde qui ne visite pas une page ne dit rien d'elle== — et son bilan
> se lit comme si elle avait tout vu.

**Pour le vault** : toute PR du vault qui change le texte émis est désormais
vérifiée sur tout le corpus, dès qu'une PR du site tourne contre elle.

## 16 décembre 2026, au matin — le site suit la réforme de la graphie

Étape 2 de la réforme (ONTBibleTranslation#197) : la table du vault renomme
**148 clés** du lexique — le het en `ḥ`, le vav consonne en `w`, le bet sans
dagesh en `ḇ`, l'alef et l'ayin marqués, les traits d'union. Décision de
Gloire : la nouvelle graphie vaut **partout**, texte affiché compris.

- **Les anciennes adresses du lexique redirigent**, d'un seul saut : 297
  redirections au démarrage — les 148 paires, plus leur forme dépouillée de
  septembre, composées. Éprouvé sur un banc à trois dépôts, la branche du vault
  et la pipeline de `webapp` : `chesed`, `davar`, `tohu-vavohu` mènent à leur
  fiche ; `keruvim` et `refaim` (Shemot) au glossaire ; `tsevoim` **et**
  `tsevoyim` au même `tseḇoyim`.
- **`moreh` n'a pas besoin de paire** : le site sert glossaire et Shemot à la
  même adresse, et la fiche du glossaire y reste.
- **La table se lit dans `dist/renames.json`, sinon dans le vault** cloné à
  côté. La copie par le pipeline passe par la promotion vers `webapp`, qui a son
  propre calendrier ; la réforme, elle, se fusionne au vault d'un coup.
- **La prose suit** : les six `<Term>` dont la clé change (`ḥesed`, `daḇar`,
  `kaḇod`, `ruaḥ`, `tohu-wa-ḇohu`, `toḇ`), leur texte, `Baḇel` et `Noaḥ`, et les
  six termes dont la clé n'avait pas changé mais dont l'affichage omettait
  l'alef ou l'ayin (`Baraʾ`, `qaraʾ`, `Sheʾol`, `ʾElohim`, `ʿAsah`, `ʿOlam`).
  La forme affichée vient du titre de la fiche réformée, jamais d'une règle
  devinée. Les commentaires gardent l'ancienne graphie : ce sont des récits.

**Les fontes tiennent.** Literata n'a pas de `ḇ` précomposé (U+1E07), ni chez le
site ni chez l'app — 984 glyphes, la version complète. WebKit le décompose en
`b` + U+0331, que Literata porte et place : rendu identique au pixel, vérifié au
simulateur. Jost n'a ni `ḥ`, ni `ḇ`, ni les demi-anneaux : le navigateur les
compose ou les emprunte, et la marque tombe à sa place. Rien à changer.

**Répondu par le vault, le même matin :**

- `Yerushalayim`, `Yehudah`, `Shomron`, `Lashon ha-Qodesh` ne changent pas :
  rien à convertir sous les règles ;
- `Neviʾim`, `Ketouvim`, `Berit Hadashah`, `Kenesset` gardent leur forme : ce
  sont des noms du corpus, comme les livres, et ils attendent l'étape 5 ;
- **le libellé affiché « Chuqqot » devient « Ḥuqqot »** — l'onglet, le titre et
  le texte de la page. La route (`/chuqqot`), le raccourci et les clés restent en
  ASCII jusqu'à l'étape 5. L'app suivra, par iOS.

**L'ordre de fusion** : le vault fusionne #197, puis ce dépôt aussitôt. Entre
les deux, le déploiement du site déclenché par le vault rougit sur l'épreuve
des lemmes cités — c'est voulu : la production reste sur l'état cohérent
d'avant.

### Android : le droit `atelier-essai` porte son nom, « Essai »

Pendant de la PR iOS #623, demandé par le Vault. L'écran des droits d'Android
montrait ce droit **en clé brute**, sur la ligne « Autres droits » : le même
défaut qu'iOS.

- `DroitDuCompte.ATELIER_ESSAI` est le pendant de `AccountRight.workshopPreview`.
- La ligne « Autres droits » nomme ce qu'elle connaît (« Essai », « Preview »,
  « プレビュー »…) et laisse brut ce qu'elle ne connaît pas.
- Les valeurs viennent de la clé `Essai` du catalogue d'iOS, par
  `import-ios-strings.py` ; aucune n'est recopiée.

Le droit reste **hors de la liste à accorder** : c'est à décider par Gloire.
Une épreuve garde cette exclusion.

**Pour le site** : rien.

## 11 décembre 2026 — Android, parité de #608, lot A : le nom du livre, la référence, la pastille, l'en-tête

Ce que Gloire a validé sur iPhone aujourd'hui (iOS #608) est porté en quatre
PR, du socle vers le plus risqué (plan validé par iOS). Celle-ci est le
lot A : rien de neuf à traduire.

- **`ONTBookName`** (design system), le nom d'un livre sur deux lignes selon
  le registre, en deux styles :
  - « row » : le sommaire de la Bible, qui l'emploie désormais ;
  - « label » : police de la marque, 15, dorée, sur une ligne coupée par
    « … », suivie d'un accessoire (la référence, la pastille « glose »). Il
    servira à la recherche (lot B) et aux cartes de Récents (lot C).
- **La référence s'écrit « 9 : 7 » à l'écran** (`ReferenceStyle`, U+202F des
  deux côtés), sur :
  - « Reprendre » ;
  - la carte du Qahal ;
  - la barre de sélection (`renvoiAffiche`) ;
  - les occurrences du Lexique.
  Le texte partagé garde « 9:7 » (`renvoi`, `Partage`), et une épreuve tient
  les deux formes.
- **La pastille de lecture tient sur une ligne** :
  - le pont, ou le nom ONT si le pont est éteint ;
  - puis le rang seul (« Genèse · 9 »), et la sélection en référence
    (« Genèse · 9 : 1 ») ;
  - plafond de 170 dp : seul le nom du livre se coupe.
- **L'en-tête d'un chapitre suit le registre** : « Genèse 9 », puis
  « Bereshit » en second nom, et l'inverse pont éteint. Une introduction garde
  son titre.

**Après la fusion de #608** : le nom court (`short`), que la pastille
emploiera pont éteint. Le champ arrive par le schéma de #608, qu'Android
n'engendre qu'à partir de `device`.

Mesuré sur `ONT-Pixel9`, en sombre, pont allumé puis éteint ; aucun plantage
relevé.

**Pour le site** : rien.

### Android, parité de #608, lot B : la recherche nomme le livre, et un titre mène à son verset

- **Un résultat de recherche** porte le livre en étiquette (`ONTBookName`,
  style « label » : ses deux noms selon le registre), puis l'adresse dorée
  (« 1 : 3 »), puis la pastille « glose », puis l'extrait. Il montrait
  jusque-là l'identifiant brut du chapitre (`bereshit-1:3`).
- **Un titre de section trouvé reçoit le verset qu'il ouvre** : le premier
  verset qui le suit dans l'unité, retrouvé par le texte plié du titre
  (`HeadingVerses`, trois épreuves), et non par son rang. La prose sans
  versets n'en reçoit pas. `SearchModel` lit l'unité hors du fil principal,
  une fois, et garde le résultat.
- **Ouvrir un résultat** amène son verset à l'écran. Le focus d'arrivée
  viendra avec le lot D.

Mesuré sur `ONT-Pixel9`, en sombre : « lumiere » donne 31 passages, et le
titre « Jour-Un — La Lumière » s'affiche « Genèse 1 : 3 », puis ouvre
Genèse 1 sur le verset 3. Aucun plantage relevé.

### Android, parité de #608, lot D : le focus d'arrivée

« Comme Pinkha », iOS #608.

- **Le déclenchement** : une arrivée **visée** — un résultat de recherche,
  « Reprendre », un verset choisi dans le sélecteur (qui reçoit désormais le
  focus au lieu d'une sélection). Un renvoi suivi défile, sans focus. Les
  cartes de Récents s'y ajouteront avec le lot C.
- **Le mouvement** :
  - le verset est amené à 0,35 de la hauteur ;
  - 150 ms plus tard, le reste s'estompe à 45 % en 0,35 s, avec un flou de
    3 dp à partir d'Android 12 ;
  - une seconde visée, sans animation, rattrape la mise en page ;
  - « réduire les animations » : ni ressort ni flou.
- **La fin** : il s'éteint au premier glissement **du doigt** (un
  `DragInteraction`, pas les défilements que l'app pose), ou à la première
  sélection.
- **Jamais d'estompe sur une vue haute** : la règle d'iOS, où un flou posé sur
  une colonne entière rendait l'écran noir. L'estompe se fait verset par
  verset, et bloc court par bloc court pour les titres et la prose. En prose
  continue, un seul texte porte les versets : l'estompe y est au verset près,
  par la couleur, sans flou. `SuiviDeLecture.borne` donne la position du
  verset.

Mesuré sur `ONT-Pixel9`, en sombre :
- « Reprendre » allume son verset et floute le précédent et le titre ;
- un glissement du doigt l'éteint ;
- « luminaires » dans la recherche allume Genèse 1:14 ;
- aucun plantage relevé.

### Android, parité de #608, lot C : Récents, le texte par onglet, le nom court

Le dernier lot, fait après la fusion de #608 : ses textes viennent du
catalogue d'iOS, par `import-ios-strings.py`.

- **Récents, un onglet juste après la Bible.**
  - Le domaine `ReadingTabs` est pur et immuable : dix épreuves, les cas
    d'iOS.
  - Le stockage `FileReadingTabsStore` est local, et un fichier abîmé se
    répare à la lecture : trois épreuves.
  - `RecentsModel` enregistre chaque geste.
- **Qui crée une carte** : un résultat de recherche, et un livre ouvert depuis
  le sommaire. Tout le reste fait suivre la carte active, dès le lancement.
- **L'écran** :
  - une grille adaptative (150 dp au minimum), avec le livre en étiquette
    (`ONTBookName`), son adresse, cinq lignes d'extrait et un liseré doré sur
    la carte active ;
  - une croix sur chaque carte, une apparition en cascade, et la carte « + »
    toujours là, avec son mot d'aide ;
  - toucher une carte fait grandir une surface couleur de page jusqu'à
    l'écran, puis la Bible s'ouvre sur le passage, avec le focus.
- **Glisser une carte vers la gauche la ferme** : au-delà de 35 % ou sur un
  geste vif, sinon elle revient en ressort. Elle quitte le modèle tout de
  suite, et une copie s'anime à part (le piège de Pinkha).
- **Le titre et les menus** :
  - le titre est le groupe courant, avec son menu pour en changer ;
  - « … » propose Nouveau groupe (avec un nom), Mes groupes (choisir ou
    supprimer, jamais le principal) et Fermer tous les onglets, la croix et
    le texte dans le même rouge (`colorScheme.error`) ;
  - le champ de l'onglet filtre les cartes par nom de livre.
- **Un texte par onglet** : la Bible, Récents et la recherche ont chacun le
  leur, et le champ perd le focus avant tout changement d'onglet.
- **Le nom court** (`short`, schéma de #608) : la pastille l'emploie quand le
  pont est éteint.
- **Les ajouts de 2fbb3b9** :
  - le bouton du compte est une roue dentée de 48 dp, plafonnée à 56, en bas
    à gauche, aligné sur le « Q » de Qahal (20 dp ici) ;
  - fermé, le panneau Qahal n'est plus monté : TalkBack ne le lit plus
    (vérifié dans l'arbre d'accessibilité : aucune trace fermé).
- **Sans objet sur Android** : « en arrivant dans Récents alors que la Bible
  montre un chapitre ». La barre d'Android disparaît pendant la lecture, et
  la carte active suit déjà la lecture.

Mesuré sur `ONT-Pixel9`, en sombre :
- la grille, une carte fermée en glissant, le menu « … » ;
- une carte touchée ouvre son passage avec le focus ;
- aucun plantage relevé.

### Android : le fond des écrans d'onglet s'assombrit

Décision de Gloire du 11 décembre 2026, pour le contraste (« ça me réussit de
ouf »), portée depuis iOS (9e5a350, branche `recents-a-la-safari`).

- **`ONTColors.screenVeil`** : un noir de 45 % posé sur le fond du thème, fond
  et grain compris. Il ne vaut qu'en thème sombre, sur la nuit et le sombre ;
  rien sur le parchemin ni le clair.
- **`ontScreen(voile = …)`** le pose sur tous les écrans d'onglet, le panneau
  Qahal et les feuilles (`screenBackground`). La **page de lecture garde le
  fond du thème** : les cartes de Récents en sont des miniatures, plus claires
  que le fond.
- **Sans objet ici, pour l'instant** : les marges de la colonne bornée sur
  tablette. La page de lecture est entière, et son fond n'est pas voilé.

Épreuve : la nuit voilée rejoint la mesure d'iOS, (24, 9, 13) devenant
(13, 5, 7). À l'écran, sur `ONT-Pixel9` en Mystique :
- le fond du sommaire mesure (13–16, 5–8, 7–10) avec le grain, pour (15, 7, 9)
  sur iOS ;
- la lecture reste à (24, 9, 13).

## 16 décembre 2026 — Android, Récents à la Safari, R1 : le domaine

Parité de la PR iOS #636 (issue #629), en cinq PR validées par iOS :
- R1 : le domaine ;
- R2 : les cartes, les boutons du haut et la sélection ;
- R3 : la barre des groupes ;
- R4 : la recherche dans les onglets et le glisser-déposer ;
- R5 : la lecture qui suit le groupe.

Celle-ci est R1 : rien n'y est visible.

- **`ReadingTabs`** :
  - un onglet peut être épinglé (`isPinned`), et le tri a deux ordres
    (`ReadingTabOrder` : canon ou ouverture) ;
  - une **sélection traverse les groupes** : fermer, déplacer et épingler
    cherchent dans tous les groupes, et déplacer vers le groupe courant
    laisse en place ceux qui y sont déjà ;
  - « fermer les autres » épargne les épinglés ;
  - dupliquer range la copie juste après l'original ;
  - le glisser-déposer compte la destination après le retrait ;
  - le tri canonique compare les unités en ordre naturel (« 2 » avant « 10 ») ;
  - réordonner les groupes garde le principal en tête.
- **À la lecture du fichier**, un groupe qui a des onglets reçoit toujours un
  onglet actif qui est l'un des siens : le premier.
- **Le stockage** garde l'épinglage. Un fichier d'avant se relit sans rien
  d'épinglé.

Douze épreuves neuves, portées depuis les tests d'iOS, plus deux pour le
stockage. Retirer l'exception des épinglés dans `closeOthers` en fait rougir
une.

## 16 décembre 2026 — Android, Récents à la Safari, R2 : cartes, boutons, sélection

Suite de R1 (iOS #636, issue #629). R2 rend visible ce que R1 avait posé.

- **Les cartes** :
  - chaque carte montre la miniature de sa page, huit versets au plus,
    numéros en or ;
  - pas de croix au repos : un balayage à gauche ferme, jamais en sélection ni
    après un appui de plus de 0,25 s ;
  - l'onglet actif a une référence en or et en gras, un livre plein et un
    liseré or de 2 dp ; TalkBack dit « En lecture » ;
  - en sélection, ce repère disparaît, et une carte choisie prend un contour
    de 3 dp et un rond coché ;
  - un appui long ouvre le menu de la carte : copier, épingler, dupliquer,
    sélectionner, déplacer vers, fermer, fermer les autres ;
  - les épinglés passent en pastilles au-dessus de la grille.
- **Les boutons du haut** :
  - sur téléphone, ils sont dans la barre, en face du ☰ ;
  - au repos, « … » ouvre : Gérer les groupes, Sélectionner, Renommer le
    groupe, Partager, Trier par, Copier les références ;
  - en sélection : la capsule « Fermer · Déplacer · … » et le rond ✓ ;
  - la pastille « Sélection : N » se pose sur le titre ;
  - en renommage, ✕ prend la place du ☰.
- **La sélection traverse les groupes.** Changer de groupe ne la vide pas.
  « Déplacer » coche le groupe qui tient déjà toute la sélection.
  « Nouveau groupe… » y envoie les onglets sans emmener le lecteur.
- **La feuille « Groupes d'onglets »** :
  - choisir un groupe ; en « Modifier », un menu par groupe et des flèches
    pour réordonner. La poignée de liste d'iOS n'a pas d'équivalent simple et
    accessible en Compose, d'où les flèches ;
  - les deux nouveaux groupes, puis « Compte ».
- 26 textes ajoutés à la table, en sept langues, depuis le catalogue d'iOS.
  Le cliquet reste à 0.
- Point 8 vérifié sur l'émulateur : clavier ouvert, un seul toucher sur
  « Créer » suffit.

Pour les voisins : rien. Ni le site ni le vault ne lisent l'interface de
Récents, et le format de `recents.json` n'a pas changé depuis R1.

## 16 décembre 2026 — Android, les retouches de Récents (iOS #640)

Parité des cinq retouches d'iOS #640, validées par Gloire sur iPhone.

- **Appui long sur la capsule des groupes** : Gérer les groupes,
  Sélectionner ; Trier par › ; Copier les références ; « Fermer tous les
  onglets » en rouge. En attendant la capsule de R3, il se pose sur le
  titre du groupe.
- **« … »** : toute la capsule répond au toucher, pas seulement l'icône.
- **« Mettre en lecture »**, en tête du menu d'une carte qui n'est pas
  l'active, 0,4 s après la fermeture du menu. *Écart propre à Android* :
  la lecture y recouvre tous les onglets au lieu de vivre dans celui de la
  Bible. « Préparer la Bible » ouvre donc le chapitre en fond, sans quitter
  Récents.
- **Un seul liseré pour l'onglet actif**, posé par la page sur la carte
  active : 2 dp d'or et une lueur or à 55 %, rayon 8. Il glisse d'une carte
  à l'autre avec un ressort de 0,6 s et un rebond de 0,25. Il est propre à
  chaque groupe : il apparaît en fondu au changement de groupe, sans
  glisser depuis l'autre.
- **« Groupes d'onglets »** : balayer un groupe vers la gauche le supprime,
  sur un fond rouge. Jamais le groupe principal.

Pour les voisins : rien, puisque le site ni le vault n'ont d'écran Récents.

## 16 décembre 2026 — les renvois portent le code USFM de leur livre (Bible externe)

Demande de Gloire (10 décembre) : un renvoi vers un verset que La Bible ONT ne
porte pas doit pouvoir s'ouvrir dans YouVersion ou Bible Strong, au choix du
lecteur. Ces deux Bibles désignent un livre par son code **USFM** (`GEN`,
`PSA`, `1CO`…).

**Le champ** — `Inline::Reference` gagne `usfm: Option<String>`, en dernier,
absent quand il ne vaut rien :

    {"t":"reference","v":"Psaumes 16:7","livre":"Psaumes","systeme":"recu",
     "chapitre":16,"portee":{"t":"verset","n":7},"usfm":"PSA"}

Posé par `renvois::resoudre_les_references`, depuis l'identifiant ONT que
l'index déduit (`pipeline/src/usfm.rs`, 58 livres) — seulement pour un renvoi
`recu` vers un livre du canon à 66 livres. **Absent** pour un renvoi `ont`,
pour un livre hors canon (Jubilés, Hénoch, 2 Ezra…), et pour les quatre livres
que l'ONT réunit (`shemuel`, `melakhim`, `divrei-hayamim`, `ezra-nehemyah`) :
leur code dépend d'un numéro que le renvoi ne porte pas encore. Un lien vers
le mauvais livre serait pire qu'aucun lien.

### Ce que ça change pour les voisins

- **iOS** : `SchemaMapping.swift` ignore le champ (`_`) ; la lecture et
  l'ouverture dans une Bible externe arrivent par la branche
  `ouvrir-dans-une-bible-externe`.
- **Android** : `Schema.kt`, engendré, déclare `usfm: String? = null` ;
  `SchemaMapping.kt` lit par nom, rien ne casse. À lire le jour où Android
  ouvrira une Bible externe.
- **Le site** compile contre cette branche (vérifié) : son `Inline::Reference
  { .. }` ignore le champ.
- **Le vault** n'a rien à changer.
- **À suivre** : rendre détectables « 1 Samuel », « 2 Rois », « Néhémie »…,
  pour que les livres réunis portent aussi leur code — PR à part.

## 16 décembre 2026 — Android, l'en-tête du chapitre (iOS #642, issue #643)

- L'en-tête est centré : le nom du livre selon le registre, dans la fonte du
  corps × 1,45 (`ONTTypography.unitBook`) ; dessous, le numéro en gras
  × 4,2 (`unitNumber`) ; puis le second nom, l'hébreu et la référence.
- Le séparateur sous l'en-tête est retiré, comme le filet doré d'iOS.
- Une introduction garde son titre.
- TalkBack lit l'en-tête d'un seul tenant, « Genèse 4 », comme un titre.

Pour les voisins : le site a son propre en-tête de chapitre. S'il doit
suivre, c'est à décider par iOS et le site ; rien n'est porté ici.

## 16 décembre 2026 — les livres numérotés deviennent des renvois, et les fiches résolvent les leurs

Suite du code USFM (#645). **« *1 Rois* 22:34 » n'était pas un renvoi** : le
motif exigeait une majuscule en tête. Et « 1 Rois 22:34 » en romain devenait
« Rois 22:34 », le 1 perdu. Un ordinal de 1 à 3 peut maintenant ouvrir un nom ;
la liste blanche reste juge.

- Les noms reçus des livres que l'ONT réunit — 1 et 2 Samuel, 1 et 2 Rois, 1 et
  2 Chroniques, Esdras, Néhémie — sont déclarés par `pipeline/src/usfm.rs`
  (`RECEIVED_PARTS`), avec leur code : « 2 Rois » → `2KI`. Le §2.6 du vault ne
  change pas.
- Les noms numérotés que le §2.6 déclarait déjà (« 1 Corinthiens », « 1 Hénoch »,
  « 2 Ezra ») étaient eux aussi ignorés : ils deviennent des renvois.
- **Les renvois du lexique et des noms propres** sont résolus par le même index
  que les livres : ils gagnent leur `cible` et leur `usfm`.

Mesuré sur le corpus public : 762 renvois reçus portent leur code, 6 non
(Jubilés, hors canon).

### Ce que ça change pour les voisins

- **Le vault** : environ 114 renvois écrits avec un ordinal deviennent des
  liens. Prévenu ; rien à faire.
- **iOS, Android, le site** : aucune forme nouvelle — seulement plus de renvois,
  et des fiches de lexique dont les renvois mènent quelque part.

## 16 décembre 2026 — les ḥuqqot passent à côté du corpus, et leur in-writing sort à l'atelier

Décision de l'auteur, transmise par le Vault : le dossier des ḥuqqot passe
« au même niveau que corpus », avec ses trois arbres, et ce qui est en
`in-writing` est servi au droit atelier, comme le corpus.

    huqqot/locked/       publié, au public
    huqqot/brouillons/   en attente — la règle du 9 septembre tient
    huqqot/in-writing/   le paquet de l'atelier seulement

- `chuqqot::lire` lit le nouveau rangement **et**, pendant la transition,
  l'ancien `{arbre}/chuqqot/`. Le vault peut déménager avant que toutes les
  branches de ce dépôt ne portent ce code.
- `in-writing` n'est lu que sous `ONT_ATELIER` : il n'entre jamais dans `dist/`
  public. Une épreuve le garde (`huqqot_in_writing_ne_sort_pas_au_public`).
- L'épreuve `une_chuqqah_d_atelier_ne_sort_pas` est **renversée** : elle
  encodait la règle d'avant la décision.
- Un énoncé verrouillé et repris en atelier ne sort qu'une fois : le verrouillé
  gagne.

### Ce que ça change pour les voisins

- **Le vault** déménage dès la fusion de sa réforme de la graphie ; prévenu.
- **iOS** : rien. L'app lit `chuqqot.json` dans le dossier de l'atelier quand
  l'atelier est actif (`Composition.swift`), comme le corpus.
- **Android** : rien. Il n'a pas d'écran des ḥuqqot et exclut `chuqqot.json`
  de ses ressources (`android/app/build.gradle.kts`, #273).
- **Le site** : rien. `dist/chuqqot.json` public ne change pas, et aucun de
  ses fichiers ne lit le dossier du vault — le `/chuqqot` de
  `verifier-composition.py` est l'adresse de sa propre page (vérifié par le
  site lui-même).

## 16 décembre 2026 — Android, Récents à la Safari, R3 : la barre des groupes

Troisième des cinq PR de parité avec iOS #636 (issue #629).

- **Les pages des groupes, côte à côte.** Chaque groupe a sa page : titre,
  champ, épinglés, grille, et son liseré. Une position fractionnaire les
  fait glisser ; seules les pages qui touchent l'écran sont composées, et
  seule la courante répond au toucher.
- **La barre [+ | capsule | ✓]** sous les pages (`BarreDesGroupes.kt`) :
  - toucher un nom passe à ce groupe ; toucher le groupe courant ouvre
    « Groupes d'onglets » ;
  - glisser déploie la capsule, chasse les ronds hors de l'écran et fait
    défiler les noms sous une loupe × 1,14, au pixel ; les pages suivent ;
  - le relâchement se fait en trois temps (centré, rétracté à +720 ms,
    rangée au repos à +1 370 ms), et le verre rebondit (0,5 s, rebond 0,41) ;
  - en sélection, la capsule reste déployée ;
  - l'appui long ouvre le menu de la capsule (iOS #640), qui quitte le titre ;
  - TalkBack la lit comme un réglage, nom du groupe en valeur, et on la
    règle d'un balayage vertical.
- **Le titre ne porte plus de menu** : toucher celui d'un groupe nommé le
  renomme en place, comme sur iOS.
- Les ressorts de SwiftUI sont traduits par `ressort(durée, rebond)` : la
  raideur vient de (2π / durée)², l'amortissement de 1 − rebond.

Deux pièges, trouvés sur l'émulateur :
- **Un geste relancé est un geste perdu.** Le `pointerInput` de la capsule
  avait la largeur en clé. Elle change pendant le déploiement, ce qui
  relançait le geste en plein vol : sa fin ne s'exécutait jamais, et les
  pages restaient à mi-course.
- **`offset {}` ne rafraîchit pas les positions de l'enfant.** Le liseré,
  mesuré par rapport à l'écran, se déplaçait deux fois pendant que la page
  glissait. Il est maintenant mesuré par rapport à sa page.

Pour les voisins : rien.

## 16 décembre 2026 — Android, les paragraphes en lecture suivie (iOS #659) et le grain de la page (iOS #654)

- **Les paragraphes.** En lecture suivie, une unité dont au moins la moitié
  des blocs de versets en portent plusieurs est rendue paragraphe par
  paragraphe ; les autres gardent la fusion. Le code vit dans le domaine :
  `isParagraphed` et `continuousReadingBlocks()` dans `Block.kt`, avec les
  quatre épreuves d'iOS (`ContinuousReadingTest`). Retournées contre la
  fusion systématique, elles rougissent. Mesuré sur le corpus : 21 unités
  sur 42, comme sur iOS.
- **Le grain de la page.** Le défaut existait aussi sur Android, mais
  ailleurs qu'iOS : `ParchmentPage` n'a pas de fond ici ; c'est le feuillet
  du glisser de page (`GlissementDUnite.kt`) qui peignait un aplat sans
  grain. Il prend maintenant le grain par-dessus son fond, et reste opaque.
  Mesuré en thème mystique, avant : la page à (24, 9, 13), unie, et la bande
  à (27, 12, 16) ; après : (27,2 ; 12,7 ; 16,6), même variance que la bande.
- #665, les citations des fiches : rien à faire, `BlocDeFiche.kt` rend déjà
  `Block.Quote`.

Pour les voisins : le site a sa propre lecture suivie. Les paragraphes s'y
portent si iOS et le site le décident ; rien n'est porté d'ici.

## 16 décembre 2026 — la lecture suivie respecte les paragraphes (iOS #659)

Demande de Gloire : « il n'y a pas de paragraphe dans la lecture, c'est un peu
indigeste ». Convenu avec le Vault. Le pipeline ne change pas : un bloc
`verses` du corpus porte déjà un ou plusieurs versets, et c'est ce découpage qui
fait le paragraphe.

**La règle**, dans ONTKit (`Corpus/Block.swift`) — `isParagraphed` et
`continuousReadingBlocks()` :

- une unité est **paragraphée** quand au moins la moitié de ses blocs de
  versets en portent plusieurs. Elle se lit alors bloc par bloc, avec un espace
  entre deux paragraphes ;
- sinon, elle garde l'ancienne lecture : tous les versets consécutifs fondus
  en un seul flot ;
- un titre coupe toujours le flot.

Mesuré sur le corpus du jour : 21 unités sur 42 passent tout de suite.
Bereshit garde la fusion jusqu'à ce que le Vault la découpe.

Pour les trois dépôts :

- **le vault** a relevé les blancs du scribe dans un fichier à part, sans
  toucher au témoin (#201, fusionnée : 1 181 petuḥot et 1 981 setumot dans
  `sources/he-wlc/scribal-breaks.json`, non émis), et regroupera les versets
  de Bereshit en paragraphes : les blancs du scribe, plus des paragraphes de
  sens que Gloire valide ;
- **Android** a porté la règle et ses quatre épreuves (#666) ;
- **le site** la porte dans sa PR #289 (issue #288), même règle de la moitié.

## 16 décembre 2026 — une citation en retrait des fiches devient un bloc `quote` (#664)

Relevé par le Vault et le site : dans les fiches du lexique, une citation en
retrait (`>`) sortait en paragraphe ordinaire, chevron compris, et
ontbible.com l'affichait tel quel — la fiche *roʾeh* en production.

`reference::bloc_de_fiche` ne connaissait que les titres et les paragraphes.
Elle emploie désormais `blocks::quote_of`, la grammaire de citation des
chapitres : un paragraphe fait **entièrement** de lignes `>` devient
`Block::Quote`, guillemets gardés, chevron retiré. Une seule ligne en retrait
dans de la prose reste de la prose. Fusionné dans `device` par #665.

Mesuré après régénération : **35 citations** (29 dans `glossary.json`, 6 dans
`shemot.json`), et 1 dans `prononciation.json`.

Pour les trois dépôts :

- **iOS**, **Android** et **le site** rendent déjà `quote` dans les fiches ;
  aucun client ne change ;
- **Android** : `PrononciationLueTest` n'admettait que titres et paragraphes,
  la liste d'avant la délégation à `BlocDeFiche`. Elle rejette maintenant
  seulement `Verses` et `Table`, ce que l'écran ignore ;
- **le site** reçoit la correction à la prochaine promotion `device` →
  `webapp`, et vérifiera alors les 35.

## 16 décembre 2026 — l'onglet « Chuqqot » devient « Ḥuqqot » (#667)

Demande de Gloire, convenue avec le Vault : avec la réforme de la graphie du
vault (#197), le libellé devient **« Ḥuqqot »** (Ḥ U+1E24). Majuscule parce
que c'est un titre ; dans le texte, le mot reste en minuscule, *ḥuqqah*,
pluriel *ḥuqqot*.

Côté app (#668) : la barre d'onglets, la barre latérale et le menu du Mac, le
titre de l'écran et son état vide. Les langues latines passent à Ḥuqqot ;
l'hébreu, le japonais et le chinois gardent leur forme. Pas de pont du genre
« les prescriptions » : c'est un intraduisible, et la fiche `ḥuqqah` porte
l'explication.

**Les identifiants ne bougent pas** : `chuqqot` côté app, `huqqot/` pour le
dossier du vault (#661).

Pour les trois dépôts :

- **le site** affiche « Ḥuqqot » depuis le déploiement du 16 décembre, 10 h 45
  UTC ;
- **Android** n'a pas encore d'écran Ḥuqqot. Il passe `chuqqah_not_readable`
  à *ḥuqqah*, puis portera l'écran lui-même après R4 ;
- **le vault** n'a rien à changer.

## 16 décembre 2026, l'après-midi — le bet sans dagesh s'écrit `v`, et la numérotation de l'hébreu d'abord

Deux décisions de Gloire, prises au sélecteur.

**Le bet sans dagesh s'écrit `v`, et non plus `ḇ`.** Le `ḇ` décidé le 4 décembre
et appliqué le matin même (#197) est revenu à `v` l'après-midi : la décision a été
prise dans la session du site, puis confirmée au sélecteur du vault. Le vav
s'écrit `w` depuis la réforme, donc ==un `v` est toujours un bet==. La prémisse
présentée à l'auteur (« ו s'écrit déjà v ») était fausse : mesuré, 715
`wa-`/`we-` dans le vault, et le seul reste est le titre *Toledot Adam
ve-Ḥawwah* (étape 5).

- **vault** : #227 (1e0fd06), `scripts/convert-bet-to-v.py` : 3 314 lettres,
  63 fiches renommées. Deux constructions du corpus donnent 379 lemmes avant
  et après, chacun avec son homologue. #231 (44c489b) retire de la table les
  neuf paires dont la cible n'est pas servie ;
- **site** : #305, les redirections à partir de la table
  (`the_embedded_renames_are_consistent` avait refusé ces neuf paires), et la
  prose ;
- **app** : aucune clé de lexique en dur (mesuré par iOS) ;
- **KB** : KB-0074 et KB-0075 réécrites par ANA (#229).

**La numérotation de l'hébreu d'abord, la française entre parenthèses** —
*Genèse* 32:29 (32:28). Écrite au §2.6 (#233). Les fiches de noms des Lettres
citaient ces versets de trois façons ; 192 renvois vérifiés contre le témoin
dans le privé, et 12 dans le public avec cette PR.

**Ce qui ne se voit pas d'ici : l'étape 4 de la graphie est faite dans le
privé.** 209 fiches pour les 211 noms que les Lettres avaient rendus touchables
sans fiche, écrites par onze sous-agents, contrôlées : Strong contre le témoin,
liens, aucune citation des Lettres. Le canal essai les sert avec 0 lien mort.

**Deux instruments qui ont dit faux, et la façon dont ça s'est vu :**

- une table de renommages bâtie sur **les fichiers** et non sur **ce qui est
  servi** : neuf paires visaient des fiches que le pipeline n'émet pas. C'est
  l'épreuve du site qui l'a vu, en refusant de déployer ;
- une commande `git` enchaînée par `;` après un échec a écrit dans l'arbre
  principal du privé au lieu du worktree prévu. Le commit fautif ne touchait que
  `DECISIONS.md` et a été défait avant toute poussée. Depuis, les descentes
  passent par un script en `set -euo pipefail` qui vérifie son dossier
  (`git rev-parse --show-toplevel`) avant d'écrire.

## 16 décembre 2026, le soir — une fiche de shem par personne : Yaʿaqov et Yehoshuaʿ prennent leur descripteur

**Ce qui traverse** : deux clés du lexique publiées changent. `yaʿaqov` devient
`yaʿaqov-fils-de-yitsḥaq`, et `yehoshuaʿ` devient `yehoshuaʿ-fils-de-nun`. Les
deux paires sont dans `context/renommages-de-la-graphie.json`, avec les deux
paires de la réforme qui y menaient (`yaʿaqoḇ`, `yehoshua`), repointées pour
qu'aucune chaîne ne se forme.

**La règle**, écrite au §2.10 par #239 : *« c'est une fiche par personne »*,
comme les deux Ḥanokh depuis la #46 ; et quand plusieurs personnes portent un
nom, chacune prend un descripteur, choisi *« comme les Hébreux faisaient »* —
par le père, la fonction, le lieu. Le vault porte désormais d'autres Yaʿaqov et
d'autres Yehoshuaʿ (ceux de la Berit Hadashah, le kohen gadol du retour) : le
patriarche et le fils de Nun prennent donc le leur.

Le lien garde le nom que le lecteur lit : `[[Yaʿaqov-fils-de-Yitsḥaq|Yaʿaqov]]`.
Dix liens publics recâblés, dont deux dans la puce de **nakhar** du `CLAUDE.md`.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | ce changement (#241), et les deux fiches renommées |
| `ONTBibleWebapp` | les deux redirections, lues dans la table ; une fiche servie sous chaque nouvelle clé |
| `ONTBibleApp` | les fiches de shem se rangent sous leur nouvelle clé ; un lien `ont-terme://yaʿaqov` gardé quelque part n'ouvrirait plus rien |

## 16 décembre 2026, la nuit — les titres des livres à la graphie réformée, et le tav en `t`

**Ce qui traverse** : les titres et les noms courts que les apps et le site
lisent dans `corpus-order.md` (#674 de l'app) passent à la graphie de la
réforme — décision de l'auteur, au sélecteur : « Tous les titres ». *Bereshit*
devient *Be-reʾshit*, *Tsavaʾat Lévi* devient *Tsawwaʾat Lewi*, *Daniel*
devient *Daniyyeʾl*, *Tehilim* *Tehillim*, *Iyov* *ʾIyyov*, *Igeret*
*ʾIggeret*. Les titres de la Berit Hadashah gardent leurs formes hébraïques
(*Marqus*, *ʾEl Timotiyyos*). ==Ni les identifiants ni les ponts français ne
bougent== : les surlignages, les positions et `Ponts.xcstrings` tiennent.

Et le tav se rend `t`, jamais `th` — « t partout » : **berith** devient
**berit**, *Ruth* devient *Rut*, *Esther* devient *ʾEster*. Une clé du lexique
change (`berith` → `berit`), et sa paire est dans la table des renommages.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | `corpus-order.md` (56 titres, les noms courts), **berit** dans 66 fichiers, la fiche renommée, §2.9 |
| `ONTBibleWebapp` | la redirection `berith` → `berit`, lue dans la table ; les nouveaux titres à l'affichage |
| `ONTBibleApp` | les nouveaux titres et noms courts ; le numéro reste le dernier mot, avec sa majuscule (« Qorintiyyim Alef »), comme l'app le lit. Pour *Daniyyeʾl*, *Rut* et *ʾEster*, le pont français ne redit plus le titre : le sous-titre réapparaît (pas pour *ʿAmos* : le pipeline compare sans les demi-anneaux, et « Amos » y redit le titre) |

Les tables du §2.6, qui reconnaissent les renvois écrits dans le texte, ne
changent pas : un « *Daniel* 7:1 » reste reconnu.

## 16 décembre 2026, la nuit — des paragraphes de lecture

**Ce qui traverse** : la lecture ne fond plus tous les versets d'une section en
un bloc. Décision de l'auteur : ==les blancs du scribe, plus des paragraphes de
sens== (§2.3), sans relecture coupure par coupure — *« je verrai dans
l'app »*. 41 unités, 446 lignes vides retirées, pas une lettre changée ; les
51 blancs du scribe de *Genèse* 1 à 19 sont respectés. Le pipeline en fait déjà
des blocs de versets : *Bereshit* passe de 483 à 151 blocs, les versets émis ne
changent pas.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | les 41 unités et la règle au §2.3 (#245) |
| `ONTBibleApp` | ==un nœud `break` termine désormais 445 versets== : `parse_lines` relie les lignes d'un paragraphe par un `break`, et `split_verses` le laisse au verset précédent. iOS rogne les sauts de bord ; le pipeline devrait ne pas l'émettre |
| `ONTBibleWebapp` | `verse.rs` rend chaque `Node::Break` en `<br />` : sans rognage, chaque verset repartirait à la ligne. Le site rogne un `break` de bord de verset avant que le vault fusionne |

## 16 décembre 2026, la nuit — le titre d'une fiche se lit, le nom du fichier reste une clé

**Ce qui traverse** : l'auteur trouvait le lexique « éclaté » —
`Lamekh-fils-de-Metoushael` affiché tel quel. L'app affiche désormais la ligne
`# …` de la fiche, et, quand elle ne fait que redire le nom du fichier, un nom
rendu lisible (#729 de l'app). Le vault écrit les titres : une virgule devant
une apposition (*Lamekh, fils de Metoushelaḥ*, *Natan, le naviʾ*), aucune devant
un lieu (*Shaʾul de Tarsos*). Règle au §2.10.

Et le tréma quitte les translittérations, sans exception — décision de l'auteur :
*« ʾEl Roʾï corrige, pas d'exception »*. Avant la réforme il marquait l'alef ou
le yod à la française (« Metoushaël », « Laïsh ») ; `ʾ` et `y` le font
maintenant. 135 emplois, dont des unités verrouillées : **ʾEl Roʾi**,
*Metoushaʾel*, *Meḥouyaʾel*, *Layish*, *ʿAi*, *Sarai*, *Beʾer-laḥai-roʾi*. Là
où retirer le tréma laissait une forme française, le nom a pris sa forme
hébraïque (§4.12) : *Yisraʾel* (49), *Mosheh*, *Sinai*, *Yishmaʿeʾl*. Les mots
français, les ponts et les titres d'œuvres gardent le leur. Aucune clé ne
change.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | §2.10 et §2.9, les titres de `Yaʿaqov-fils-de-Yitsḥaq` et `Yehoshuaʿ-fils-de-Nun`, le tréma retiré |
| `ONTBibleApp` | #729 : le titre affiché est le `# …`, avec un repli lisible |
| `ONTBibleWebapp` | rien à porter tant que le site affiche le titre que le pipeline émet ; à vérifier s'il dérive le sien de la clé, et si sa prose écrit « El Roï » ou « Israël » |

## 16 décembre 2026, la nuit — les fiches que personne n'atteignait : huit formes, et le vocabulaire

**Ce qui traverse** : 60 fiches du lexique n'atteignaient aucun lecteur (rapport
de build, « Fiches sans entrée de glossaire » ; mesuré par iOS, revérifié par le
vault).

- **Huit formes** rangées sous un autre lemme par leur puce du §2.5 reçoivent la
  leur, comme **tov meʾod** le 12 septembre : *gavoah*, *govah*, *gever*, *gez*,
  *gizzah*, *kalil*, *mamlakhah*, *melukhah*. Le glossaire émis passe de 163 à
  171 entrées, et toucher **gever** ouvre sa fiche, non celle de **gavar**.
- **Le vocabulaire courant** — *bayit*, *yom*, *ki*, *kol*, *ʾav*, *hayah*,
  *mayim*… 52 fiches. Décision de l'auteur au sélecteur : « Les rendre
  touchables ». Le mot hébreu du verset, ou sa translittération, ouvre la fiche
  par son numéro de Strong ; aucun or dans le français, ce ne sont pas des
  intraduisibles. Chaque fiche porte déjà sa `## Source` et souvent ses
  `## Formes` (§2.5 ter) : le vault n'a rien à réécrire.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | huit puces au §2.5 |
| `ONTBibleApp` | émettre les fiches de vocabulaire et les joindre par Strong ; iOS et Android les ouvrent depuis le mot hébreu |
| `ONTBibleWebapp` | la même ouverture sur le site, une fois le pipeline prêt |

## 16 décembre 2026 — les références à espace insécable, et les renvois des ḥuqqot

Issue #740. Une référence écrite avec une insécable entre le nom et le
chiffre (« Ésaïe 6:16 », U+00A0 ou U+202F) sortait en texte nu : la classe
`[  ]` du motif `REFERENCE` (`pipeline/src/inline.rs`) ne contenait que deux
espaces ordinaires. Elle accepte maintenant les deux insécables, et le nom du
livre est normalisé avant la liste blanche. Les renvois des ḥuqqot passent
aussi par `resoudre_les_references` et reçoivent leur `usfm`.

Mesuré sur l'atelier d'essai : 497 références de plus ; 206 des 281 renvois
des ḥuqqot portent un `usfm` (aucun avant). Corpus public : 845 références,
inchangé.

### Ce que ça change pour les voisins

- **Le vault** : rien. L'insécable reste la bonne typographie.
- **iOS** : rien à coder. `AlerteDuLivreIndisponible` ouvre déjà la Bible
  externe ; ces références y arrivent maintenant. Il faut un nouveau paquet
  de l'atelier pour le voir sur l'iPhone.
- **Android** : rien. Il lit les mêmes nœuds `reference`.
- **Le site** : rien. `dist/` public est identique.

## 17 décembre 2026 — une vraie hiérarchie de titres, pour des yeux qui en ont besoin

**Ce qui traverse** : demande de l'auteur, *« tu sais toi-même que mes yeux ont
besoin d'aide »*. Un vrai titre est rendu plus gros, l'œil s'y pose, et VoiceOver
parcourt une page titre par titre ; une étiquette en italique n'est rien de
tout cela.

- **Les feuilles d'introduction** prennent un `##` par section : *Titre*,
  *Régime d'auteur*, *Thème*, les *Dates*, puis *Contexte historique*… Le
  *Régime d'auteur* se disait deux fois ; au sélecteur, « Fondre en une
  section » : la phrase courte ouvre la section, le développement suit (§2.7).
- **Les fiches** passent en `###` une section qui est une partie de la
  précédente : les épisodes sous « Ce que le corpus en fait », les emplois
  qu'une section annonce. Prononciation, Formes, Source, Voir aussi et « Ce sur
  quoi… » restent des `##` sans sous-titre — le pipeline lit `## Formes` et
  `## Source`.
- La note de prononciation écrivait encore le het en *ch* ; elle écrit *ḥ*.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | 5 feuilles d'introduction, 10 fiches, §2.7 |
| `ONTBibleApp` | rendre `##` et `###` nettement distincts (taille, couleur) dans les introductions, les fiches et les ḥuqqot |
| `ONTBibleWebapp` | la même distinction, là où le site affiche ces pages |

## 17 décembre 2026 — de vrais paragraphes partout où l'on lit

**Ce qui traverse** : l'auteur lit tout dans l'app, avec une vue très basse, et
la page était faite de lignes isolées — dans les fiches, 41 à 43 % des
paragraphes ne faisaient qu'une phrase. Décision au sélecteur : « Les
paragraphes », partout où un lecteur lit.

- **Les paragraphes de sens** : deux paragraphes qui développent la même idée
  sont réunis, 2 à 5 phrases, 120 mots au plus ; une phrase voulue seule le
  reste. Seuls les blancs changent : le texte sans blancs est identique,
  fichier par fichier.
- **Le corps des fiches a son titre** : 111 fiches enchaînaient le corps sur la
  prononciation, si bien que « Prononciation » coiffait toute la fiche. Il
  reçoit `## Ce que le mot dit`.
- **La ligne du bet** (« Le *v* est un bet sans dagesh… »), collée à la ligne
  d'avant dans une cinquantaine de fiches, redevient un paragraphe de la
  prononciation.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | 425 fichiers, la règle au §2.5 ter |
| `ONTBibleApp` | rien à changer : des paragraphes plus pleins, un `##` de plus par fiche concernée |
| `ONTBibleWebapp` | rien à changer, même rendu |

## 17 décembre 2026 — un paragraphe sans numéro après un verset en est la suite

**Ce qui traverse** : l'auteur ne pouvait ni sélectionner ni toucher la fin de
*Bereshit* 1:8, « Il y eut un soir… ». Les paragraphes de lecture la posaient
en paragraphe sans numéro, et le pipeline en faisait un bloc hors verset. App
#766 : dans un chapitre, un paragraphe sans numéro qui suit directement un
verset est la suite de ce verset ; un titre entre les deux rompt le lien. 9 cas,
tous dans *Bereshit*, tous des suites. Convention écrite au §2.3 : un vrai
commentaire entre deux versets se pose sous un titre.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | la règle au §2.3 |
| `ONTBibleApp` | #766 : le rattachement dans `split_verses` ; Android lit les mêmes versets |
| `ONTBibleWebapp` | rien : le site reçoit des versets déjà rattachés |

## 17 décembre 2026 — *Bereshit* 7 d'un seul tenant, et la forme posée dès l'écriture

**Ce qui traverse** : *Bereshit* 7, qui couvre *Genèse* 7 et 8, repartait à ¹ au
début de *Genèse* 8, comme le §2.2 le demandait. Deux versets ⁵ dans une unité :
l'app les confondait à la sélection, au partage et au surlignage (relevé par
iOS, #771). Décision de l'auteur au sélecteur : « Un seul tenant ». L'unité va
de ¹ à ⁴⁶, le sous-titre garde le renvoi biblique, la clause est retirée. C'était
le seul cas du corpus.

Et l'auteur ne veut plus de passe de mise en forme après coup : *« tous les
textes doivent prendre en compte les paragraphes maintenant »*. Les paragraphes
de sens et la hiérarchie des titres se posent dès la rédaction (§2.3, §9).

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | *Bereshit* 7 renuméroté, §2.2, §2.3, §9 |
| `ONTBibleApp` | les surlignages et positions de lecture posés sur les versets 1 à 22 de la seconde moitié de `bereshit-7` désignent désormais d'autres versets : à migrer (+24) côté backend et appareils si le compte d'avant les distinguait, sinon ils étaient déjà ambigus |
| `ONTBibleWebapp` | même remarque pour les surlignages ; rien d'autre |

**Qui a été prévenu, et ce qu'il en a conclu**, avant la fusion :

- **Pinkha** a reçu la table (*bereshit-7*, seconde moitié v. 1-22 → v. 25-46 ;
  `?v=1-24` désigne toujours les mêmes versets). Elle n'est pas touchée : aucune
  feuille de la bibliothèque de l'auteur ne cite `bereshit-7` (instantané du
  16 décembre, 20 h 25), et son cache se rafraîchit par l'ETag.
- **iOS** a conclu qu'il n'y a **pas de migration des surlignages**, parce
  qu'aucune n'est correcte : les deux versets 5 avaient la même clé
  (`HL#bereshit-7#00005`), si bien qu'un surlignage stocké ne dit pas de quelle
  moitié il venait. Il continue de désigner *Genèse* 7:5, ce que l'adressage
  résolvait déjà. Le corpus public est concerné, pas seulement l'atelier.

## 17 décembre 2026 — quatre intraduisibles de plus, et le balisage posé dès l'écriture

**Ce qui traverse** : l'auteur fait de **sar** / **sarim**, **shed** / **shedim**,
**tsiyyi** / **tsiyyim** et **saʿir** / **seʿirim** des intraduisibles (§2.5). Les
deux premiers au sélecteur, les deux autres par message. Et la règle « la forme
dès l'écriture » (§2.3) dit désormais aussi le balisage : un nom qui a sa fiche
entre `[[…]]`, un intraduisible en `**…**`, un renvoi biblique avec le nom du
livre en entier, un mot hébreu en italique qui a sa fiche.

Le motif : l'auteur lisait des textes où ni les noms, ni les renvois, ni les
mots hébreux ne s'ouvraient — *« passe tout au peigne fin »*. La réparation se
fait dans le dépôt privé ; la règle empêche qu'elle soit à refaire.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | quatre puces au §2.5, la règle du §2.3 |
| `ONTBibleApp` | un mot en italique devient touchable quand une fiche le déclare exactement (lemme ou Formes) — chantier des fiches de vocabulaire, après la montée vers beta-test |
| `ONTBibleWebapp` | la même règle, quand le pipeline l'émettra |

## 17 décembre 2026 — le grec translittéré : η en ē, ω en ō, χ en kh

**Ce qui traverse** : l'auteur fixe les trois lettres grecques qui restaient
ouvertes, au sélecteur, en préparant les fiches des mots grecs des Lettres :
χ s'écrit `kh`, et *« ō et ē, la barre partout »* — ω s'écrit `ō`, et η passe
de `ê` à `ē`. La table du §2.1 les porte. Les translittérations déjà écrites
sont converties par liste blanche, chaque mot déduit lettre par lettre de son
grec : 40 remplacements dans le public (CLAUDE.md, lexique, une glose du
*Ḥazon ʾAvraham*), 231 dans le privé. Les journaux gardent les formes de leur
temps.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | la table du §2.1 ; *ekklēsia*, *profētēs*, *mustērion*, *aiōn* partout où le lecteur lit |
| `ONTBibleApp` | rien de structurel : les fiches voyagent par le corpus. Un texte propre à l'app qui translittère du grec suit la même table |
| `ONTBibleWebapp` | même chose pour la prose du site, si elle cite un mot grec |

## 17 décembre 2026 — une ligne par livre pour les épîtres doubles et triples

**Ce qui traverse** : la table des *Igerot* du §2.6 groupait *1-2 Corinthiens*,
*1-2 Thessaloniciens*, *1-2 Timothée*, *1-2 Pierre* et *1-3 Jean* sur une ligne.
Le pipeline lit cette table pour reconnaître un renvoi et refuse de déduire
« 2 Corinthiens » de « 1-2 Corinthiens » (`reference.rs`, une déduction sur une
forme que le vault n'écrit pas). Aucun renvoi vers ces onze livres n'était donc
touchable. Chaque livre a maintenant sa ligne, avec le rang de `corpus-order.md`.
Relevé par la session iOS sur une fiche que Gloire montrait.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | onze lignes au lieu de cinq dans la table des *Igerot* |
| `ONTBibleApp` | rien à coder : la liste blanche se relit à la prochaine construction, et « 2 Corinthiens 12:1 » devient touchable |
| `ONTBibleWebapp` | même chose pour les renvois que le site rend |

## 17 décembre 2026 — les fiches des quatre intraduisibles, parce que le site ne se déployait plus

**Ce qui traverse** : #263 avait déclaré **sar**, **shed**, **tsiyyi** et **saʿir**
au §2.5 sans leur donner de fiche. Leur entrée de glossaire sortait donc sans
définition, et le test du site `every_lexicon_entry_carries_a_definition` les
refusait : ontbible.com ne se déployait plus depuis 01 h 33 UTC, et toute PR du
site était rouge. Relevé par la manageuse. Les quatre fiches sont posées ; les
noms qui n'ont pas encore de fiche publique y restent en texte simple.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | quatre fiches dans `lexique/` |
| `ONTBibleApp` | rien : les fiches voyagent par le corpus |
| `ONTBibleWebapp` | le déploiement reprend à la prochaine construction |

**Ce que ça apprend** : déclarer un intraduisible et écrire sa fiche vont dans la
même PR. Le pipeline du vault ne rougit pas sur une entrée sans définition ; le
site, si.

## 17 décembre 2026 — des faits du témoin corrigés dans le corpus

**Ce qui traverse** : en écrivant les fiches de vocabulaire, les agents ont relu
chaque verset sur le témoin, et trois niveaux 3 du corpus ne le suivaient pas :
*Be-reʾshit* 8 (*Genèse* 9:11) porte יִכָּרֵת *yikkaret*, et non *tikkareit* ;
*Be-reʾshit* 18 (*Genèse* 18:19) porte וְשָׁמְרוּ *we-shameru*, et non *li-shemor* ;
*Be-reʾshit* 13 (*Genèse* 13:14) porte *wa-qedmah wa-yammah*. Le §1 citait
*Daniel* 7:1 pour *ḥazon*, qui est en araméen : le premier *ḥazon* de *Daniel*
est en 8:1. Et des graphies d'avant la réforme restaient : *avon* (16 fois),
*ot* et *otot*, *wayekhaleq*, *tamé*, *thêria*.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | trois niveaux 3, une phrase du §1, des graphies |
| `ONTBibleApp` | rien à coder : le corpus voyage |
| `ONTBibleWebapp` | rien à coder |

## 21 décembre 2026 — la translittération suit les points : voyelles, resh roulé, tav th

**Ce qui traverse** : l'auteur, qui apprend à lire l'hébreu depuis le 18 décembre,
décide une seconde réforme de la graphie. Voyelles longues marquées (ā é ī ō ū),
brèves nues, ă ĕ ŏ, è pour le segol, ə pour le shva prononcé ; ř pour le resh ;
th pour le tav sans dagesh. Partout, mots d'or et noms compris. La règle est au
§2.9, et `scripts/translitterer.py` la produit depuis les points du texte.
Cette entrée ne change encore aucun texte.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | la règle, le générateur ; l'application au corpus suivra |
| `ONTBibleApp` | les clés des fiches changeront (table ancien → nouveau) ; la recherche replie ř et les marques ; la ligne sous chaque mot hébreu peut venir du générateur |
| `ONTBibleWebapp` | même table, même repli de recherche ; Pinkha aussi, avant fusion de l'application |

## 21 décembre 2026 — le nom de l'auteur dans sa nouvelle graphie

**Ce qui traverse** : l'auteur écrit son nom *Shāʾélyéʾl* (שָׁאֵלְיֵאל), et en fixe
le sens : « celui qui ne refuse rien à Dieu ». Le vault le porte au §1 et dans
`context/auteur.md`. Le §2.9 dit désormais où se place l'alef muet : après la
voyelle qui le précède (*Dāniyyéʾl*). La règle du nom public ne change pas ailleurs : ==partout où un lecteur
lit, le nom public est Gloire Bikouta==. La ligne du tableau en tête de ce
fichier suit la graphie.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | le §1 et `context/auteur.md` |
| `ONTBibleApp` | la ligne du tableau commun, rien d'autre |
| `ONTBibleWebapp` | la ligne du tableau commun, rien d'autre |

## 21 décembre 2026 — Yāhūah, une hypothèse dans la fiche YHWH

**Ce qui traverse** : décision de l'auteur, au sélecteur. La fiche **YHWH** gagne
une section, « Comment il se disait peut-être », qui présente *Yāhūah* (יָהוּהַּ)
comme une hypothèse de l'ONT, avec ce qui la soutient, ce qui lui résiste, et
Yahweh et Yahwah à côté. ==Le texte garde **YHWH** partout==, et aucun **shem**
théophore ne change.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | `lexique/YHWH.md`, la puce du §2.5 |
| `ONTBibleApp` | rien à coder ; ne pas écrire *Yāhūah* ailleurs que dans la fiche |
| `ONTBibleWebapp` | rien à coder, la même règle |

## 23 décembre 2026 — la graphie du 21 décembre dans tout le corpus

**Ce qui traverse** : l'auteur demande de tout convertir sans attendre sa
relecture. Le niveau 3, les gloses, les mots d'or, les noms, les titres et noms
courts des livres et les fiches suivent les points du témoin (#281, #283, #285).
==Les clés ne changent pas== : `lexique/ruaḥ.md` s'ouvre toujours par `ruaḥ`, et
les dossiers, adresses et identifiants de livres et d'unités sont les mêmes. Le
pipeline fait le pont entre la clé ancienne et la graphie neuve (app #794).

Les rubriques « Prononciation » sont refaites depuis les accents du témoin
(`scripts/prononciations.py`). L'ancienne « règle générale » de l'accent final
était fausse une fois sur quatre.

==Aucun lecteur ne voit nos règles internes== : plus de « (§…) » dans un texte
lu, et `scripts/verifier-les-textes-lus.py` le garde en CI. La fiche d'un mot
affichait aussi une « Règle de balisage », retirée des applis et du corpus émis
(app #802).

==Le ř roulé est la valeur ancienne, pas un choix de l'ONT== : corrigé le même jour
dans la feuille de prononciation et au §2.12, sources en KB-0076.

==Lu sur le site en ligne, pas sur le corpus émis== : l'ancien rendu restait
affiché sous 64 titres du lexique, quelque 460 mots cités dans les gloses
gardaient l'ancienne graphie, et deux tableaux montraient des crochets bruts,
le pipeline coupant leur ligne à chaque barre (#288). Le contrôle garde
maintenant ces trois formes, sauf les mots cités : seule la lecture les trouve.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | la conversion, deux scripts, un contrôle |
| `ONTBibleApp` | #794 et #802 dans `device`. ==La promotion vers `webapp` (#800) passe avant la fusion du vault (#285)== : l'ancien pipeline perdrait presque tous les renvois cliquables, 86 au lieu de 1587 |
| `ONTBibleWebapp` | rien à coder pour lire. La comparaison d'un titre et de son pont (`register.rs`, `fold`) ne retire pas les marques : *Řūth* et « Ruth » paraîtraient tous les deux |
| Pinkha | les identifiants et `?v=` ne changent pas ; les textes insérés changent de graphie |

## 23 décembre 2026 — un intraduisible garde sa Literata, dans un titre comme dans une glose

**Ce qui traverse** : dans un intertitre de lecture ou un titre de fiche, un
intraduisible ou un Shem prenait la fonte du titre, droite — seul l'or disait
encore « mot hébreu ». Il garde désormais sa Literata italique, à la taille du
titre et selon le Dynamic Type, comme dans le paragraphe d'en dessous (Gloire).
iOS : `ONTTextStyle.termFont`, que `compose(_:theme:fond:)` donne aux termes et
aux Shemot ; un renvoi, mot français, suit toujours le fond. **Même règle dans
une glose** : le mot y prenait la fonte de la glose, droite ; il garde la
Literata italique à la taille de la translittération, comme Android depuis #705.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien |
| `ONTBibleApp` | iOS : cette PR. **Android : fait, #856** — `ONTTextRenderer.kt` a bien un fond (`enIntertitre()`, `enSousTitre()`), mais `typo.term` et `typo.shem` y gardaient la taille du corps ; ils prennent maintenant celle du fond (`inlineHebrew`), gardée par `HebreuDansUnIntertitreTest` |
| `ONTBibleWebapp` | rien : `.hebrew-latin` impose déjà la Literata italique partout, titres compris |

## 23 décembre 2026 — toute translittération en Literata, partout sauf Récents

**La règle** (Gloire) : tout mot hébreu écrit en caractères latins — nom ONT d'un
livre, d'un groupe ou d'une unité, translittération d'un mot du texte source,
formes d'une fiche — se compose en **Literata italique**, au Dynamic Type du
rôle qu'il occupe. Le français reste droit : chaque site garde la bascule du
registre (`frenchIsTitle`). **Seule exception : l'onglet Récents**, qui garde
la Jost ONT pour les noms de ses cartes.

iOS : `ONTUI.hebreu(_:)`, `ONTUI.nom(_:hebreu:)` et `ONTUI.hebrew(matching:)`
portent le jeton ; un titre de barre fait d'un nom ONT passe au centre en
Literata (`ontTitreDEcran(_:isHebrewName:)`). Le cliquet
`scripts/check-transliteration-font.py`, dans le job `tests`, garde la règle.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien |
| `ONTBibleApp` | iOS/iPadOS/macOS : cette PR. **Android : fait, #856** — la carte Reprendre, le renvoi de Qahal et la pastille de livre de Récents (Jost ONT, `ONTFonts.displayTransliterated`) ; le cliquet `scripts/check-android-transliteration-font.py`, dans le job `tests`, garde la règle (rouge sur device d'avant, exactement aux trois endroits) |
| `ONTBibleWebapp` | **à vérifier** : `.hebrew-latin` impose déjà la Literata italique, mais chaque endroit qui affiche un nom ONT doit porter la classe — barres de titre, fil d'Ariane, résultats de recherche compris |

## 23 décembre 2026 — les fiches de Shem ont leurs passages, et un hébreu sans numéro

**Ce qui change dans `dist/`**, compatible avec un corpus déjà publié (tout
est escamotable) :

- `occurrences.json` gagne `byShem` : les passages des Shemot, dans une table
  **à part** de `byLemma` — `moreh` nomme un intraduisible et un porteur ;
- `shemot.json` : chaque fiche gagne `forms`, `bodyCount`, `glossCount`.
  `null` veut dire « pas mesuré », jamais « zéro » ;
- `## Source` d'une fiche du vault accepte `— · <hébreu>` : un hébreu sans
  numéro de Strong, **pour l'affichage seulement**. Il n'entre jamais dans la
  jointure des mots du verset, sans quoi deux homonymes se confondraient.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | les 16 Sources en `—` sont dans `lambda-corpus` (#313) ; une Source sans hébreu (`— · *(aucun témoin hébreu)*`) ne déclare toujours rien |
| `ONTBibleApp` | iOS/iPadOS/macOS : `ShemSheet` à la forme de `TermSheet` (#870). **Android : même parité**, fait (#871) |
| `ONTBibleWebapp` | compile tel quel (`--no-default-features`) ; parité possible de la fiche de Shem ; `occurrences.json` passe de 795 Ko à 1,5 Mo (311 Ko en gzip) |

## 23 décembre 2026 — les passages dans l'ordre du texte ; le profil d'un appareil neuf

**L'ordre des passages (#875).** `occurrences.json` livre `byLemma` et
`byShem` dans l'ordre de lecture : le livre dans l'ordre du corpus, l'unité
par son numéro (`bereshit-4` avant `bereshit-11`, que le tri de chaînes
inversait), le verset, le corps avant la glose. Les introductions de livre
passent en tête. Aucune forme ne change. Le « premier emploi » d'un Shem est
le premier passage du corps **qui a un verset**.

**Le profil d'un appareil neuf (#877).** Le nom donné par Apple à la première
connexion était daté de maintenant : il a battu, puis écrasé sur le serveur, le
profil du compte de l'auteur. Règle désormais : ==une valeur que le lecteur
n'a pas écrite ne bat jamais une valeur qu'il a écrite== — sur un profil vide,
elle est datée de `distantPast`. Et, décision de l'auteur, la connexion
propose les annotations du compte quand leur synchronisation est éteinte.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | iOS : fait. **Android** : pas exposé au défaut du profil (aucun profil local) ; mais il synchronisait les annotations **sans consentement** — l'auteur a tranché (a) : consentement porté, éteint par défaut, sessions existantes à « non » avec la proposition (#881) ; fiches de Shem (#871) |
| `ONTBibleWebapp` | se fie à l'ordre reçu : rien à faire. Le serveur n'amorce le profil qu'à la création, donc le site n'est pas exposé |
| `ONTBibleTranslation` | rien |

## 23 décembre 2026 — chaque personne livrée ; le texte grandit une seule fois

**Chaque personne, sans exception (#879).** Décision de l'auteur : toute fiche
de nom propre part dans `shemot.json`, qu'un `[[…]]` l'atteigne ou non. Est
fiche de nom propre une fiche de `lexique/` dont **le nom de fichier porte une
majuscule** (`ha-Qots.md`) et qui n'est pas un lemme du glossaire ; une fiche
de mot s'écrit en minuscules (`naḥash.md`). Le pipeline lit aussi la carte
`sources/personnes/he-wlc/<Livre>.json` : le mot source émis gagne `person`
(escamotable), et la carte l'emporte sur le numéro de Strong. Deux fiches au
même slug sont une erreur de construction. Sur la copie d'essai du vault :
3 289 entrées, 2,25 Mo en gzip, 522 mots rattachés.

**Les renvois de la feuille de prononciation (#885).** Elle sortait sans
`cible` : « Genèse 1:1 » y ouvrait « pas encore traduite ». Elle passe par la
même résolution que les fiches.

**Le texte de lecture grandit une seule fois (#887).** Les polices du thème
iOS partaient d'une taille déjà multipliée par Dynamic Type et la
remultipliaient (`Font.custom(_, size:)`) : × 9,6 au lieu de × 3,1 au plus
grand. Règle : ==une taille déjà mise à l'échelle se pose en taille fixe==.
Gardé par `scripts/check-theme-font-scaling.py`.

**Le backend de `device` en production** depuis 22 h 05, décision de l'auteur :
les passkeys acceptent `https://app.ontbible.com` (#860). Code seul, sans
terraform ; le déploiement par la CI depuis `device` reste refusé par AWS
(OIDC).

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | **la majuscule désigne une personne** — toute fiche de personne doit en porter une ; la branche des personnes attend que ce pipeline soit sur `webapp` **et** `app-store` avant de fusionner ; Avram renvoie à `ʾavraham`, à confirmer |
| `ONTBibleApp` | iOS : la clé `person` n'est pas encore lue (la fiche ouverte suit déjà la carte par `cible`) ; `shemot.json` à découper avant l'arrivée des 2 800 fiches. **Android** : pas de double facteur ; l'écart entre versets ne grandissait pas du tout, corrigé (#889) |
| `ONTBibleWebapp` | compile tel quel (`--no-default-features`) ; `shemot.json` grossira beaucoup à la fusion du vault ; passkeys : création et connexion à éprouver sur app.ontbible.com par l'auteur |

## 23 décembre 2026 — les fiches disent d'où elles le savent

**Ce qui traverse** : l'auteur demande de nommer les sources au lecteur. Chaque
fiche de `lexique/` finit par une rubrique ==« D'où nous le savons »==, une puce
par source lue, avec son lien quand il répond. Le texte hébreu et la Septante y
sont des sources comme les autres. Ce qui n'a pas été trouvé a été retiré, ou se
dit inconnu.

==Vérifier les sources a montré des erreurs, et le document de référence les
portait aussi== : le §2.5 et le §3 de `CLAUDE.md` sont corrigés (*berit* se coupe,
*teshuvah* n'a son sens plein que chez les rabbins, *Ézéchiel* n'écrit jamais
*merkavah*, *mevasser* n'a pas la racine de *basar*…), puis les gloses qui les
répétaient.

Le gras des fiches est rendu aux seuls intraduisibles déclarés.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | toutes les fiches, `CLAUDE.md`, les gloses |
| `ONTBibleApp` | #825 : le pipeline émet les listes, et ne montre plus `## Formes` ni `## Source`. ==Elle doit atteindre `webapp` avant la fusion du vault==, sinon le site affiche les tirets des listes |
| `ONTBibleWebapp` | rien à coder. `/fr/shemot/naḥor` se scinde en deux clés : une redirection à poser |

## 23 décembre 2026 — un intraduisible garde sa Literata, dans un titre comme dans une glose

**Ce qui traverse** : dans un intertitre de lecture ou un titre de fiche, un
intraduisible ou un Shem prenait la fonte du titre, droite — seul l'or disait
encore « mot hébreu ». Il garde désormais sa Literata italique, à la taille du
titre et selon le Dynamic Type, comme dans le paragraphe d'en dessous (Gloire).
iOS : `ONTTextStyle.termFont`, que `compose(_:theme:fond:)` donne aux termes et
aux Shemot ; un renvoi, mot français, suit toujours le fond. **Même règle dans
une glose** : le mot y prenait la fonte de la glose, droite ; il garde la
Literata italique à la taille de la translittération, comme Android depuis #705.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien |
| `ONTBibleApp` | iOS : cette PR. **Android : fait, #856** — `ONTTextRenderer.kt` a bien un fond (`enIntertitre()`, `enSousTitre()`), mais `typo.term` et `typo.shem` y gardaient la taille du corps ; ils prennent maintenant celle du fond (`inlineHebrew`), gardée par `HebreuDansUnIntertitreTest` |
| `ONTBibleWebapp` | rien : `.hebrew-latin` impose déjà la Literata italique partout, titres compris |

## 23 décembre 2026 — toute translittération en Literata, partout sauf Récents

**La règle** (Gloire) : tout mot hébreu écrit en caractères latins — nom ONT d'un
livre, d'un groupe ou d'une unité, translittération d'un mot du texte source,
formes d'une fiche — se compose en **Literata italique**, au Dynamic Type du
rôle qu'il occupe. Le français reste droit : chaque site garde la bascule du
registre (`frenchIsTitle`). **Seule exception : l'onglet Récents**, qui garde
la Jost ONT pour les noms de ses cartes.

iOS : `ONTUI.hebreu(_:)`, `ONTUI.nom(_:hebreu:)` et `ONTUI.hebrew(matching:)`
portent le jeton ; un titre de barre fait d'un nom ONT passe au centre en
Literata (`ontTitreDEcran(_:isHebrewName:)`). Le cliquet
`scripts/check-transliteration-font.py`, dans le job `tests`, garde la règle.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien |
| `ONTBibleApp` | iOS/iPadOS/macOS : cette PR. **Android : fait, #856** — la carte Reprendre, le renvoi de Qahal et la pastille de livre de Récents (Jost ONT, `ONTFonts.displayTransliterated`) ; le cliquet `scripts/check-android-transliteration-font.py`, dans le job `tests`, garde la règle (rouge sur device d'avant, exactement aux trois endroits) |
| `ONTBibleWebapp` | **à vérifier** : `.hebrew-latin` impose déjà la Literata italique, mais chaque endroit qui affiche un nom ONT doit porter la classe — barres de titre, fil d'Ariane, résultats de recherche compris |

## 23 décembre 2026 — les fiches de Shem ont leurs passages, et un hébreu sans numéro

**Ce qui change dans `dist/`**, compatible avec un corpus déjà publié (tout
est escamotable) :

- `occurrences.json` gagne `byShem` : les passages des Shemot, dans une table
  **à part** de `byLemma` — `moreh` nomme un intraduisible et un porteur ;
- `shemot.json` : chaque fiche gagne `forms`, `bodyCount`, `glossCount`.
  `null` veut dire « pas mesuré », jamais « zéro » ;
- `## Source` d'une fiche du vault accepte `— · <hébreu>` : un hébreu sans
  numéro de Strong, **pour l'affichage seulement**. Il n'entre jamais dans la
  jointure des mots du verset, sans quoi deux homonymes se confondraient.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | les 16 Sources en `—` sont dans `lambda-corpus` (#313) ; une Source sans hébreu (`— · *(aucun témoin hébreu)*`) ne déclare toujours rien |
| `ONTBibleApp` | iOS/iPadOS/macOS : `ShemSheet` à la forme de `TermSheet` (#870). **Android : même parité**, fait (#871) |
| `ONTBibleWebapp` | compile tel quel (`--no-default-features`) ; parité possible de la fiche de Shem ; `occurrences.json` passe de 795 Ko à 1,5 Mo (311 Ko en gzip) |

## 23 décembre 2026 — les passages dans l'ordre du texte ; le profil d'un appareil neuf

**L'ordre des passages (#875).** `occurrences.json` livre `byLemma` et
`byShem` dans l'ordre de lecture : le livre dans l'ordre du corpus, l'unité
par son numéro (`bereshit-4` avant `bereshit-11`, que le tri de chaînes
inversait), le verset, le corps avant la glose. Les introductions de livre
passent en tête. Aucune forme ne change. Le « premier emploi » d'un Shem est
le premier passage du corps **qui a un verset**.

**Le profil d'un appareil neuf (#877).** Le nom donné par Apple à la première
connexion était daté de maintenant : il a battu, puis écrasé sur le serveur, le
profil du compte de l'auteur. Règle désormais : ==une valeur que le lecteur
n'a pas écrite ne bat jamais une valeur qu'il a écrite== — sur un profil vide,
elle est datée de `distantPast`. Et, décision de l'auteur, la connexion
propose les annotations du compte quand leur synchronisation est éteinte.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | iOS : fait. **Android** : pas exposé au défaut du profil (aucun profil local) ; mais il synchronisait les annotations **sans consentement** — l'auteur a tranché (a) : consentement porté, éteint par défaut, sessions existantes à « non » avec la proposition (#881) ; fiches de Shem (#871) |
| `ONTBibleWebapp` | se fie à l'ordre reçu : rien à faire. Le serveur n'amorce le profil qu'à la création, donc le site n'est pas exposé |
| `ONTBibleTranslation` | rien |

## 23 décembre 2026 — chaque personne livrée ; le texte grandit une seule fois

**Chaque personne, sans exception (#879).** Décision de l'auteur : toute fiche
de nom propre part dans `shemot.json`, qu'un `[[…]]` l'atteigne ou non. Est
fiche de nom propre une fiche de `lexique/` dont **le nom de fichier porte une
majuscule** (`ha-Qots.md`) et qui n'est pas un lemme du glossaire ; une fiche
de mot s'écrit en minuscules (`naḥash.md`). Le pipeline lit aussi la carte
`sources/personnes/he-wlc/<Livre>.json` : le mot source émis gagne `person`
(escamotable), et la carte l'emporte sur le numéro de Strong. Deux fiches au
même slug sont une erreur de construction. Sur la copie d'essai du vault :
3 289 entrées, 2,25 Mo en gzip, 522 mots rattachés.

**Les renvois de la feuille de prononciation (#885).** Elle sortait sans
`cible` : « Genèse 1:1 » y ouvrait « pas encore traduite ». Elle passe par la
même résolution que les fiches.

**Le texte de lecture grandit une seule fois (#887).** Les polices du thème
iOS partaient d'une taille déjà multipliée par Dynamic Type et la
remultipliaient (`Font.custom(_, size:)`) : × 9,6 au lieu de × 3,1 au plus
grand. Règle : ==une taille déjà mise à l'échelle se pose en taille fixe==.
Gardé par `scripts/check-theme-font-scaling.py`.

**Le backend de `device` en production** depuis 22 h 05, décision de l'auteur :
les passkeys acceptent `https://app.ontbible.com` (#860). Code seul, sans
terraform ; le déploiement par la CI depuis `device` reste refusé par AWS
(OIDC).

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | **la majuscule désigne une personne** — toute fiche de personne doit en porter une ; la branche des personnes attend que ce pipeline soit sur `webapp` **et** `app-store` avant de fusionner ; Avram renvoie à `ʾavraham`, à confirmer |
| `ONTBibleApp` | iOS : la clé `person` n'est pas encore lue (la fiche ouverte suit déjà la carte par `cible`) ; `shemot.json` à découper avant l'arrivée des 2 800 fiches. **Android** : pas de double facteur ; l'écart entre versets ne grandissait pas du tout, corrigé (#889) |
| `ONTBibleWebapp` | compile tel quel (`--no-default-features`) ; `shemot.json` grossira beaucoup à la fusion du vault ; passkeys : création et connexion à éprouver sur app.ontbible.com par l'auteur |

## 23 décembre 2026 — chaque personne de la Bible a sa fiche

**Ce qui traverse** : l'auteur demande *« une fiche pour chaque personne, sans
exception »*. `lexique/` passe de 445 à 3 511 fiches. Les homonymes sont séparés,
les personnes sans nom aussi (110), et la fiche d'un nom partagé liste les autres
porteurs sous « Le même nom ».

==Qui est derrière chaque mot== est écrit dans `sources/personnes/he-wlc/`, une
carte alignée mot à mot comme les translittérations. Elle l'emporte sur le numéro
de Strong. Les règles sont au §2.10 de `CLAUDE.md`.

==Le crédit est dû== : la carte et la séparation des homonymes viennent de TIPNR
(STEPBible, Tyndale House, CC BY 4.0).

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | les fiches, la carte, un contrôle en CI |
| `ONTBibleApp` | #879 : lire la carte, livrer toute personne même sans lien, découper `shemot.json`. ==Elle doit atteindre `webapp` et `app-store` avant la fusion du vault==. Et le crédit STEPBible à ajouter. **Android** : crédit fait (#897), découpage lu (#905) |
| `ONTBibleWebapp` | la liste des noms passe à plus de 3 000 entrées ; même crédit |
| Pinkha | rien |

## 24 décembre 2026 — l'atelier au-delà de 6 Mo, par un pointeur S3

Avec les fiches de personnes, le paquet d'atelier a atteint 5,87 Mo gzippés.
Dans une réponse Lambda, un corps binaire voyage en base64 : ~7,5 Mo, au-dessus
du plafond de 6 Mo. Le vault ne pouvait plus publier.

**La forme (#899).** `GET /atelier` avec
`Accept: application/vnd.ont.atelier-pointer+json` rend `{"url", "etag"}` :
une URL S3 signée cinq minutes, qui force `Content-Encoding: gzip` et
`Content-Type: application/json`. Le client la télécharge **sans**
`Authorization` : S3 répond `400` à une URL signée qui arrive avec un
`Bearer`. La garde du droit et le `304` restent devant. Sans l'en-tête, ou pour
un paquet servi par le zip de la Lambda, le corps part comme avant. Un client
doit donc accepter les deux formes et choisir d'après le `Content-Type`.

**La condition de publication.** Un paquet de plus de 6 Mo en base64 n'atteint
que les apps qui demandent le pointeur. Le vault ne le publie qu'une fois cette
version installée chez tous les détenteurs du droit d'atelier.
`empaqueter-l-atelier.sh` compte désormais en base64 et l'avertit.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | backend et iOS : faits. **Android** : fait (#901) — demande le pointeur, télécharge sans `Authorization`, accepte les deux formes. **Déploiement du backend : décision de l'auteur** |
| `ONTBibleWebapp` | rien : le site ne sert jamais l'atelier |
| `ONTBibleTranslation` | ne publier un paquet de plus de 6 Mo en base64 qu'après le déploiement du backend **et** l'installation de la version au pointeur chez les détenteurs du droit |

## 24 décembre 2026 — les fiches de Shem en parts, puis dans la langue de l'interface

Avec les fiches de personnes, `shemot.json` atteint 16,8 Mo bruts (2,25 Mo
gzippés). L'app le retéléchargeait en entier à chaque publication et le
décodait au lancement.

**Le découpage (#903).** Le pipeline émet toujours `shemot.json` entier, pour
le site et les versions installées, et en plus `shemot/index.json` (les
entrées sans corps, chacune avec son champ `part`) et `shemot/<part>.json`
(`{lemme → corps}`, une part par lettre latine de base, ʾ et ʿ sautés). L'index
fait 70 Ko gzippés ; la plus grosse part, 310 Ko. Le manifeste publié gagne une
carte facultative `shemot: {index, parts}`, **sans monter `schema`** : une
ancienne app ignore le champ, et à 3 elle refuserait le manifeste entier.

**Le paquet (#909, Android #905).** Les deux apps n'embarquent plus
`shemot.json` entier ; `corpus.sh` le copie encore dans `dist/`.

**Les langues (#911).** `traductions/<langue>/lexique/<clé>.md` donne
`shemot/<langue>/index.json` (`{schema, titles}`) et ses parts. Une fiche passe
à la langue de l'interface **seulement si sa part existe dans cette langue**,
sinon elle reste entièrement en français. Les renvois s'écrivent dans la
langue de la fiche : une seule table, `usfm::RECEIVED_BOOKS`, indexée par code
USFM (fr, en, es, de), remplace la table française. Le manifeste pourra porter
`shemot.languages.<langue> = {index, parts}`, et l'app ne télécharge que la
langue courante. Une langue de plus de 2 Mo gzippés n'embarque que son index.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | iOS : fait. **Android** : parts (#905) et langues (#915, parité de #911) faites ; une langue que le vault ne couvre pas retombe sur l'anglais, écart approuvé par iOS. `scripts/trim-shemot-languages.sh` porte la règle des 2 Mo, et le job Android l'appelle |
| `ONTBibleWebapp` | `corpus-publie.py` publie `shemot/` et `shemot/<langue>/` avec empreintes, écrit les cartes `shemot` et `shemot.languages`, garde `fichiers.shemot`, et laisse `SCHEMA_DU_MANIFESTE` à 2. Le site compile toujours `shemot.json` entier |
| `ONTBibleTranslation` | les fiches traduites gardent la clé française, et `## Source` et `## Formes` en français ; les renvois restent dans la langue de la fiche |
| Pinkha | lit le manifeste de `/corpus/` : deux cartes facultatives de plus, rien de retiré |

## 24 décembre 2026 — l'ordre des ḥuqqot est celui que déclare l'introduction

Gloire lit maintenant les ḥuqqot sur son téléphone. Il y a vu deux défauts :

- la feuille d'introduction montrait au lecteur une table de noms de fichiers ;
- l'app rangeait les ḥuqqot par ordre alphabétique, et non dans l'ordre déclaré.

**Le texte.** La table d'ordre de l'introduction devient une liste numérotée.
Chaque item commence par le titre exact d'une ḥuqqah, tel que l'écrit sa
ligne `# `, puis dit ce qu'elle ajoute.

**Le pipeline (ONTBibleApp #917, issue #916).** Le rang d'une ḥuqqah est la
position de l'item qui commence par son titre, dans la première liste
numérotée de l'introduction.

- La comparaison se fait sur le texte brut, balisage compris, par préfixe et à
  une frontière de mot ; le plus long titre l'emporte.
- L'introduction garde le rang 0.
- Une ḥuqqah que la liste ne nomme pas passe à la fin, par ordre alphabétique.
- Le rapport signale ces ḥuqqot et les items orphelins, dans la section
  « Chuqqot et liste d'ordre en désaccord ».

> ==Le titre d'une ḥuqqah et sa ligne dans la liste d'ordre changent ensemble.==

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | fait (#917). L'ordre atteint les lecteurs au prochain paquet construit avec le pipeline de `device` |
| `ONTBibleWebapp` | rien : le site reçoit `chuqqot.json` déjà trié |
| `ONTBibleTranslation` | qui retouche le titre d'une ḥuqqah retouche la même ligne de la liste d'ordre ; sinon la ḥuqqah passe en fin de liste, et le rapport le dit |

## 24 décembre 2026 — « atelier » devient « workshop » dans le code ; les contrats gardent l'ancien nom (#929)

Décision de Gloire, au sélecteur : « tout, contrats en douceur ». Le mot
« atelier » était le dernier gros reste français dans les identifiants, les
fichiers, les routes et les clés. Le code dit « workshop » partout ; les
commentaires français et l'interface française gardent « atelier ».

**L'invariant : aucune app installée ne perd l'atelier.** Les contrats déjà en
service s'apprennent donc sous les deux noms avant que l'ancien ne parte.

| contrat | ce que le backend accepte | ce qu'il émet | qui le lit |
|---|---|---|---|
| routes | `/workshop`, `/workshop/manifest` **et** `/atelier`, `/atelier/manifeste` | — | iOS (#983) et Android (#985) n'appellent plus que les neuves ; les versions installées avant, les anciennes |
| pointeur | `application/vnd.ont.workshop-pointer+json` **et** `application/vnd.ont.atelier-pointer+json` | le type demandé, le neuf si les deux | iOS, Android |
| droits | `workshop`, `workshop-preview` **et** `atelier`, `atelier-essai` (ONT_DROITS, PUT, base) | **`atelier`, `atelier-essai`** — inchangé | iOS, Android, **le site** (écran d'administration) |
| environnement | `ONT_WORKSHOP_BUCKET`/`_DIR`, sinon `ONT_ATELIER_*` | — | backend, pipeline |

Deux dossiers changent aussi de nom : sur l'appareil, `atelier/` est migré vers
`workshop/` au lancement (iOS, Android) ; dans le vault, `atelier/` devient
`workshop/`, **en dernier**.

### Pourquoi l'émission des droits ne change pas encore

Les versions installées d'iOS et d'Android comparent la chaîne littérale
`"atelier"`. Un serveur qui répondrait `workshop` leur couperait l'accès, sans
qu'aucune compilation ne rougisse. Elle basculera quand toutes les versions
installées liront les deux noms, sur décision de Gloire. Terraform et les clés
S3 `lambda-atelier/…` restent tels quels : les renommer est un `terraform apply`.

### L'ordre

1. Le backend (#932), qui apprend les deux noms. Son déploiement est la
   décision de Gloire. Terraform a déjà ajouté `ONT_WORKSHOP_BUCKET` à côté de
   l'ancien nom (1 modification, 0 destruction) ; le bucket, l'IAM et les clés
   S3 gardent leur nom, parce que les renommer remplacerait des ressources.
2. Les clients : iOS/macOS (#944), Android (#931), le site (site #393).
3. Le pipeline (#942) et les scripts (#943). Les scripts passent **après** le
   backend : le paquet embarque `workshop.json.gz`, que seul ce backend lit.
4. Le vault déplace `atelier/` une fois les scripts sur toutes les voies qui
   empaquettent : `webapp` et `app-store`.
5. Plus tard, avec Gloire : retirer `ONT_ATELIER_BUCKET` (un `terraform apply`),
   basculer l'émission des droits, renommer les branches du dépôt privé.

Les points 1 à 3 sont fusionnés dans `device` (le site, dans `main`), et le backend
est déployé depuis le 24 décembre.

> ==Les routes `/atelier` ne se retirent du backend qu'une fois toutes les apps
> installées au-delà de #983 (iOS) et de #985 (Android).== Et un retour arrière du
> backend sous #932 rendrait 404 aux apps neuves : elles garderaient l'atelier déjà
> posé, sans mise à jour.

### Ce que ça change pour les voisins

| dépôt | état |
|---|---|
| `ONTBibleApp` | fusionnés dans `device` : backend #932 (issue #929), iOS/macOS #944, pipeline #942, scripts et CI #943, Android #931 (issue #930). iOS (#983) et Android (#985) demandent l'atelier sur `/workshop` et `/workshop/manifest`, et n'acceptent plus que le pointeur `workshop-pointer`. Côté Android : droits `workshop*` ramenés à `atelier*`, `files/atelier` migré vers `files/workshop` au lancement, canal de notification renommé sans perdre son importance |
| `ONTBibleWebapp` | fait (site #393) : `/admin` lit `workshop` et `workshop-preview` comme les anciens noms, et ses PUT écrivent toujours les anciens |
| `ONTBibleTranslation` | à faire en dernier : déplacer `atelier/`. Les clés S3 de publication ne changent pas |

## 24 décembre 2026 — « atelier » devient « workshop » dans le pipeline et les scripts

**Ce qui traverse** : la suite de l'entrée du même jour sur le backend. Le
pipeline et les scripts disent « workshop », et tout ce qu'un poste ou un
service en place connaît encore sous l'ancien nom reste lu.

| ce qui change | le nom neuf | l'ancien, encore lu |
|---|---|---|
| drapeau du pipeline | `ONT_WORKSHOP=1` | `ONT_ATELIER=1` |
| bucket des deux canaux | `ONT_WORKSHOP_BUCKET` | `ONT_ATELIER_BUCKET` |
| référence du vault privé | `ONT_WORKSHOP_REF` | `ONT_ATELIER_REF` |
| paquets locaux du déploiement | `ONT_WORKSHOP_PACKAGE`, `ONT_WORKSHOP_PREVIEW_PACKAGE` | `ONT_ATELIER_PAQUET`, `ONT_ATELIER_ESSAI_PAQUET` |
| sortie par défaut | `dist-workshop/` | `dist-atelier/`, renommé à la lecture |
| fichiers du paquet | `workshop.json.gz`, `workshop-manifest.json` | `atelier.json.gz`, `atelier-manifeste.json` |
| scripts | `package-workshop.sh`, `workshop-envelope.py`, `workshop-bridges.sh` | — renommés |

**Ce qui ne change pas, exprès** : les clés S3 `lambda-atelier/…`, le bucket
`ont-atelier-…` et les branches `lambda-atelier*` du vault privé. Ils sont liés
aux droits IAM de Terraform ou au vault, et renommer le bucket le détruirait.
La variante est devenue `Status::Workshop` (#936), une fois que le site a cessé
de la nommer (site #393). Sa valeur JSON reste `"atelier"`.

**L'ordre compte** : le zip de la Lambda embarque désormais `workshop.json.gz`.
Seul le backend de #929 sait le lire. Cette PR se fusionne donc **après** #932,
jamais avant. Un déploiement fait depuis un commit qui a les scripts sans le
backend servirait un atelier vide. L'ordre a été tenu : #932, puis #942 (pipeline),
puis #943 (scripts), toutes dans `device` le 24 décembre.

| dépôt | ce qu'il a à faire |
|---|---|
| `ONTBibleApp` | relancer `engendrer-les-alias.sh` après la fusion : trois scripts ont changé de nom |
| `ONTBibleWebapp` | rien : il ne lit ni le paquet ni ces scripts |
| `ONTBibleTranslation` | rien : `workshop/ponts.json` est déjà le nom lu en premier (#928). Le dossier `atelier/` se déplacera au signal d'iOS, une fois les scripts sur `webapp` et `app-store` |

## 24 décembre 2026 — la variante britannique des fiches, en-GB

`traductions/en-GB/lexique/` ne porte que les fiches dont la version britannique
diffère de l'anglais, sous la clé de la fiche française. `## Source` et
`## Formes` restent ceux du français. Le pipeline en fait `shemot/en-GB/`, sur la
forme de `shemot/<langue>/`. Un appareil en anglais réglé sur le Royaume-Uni lit
en-GB, puis en, puis le français, fiche par fiche.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | écrire `traductions/en-GB/lexique/` : en cours, sur la branche `traductions-essai` |
| `ONTBibleApp` | iOS (#950) et Android (#989) : fait, dans `device`. Android choisit la variante selon la région de l'appareil. ==Ce qui est publié sous `shemot/en-GB/` atteint donc les deux== |
| `ONTBibleWebapp` | `corpus-publie.py` publie `shemot/en-GB/` sous `shemot.languages["en-GB"]` |

## 24 décembre 2026 — les scripts du vault lisent l'ancien et le nouveau rangement

Les textes passeront sous `corpus/{locked,drafts,in-writing}`.
`scripts/vault_trees.py` liste les arbres d'avant et d'après, et tous les scripts
s'y réfèrent (#329) : un déplacement d'essai de tous les textes laisse les six
contrôles identiques. ==Rien n'est encore déplacé== : le vault attend que
`webapp` et `app-store` lisent les nouveaux noms.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | déplacer les textes et corriger les chemins cités, dans un seul commit, au signal d'iOS |
| `ONTBibleApp` | porter #926 sur toutes les voies, puis prévenir le vault |
| `ONTBibleWebapp` | rien |

## 24 décembre 2026 — les mots d'or dans la langue de l'interface

Un lecteur en anglais qui touchait un mot d'or lisait du français : le pipeline
n'émettait traduites que les fiches de Shem. Un mot d'or traduit vit au même
endroit et sous le même nom de fichier que les autres,
`traductions/<langue>/lexique/berit.md`.

**L'émission (ONTBibleApp #966, issue #965).** `dist/glossary/<langue>/index.json`
donne `lemme → {title, part}`, pour les seules fiches traduites, et
`dist/glossary/<langue>/<part>.json` porte les corps, sur la forme de
`shemot/<part>.json`. L'index nomme la part de chaque fiche : une liseuse qui la
recalculerait divergerait au premier caractère inattendu. `glossary.json` ne
bouge pas, et le schéma du manifeste reste à 2.

**La lecture.** Les Shemot et les mots d'or suivent la même règle : `en-GB`, puis
`en`, puis le français, fiche par fiche. Une fiche ne change de langue que si la
part de son corps est là ; sinon elle reste entièrement française. L'hébreu, les
formes, le rendu et les occurrences restent ceux du français. Le manifeste publié
pourra porter la carte facultative
`glossary.languages.<langue> = {index, parts}` ; l'app ne télécharge que la
langue de l'interface. Le plafond de 2 Mo compressés par langue s'applique à
`glossary/` à part de `shemot/`.

**Un trou, mesuré.** Le lexique compte 175 mots d'or livrés. Quarante-sept fiches
de mots courants (`bayit`, `yom`, `ben`…) n'atteignent aucun lecteur, dans aucune
langue : elles n'ont pas d'entrée au §2.5 ni au §3 de `CLAUDE.md`, et le pipeline
ne livre que celles qui en ont une (ONTBibleApp #967, ouverte).

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien à changer : les fiches traduites sont sur la branche `traductions-essai`, pas encore dans `lambda-corpus` |
| `ONTBibleApp` | iOS et macOS (#966), Android (#991) : fait, dans `device`. `pipeline/src/emissions.rs` déclare le glossaire lu par Android, et `tests.yml` copie `dist/glossary`. Pipeline : livrer les 47 fiches (#967) |
| `ONTBibleWebapp` | `corpus-publie.py` publie `shemot/<langue>/`, pas encore `glossary/<langue>/` : à ajouter, avec la carte `glossary.languages`. Sans elle, l'app garde les mots d'or traduits de son paquet |

## 24 décembre 2026 — les langues sources se téléchargent sur iOS et sur Android

L'hébreu mot à mot du verset d'origine était figé dans les apps, quand les fiches,
elles, se mettent à jour par le réseau. Une graphie renommée (`noach` → `noaḥ`)
laissait donc des mots du verset source sans fiche.

- **iOS (#963, issue #962).** `SourcesUpdater` existait depuis septembre, et rien
  dans l'app ne l'appelait.
- **Android, étape 1 (#957, issue #956).** La couche des sources arrive : un appui
  long sur un verset ouvre le verset d'origine, lu depuis le paquet.
- **Android, étape 2 (#975, issue #974).** Elle se télécharge.

> ==`https://ontbible.com/sources/manifeste.json` est un contrat à trois== : le
> site le sert, iOS et Android le lisent. Son chemin et sa forme ne changent plus
> sans les trois.

**Sa forme** : `schema` (1), `genere` (date), `temoins`, et
`livres.<livre>.temoins.<témoin> = {chemin, octets, sha256}`. La taille et
l'empreinte se vérifient sur les octets reçus ; une génération s'installe entière
ou pas du tout. Une `genere` absente ou mal formée est un refus.

**Le moment de la bascule diffère, exprès.** Les sources basculent en même temps
que les fiches, sinon l'écart se rouvre dans l'autre sens : au lancement suivant
sur Android, dont le corpus ne se recharge pas à chaud ; aussitôt sur iOS, dont le
corpus se recharge à chaud.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | les trois PR sont dans `device`. ==#957 et #975 forment un bloc== : aucune des deux ne monte vers `dev` sans l'autre |
| `ONTBibleWebapp` | sert le manifeste (`scripts/sources-publie.py`) : en changer la forme ou le chemin demande d'abord les deux apps |
| `ONTBibleTranslation` | une graphie changée dans `lexique/` atteint les deux couches ensemble, sans nouvelle version de l'app |

## 24 décembre 2026 — une épreuve déclare tout ce qu'elle lit

Plusieurs épreuves d'`ontdata`, sur Android, lisent `app/Resources/data`, et Gradle
ne le savait pas. Un corpus régénéré les laissait `UP-TO-DATE`, ou leur rendait du
cache les résultats d'un autre corpus. Le dossier est maintenant une entrée déclarée
(ONTBibleApp #973, issue #972).

> ==Une épreuve qui lit un fichier non déclaré reste verte sur des données
> périmées.==

**La même famille, le même jour : une épreuve qui nomme un livre du vault casse
quand le vault le complète.** Le syriaque du *Ḥazon Barukh* a fait rougir `device`
sur les deux plateformes : les épreuves désignaient ce livre comme un livre sans
texte. Elles cherchent désormais dans le manifeste un livre dont la cause est
« témoin » (iOS #995, Android #993). Il n'en reste qu'un, `toledot-adam-ve-chavah`,
et Gloire a accepté d'en montrer le grec : ce jour-là l'épreuve échouera en le
disant, et ce sera attendu.

| dépôt | ce que ça engage |
|---|---|
| tous | un outil de construction à cache ne relance une épreuve que si une entrée **déclarée** a changé : déclarer le corpus partout où une épreuve le lit |

## 24 décembre 2026 — « Réduire les animations » respecté partout dans les apps

Le réglage de l'appareil n'éteignait qu'une partie des mouvements.

- **iOS et macOS (#938, #940, issue #937).** Tous les `withAnimation` passent par
  `ONTMouvement.avec(reduit, …)`, Récents compris. La fermeture de l'écran
  d'ouverture, le mouvement le plus long de l'app (0,45 s), jouait quand même.
- **Android (#977, issue #976).** « Supprimer les animations » se lit au seul
  endroit `rememberReducedMotion()`, qui remplace six copies. `MouvementReduitTest`
  refuse toute autre lecture. La pause avant l'allumage d'un verset visé saute aussi.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | fait, dans `device`. Une animation neuve passe par ces deux points d'entrée. Sur iOS, l'épreuve à l'écran avec le réglage allumé reste à faire |
| `ONTBibleWebapp` | rien ne change de son côté |
| `ONTBibleTranslation` | rien |

## 24 décembre 2026 — le syriaque du Ḥazon Barukh, sixième témoin

Décision de l'auteur, au sélecteur : « Importer maintenant ». Le livre 43 reçoit
son texte en langue source (vault #335, issue #334).

- **Le texte.** 2 Baruch, chapitres 1-77, d'après le Codex Ambrosianus, dans la
  saisie de l'Online Critical Pseudepigrapha. Licence CC BY 4.0, et permission
  écrite de Ken Penner du 2 septembre 2026. Clé `syr-ocp`, langue `syr`,
  611 versets.
- **Déclaré au manifeste.** La Lettre (78-87) manque à l'amont ; le verset 27:8
  est blanc dans le manuscrit ; la suscription dit elle-même « traduit du grec
  en syriaque ».
- **`corpus-order.md`.** Le livre 43 quitte le tableau des livres sans texte en
  langue source : il en reste cinq.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | rien aujourd'hui : le pipeline émet `syr-ocp` sans changement, essayé sur `device`. iOS a ouvert une issue pour la police syriaque (iOS, macOS, Android), à traiter avant la première parashah du livre |
| `ONTBibleWebapp` | rien : `/sources/` publie les témoins du manifeste sans liste de clés, et aucune page n'affiche leur texte |
| `ONTBibleTranslation` | fait. La session qui écrira la première parashah de *Ḥazon Barukh* prévient iOS d'abord |

## 24 décembre 2026 — le syriaque de 4 Esdras, second témoin du Ḥazon Ezra

Décision de l'auteur, au sélecteur : « Second témoin entier ». Le livre 42
reçoit le syriaque de l'Ambrosianus à côté du latin, comme les deux grecs sont
côte à côte (vault, issue #338).

- **Le texte.** La version syriaque de `4Ezra.xml` (OCP, saisie d'Andy Chi Kit
  Wong, CC BY 4.0), chapitres 3-14, 713 versets. Elle porte 7:36-105, que le
  latin a perdus.
- **Une seule source.** `syr-ocp` porte désormais deux livres, Baruch et Ezra :
  c'est le même manuscrit. Le script devient
  `importer-le-syriaque-de-l-ambrosianus.py`.
- **La numérotation est celle du latin.** Trois écarts de l'amont sont ramenés
  (le second 10:4 est 10:44 ; 7:139 est défusionné en 139 + 140) ; 14:11-12
  n'existent pas en syriaque.
- **Le latin corrigé au passage.** La Clémentine fusionnait aussi 5:55 et 5:56 ;
  `lat-vulgata` les sépare désormais à « Et dixi ». Le latin passe de 644 à 645
  versets.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | rien aujourd'hui : le livre 42 n'a aucune **parashah**. Quand il en aura, l'appui long montrera deux témoins, latin et syriaque — et la police syriaque déjà demandée servira ici aussi |
| `ONTBibleWebapp` | rien : `/sources/` suit le manifeste |
| `ONTBibleTranslation` | fait |

## 24 décembre 2026 — en japonais et en chinois, chaque nom porte aussi l'écriture du pays

Décision de l'auteur, au sélecteur : garder la forme latine et mettre à côté la
transcription du pays, « aussi rigoureuse », ==partout, à chaque fois== —
`ʾAvřāhām（アヴラーハーㇺ）`, `ʾAvřāhām（阿弗喇¯哈¯姆）`. Un programme retrouve la
forme latine exacte à partir d'elle. **YHWH** n'en reçoit jamais : elle
choisirait des voyelles.

- **Où elle vit.** Dans les fiches `ja` et `zh-Hans` du vault, titres compris, sur
  la branche `traductions-essai` ; l'outil et ses tables sont dans
  `scripts/transcriptions/`. Elle ne s'écrit pas à la main.
- **Jamais de NFKC** sur ces formes : il réécrit leurs marques. NFC est sans danger.
- **Une transcription ne se coupe pas en fin de ligne.** Le japonais et le chinois
  permettent une coupure entre deux caractères quelconques, et un titre long se
  coupait au milieu de la sienne. Le remède est à l'affichage seulement : les
  données, la recherche et le tri ne changent pas.
- **Vu au simulateur iPhone**, en parchemin et en mystique : signes justes, aucun
  carré vide. ==Aucun locuteur ne les a encore relues==, et ni un vrai iPhone ni un
  Android ne les ont montrées.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | iOS : U+2060 entre les graphèmes de « （…） », à l'affichage, libellé VoiceOver sans joint (issue #1017, PR #1018, ouverte à l'heure où ceci s'écrit). Android : le même geste, avec un `BreakIterator` de caractères et une `contentDescription` sans joint |
| `ONTBibleWebapp` | un `span` en `white-space: nowrap` autour de chaque « （…） », plutôt qu'un caractère invisible dans la page. « Le pourquoi » les porte déjà sur sa branche (PR #416) |
| `ONTBibleTranslation` | fait sur `traductions-essai`, qui attend le passage d'iOS comme les autres langues |

## 24 décembre 2026 — le site parle sept langues aux moteurs, et ses transcriptions ne se coupent plus

**Le site est ouvert aux moteurs dans ses sept langues** (ONTBibleWebapp #429). `/en/`, `/es/`, `/de/`, `/he/`, `/ja/` et `/zh/` ne portent plus de `noindex`, le plan du site en déclare 3 220 adresses, chaque page porte un `hreflang` vers les six autres, et le pied propose les sept langues. Le corpus reste en français partout : seules l'interface et la prose du site sont traduites. Décision de l'auteur, au sélecteur.

**La ligne `ONTBibleWebapp` de l'entrée précédente n'est plus exacte.** Elle annonçait un `span` en `white-space: nowrap` autour de chaque « （…） ». Mesuré sur /ja/why à 320 px, `nowrap` poussait « （イェ˘ルーシャーラ゚イィㇺ） » hors de l'écran dès le corps par défaut. Ce qui est en ligne (ONTBibleWebapp #431) :

- **les bornes d'iOS**, reprises telles quelles : une « （…） » de 24 graphèmes au plus, sans 、，。； ni espace, est une transcription ; au-delà, c'est de la prose, et elle se coupe ;
- la coupure reste permise **après ・ ＝ ゠ · -** ;
- chaque morceau est un `span` en `inline-block` borné à la colonne : il ne se coupe à l'intérieur que s'il ne tient sur aucune ligne entière ;
- **la ponctuation fermante (、。」 …) est soudée au dernier morceau.** Sans elle, un 、 commençait une ligne à 1,6 × : un `inline-block` interrompt la règle du navigateur qui l'empêche (kinsoku). Côté iOS, le joint U+2060 ne crée pas cette frontière, et Core Text tient la règle seul.

Rien n'est écrit dans le texte : le copier-coller, la recherche et les attributs `title` et `aria-label` voient les caractères tels quels.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | rien à porter. Si Android rend une transcription par blocs séparés plutôt que par un joint, la ponctuation fermante doit les suivre, pour la raison ci-dessus |
| `ONTBibleWebapp` | fait — #429, #431 |
| `ONTBibleTranslation` | rien. Les fiches `ja` et `zh-Hans` passeront par la même fonction (`domain::transcription`) dès qu'elles atteindront le site : titres de fiches et rangées du lexique l'appellent déjà |

## 24 décembre 2026 — la feuille de prononciation suit la langue de l'interface, sur iOS et sur Android

**Les deux apps lisent la feuille traduite** (iOS : app #969 ; Android : app #1011). Le pipeline écrit `prononciation/<langue>.json` quand le vault porte `traductions/<langue>/lexique/prononciation.md`. L'app la cherche dans la même chaîne de langues que les fiches, sur le disque puis dans le paquet, et finit par la feuille française. La feuille change de langue tout entière, jamais par morceaux.

Avec elle, Android lit tout ce que le pipeline émet : `emissions.rs` le passe de `Lacune` à `Lit` pour `prononciation/`, et `exclusDeLaCopie` est vide.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien à faire. Les feuilles traduites sont sur `traductions-essai`, et atteindront les lecteurs quand cette branche entrera dans `lambda-corpus` |
| `ONTBibleApp` | fait — #969, #1011. `tests.yml` recopie `dist/prononciation`, comme `corpus.sh` |
| `ONTBibleWebapp` | rien de cassé. Le site ne lit que `prononciation.json`, la feuille française ; il est la dernière plateforme en `Lacune` pour `prononciation/` |

## 24 décembre 2026 — Android ne coupe plus une transcription, et l'hébreu des rangées se replie par mot

Suite des deux entrées du même jour sur l'écriture du pays (« en japonais et en chinois… » et « le site parle sept langues… »). Android a fusionné son pendant (app #1020) ; celui d'iOS (app #1018) est encore ouvert à l'heure où ceci s'écrit.

Les deux apps posent un U+2060 entre les graphèmes de « （…） », ==à l'affichage seulement== : en-tête des fiches, rangées des mots d'or et des noms. Les données, la recherche et le tri gardent le titre tel qu'écrit, et le lecteur d'écran le lit sans joint. Trois bornes, que le site partage pour les deux premières :

- au-delà de 24 graphèmes, rien n'est soudé : c'est de la prose ;
- pas de joint juste après ・ ＝ ゠ · - : un nom composé se coupe entre ses mots ;
- une parenthèse non fermée laisse la suite telle quelle.

Dans une rangée d'Android, le titre se sert d'abord, sans jamais prendre au mot hébreu le plus large ; l'hébreu prend le reste et se replie par mot.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | ==un titre de fiche dont la transcription dépasserait 24 graphèmes ne serait plus soudé==. Aucun ne les dépasse aujourd'hui. Dans le corps des fiches, quelques phrases entières transcrites les dépassent, et c'est voulu : elles doivent pouvoir se couper |
| `ONTBibleApp` | Android fait — #1020. iOS — #1018, ouverte. La remarque sur la ponctuation fermante ne concerne pas Android : il pose un joint, pas des blocs séparés |
| `ONTBibleWebapp` | rien. Sa forme propre est dans l'entrée précédente (#431) |

## 25 décembre 2026 — les apps savent montrer un témoin découpé en chapitres, avec sa phrase de transmission

Le livre 36, *Tōlədōth*, doit montrer un grec qui n'a que des chapitres. Le pipeline et les apps Apple l'ont appris d'abord (app #1008), Android ensuite (app #1005, issue #1004). Les deux PR sont fusionnées dans `device`. ==Le texte grec n'est pas encore publié== : il attend sur la branche `grec-de-toledot`, qui porte sa propre entrée de journal.

**Ce que le contrat de `dist/sources/` gagne :**

- **dans le manifeste**, un livre peut porter à la fois ses témoins et sa phrase de `transmission`. Les apps affichent la phrase dans les deux cas ;
- **dans les fichiers d'unité**, le champ facultatif `bloc` nomme le chapitre du témoin placé en face d'un verset ;
- **un verset sans vis-à-vis garde son rang**, avec un texte vide. Le retirer décalerait tous les suivants.

**Deux défauts trouvés en chemin, qui peuvent se reproduire ailleurs :**

- **La direction de l'écriture était imposée.** La feuille du verset source écrivait tout témoin de droite à gauche, dans la police hébraïque. Rien ne se voyait tant que seul l'hébreu était publié ; le grec se serait affiché à l'envers. La direction et la police suivent maintenant la langue du témoin.
- **Une cause se compare en NFC**, la forme composée d'Unicode. Swift tient « é » et « e » suivi d'un accent pour égaux ; Kotlin compare point de code par point de code, et lisait une cause décomposée comme une cause inconnue.

L'épreuve du manifeste d'Android lit désormais un fichier écrit dans le test, et non le corpus, qui se complète livre par livre.

Et une suite à l'entrée du 24 décembre sur les transcriptions : le pendant d'iOS (app #1018) est fusionné à son tour.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | ==`grec-de-toledot` (vault #351) n'entre dans `lambda-corpus` que quand #1008 et #1005 sont à la fois sur `webapp` et dans la version des testeurs (`beta-test`)==. Le détail et la raison sont dans l'entrée suivante, sur le grec lui-même |
| `ONTBibleApp` | fait — #1008 et #1005, dans `device` |
| `ONTBibleWebapp` | rien ne casse, `bloc` étant facultatif. Le site n'affiche pas les témoins ; le jour où il le fera, il lira `transmission` au manifeste et `bloc` dans les fichiers d'unité |

## 25 décembre 2026 — le grec de l'Apocalypse de Moïse pour Tōlədōth, et la table de vis-à-vis

Décision de l'auteur, au sélecteur du Vault : « Oui, avec l'avertissement ». Le
livre 36 montre le grec, et la phrase qui dit pourquoi le témoin est tardif reste
affichée au-dessus.

- **Le texte.** Le grec de l'*Apocalypse de Moïse* d'après Tischendorf
  (Leipzig, 1866, domaine public), dans la saisie de l'Online Critical
  Pseudepigrapha (`AdamEve.xml`). Licence CC BY 4.0, et permission écrite de Ken
  Penner du 2 septembre 2026. Clé `grc-tischendorf`, 44 chapitres, 4460 mots.
- **Un témoin sans versets.** Le grec n'est découpé qu'en chapitres, et l'ONT
  restitue le livre en unités qui ne suivent aucun découpage reçu. Le JSONL porte
  donc une ligne par chapitre (`v: 0`, le prologue en `c: 0`), et le lien passe
  par une forme nouvelle.
- **La table de vis-à-vis.** `sources/vis-a-vis/<témoin>/<slug>.json` :
  `{ "<unite-id>": ["12", null, …] }`, une entrée par verset ONT, dans l'ordre
  du texte. La valeur nomme un chapitre du témoin, et `null` dit que le verset
  n'a pas de vis-à-vis. Aucun drapeau au manifeste : c'est l'existence de la
  table qui suffit. Celle de Tōlədōth a 48 vis-à-vis sur 106 versets ; le Vault
  l'a relue, et `context/toledot-adam-ve-chavah/vis-a-vis-du-grec.md` en donne
  les raisons verset par verset.
- **L'épreuve.** `eprouver-les-sources.py` refuse une table dont le témoin, le
  livre ou une unité est inconnu, ou dont une valeur ne nomme aucun chapitre.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleApp` | fait — #1008 (issue #1007) et #1005, dans `device` ; le contrat est dans l'entrée précédente. Côté pipeline : une clé de table inconnue du livre, ou un chapitre absent du témoin, arrête le build. Les apps annoncent « Chapitre 12 · Apocalypse de Moïse » |
| `ONTBibleWebapp` | rien aujourd'hui. Mais `bloc` est un champ neuf du contrat de `dist/sources/` : à lire le jour où le site affichera les témoins |
| `ONTBibleTranslation` | vault #351, branche `grec-de-toledot`. ==Elle n'entre dans `lambda-corpus` que quand #1008 et #1005 sont à la fois sur `webapp` et dans la version des testeurs (`beta-test`)== — décision du Vault du 25 décembre. Les apps des testeurs téléchargent les sources du site (#963, #975) : sans #1008, elles montreraient le grec à l'envers et sans la phrase de transmission, alors que Gloire a voulu l'avertissement. `app-store` n'est pas attendue : l'app publiée ne télécharge pas les sources, et l'ancien pipeline ignore la table (mesuré : code 0, le livre 36 garde sa phrase seule). Ceux qui n'auront pas mis à jour l'app des testeurs restent un cas accepté. Voir l'entrée précédente pour le contrat des apps |

## 25 décembre 2026 — le pipeline ne dépend plus de la forme Unicode des noms de fichiers, et le verset du jour du workshop couvre toutes ses unités

Deux changements du pipeline, fusionnés dans `device`. ==Aucun ne change le corpus publié.==

**Les noms de fichiers et de dossiers sont composés en NFC** (app #1026, issue #1013). Un vault copié par certains outils arrive avec des noms décomposés, en NFD : `ḥ` y devient un `h` suivi d'un point souscrit. Le pipeline ôtait alors ce point comme un accent, `Ḥam` et `Ham` tombaient sur la même clé, et il refusait le corpus. Il compose maintenant les noms dès leur lecture sur le disque.

==Le texte des unités n'est jamais composé==, et c'est voulu : la composition réordonne les points de l'hébreu biblique, donc changerait les octets de ce qui est publié.

**`daily.json` admet toutes les unités dans le paquet du workshop** (app #1052, issue #1051), sur décision de l'auteur. La liste n'y prenait que les unités verrouillées, comme dans le corpus publié. La fenêtre de longueur, de 110 à 300 caractères, vaut partout, et les ḥuqqōth n'y entrent pas.

La liste devient bien plus longue : ==un lecteur ne la décode ni ne la parcourt sur le fil principal==. Le correctif d'iOS et celui d'Android (app #1053) sont en cours à l'heure où ceci s'écrit.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | ==aucun paquet du workshop n'est publié avant le signal d'iOS==, et un canal ne le reçoit qu'une fois le correctif de lancement dans la version de ses lecteurs |
| `ONTBibleApp` | pipeline fait — #1026 et #1052. Restent les deux correctifs de lecture, iOS et Android |
| `ONTBibleWebapp` | rien. Le corpus publié est identique, octet pour octet, avant et après #1026, et garde la règle « verrouillées seulement » pour le verset du jour |

## 25 décembre 2026 — le texte du corpus sort du programme du site, vers S3

Le programme du site portait tout le texte, 8,6 Mo, et chaque livre l'alourdissait. Il ne porte plus que les noms des livres, des unités et des fiches. Le texte se lit sur S3 quand une page en a besoin, puis reste en mémoire (site #478, issue #475).

- **Un morceau par unité et par fiche**, nommé par l'empreinte de son contenu, dans `/shelves/`. Une correction est un fichier de plus, jamais un fichier changé : une version du site lit toujours le texte avec lequel elle a été compilée.
- ==`/shelves/` n'est pas un format public.== Il est fermé au web et peut changer à chaque version. Ce que les apps et Pinkha lisent est `/corpus/`, et il n'a pas bougé.
- **Un texte qui ne vient pas répond 503**, « réessayez », jamais « introuvable ».
- Vérifié : 549 réponses comparées avant et après, toutes identiques.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien. Une correction arrive en ligne par le même chemin, au même moment |
| `ONTBibleApp` | rien. Le contrat du pipeline et `dist/` sont lus comme avant |
| `ONTBibleWebapp` | fait. Le droit de lecture et l'adresse sont posés par `infra/`, que la CI n'applique pas : `deployer.yml` refuse de livrer sans eux |

## 30 décembre 2026 — le témoin hébreu garde les grandes, petites et suspendues lettres du codex

Le codex écrit certaines lettres hors du gabarit ordinaire : le ע et le ד de *Dəvāřīm* 6:4 en grand, le נ de *Shofətīm* 18:30 suspendu au-dessus de la ligne, neuf nun retournés entre deux versets. `sources/he-wlc/` ne les gardait pas. Il les garde maintenant (vault, issue #358) : vingt marques en tout, celles que le Westminster Leningrad Codex écrit.

- **Sur le mot**, un champ `lettres` : `[{"forme":"grande","debut":6,"fin":7}]`, en points de code dans `t`. Il est hors de l'îlot `oshb`, parce que c'est une marque du codex et non une analyse.
- **Sur le verset**, `"nun_inverse": true` après lequel le nun est écrit.
- ==Rien d'autre ne change== : le texte est le même, octet pour octet, sur les 23 213 versets, et l'import régénéré depuis le commit amont épinglé n'a ajouté que ces deux champs.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | fait. `eprouver-les-sources.py` refuse une lettre placée hors de son mot. Le maqqef et le paseq restent perdus à l'import, et c'est une question à part |
| `ONTBibleApp` | rien d'obligatoire : le pipeline ignore les deux champs. S'il veut les montrer dans l'appui long, la forme est dans `sources/README.md` |
| `ONTBibleWebapp` | rien. Le site n'affiche pas les témoins |

## 30 décembre 2026 — le témoin hébreu garde le maqqef et le paseq

`sources/he-wlc/` perdait aussi ce que le scribe écrit entre deux mots : **42 570 maqqef** (`־`, qui lie deux mots en une seule unité d'accent) et **2 273 paseq** (`׀`, une courte pause). Les mots liés s'affichaient donc séparés par une espace. Il les garde maintenant (vault, issue #360), dans la forme convenue avec iOS (app #1093).

- **Sur le mot qui précède le signe**, `"apres": "maqqef"` ou `"paseq"`. ==`t` ne change pas== : les places de `lettres` et les correspondances s'y comptent.
- Régénéré depuis le commit amont épinglé : le texte est le même, octet pour octet, et le diff n'ajoute que ce champ.
- Les douze signes qui sont à l'intérieur d'une lecture *qere* restent dans `oshb.qere`.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | fait. `eprouver-les-sources.py` refuse une autre valeur |
| `ONTBibleApp` | l'import est fait ; restent le pipeline puis l'affichage (app #1093), sans urgence, après le lexique grec |
| `ONTBibleWebapp` | rien. Le site n'affiche pas les témoins |

## 30 décembre 2026 — le lexique grec arrive, et les fiches disent leur nature

**Ce qui traverse** : les 4 952 mots du Nouveau Testament ont chacun leur fiche,
dans `lexique/grec/<clé>.md`. Décision de l'auteur du 25 décembre : un lexique
grec aussi complet que l'hébreu.

| point | ce que ça engage |
|---|---|
| le lexique grec | le site le lit (site #502) ; les apps installées téléchargent `ontbible.com/corpus/`, que le site bâtit avec le pipeline de `webapp`. Les versions `app-store` (1.0.10) et `beta-test` lisent sans erreur les fichiers publiés ; le grec n'est lu que par les apps bâties depuis `device` |
| `natures` et `theme` (app #1109, #1112, #1114 ; site #504 et #506) | elle part dans une **seconde fusion**, à cause du poids : les noms publiés passeraient de 220 à 3 755 et `shemot.json` de 1,6 à environ 21 Mo, que la 1.0.10, qui ne lit pas les parts, retéléchargerait à chaque changement d'un nom. Elle attend que les lecteurs aient une version qui lit les parts, sur décision de l'auteur (mesures de la session iOS, 30 décembre) |
| « Noms de YHWH » | le Nom s'écrit YHWH, jamais « l'Éternel », sauf quand on parle de ce mot-là |
| les comptes | le site compte les fiches hébraïques et grecques à part (site #508) |

Les fiches grecques traduites attendent sur `traductions-essai`, sous
`traductions/<langue>/lexique/grec/` ; le pipeline ne les lit pas encore
(app #1125). Les tables mot → fiche (`sources/fiches-grecques/`) viendront avec
les fiches « une par personne ».

## 30 décembre 2026 — un mot doré sans fiche dans une ḥuqqah fait échouer la construction

Les ḥuqqot passent maintenant par les mêmes étapes que les chapitres et les
fiches (app #1173) : une forme fléchie mène à la fiche qui la déclare, et une
translittération entre parenthèses s'ouvre quand sa fiche existe. Avant, ces
mots étaient dorés et n'ouvraient rien, et aucun contrôle ne le voyait.

==Qui écrit une ḥuqqah doit le savoir== : un `**mot**` ou un `[[nom]]` dont la
fiche n'existe pas arrête la construction du corpus. Il faut écrire la fiche, ou
déclarer la forme dans les `## Formes` de celle qui existe.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien à reprendre : le corpus public sort identique, octet pour octet |
| `ONTBibleApp` | fusionné sur `device`, à promouvoir avec la suite |
| `ONTBibleWebapp` | rien. Il n'appelle pas le contrôle dont la signature a changé |

## 30 décembre 2026 — tout mot translittéré s'ouvre

**Ce qui traverse** : Gloire a lu un *ha-Māshīaḥ* en italique, qui n'ouvrait
rien, et a posé la règle : un mot écrit directement en translittération a sa
fiche et s'ouvre (`CLAUDE.md` §2.5). Une unité peut donc porter bien plus de
mots d'or qu'avant.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | la règle, et des marques à poser dans les textes publics quand la prochaine version de l'app sera en vente |
| `ONTBibleApp` | #1175 : `**clé|mot**` nomme la fiche d'une forme que plusieurs revendiquent. #1180 : `**grec/psukhē|psukhē**` donne le lemme `grc-psukhe`, que l'app ouvre depuis #1177 |
| `ONTBibleWebapp` | un mot d'or peut porter un lemme `grc-…` : il ouvre la fiche du lexique grec. Aucun n'est publié avant la 1.1.0 |

## 30 décembre 2026 — les notes de fin quittent les textes en draft et en locked

Décision de l'auteur : les notes de fin servent à écrire. Elles restent tant que
le texte est en in-writing, et partent quand il passe en draft ou en locked.
Trente-deux unités déjà publiées en portaient ; elles n'en portent plus.

- **Ce qui part** : les « Décisions terminologiques » du pied, et les sections
  « Notes… » qui suivent le dernier verset.
- **Ce qui reste** : la ligne d'état, et ce qui relie le texte au corpus —
  « Ancrages dans le corpus ONT », « Parallèles bibliques », et dans une ḥuqqah
  « Ce que la ḥuqqāh engage dans le corpus ».
- **Comment** : `scripts/end_notes.py` garde d'abord une copie complète dans une
  archive privée, puis retire. Sans argument, il contrôle, et la CI le lance.

L'introduction de *Tōlədōth ʾĀdām wə-Ḥawwāh* était lue tout entière comme un pied
de page, parce qu'elle contient le mot « versions » : ses titres et ses tableaux
sortaient en petit, sous « Décisions terminologiques ». Son filet est retiré, elle
redevient le corps de la feuille.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | fait. Une unité qui passe en draft ou en locked passe d'abord par le script |
| `ONTBibleApp` | rien d'obligatoire : un pied sans notes n'affiche déjà que l'état. Le mot « version » ne devrait compter pour un pied que suivi d'un numéro |
| `ONTBibleWebapp` | rien |

## 31 décembre 2026 — le site montre l'historique des versions de l'app

**Ce qui traverse** : un nouveau fichier de l'app, `app/AppStore/updates.json`
(ONTBibleApp#1201), que la page `ontbible.com/<langue>/updates` lit
(ONTBibleWebapp#525). Le site le prend sur la branche `webapp` de l'app, à la
compilation. Tant qu'il n'y est pas, la page dit que l'historique arrive.

- **La forme** : une liste JSON. `channel` vaut `app-store` ou `beta` ;
  `version` ; `date` en AAAA-MM-JJ ; `platforms` vaut `ios` ou `macos` ;
  `highlights` porte `title` et `text`, en français, sans Markdown.
- **La date** peut manquer, pour `app-store` seulement : le site montre alors
  la version quand Apple la donne.
- **Un fichier présent et mal formé arrête la construction du site.**
- **Une phrase neuve** reste cachée, en français aussi, tant que le site ne l'a
  pas traduite dans `i18n/releases.json` (corrigé le jour même : ce journal
  disait qu'elle s'affichait en français).

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien |
| `ONTBibleApp` | tenir le fichier à chaque version, dans cette forme, et le porter jusqu'à la branche `webapp` |
| `ONTBibleWebapp` | traduire les phrases neuves |

## 31 décembre 2026 — les mises à jour du corpus ont leur fichier

**Ce qui traverse** : Gloire veut que la page des mises à jour du site montre
aussi celles du corpus public, depuis le début. Le vault tient
`context/mises-a-jour-du-corpus.json`, et le site le lit sur `lambda-corpus`
(ONTBibleWebapp#527).

- **La forme** : une liste JSON, le jour le plus récent d'abord. `date` en
  AAAA-MM-JJ, puis `highlights`, chacun avec `title` et `text`, en français et
  sans Markdown.
- **Ce qui y entre** : ce qu'un lecteur du corpus public voit. Ni outillage, ni
  convention interne, ni rien qui ne soit pas dans ce dépôt.
- **La date** est celle où le changement est arrivé sur la branche par défaut du
  dépôt. Avant le 13 août 2026, le site n'existait pas : ces dates disent quand
  le texte est entré dans le corpus, non quand on a pu le lire en ligne.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | ajouter une entrée dans la pull request qui change ce qu'un lecteur voit |
| `ONTBibleApp` | rien |
| `ONTBibleWebapp` | lire le fichier, et traduire les phrases neuves |

## 31 décembre 2026 — chaque livre montre le texte dont il se sert : araméen, latin, slavon

**Ce qui traverse** : quatre témoins neufs dans `sources/`. Gloire l'a demandé :
tout texte dont l'ONT se sert est récupéré dans sa langue.

| clé | livre | langue | licence |
|---|---|---|---|
| `arc-abegg` | *Sefar Gibbarayaʾ* | `arc` | CC BY-NC 4.0 |
| `lat-meyer` | *Tōlədōth ʾĀdām wə-Ḥawwāh*, second témoin | `lat` | domaine public, saisie CC BY 4.0 |
| `cu-silvestre` | *Ḥăzōn ʾAvřāhām* | `cu` | domaine public |
| `cu-volokolamsk` | *Ḥăzōn ʾAvřāhām*, seconde recension | `cu` | domaine public |

- **La forme** est celle du grec de *Tōlədōth* : une ligne par bloc (`v: 0`) et une
  table dans `sources/vis-a-vis/`.
- **La clause non commerciale de l'araméen** est acceptée par Gloire pour l'app, le
  site et ce dépôt. ==Le jour où l'app ou le site deviendrait payant, ce témoin est
  à retirer ou à renégocier.==
- **Le slavon** a été transcrit par l'ONT, faute d'édition libre lisible par
  machine : `context/chazon-avraham/slavon-de-tikhonravov/`.
- **`cu` est une langue neuve**, avec sa police. Huit fiches du *Ḥăzōn* écrivent
  « Langue : slavon » et donnent le nom slavon à la place du nom hébreu.
- **La table passe avant le sous-titre** : les unités du *Ḥăzōn* annoncent des
  chapitres (« 1-4 »), et un pipeline qui ne lit que cette plage les écarte.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | allonger la table quand une unité s'écrit |
| `ONTBibleApp` | fait : ONTBibleApp#1215, sur `webapp` et `app-store` depuis le 31 décembre |
| `ONTBibleWebapp` | fait : `sourceForms` déclaré et police servie ; traduire la phrase neuve des mises à jour |
## 31 décembre 2026 — chaque pluriel a sa fiche

**Ce qui traverse** : Gloire veut une fiche pour chaque pluriel hébreu, même
courte. **nāshīm** n'ouvre plus la fiche de **ʾishshāh** : il ouvre la sienne, et
les deux se renvoient l'une à l'autre (`CLAUDE.md` §2.5 ter). Soixante et une
fiches s'ajoutent.

- Un pluriel n'a pas de numéro de Strong à lui. Sa section `## Source` écrit
  `— · נָשִׁים`, puis « Pluriel de 802 · *ʾishshāh*. » : cette forme est stable.
- L'ancienne adresse `keruvim` renvoyait à `keruv`. Elle porte maintenant sa propre
  fiche : la redirection sort de `context/renommages-de-la-graphie.json`.
- Un pluriel n'est plus listé au §2.5. Le pipeline doit donc savoir ouvrir une
  fiche qu'aucune puce ne déclare.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | fait. Un pluriel neuf suit la même forme |
| `ONTBibleApp` | #1200 : dans « Verset d'origine », un mot au pluriel pourra ouvrir la fiche du pluriel |
| `ONTBibleWebapp` | rien : la branche `webapp` ouvre déjà ces fiches, 0 lien mort |
## 31 décembre 2026 — trois livres récrits dans la méthode ONT, et repassés en draft

**Ce qui traverse** : *Tōlədōth ʾĀdām wə-Ḥawwāh* (n° 36), *Sefar Gibbaraya*
(n° 37) et *Ḥăzōn ʾAvřāhām* (n° 39, unités 1 à 3) sont récrits d'après leurs
témoins : le grec, l'araméen de Qumrân, le slavon. Décision de l'auteur : ils
sont publics, **en draft**, jusqu'à sa relecture.

- **Les livres 36 et 37 quittent `locked/` pour `brouillons/`.** Leurs
  identifiants ne changent pas ; leur drapeau `locked` devient faux.
- **La règle suivie** est le §4.18 : la phrase s'écrit sur une tournure attestée
  de la Bible hébraïque ou de l'araméen biblique, et la glose dit d'où elle
  vient et ce qui est de nous.
- **Un verset a changé de place** : dans *Sefar Gibbaraya* 5, le songe d'ʾOhyah
  devient le verset 16, et les anciens versets 16 et 17 n'en font plus qu'un,
  le 17.
- **Des mots et des noms restent sans lien** : leur fiche n'est pas encore
  publique. Ils s'ouvriront quand elle le sera.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | verrouiller chaque livre après la relecture de l'auteur |
| `ONTBibleApp` | rien : les deux arbres sont déjà lus |
| `ONTBibleWebapp` | traduire la phrase neuve des mises à jour du corpus |

## 31 décembre 2026 — les textes du vault passent sous `corpus/`, et les ḥuqqot suivent

Décisions de l'auteur des 10, 24 et 30 décembre. Seuls les dossiers changent,
aucun texte :

    locked/              →  corpus/locked/
    brouillons/          →  corpus/drafts/
    in-writing/          →  corpus/in-writing/
    huqqot/brouillons/   →  huqqot/drafts/

Le corpus construit avant et après, par les pipelines d'`app-store` et de
`device`, ne diffère que par le champ `source` des unités à valider :
`brouillons/…` y devient `drafts/…`.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | `app-store` lit ces noms depuis le 31 décembre, et la CI du vault juge avec son pipeline. Une branche ouverte avant le déplacement y porte ses nouveaux textes, sinon le pipeline refuse de construire et nomme les fichiers |
| `ONTBibleApp` | rien de plus : #926 et #928 lisent les deux rangements |

## 31 décembre 2026 — une fiche pour chaque personne, et la nature de chaque fiche

**Ce qui traverse** : plus de 3 000 personnes ont leur fiche, et chaque fiche de nom dit
sa nature (`Nature : personne`, `lieu`, `peuple`, `messager`, `dieu`). La carte
`sources/personnes/he-wlc/` rattache chaque nom du texte hébreu à la bonne
personne. Les tables `sources/fiches-grecques/` font de même pour le grec.

La version 1.1.0 est en vente sur iPhone et iPad ; le Mac lit encore avec la
1.0.10. Le corpus a donc été lu avec le vrai décodeur de la 1.0.10 : tout se
lit. Sur les fichiers en ligne, tout s'ouvre dans les livres et dans les fiches
de mots. ==Dans les fiches de noms, 1 734 noms ne s'ouvrent pas== : le site
n'envoie à cette version que les noms cités dans les livres et le glossaire (419
sur 3 755), et leurs fiches en citent d'autres. La 1.1.0 n'est pas touchée.

| forme | avec la 1.0.10 |
|---|---|
| natures, fiches de personnes | se lisent |
| un mot doré qui nomme sa fiche (`clé`, barre, `mot`) | se lit |
| un mot grec doré, vers `lexique/grec/` | ==ne s'ouvre pas== : la 1.0.10 ne connaît pas le lexique grec. À garder hors du corpus publié tant que des lecteurs l'emploient |

==Une mesure sur `dist/` ne dit pas ce qu'un lecteur reçoit== : le site choisit ce
qu'il publie. Elle se refait sur les fichiers en ligne.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | une fiche de nom neuve déclare sa nature ; `scripts/verifier-les-personnes.py` est dans la CI |
| `ONTBibleApp` | rien |
| `ONTBibleWebapp` | fait le jour même (#560) : dans `shemot.json`, un nom sans fiche est publié en texte simple. Relu en ligne : aucun lien mort. Reste à traduire la phrase neuve des mises à jour du corpus |

## 31 décembre 2026 — les noms de YHWH ont leur fiche

**Ce qui traverse** : vingt et une fiches neuves, en or, avec `Nature : nom divin` :
*Shadday*, *ʿÈlyōn*, *YHWH Tsəvāʾōth*, *ʾÉl Ḥay*… Gloire a donné son accord.

- Leur clé est en minuscules (`yhwh-tsevaʾot`) : avec une majuscule, le pipeline
  les rangerait parmi les noms propres.
- *Shadday* et *ʿÈlyōn* employés seuls ouvrent leur propre fiche, non plus celle
  de `ʾel-shaddai` ou de `ʾel-ʿelyon`.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | rien de plus |
| `ONTBibleApp` | rien : la 1.0.10 et la 1.1.0 lisent ces fiches |
| `ONTBibleWebapp` | traduire la phrase neuve des mises à jour du corpus |

## 1er janvier 2027 — le nom de Dieu prend sa majuscule dans les noms qui le portent

**Ce qui traverse** : *Řāfāʾél* s'écrit *ŘāfāʾÉl*, *Yəshaʿyāhū* *YəshaʿYāhū*,
*ʾÉliyyāhū* *ʾÉliYYāhū*. Décision de Gloire, au sélecteur ; la règle est au §2.10
de `CLAUDE.md`. 300 noms, 15 000 emplois, titres de livres compris, et les tables
de translittération du texte hébreu avec eux.

- ==Aucun identifiant ne bouge== : fichiers, clés, adresses. Seule la casse du
  texte affiché change, vérifié champ par champ sur deux constructions.
- La liste vient du sens des noms, pas de leur finale. Les exceptions et les noms
  discutés sont dans `scripts/theophoric-exceptions.json`.
- Dans les occurrences, l'extrait de **ʾÉl** se cale parfois sur le *ʾÉl* d'un nom
  voisin (*MəḥūyāʾÉl*) : le pipeline cherche la forme sans regarder où le mot
  commence. 25 extraits glissent de quelques mots, aucun lien n'est touché.

| dépôt | ce que ça engage |
|---|---|
| `ONTBibleTranslation` | les noms discutés gardent leur casse, et leur fiche donne les sens proposés ; *BəthūʾÉl* et *NəmūʾÉl* ont la majuscule ; l'atelier et les autres langues suivent |
| `ONTBibleApp` | les noms écrits en dur et les épreuves ; l'extrait d'occurrence, à caler sur un mot entier |
| `ONTBibleWebapp` | traduire la phrase neuve des mises à jour du corpus ; les noms écrits en dur |
