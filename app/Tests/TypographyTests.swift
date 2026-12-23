import ONTDesignSystem
import ONTKit
import YouFeature
import SwiftUI
import Testing
import UIKit

/// Les fontes embarquées.
///
/// Une fonte absente d'`UIAppFonts` ne fait rien planter : iOS retombe
/// silencieusement sur la fonte système, et on ne s'en aperçoit qu'en
/// comparant deux captures d'écran. Ces tests sont là pour que l'oubli soit
/// bruyant.
struct TypographyTests {
    @Test("les sept fontes proposées répondent toutes", arguments: ReadingFont.allCases)
    func everyOfferedFont(_ font: ReadingFont) {
        // Sept entrées dans un réglage, sept fontes qui doivent exister. Une
        // seule absente et le lecteur choisit un nom qui ne change rien.
        #expect(ONTFonts.isAvailable(font), "\(font.label) ne répond pas")
    }

    @Test("les fontes hébraïques proposées répondent toutes", arguments: HebrewFont.allCases)
    func everyOfferedHebrewFont(_ font: HebrewFont) {
        // Un nom PostScript faux ne plante pas : l'hébreu retombe sur la fonte
        // du système, le niqqud se décroche, et le réglage ne change rien.
        #expect(ONTFonts.isAvailable(font), "\(font.label) ne répond pas")
    }

    @Test("l'hébreu a sa fonte")
    func hebrewFace() {
        #expect(ONTFonts.hebrewAvailable)
    }

    @Test("chaque famille embarquée a ses trois coupes", arguments: ReadingFont.allCases)
    func threeFaces(_ font: ReadingFont) throws {
        // Georgia mise à part : c'est le système qui la fournit, on ne
        // contrôle pas ses fichiers.
        guard font != .georgia else { return }
        for coupe in ["Regular", "Italic", "SemiBold"] {
            let court = ONTFonts.family(font).replacingOccurrences(of: " ", with: "")
            let nom = "\(court)-\(coupe)"
            let fonte = try #require(UIFont(name: nom, size: 20), "\(nom) absente")
            // La famille doit être commune aux trois, sinon iOS les voit comme
            // trois inconnues et `.italic()` retombe sur une pente simulée.
            #expect(fonte.familyName == ONTFonts.family(font), "\(nom) → \(fonte.familyName)")
        }
    }

    @Test("l'italique est une vraie coupe, pas une pente simulée")
    func realItalic() throws {
        // Le piège : si seule la romaine est embarquée, la famille se résout
        // quand même et le moteur incline les glyphes à la main. Le texte
        // reste lisible, donc rien ne signale l'erreur — sauf l'angle, qui
        // est nul dans une fausse italique parce qu'aucune coupe italique
        // n'a été trouvée.
        let italique = try #require(UIFont(name: "Literata-Italic", size: 20))
        #expect(italique.fontDescriptor.symbolicTraits.contains(.traitItalic))
        #expect(italique.familyName == "Literata")
    }

    @Test("le défaut est bien la fonte par défaut")
    func defaultFont() {
        #expect(ReadingPreferences.default.bodyFont == .literata)
        #expect(ONTFonts.body == ONTFonts.family(.literata))
    }

    @Test("un réglage enregistré avant l'arrivée du champ se relit")
    func decodesLegacyPreferences() throws {
        // Le champ `bodyFont` est arrivé après la première version. Un lecteur
        // qui avait déjà réglé sa taille ne doit pas tout perdre au décodage.
        let ancien = Data(#"{"showGloss":false,"showLevel3":true,"textSize":22,"lineSpacing":0.7,"theme":"dark"}"#.utf8)
        let lu = try JSONDecoder().decode(ReadingPreferences.self, from: ancien)
        #expect(lu.bodyFont == .literata)
        #expect(lu.textSize == 22)
        #expect(lu.showGloss == false)
        #expect(lu.theme == .dark)
    }

    // MARK: - La sélection

    private func makeVerse() -> Verse {
        Verse(n: 1, nodes: [.text("Quand Elohim commença")])
    }

    @Test("un verset sélectionné porte le pointillé")
    func selectionUnderlines() throws {
        let verse = makeVerse()
        let theme = ONTTheme()
        let composed = ONTTextRenderer.compose(verse: verse, theme: theme, underlined: true)

        let styles = composed.runs.compactMap(\.underlineStyle)
        #expect(!styles.isEmpty, "aucun soulignement posé")
        // Un trait plein serait le soulignement d'un lien, pas la marque de
        // sélection : c'est le motif en pointillé qui distingue les deux.
        #expect(styles.allSatisfy { $0 != .single }, "le trait doit être en pointillé")
    }

    @Test("un verset non sélectionné n'a rien sous le texte")
    func noUnderlineByDefault() throws {
        let verse = makeVerse()
        let composed = ONTTextRenderer.compose(verse: verse, theme: ONTTheme())

        #expect(composed.runs.allSatisfy { $0.underlineStyle == nil })
    }

    @Test("le numéro de verset reste hors du pointillé")
    func numberIsNotUnderlined() throws {
        // Il est en exposant : souligné, son trait flotterait au-dessus de
        // celui de la ligne.
        let verse = makeVerse()
        let composed = ONTTextRenderer.compose(verse: verse, theme: ONTTheme(), underlined: true)

        let premier = try #require(composed.runs.first)
        #expect(premier.underlineStyle == nil)
    }

    @Test("les chiffres du corps sont alignés, pas elzéviriens")
    func liningFigures() throws {
        // La raison du changement de fonte. En Georgia les chiffres sont
        // elzéviriens : le « 3 » et le « 9 » descendent sous la ligne de
        // base, le « 1 » monte à la hauteur d'x. Sur un texte qui affiche un
        // numéro tous les trente mots, ça se voit.
        //
        // Le critère n'est pas l'égalité stricte : une ronde déborde toujours
        // un peu au-delà d'une plate, c'est une correction optique et non un
        // défaut. Un chiffre elzévirien, lui, descend d'environ un cinquième
        // du corps — deux ordres de grandeur au-dessus du débord.
        let corps: CGFloat = 100
        let fonte = CTFontCreateWithName("Literata-Regular" as CFString, corps, nil)

        var caracteres = Array("0123456789".utf16)
        var glyphes = [CGGlyph](repeating: 0, count: caracteres.count)
        #expect(CTFontGetGlyphsForCharacters(fonte, &caracteres, &glyphes, caracteres.count))

        var boites = [CGRect](repeating: .zero, count: glyphes.count)
        CTFontGetBoundingRectsForGlyphs(fonte, .horizontal, &glyphes, &boites, glyphes.count)

        let sommets = boites.map(\.maxY)
        let ecart = try #require(sommets.max()) - (try #require(sommets.min()))
        #expect(ecart < corps * 0.05, "sommets relevés : \(sommets)")

        let plusBas = try #require(boites.map(\.minY).min())
        #expect(plusBas > -corps * 0.05, "le plus bas descend à \(plusBas)")
    }
}

/// Les images embarquées.
struct AssetTests {
    @Test("la montagne du logo est dans le bundle")
    func mountainIsBundled() {
        // Elle a manqué une fois : `Image(_:bundle:)` ne cherche que dans un
        // catalogue d'assets, et SwiftPM s'était contenté de copier le PNG à
        // côté. Rien ne plantait, la place restait vide.
        #expect(ONTMountain.isAvailable)
    }
}

/// Le troisième niveau de marquage — l'accentuation.
struct AccentuationTests {
    // Le décodage a ses propres tests, dans ONTDataTests. Ici on éprouve la
    // **composition typographique**, donc on lui donne des nœuds, pas du JSON.

    @Test("il porte le violet, et pas l'or")
    func wearsViolet() throws {
        let n: [Inline] = [.accentuation([.text("Sarah")])]
        let theme = ONTTheme()
        let composed = ONTTextRenderer.compose(n, theme: theme)

        let couleurs = composed.runs.compactMap(\.foregroundColor)
        #expect(couleurs.contains(ONTColors.accentuation(theme.mode)))
        #expect(!couleurs.contains(ONTColors.accent(theme.mode)), "l'or est réservé aux intraduisibles")
    }

    @Test("il ne se touche pas")
    func hasNoLink() throws {
        // Le cœur de la distinction : un intraduisible ouvre une fiche, un
        // une accentuation n'en a pas. Un mot qui répond au doigt sans rien
        // avoir à dire est pire qu'un mot qui ne répond pas.
        let n: [Inline] = [.accentuation([.text("« Nuit »")])]
        let composed = ONTTextRenderer.compose(n, theme: ONTTheme())
        #expect(composed.runs.allSatisfy { $0.link == nil })
    }

    @Test("un intraduisible, lui, se touche toujours")
    func termStillLinks() throws {
        let n: [Inline] = [.term("Elohim", lemma: "elohim")]
        let composed = ONTTextRenderer.compose(n, theme: ONTTheme())
        #expect(composed.runs.contains { $0.link != nil })
    }

    @Test("il survit à l'extinction des niveaux")
    func survivesLevelToggles() throws {
        // Il appartient au corps, pas à l'appareil critique : éteindre les
        // gloses ne doit pas l'emporter.
        let n: [Inline] = [.accentuation([.text("« Terre »")])]
        var prefs = ReadingPreferences.default
        prefs.showGloss = false
        prefs.showLevel3 = false
        let composed = ONTTextRenderer.compose(n, theme: ONTTheme(preferences: prefs))
        #expect(String(composed.characters).contains("Terre"))
    }

    @Test("Jost-SemiBold répond, sinon les barres retombent en fonte système")
    func navigationFaceIsAvailable() {
        // Le proxy d'apparence n'échoue pas : Jost absente, `UIFont(name:)`
        // rend `nil`, on ne pose rien, et les barres gardent la fonte système
        // sans que rien ne le signale. C'est exactement le genre de panne
        // silencieuse que ce fichier existe pour rendre bruyante.
        #expect(ONTNavigationChrome.isAvailable, "Jost-SemiBold ne répond pas")
    }

    @Test("la fonte des titres répond")
    func displayFaceIsAvailable() {
        // `ONTFonts.display` est une **coupe** nommée, pas une famille : une
        // faute de frappe ou un fichier retiré du bundle ne fait rien planter,
        // iOS retombe sur la fonte système et les titres changent d'allure sans
        // que rien ne le dise.
        #expect(UIFont(name: ONTFonts.display, size: 20) != nil, "\(ONTFonts.display) ne répond pas")
    }
}

/// Le **style de fond** d'un bloc — et ce qu'il n'a pas le droit d'écraser.
///
/// ## Ce que ces épreuves gardent, et contre quoi elles rougissent
///
/// Avant le 10 décembre 2026, `compose` ne prenait pas de fond : deux
/// appelants enveloppaient leur `Text` d'un `.font()` qui ne peignait rien,
/// puisque `run(_:_:)` pose déjà la fonte **sur chaque morceau** et qu'un
/// attribut de morceau passe devant le modificateur du `Text`.
///
/// La première épreuve rougit contre cet état : sans `fond:`, le texte sort en
/// `corpus` et non dans la fonte demandée.
///
/// **La seconde est celle qui compte, et elle garde l'avenir.** Un fond qui
/// repeindrait les morceaux après coup ferait passer la première et casserait
/// tout le reste en silence : l'intraduisible perdrait son or, l'hébreu sa
/// fonte, et le texte s'afficherait — simplement uniforme.
///
/// > Une épreuve qui ne mesure que l'effet voulu valide aussi l'excès qui le
/// > produit.
struct FondDUnBlocTests {
    private static let fond = ONTTextStyle(
        font: .system(size: 42, weight: .black),
        color: ONTColors.accentuation(.dark),
        termFont: .custom(ONTFonts.hebreu, size: 42)
    )

    @Test("le fond descend sur le texte ordinaire")
    func fondAtteintLeTexte() throws {
        let n: [Inline] = [.text("Noach trouve grâce")]
        let avec = ONTTextRenderer.compose(n, theme: ONTTheme(), fond: Self.fond)
        let sans = ONTTextRenderer.compose(n, theme: ONTTheme())

        #expect(avec.runs.allSatisfy { $0.font == Self.fond.font })
        // Le témoin négatif : sans fond, la même entrée ne rend pas cette
        // fonte. Sans lui, l'épreuve passerait même si `fond:` était ignoré
        // et que `corpus` se trouvait être identique.
        #expect(sans.runs.allSatisfy { $0.font != Self.fond.font })
    }

    @Test("un intraduisible garde sa couleur, et ne prend que la fonte")
    func leRoleSurvitAuFond() throws {
        let n: [Inline] = [.term("Elohim", lemma: "elohim")]
        let theme = ONTTheme()
        let composed = ONTTextRenderer.compose(n, theme: theme, fond: Self.fond)

        let couleurs = composed.runs.compactMap(\.foregroundColor)
        #expect(
            couleurs.contains(theme.type.term.color),
            "l'or de l'intraduisible est son rôle, pas son style — un fond ne le prend pas"
        )
        #expect(!couleurs.contains(Self.fond.color), "le fond ne peint pas ce qui porte un rôle")
        #expect(composed.runs.contains { $0.link != nil }, "et il se touche toujours")
    }

    /// Un intraduisible au bout d'un intertitre sortait dans la fonte du
    /// titre, droit — seul l'or disait encore « mot hébreu ». Gloire, le
    /// 23 décembre 2026 : il le veut en Literata italique, comme dans le
    /// paragraphe d'en dessous, à la taille du titre.
    @Test("un mot hébreu prend sa fonte à la taille du fond, pas la fonte du fond",
          arguments: [
              Inline.term("Elohim", lemma: "elohim"),
              Inline.shem("Noach", lemma: "noach"),
          ])
    func leMotHebreuGardeSaFonte(_ mot: Inline) throws {
        let composed = ONTTextRenderer.compose([mot], theme: ONTTheme(), fond: Self.fond)
        #expect(composed.runs.allSatisfy { $0.font == Self.fond.termFont })
        #expect(composed.runs.allSatisfy { $0.font != Self.fond.font })
    }

    @Test("sans fonte de mot hébreu, le fond laisse au mot la sienne")
    func sansTermFontLeMotGardeLaSienne() throws {
        let sansTermFont = ONTTextStyle(font: Self.fond.font, color: Self.fond.color)
        let theme = ONTTheme()
        let composed = ONTTextRenderer.compose(
            [.term("Elohim", lemma: "elohim")], theme: theme, fond: sansTermFont)
        #expect(composed.runs.allSatisfy { $0.font == theme.type.term.font })
    }

    @Test("un renvoi est un mot français : il suit le fond")
    func leRenvoiSuitLeFond() throws {
        let composed = ONTTextRenderer.compose(
            [.renvoi("la lumière", cible: "lumiere")], theme: ONTTheme(), fond: Self.fond)
        #expect(composed.runs.allSatisfy { $0.font == Self.fond.font })
    }

    @Test("les intertitres de lecture portent une fonte de mot hébreu")
    func lesIntertitresDeLecturePortentLaFonte() throws {
        let type = ONTTheme().type
        for titre in [type.heading, type.subheading] {
            let composed = ONTTextRenderer.compose(
                [.text("ce que voit "), .term("Elohim", lemma: "elohim")],
                theme: ONTTheme(), fond: titre)
            let fonteDuMot = composed.runs.first { $0.link != nil }?.font
            #expect(titre.termFont != nil)
            #expect(fonteDuMot == titre.termFont)
            #expect(fonteDuMot != titre.font)
        }
    }

    @Test("l'hébreu garde sa fonte, qui n'est pas un choix de style")
    func lHebreuNeSuitPasLeFond() throws {
        let n: [Inline] = [.hebrew("בְּרֵאשִׁית")]
        let theme = ONTTheme()
        let composed = ONTTextRenderer.compose(n, theme: theme, fond: Self.fond)
        // Une fonte latine sur de l'hébreu n'est pas une nuance de goût :
        // c'est un texte qui ne se rend pas.
        #expect(composed.runs.allSatisfy { $0.font != Self.fond.font })
    }

    @Test("une glose dans un intertitre reste une glose")
    func laGlosePrimeSurLeFond() throws {
        let n: [Inline] = [.gloss([.text("c'est-à-dire")])]
        let theme = ONTTheme()
        let composed = ONTTextRenderer.compose(n, theme: theme, fond: Self.fond)
        #expect(
            composed.runs.contains { $0.font == theme.type.gloss.font },
            "le fond ne prime pas sur l'appareil critique"
        )
    }

    /// Même défaut que dans un titre, un bloc plus bas : dans une glose, le
    /// mot prenait la fonte de la glose — celle du corps, droite.
    @Test("dans une glose, un mot hébreu garde sa Literata, à la taille de la glose",
          arguments: [ONTTextStyle?.none, Self.fond])
    func leMotHebreuDUneGlose(_ fond: ONTTextStyle?) throws {
        let theme = ONTTheme()
        let composed = ONTTextRenderer.compose(
            [.gloss([.text("comme "), .term("Elohim", lemma: "elohim")])],
            theme: theme, fond: fond)
        let fonteDuMot = composed.runs.first { $0.link != nil }?.font
        #expect(fonteDuMot == theme.type.translit.font)
        #expect(fonteDuMot != theme.type.gloss.font)
    }

    @Test("sans fond, rien ne change pour personne")
    func sansFondLeRenduEstIdentique() throws {
        // La garde de non-régression : `fond:` est facultatif, et son absence
        // doit laisser les quinze appelants existants exactement où ils sont.
        let n: [Inline] = [.text("au commencement "), .term("Elohim", lemma: "elohim")]
        let avant = ONTTextRenderer.compose(n, theme: ONTTheme())
        let apres = ONTTextRenderer.compose(n, theme: ONTTheme(), fond: nil)
        #expect(String(avant.characters) == String(apres.characters))
        #expect(avant.runs.map(\.font) == apres.runs.map(\.font))
        #expect(avant.runs.map(\.foregroundColor) == apres.runs.map(\.foregroundColor))
    }
}

/// Les crédits de fonte — un texte que nul compilateur ne relit.
///
/// ## Le défaut, et pourquoi il a tenu quatre mois
///
/// L'onglet « Vous » a annoncé « Titres — Frank Ruhl Libre » jusqu'au
/// 10 décembre 2026, alors que `ONTFonts.display` vaut `Jost-SemiBold` depuis
/// août. La fonte a changé, le crédit non, et **rien ne pouvait le dire** :
/// un crédit est une chaîne de caractères, et aucun compilateur ne lit une
/// chaîne de caractères.
///
/// > ==Ce qui dit la vérité sur le code sans être lu par le code finit par
/// > mentir.== Il n'y a pas de discipline qui tienne quatre mois ; il y a des
/// > épreuves.
///
/// ## Ce que l'OFL engage, et qui fait que ce n'est pas cosmétique
///
/// La SIL Open Font License demande que la licence accompagne la fonte
/// **distribuée**. Une fonte embarquée et non créditée est un manquement ;
/// une fonte créditée et non embarquée est une affirmation fausse sur ce que
/// le lecteur tient. Les deux sens comptent, donc les deux sont éprouvés.
///
/// Trouvé par la session du site, en refaisant sa page « Vous » à l'identique.
/// Isolée sur le fil principal : `YouTab` est une `View`, donc ses membres
/// statiques le sont aussi. Sans cette annotation, la suite ne rougit pas —
/// **elle plante**, et le rapport dit « Restarting after unexpected exit »
/// sans nommer d'attente déçue. Un test qui meurt avant de mesurer ressemble
/// à un test qui a trouvé quelque chose.
@MainActor
struct CreditsDesFontesTests {
    /// Ce que le bundle déclare charger — la source de vérité, pas une liste
    /// recopiée dans l'épreuve, qui vieillirait exactement comme le crédit.
    private static var declarees: [String] {
        (Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String]) ?? []
    }

    @Test("chaque fonte embarquée porte un crédit")
    func toutCeQuiEstEmbarqueEstCredite() throws {
        let credits = YouTab.creditsDesFontes
        let sansEspace: (String) -> String = { $0.replacingOccurrences(of: " ", with: "") }
        let creditsCompacts: [String] = credits.map(sansEspace)
        var familles: [String] = []
        for fichier in Self.declarees {
            // **L'extension d'abord, la coupe ensuite.** `EzraSIL.ttf` n'a pas
            // de tiret : découper sur « - » d'abord laisse « EzraSIL.ttf »,
            // qui ne ressemble à aucun crédit. Mon premier jet faisait ça et
            // accusait une fonte créditée — un instrument faux qui désigne un
            // coupable plausible est pire qu'un instrument muet.
            let sansExtension = (fichier as NSString).deletingPathExtension
            guard let brut = sansExtension.split(separator: "-").first else { continue }
            familles.append(String(brut))
        }
        let manquantes: [String] = familles.filter { (famille: String) -> Bool in
            !creditsCompacts.contains { (credit: String) -> Bool in
                credit.localizedCaseInsensitiveCompare(sansEspace(famille)) == .orderedSame
            }
        }
        #expect(manquantes.isEmpty, "fontes embarquées sans crédit : \(Set(manquantes).sorted())")
    }

    @Test("aucun crédit ne nomme une fonte absente du bundle")
    func rienNEstCreditePourRien() throws {
        // Le sens inverse, et c'est lui qui aurait rougi en août : Frank Ruhl
        // Libre créditée pour les titres alors que Jost les rend.
        let embarquees = Set(
            Self.declarees.compactMap { (f: String) -> String? in
                let sansExtension = (f as NSString).deletingPathExtension
                return sansExtension.split(separator: "-").first.map(String.init)
            }
        )
        let orphelins: [String] = YouTab.creditsDesFontes.filter { (nom: String) -> Bool in
            let compact = nom.replacingOccurrences(of: " ", with: "")
            let connue = embarquees.contains { (f: String) -> Bool in
                f.localizedCaseInsensitiveCompare(compact) == .orderedSame
            }
            return !connue && nom != "Georgia"
        }
        #expect(orphelins.isEmpty, "crédits sans fonte embarquée : \(orphelins.sorted())")
    }

    @Test("la ligne « Titres » nomme la fonte des titres, et pas une autre")
    func leTitreEstCeQuIlDit() throws {
        // **Première version de cette épreuve, et pourquoi elle ne valait
        // rien.** Elle cherchait la famille de `ONTFonts.display` dans
        // `creditsDesFontes`, c'est-à-dire dans TOUTE la liste — or « Jost »
        // y figure aussi comme fonte de corps. En remettant « Frank Ruhl
        // Libre » en dur sur la ligne des titres, l'épreuve restait verte.
        //
        //   Une épreuve qui cherche dans l'union ne mesure aucun de ses
        //   membres.
        //
        // Trouvé par mutation, pas par relecture : le code fautif a été
        // remis en place exprès, et c'est son silence qui a parlé.
        let famille = ONTFonts.display.split(separator: "-").first.map(String.init) ?? ""
        #expect(
            YouTab.fonteDesTitres == famille,
            "ONTFonts.display vaut \(ONTFonts.display), la ligne Titres dit \(YouTab.fonteDesTitres)"
        )
    }
}

// MARK: - L'échelle d'interface se nomme, et ne se devine pas

/// Ce que `ONTUI.Role` promet à un outil extérieur.
///
/// ## Ce que ces épreuves gardent, et contre quoi
///
/// `ONTUI` rend des `Font`, et un `Font` ne se relit pas : rien dans sa
/// valeur ne dit de quel style sémantique il vient. L'extracteur de jetons du
/// site ne pouvait donc lire que les nombres de `ONTUI.swift` — qui sont les
/// tailles **du Mac**, jetées sur iOS. Il a failli poser un corps de texte à
/// 13 px et cloner le Mac, le 10 décembre 2026.
///
/// `Role` est le remède, et ces épreuves tiennent ses promesses.
///
/// ## La première version de cette suite était creuse, et voici comment
///
/// Elle vérifiait `ONTUI.body == ONTUI.fonte(.body)`. **Deux mutations sont
/// passées au vert :** reposer `police(.body, 13)` en dur dans le membre, et
/// faire rendre au rôle `body` la sémantique de `callout`. La seconde est un
/// défaut réel — le site aurait habillé un `callout` en croyant un corps —
/// et l'épreuve ne l'a pas vue.
///
/// La raison : les deux côtés de l'égalité traversaient **le même tableau**.
/// Muter le tableau déplaçait les deux ensemble, et l'écart ne pouvait pas
/// naître. Une épreuve ne mesurait donc que la délégation, qu'un compilateur
/// garde déjà.
///
///   ==Une épreuve qui compare une valeur à elle-même en passant par deux
///   chemins ne mesure que l'identité des chemins.==
///
/// D'où `semantique` éprouvé contre les `Font` de **SwiftUI**, nommés à la
/// main : une référence que le tableau ne peut pas déplacer. Les mutations
/// ci-dessus rougissent désormais.
@MainActor
struct RoleDeLInterfaceTests {
    /// **L'épreuve qui compte.** Chaque rôle rend la sémantique qu'il annonce.
    ///
    /// La référence est écrite ici, en `Font` de SwiftUI, et non lue dans le
    /// tableau : c'est tout ce qui distingue cette épreuve de la version
    /// creuse qu'elle remplace. Si le rôle `body` se met à rendre `.callout`,
    /// l'extracteur du site rapportera « body » pour une fonte de `callout`,
    /// et le site habillera un style que l'app ne rend pas — la divergence
    /// vivant alors dans l'outil qui sert à l'empêcher.
    @Test("chaque rôle rend la sémantique qu'il annonce")
    func chaqueRoleRendLaSemantiqueQuIlAnnonce() {
        let attendues: [(ONTUI.Role, Font)] = [
            (.largeTitle, .largeTitle), (.title, .title), (.title2, .title2),
            (.title3, .title3), (.headline, .headline), (.subheadline, .subheadline),
            (.body, .body), (.callout, .callout), (.footnote, .footnote),
            (.caption, .caption), (.caption2, .caption2),
        ]
        #expect(
            attendues.count == ONTUI.Role.allCases.count,
            "\(ONTUI.Role.allCases.count) rôles pour \(attendues.count) éprouvés — un rôle neuf n'est pas tenu")
        for (role, attendue) in attendues {
            #expect(
                role.semantique == attendue,
                "le rôle \(role.rawValue) ne rend pas la sémantique \(attendue)")
        }
    }

    /// Et les onze membres passent bien par le rôle.
    ///
    /// Celle-ci ne garde qu'un cas, le seul qu'elle puisse voir : un membre
    /// qui délègue au **mauvais** rôle. Un membre qui recopie les valeurs de
    /// son rôle la laisse verte — mesuré par mutation —, et c'est acceptable
    /// parce que l'épreuve au-dessus tient alors le sens.
    @Test("chaque membre délègue au rôle de son nom")
    func chaqueMembreDelegueAuRoleDeSonNom() {
        let paires: [(String, Font, ONTUI.Role)] = [
            ("largeTitle", ONTUI.largeTitle, .largeTitle),
            ("title", ONTUI.title, .title),
            ("title2", ONTUI.title2, .title2),
            ("title3", ONTUI.title3, .title3),
            ("headline", ONTUI.headline, .headline),
            ("subheadline", ONTUI.subheadline, .subheadline),
            ("body", ONTUI.body, .body),
            ("callout", ONTUI.callout, .callout),
            ("footnote", ONTUI.footnote, .footnote),
            ("caption", ONTUI.caption, .caption),
            ("caption2", ONTUI.caption2, .caption2),
        ]
        for (nom, membre, role) in paires {
            #expect(membre == ONTUI.fonte(role), "ONTUI.\(nom) ne rend pas la fonte de son rôle")
        }
    }

    /// SwiftUI écrit `.title` et `.caption` là où le vocabulaire Dynamic Type
    /// dit `title1` et `caption1`. Un rendu web qui reprend la table d'Apple a
    /// besoin du second : chercher « title » dans sa documentation ne mène à
    /// rien, et chercher « caption » y mène à deux styles.
    @Test("le nom rendu suit le vocabulaire d'Apple, pas celui du cas")
    func leNomSuitLeVocabulaireDApple() {
        #expect(ONTUI.Role.title.styleIOS == "title1")
        #expect(ONTUI.Role.caption.styleIOS == "caption1")
        // Et les neuf autres portent bien le nom de leur cas, pour qu'on ne
        // puisse pas satisfaire l'épreuve en renommant tout à la main.
        for role in ONTUI.Role.allCases where role != .title && role != .caption {
            #expect(
                role.styleIOS == role.rawValue,
                "\(role.rawValue) devrait se nommer comme son cas, il rend \(role.styleIOS)")
        }
    }

    /// `headline` et `body` rendent la **même taille** au réglage par défaut
    /// d'iOS — 17 pt. C'est la graisse, et elle seule, qui distingue un titre
    /// de section d'un corps de texte. Un portage qui la perdrait aplatirait
    /// la hiérarchie sans qu'aucune taille ne change.
    @Test("headline est le seul rôle à porter une graisse")
    func headlineEstLeSeulAPorterUneGraisse() {
        let graisses = ONTUI.Role.allCases.filter { $0.graisse != nil }
        #expect(graisses.map(\.rawValue) == ["headline"], "les rôles graissés ont changé")
        #expect(ONTUI.Role.headline.graisse == .semibold)
    }

    /// Les nombres du fichier sont les tailles du Mac. L'épreuve ne garde pas
    /// leurs valeurs — elles sont une décision de design et bougeront — mais
    /// qu'elles existent et décroissent avec le rang, parce qu'une échelle qui
    /// ne décroît pas n'est plus une échelle.
    @Test("les tailles du Mac existent et décroissent")
    func lesTaillesDuMacDecroissent() {
        let echelle: [ONTUI.Role] = [
            .largeTitle, .title, .title2, .title3, .headline, .footnote,
        ]
        for role in ONTUI.Role.allCases {
            #expect(role.pointsSurMac > 0, "\(role.rawValue) n'a pas de taille Mac")
        }
        for (haut, bas) in zip(echelle, echelle.dropFirst()) {
            #expect(
                haut.pointsSurMac > bas.pointsSurMac,
                "\(haut.rawValue) (\(haut.pointsSurMac)) devrait dépasser \(bas.rawValue) (\(bas.pointsSurMac))")
        }
    }
}
