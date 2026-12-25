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
    @State private var selected: LemmaSelection?
    @State private var nomChoisi: NomSelectionne?
    @State private var feuilleOuverte = false

    public init() {}

    public var body: some View {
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
                        segments: LexiconModel.Scope.allCases.map { ($0, $0.label) }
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
                if nombreDEntrees == 0 {
                    Section { ONTEtatVideDeRecherche(texte: search) }
                }

                // **Une section par lettre**, et non une seule liste plate.
                //
                // Le rail a besoin d'une cible pour chaque lettre, et les
                // en-têtes de section en font une que `scrollTo` sait viser.
                // Ils rendent en prime l'index lisible à VoiceOver, qui
                // parcourt les sections — ce que le rail, lui, ne peut pas
                // offrir à un doigt glissé.
                if scope.montreLesNoms {
                    // **Les Shemot ne passent pas par le même rang.**
                    //
                    // Un Shem n'est pas une entrée de glossaire : pas de forme
                    // rendue, pas d'hébreu de lemme, pas de familles de formes.
                    // Fabriquer une `GlossaryEntry` à partir de lui pour
                    // réutiliser la rangée mentirait sur le type, et le
                    // mensonge se paierait à la première colonne qu'on ajoute.
                    //
                    // Mais les **sections par lettre** sont les mêmes : c'est
                    // elles que le rail vise, et sans elles il disparaît.
                    ForEach(Array(tranchesDeNoms.enumerated()), id: \.element.id) {
                        rangDeTranche, tranche in
                        Section {
                            ForEach(Array(tranche.entrees.enumerated()), id: \.element.id) {
                                rang, nom in
                                Button {
                                    nomChoisi = NomSelectionne(nom.lemma)
                                } label: {
                                    RangeeDeNom(nom: nom)
                                        .contentShape(.rect)
                                        .ontCarteDeLigne()
                                }
                                .buttonStyle(.ontLigne)
                                .ontLigneDeCarte()
                                .ontApparition(rang + 2)
                            }
                        } header: {
                            Text(tranche.lettre)
                                .font(ONTUI.footnote.weight(.semibold))
                                .foregroundStyle(theme.accent)
                                .accessibilityAddTraits(.isHeader)
                                // **Une lettre de tranche est un en-tête, pas
                                // une rangée** — et c'est pour ça qu'elle avait
                                // été oubliée deux fois : on pose l'apparition
                                // sur ce qu'on voit comme une ligne.
                                //
                                // Son rang est celui de sa tranche : avec deux
                                // lettres à l'écran, ==les donner au même rang
                                // les ferait partir ensemble== et l'ordre de
                                // lecture disparaîtrait.
                                .ontApparition(rangDeTranche + 2)
                        }
                        .id(tranche.lettre)
                    }
                } else if scope == .all {
                    // **« Tout » est tout le lexique, noms propres compris.**
                    // Il ne montrait que les termes : « Shaʾul » répondait
                    // sous Shemot et « aucun résultat » sous Tout (vidéo de
                    // Gloire, 17/12/26 : « ce n'est pas cohérent »). Chaque
                    // rangée garde sa forme et ouvre sa propre fiche.
                    ForEach(Array(tranchesMelees.enumerated()), id: \.element.id) {
                        rangDeTranche, tranche in
                        Section {
                            ForEach(Array(tranche.entrees.enumerated()), id: \.element.id) {
                                rang, entree in
                                Button {
                                    switch entree {
                                    case .terme(let entry): selected = LemmaSelection(entry.lemma)
                                    case .nom(let nom): nomChoisi = NomSelectionne(nom.lemma)
                                    }
                                } label: {
                                    Group {
                                        switch entree {
                                        case .terme(let entry): EntryRow(entry: entry)
                                        case .nom(let nom): RangeeDeNom(nom: nom)
                                        }
                                    }
                                    .contentShape(.rect)
                                    .ontCarteDeLigne()
                                }
                                .buttonStyle(.ontLigne)
                                .ontLigneDeCarte()
                                .ontApparition(rang + 2)
                            }
                        } header: {
                            Text(tranche.lettre)
                                .font(ONTUI.footnote.weight(.semibold))
                                .foregroundStyle(theme.accent)
                                .ontApparition(rangDeTranche + 2)
                                .accessibilityAddTraits(.isHeader)
                        }
                        .id(tranche.lettre)
                    }
                } else {
                ForEach(Array(tranches.enumerated()), id: \.element.id) {
                    rangDeTranche, tranche in
                    Section {
                        ForEach(Array(tranche.entrees.enumerated()), id: \.element.id) { rang, entry in
                            Button {
                                selected = LemmaSelection(entry.lemma)
                            } label: {
                                EntryRow(entry: entry)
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
                            .ontLigneDeCarte()
                            .ontApparition(rang + 2)
                        }
                    } header: {
                        Text(tranche.lettre)
                            .font(ONTUI.footnote.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .ontApparition(rangDeTranche + 2)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .id(tranche.lettre)
                }
                }
            }
            .ontListeDIndex()
            // **La liste recule pour le rail.**
            //
            // Sans ça les compteurs de la colonne de droite viennent toucher
            // les lettres — relevé à l'écran : « 214 » à deux points du « D ».
            // Le rail se pose *par-dessus* la liste ; c'est donc à la liste de
            // lui céder la place, pas au rail de se serrer.
            .safeAreaPadding(.trailing, railVisible ? 20 : 0)
            // **Le rail ne paraît qu'à la liste entière.**
            //
            // Sur un résultat de recherche il mentirait : ses lettres
            // porteraient sur le lexique complet, la liste sur autre chose.
            // Et sous vingt entrées il ne sert à rien — le pouce en fait
            // autant en défilant.
            .overlay(alignment: .trailing) {
                if railVisible {
                    ONTRailDeLettres(lettres: lettresDuRail) { lettre in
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
            .ontFeuille(presentee: $feuilleOuverte, titre: String(localized: "Prononciation"), paliers: .pleine) {
                FeuilleDePrononciationView(feuille: model.prononciation)
            }
            }
        }
        .ontColumn()
    }

    private var filtered: [GlossaryEntry] {
        model.filtered(scope: scope, search: search)
    }

    /// Le rail ne paraît qu'à la liste entière, et seulement si elle est assez
    /// longue pour qu'un pouce y gagne quelque chose.
    ///
    /// Sur un résultat de recherche il mentirait : ses lettres porteraient sur
    /// le lexique complet, la liste sur autre chose.
    private var railVisible: Bool {
        return search.isEmpty && lettresDuRail.count > 1 && nombreDEntrees >= 20
    }

    /// Les entrées découpées par lettre, dans l'ordre où le modèle les rend.
    /// Les noms propres que la recherche laisse passer — vides hors du bascule
    /// des Shemot, pour que rien ne se calcule quand rien ne s'affiche.
    private var nomsFiltres: [ShemEntry] {
        scope.montreLesNoms || scope == .all ? model.nomsFiltres(search: search) : []
    }

    /// Ce que la liste montre, quel que soit le filtre.
    private var nombreDEntrees: Int {
        if scope.montreLesNoms { return nomsFiltres.count }
        if scope == .all { return filtered.count + nomsFiltres.count }
        return filtered.count
    }

    /// Termes et noms propres mêlés, pour « Tout ». L'index ne trie pas : il
    /// découpe une liste déjà triée. On range donc par lettre — la même
    /// fonction que le rail —, puis par titre replié, sans accents ni signes.
    private var tranchesMelees: [TrancheAlphabetique<EntreeDuLexique>] {
        let melees = filtered.map(EntreeDuLexique.terme) + nomsFiltres.map(EntreeDuLexique.nom)
        let triees = melees.sorted { a, b in
            let (la, lb) = (IndexAlphabetique.lettre(de: a.titre), IndexAlphabetique.lettre(de: b.titre))
            if la != lb { return la == "#" ? false : (lb == "#" ? true : la < lb) }
            return a.cleDeTri < b.cleDeTri
        }
        return IndexAlphabetique.trancher(triees) { $0.titre }
    }

    private var tranches: [TrancheAlphabetique<GlossaryEntry>] {
        IndexAlphabetique.trancher(filtered) { $0.title }
    }

    /// Les noms propres découpés par lettre, **par le même découpeur**.
    ///
    /// Ils l'étaient d'abord en liste plate, et le rail disparaissait sous le
    /// bascule des Shemot : il n'avait plus de cible à viser. Or c'est là qu'il
    /// sert le plus — deux cent soixante-treize noms contre soixante et un
    /// termes.
    private var tranchesDeNoms: [TrancheAlphabetique<ShemEntry>] {
        IndexAlphabetique.trancher(nomsFiltres) { $0.title }
    }

    /// Les lettres que le rail propose — celles de la liste **affichée**.
    ///
    /// Sans ça il porterait les lettres des termes pendant qu'on parcourt les
    /// noms : des cibles qui n'existent pas, et un saut qui ne saute nulle
    /// part.
    private var lettresDuRail: [String] {
        if scope.montreLesNoms { return tranchesDeNoms.map(\.lettre) }
        if scope == .all { return tranchesMelees.map(\.lettre) }
        return tranches.map(\.lettre)
    }
}

/// Une rangée de « Tout » : un terme ou un nom propre.
private enum EntreeDuLexique: Identifiable, Sendable {
    case terme(GlossaryEntry)
    case nom(ShemEntry)

    var id: String {
        switch self {
        case .terme(let entry): "terme:" + entry.lemma
        case .nom(let nom): "nom:" + nom.lemma
        }
    }

    var titre: String {
        switch self {
        case .terme(let entry): entry.title
        case .nom(let nom): nom.title
        }
    }

    /// Le titre replié comme pour la recherche — sans casse, sans accents,
    /// sans demi-anneaux, ə valant e —, puis sans signes.
    var cleDeTri: String {
        SearchEngine.fold(titre)
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
    }
}

private struct EntryRow: View {
    @Environment(\.ontTheme) private var theme

    let entry: GlossaryEntry

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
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
            // Le titre passe avant l'hébreu, qui se replie entre ses mots
            // (WordWrappingHebrew) : sans quoi une transcription insécable
            // plus large que sa colonne se fait couper de force avant « ） »
            // (tirʿatim en japonais, 24/12/26).
            .layoutPriority(1)

            Spacer(minLength: 8)

            if let hebrew = entry.hebrew {
                WordWrappingHebrew(text: hebrew, font: theme.hebreuDInterface(ONTUI.points(21)))
                    .foregroundStyle(.secondary)
            }

            if entry.count > 0 {
                Text("\(entry.count)")
                    .font(ONTUI.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .frame(minWidth: 28, alignment: .trailing)
            }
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
        ZStack(alignment: .trailing) {
            ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, word in
                Text(word).font(font).fixedSize().hidden().accessibilityHidden(true)
            }
            Text(text).font(font)
        }
    }
}

private struct RangeeDeNom: View {
    @Environment(\.ontTheme) private var theme
    let nom: ShemEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(UnbrokenTranscription.display(nom.title))
                .font(ONTUI.hebreu(.ligne))
                .foregroundStyle(ONTColors.shem(theme.mode))
                .layoutPriority(1)  // même raison que dans EntryRow
            Spacer(minLength: 8)
            if let hebrew = nom.hebrew {
                WordWrappingHebrew(text: hebrew, font: theme.hebreuDInterface(ONTUI.points(21)))
                    .foregroundStyle(.secondary)
            }
            // Le compte des passages, dans la même colonne que celui d'un
            // terme : sans lui, l'hébreu d'un nom ne s'alignerait pas sur
            // celui des termes.
            if let passages = nom.bodyCount, passages > 0 {
                Text("\(passages)")
                    .font(ONTUI.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .frame(minWidth: 28, alignment: .trailing)
            }
        }
    }
}
