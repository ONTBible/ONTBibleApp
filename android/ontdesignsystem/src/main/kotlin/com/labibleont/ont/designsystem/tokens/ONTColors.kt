package com.labibleont.ont.designsystem.tokens

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import com.labibleont.ont.kit.reader.HighlightColor
import com.labibleont.ont.kit.reader.ReadingTheme

/**
 * La palette.
 *
 * Relevée sur le combination mark de La Bible ONT — le bordeaux et l'or
 * viennent du logo, pas d'un choix arbitraire. Le parchemin les accompagne
 * parce qu'une liseuse ne se lit pas sur du blanc pur.
 *
 * **Ne jamais écrire une couleur en dur ailleurs.** Une teinte qui n'est pas
 * ici est une teinte qu'on ne pourra pas décliner en thème sombre.
 *
 * ## Les valeurs sont les mêmes qu'en Swift, à l'entier près
 *
 * Le Swift écrit ses couleurs en composantes flottantes, mais sa
 * documentation donne partout l'hexadécimal — et c'est l'hexadécimal qui est
 * la source : il vient du logo, ou de `main.css` du site. On l'écrit donc
 * directement ici, plutôt que de recopier des flottants dont on ne verrait pas
 * qu'ils ont dérivé.
 *
 * Le site et les deux liseuses n'emploient pas des palettes qui se
 * **ressemblent** : c'est la même palette, employée trois fois.
 *
 * ## Material You est écarté, délibérément
 *
 * La couleur dynamique d'Android repeindrait l'app aux teintes du fond d'écran
 * du lecteur. C'est la meilleure idée de Material 3, et la seule qu'on refuse :
 * ces couleurs-ci sont la marque, et un lecteur qui ouvre l'ONT doit y trouver
 * l'ONT. Tout le reste de Material — gestes, feuilles du bas, retour prédictif
 * — est pris tel quel.
 */
public object ONTColors {

    // ─────────────────────────────────────────────────────────────────────
    // La marque
    // ─────────────────────────────────────────────────────────────────────

    /**
     * Le bordeaux du logo — fond des cartes, accent, titres de section.
     *
     * Relevé au pixel sur `La Bible ONT - Combination Mark.png` : **#421B26**.
     */
    public val burgundy: Color = Color(0xFF421B26)

    /** L'or du logo — texte sur bordeaux, filets, numéros de verset. **#CDBE83**. */
    public val gold: Color = Color(0xFFCDBE83)

    /**
     * L'or assombri — les intraduisibles sur fond clair, où l'or pur n'aurait
     * pas un contraste suffisant. **#A6874F**.
     */
    public val goldDeep: Color = Color(0xFFA6874F)

    /**
     * La terre brûlée des **Shemot** — les noms propres. **#603518** le jour.
     *
     * Choisie par Gloire parmi cinq candidats rendus dans les quatre thèmes, sur
     * un critère mesuré : l'écart CIE Lab contre les trois couches déjà
     * présentes, avec un plancher de 25. Elle donne **ΔE 34 de l'or profond, 33
     * du bordeaux, 29 de l'encre**.
     *
     * Le vieil or qu'il voulait d'abord était impossible — bronze à ΔE 11 de
     * l'or, brun doré à 17, cuivre à 20. Le lecteur n'aurait plus distingué un
     * concept d'un nom, ce qui est précisément la distinction que cette couche
     * existe pour porter.
     */
    public val burntEarth: Color = Color(0xFF603518)

    /**
     * La même, éclaircie pour un fond sombre — **#BA8C6C**.
     *
     * `#A3704D` d'abord, choisi sur l'écart entre marquages : ΔE 34 de l'or, 33
     * du bordeaux, 29 de l'encre. Cette mesure répond à « distingue-t-on un nom
     * d'un concept ? » — et **pas** à « lit-on le nom ? ». Le contraste contre le
     * fond n'avait été mesuré par personne.
     *
     * ```
     * #A3704D   4,33:1 sur la page nue — sous AA
     * #BA8C6C   6,17:1 — à hauteur du bordeaux
     * ```
     *
     * Le troisième palier vient du commentaire du bordeaux, qui note « 6,1:1 —
     * au-delà du seuil AA ». Ce projet tient un standard plus haut qu'AA, écrit
     * nulle part ; le Shem s'y range plutôt que de rester seul en bas.
     *
     * La teinte est intacte — seule la clarté monte, et seulement de nuit.
     */
    public val burntEarthLight: Color = Color(0xFFBA8C6C)

    /** Sienne brûlée — un **renvoi** entre chuqqot, de jour. Teinte 21°. */
    public val renvoiJour: Color = Color(0xFF953D0E)

    /** Bronze — le même renvoi, de nuit. Teinte 31°. */
    public val renvoiNuit: Color = Color(0xFFD08C43)

    // ─────────────────────────────────────────────────────────────────────
    // La nuit du site
    // ─────────────────────────────────────────────────────────────────────

    /**
     * Le fond de `ontbible.com` — **#18090D**, son `--color-nuit`.
     *
     * Ce n'est pas un noir : c'est un aubergine si sombre qu'on le prend pour
     * du noir jusqu'à ce que l'or se pose dessus.
     */
    public val nuit: Color = Color(0xFF18090D)

    /** `--color-surface` du site — **#261016**. */
    internal val nuitSurface: Color = Color(0xFF261016)

    /** `--color-encre` du site — **#CFC5B9**, 11,4:1 sur la nuit. */
    public val nuitEncre: Color = Color(0xFFCFC5B9)

    // ─────────────────────────────────────────────────────────────────────
    // Les rôles fonctionnels — succès, danger, avertissement
    // ─────────────────────────────────────────────────────────────────────
    //
    // ## Portés d'iOS au bit près, et pourquoi en flottants
    //
    // Les six valeurs viennent de `ONTGamme.swift` (`cedre`, `braise`, `ambre`),
    // recopiées en composantes **flottantes** et non converties en hexadécimal :
    // une conversion arrondit, et deux plateformes qui prétendent la même teinte
    // à un cran près ne la portent plus. Ajoutés le 10 décembre 2026, avec le
    // registre des droits, qui en est le premier écran à s'en servir.
    //
    // ## Le cran change avec la peau, jamais la teinte
    //
    // Un cran sombre (600–700) sur les fonds clairs, un cran clair (300) sur les
    // nuits. iOS a vérifié deux fonds — parchemin et nuit ; Android en a
    // **quatre**, et `ContrastesTest` les éprouve tous, page nue et carte. Le
    // plus bas mesuré : l'avertissement sur parchemin nu, **4,64:1**.

    /**
     * Le succès — validé, synchronisé, vérifié.
     *
     * Le cèdre de la gamme, une sauge boisée. **700 sur clair et non 600** :
     * côté iOS, le cèdre 600 rendait 4,4:1 sur parchemin, juste sous le seuil.
     */
    public fun succes(theme: ReadingTheme): Color =
        if (theme.isDark) Color(0.6611f, 0.7988f, 0.6759f) // cedre300
        else Color(0.2424f, 0.3922f, 0.2643f) // cedre700

    /**
     * Le danger — supprimer, échouer, accuser.
     *
     * La braise : une terre cuite qui penche bordeaux, pas un rouge d'alerte
     * industriel. La maison garde sa voix jusque dans ses refus.
     */
    public fun danger(theme: ReadingTheme): Color =
        if (theme.isDark) Color(0.9944f, 0.6531f, 0.6126f) // braise300
        else Color(0.7103f, 0.279f, 0.2482f) // braise600

    /**
     * L'avertissement — en attente, à vérifier, non vérifié.
     *
     * L'ambre, entre l'or et la braise. C'est le rôle d'un « on ne sait pas » :
     * ni un succès, ni une accusation.
     */
    public fun avertissement(theme: ReadingTheme): Color =
        if (theme.isDark) Color(0.8995f, 0.7228f, 0.4761f) // ambre300
        else Color(0.5784f, 0.3998f, 0.0989f) // ambre600

    // ─────────────────────────────────────────────────────────────────────
    // Surfaces de lecture
    // ─────────────────────────────────────────────────────────────────────

    /**
     * **Le voile des écrans d'onglet** : un noir de 45 % posé sur le fond du
     * thème (fond et grain), en thème sombre seulement — rien sur le parchemin
     * ni sur le clair.
     *
     * Décision de Gloire du 11 décembre 2026 (iOS 9e5a350), pour le contraste :
     * « ça me réussit de ouf ». Sur la nuit, (24, 9, 13) devient ≈ (13, 5, 7).
     * **Jamais sur la page de lecture**, qui garde le fond du thème : les cartes
     * de Récents en sont des miniatures, plus claires que le fond.
     */
    public fun screenVeil(theme: ReadingTheme): Color? =
        if (theme.isDark) Color.Black.copy(alpha = 0.45f) else null

    /** Le fond d'un écran d'onglet ou d'une feuille : le fond du thème, voilé s'il est sombre. */
    public fun screenBackground(theme: ReadingTheme): Color =
        screenVeil(theme)?.compositeOver(background(theme)) ?: background(theme)

    public fun background(theme: ReadingTheme): Color = when (theme) {
        ReadingTheme.PARCHMENT -> Color(0xFFFAF5EB)
        ReadingTheme.LIGHT -> Color(0xFFFFFFFF)
        ReadingTheme.DARK -> Color(0xFF171417)
        ReadingTheme.MYSTIQUE -> nuit
    }

    public fun ink(theme: ReadingTheme): Color = when (theme) {
        ReadingTheme.PARCHMENT -> Color(0xFF29211C)
        ReadingTheme.LIGHT -> Color(0xFF1A1A1A)
        ReadingTheme.DARK -> Color(0xFFE0DBD4)
        ReadingTheme.MYSTIQUE -> nuitEncre
    }

    /**
     * La couleur de l'**accentuation** — le troisième niveau de marquage.
     *
     * Le bordeaux du logo, éclairci. **Même teinte exactement — 343°** : la
     * parenté avec le fond des cartes et avec la marque doit se lire. Seules
     * la clarté et la saturation montent, parce que le bordeaux d'origine est
     * une *encre* et se confond avec celle du texte.
     *
     * Écart perceptuel à l'encre du parchemin, en CIE Lab :
     *
     *     #421B26  ΔE 18   l'origine — l'œil hésite, seul le gras marque
     *     #862742  ΔE 39   ici
     *     or       ΔE 44   les intraduisibles, pour comparaison
     *
     * En dessous de ΔE 25, une couleur ne se distingue plus de façon fiable
     * dans un texte courant.
     *
     * Sur fond sombre, le même bordeaux disparaît dans le noir. On remonte la
     * clarté à teinte constante jusqu'à 6,1:1 sur le fond. La webapp est
     * arrivée à la même teinte de son côté sous le nom `--color-important`,
     * **#D87994**, au millième près : deux fonds sombres bordeaux appellent le
     * même rose pour s'en détacher.
     */
    public fun accentuation(theme: ReadingTheme): Color = when (theme) {
        ReadingTheme.PARCHMENT, ReadingTheme.LIGHT -> Color(0xFF862742)
        ReadingTheme.DARK, ReadingTheme.MYSTIQUE -> Color(0xFFD87994)
    }

    /** L'or lisible sur le fond du thème — sur parchemin l'or pur passe mal. */
    public fun accent(theme: ReadingTheme): Color =
        if (theme.isDark) gold else goldDeep

    /** La couleur d'un **Shem**, selon la peau. */
    public fun shem(theme: ReadingTheme): Color =
        if (theme.isDark) burntEarthLight else burntEarth

    /**
     * La couleur d'un **renvoi** entre chuqqot.
     *
     * **La teinte ne traverse pas les fonds**, et c'est le seul rôle dans ce
     * cas. Sur fond clair il faut être sombre pour tenir le contraste, et c'est
     * là que vit la terre brûlée des Shemot : deux bruns chauds ne peuvent pas
     * occuper la même case de clarté. Sur fond sombre il faut être clair, l'or
     * y est, mais un bronze plus saturé s'en écarte assez.
     *
     * Mesuré côté vault : de nuit, 226 valeurs tiennent les quatre écarts ; de
     * jour, **aucune**. `#953D0E` est la teinte la plus proche du bronze qui
     * passe sans rien abaisser — dix degrés d'écart.
     *
     * Contrastes relevés côté iOS : 6,54 / 7,11 / 6,53 / 6,94. **L'écart aux
     * Shemot vaut 25 de nuit, exactement au plancher** : si l'une des deux
     * couches bouge, c'est celle-là qui cassera en premier.
     */
    public fun renvoi(theme: ReadingTheme): Color =
        if (theme.isDark) renvoiNuit else renvoiJour

    /**
     * L'encre d'un **titre** — plus vive que celle du corps.
     *
     * Le site distingue `encre` de `encre-vive` ; sans ce rôle, les titres
     * d'unité retombent sur l'encre du corps. Sur la nuit, c'est 11,4:1 au
     * lieu de 15,3:1 — un titre qui ne domine plus rien.
     */
    public fun inkStrong(theme: ReadingTheme): Color = when (theme) {
        // `--color-encre-vive` du site — **#EDE3D6**.
        ReadingTheme.MYSTIQUE -> Color(0xFFEDE3D6)
        else -> ink(theme)
    }

    /**
     * L'encre du **niveau 2** — la glose, la translittération, l'appareil.
     *
     * ## Deux régimes, et pourquoi il en faut deux
     *
     * Les quatre valeurs ont longtemps visé un seul chiffre, 6,5:1, au motif
     * que le niveau 2 doit s'effacer autant partout. Le raisonnement était
     * faux, et ça se voyait à l'usage avant de se calculer : en parchemin on ne
     * distinguait pas où finissait la traduction et où commençait le
     * commentaire ; en mystique, si.
     *
     *     parchemin   corps 15,4:1   glose 6,6:1   écart de clarté ΔL* 23,6
     *     mystique    corps 12,0:1   glose 6,9:1   écart de clarté ΔL* 18,2
     *
     * Le parchemin séparait **davantage** sur le papier et se lisait moins
     * bien. La cause est physique : la **halation**. Sur fond sombre, un texte
     * clair rayonne — le corps éclaire, et la glose recule d'elle-même. Sur
     * fond clair, les deux sont de l'encre posée ; seule la grisaille les
     * distingue, et il en faut beaucoup plus.
     *
     *     fonds clairs    ≈ 4,6:1   l'écart doit être franc
     *     fonds sombres   ≈ 6,5:1   la halation fait le reste
     *
     * ## Ce qu'on ne fait pas
     *
     * Descendre sous **4,5:1** : la glose est un niveau de lecture, pas une
     * décoration — on lit des pages qui n'en sont faites que d'elle.
     *
     * Virer au gris. `main.css` du site l'écrit : « Jamais de blanc pur, et
     * jamais un gris ». L'encre douce du parchemin garde donc exactement la
     * chaleur de son corps, R−B = +13 dans les deux.
     */
    public fun inkSoft(theme: ReadingTheme): Color = when (theme) {
        // `--color-encre-douce` du site — **#9D948B**, 6,50:1.
        ReadingTheme.MYSTIQUE -> Color(0xFF9D948B)
        // **#756E68** — 4,62:1 sur le parchemin, ΔL* 33,4.
        ReadingTheme.PARCHMENT -> Color(0xFF756E68)
        // **#757575** — 4,61:1 sur le blanc, ΔL* 40,0.
        ReadingTheme.LIGHT -> Color(0xFF757575)
        // Inchangé : sur fond sombre, la halation sépare déjà. ΔL* 24,1.
        ReadingTheme.DARK -> ink(theme).copy(alpha = 0.67f)
    }

    /**
     * La couleur de marque **employée comme encre**.
     *
     * Le bordeaux sur les fonds clairs, l'**or** sur les fonds sombres.
     *
     *     fond          burgundy   ce rôle
     *     parchemin      13,6:1     13,6:1
     *     clair          14,8:1     14,8:1
     *     sombre          1,2:1      9,8:1
     *     mystique        1,3:1     10,4:1
     *
     * 1,2:1, c'est du bordeaux sur du bordeaux. Côté iOS, quinze vues
     * employaient la marque brute comme encre : les lemmes du lexique, les
     * intitulés de section et l'onglet actif étaient **invisibles** sur les
     * deux thèmes sombres, et le sont restés parce qu'un contraste ne se
     * remarque pas en relecture — la ligne fautive dit simplement le nom de la
     * marque.
     *
     * **Ne jamais employer [burgundy] comme couleur de texte.** La marque brute
     * ne va que sur un fond qu'on choisit.
     */
    public fun brandInk(theme: ReadingTheme): Color =
        if (theme.isDark) gold else burgundy

    /**
     * Ce qui se pose **sur** un aplat de marque — texte et symboles.
     *
     * La couleur du fond de la page, retournée contre elle-même : encre claire
     * sur bordeaux, nuit sur or. C'est la règle du site, dont le bouton
     * principal est `bg-or text-nuit`.
     */
    public fun onBrand(theme: ReadingTheme): Color = background(theme)

    /**
     * Une surface posée sur le fond : ligne de liste, carte, feuille.
     *
     * Sur parchemin, un blanc pur détonnerait — la surface est un parchemin
     * plus clair, pas une autre matière. C'est ce qui donne à l'app une seule
     * couleur de peau au lieu de quatre écrans qui ne se ressemblent pas.
     */
    public fun surface(theme: ReadingTheme): Color = when (theme) {
        ReadingTheme.PARCHMENT -> Color(0xFFFFFCF6)
        ReadingTheme.LIGHT -> Color(0xFFFFFFFF)
        ReadingTheme.DARK -> Color(0xFF252225)
        ReadingTheme.MYSTIQUE -> nuitSurface
    }

    /**
     * Le filet de séparation entre deux lignes.
     *
     * En mystique, un filet d'**or** et non d'encre — c'est `--color-filet` du
     * site, soit l'or à 18 %. Sur une nuit aubergine, un filet d'encre grise
     * fait sale ; l'or reste dans la famille du fond.
     */
    public fun separator(theme: ReadingTheme): Color = when (theme) {
        ReadingTheme.MYSTIQUE -> gold.copy(alpha = 0.18f)
        ReadingTheme.DARK -> ink(theme).copy(alpha = 0.16f)
        ReadingTheme.PARCHMENT, ReadingTheme.LIGHT -> ink(theme).copy(alpha = 0.10f)
    }

    // ─────────────────────────────────────────────────────────────────────
    // Surlignage
    // ─────────────────────────────────────────────────────────────────────

    /**
     * La teinte réelle d'une couleur de surlignage.
     *
     * Le domaine ne connaît que le nom ([HighlightColor.GOLD]) ; la valeur est
     * ici, ce qui permet de retoucher la palette sans migrer les surlignages
     * déjà enregistrés.
     *
     * Cinq teintes tirées vers le pastel plutôt que le fluo d'écolier : un
     * surlignage se pose sur un texte qu'on lit longtemps, il ne doit ni crier
     * ni rendre le texte illisible.
     */
    /**
     * La couleur d'un surlignage, **selon la peau**.
     *
     * ## Le seul jeton qui ignorait le thème
     *
     * Cinq pastels choisis pour du parchemin étaient posés tels quels sur la
     * nuit aubergine. Mesuré sous le voile de 0,38, en thème Mystique :
     *
     * ```
     * encre        5,87:1   ✓
     * or du terme  5,37:1   ✓
     * Shem         2,37:1   ✗
     * ```
     *
     * Le Shem n'était pas le coupable — il était **le plus exposé**. Le défaut
     * était le jeton lui-même, et personne ne le mesurait : un surlignage est ce
     * que le lecteur pose de sa main, sur le passage qui lui importe le plus.
     *
     * Avec la palette de nuit, le pire cas passe à 8,40 pour l'encre et 7,68
     * pour le terme. Le relevé et les valeurs viennent d'iOS, qui a trouvé le
     * défaut en portant la couche des Shemot.
     *
     * ## Pourquoi pas simplement baisser l'opacité
     *
     * Mesuré et rejeté là-bas : il faudrait descendre à 0,12 sur la nuit, où le
     * surlignage n'est alors plus visible qu'à 1,25:1. **On effacerait la marque
     * du lecteur pour lire son texte.**
     */
    public fun highlight(color: HighlightColor, theme: ReadingTheme): Color =
        if (theme.isDark) highlightDeNuit(color) else highlightDeJour(color)

    private fun highlightDeNuit(color: HighlightColor): Color = when (color) {
        HighlightColor.GOLD -> Color(0xFF695211)
        HighlightColor.OLIVE -> Color(0xFF4D582A)
        HighlightColor.SKY -> Color(0xFF295B78)
        HighlightColor.ROSE -> Color(0xFFAB2B2B)
        HighlightColor.VIOLET -> Color(0xFF6A4297)
    }

    private fun highlightDeJour(color: HighlightColor): Color = when (color) {
        HighlightColor.GOLD -> Color(0xFFE8C973)
        HighlightColor.OLIVE -> Color(0xFFB8C787)
        HighlightColor.SKY -> Color(0xFF9EC7DE)
        HighlightColor.ROSE -> Color(0xFFEBADAD)
        HighlightColor.VIOLET -> Color(0xFFC7B3DE)
    }

    /**
     * L'opacité d'un surlignage — assez pour se voir, assez peu pour que le
     * texte reste au premier plan.
     */
    public const val HIGHLIGHT_OPACITY: Float = 0.38f

    /**
     * L'opacité de ce qui n'est **pas** sélectionné.
     *
     * Le procédé vient de Bible Strong : on ne marque pas le verset désigné, on
     * efface le reste. Il tient à une condition — que les deux modes de lecture
     * effacent pareil. En blocs, c'est la vue du verset qui s'estompe ; en
     * prose continue, il n'y a plus de vue par verset et c'est le moteur de
     * rendu qui doit le faire, fragment par fragment. Deux chemins, une seule
     * valeur : écrite deux fois, elle aurait dérivé au premier réglage.
     */
    public const val DIMMED_OPACITY: Float = 0.32f
}
