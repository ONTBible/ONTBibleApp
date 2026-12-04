# Les actifs créatifs de la fiche App Store

Apple a ouvert ces deux emplacements le **5 octobre 2026** : un **en-tête** en
haut de la page produit, et une **image de résultat de recherche**. Ils ne sont
pas obligatoires — sans eux, Apple emploie les captures d'écran.

    universelle-5244x2950.png   16:9   sert les DEUX emplacements
    en-tete-3840x1646.png       21:9   taille EXACTE, pas un minimum
    recherche-3840x2560.png     3:2    dans 1920×1280 – 3840×2560

**Aucune transparence acceptée.** Les trois sont en RGB, sans canal alpha.

## Ce que l'image dit

    עוֹלָם
    olam
    ni le monde, ni l'éternité — ce qui échappe à un regard

Le mot et sa glose viennent du vault : `lexique/ʿolam.md` et la chuqqah
« L'ʿolam est un regard, non un lieu ». Rien n'a été inventé pour la vitrine.

> **`olam` s'écrit sans demi-anneau.** Le mot commence par un ayin, que la
> graphie ONT ne note pas en position initiale (§2.9). Le fichier du lexique
> s'appelle `ʿolam.md`, mais son titre est « olam ».

## Deux pièges que la fabrication a révélés

**La restitution doit être celle de l'ONT, pas une autre.** La première version
portait `bereshit` avec « dans un commencement ». C'est la lecture **absolue**,
et la fiche dit que *« l'ONT rend la seconde »* — la construite, « quand
ʾElohim commença à orchestrer ». La vitrine aurait affiché une lecture que la
traduction décline.

**La zone sûre se calcule.** Apple recadre l'universelle 16:9 en 21:9 pour
l'en-tête : sur 2950 px de haut, il n'en reste que 2247, soit 351 px perdus en
haut et en bas. « LA BIBLE ONT » se posait à 2729 — hors cadre. `composer.py`
prend désormais l'intersection des recadrages.

## Les refaire

    python3 composer.py

Les couleurs sont relevées dans `app/Resources/Media.xcassets` — `NuitDeLOuverture`
#0B0406 et `AccentColor` #CDBD83. Les polices sont le Frank Ruhl Libre du vault
et la Literata du widget. **Changer le mot ou la glose** se fait par les
paramètres `mot`, `tra`, `glo` de `composer()`.
