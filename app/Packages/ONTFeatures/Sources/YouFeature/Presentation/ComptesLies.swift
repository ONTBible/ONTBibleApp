import ONTDesignSystem
import ONTKit
import SwiftUI

/// Les comptes rattachés à ce lecteur — Apple, Google, GitHub.
///
/// # Ce que ça répare
///
/// `find_by_identity` cherche par `IDP#<fournisseur>#<sujet>`. Se connecter par
/// Google après s'être créé un compte par Apple ne retrouvait rien, et le
/// serveur fabriquait **un second compte** : autres annotations, autre position
/// de lecture, autres droits. Trois fournisseurs installés, jusqu'à trois
/// comptes pour une seule personne — et rien ne le disait.
///
/// La liaison existe côté serveur depuis PRO-178. Cet écran est ce qui permet
/// de s'en servir.
///
/// # Les trois sont toujours visibles, même non liés
///
/// Patron de l'écran « Comptes de réseaux sociaux » d'ASOS, que l'auteur a
/// désigné. Ce qu'il en fait de juste, et qu'on reprend :
///
/// - **une ligne par fournisseur, toujours les trois** — montrer seulement les
///   liés ne dirait pas qu'on peut en ajouter, et un écran qui ne liste que ce
///   qu'on a déjà n'apprend rien ;
/// - **le logo rend la ligne reconnaissable** avant qu'on ait lu le nom ;
/// - **l'état est à droite, en toutes lettres** — pas un signe à décoder.
///
/// L'habillage, lui, est celui de l'ONT : parchemin, or, les cartes de ligne du
/// système de design. On reprend un **patron d'interaction**, pas une peau.
///
/// # Et ce qu'on ne reprend **pas** : l'interrupteur
///
/// ASOS met un interrupteur sur le compte lié. Un interrupteur promet qu'on
/// peut l'éteindre — et délier n'existe pas côté serveur. Le poser ici
/// afficherait une commande qui ne répond pas.
///
/// Délier demandera sa propre garde, qui n'est pas écrite : **le dernier
/// fournisseur ne doit pas pouvoir partir**, sinon le compte devient
/// inaccessible à son propriétaire et il n'y a aucun chemin de retour.
///
/// ==Un contrôle qui promet ce qu'il ne fait pas est pire qu'un contrôle
/// absent : on l'actionne, et on croit que c'est fait.==
public struct ComptesLies: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.ontTheme) private var theme

    /// Ce que le serveur dit des fournisseurs rattachés.
    ///
    /// `nil` tant qu'on n'a pas demandé : distinct d'une liste vide, qui veut
    /// dire « aucun ». Les confondre afficherait « pas lié » partout pendant le
    /// chargement, puis la vérité — et un écran qui se dédit n'est pas lisible.
    @State private var lies: Set<AuthProvider>?
    @State private var enCours: AuthProvider?
    @State private var echec: String?

    /// Un jeu de démonstration, pour regarder l'écran sans compte.
    ///
    /// La liaison réelle demande un fournisseur, un compte et un aller-retour.
    /// Sans ce chemin, l'écran ne se vérifierait qu'en montant toute la
    /// chaîne — et ==ce qu'on ne peut pas regarder sans tout monter ne se
    /// regarde jamais.==
    ///
    /// Même patron que l'entrée « Développement » de l'éditeur de profil, et
    /// pour la même raison écrite là-bas.
    private let demonstration: Set<AuthProvider>?

    /// Sans en-tête, pour un écran qui porte déjà ce titre.
    ///
    /// L'écran dédié s'appelle « Comptes liés » dans sa barre de navigation ;
    /// un en-tête de section du même nom, juste en dessous, fait lire deux fois
    /// le même mot — dont une pour rien.
    ///
    /// Le pied de page, lui, reste : il dit ce que lier veut dire, et cette
    /// phrase-là n'est écrite nulle part ailleurs.
    private let sansEntete: Bool

    public init(demonstration: Set<AuthProvider>? = nil, sansEntete: Bool = false) {
        self.sansEntete = sansEntete
        self.demonstration = demonstration
    }

    public var body: some View {
        Section {
            ForEach(account.capacites.fournisseurs, id: \.self) { fournisseur in
                ligne(fournisseur)
            }
        } header: {
            if !sansEntete {
                Text("Comptes liés")
                    .font(ONTUI.enteteDeListe)
            }
        } footer: {
            Text(piedDePage)
                .font(ONTUI.piedDeListe)
        }
        .ontLigneDeCarte()
        .task { await relever() }
    }

    private var piedDePage: String {
        if let echec {
            return echec
        }
        return String(
            localized: """
                Lier un compte permet de se connecter par l'un ou l'autre et \
                de retrouver les mêmes surlignages. Un compte déjà rattaché \
                ailleurs ne peut pas être déplacé.
                """)
    }

    @ViewBuilder
    private func ligne(_ fournisseur: AuthProvider) -> some View {
        let estLie = lies?.contains(fournisseur) == true

        Button {
            Task { await lier(fournisseur) }
        } label: {
            HStack(spacing: 12) {
                logo(fournisseur, estLie: estLie)

                Text(fournisseur.label)
                    .font(ONTUI.ligneDeListe)
                    .foregroundStyle(ONTColors.ink(theme.mode))

                Spacer(minLength: 8)

                etat(fournisseur, estLie: estLie)
            }
        }
        .buttonStyle(.ontLigne)
        // **`allowsHitTesting` et non `.disabled`.**
        //
        // `.disabled` grise tout le contenu — et la ligne **liée**, qui est le
        // bon état, paraissait alors éteinte. Mesuré à la capture : Apple était
        // pâle et Google en pleine encre, soit l'inverse de ce que l'écran doit
        // dire.
        //
        // Ici la ligne liée garde sa couleur et cesse seulement de répondre :
        // la toucher ne ferait rien de visible — le serveur rend `DejaAuMien` —
        // et on croirait que c'est cassé.
        .allowsHitTesting(!estLie && enCours == nil)
        .ontCarteDeLigne()
        // Un seul élément pour VoiceOver, avec l'état dans le libellé plutôt
        // qu'en valeur séparée : « Apple, lié » se lit d'un souffle.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            estLie
                ? "\(bidiIsolated(fournisseur.label)), lié"
                : "\(bidiIsolated(fournisseur.label)), non lié")
        .accessibilityHint(estLie ? "" : "Toucher pour lier ce compte")
    }

    @ViewBuilder
    private func logo(_ fournisseur: AuthProvider, estLie: Bool) -> some View {
        // Le carré du logo, comme chez ASOS : une marque se reconnaît à sa
        // forme avant son nom, et la tuile lui donne la même assiette d'une
        // ligne à l'autre.
        //
        // **Grisé quand non lié** — le logo dit alors « disponible » plutôt que
        // « présent ». C'est le seul endroit où la couleur porte du sens ici,
        // et elle est doublée par le texte d'état à droite : rien ne repose sur
        // la seule teinte.
        let teinte = ONTColors.ink(theme.mode).opacity(estLie ? 0.92 : 0.4)
        ZStack {
            RoundedRectangle(cornerRadius: ONTRadius.highlight)
                .fill(ONTColors.ink(theme.mode).opacity(estLie ? 0.08 : 0.04))
            // **Apple vient du système, les deux autres du catalogue.**
            //
            // `ONTLogoDeConnexion.Nom` rend `nil` pour Apple, et son commentaire
            // le dit : « le `nil` dit que cette marque ne vient pas d'ici, et le
            // compilateur force l'appelant à s'en occuper ».
            //
            // Le premier jet ne s'en est pas occupé — un `if let` sans `else`.
            // Le contrat a fait son travail, et la tuile d'Apple est restée
            // **vide** à l'écran : rien ne compilait de travers, rien ne
            // rougissait, et seule la capture l'a montré.
            if let nom = ONTLogoDeConnexion.Nom(fournisseur) {
                ONTLogoDeConnexion.marque(nom, cote: 20, teinte: teinte)
            } else {
                Image(systemName: "apple.logo")
                    .font(.system(size: 20))
                    .foregroundStyle(teinte)
            }
        }
        .frame(width: 38, height: 38)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func etat(_ fournisseur: AuthProvider, estLie: Bool) -> some View {
        if enCours == fournisseur {
            ProgressView()
        } else if lies == nil {
            // Pendant le relevé : rien plutôt que « non lié ». Afficher un état
            // qu'on ne connaît pas encore, puis le corriger, ferait un écran
            // qui se dédit.
            EmptyView()
        } else if estLie {
            Label("Lié", systemImage: "checkmark")
                .labelStyle(.titleAndIcon)
                .font(ONTUI.ligneDeListe)
                .foregroundStyle(ONTColors.accent(theme.mode))
        } else {
            Text("Lier")
                .font(ONTUI.ligneDeListe)
                .foregroundStyle(.secondary)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────

    private func relever() async {
        if let demonstration {
            lies = demonstration
            return
        }
        lies = await account.identitesLiees()
    }

    private func lier(_ fournisseur: AuthProvider) async {
        guard demonstration == nil else {
            // En démonstration, lier montre le refus `409` — le seul cas qui
            // demande une phrase, et donc le seul qu'il faut pouvoir relire.
            echec = String(
                localized: """
                    Ce compte \(bidiIsolated(fournisseur.label)) est déjà rattaché à un autre \
                    compte ONT. Il n'a pas été déplacé.
                    """)
            return
        }
        enCours = fournisseur
        defer { enCours = nil }
        echec = nil

        switch await account.lier(fournisseur) {
        case .lie:
            lies = await account.identitesLiees()
        case .dejaAilleurs:
            // Le `409`. Dit en toutes lettres, parce que c'est le seul cas où
            // le lecteur doit comprendre qu'il ne s'agit pas d'une panne : son
            // compte Google appartient à un autre compte ONT, et le déplacer
            // le volerait.
            echec = String(
                localized: """
                    Ce compte \(bidiIsolated(fournisseur.label)) est déjà rattaché à un autre \
                    compte ONT. Il n'a pas été déplacé.
                    """)
        case .echec(let quoi):
            echec = quoi
        }
    }
}

#if DEBUG
    /// L'entrée de développement qui montre l'écran sans compte.
    ///
    /// Vue à part, et non un `NavigationLink` posé dans `YouTab` : l'ajouter
    /// en ligne y faisait saturer le vérificateur de types — « unable to
    /// type-check this expression in reasonable time ».
    ///
    /// Ce n'est pas qu'un contournement. Une section de réglages qui grossit
    /// jusqu'à ce que le compilateur renonce est une section qui a cessé d'être
    /// lisible bien avant, et la découper rend les deux services à la fois.
    struct ApercuDesComptesLies: View {
        var body: some View {
            List {
                ComptesLies(demonstration: [.apple])
            }
            .ontListeDeCartes()
            .ontScreen()
            .navigationTitle("Comptes liés")
        }
    }
#endif

/// La ligne qui mène aux comptes liés, depuis l'onglet Vous.
///
/// # Trois défauts qu'elle portait, et que l'auteur a vus à l'écran
///
/// ## 1. Elle vivait dans `#if DEBUG`
///
/// Toute la structure — ligne **et** écran — était dans le bloc de
/// démonstration. En Debug elle compile et paraît ; **en Release elle
/// n'existe pas**, et `YouTab` qui l'appelle ne compilerait pas.
///
/// ## 2. Elle montrait une maquette
///
/// `ComptesLies(demonstration: [.apple])` : Apple marqué « Lié » **en dur**,
/// quel que soit l'état réel du compte. Le lecteur lisait un décor.
///
/// > ==Une démonstration qui atteint la production ment avec l'autorité d'une
/// > mesure.== Rien ne la distingue, à l'écran, de la chose qu'elle imite.
///
/// ## 3. Elle n'appliquait pas `ontScreen()`
///
/// Le fond restait celui que `List` dessine — noir pur sur iOS sombre, au lieu
/// de la peau de l'app. `ONTScreen` porte la règle en toutes lettres : *« Tout
/// écran de premier niveau doit l'appliquer. C'est la règle qui garantit que
/// l'app a une seule couleur de peau. »*
///
/// Elle était écrite, et personne ne la faisait respecter. `EcransQuiPortentLaPeau`
/// s'en charge désormais.
public struct EntreeDesComptesLies: View {
    public init() {}

    public var body: some View {
        // Une **valeur**, et non la vue : c'est ce qui rend la poussée
        // animable sur le Mac. Voir `RouteDeVous`.
        ONTLienDePile(RouteDeVous.comptesLies) {
            Label("Comptes liés", systemImage: "link")
                .ontCarteDeLigne()
        }
    }
}

/// L'écran réel — `ComptesLies()` sans argument, qui lit le compte.
///
/// **Pas de titre de section.** L'écran s'appelle déjà « Comptes liés » par sa
/// barre de navigation ; le répéter juste en dessous faisait lire deux fois le
/// même mot, dont une pour rien.
///
/// Sorti de `EntreeDesComptesLies`, où il était une propriété privée : une
/// destination atteinte par une route doit être un **type**, que le résolveur
/// de `YouTab` puisse nommer.
struct EcranDesComptesLies: View {
    var body: some View {
        List {
            ComptesLies(sansEntete: true)
        }
        .ontListeDeCartes()
        .ontScreen()
        .navigationTitle("Comptes liés")
        // Compact, comme les six autres sous-écrans de Compte — il était le seul
        // avec le registre à garder le grand titre, relevé le 10 décembre 2026.
        // L'écran seul de démonstration (`EcranSeul`, « comptes-lies ») le
        // rendait déjà en ligne : c'était l'intention, pas un choix.
        .ontTitreCompact()
        .ontRetourAuBalayage()
    }
}
