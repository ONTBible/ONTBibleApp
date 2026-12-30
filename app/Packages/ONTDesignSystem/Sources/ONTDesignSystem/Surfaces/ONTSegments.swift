import SwiftUI

/// Un second choix, combinable avec celui d'`ONTSegments` — la langue du
/// Lexique. Le premier rang est l'absence de choix (« Toutes ») : la pastille
/// ne le dit pas.
public struct ONTSegmentGroup {
    public let title: String
    public let labels: [String]
    public let selection: Binding<Int>

    public init(title: String, labels: [String], selection: Binding<Int>) {
        self.title = title
        self.labels = labels
        self.selection = selection
    }

    var chosenLabel: String? {
        let index = selection.wrappedValue
        return index > 0 && labels.indices.contains(index) ? labels[index] : nil
    }
}

/// Des choix réunis sous un titre dans la feuille — « Noms » au-dessus de
/// Shemot, Personnes, Lieux (#1109).
public struct ONTSegmentSection<Value: Hashable> {
    let title: String?
    let segments: [(valeur: Value, libelle: String)]

    public init(title: String?, segments: [(Value, String)]) {
        self.title = title
        self.segments = segments.map { (valeur: $0.0, libelle: $0.1) }
    }
}

/// **Redessine une feuille après un choix.** Sur le Mac, `ontFeuille` garde le
/// contenu capturé à l'ouverture : la sélection change, mais la coche restait
/// sur l'ancienne ligne tant que la feuille était ouverte (#1148).
private struct RedrawingOnPick<Content: View>: View {
    @ViewBuilder let content: (_ redraw: @escaping () -> Void) -> Content
    @State private var picks = 0

    var body: some View {
        // Lu pour que ce corps dépende du compteur.
        _ = picks
        return content { picks += 1 }
    }
}

/// Un choix entre quelques portées, dans les couleurs du thème.
///
/// ## Pourquoi pas `.pickerStyle(.segmented)`
///
/// Le segmenté d'iOS ne se teinte pas. Il prend le gris du système et le garde,
/// quel que soit `tint` : sur la nuit aubergine, il pose un rectangle neutre au
/// milieu d'un écran chaud, et c'est le dernier morceau de l'app qui trahissait
/// encore le thème. On le refait donc, en trois vues.
///
/// ## Ce qu'on garde du modèle d'Apple
///
/// La glissière : le fond du segment choisi se **déplace** d'un segment à
/// l'autre au lieu d'apparaître. C'est ce qui distingue un choix parmi peu d'un
/// simple bouton, et `matchedGeometryEffect` le rend sans qu'on calcule rien.
///
/// Et l'accessibilité : chaque segment est un vrai bouton, marqué sélectionné
/// pour celui qui l'est. VoiceOver annonce donc « Dans le texte, sélectionné »
/// comme il le ferait du contrôle d'Apple.
public struct ONTSegments<Valeur: Hashable>: View {
    /// Voir `ONTMouvement.avec` : ce qui bouge se tait quand le système
    /// le demande.
    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    @Environment(\.ontTheme) private var theme
    @Namespace private var glissiere
    private var spacing = ONTSpacing()

    private let sections: [ONTSegmentSection<Valeur>]
    private var segments: [(valeur: Valeur, libelle: String)] { sections.flatMap(\.segments) }
    @Binding private var selection: Valeur
    private let title: String
    private let secondary: [ONTSegmentGroup]
    @State private var choosing = false

    /// `title` nomme le filtre replié : VoiceOver lit « Filtre, Tout », et la
    /// feuille des choix le porte en titre.
    ///
    /// `secondary` ajoute d'autres choix, combinables avec le premier — la
    /// langue et le thème du Lexique (#1063, #1064, #1109). Ils vivent dans la
    /// feuille, sous le premier, et la pastille les dit tous :
    /// « Verbes · Grec · Parole ».
    public init(
        selection: Binding<Valeur>, segments: [(Valeur, String)],
        title: String = String(localized: "Filtre")
    ) {
        self.init(
            selection: selection, sections: [ONTSegmentSection(title: nil, segments: segments)],
            title: title)
    }

    public init(
        selection: Binding<Valeur>, sections: [ONTSegmentSection<Valeur>],
        title: String = String(localized: "Filtre"),
        secondary: [ONTSegmentGroup] = []
    ) {
        self._selection = selection
        self.sections = sections
        self.title = title
        self.secondary = secondary
    }

    public var body: some View {
        // ## Ce qui ne tient pas se replie en une pastille
        //
        // La rangée tronquait d'abord ses libellés (« V », « T », « S » au
        // premier cran d'accessibilité), puis elle a défilé. Le défilement
        // coupait encore au bord, sans rien qui dise qu'il y avait une suite.
        // Dès XXL, « Vocabulaire fix » et un Shemot invisible ; à la plus
        // grande taille, un segment et demi (#1066, toutes les langues).
        // Et les choix vont passer à six ou plus (#1064, #1063).
        //
        // Replié, le filtre montre le choix entier et ouvre une feuille où
        // chaque choix tient sur sa rangée, aussi long soit-il.
        //
        // **Pourquoi pas le `Menu` du système**, essayé d'abord : à la plus
        // grande taille, sa liste mesure 874 points dans un cadre de 520 et ne
        // défile pas. Shemot y était présent et hors d'atteinte, sans rien qui
        // le signale. Une feuille est une liste ordinaire : elle défile.
        //
        // `ViewThatFits` essaie la rangée d'abord, puis la même aux marges
        // resserrées, et ne replie qu'en dernier.
        //
        // **Il ne mesure pas la rangée elle-même**, mais une sonde : les mêmes
        // libellés, tous en gras, aux mêmes marges, sans boutons ni ressorts.
        // Mesuré sur un iPhone de 402 points le 25 décembre 2026 : à la taille
        // par défaut, la portée de la Recherche demande 335 points pour 326 —
        // l'ancienne rangée défilait déjà, « Partout » rogné de quelques
        // points ; resserrée, elle tient. Les quatre filtres du Lexique en
        // demandent 400 pour 350 : ils se replient dès la taille par défaut,
        // là où l'ancienne coupait « She… ».
        //
        // **Avec un second choix, toujours replié** : une rangée ne montrerait
        // que le premier, et le second n'aurait nulle part où vivre.
        Group {
            if secondary.isEmpty {
                ViewThatFits(in: .horizontal) {
                    fitted(padding: spacing.m)
                    fitted(padding: spacing.s)
                    collapsed
                }
            } else {
                collapsed
            }
        }
        .ontFeuille(presentee: $choosing, titre: title) {
            RedrawingOnPick { redraw in choices(didPick: redraw) }
        }
    }

    private var selectedLabel: String {
        let primary = segments.first { $0.valeur == selection }?.libelle ?? ""
        return ([primary] + secondary.compactMap(\.chosenLabel))
            .joined(separator: " · ")  // ne se traduit pas : séparateur
    }

    private func choose(_ valeur: Valeur) {
        ONTHaptique.cran()
        ONTMouvement.avec(reduireLeMouvement, ONTMouvement.ressort) { selection = valeur }
    }

    /// Le filtre replié : une seule pastille, le choix et le signe d'une liste.
    ///
    /// Le chevron est **dans** la pastille, aux couleurs du segment choisi,
    /// dont le contraste est déjà éprouvé dans les quatre thèmes. Posé à côté
    /// en encre pâle, il ne se verrait pas sur la nuit ou le mystique.
    private var collapsed: some View {
        Button { choosing = true } label: {
            HStack(spacing: spacing.s) {
                // Plusieurs lignes au besoin : le choix se lit toujours en
                // entier, même à la plus grande taille.
                Text(selectedLabel)
                    .font(ONTUI.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(ONTUI.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(ONTColors.onBrand(theme.mode))
            .padding(.horizontal, spacing.m)
            .padding(.vertical, spacing.s)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(ONTColors.brandInk(theme.mode))
            )
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.ontPresse)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(title)
        .accessibilityValue(selectedLabel)
    }

    /// La feuille des choix : une rangée par choix, la coche sur le retenu.
    private func choices(didPick: @escaping () -> Void) -> some View {
        let list = List {
            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                Section {
                    ForEach(section.segments, id: \.valeur) { segment in
                        choiceRow(segment.libelle, chosen: segment.valeur == selection) {
                            choose(segment.valeur)
                            didPick()
                            // Avec un second choix, la feuille reste ouverte : on
                            // compose « Verbes » puis « Grec » sans la rouvrir.
                            if secondary.isEmpty { choosing = false }
                        }
                    }
                } header: {
                    if let title = section.title { Text(title).font(ONTUI.enteteDeListe) }
                }
            }
            ForEach(secondary, id: \.title) { group in
                Section(header: Text(group.title).font(ONTUI.enteteDeListe)) {
                    ForEach(Array(group.labels.enumerated()), id: \.offset) { index, label in
                        choiceRow(label, chosen: index == group.selection.wrappedValue) {
                            ONTHaptique.cran()
                            group.selection.wrappedValue = index
                            didPick()
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ONTColors.background(theme.mode))
        // La présentation capture le thème plus haut : le reposer au plus
        // près, comme les autres feuilles (voir `ChapterView`).
        .ontTheme(theme)
        #if os(iOS)
            return NavigationStack {
                list
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        // Avec un second choix, la feuille ne se ferme plus au
                        // toucher : un bouton nommé la referme, plutôt qu'un
                        // glissement que rien ne signale.
                        if !secondary.isEmpty {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(String(localized: "Fermer")) { choosing = false }
                            }
                        }
                    }
            }
        #else
            return list
        #endif
    }

    private func choiceRow(_ label: String, chosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label)
                    .font(ONTUI.body.weight(chosen ? .semibold : .regular))
                    .foregroundStyle(ONTColors.ink(theme.mode))
                Spacer(minLength: spacing.s)
                if chosen {
                    Image(systemName: "checkmark")
                        .font(ONTUI.body.weight(.semibold))
                        .foregroundStyle(ONTColors.brandInk(theme.mode))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .listRowBackground(ONTColors.surface(theme.mode))
    }

    /// La rangée, posée sur la sonde qui décide si elle tient.
    ///
    /// La sonde prend la largeur proposée (`maxWidth: .infinity`) une fois
    /// choisie : la rangée s'étale alors sur toute la ligne.
    private func fitted(padding horizontal: CGFloat) -> some View {
        widthProbe(padding: horizontal)
            .frame(maxWidth: .infinity)
            .hidden()
            .accessibilityHidden(true)
            .overlay { framed(rangee(padding: horizontal)) }
    }

    /// Ce que la rangée occupe au plus : chaque libellé en gras, puisque
    /// n'importe lequel peut être le choisi. Sans quoi changer de choix
    /// pourrait faire basculer la rangée en pastille sous le doigt.
    private func widthProbe(padding horizontal: CGFloat) -> some View {
        framed(
            HStack(spacing: 0) {
                ForEach(segments, id: \.valeur) { segment in
                    Text(segment.libelle)
                        .font(ONTUI.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, horizontal)
                        .padding(.vertical, spacing.s)
                        .fixedSize()
                }
            })
    }

    private func framed(_ row: some View) -> some View {
        row
            .padding(3)
            .background(Capsule().fill(ONTColors.surface(theme.mode)))
            .overlay(Capsule().strokeBorder(ONTColors.separator(theme.mode)))
    }

    /// La rangée des segments, quand elle tient en entier.
    @ViewBuilder
    private func rangee(padding horizontal: CGFloat) -> some View {
        // ## Une ligne, chaque mot à sa largeur
        //
        // Une ligne, toujours — on a essayé d'empiler un segment par ligne
        // (#35), et le contrôle prenait trois fois la hauteur pour dire la
        // même chose. Quand la ligne ne tient pas, c'est la pastille qui prend
        // le relais : la rangée ne se montre donc que lorsque tous ses
        // libellés tiennent en entier.
        HStack(spacing: 0) {
            ForEach(Array(segments.enumerated()), id: \.element.valeur) { rang, segment in
                let choisi = segment.valeur == selection
                Button {
                    // Le ressort de la maison : la capsule du choisi glisse et
                    // se pose avec le rebond, comme tout ce qui bouge ici.
                    ONTHaptique.cran()
                    ONTMouvement.avec(reduireLeMouvement, ONTMouvement.ressort) {
                        selection = segment.valeur
                    }
                } label: {
                    Text(segment.libelle)
                        .font(ONTUI.subheadline.weight(choisi ? .semibold : .regular))
                        .foregroundStyle(
                            choisi ? ONTColors.onBrand(theme.mode) : ONTColors.inkSoft(theme.mode)
                        )
                        .lineLimit(1)
                        // Une marge de part et d'autre : sans elle, deux
                        // libellés voisins se touchent et se lisent comme un
                        // seul mot.
                        .padding(.horizontal, horizontal)
                        .padding(.vertical, spacing.s)
                        // ## Personne ne réclame l'infini
                        //
                        // Donner `maxWidth: .infinity` aux segments les force à
                        // se partager la place en parts fixes : le libellé le
                        // plus long se tronquerait alors même quand la ligne
                        // entière tiendrait. Chacun prend la largeur de son mot,
                        // et c'est l'**espace restant** qui se répartit.
                        .fixedSize(horizontal: true, vertical: false)
                        .background {
                            if choisi {
                                Capsule()
                                    .fill(ONTColors.brandInk(theme.mode))
                                    .matchedGeometryEffect(id: "choisi", in: glissiere)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choisi ? [.isButton, .isSelected] : .isButton)
                .buttonStyle(.ontPresse)

                if rang < segments.count - 1 {
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

extension View {
    /// **Un `ONTSegments` posé dans une `List`, sans carte autour.**
    ///
    /// Une rangée de liste reçoit un fond et des séparateurs ; un en-tête de
    /// section, une marge et une casse à lui. La capsule porte déjà son propre
    /// fond et sa bordure : enfermée dans la carte d'une rangée, elle devenait
    /// une boîte dans une boîte (Recherche, 16/12/26 — Gloire : « visuellement
    /// cassé, je veux le même rendu clean que dans le lexique »). Un seul
    /// modificateur pour toutes les listes, en rangée comme en en-tête, afin
    /// que les filtres ne divergent plus d'un écran à l'autre.
    public func ontSegmentsDeListe() -> some View {
        self
            .padding(.vertical, 6)
            .textCase(nil)
            .listRowInsets(.init(top: 0, leading: 16, bottom: 0, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// **« Aucun résultat », posé dans la liste, sous ses filtres.**
///
/// En surimpression, `ContentUnavailableView` se centrait sur tout l'écran,
/// sans voir l'en-tête ni les filtres qui en occupent le haut : clavier
/// ouvert, le centre remontait et la loupe venait se cogner contre les
/// segments du Lexique (Gloire, capture du 21/12/26). Rangé comme une rangée
/// de la liste, il se place après ce qui le précède et ne chevauche rien.
public struct ONTEtatVideDeRecherche: View {
    let texte: String

    public init(texte: String) { self.texte = texte }

    public var body: some View {
        ContentUnavailableView.search(text: texte)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
    }
}

