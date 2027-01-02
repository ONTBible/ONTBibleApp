import SwiftUI

/// Une annonce discrète, posée en haut d'un écran.
///
/// # Ce qu'il dit, et ce qu'il ne fait pas
///
/// Il **informe**, il n'exige rien. Pas de bouton, pas de modale, aucun geste
/// obligatoire : le lecteur l'écarte quand il veut, ou l'ignore.
///
/// ## Pourquoi pas une alerte
///
/// Le premier usage est d'annoncer qu'un corpus d'atelier est descendu et sera
/// lu au prochain lancement. La forme naturelle semblait être une alerte
/// « relancez l'app » — et c'est la mauvaise forme pour deux raisons :
///
/// - **iOS ne permet pas à une app de se relancer.** Une app qui le *demande*
///   fait porter à son lecteur un geste qu'elle ne sait pas faire, et la revue
///   d'Apple le traite comme un défaut ;
/// - une modale **bloque** — pour une information qui n'a aucune urgence.
///
/// ## Et pourquoi il nomme ce qui a changé
///
/// « Prêt » ne se vérifie pas. L'auteur relit un passage corrigé le matin : il
/// doit pouvoir savoir **quelle génération** il lit. Le bandeau porte donc la
/// date et le compte — « 225 chapitres · 9 décembre 12:12 » — et non une
/// formule de politesse.
///
/// C'est la même logique que l'estampille du corpus : « une empreinte dit que
/// deux corpus diffèrent, jamais lequel vient après ». Une date le dit.
///
/// # L'accessibilité n'est pas une option ici
///
/// - **un seul élément pour VoiceOver**, titre et détail réunis : trois
///   éléments séparés feraient balayer trois fois ce qui est une seule
///   information ;
/// - **`.isStaticText` et non un bouton** — il n'y a rien à activer, et
///   l'annoncer comme bouton promettrait une action qui n'existe pas ;
/// - l'**écart** est annoncé comme tel pour que le rotor le trouve ;
/// - le texte suit le Dynamic Type sans plafond, et le bandeau **grandit avec
///   lui** : une hauteur fixe couperait la seconde ligne à la taille où
///   l'auteur lit.
public struct ONTBandeau: View {
    /// Ce que le bandeau annonce, et la couleur qui va avec.
    ///
    /// Un registre fermé plutôt qu'une `Color` libre : une teinte passée de
    /// l'extérieur finit par diverger d'un écran à l'autre, et le sens se lit
    /// alors dans la couleur sans que rien ne garantisse qu'elle est la bonne.
    public enum Registre: Sendable {
        /// Quelque chose est prêt, et attend son heure.
        case annonce
        /// Quelque chose a échoué, sans conséquence immédiate.
        case contretemps

        var teinte: Color {
            switch self {
            case .annonce: ONTColors.gold
            case .contretemps: .orange
            }
        }

        var symbole: String {
            switch self {
            case .annonce: "sparkles"
            case .contretemps: "exclamationmark.triangle"
            }
        }
    }

    private let titre: String
    private let detail: String?
    private let registre: Registre
    private let ecarter: (() -> Void)?

    public init(
        _ titre: String,
        detail: String? = nil,
        registre: Registre = .annonce,
        ecarter: (() -> Void)? = nil
    ) {
        self.titre = titre
        self.detail = detail
        self.registre = registre
        self.ecarter = ecarter
    }

    @Environment(\.ontTheme) private var theme
    /// Instancié et non injecté — comme `ParchmentPage` et `BurgundyCard` : les
    /// jetons d'espacement suivent le Dynamic Type par eux-mêmes, et une valeur
    /// passée d'en haut court-circuiterait ce suivi.
    private var spacing = ONTSpacing()

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: spacing.s) {
            Image(systemName: registre.symbole)
                .font(ONTUI.caption)
                .foregroundStyle(registre.teinte)
                // Le symbole redit ce que le texte dit déjà : pour VoiceOver il
                // est donc muet. L'annoncer ferait entendre « étincelles »
                // avant chaque annonce, sans rien ajouter.
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(titre)
                    .font(ONTUI.caption.weight(.semibold))
                    .foregroundStyle(ONTColors.ink(theme.mode))
                if let detail {
                    Text(detail)
                        .font(ONTUI.caption2)
                        .foregroundStyle(ONTColors.ink(theme.mode).opacity(0.7))
                }
            }
            // `.leading` et non `.center` : deux lignes centrées se lisent mal
            // quand la seconde est plus courte, et le Dynamic Type les rend
            // souvent de longueurs très différentes.
            .frame(maxWidth: .infinity, alignment: .leading)
            // Rien ne doit être coupé à la taille où l'auteur lit.
            .fixedSize(horizontal: false, vertical: true)

            if let ecarter {
                Button(action: ecarter) {
                    Image(systemName: "xmark")
                        .font(ONTUI.caption2)
                        .foregroundStyle(ONTColors.ink(theme.mode).opacity(0.6))
                        // La cible tactile fait 44 points, le minimum d'Apple —
                        // l'icône n'en fait que douze, et une croix qu'on manque
                        // trois fois est pire qu'une croix absente.
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.ontPresse)
                .accessibilityLabel("Écarter")
            }
        }
        .padding(.leading, spacing.m)
        .padding(.trailing, ecarter == nil ? spacing.m : 0)
        .padding(.vertical, spacing.s)
        .background(registre.teinte.opacity(0.12), in: RoundedRectangle(cornerRadius: ONTRadius.block))
        .overlay(
            RoundedRectangle(cornerRadius: ONTRadius.block)
                .strokeBorder(registre.teinte.opacity(0.35), lineWidth: 1)
        )
        // ── Un seul élément pour VoiceOver ───────────────────────────────────
        //
        // `.combine` plutôt que trois éléments : titre, détail et symbole sont
        // une seule information, et les séparer ferait balayer trois fois.
        //
        // Le bouton d'écart reste **hors** de la combinaison — il est la seule
        // chose activable, et le noyer dedans le rendrait introuvable.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}

#if DEBUG
    #Preview("Bandeau — annonce") {
        VStack(spacing: 16) {
            ONTBandeau(
                "Atelier mis à jour",
                detail: "225 chapitres · 9 décembre 12:12 — actif à la prochaine ouverture",
                ecarter: {})
            ONTBandeau("Atelier mis à jour", detail: "225 chapitres · 9 décembre 12:12")
            ONTBandeau(
                "L'atelier n'a pas pu être mis à jour",
                detail: "Le réseau n'a pas répondu. Nouvelle tentative au prochain lancement.",
                registre: .contretemps,
                ecarter: {})
        }
        .padding()
    }
#endif
