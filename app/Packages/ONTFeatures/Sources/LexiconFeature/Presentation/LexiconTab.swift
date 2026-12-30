import ONTDesignSystem
import ONTKit
import SwiftUI

/// L'onglet Lexique — tout le glossaire, consultable de bout en bout.
///
/// Deux populations, et la distinction compte : les **intraduisibles** (§2.5)
/// restent en hébreu dans le corps du texte et se touchent à la lecture ; le
/// **vocabulaire fixé** (§3) est traduit — *bara* → « orchestrer » — donc
/// invisible au toucher, mais il porte l'essentiel de l'ontologie
/// fonctionnelle et mérite d'être feuilletable.
public struct LexiconTab: View {
    @Environment(LexiconModel.self) private var model
    @Environment(\.ontTheme) private var theme

    @State private var search = ""
    @State private var scope: LexiconModel.Scope = .all
    /// La langue, combinable avec le filtre (#1063, #1064) — un rang de
    /// `LanguageChoice.allCases`, 0 pour « Toutes ».
    @State private var languageIndex = 0
    /// Le thème des mots, combinable lui aussi (#1109) ; `nil` pour tous.
    @State private var wordTheme: WordTheme?
    @State private var sourceWordChosen: SourceWordSelection?
    @State private var selected: LemmaSelection?
    @State private var nomChoisi: NomSelectionne?
    @State private var feuilleOuverte = false

    public init() {}

    public var body: some View {
        let language = LexiconModel.LanguageChoice.allCases[languageIndex]
        let sections = model.sections(
            scope: scope, language: language, theme: wordTheme, search: search)
        let letters = sections.map(\.lettre)
        let showsRail = showsRail(sections)
        NavigationStack {
            ScrollViewReader { defilement in
            List {
                // **Le hero, entre le bascule et le premier mot.**
                //
                // Sa place n'est pas décorative : ce qu'il ouvre doit être lu
                // *avant* la première fiche, et une ligne de plus au milieu de
                // trois cent trente-quatre entrées ne serait jamais touchée.
                Section {
                    HeroDePrononciation { feuilleOuverte = true }
                        .listRowInsets(.init(top: 4, leading: 16, bottom: 10, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        // **Le hero arrive en premier.**
                        //
                        // Il ouvre l'écran ; les rangées du glossaire le
                        // suivent à leur rang. Son jumeau de l'onglet Bible —
                        // « Reprendre » — l'avait déjà, et les deux passent
                        // maintenant par le même composant : ==ce qui vaut
                        // pour la DA doit valoir pour l'arrivée==, sans quoi
                        // le partage s'arrête à l'apparence.
                        //
                        // Relevé par l'auteur le 22 septembre 2026.
                        .ontApparition(0)
                }

                Section {
                    EmptyView()
                } header: {
                    // En-tête de section plutôt que `safeAreaInset` : une
                    // `List` simple épingle ses en-têtes, et le grand titre
                    // de navigation reste visible — ce que l'insert écrasait.
                    ONTSegments(
                        selection: $scope,
                        sections: scopeSections,
                        secondary: secondaryChoices
                    )
                    .ontSegmentsDeListe()
                    // **Le sélecteur arrive après le hero, avant les
                    // rangées.**
                    //
                    // Il vit dans l'en-tête d'une section vide — la seule
                    // façon de l'épingler sans écraser le grand titre — et
                    // c'est ce qui l'avait fait oublier : ==on pose
                    // l'apparition sur ce qu'on voit comme une rangée, et un
                    // en-tête n'en est pas une.==
                    //
                    // Il était donc le seul élément fixe de l'écran à ne pas
                    // arriver, entre deux qui arrivaient. Relevé par l'auteur
                    // le 22 septembre 2026.
                    .ontApparition(1)
                }

                // Sous les filtres, et non par-dessus la liste : voir
                // `ONTEtatVideDeRecherche`.
                if sections.isEmpty {
                    Section {
                        if search.isEmpty {
                            NothingMatchesFilters(showAll: resetFilters)
                        } else {
                            ONTEtatVideDeRecherche(texte: search)
                        }
                    }
                }

                // **Une section par lettre**, et non une seule liste plate.
                //
                // Le rail a besoin d'une cible pour chaque lettre, et les
                // en-têtes de section en font une que `scrollTo` sait viser.
                // Ils rendent en prime l'index lisible à VoiceOver, qui
                // parcourt les sections — ce que le rail, lui, ne peut pas
                // offrir à un doigt glissé.
                ForEach(Array(sections.enumerated()), id: \.element.id) { sectionRank, section in
                    Section {
                        ForEach(Array(section.entrees.enumerated()), id: \.element.id) { rank, row in
                            Button {
                                open(row)
                            } label: {
                                label(row)
                                    // Toute la rangée répond, pas seulement les
                                    // lettres : un `HStack` ne définit aucune
                                    // forme tactile, seul le dessin des glyphes
                                    // est touché.
                                    .contentShape(.rect)
                                    // La carte du Mac — survol, pression, bord
                                    // à bord. Inerte sur iOS.
                                    .ontCarteDeLigne()
                            }
                            .buttonStyle(.ontLigne)
                            .accessibilityIdentifier("lexicon-row")
                            .ontLigneDeCarte()
                            .ontApparition(rank + 2)
                        }
                    } header: {
                        Text(section.lettre)
                            .font(ONTUI.footnote.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .accessibilityAddTraits(.isHeader)
                            // Au rang de sa section : deux lettres à l'écran
                            // ne partent pas ensemble.
                            .ontApparition(sectionRank + 2)
                    }
                    .id(section.lettre)
                }
            }
            .ontListeDIndex()
            // **La liste recule pour le rail.**
            //
            // Sans ça les compteurs de la colonne de droite viennent toucher
            // les lettres — relevé à l'écran : « 214 » à deux points du « D ».
            // Le rail se pose *par-dessus* la liste ; c'est donc à la liste de
            // lui céder la place, pas au rail de se serrer.
            //
            // Toujours, même sans rail : une rangée déjà à l'écran ne se
            // remesure pas quand cette marge change, et gardait sa largeur
            // sous le rail revenu.
            .safeAreaPadding(.trailing, 20)
            // **Le rail ne paraît qu'à la liste entière.**
            //
            // Sur un résultat de recherche il mentirait : ses lettres
            // porteraient sur le lexique complet, la liste sur autre chose.
            // Et sous vingt entrées il ne sert à rien — le pouce en fait
            // autant en défilant.
            .overlay(alignment: .trailing) {
                if showsRail {
                    ONTRailDeLettres(lettres: letters) { lettre in
                        // Sans animation : un saut d'index doit être
                        // instantané. Animé, le pouce descend plus vite que la
                        // liste et l'on vise une lettre qu'on a déjà passée.
                        defilement.scrollTo(lettre, anchor: .top)
                    }
                    .padding(.trailing, 2)
                }
            }
            .ontScreen()
            .navigationTitle("Lexique")
            .ontDrawerButton()
            // Un nom n'a pas de thème : gardé en silence, celui des mots
            // revenait plus tard filtrer une liste, sans qu'on l'ait remis.
            .onChange(of: scope) { _, scope in
                if scope.showsOnlyNames { wordTheme = nil }
            }
            .searchable(
                text: $search,
                prompt: "Un terme, un mot français, de l'hébreu…"
            )
            .ontFeuille(objet: $selected) { selection in
                TermSheet(lemma: selection.id)
                    .ontEmpilerLesFiches(shemot: model.depotDesNoms)
            }
            // La feuille des Shemot existe déjà, et c'est elle qu'il faut :
            // une fiche de nom propre a quatre à six mouvements là où une
            // fiche d'intraduisible est un bloc de définition.
            .ontFeuille(objet: $nomChoisi) { choix in
                ShemSheet(lemma: choix.id, shemot: model.depotDesNoms)
                    .ontEmpilerLesFiches(shemot: model.depotDesNoms)
            }
            .ontFeuille(objet: $sourceWordChosen) { choice in
                SourceWordSheet(key: choice.id)
                    .ontEmpilerLesFiches(shemot: model.depotDesNoms)
            }
            .ontFeuille(presentee: $feuilleOuverte, titre: String(localized: "Prononciation"), paliers: .pleine) {
                FeuilleDePrononciationView(feuille: model.prononciation)
            }
            }
        }
        .ontColumn()
    }

    private var scopeSections: [ONTSegmentSection<LexiconModel.Scope>] {
        let available = model.availableScopes
        return LexiconModel.Scope.Family.allCases.map { family in
            ONTSegmentSection(
                title: family.label,
                segments: available.filter { $0.family == family }.map { ($0, $0.label) })
        }
    }

    /// La langue, puis le thème — celui-ci pour les mots seulement, et quand le
    /// corpus en porte.
    private var secondaryChoices: [ONTSegmentGroup] {
        let language = ONTSegmentGroup(
            title: String(localized: "Langue"),
            labels: LexiconModel.LanguageChoice.allCases.map(\.label),
            selection: $languageIndex)
        let themes = model.availableThemes
        guard !themes.isEmpty, !scope.showsOnlyNames else { return [language] }
        return [
            language,
            ONTSegmentGroup(
                title: String(localized: "Thème des mots"),
                labels: [String(localized: "Tous")] + themes.map(FicheLanguageLabel.theme),
                // Le rang se lit dans la liste du moment : un corpus reçu
                // pendant la lecture peut ajouter un thème.
                selection: Binding(
                    get: { wordTheme.flatMap(themes.firstIndex(of:)).map { $0 + 1 } ?? 0 },
                    set: { wordTheme = $0 > 0 ? themes[$0 - 1] : nil })),
        ]
    }

    /// Un nom propre et un terme n'ont ni la même rangée ni la même feuille :
    /// un nom n'a pas de forme rendue, et sa fiche a ses propres mouvements.
    @ViewBuilder
    private func label(_ row: LexiconRow) -> some View {
        switch row {
        case .term(let entry): EntryRow(entry: entry)
        case .name(let name): RangeeDeNom(nom: name)
        case .sourceWord(let entry): SourceWordRow(entry: entry)
        }
    }

    private func open(_ row: LexiconRow) {
        switch row {
        case .term(let entry): selected = LemmaSelection(entry.lemma)
        case .name(let name): nomChoisi = NomSelectionne(name.lemma)
        case .sourceWord(let entry): sourceWordChosen = SourceWordSelection(id: entry.key)
        }
    }

    /// Le rail ne paraît qu'à la liste entière, et seulement si elle est assez
    /// longue pour qu'un pouce y gagne quelque chose.
    private func resetFilters() {
        scope = .all
        languageIndex = 0
        wordTheme = nil
    }

    private func showsRail(_ sections: [TrancheAlphabetique<LexiconRow>]) -> Bool {
        search.isEmpty && sections.count > 1
            && sections.reduce(0) { $0 + $1.entrees.count } >= 20
    }
}

/// Des filtres qui ne laissent rien : « Intraduisibles » et « Grec », par
/// exemple. Personne n'a rien cherché, donc pas d'orthographe à vérifier.
private struct NothingMatchesFilters: View {
    let showAll: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Aucun mot avec ces filtres", systemImage: "line.3.horizontal.decrease")
        } actions: {
            Button("Tout afficher", action: showAll)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("show-all-words")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets())
    }
}

private struct EntryRow: View {
    @Environment(\.ontTheme) private var theme

    let entry: GlossaryEntry

    var body: some View {
        WordAndScriptRow(count: entry.count) {
            VStack(alignment: .leading, spacing: 3) {
                Text(UnbrokenTranscription.display(entry.title))
                    .font(ONTUI.hebreu(.ligne))
                    .foregroundStyle(entry.tagged ? ONTColors.brandInk(theme.mode) : theme.ink)

                if let rendering = entry.rendering, rendering != entry.title {
                    Text(rendering)
                        .font(ONTUI.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } script: {
            if let hebrew = entry.hebrew {
                WordWrappingHebrew(text: hebrew, font: theme.hebreuDInterface(ONTUI.points(21)))
                    .foregroundStyle(.secondary)
            } else if let greek = entry.greek.first?.form {
                WordWrappingHebrew(
                    text: greek,
                    font: OriginalScriptFont.font(.greek, size: 19, theme: theme, relativeTo: .body))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
        .contentShape(.rect)
    }
}

/// Une rangée du lexique : le mot, son écriture d'origine, le compte de ses
/// passages.
///
/// **Aux tailles d'accessibilité, l'écriture passe sous le mot quand la ligne
/// est trop étroite pour les deux.** Côte à côte, le mot se coupait
/// (« ʾădā / māh ») et le compte s'écrivait un chiffre par ligne (#1119).
/// Quand tout tient, la rangée reste sur une ligne : le lecteur voit plus de
/// mots.
private struct WordAndScriptRow<Word: View, Script: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let count: Int
    @ViewBuilder let word: Word
    @ViewBuilder let script: Script

    var body: some View {
        if typeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                beside
                VStack(alignment: .leading, spacing: 4) {
                    word
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        script
                        Spacer(minLength: 8)
                        passages
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            beside
        }
    }

    private var beside: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            // Le mot passe avant l'hébreu, qui se replie entre ses mots
            // (WordWrappingHebrew) : sans quoi une transcription insécable
            // plus large que sa colonne se fait couper de force avant « ） »
            // (tirʿatim en japonais, 24/12/26).
            word.layoutPriority(1)
            Spacer(minLength: 8)
            script
            passages
        }
    }

    /// Dans la même colonne pour un nom et pour un terme : sans elle, leurs
    /// hébreux ne s'aligneraient pas.
    @ViewBuilder
    private var passages: some View {
        if count > 0 {
            Text("\(count)")
                .font(ONTUI.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
                .fixedSize()
                .frame(minWidth: 28, alignment: .trailing)
        }
    }
}

/// La clé d'un mot grec choisi — `grc-genos`.
struct SourceWordSelection: Identifiable {
    let id: String
}

/// Une rangée du lexique grec : la translittération, puis le grec accentué
/// là où une rangée hébraïque pose son hébreu. Aucun mot de langue sur la
/// rangée : le grec se reconnaît à son écriture, et la fiche le dit.
private struct SourceWordRow: View {
    @Environment(\.ontTheme) private var theme
    let entry: SourceLexiconEntry

    var body: some View {
        WordAndScriptRow(count: 0) {
            Text(UnbrokenTranscription.display(entry.title))
                .font(ONTUI.hebreu(.ligne))
                .foregroundStyle(theme.ink)
        } script: {
            Text(entry.form)
                .font(OriginalScriptFont.font(entry.language, size: 19, theme: theme, relativeTo: .body))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .contentShape(.rect)
    }
}

/// Le lemme d'un Shem choisi — `Identifiable` pour que la feuille se repose
/// quand on passe d'un nom à l'autre sans la refermer.
struct NomSelectionne: Identifiable {
    let id: String
    init(_ lemme: String) { id = lemme }
}

/// Une rangée de nom propre.
///
/// Plus dépouillée que celle d'un terme, et c'est le sujet : un Shem n'a ni
/// forme rendue ni famille de formes. Y afficher des colonnes vides ferait
/// croire à une fiche incomplète.
///
/// **Mais l'hébreu y est, à droite, comme pour un terme.** Le nom propre est
/// d'abord un mot hébreu ; la colonne vide le faisait passer pour une simple
/// étiquette française (Gloire, 24/12/26).
/// L'hébreu d'une rangée se replie entre ses mots, jamais dans un mot.
///
/// Le titre a la priorité de mise en page ; un `Text` seul se laisserait
/// alors réduire jusqu'à une lettre par ligne. Les mots, mesurés à leur
/// taille fixe et cachés, donnent à la colonne la largeur de son mot le plus
/// large : c'est son minimum.
private struct WordWrappingHebrew: View {
    let text: String
    let font: Font

    var body: some View {
        WidestWordLayout {
            ZStack {
                ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, word in
                    Text(word).font(font).fixedSize()
                }
            }
            .hidden()
            .accessibilityHidden(true)
            Text(text).font(font)
        }
    }
}

/// Deux enfants : la sonde des mots, cachée, puis le texte.
///
/// Une rangée offre d'abord à l'hébreu une part égale de la place, parfois
/// plus étroite que son mot. Le texte se mesure alors à la largeur du mot, et
/// non à cette part : il s'y repliait lettre par lettre, et la rangée gardait
/// la hauteur de ces lignes fantômes sous un mot écrit sur une seule (#1119).
private struct WidestWordLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let widestWord = subviews[0].sizeThatFits(.unspecified).width
        let width = proposal.width.map { max($0, widestWord) }
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: max(text.width, widestWord), height: text.height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: .zero)
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.minY), anchor: .topTrailing,
            proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    /// La ligne du texte, sur laquelle la rangée aligne le titre et le compte.
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        guard subviews.count == 2 else { return nil }
        return subviews[1].dimensions(in: ProposedViewSize(width: bounds.width, height: nil))[guide]
    }
}

private struct RangeeDeNom: View {
    @Environment(\.ontTheme) private var theme
    let nom: ShemEntry

    var body: some View {
        WordAndScriptRow(count: nom.bodyCount ?? 0) {
            Text(UnbrokenTranscription.display(nom.title))
                .font(ONTUI.hebreu(.ligne))
                .foregroundStyle(ONTColors.name(nom.natures, theme.mode))
        } script: {
            if let hebrew = nom.hebrew {
                WordWrappingHebrew(text: hebrew, font: theme.hebreuDInterface(ONTUI.points(21)))
                    .foregroundStyle(.secondary)
            } else if let greek = nom.greek.first?.form {
                // Un nom que seul le grec écrit (*Klopas*) : son grec à la
                // même place (#1063).
                WordWrappingHebrew(
                    text: greek,
                    font: OriginalScriptFont.font(.greek, size: 19, theme: theme, relativeTo: .body))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
