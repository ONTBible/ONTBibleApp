import ONTKit
import SwiftUI

/// Un bloc de prose du corpus, quel qu'il soit.
///
/// **Partagé par tout ce qui rend de la prose ONT** — la feuille d'un
/// intraduisible, celle d'un Shem, la feuille de prononciation, et depuis le
/// 11 septembre 2026 la page d'une chuqqah. Ces écrans diffèrent par ce qu'ils
/// annoncent autour ; le corps, lui, se rend de la même façon, et le dédoubler
/// ferait diverger les rendus au premier bloc ajouté au domaine.
///
/// ## Pourquoi il a quitté `LexiconFeature`
///
/// Il y était `internal`, donc invisible depuis `ChuqqotFeature`. Trois issues,
/// et deux coûtaient trop cher :
///
/// - **le republier tel quel dans l'onglet Chuqqot** : deux rendus du même
///   texte, qui divergent à la première correction de typographie. C'est
///   exactement ce que le commentaire ci-dessus condamnait déjà entre les deux
///   feuilles du Lexique ;
/// - **faire dépendre `ChuqqotFeature` de `LexiconFeature`** : le `Package.swift`
///   dit pourquoi l'onglet n'a aucune dépendance de feature — « un onglet qui ne
///   sait rien des autres reste un onglet qu'on peut déplacer, replier ou
///   retirer sans les toucher ». Une chuqqah n'a rien à voir avec le lexique ;
/// - **le poser dans `ONTDesignSystem`**, retenu. Le paquet dépend déjà d'ONTKit
///   pour la raison exacte que son propre commentaire donne — « traduire les
///   trois niveaux du texte en typographie est une décision de présentation,
///   pas de domaine ». Un bloc n'est rien d'autre que ça, un cran au-dessus de
///   `ONTTextRenderer`, dont il est désormais voisin de fichier.
///
/// Le déplacement ne change aucun pixel : c'est le même corps, rendu public.
///
/// **La fiche ne rendait que ses paragraphes**, et tout le reste tombait sans
/// rien dire — exactement comme le pipeline jetait les titres avant de les
/// émettre. Deux silences en série : celui qui écrivait la fiche ne pouvait pas
/// savoir lequel des deux l'avait mangée.
///
/// Une fiche porte maintenant trois mouvements — la racine dans les six
/// ruachim, le porteur, les renvois — et sans leurs titres ils arrivent collés
/// en un seul flot.
public struct BlocDeFiche: View {
    @Environment(\.ontTheme) private var theme
    public let block: Block

    /// **Vrai quand le bloc vit dans une feuille pleine et non dans une fiche.**
    ///
    /// Les tailles de titre ci-dessous ont été choisies pour une fiche posée
    /// *dans* une section de formulaire : elles se resserrent pour ne pas
    /// rivaliser avec l'en-tête qui les contient. Dans une feuille qui n'a pas
    /// d'en-tête au-dessus d'elle, le même réglage rend un titre **plus petit
    /// que le corps** — mesuré à l'écran sur la feuille de prononciation, où
    /// « Le cas qui a fait écrire cette feuille » se lisait comme un paragraphe.
    ///
    /// Un drapeau plutôt qu'une seconde vue : les deux rendus partagent tout le
    /// reste, et les dédoubler les ferait diverger à la première correction.
    public var titresPleins = false

    /// **Un init explicite, et non celui que le compilateur donne.**
    ///
    /// L'init par membres d'une `struct` est `internal` : hors du paquet, il
    /// n'existe pas. Depuis que cette vue a deux consommateurs dans deux
    /// bibliothèques — le Lexique et les Chuqqot —, l'omettre rendrait le type
    /// public et inconstructible, ce que le compilateur ne signale qu'au point
    /// d'appel.
    ///
    /// `titresPleins` garde son défaut ici : la fiche est le cas fréquent, la
    /// pleine page l'exception qui se déclare.
    public init(block: Block, titresPleins: Bool = false) {
        self.block = block
        self.titresPleins = titresPleins
    }

    public var body: some View {
        switch block {
        case .paragraph(let nodes):
            Text(ONTTextRenderer.compose(nodes, theme: theme))
                .lineSpacing(4)

        case .heading(let level, let nodes):
            // **Les niveaux se resserrent au lieu de se suivre.** Un `##` de
            // fiche est déjà sous un en-tête de section du formulaire ; lui
            // donner une taille de titre le ferait rivaliser avec « Ce qu'il
            // signifie », qui le contient. Deux tailles suffisent, et la
            // seconde n'est qu'une nuance.
            // **Le style passe par `fond:` et non par `.font()`.** Les deux
            // modificateurs qui étaient ici ne peignaient rien — `compose`
            // peint chaque morceau, et un attribut de morceau passe devant le
            // modificateur du `Text`. L'arbitrage à quatre branches ci-dessus
            // était donc écrit, raisonné, et sans effet : relevé le
            // 10 décembre 2026 en balayant les appelants de `compose`.
            let role: ONTUI.Role = titresPleins
                ? (level <= 2 ? .title3 : .headline)
                : (level <= 2 ? .subheadline : .footnote)
            // Une fiche seulement : une ḥuqqah titre à sa façon, et la feuille
            // de prononciation est un texte suivi.
            let shown = titresPleins ? nodes : EntryHeading.localized(nodes)
            Text(ONTTextRenderer.compose(shown, theme: theme, fond: ONTTextStyle(
                font: ONTUI.fonte(role).weight(.semibold),
                // **`##` en or, `###` à l'encre** : une partie, puis une
                // sous-partie. Les deux étaient dorés et ne différaient que
                // d'un cran de taille, si bien que la hiérarchie du vault ne
                // se voyait pas (Gloire, 16/12/26 : « mes yeux ont besoin
                // d'aide »). La couleur la dit en plus de la taille.
                color: level <= 2 ? theme.accent : theme.ink,
                // Un intraduisible y reste en Literata italique, à la taille
                // du titre (Gloire, 23/12/26).
                termFont: ONTUI.hebrew(matching: role)
            )))
                .padding(.top, titresPleins ? 14 : 6)
                // Un titre est un en-tête pour VoiceOver, sans quoi il se lit
                // comme une phrase de plus dans le flot.
                .accessibilityAddTraits(.isHeader)

        case .list(_, let items) where items.contains(where: { LigneEtiquetee($0) != nil }):
            // **Une liste de « *signe* : explication » se lit en deux
            // colonnes.** La prononciation en est faite, et les rubriques
            // « Prononciation » des fiches aussi : le signe en or à gauche,
            // l'explication alignée à droite. Une ligne sans signe occupe les
            // deux colonnes.
            LabelledExplanations(items: items)

        case .list(_, let items):
            // Le « Voir aussi » est une liste, et c'est le bloc qui devenait le
            // plus illisible collé à la prose.
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("·").foregroundStyle(theme.accent)
                            .font(ONTUI.ligneDeListe)
                        Text(ONTTextRenderer.compose(item, theme: theme))
                    }
                }
            }

        // **Une citation se lit comme dans un livre du corpus** : en retrait,
        // en romain, entre guillemets — et sans la barre, que Gloire a fait
        // ôter des chapitres le 10/12/26. Ici, le 16/12/26, sur une ḥuqqah :
        // « rends les quotes comme dans les livres du corpus, avec l'indente
        // et les « » ». Les guillemets sont posés au rendu quand le texte ne
        // les porte pas déjà ; l'espace qui les tient est insécable, pour
        // qu'un « ne reste jamais seul en bout de ligne.
        case .quote(let nodes):
            Text(Self.entreGuillemets(ONTTextRenderer.compose(nodes, theme: theme)))
                .lineSpacing(4)
                .padding(.leading, 22)

        case .rule:
            Divider()

        // **Un tableau se lit rangée par rangée, de haut en bas.** Il
        // n'arrivait pas jusqu'ici : `blocs_de_prose`, côté pipeline, le
        // recollait en paragraphe à barres verticales — fermé en amont le
        // 16/12/26 (Gloire : « même celui des tableaux »).
        //
        // Pas la grille des chapitres : sur un téléphone, avec le texte
        // agrandi, ses cellules longues débordaient sur la rangée suivante et
        // une troisième colonne sortait de l'écran (vu sur simulateur). Ici,
        // la première cellule titre la rangée ; les autres suivent dessous,
        // nommées par leur en-tête dès qu'il y en a plus d'une.
        //
        // Les versets restent nommés plutôt que laissés à un `default` :
        // l'ajout d'un cas au domaine doit casser ici. Ils ne peuvent pas
        // arriver — la prose de fiche n'en porte pas, la liseuse a sa vue.
        case .table(let entetes, let lignes):
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(lignes.enumerated()), id: \.offset) { rang, ligne in
                    if rang > 0 { Divider() }
                    RangeeDeTableau(entetes: entetes, cellules: ligne)
                }
            }
        case .verses:
            EmptyView()
        }
    }
}

extension BlocDeFiche {
    /// Entoure une citation de « », sauf si elle s'ouvre déjà sur un guillemet.
    static func entreGuillemets(_ texte: AttributedString) -> AttributedString {
        let brut = String(texte.characters).trimmingCharacters(in: .whitespaces)
        guard !brut.hasPrefix("«") else { return texte }
        var sortie = AttributedString("«\u{00A0}")
        sortie += texte
        sortie += AttributedString("\u{00A0}»")
        return sortie
    }
}

/// Une liste de « *signe* : explication », le signe en or.
///
/// **Aux tailles d'accessibilité, le signe passe au-dessus** : à côté de lui, il
/// restait si peu de largeur que « l'allemand » se coupait en son milieu.
private struct LabelledExplanations: View {
    @Environment(\.ontTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let items: [[Inline]]

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize { stacked } else { sideBySide }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                if let line = LigneEtiquetee(item) {
                    VStack(alignment: .leading, spacing: 4) {
                        label(line)
                        explanation(line.explication)
                    }
                } else {
                    explanation(item)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var sideBySide: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                GridRow {
                    if let line = LigneEtiquetee(item) {
                        label(line)
                        explanation(line.explication)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        explanation(item).gridCellColumns(2)
                    }
                }
            }
        }
        // Une rangée de liste propose à la grille une hauteur trop courte, et la
        // grille coupait chaque explication à une ligne (#1131).
        .fixedSize(horizontal: false, vertical: true)
    }

    private func label(_ line: LigneEtiquetee) -> some View {
        Text(ONTTextRenderer.compose(line.etiquette, theme: theme, fond: ONTTextStyle(
            font: theme.type.corpus.font.weight(.semibold), color: theme.accent,
            termFont: theme.type.term.font
        )))
    }

    private func explanation(_ nodes: [Inline]) -> some View {
        Text(ONTTextRenderer.compose(nodes, theme: theme)).lineSpacing(4)
    }
}

/// Un élément de liste de la forme « *signe* : explication ».
struct LigneEtiquetee: Equatable {
    let etiquette: [Inline]
    let explication: [Inline]

    /// `nil` quand l'élément ne s'ouvre pas sur un italique suivi de « : ».
    init?(_ item: [Inline]) {
        guard item.count >= 2,
            case .emphasis(let signe) = item[0],
            case .text(let suite) = item[1]
        else { return nil }
        let apresLeSigne = suite.drop { $0 == " " || $0 == "\u{00A0}" || $0 == "\u{202F}" }
        guard apresLeSigne.first == ":" else { return nil }
        // Seulement les espaces de tête : celle de fin sépare du nœud suivant
        // (« un *a* très bref » se lisait « una »).
        let reste = String(apresLeSigne.dropFirst().drop { $0 == " " || $0 == "\u{00A0}" })
        etiquette = [.emphasis(signe)]
        explication = (reste.isEmpty ? [] : [.text(reste)]) + item.dropFirst(2)
    }
}

/// Une rangée de tableau, posée en hauteur. Voir le cas `.table` de
/// `BlocDeFiche`.
private struct RangeeDeTableau: View {
    @Environment(\.ontTheme) private var theme

    let entetes: [[Inline]]
    let cellules: [[Inline]]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let titre = cellules.first {
                Text(ONTTextRenderer.compose(titre, theme: theme)).fontWeight(.semibold)
            }
            ForEach(Array(cellules.dropFirst().enumerated()), id: \.offset) { rang, cellule in
                VStack(alignment: .leading, spacing: 2) {
                    // Deux colonnes : la seconde se comprend seule. Au-delà,
                    // chaque valeur dit à quelle colonne elle répond.
                    if cellules.count > 2, rang + 1 < entetes.count {
                        Text(ONTTextRenderer.compose(entetes[rang + 1], theme: theme))
                            .font(ONTUI.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(ONTTextRenderer.compose(cellule, theme: theme))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}
