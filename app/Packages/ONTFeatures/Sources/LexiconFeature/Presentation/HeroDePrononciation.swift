import ONTDesignSystem
import ONTKit
import SwiftUI

/// **Le bloc qui ouvre la feuille de prononciation**, en tête du Lexique.
///
/// ## Ce qu'il répare
///
/// Le corpus écrit `chokhmah`, `malʾakh`, `Chanokh` — et rien dans la graphie
/// n'avertit le lecteur quand il se trompe. L'auteur lui-même prononçait
/// *Chanokh* « cha-no-q » : les deux consonnes fausses, et aucun signe pour le
/// lui dire. Une translittération sans diacritiques est faite pour **remonter à
/// la lettre**, jamais pour guider la bouche.
///
/// ## Pourquoi un bloc et non une ligne de plus
///
/// Le Lexique est une liste de trois cent trente-quatre entrées. Une ligne de
/// plus s'y noierait, et personne ne la toucherait jamais — alors que c'est ce
/// qu'il faut lire **avant** la première fiche.
///
/// Le rapport de un à trois vient de Gloire, et il est juste : au carré, le
/// bloc pèse comme une carte de contenu et concurrence la liste ; à un tiers de
/// sa largeur, il se lit comme un en-tête et laisse la liste commencer.
///
/// ## L'or, et pas le fond des cartes
///
/// Il porte l'aplat de marque des boutons de connexion — `brandInk` avec
/// `onBrandAccent` dessus. C'est le seul autre endroit de l'app où la marque
/// s'affirme en aplat, et c'est voulu : les deux disent « ceci n'est pas du
/// corpus, c'est l'app qui te parle ».
struct HeroDePrononciation: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    // **La forme vit dans `ONTHero`, le sens reste ici.**
    //
    // Ce qui est propre à ce hero — son libellé, ce qu'il ouvre, ce qu'un
    // lecteur d'écran en dit — ne se factorise pas. Le reste, si : il était
    // recopié de travers dans l'onglet Bible, avec onze propriétés
    // différentes dont aucune n'était une décision.
    var body: some View {
        Group {
            // En très gros texte, le hero entier prenait la moitié de l'écran
            // et ne laissait voir aucun mot du lexique (#1119).
            if typeSize.isAccessibilitySize {
                ONTHero("Prononciation", icone: "waveform", action: action)
            } else {
                ONTHero(
                    "Comment ça se prononce",
                    sousTitre: "Les sons que le français n'a pas",
                    icone: "waveform",
                    action: action
                )
            }
        }
        .accessibilityLabel("Comment se prononce ce qui est écrit")
        .accessibilityHint("Ouvre la feuille de prononciation")
    }
}


/// La feuille elle-même — le texte du vault, mis en page comme une page de
/// lecture.
///
/// ## Ce qu'elle ne fait pas
///
/// Elle ne **compose** rien. Le titre, les sections et les exemples viennent de
/// `lexique/prononciation.md` ; l'app les affiche et s'arrête là. Écrire ici
/// une explication de la prononciation en ferait une seconde source, qui
/// divergerait du vault à la première correction.
///
/// ## Ce qu'elle fait de la forme
///
/// Elle était une `List` à une section : une carte plus sombre posée dans la
/// feuille, un trait sous chaque paragraphe, et aucun titre. Gloire, le
/// 23/12/26, sur l'iPhone : « totalement nul ». La prose va désormais
/// directement sur le fond, sous le titre du vault. Et chaque son, que le vault
/// titre `### ř — ר`, devient une **tuile** : la lettre en grand, son signe,
/// puis le geste. La structure vient du texte lui-même, pas d'une liste tenue
/// ici.
struct FeuilleDePrononciationView: View {
    @Environment(\.ontTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    /// Posé quand la présentation a déjà sa croix (la carte du Mac) — voir
    /// `ONTFermeture`. Comme `TermSheet`, la feuille ne pose son « Fermer »
    /// qu'en son absence.
    @Environment(\.ontFermer) private var fermer
    private var spacing = ONTSpacing()

    let feuille: FeuilleDePrononciation?

    init(feuille: FeuilleDePrononciation?) {
        self.feuille = feuille
    }

    var body: some View {
        // La barre porte le « Fermer » des autres fiches, et décolle le titre
        // du haut de la feuille.
        NavigationStack {
            page
                .toolbar {
                    if fermer == nil {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Fermer") { dismiss() }
                        }
                    }
                }
        }
    }

    private var page: some View {
        Group {
            if let feuille {
                ScrollView {
                    VStack(alignment: .leading, spacing: spacing.m) {
                        Text(feuille.titre)
                            .font(ONTUI.title.weight(.bold))
                            .foregroundStyle(theme.ink)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.bottom, spacing.s)

                        ForEach(Array(MorceauDeFeuille.decouper(feuille.blocs).enumerated()), id: \.offset) { _, morceau in
                            switch morceau {
                            case .bloc(let bloc):
                                BlocDeFiche(block: bloc, titresPleins: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            case .son(let son):
                                TuileDeSon(son: son)
                            }
                        }
                    }
                    .padding(.horizontal, spacing.page)
                    .padding(.top, spacing.l)
                    .padding(.bottom, spacing.xxl)
                    .frame(maxWidth: 720, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            } else {
                // **L'attente se dit.** Un écran vide et muet se lit comme une
                // panne, et le lecteur relance l'app pour rien.
                VStack(alignment: .leading, spacing: spacing.s) {
                    Text("Pas encore écrite")
                        .font(ONTUI.headline)
                        .foregroundStyle(theme.ink)
                    Text("Cette feuille expliquera comment se prononce ce qui est écrit.")
                        .font(ONTUI.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(spacing.page)
            }
        }
        .ontScreen()
    }
}

/// Un morceau de la feuille : un bloc de prose, ou un son et son geste.
enum MorceauDeFeuille: Equatable {
    case bloc(Block)
    case son(SonDeFeuille)

    /// Regroupe sous chaque titre de son les blocs qui le suivent, jusqu'au
    /// titre suivant, quel que soit son niveau.
    static func decouper(_ blocs: [Block]) -> [MorceauDeFeuille] {
        var morceaux: [MorceauDeFeuille] = []
        for bloc in blocs {
            if case .heading(let niveau, let nodes) = bloc {
                if niveau >= 3, let son = SonDeFeuille(titre: nodes.plainText(level3: true)) {
                    morceaux.append(.son(son))
                } else {
                    morceaux.append(.bloc(bloc))
                }
                continue
            }
            if case .son(var son) = morceaux.last {
                son.corps.append(bloc)
                morceaux[morceaux.count - 1] = .son(son)
            } else {
                morceaux.append(.bloc(bloc))
            }
        }
        return morceaux
    }
}

/// Un son tel que le vault le titre : `ř — ר`, ou `kh — כ sans point`.
struct SonDeFeuille: Equatable {
    let signe: String
    let lettre: String
    let precision: String
    var corps: [Block] = []

    /// `nil` quand le titre n'a pas la forme « signe — lettre hébraïque » :
    /// il reste alors un titre ordinaire.
    init?(titre: String) {
        let parties = titre.components(separatedBy: " — ")
        guard parties.count == 2 else { return nil }
        let signe = parties[0].trimmingCharacters(in: .whitespaces)
        let droite = parties[1].trimmingCharacters(in: .whitespaces)
        let lettre = String(droite.prefix { Self.estHebreu($0) })
        guard !signe.isEmpty, !lettre.isEmpty else { return nil }
        self.signe = signe
        self.lettre = lettre
        self.precision = String(droite.dropFirst(lettre.count)).trimmingCharacters(in: .whitespaces)
    }

    private static func estHebreu(_ caractere: Character) -> Bool {
        caractere.unicodeScalars.allSatisfy { (0x0590...0x05FF).contains($0.value) }
    }
}

/// La tuile d'un son : la lettre et son signe en tête, le geste dessous.
///
/// L'en-tête est une rangée et non une colonne à gauche du texte : avec le
/// texte agrandi, une colonne fixe aurait étranglé le geste, qui est ce qu'on
/// vient lire.
private struct TuileDeSon: View {
    @Environment(\.ontTheme) private var theme
    private var spacing = ONTSpacing()

    let son: SonDeFeuille

    init(son: SonDeFeuille) {
        self.son = son
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing.s) {
            // **Une lettre tient à côté de son signe ; un mot entier, pas
            // toujours.** Depuis que la feuille décompose des mots
            // (« bə-řéʾshīth — בְּרֵאשִׁית »), la rangée déborde en grand texte :
            // elle passe alors en colonne, le mot au-dessus de sa lecture.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: spacing.m) {
                    lettre
                    signe
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: spacing.xs) {
                    lettre
                    signe
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            ForEach(Array(son.corps.enumerated()), id: \.offset) { _, bloc in
                BlocDeFiche(block: bloc, titresPleins: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: .rect(cornerRadius: ONTRadius.soundCard))
    }

    private var lettre: some View {
        Text(son.lettre)
            .font(theme.hebreuDInterface(ONTUI.points(44)))
            // En colonne encore trop large, le mot se réduit plutôt que
            // d'être coupé : un mot hébreu ne se coupe pas.
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(theme.accent)
            .frame(minWidth: ONTUI.points(56), alignment: .leading)
            .accessibilityHidden(true)
    }

    private var signe: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(son.signe)
                .font(.custom(ONTFonts.body, size: ONTUI.points(28), relativeTo: .title).italic())
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !son.precision.isEmpty {
                Text(son.precision)
                    .font(ONTUI.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
