import ONTDesignSystem
import ONTKit
import SwiftUI
import Testing
import UIKit

/// Les contrastes de la palette, mesurés.
///
/// ## Pourquoi ces tests existent
///
/// Une couleur illisible ne se voit pas dans une relecture de code. La ligne
/// fautive dit `ONTColors.burgundy` — le nom de la marque, sur une vue qui
/// affiche un titre. Rien n'alerte. Il faut ouvrir l'app, choisir le bon thème,
/// aller sur le bon écran, et *regarder*.
///
/// C'est ce qui s'est passé : le bordeaux du logo servait d'encre à quinze
/// endroits, et rendait les lemmes du lexique, les intitulés de section et
/// l'onglet actif invisibles sur les deux thèmes sombres — **1,06:1** sur une
/// ligne de liste, soit du bordeaux sur du bordeaux. Le défaut est arrivé avec
/// le thème sombre et y est resté ; le thème mystique n'a fait que le montrer.
///
/// Ces tests parcourent **tous les thèmes × tous les rôles**. Un thème ajouté
/// demain est mesuré sans qu'on y pense, et un rôle qui passe sous le seuil
/// fait tomber la suite au lieu d'attendre qu'on tombe dessus.
struct ThemeContrastTests {
    /// Le rapport de contraste WCAG entre deux couleurs.
    ///
    /// Les couleurs de rôle peuvent être translucides — `inkSoft` l'est sur
    /// trois thèmes sur quatre. Une opacité ne se mesure pas dans l'absolu :
    /// on l'aplatit d'abord sur le fond, sans quoi le calcul porte sur une
    /// couleur que personne ne voit.
    private func contraste(_ avant: Color, sur fond: Color) -> Double {
        let f = composantes(fond)
        let a = composantes(avant)
        let aplati = (
            r: a.r * a.alpha + f.r * (1 - a.alpha),
            g: a.g * a.alpha + f.g * (1 - a.alpha),
            b: a.b * a.alpha + f.b * (1 - a.alpha)
        )
        let l1 = luminance(aplati)
        let l2 = luminance((r: f.r, g: f.g, b: f.b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// L'écart perceptuel entre deux couleurs, en CIE Lab — ΔE 76.
    ///
    /// **Le contraste ne suffit pas ici.** Deux bruns chauds peuvent tenir le
    /// même rapport au fond et rester indiscernables l'un de l'autre : le
    /// contraste mesure la distance à l'arrière-plan, pas la distance entre
    /// deux marquages. C'est ΔE qui répond à « le lecteur les distingue-t-il
    /// dans le même paragraphe ».
    ///
    /// Formule de 1976 et non CIEDE2000 : le projet a fixé son plancher de 25
    /// sur cette échelle-là, et changer de règle en gardant le nombre le
    /// rendrait faux sans que rien ne le dise.
    private func ecartLab(_ a: Color, _ b: Color) -> Double {
        func lab(_ c: Color) -> (Double, Double, Double) {
            let p = composantes(c)
            func canal(_ v: Double) -> Double {
                v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            let (r, g, bl) = (canal(p.r), canal(p.g), canal(p.b))
            let x = (0.4124 * r + 0.3576 * g + 0.1805 * bl) / 0.95047
            let y = 0.2126 * r + 0.7152 * g + 0.0722 * bl
            let z = (0.0193 * r + 0.1192 * g + 0.9505 * bl) / 1.08883
            func f(_ t: Double) -> Double {
                t > 0.008856 ? pow(t, 1.0 / 3.0) : 7.787 * t + 16.0 / 116.0
            }
            let (fx, fy, fz) = (f(x), f(y), f(z))
            return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
        }
        let (l1, a1, b1) = lab(a)
        let (l2, a2, b2) = lab(b)
        return ((l1 - l2) * (l1 - l2) + (a1 - a2) * (a1 - a2) + (b1 - b2) * (b1 - b2))
            .squareRoot()
    }

    private func composantes(_ couleur: Color) -> (r: Double, g: Double, b: Double, alpha: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(couleur).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b), Double(a))
    }

    private func luminance(_ c: (r: Double, g: Double, b: Double)) -> Double {
        func canal(_ v: Double) -> Double {
            v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * canal(c.r) + 0.7152 * canal(c.g) + 0.0722 * canal(c.b)
    }

    // MARK: - Le corps du texte

    @Test("l'encre du corps est lisible sur son fond", arguments: ReadingTheme.allCases)
    func bodyInkOnBackground(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.ink(theme), sur: ONTColors.background(theme))
        // 7:1, le seuil AAA : c'est un texte qu'on lit des heures, pas une
        // étiquette qu'on parcourt.
        #expect(mesure >= 7, "\(theme.label) : encre du corps à \(arrondi(mesure)):1, seuil AAA 7:1")
    }

    @Test("le niveau 2 reste lisible", arguments: ReadingTheme.allCases)
    func softInkOnBackground(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.inkSoft(theme), sur: ONTColors.background(theme))
        #expect(mesure >= 4.5, "\(theme.label) : glose à \(arrondi(mesure)):1, seuil AA 4,5:1")
    }

    /// Le niveau 2 doit **reculer** derrière le corps, et pas seulement rester
    /// lisible.
    ///
    /// ## Pourquoi un second test, et pourquoi deux seuils
    ///
    /// Le plancher ci-dessus n'empêche rien : on peut le tenir tout en calant
    /// les quatre thèmes sur un même rapport, ce qui est précisément l'erreur
    /// qu'on a corrigée. Les quatre visaient 6,5:1, et en parchemin on ne
    /// distinguait plus la traduction de son commentaire.
    ///
    /// Un même rapport ne produit pas le même recul selon le fond. Sur fond
    /// sombre, un texte clair **rayonne** : le corps éclaire, la glose recule
    /// d'elle-même. Sur fond clair, les deux sont de l'encre posée, et il faut
    /// un écart de clarté bien plus grand pour obtenir le même effacement.
    ///
    /// D'où deux seuils, sur la clarté perçue (L* de la CIE) plutôt que sur le
    /// rapport de contraste — c'est L* qui dit ce que l'œil range devant et
    /// derrière.
    @Test("le niveau 2 recule derrière le corps", arguments: ReadingTheme.allCases)
    func softInkRecedesFromInk(_ theme: ReadingTheme) {
        let fond = ONTColors.background(theme)
        let ecart = abs(clarte(ONTColors.ink(theme), sur: fond)
            - clarte(ONTColors.inkSoft(theme), sur: fond))
        // Les fonds clairs n'ont pas la halation pour les aider.
        let seuil: Double = theme.isDark ? 18 : 30
        #expect(
            ecart >= seuil,
            "\(theme.label) : la glose ne recule que de ΔL* \(arrondi(ecart)), il en faut \(seuil)"
        )
    }

    /// La clarté perçue d'une couleur, une fois posée sur son fond.
    ///
    /// L* de la CIE, sur l'échelle 0–100 : c'est la grandeur qui suit l'œil,
    /// là où la luminance brute suit le photomètre. Deux couleurs de même
    /// luminance peuvent se ranger l'une devant l'autre ; deux couleurs de L*
    /// éloignés, non.
    private func clarte(_ couleur: Color, sur fond: Color) -> Double {
        let f = composantes(fond)
        let c = composantes(couleur)
        let y = luminance((
            r: c.r * c.alpha + f.r * (1 - c.alpha),
            g: c.g * c.alpha + f.g * (1 - c.alpha),
            b: c.b * c.alpha + f.b * (1 - c.alpha)
        ))
        return y > 0.008856 ? 116 * pow(y, 1.0 / 3) - 16 : 903.3 * y
    }

    // MARK: - Les couleurs de marque employées comme encre

    @Test("la marque employée comme encre se détache du fond", arguments: ReadingTheme.allCases)
    func brandInkOnBackground(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.brandInk(theme), sur: ONTColors.background(theme))
        // 3:1 : ce rôle porte des titres de section et des libellés d'interface,
        // pas du texte courant.
        #expect(mesure >= 3, "\(theme.label) : marque-encre à \(arrondi(mesure)):1, seuil 3:1")
    }

    /// Le cas qui manquait, et par lequel le défaut est entré.
    ///
    /// Une ligne de liste n'est pas le fond de la page : sur parchemin elle est
    /// plus claire, sur la nuit elle est plus **claire** aussi. Un rôle mesuré
    /// sur le seul fond de page peut donc passer et rester illisible là où il
    /// s'affiche vraiment — les lemmes du lexique sont sur une surface.
    @Test("la marque employée comme encre se détache d'une surface", arguments: ReadingTheme.allCases)
    func brandInkOnSurface(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.brandInk(theme), sur: ONTColors.surface(theme))
        #expect(mesure >= 3, "\(theme.label) : marque-encre sur surface à \(arrondi(mesure)):1")
    }

    @Test("l'accent doré se détache du fond", arguments: ReadingTheme.allCases)
    func accentOnBackground(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.accent(theme), sur: ONTColors.background(theme))
        #expect(mesure >= 3, "\(theme.label) : accent à \(arrondi(mesure)):1, seuil 3:1")
    }

    @Test("l'accent doré se détache d'une surface", arguments: ReadingTheme.allCases)
    func accentOnSurface(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.accent(theme), sur: ONTColors.surface(theme))
        #expect(mesure >= 3, "\(theme.label) : accent sur surface à \(arrondi(mesure)):1")
    }

    /// La terre brûlée des **Shemot**, arrivée avec la couche des noms propres.
    ///
    /// **Au seuil du texte courant, 4,5 — pas les 3:1 de l'or.** Un
    /// intraduisible est un mot qu'on repère et qu'on touche ; un Shem est un
    /// nom qu'on **lit dans la phrase**, au même titre que ce qui l'entoure.
    ///
    /// Trois valeurs se sont succédé, et chacune tombait sur une mesure que la
    /// précédente n'avait pas faite : `#A3704D` à 4,33 tenait ses écarts entre
    /// marquages mais pas le fond ; `#AA7550` à 4,66 tenait AA mais était le
    /// marquage le plus faible de l'écran.
    @Test("le Shem se détache du fond", arguments: ReadingTheme.allCases)
    func shemOnBackground(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.shem(theme), sur: ONTColors.background(theme))
        #expect(mesure >= 4.5, "\(theme.label) : Shem à \(arrondi(mesure)):1, seuil AA 4,5:1")
    }

    /// **Un renvoi tient les mêmes exigences qu'un Shem**, et un écart de plus.
    ///
    /// Les deux vivent dans le même paragraphe : un nom propre et un renvoi vers
    /// une autre chuqqah. S'ils se ressemblent, le lecteur croit toucher un
    /// porteur et arrive sur un énoncé.
    ///
    /// Les valeurs viennent du vault, qui a mesuré 226 candidats de nuit et
    /// **aucun** de jour — sur fond clair il faut être sombre pour tenir le
    /// contraste, et c'est là que vit la terre brûlée. Remesurées ici sur nos
    /// fonds, elles donnent 6,54 / 7,11 / 6,53 / 6,94.
    @Test("le renvoi se détache du fond", arguments: ReadingTheme.allCases)
    func renvoiOnBackground(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.renvoi(theme), sur: ONTColors.background(theme))
        #expect(mesure >= 6.5, "\(theme.label) : renvoi à \(arrondi(mesure)):1, plancher 6,5:1")
    }

    /// **Et surtout : il ne se confond pas avec un Shem.**
    ///
    /// C'est l'écart qui compte le plus, et le plus serré — 27 le jour, **25 la
    /// nuit, exactement au plancher**. Si l'une des deux couches bouge, c'est
    /// celle-là qui cassera en premier, et cette épreuve est ce qui le dira.
    ///
    /// Le seuil de 25 vient du §2.10 : en deçà, deux marquages chauds cessent
    /// de se distinguer dans un même paragraphe. Un bronze qui tombait à 21 a
    /// été mesuré puis **refusé** pour cette raison.
    @Test("un renvoi ne se confond pas avec un Shem", arguments: ReadingTheme.allCases)
    func renvoiDistinctDuShem(_ theme: ReadingTheme) {
        let ecart = ecartLab(ONTColors.renvoi(theme), ONTColors.shem(theme))
        #expect(
            ecart >= 25,
            "\(theme.label) : renvoi et Shem à ΔE \(arrondi(ecart)), plancher 25")
    }

    /// **Et il se range au niveau du bordeaux, pas au minimum d'AA.**
    ///
    /// `ONTColors.accentuation` écrit du rose qu'il a été remonté à 6,1:1,
    /// « au-delà du seuil AA » : le projet s'est donné un standard plus haut
    /// qu'AA, écrit nulle part et tenu partout. Un marquage neuf qui se
    /// contenterait de 4,5 serait le plus faible de l'écran — ce qui est
    /// exactement ce qui a failli arriver.
    @Test("le Shem tient le niveau du bordeaux", arguments: ReadingTheme.allCases)
    func shemAuNiveauDuBordeaux(_ theme: ReadingTheme) {
        let fond = ONTColors.background(theme)
        let shem = contraste(ONTColors.shem(theme), sur: fond)
        let bordeaux = contraste(ONTColors.accentuation(theme), sur: fond)
        // Cinq pour cent de tolérance : on veut le même ordre de grandeur,
        // pas une égalité que le moindre ajustement de teinte briserait.
        #expect(
            shem >= bordeaux * 0.95,
            "\(theme.label) : Shem à \(arrondi(shem)):1 quand le bordeaux tient \(arrondi(bordeaux)):1")
    }

    /// **Le cas qui manquait le plus, et par lequel un défaut a vécu.**
    ///
    /// Un verset surligné n'est plus sur le fond de la page : il est sur le
    /// fond **voilé** par la teinte du surlignage. Aucun test ne mesurait ça,
    /// et `highlight` était le seul jeton du système à ignorer le thème — cinq
    /// pastels choisis pour du parchemin, posés sur une nuit aubergine.
    ///
    /// Ce que ça donnait, voile à 0,38 sur fond sombre :
    ///
    ///     encre 5,5   or 4,1   bordeaux 2,6   Shem 1,9
    ///
    /// C'est la même forme que « la marque employée comme encre sur une
    /// surface » ci-dessus : **un rôle mesuré sur le seul fond de page passe et
    /// reste illisible là où il s'affiche vraiment.**
    @Test(
        "chaque marquage se détache d'un verset surligné",
        arguments: ReadingTheme.allCases, HighlightColor.allCases
    )
    func marquageSurUnSurlignage(_ theme: ReadingTheme, _ surlignage: HighlightColor) {
        let assise = voile(
            ONTColors.highlight(surlignage, theme),
            sur: ONTColors.background(theme),
            opacite: ONTColors.highlightOpacity
        )
        // L'or garde son seuil de 3:1 — il se repère, il ne se lit pas —, le
        // reste tient AA.
        for (nom, couleur, seuil) in [
            ("encre", ONTColors.ink(theme), 4.5),
            ("accentuation", ONTColors.accentuation(theme), 4.5),
            ("Shem", ONTColors.shem(theme), 4.5),
            // L'or que porte le numéro **sur un surlignage** — pas celui de
            // la page nue, qui ne s'affiche jamais ici.
            ("or du numéro", ONTColors.accentSurSurlignage(theme), 3.0),
        ] {
            let mesure = contraste(couleur, sur: assise)
            #expect(
                mesure >= seuil,
                "\(theme.label), surlignage \(surlignage.label) : \(nom) à \(arrondi(mesure)):1, seuil \(seuil)")
        }
    }

    /// Compose un voile sur un fond, comme le rendu le fait.
    private func voile(_ teinte: Color, sur fond: Color, opacite: Double) -> Color {
        func composantes(_ c: Color) -> [Double] {
            (UIColor(c).cgColor.components ?? [0, 0, 0]).map(Double.init)
        }
        let t = composantes(teinte)
        let f = composantes(fond)
        func canal(_ i: Int) -> Double {
            let tc = t.count > 2 ? t[i] : t[0]
            let fc = f.count > 2 ? f[i] : f[0]
            return fc * (1 - opacite) + tc * opacite
        }
        return Color(red: canal(0), green: canal(1), blue: canal(2))
    }

    @Test("l'accentuation se détache du fond", arguments: ReadingTheme.allCases)
    func accentuationOnBackground(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.accentuation(theme), sur: ONTColors.background(theme))
        // Du texte courant, dans une phrase : le seuil plein.
        #expect(mesure >= 4.5, "\(theme.label) : accentuation à \(arrondi(mesure)):1, seuil AA 4,5:1")
    }

    // MARK: - Ce qui se pose sur un aplat de marque

    /// Le cas des boutons de connexion.
    ///
    /// Un aplat de marque — capsule bordeaux, capsule dorée — porte du texte et
    /// des symboles. Rien ne garantissait qu'ils s'en détachent : l'icône des
    /// boutons « Continuer avec… » était peinte de la teinte d'accent du
    /// formulaire, c'est-à-dire de la couleur exacte de la capsule.
    @Test("ce qui se pose sur un aplat de marque s'en détache", arguments: ReadingTheme.allCases)
    func onBrandOverBrandInk(_ theme: ReadingTheme) {
        let mesure = contraste(ONTColors.onBrand(theme), sur: ONTColors.brandInk(theme))
        // 4,5:1 : ces capsules portent des libellés qu'on lit, pas des ornements.
        #expect(mesure >= 4.5, "\(theme.label) : texte sur aplat de marque à \(arrondi(mesure)):1")
    }

    /// L'or du logo porte du texte sur la carte du verset du jour et dans le
    /// widget, où le fond est le bordeaux de la marque quel que soit le thème.
    @Test("l'or se détache du bordeaux de la carte")
    func goldOverBurgundyCard() {
        let mesure = contraste(ONTColors.gold, sur: ONTColors.burgundy)
        #expect(mesure >= 4.5, "or sur bordeaux à \(arrondi(mesure)):1")
    }

    /// Le fond vivant de la carte ne fait que mélanger ces couleurs : si
    /// chacune garde l'or lisible, aucun mélange ne descend sous la plus
    /// claire. Une couleur plus vive ajoutée à la palette rougit ici.
    @Test("l'or se détache de chaque couleur du fond vivant")
    func goldOverLivingBackground() {
        for couleur in ONTLivingBackground.palette {
            let mesure = contraste(ONTColors.gold, sur: couleur)
            #expect(mesure >= 4.5, "or sur une couleur du fond vivant à \(arrondi(mesure)):1")
        }
    }

    // MARK: - La règle qui a été enfreinte

    /// Le bordeaux brut ne va **que** sur un fond qu'on choisit.
    ///
    /// Ce test ne mesure pas un rendu, il énonce la règle : `burgundy` est une
    /// couleur de fond de carte, avec de l'or dessus. Employée comme encre elle
    /// tombe à 1,2:1 sur les thèmes sombres. C'est `brandInk(_:)` qu'il faut.
    @Test("le bordeaux brut serait illisible comme encre sur les fonds sombres")
    func rawBurgundyWouldBeUnreadable() {
        for theme in ReadingTheme.allCases where theme.isDark {
            let mesure = contraste(ONTColors.burgundy, sur: ONTColors.background(theme))
            #expect(
                mesure < 3,
                """
                \(theme.label) : le bordeaux brut passe désormais à \(arrondi(mesure)):1 sur ce fond.
                Si c'est voulu, ce test n'a plus lieu d'être — mais tant qu'il tient,
                il rappelle pourquoi `brandInk(_:)` existe.
                """
            )
        }
    }

    private func arrondi(_ v: Double) -> String { String(format: "%.2f", v) }
}

// MARK: - Differentiate Without Color

/// Les cinq surlignages se distinguent **sans** qu'on perçoive leur teinte.
///
/// `highlight(_:_:)` dit lui-même que « la saturation est ce qui fait qu'on
/// reconnaît le bleu et le rose l'un de l'autre ». C'est exactement la
/// dépendance que la catégorie **Differentiate Without Color** d'Apple
/// demande de retirer.
///
///   Une information portée par la seule couleur n'est pas portée pour tout
///   le monde.
@Suite("Les surlignages se séparent sans la couleur")
struct SurlignagesSansCouleurTests {

    @Test("Chaque couleur a sa forme", arguments: HighlightColor.allCases)
    func chaqueCouleurAUneForme(_ couleur: HighlightColor) {
        let symbole = ONTColors.highlightSymbole(couleur)
        #expect(!symbole.isEmpty, "\(couleur) n'a pas de symbole")
    }

    /// **Deux couleurs qui partagent une forme ne se distinguent pas.**
    ///
    /// C'est le cas qui mord quand une sixième teinte arrive : on lui donne sa
    /// valeur RVB, on oublie sa silhouette, et elle hérite de celle d'une
    /// autre par recopie.
    @Test("Aucune forme n'est partagée")
    func aucuneFormeNEstPartagee() {
        let formes = HighlightColor.allCases.map(ONTColors.highlightSymbole)
        #expect(
            Set(formes).count == formes.count,
            "deux couleurs partagent une forme : \(formes)"
        )
    }

    /// Les cinq silhouettes doivent être lisibles **en monochrome**, donc
    /// pleines : un contour fin à 9 points disparaît.
    @Test("Les formes sont pleines", arguments: HighlightColor.allCases)
    func lesFormesSontPleines(_ couleur: HighlightColor) {
        #expect(
            ONTColors.highlightSymbole(couleur).hasSuffix(".fill"),
            "\(couleur) emploie un contour, illisible à 9 points"
        )
    }
}
