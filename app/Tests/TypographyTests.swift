import ONTDesignSystem
import ONTKit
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
        color: ONTColors.accentuation(.sombre)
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
        #expect(composed.runs.allSatisfy { $0.font == Self.fond.font })
        #expect(composed.runs.contains { $0.link != nil }, "et il se touche toujours")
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
