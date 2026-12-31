import ONTDesignSystem
import ONTKit
import SwiftUI

/// Pose l'animation d'ouverture par-dessus l'app, le temps qu'elle dure.
///
/// # Pourquoi une enveloppe plutôt qu'un écran de plus
///
/// L'app se monte **derrière** pendant que l'ouverture joue. Elle a donc fini
/// de charger le corpus quand la montagne s'efface, et le lecteur ne subit pas
/// deux attentes l'une après l'autre.
///
/// L'inverse — jouer l'animation *puis* monter l'app — aurait rallongé le
/// démarrage de toute sa durée.
///
/// # Une fois par lancement, pas une fois par ouverture
///
/// Aucun drapeau, aucun enregistrement. La scène n'est construite qu'une fois
/// par lancement de processus : revenir de l'arrière-plan ne rejoue rien, et
/// une app tuée puis rouverte rejoue. C'est ce qui était demandé, et le système
/// le donne tout seul.
struct AvecOuverture<Contenu: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    @State private var ouverte = true
    @State private var debut = Date()
    /// `afterOpening` ne part qu'une fois par lancement, même quand une
    /// relance rejoue l'ouverture.
    @State private var apresOuvertureFait = false

    /// Chaque changement rejoue l'ouverture — voir `AtelierModel.relances`.
    private let relances: Int

    /// Le thème vers lequel l'ouverture se dissout.
    ///
    /// Passé plutôt qu'allé chercher dans l'environnement : l'ouverture ne
    /// dépend du thème que pour **finir**, et une vue qui réclame un modèle
    /// entier pour lire une seule valeur se rend plus difficile à éprouver
    /// qu'elle n'a besoin de l'être.
    private let theme: ReadingTheme
    private let contenu: Contenu

    /// Ce qui attend la fin de l'ouverture — une seule fois par lancement.
    ///
    /// iOS y demande l'autorisation des notifications : une alerte système
    /// posée **pendant** l'ouverture la couperait en plein mouvement, et le
    /// lecteur répondrait à une question avant d'avoir vu l'app.
    private let afterOpening: (@MainActor () async -> Void)?

    /// Ce qui veut savoir quand la montagne couvre l'écran, et quand elle cesse :
    /// un atelier neuf s'y relit sans que personne voie l'entre-deux.
    private let onCoverChange: (@MainActor (Bool) -> Void)?

    init(
        theme: ReadingTheme,
        relances: Int = 0,
        onCoverChange: (@MainActor (Bool) -> Void)? = nil,
        afterOpening: (@MainActor () async -> Void)? = nil,
        @ViewBuilder contenu: () -> Contenu
    ) {
        self.theme = theme
        self.relances = relances
        self.afterOpening = afterOpening
        self.onCoverChange = onCoverChange
        self.contenu = contenu()
    }

    var body: some View {
        ZStack {
            contenu

            if ouverte {
                ONTSplash(theme: theme, debut: debut)
                    .transition(.opacity)
                    // Au-dessus de tout, y compris des feuilles que l'app
                    // pourrait poser au montage.
                    .zIndex(1)
                    // Un appui l'écarte. Elle dure cinq secondes et demie, ce
                    // qui est long quand on ouvre l'app pour vérifier un
                    // verset : celui qui la connaît doit pouvoir passer outre
                    // sans que celui qui la découvre soit privé de la voir.
                    .onTapGesture { fermer() }
                    .accessibilityAction(named: "Passer l'ouverture") { fermer() }
            }
        }
        // **La barre d'état s'efface pendant l'ouverture.**
        //
        // Elle restait réglée sur le thème de lecture — sombre sur le
        // parchemin — et se retrouvait donc en icônes sombres sur la nuit :
        // illisible.
        //
        // La première correction posait `.preferredColorScheme(.dark)` ici, et
        // **elle a cassé les couleurs de toute l'app** : les titres sortaient
        // en blanc sur le parchemin, la barre d'onglets en gris. `RootView`
        // porte précisément cet avertissement — *un `preferredColorScheme`
        // posé au sommet ne se comporte pas comme un posé sous les onglets* —
        // et j'ai fait exactement ce qu'il déconseille.
        //
        // Masquer coûte moins et vaut mieux : l'ouverture n'a que faire de
        // l'heure et du réseau, et rien ne déborde sur l'app.
        .ontSansBarreDEtat(ouverte)
        .task {
            // Le lecteur qui a demandé moins de mouvement voit la montagne, pas
            // le balayage — et il la voit moins longtemps : l'attente et la
            // rémanence n'ont plus rien à accompagner.
            onCoverChange?(true)
            let duree = reduireLeMouvement ? 1.2 : ONTSplash.Minutage.total
            try? await Task.sleep(for: .seconds(duree))
            fermer()
        }
        // **Une relance rejoue la montagne**, comme un lancement : elle couvre
        // l'écran, l'atelier neuf est relu dessous, et elle s'efface.
        .task(id: relances) {
            guard relances > 0 else { return }
            debut = Date()
            ONTMouvement.avec(reduireLeMouvement, ONTMouvement.fermetureDeLOuverture) { ouverte = true }
            onCoverChange?(true)
            let duree = reduireLeMouvement ? 1.2 : ONTSplash.Minutage.total
            try? await Task.sleep(for: .seconds(duree))
            fermer()
        }
    }

    private func fermer() {
        guard ouverte else { return }
        onCoverChange?(false)
        ONTMouvement.avec(reduireLeMouvement, ONTMouvement.fermetureDeLOuverture) { ouverte = false }
        guard !apresOuvertureFait else { return }
        apresOuvertureFait = true
        if let afterOpening { Task { await afterOpening() } }
    }
}
