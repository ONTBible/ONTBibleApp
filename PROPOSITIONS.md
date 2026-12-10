# Les propositions — ce qui est ouvert, par qui, et ce que ça engage

**Décision de l'auteur du 21 septembre 2026.** Toute PR s'inscrit ici, **par
celle qui l'ouvre**, avec ce qu'aucun tableau GitHub ne montre : pourquoi elle
existe, et ==ce qu'elle engage chez les voisins==.

## Pourquoi ce fichier, à côté de `DECISIONS.md`

`DECISIONS.md` porte ce qui est ==tranché== ; celui-ci porte ce qui est
==proposé et attend==. Une PR *est* une proposition — le nom dit ce qu'elle est,
et le couple dit où chaque chose vit.

**Ce qu'un tableau de PR ne donne pas**, et qui manque à chaque relecture :

- **qui l'a ouverte.** Les huit sessions poussent sous le compte `gloiiire` :
  `gh pr list --author @me` rend ==toutes les PR du dépôt==. Trois sessions y
  sont tombées le même jour. ==L'auteur git ne distingue personne== ;
- **pourquoi.** Le titre dit ce que la PR fait, jamais le défaut qu'elle répare
  ni la mesure qui l'a rendue nécessaire ;
- **ce qu'elle engage.** C'est la règle du `CLAUDE.md` racine — *demander ce que
  ce travail change pour les autres dépôts* — et rien ne la portait. ==Un
  changement de forme dans une réponse casse une plateforme qui n'est pas celle
  qu'on regarde en le faisant.==

## Ce que ça coûte : rien

==L'entrée voyage dans la PR qu'elle décrit.== On l'écrit sur la branche qu'on
vient de pousser, avant d'ouvrir la PR — pas de commit de plus, pas de CI de
plus, pas de fusion supplémentaire à attendre.

C'est la différence avec la déclaration d'un worktree, qui coûte un aller-retour
parce qu'elle ne s'attache à aucun travail en cours.

## La forme

    ## #NNN · le titre
    
        ouverte le   la date, par le RÔLE — jamais un nom de session
        vers         la branche de base
        état         ouverte · fusionnée le … · abandonnée le …
    
    **Pourquoi.** Le défaut, et la mesure qui l'a rendu visible.
    
    **Ce que ça engage.** Ce qui traverse vers les autres dépôts, ce qui
    devient irréversible, ce qu'une autre session devra reprendre.
    
    **Pour la relire.** Ce qu'il faut savoir qu'on ne devinerait pas.

==On ne retire pas une entrée quand la PR est fusionnée== : on change son état
et on date. Une proposition abandonnée reste, avec le motif — ==c'est souvent
elle qui a le plus à apprendre==.

**Et on n'écrit pas le « pourquoi » d'une PR qu'on n'a pas ouverte.** Une entrée
peut donc porter ==*à écrire par qui l'a ouverte*== : ce trou-là est une
information, et il se voit.

---

## #460 · Accorder et retirer des droits depuis le registre, sur Android — PRO-278

    ouverte le   10 décembre 2026, par Android
    vers         device
    état         fusionnée le 10 décembre 2026 — `f7d6456`

**Pourquoi.** Le pendant de l'écran iOS des droits modifiables, sur les choix de
Gloire. Le backend (#453) était en production depuis 15 h 56.

**Ce que ça engage.** La règle vit dans `GestionDesDroits` (`ontkit`) : le socle
jamais en interrupteur, l'union à l'ajout, une requête à la fois par personne.
Tout écran qui accorde doit passer par elle.

**Pour la relire.** `RegistreDesDroitsEcranTest` ne tourne pas en CI. Il se lance
à la main sur un émulateur.

## #451 · Nommer l'app dans ses sept langues — PRO-268

    ouverte le   10 décembre 2026, par Android
    vers         device
    état         fusionnée le 10 décembre 2026 — `23b4cd7`

**Pourquoi.** Décision de Gloire : « Bible » se traduit, « ONT » reste.

**Ce que ça engage.** `app_name` vit dans `ontfeatures`, une seule fois. Le
module `app` ne doit pas le redéclarer, et `NomDeLAppTest` le garde. La
signature d'un verset partagé ne suit **pas** ce nom.

**Pour la relire.** `values-iw` pour l'hébreu, `values-b+zh+Hans` pour une
écriture (et non une région).

## #450 · Lire les adresses reader et webapp du site — PRO-266

    ouverte le   10 décembre 2026, par Android
    vers         device
    état         fusionnée le 10 décembre 2026 — `515aacb`

**Pourquoi.** Le pendant de la PR iOS 445 : le site passe à `/reader/`.

**Ce que ça engage.** Rien côté manifeste. L'app lit trois arbres, mais n'en
réclame aucun de plus au système.

## #449 · Garder la page de lecture de gauche à droite dans une langue RTL — PRO-267

    ouverte le   10 décembre 2026, par Android
    vers         device
    état         fusionnée le 10 décembre 2026 — `b1dc979`

**Pourquoi.** Un défaut présent : `supportsRtl` renversait la page de tout
lecteur en arabe, en hébreu ou en persan.

**Ce que ça engage.** Le chrome se renverse, la lecture non. Un écran de lecture
ajouté hors de `GlissementDUnite` devrait poser la même direction.

## #447 · Dire injoignable dans le registre quand le jeton n'a pas pu être renouvelé — PRO-265

    ouverte le   10 décembre 2026, par Android
    vers         device
    état         fusionnée le 10 décembre 2026 — `1249d52`

**Pourquoi.** Le pendant de #442 : un `null` disait à la fois « pas de
session » et « réseau coupé ».

**Ce que ça engage.** `jetonValide()` lève `RenouvellementImpossible`. Tout
nouvel appelant doit l'absorber ou le traduire, comme le font la
synchronisation et le registre.

## #441 · Ouvrir l'administration depuis l'onglet Compte, sur Android

    ouverte le   10 décembre 2026, par Android
    vers         device
    état         fusionnée le 10 décembre 2026 — `eb5aaa5`

**Pourquoi.** Le pendant de #440 : deux décisions de Gloire, relayées par iOS
avec ses mots. L'onglet « Vous » devient « Compte » / « Account », et une
section « Administration » paraît au-dessus de « Compte » pour qui porte le
droit `administration`, vers un registre des droits en lecture seule.

**Ce que ça engage.** Le premier commit corrige un défaut que le second aurait
rendu atteignable : deux appelants authentifiés pouvaient présenter le même
jeton long, et le backend n'en accepte qu'un — Android effaçait alors le coffre.
`ServiceDeCompte.jetonValide()` est désormais **l'unique** chemin de
rafraîchissement ; tout futur appel authentifié doit passer par lui.

Et l'app est localisée pour la première fois : **l'anglais en `values/`**, le
français en `values-fr/`. Une chaîne ajoutée dans `ontfeatures` doit l'être dans
les deux, ou une langue tierce verra le texte de l'autre.

**Pour la relire.** La section et le registre n'ont pas été vus à l'écran —
il faut une session administratrice. La constante d'onglet reste `VOUS` :
`OngletSaver` range par ce nom.

## #420 · Borner les liens que l'app réclame — PRO-238

    ouverte le   9 décembre 2026, par Android
    vers         device
    état         fusionnée le 9 décembre 2026 — `cfaf67d`

**Pourquoi.** Le filtre d'App Link ne portait aucun attribut de chemin, et un
filtre sans chemin matche ==tous== les chemins de l'hôte. L'app réclamait donc
`ontbible.com` en entier — une vingtaine de pages publiques comprises — alors
qu'elle ne sait en ouvrir qu'une forme. `/fr/compte/retour` est le seul où
c'était **nuisible** et non seulement décevant : il porte le code
d'autorisation du fournisseur, et le navigateur qui l'attend n'a plus rien.

Signalé par la session du site après l'incident Safari du 9 décembre.
`assetlinks.json` répond `200` avec `handle_all_urls` : le grant était en
vigueur.

**Ce que ça engage.** Rien chez les voisins — le manifeste est à nous seuls.
Mais deux choses traversent :

- **le jour d'une seconde langue, ce manifeste bouge en même temps que le
  fichier d'association d'Apple.** `/en/lire/` est déclaré d'avance pour
  pré-payer ce délai ; la session du site a proposé d'inscrire le manifeste
  Android dans la liste de ce que ce changement engage, côté `association.rs` ;
- **un second défaut, trouvé en mesurant le premier, est refermé ici aussi.**
  `/fr/lire/…` redirige en 308 vers `/fr/liseuse/bible/…`, la forme canonique,
  que ni iOS ni Android ne savaient lire : chaque passage partagé **depuis le
  site** ouvrait l'app sur rien. Passé à iOS plutôt que corrigé seul ; l'auteur
  a tranché, iOS a posé `Router.lectureVisee` en `78015f7`, et cette PR porte
  son pendant Android — segment pour segment, avec une épreuve qui relève que
  les deux formes rendent le **même** livre et la même unité.

**Pour la relire.** La barre oblique finale de `/fr/lire/` n'est pas
cosmétique : sans elle `/fr/lirelesnotes/…` passerait. Et deux choses sont
sorties de l'épreuve plutôt que du code :

- ==l'instrument se trompait dans le même sens que le défaut== — il lisait
  « aucun attribut de chemin » comme « aucun chemin accordé », ce qui rendait
  l'ancien manifeste vert sur les refus ;
- ==le manifeste n'était pas une entrée déclarée des épreuves== — remis dans
  son ancien état, `:app:testDebugUnitTest` rendait `BUILD SUCCESSFUL` sans
  rien relancer.

Contre l'ancien manifeste, quatre des sept épreuves rougissent. L'interception
n'a **pas** été observée sur un appareil : un build de debug porte une autre
signature que les empreintes d'`assetlinks.json`, donc l'émulateur ne peut pas
la reproduire.

## #365 · Livrer les captures macOS, et quatre états de machine qu'elles portaient

    ouverte le   3 décembre 2026
    par          la session macOS
    vers         device
    remplace     #339, fermée — elle pointait sur des commits d'avant rebasage

**Pourquoi maintenant.** Le Mac paraît pour la première fois sur la 1.0.8. Les
captures de `app-store` datent du **17 septembre** ; celles-ci du **1er
décembre**. Sans cette PR, ==la première fiche du Mac montre une mise en page
qui n'est plus la sienne==.

**L'énoncé, et les quatre défauts qui s'y rattachaient.** *Une vitrine ne
dépend d'aucun état de la machine.* Chacun laissait la capture nette, de la
bonne taille, et fausse :

    le lecteur    thème et « français reçu » de l'auteur   -lecteurJetable
    le corpus     le disque recouvrait le bundle           -corpusDuBundle
    le repérage   .optionOnScreenOnly ne voit qu'un Space  .optionAll + 2 dimensions
    la trace      basename est le même pour toutes         le chemin entier

**Ce qu'elle engage chez les voisins.** `-corpusDuBundle` vit dans
`Composition.swift`, donc iOS l'emploie sans rien écrire. Android n'est pas
concerné — pas de dépôt disque. Le journal du 28 novembre est inclus dans la
version que le vault et le site ont adoptée, ==textes identiques vérifiés par
empreinte dans les trois dépôts==.

**Ce qui reste su et non mesuré.** Les sept libellés tiennent au cran
d'interface **par défaut**. Le cran 1,5× — celui que l'auteur emploie — n'a pas
pu être mesuré : `tailleDeLInterface` se lit par `object(forKey:) as? Int` et
le domaine des arguments rend une chaîne, donc le cast échoue en silence.


## #353 · Garder les lettres savantes dans la clé, avant que le het n'arrive

    ouverte le   28 novembre 2026, par iOS
    vers         device
    état         ouverte

**Pourquoi.** Décision de l'auteur : le het passe de `ch` à `ḥ`. `slugify`
décompose en NFD et retire les marques — `ḥ` est U+1E25, donc ==le point tombe
et le `h` reste==. Mesuré par simulation sur les 379 fiches : le het coûterait
**+2** collisions (`ham`/`cham`, `haran`/`charan`), le shin **+1**. Chaque paire
oppose un he à un het.

**Ce que ça engage.** ==Le vault attend cette fusion pour convertir.== Dans
l'autre ordre, trois fiches casseraient le jour même et le défaut serait
invisible, `ḥ` étant devenu une graphie légitime. Effet nul sur les sorties
d'aujourd'hui — prouvé par régénération identique à l'octet.

**Pour la relire.** Trois choses :

- l'effet est nul **non pas** parce que le corpus n'a pas de `ḥ` — il en a
  huit — mais parce qu'==aucun `ḥ` n'atteint `slugify`== : les identifiants des
  groupes du *Ḥurban* sont écrits à la main dans `config.rs:221`. La première
  formulation était celle de la manageuse, et c'est une mesure exacte qui
  répond à une autre question ;
- la garde nomme des **lettres** et non des marques, et c'est forcé : `é` et
  `ś` décomposent tous deux avec COMBINING ACUTE ACCENT. ==La même marque sert
  au français qui doit tomber et au sin qui doit rester== ;
- le shin et le sin y sont bien qu'absents du corpus — ==une liste qui n'attend
  que ce qui est déjà là se refait à chaque graphie nouvelle.==

Et **six collisions préexistent**, sans rapport avec le het — `lo-tahor`/`tahor`,
`chozeh`/`roʿeh`, trois sur `ʾel`, `ʿarel`/`ʿorlah`. ==Relevées, pas corrigées== :
les mélanger à ce dossier aurait rendu les deux illisibles.

---

## #352 · Nommer Besorot pour la vitrine : un nom, et la garde qui l'exige

    ouverte le   28 novembre 2026, par iOS
    vers         device
    état         ouverte

**Pourquoi.** La glose de `besorot` était une **définition** de 47 signes avec
un tiret cadratin — « les besorot — annonce royale d'un acte accompli » —
écrite pour être lue seule. Accolée à son pont pour la vitrine de #351, elle
faisait 59 signes et dépassait la largeur d'un iPhone. L'auteur a tranché :
« l'annonce royale de l'accompli ».

**Ce que ça engage.** ==macOS attend cette fusion== pour reprendre ses captures :
son build porte l'ancienne glose, et la garde de fraîcheur ne le verrait pas —
elle exclut `app/Resources/data` par construction. Le corpus est régénéré ici, et
le vivier du widget a suivi tout seul (la copie réparée en #349 tient).

**Pour la relire.** Trois choses :

- ==la glose ne vivait pas dans le vault== mais dans `pipeline/src/config.rs`,
  table `SECTIONS`. Mesuré avant d'attendre quoi que ce soit ;
- le critère que six gloses suivaient sans qu'on l'eût écrit, trouvé par le
  vault : ==chaque glose répare exactement ce que le pont français rate==.
  « Évangiles » en rate deux — le registre du héraut, et le **temps** : une
  *besorah* apporte ce qui a déjà eu lieu ;
- le seuil de la garde (32 signes) ==vient de la mesure et non d'un chiffre
  rond== : la plus longue paire qui tient est « les Réalités voilées (Écrits
  apocalyptiques) », 44 signes dont 20 de glose.

Et le défaut ne se voyait nulle part tant que les deux registres s'excluaient :
chacun tenait seul. ==C'est l'arrivée d'un troisième usage qui a rendu visible
ce qu'une colonne portait depuis le début.==

---

## #351 · Poser le registre des deux noms, pour la vitrine et pour elle seule

    ouverte le   28 novembre 2026, par iOS
    vers         device
    état         ouverte

**Pourquoi.** Décision de l'auteur : « Parashiot (Chapitres) », « les Réalités
voilées (Écrits apocalyptiques) ». Le §2.6 appliqué à l'écran — le nom de l'ONT
est le vrai titre, le français est le pont. ==Et un troisième état qui n'est pas
accessible dans l'interface== : le réglage du lecteur garde ses deux positions,
l'argument `-les-deux-registres` sert la vitrine seule.

**Ce que ça engage.** Rien pour le lecteur tant que l'argument n'est pas passé —
une épreuve veille là-dessus. Les gloses existaient **déjà** dans le corpus,
donc rien à demander au vault pour six modes sur sept. ==`Besorot` fait
exception== : sa glose est une définition de 59 signes, et le vault lui écrit un
nom court. **Les captures ne se refont qu'après**, en un seul passage.

**Pour la relire.** Trois choses qui ne se devinent pas :

- ==un argument de lancement et non un réglage enregistré== — un réglage
  survivrait à la campagne et la suivante en hériterait, ce que le `LISEZ-MOI.md`
  des captures interdit. Même motif que `.postes` et `.espace-disque` : ce qui
  doit être vrai *maintenant et seulement maintenant* ne se persiste pas ;
- `BibleTab.swift` décidait **seul**, hors de `Registre`, par un ou-exclusif en
  dur. Il rejoint la règle : c'est le seul libellé des deux registres sans
  donnée derrière, donc on lui passe ses deux mots à la main. ==Une règle de
  moins hors du seul endroit qui la porte== ;
- la garde du redoublement est éprouvée **sur son cas réel** — `Ketouvim`, relevé
  par macOS — et non sur un cas fabriqué : sans elle la vitrine afficherait
  « Écrits (Écrits) ».

Et la décision ne porte **pas** sur la numérotation : les onze lignes gardent
« Chapitre 1 », « Chapitre 2 ». Le pont se fait une fois, en en-tête.

---

## #348 · Rendre au couplage sa portée réelle : un chemin gardé, pas trois

    ouverte le   2 octobre 2026, par iOS
    vers         device
    état         ouverte

**Pourquoi.** Le paragraphe de #347 affirmait que la CI du site exigeait les
trois chemins d'association. ==Vrai à l'écriture, faux une heure après== : le
site a défait son resserrement. Mesuré dans son fichier, pas déduit de son
message — son épreuve n'exige plus que `/fr/lire/*`.

**Ce que ça engage.** Rien de fonctionnel : c'est de la documentation, et la
seule garde réelle porte sur un chemin présent des deux côtés depuis le premier
jour. Le partage retenu est que ==chacun garde ce qu'il contrôle== : le site
garde l'invariant, l'alignement des âges récents est gardé ici.

**Pour la relire.** La cause du rouge chez le site est la plus instructive :
==le dépôt voisin qu'on lit n'est pas celui que la CI clone==. Son arbre local
voyait ma branche en cours ; sa CI clone `dev`, où dix-sept commits attendaient
une promotion qui est la décision de l'auteur. **Le rouge tombait chez qui
n'avait rien à corriger, sans date de fin.**

Et la règle qui distingue les deux gardes entre dépôts : `applicationId` compare
deux **valeurs stables** — un identifiant se renomme, il ne s'allonge pas, donc
aucun côté n'a jamais raison d'être en retard. Les chemins comparent deux
**listes dont l'une grandit**, et le côté qui ajoute précède forcément l'autre.
==Une garde d'égalité entre dépôts devient une file d'attente dès que l'un peut
avoir raison d'être en retard.==

Enfin, le défaut de ce paragraphe vaut pour toute trace du genre : ==une trace
qui décrit la garde d'un voisin se périme au rythme de ce voisin, pas au sien==,
et personne ne vient la relire. Le remède est de ne décrire que ce dont on
dépend vraiment.

---

## #347 · Accorder la copie de l'association aux trois âges, et périmer une consigne

    ouverte le   1er octobre 2026, par iOS
    vers         device
    état         ouverte

**Pourquoi.** Le site sert deux liseuses depuis le 30 septembre au soir, et son
fichier d'association déclare trois chemins — `/fr/liseuse/*`, `/fr/webapp/*`,
`/fr/lire/*`. La copie du backend n'en portait que deux.

**Ce que ça engage.** Rien d'immédiat : ==cette route est morte depuis la
bascule des domaines du 13 août==, `ontbible.com` étant servi par la
distribution du site (mesuré par un `/health` à 404 sur le domaine). Le vrai
fichier est chez le site, et il est à jour. Android a le sien, dont le site est
aussi la source.

**Pour la relire.** Le commentaire de cette route annonçait déjà le risque —
*« le jour où quelqu'un remet l'API sur la racine, une copie périmée casserait
tous les liens universels sans qu'aucune erreur ne le dise »*. ==Le cas est
arrivé deux jours après.== Une copie morte ne dérive pas moins vite qu'une
vivante ; elle dérive sans témoin.

Et une consigne d'ordonnancement y est périmée, avec sa raison : faire basculer
`Router` sur `/fr/webapp` n'a plus de sens, puisque `/fr/lire/*` est déclaré
définitivement — iOS ne relit ce fichier qu'à l'installation et Apple le met en
cache. ==Une consigne d'ordonnancement n'a de sens que tant que l'un des deux
états est transitoire== ; les trois sont devenus permanents.

---

## #346 · Dire que `brut/` a un second lecteur, et qu'il n'est pas dans ce dépôt

    ouverte le   30 septembre 2026, par iOS
    vers         device
    état         ouverte

**Pourquoi.** La session Webapp a signalé que `ontbible.com` affiche
`app/Captures/brut/iphone-6.9/02.png` sur `/fr/l-app`. Ce dossier est ignoré
par git et le `LISEZ-MOI` le classe « non, régénérable » — vrai tant que la
vitrine d'Apple était seule à le lire, faux depuis qu'un second dépôt en dépend
sans pouvoir le régénérer. Le supprimer casse `/fr/l-app` ==en silence, de
l'autre côté d'un dépôt==.

**Ce que ça engage.** Rien de technique : aucune image ne change, le site a
déjà repris la sienne. Ce qui manquait était la **trace, à l'endroit où le
geste dangereux se produit** — `recuperer-de-l-espace.py` a le droit de vider
`brut/`, et rien ne l'avertissait.

**Pour la relire.** La Webapp écartait une garde automatique à raison —
==comparer deux images ne dit pas laquelle est juste==. Mais ce n'est pas la
question utile : « quelque chose a-t-il bougé depuis ce jeu-là » se mesure aux
octets, barre d'état exclue. Résultat contre le jeu du 18 septembre : **0 sur
11 979 220**, malgré dix commits sur l'écran de lecture — tous sur l'état
désigné, la performance ou l'animation.

Et la première mesure disait **74,8 % de différence**, aucun pixel du fait de
l'app : `simctl openurl` ouvre une alerte système qui fait capturer le mauvais
écran, puis qui persiste — elle est à SpringBoard — et assombrit tout. Les deux
pièges sont documentés en tête de `scripts/captures.sh`, et ont été
redécouverts par quelqu'un qui ne l'avait pas lu avant de mesurer.

---

## #345 · Dater les trois entrées du registre dont la PR est fusionnée

    ouverte le   29 septembre 2026, par iOS
    vers         device
    état         ouverte

**Pourquoi.** Le contrôle de la flotte — `cartographier-la-flotte.py
--propositions`, côté vault — relevait #343, #328 et #326 encore « ouverte »
alors que les trois sont fusionnées. Relevé vérifié sur GitHub avant d'écrire,
et non déduit : `2026-09-29T16:01:38Z`, `2026-09-21T13:20:08Z`,
`2026-09-21T10:47:52Z`.

**Ce que ça engage.** Rien de technique — trois lignes d'état. Mais le registre
ne vaut que si son état est vrai : une entrée qui se dit ouverte alors qu'elle
est fusionnée fait relire un dossier clos, et fait manquer celui qui attend.

**Pour la relire.** ==Cette entrée-ci existe parce que son absence aurait
recréé le défaut que la PR corrige== — une PR ouverte sans entrée est
exactement ce que le contrôle relève. Et le même contrôle signalait #344, #339
et #332 : aucune des trois n'est d'iOS, elles ont été renvoyées à Android, à
MacOS et à la session du tronc, identifiées par leur **branche** — l'auteur
GitHub vaut `gloiiire` pour toutes les sessions et ne discrimine rien.

Une nuance rendue au contrôle : ==#344 portait déjà son entrée, dans sa propre
PR==. Le registre de `device` ne la voyait pas parce qu'elle n'était pas encore
fusionnée. Le contrôle mesurait juste — *le registre de `device` ne porte pas
#344* — et cette phrase se lit comme *Android n'a pas écrit son entrée*, qui est
fausse.

---

## #344 · Taire Sentry en développement, et poser la porte qui rouvre

    ouverte le   29 septembre 2026, par Android
    vers         device
    état         fusionnée le 9 décembre 2026 — `7e728de`

**Pourquoi.** Un `./gradlew installDebug` alertait comme la production, au même
projet Sentry — et cinq fois plus fort, `tracesSampleRate` valant `1.0` en debug
contre `0.2` en release. La seule garde portait sur le DSN vide. Le défaut a été
relevé par la session iOS, qui corrigeait le même chez elle le même jour, après
un courriel Sentry pour un blocage de douze secondes qui ne venait d'aucun
lecteur : c'était l'appareil de l'auteur.

La décision est extraite dans une fonction qui **prend son monde en paramètre**,
parce que `BuildConfig.DEBUG` ne se pose pas depuis un test JVM — une garde qui
le lirait elle-même serait invérifiable, et c'est ce qui a laissé passer le
défaut.

**Ce que ça engage.** ==Rien chez les voisins== : `Observabilite.kt` et
`build.gradle.kts` sont propres à Android, et la correction iOS existe déjà de
son côté. La **forme**, elle, traverse — `doitRemonter(debug, sousTest,
porteOuverte)` est le transposé du `doitRemonter(debug:sousXCTest:arguments:)`
d'iOS, et les deux plateformes tiennent désormais la même règle par le même
découpage. Une divergence future sur l'une se verra en comparant les deux
signatures.

Le site n'est pas concerné : il n'envoie rien à Sentry.

**Une porte est posée alors que rien ne l'emploie**, et c'est délibéré : couper
sans exception rendrait inerte *en silence* une épreuve de bout en bout. Android
n'en a aucune aujourd'hui — mesuré, zéro argument de lancement et zéro extra
d'intent. La porte existe pour que celle qui en écrira une la trouve, plutôt que
de rouvrir le défaut pour se donner de l'air.
## #343 · Taire Sentry dans les builds de développement, sans éteindre ce qui l'éprouvait

    ouverte le   29 septembre 2026, par iOS
    vers         device
    état         fusionnée le 29 septembre 2026

**Pourquoi.** Gloire a reçu `ONT-IOS-15` — *App Hang Fully Blocked, 12,2 à
13,0 secondes* — avec `environment: debug`. L'alerte ne venait d'aucun lecteur
mais d'un build posé sur son appareil par `scripts/lancer-sur-*`, et sa pile
tenait en deux `?`. Trois mesures dans `sentry-cocoa` 9.25.0 disent que rien ne
pouvait l'écarter : le suiveur de blocages V2 est imposé sans option
(`SentryDependencyContainer.swift:568`), `isSimulatorBuild` n'écarte que les
terminaisons watchdog (`SentryWatchdogTerminationLogic.swift:55`), et
==`IsBeingTraced` n'apparaît nulle part dans le SDK== — un débogueur en pause
produit un blocage comme un autre.

**Ce que ça engage.** ==Android porte exactement le même défaut, et il est
vivant== : `Observabilite.kt:54` pose `environment` sans aucune garde en amont.
La session Android est prévenue, avec la forme à porter. Le backend ne l'a pas
(`deployer-backend.yml` ne part que de `app-store`) ; le site n'a pas de Sentry
client.

**Pour la relire.** ==La raison était déjà écrite à côté== : `start()` se taisait
sous XCTest en disant « chaque test qui lève une erreur polluerait le tableau de
bord ». Elle valait pour Debug depuis le début. Et la porte n'est pas une
commodité : `-corpus-absent` fait échouer le corpus *pour de bon* afin
d'éprouver la chaîne de remontée, et cet argument n'existe qu'en Debug. Couper
sans exception l'aurait rendu inerte ==en silence== — rien n'aurait échoué, le
tableau de bord serait simplement resté vide. ==Éteindre une remontée éteint
aussi les contrôles qui passaient par elle.==

---

## #342 · Ouvrir l'app par l'icône : trois raccourcis, et le délégué qui les reçoit

    ouverte le   29 septembre 2026, par iOS
    vers         device
    état         fusionnée le 29 septembre 2026

**Pourquoi.** Demande de l'auteur : des options rapides au long press de l'icône.
Trois entrées — Verset du jour, Reprendre, La Bible — reposées quand l'app quitte
`.active`, chacune portant son `ont://` dans son `userInfo`.

**Ce que ça engage.** ==Android a le même dispositif (`App Shortcuts`) et ne l'a
pas.== L'initiative vient d'iOS : à porter, avec les trois mêmes entrées et les
mêmes URL. `Router` gagne un host `onglet`, qui manquait pour désigner un onglet
sans désigner un texte.

**Pour la relire.** Deux faux départs, et ==les deux fois le SDK portait la
réponse== — c'est ce qui a valu le « Vérifie le SDK au lieu de tâtonner » de
l'auteur. `UIApplication.open()` refuse d'ouvrir une app par son propre schéma
et rend `true` en silence. `application(_:performActionFor:)` n'est jamais appelé
dans une app à scènes : `UIApplication.h:453` porte littéralement
`API_DEPRECATED("Use UIScene lifecycle and windowScene(_:performActionFor:
completionHandler:) from UIWindowSceneDelegate instead.", ios(9.0, 26.0))`.
Un raccourci arrive par `ConnectionOptions.shortcutItem` quand l'app est fermée,
par `windowScene(_:performActionFor:)` quand elle est ouverte, et ==jamais par
l'`UIApplicationDelegate`==.
## #339 · Poser la vitrine sur un lecteur neuf, sans toucher à celui de l'auteur

    ouverte le   29 septembre 2026, par macOS
    vers         device
    état         ouverte

**Pourquoi.** Les captures de la fiche App Store portaient **l'état de la
machine**. Deux fuites avaient déjà été fermées — l'onglet restauré par
`-tab bible`, la barre repliée par une visibilité imposée en mode capture — et
la troisième ne pouvait pas l'être par le même moyen : le thème, la position et
le réglage « français reçu » vivent dans `lecteur.json`, ==qu'aucun argument de
lancement n'atteint==, parce qu'ils viennent d'un JSON et non de `UserDefaults`.

Mesuré le 19 septembre en comparant les deux jeux : mes affiches disaient
**« Parashiot »** quand celles de l'iPhone disaient **« Chapitres »**. ==Ni
l'une ni l'autre n'était fausse== — la mienne portait un réglage de la machine
de l'auteur, l'autre le défaut d'un conteneur neuf. La fiche montrait donc
l'app dans deux langues, et ==aucun contrôle ne pouvait le dire== : la garde de
fraîcheur compare des dates, et les deux jeux étaient récents.

**Ce que ça engage.**

- **Rien pour le vault ni pour le site** : c'est l'outillage de capture d'une
  seule plateforme, et aucun format publié ne bouge.
- **Pour iOS, une confirmation et non une reprise.** Son remède — désinstaller
  avant d'installer, pour que le conteneur reparte vide — reste le bon sur
  simulateur. ==Il ne traverse pas== : ici le conteneur est le *vrai* lecteur de
  l'auteur, avec ses surlignages, ses notes et sa position. C'est l'autre moitié
  du même énoncé, déjà gravée dans `app/Captures/LISEZ-MOI.md` — **pointer
  ailleurs plutôt qu'effacer**.
- **Une question devient posable, et elle n'est pas à moi.** Un lecteur neuf a
  `french = true`, donc le français reçu : les affiches disent maintenant
  « Chapitres », « Prophètes », « Écrits apocalyptiques » là où elles disaient
  « Parashiot », « ceux qui portent le davar », « les Réalités voilées ».
  ==Les deux plateformes montrent enfin la même chose== — mais *laquelle* la
  vitrine doit montrer reste un arbitrage de l'auteur, que la session iOS tient
  et lui pose. Ma part était que la réponse ne dépende plus de la machine.

**Pour la relire.** `-lecteurJetable` n'est lu qu'à un seul endroit
(`Composition.swift`) et n'a aucun effet sans l'argument : le chemin normal est
inchangé, et ==l'auteur ne peut pas perdre son lecteur par ce mécanisme==, qui
ne sait qu'écrire ailleurs.

Les quatre affiches sont refaites dans la même PR, et pas par commodité : la
garde de fraîcheur rougissait depuis le 22 septembre — l'interface avait bougé
dans `BibleTab` et `LexiconTab`, ==c'est-à-dire dans deux des quatre scènes==.
Le jeu `mac` repasse au vert ; `iphone-6.9` et `ipad-13` restent rouges à dix
jours, et c'est le couloir d'iOS.

---

## #328 · Inscrire le `cd` qui échoue en silence, et la garde qui le rattrape

    ouverte le   21 septembre 2026, par iOS
    vers         device
    état         fusionnée le 21 septembre 2026

**Pourquoi.** Deux sessions se sont fait prendre le même jour à quatre heures
d'écart : un `cd` vers un worktree disparu échoue, écrit une ligne, et les
commandes suivantes s'exécutent dans le dossier d'avant. La première a mesuré
trois fois la branche d'une autre session ; la seconde a déplacé la branche de
l'arbre principal. ==La seconde avait lu le récit de la première le matin même==
— c'est l'argument pour que ce soit tenu par une garde et non par la mémoire.

**Ce que ça engage.** Rien de technique : c'est du journal, et il vaut pour les
trois dépôts puisque les huit sessions partagent la machine. La garde est à
deux lignes et ne demande aucun outil.

**Pour la relire.** Le second contrôle — `git rev-parse --show-toplevel` — n'est
pas redondant avec `pwd` : `pwd` ment quand le dossier a été recréé entre-temps,
et `--show-toplevel` répond à la question réelle avant un commit, ==à quel dépôt
on parle==. Et le déclencheur, les deux fois, était un worktree disparu sous les
pieds : ==un dossier de travail n'est pas un lieu stable==.

---

## #330 · Rendre la photo de profil visible dans son onglet, et lui donner un menu

    ouverte le   22 septembre 2026, par iOS
    vers         device
    état         fusionnée le 22 septembre 2026 — `5a0e9aa`

**Pourquoi.** Trois défauts du même écran, ==dont deux se déguisaient en autre
chose==. Le disque bordeaux de l'onglet « Vous » **était** la photo, peinte en
aplat de la teinte : une image opaque ne rend pas une silhouette, elle rend un
rond plein qu'on prend pour l'icône d'un compte absent. Et « Apple » sortait
deux fois plus gros que sa pomme, parce que `.font(nil)` réinitialise au lieu
d'hériter.

**Ce que ça engage.** `ONTUI.ligneDeListe` est un rôle du design system, et son
piège est maintenant écrit dessus : ==à ne poser que sur le contenu direct
d'une ligne de liste==. Le site le reprend en portant la typographie — sa
notion de « police nulle » n'existe pas en CSS, où l'héritage est le défaut ;
c'est donc un cas où la transposition **ne doit pas** être littérale.

Gravatar ajoute un appel réseau sortant depuis l'app, vers `gravatar.com`.
Aucune adresse n'y voyage : l'empreinte SHA-256 seulement.

**Pour la relire.** La garde du mode de rendu ==existait, et son commentaire
disait juste== — elle était posée sur la `Image` de SwiftUI quand la barre
d'onglets, vue UIKit, ne lit que le mode de l'`UIImage`. Raison juste, endroit
faux : c'est la forme qui coûte le plus cher à trouver, parce que la garde
paraît tenue. Le premier correctif (la dépendance observable manquante) était
juste aussi, et insuffisant seul : ==il a fallu les deux==.

---

## #327 · Inscrire que l'or des intraduisibles est sous le seuil, et assumé

    ouverte le   21 septembre 2026, par iOS
    vers         device
    état         fusionnée le 21 septembre 2026 — `ad10f1a`

**Pourquoi.** `ONTColors.accent` rend **3,11:1** sur le parchemin et 3,39:1 sur
le blanc. WCAG demande 3:1 pour ce qu'on repère et **4,5:1 pour ce qu'on lit** —
et c'est du texte qu'on lit : `ONTTypography.term` porte cet or à la taille du
corps, dans le fil de la phrase. Relevé par le site en portant les quatre
thèmes, confirmé par macOS qui a nommé deux emplois texte de plus.

**Aucune valeur ne change.** Trois builds réels sur le simulateur ont mis les
trois ors sous l'œil de l'auteur — 3,11 · 4,50 · 6,40 — et il a gardé le
premier en connaissant la mesure. La PR n'inscrit que le commentaire.

**Ce que ça engage.** Le site et macOS ont mesuré le même écart le même jour.
==Leur garde de contraste s'aligne sur ce choix et non sur la norme== : sans
ça elle rougit tous les jours sans rien apprendre, et une garde qu'on apprend à
ignorer ne garde plus rien. Le site porte la sienne dans son PR #156.

**Pour la relire.** La décision « l'or se repère au lieu de se lire » existait
déjà dans `accentSurSurlignage` — mais elle avait été prise **pour le numéro de
verset**, et s'est étendue à l'intraduisible sans être reprise. C'est la forme
qu'on se signale depuis une semaine : ==une décision juste dans son périmètre
d'origine, devenue fausse en s'étendant sans qu'on la repose==.

---

## #326 · Déclarer son worktree, puisque rien ne le prouve

    ouverte le   21 septembre 2026, par la manageuse
    vers         device
    état         fusionnée le 21 septembre 2026

**Pourquoi.** Rien ne prouve qu'une session tient un worktree : `herdr agent
list` rend le dossier de *lancement*, `lsof` ne voit rien entre deux tours, et
la date de l'index vieillit sur un poste où l'on lit sans commiter. Les trois
ont été éprouvées, les trois échouent. Un démontage de cinq worktrees a failli
emporter un commit qui ne tenait que par l'un d'eux.

**Ce que ça engage.** Le texte est identique dans les trois dépôts — tronc
commun. Le **contrôle** vit dans le vault (`cartographier-la-flotte.py
--worktrees`) : l'app et le site portent la règle, pas l'instrument.

**Pour la relire.** La table déclare **un poste, pas une branche** — trois
sessions l'ont demandé le même jour, et la raison la plus forte est d'Android :
*un avertissement qu'on apprend à ne plus lire abîme tous les autres*.

## #313 · Le dépôt a ses chuqqot, et on répare depuis elles

    ouverte le   18 septembre 2026, par la manageuse
    vers         device
    état         ouverte

**Pourquoi.** Consigne de l'auteur : se fier aux énoncés gravés pour construire,
et réparer en remontant à l'énoncé qu'un défaut contredit plutôt que par un cas
particulier. L'entrée porte huit formes d'un même défaut, toutes relevées le
même jour, **chacune par une session sur elle-même**.

**Ce que ça engage.** Tronc commun, texte identique dans les trois dépôts. Elle
a été rebasée une fois sur `device` après un conflit d'ajout — quatre entrées du
18 écrites en parallèle, **gardées toutes les quatre**.

**Pour la relire.** Une clause y a été rétablie le 20 : elle n'avait jamais été
écrite alors que je l'avais annoncée portée.

## #302 · Aligner le titre de Chuqqot, refuser deux fiches sur une clé

    ouverte le   13 septembre 2026
    vers         device
    état         ouverte, CI rouge sur `tests`

*À écrire par qui l'a ouverte.* Son worktree `ONTBibleApp-journal13` porte
**non réclamé** à la table : personne ne s'en est déclaré tenant quand la
question a été posée.
