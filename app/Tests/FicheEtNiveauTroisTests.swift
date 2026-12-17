import ONTDesignSystem
import ONTKit
import Testing

/// Ce qu'une fiche perd quand le lecteur éteint le niveau 3.
///
/// Le réglage vaut pour la **surface de lecture**, où l'hébreu à côté de chaque
/// intraduisible encombrerait le fil. Une fiche est l'endroit où l'on vient
/// précisément pour voir le mot — et son en-tête montre déjà l'hébreu sans
/// condition, pendant que sa prose le perdait. Cent une translittérations et
/// sept passages hébreux, sur cent huit fiches.
@MainActor
struct FicheEtNiveauTroisTests {
    private var noeuds: [Inline] {
        [
            .text("La racine "),
            .translit("chanakh", hebrew: "חָנַךְ", cible: nil),
            .text(" dit l'inauguration."),
        ]
    }

    private func theme(niveau3: Bool) -> ONTTheme {
        var reglages = ReadingPreferences.default
        reglages.showLevel3 = niveau3
        return ONTTheme(preferences: reglages)
    }

    /// Ce que la surface de lecture fait, et qui est correct **pour elle**.
    @Test("en lecture, le niveau 3 éteint retire l'hébreu")
    func enLecture() {
        let rendu = String(
            ONTTextRenderer.compose(noeuds, theme: theme(niveau3: false)).characters)
        #expect(!rendu.contains("חָנַךְ"))
        #expect(!rendu.contains("chanakh"))
    }

    /// Ce qu'une fiche doit faire, et qu'elle ne faisait pas.
    @Test("dans une fiche, l'hébreu reste même niveau 3 éteint")
    func dansUneFiche() {
        let rendu = String(
            ONTTextRenderer.compose(noeuds, theme: theme(niveau3: false).horsCorpus).characters)
        #expect(rendu.contains("חָנַךְ"), "la fiche a perdu son hébreu : « \(rendu) »")
        #expect(rendu.contains("chanakh"))
    }

    /// **Et la glose aussi, depuis le 17/12/26.** Elle restait au choix du
    /// lecteur dans une fiche ; Gloire a tranché que gloses et niveau 3 sont
    /// des réglages du corpus seulement — hors du corpus (introduction,
    /// ḥuqqah, fiche), les deux restent visibles. Voir `ONTTheme.horsCorpus`.
    @Test("hors du corpus, la glose reste même éteinte")
    func laGloseResteHorsCorpus() {
        let avecGlose: [Inline] = [.text("le mot "), .gloss([.text("ce qu'il veut dire")])]
        var eteinte = theme(niveau3: false)
        eteinte.preferences.showGloss = false

        let enLecture = String(ONTTextRenderer.compose(avecGlose, theme: eteinte).characters)
        #expect(!enLecture.contains("ce qu'il veut dire"))
        let horsCorpus = String(ONTTextRenderer.compose(avecGlose, theme: eteinte.horsCorpus).characters)
        #expect(horsCorpus.contains("ce qu'il veut dire"), "la glose a disparu hors du corpus : « \(horsCorpus) »")
    }
}
