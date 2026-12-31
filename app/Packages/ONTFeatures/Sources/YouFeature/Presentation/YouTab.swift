import ONTDesignSystem
import ONTKit
import PrintedBibleFeature
import ReadingFeature
import SwiftUI

/// **Vous** — le compte, et l'état du corpus qu'on porte.
///
/// L'authentification est posée mais pas branchée : les trois fournisseurs
/// (Apple, Google, GitHub) supposent un backend qui délivre et vérifie les
/// jetons. « Sign in with Apple » est obligatoire dès qu'un autre fournisseur
/// tiers est proposé — c'est une règle de l'App Store, pas une préférence,
/// d'où sa place en premier.
public struct YouTab: View {
    // ── Les crédits de fonte, en un seul endroit ────────────────────────────
    //
    // **Lus par l'écran et par l'épreuve.** C'est tout l'objet de cette
    // constante : un crédit écrit en dur dans la vue ne peut être comparé à
    // rien, et c'est ainsi que « Frank Ruhl Libre » a survécu quatre mois à
    // la fonte qu'elle nommait.
    //
    //   Ce qui dit la vérité sur le code sans être lu par le code finit par
    //   mentir.
    //
    // La famille des titres se **dérive** du jeton plutôt que de se recopier :
    // changer `ONTFonts.display` change le crédit, sans que personne ait à y
    // penser. C'est la seule forme qui ne se périme pas.

    /// La famille qui rend les titres, lue là où elle est décidée.
    public static var fonteDesTitres: String {
        ONTFonts.display.split(separator: "-").first.map(String.init) ?? ONTFonts.display
    }

    /// Les familles de corps **embarquées**, celles entre lesquelles le
    /// lecteur choisit. Georgia n'y est pas : Apple la livre, nous ne la
    /// distribuons pas, et l'OFL ne porte que sur ce qu'on distribue.
    public static let fontesDuCorps = [
        "Literata", "EB Garamond", "Spectral",  // ne se traduit pas : noms de fontes
        "Source Serif 4", "Newsreader", "Jost",  // ne se traduit pas : noms de fontes
    ]

    /// Les familles **hébraïques** embarquées, toutes au choix du lecteur
    /// depuis le 23 décembre 2026 (`HebrewFont`).
    ///
    /// Frank Ruhl Libre y est : embarquée sans rôle depuis août 2026, elle
    /// est redevenue un choix de l'hébreu de l'interface. **L'OFL porte sur
    /// ce qu'on distribue, pas sur ce qu'on emploie** : la liste suit donc
    /// l'énumération, et une fonte ajoutée là est créditée ici d'office.
    public static var fontesHebraiques: [String] { HebrewFont.allCases.map(\.label) }

    /// Les fontes **dérivées** qu'on distribue : l'OFL autorise la
    /// modification, à condition de la créditer sous son propre nom.
    public static let fontesDerivees = ["Jost ONT"]  // ne se traduit pas : nom de fonte

    /// La fonte du slavon, lue là où elle est décidée.
    public static var slavonicFont: String {
        ONTFonts.slavonic.split(separator: "-").first.map(String.init) ?? ONTFonts.slavonic
    }

    /// Tout ce que l'écran crédite — hébreu compris.
    public static var creditsDesFontes: [String] {
        ([fonteDesTitres] + fontesDerivees + fontesHebraiques + [slavonicFont] + fontesDuCorps)
            .reduce(into: []) { liste, nom in
                if !liste.contains(nom) { liste.append(nom) }
            }
    }

    @Environment(YouModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(ReadingModel.self) private var reading

    /// Ce que fait l'app quand le rappel change. Injecté depuis la cible
    /// d'app : `UserNotifications` n'a rien à faire dans une feature.
    private let onDailyChange: (DailyVerseSchedule) async -> Bool
    private let onParutions: (Bool) async -> Bool

    public init(
        onDailyChange: @escaping (DailyVerseSchedule) async -> Bool = { _ in false },
        onParutions: @escaping (Bool) async -> Bool = { _ in false }
    ) {
        self.onDailyChange = onDailyChange
        self.onParutions = onParutions
    }

    /// Ce qui est **montrable** : les pierres tombales n'en sont pas.
    private var nombreDeSurlignages: Int {
        reading.surlignagesParLivre().reduce(0) { $0 + $1.surlignages.count }
    }

    public var body: some View {
        @Bindable var reading = reading

        // Le contenu est le même des deux côtés ; seul ce qui le porte
        // diffère, et c'est une divergence mesurée — voir `ONTPileAnimee`.
        let contenu = List {
            AccountSection()
            .ontApparition(0)

            // **Ce qui interrompt le lecteur est rangé à part.**
            //
            // Les deux réglages ci-dessous ne servaient qu'à un seul
            // écran, « Verset du jour », rangé sous « Lecture ». Accepter
            // d'envoyer un identifiant d'appareil à un serveur se faisait
            // donc au troisième niveau d'une section qui parle de
            // typographie. Le verset du jour y était mal rangé aussi : il
            // interrompt, il ne se lit pas.
            Section(header: Text("Notifications").font(ONTUI.enteteDeListe)) {
                ONTLienDePile(RouteDeVous.versetDuJour) {
                    Label("Verset du jour", systemImage: "sun.horizon")
                        .ontCarteDeLigne()
                }
                ONTLienDePile(RouteDeVous.parutions) {
                    Label("Parutions", systemImage: "book.closed")
                        .ontCarteDeLigne()
                }
            }
            .ontLigneDeCarte()
            .ontApparition(1)

            InterfaceSection()
                .ontLigneDeCarte()
                .ontApparition(2)

            Section(header: Text("Lecture").font(ONTUI.enteteDeListe)) {
                ONTLienDePile(RouteDeVous.reglagesDeLecture) {
                    Label("Réglages de lecture", systemImage: "textformat.size")
                        .ontCarteDeLigne()
                }
                // **Ce que le lecteur a marqué lui appartient**, et c'était
                // jusqu'ici la seule chose de l'app qu'il ne pouvait pas
                // revoir : les surlignages n'existaient que là où ils
                // avaient été posés, un verset à la fois, dans un chapitre
                // qu'il fallait retrouver de mémoire.
                // **Ici et non dans la barre de partage.**
                //
                // Le moment où l'on veut ces réglages est celui du partage
                // — mais la barre de lecture porte déjà quatre tuiles, et
                // une cinquième pour un écran qu'on ouvre trois fois dans
                // sa vie coûterait la place de celles qu'on touche tous les
                // jours.
                ONTLienDePile(RouteDeVous.optionsDePartage) {
                    Label("Options de partage", systemImage: "square.and.arrow.up")
                        .ontCarteDeLigne()
                }
                ONTLienDePile(RouteDeVous.surlignages) {
                    LabeledContent {
                        Text("\(nombreDeSurlignages)").monospacedDigit()
                            .font(ONTUI.ligneDeListe)
                    } label: {
                        Label("Surlignages", systemImage: "highlighter")
                    }
                    .ontCarteDeLigne()
                }
            }
            .ontLigneDeCarte()
            .ontApparition(2)

            // **Le registre ouvre la section du corpus, et ne s'y confond pas.**
            //
            // Il était rangé dans les réglages de lecture, entre la
            // disposition des versets et la taille du texte. C'était le
            // ranger avec la typographie : or il ne change pas la façon
            // dont le texte se présente, il change **ce que les livres
            // sont appelés** — donc le corpus lui-même, tel que le lecteur
            // le rencontre.
            //
            // Sa propre carte, détachée des trois compteurs, parce que ce
            // n'est pas une mesure : c'est le seul réglage de cet écran
            // qui décide de ce qu'on lit plutôt que de son état.
            Section {
                Toggle(isOn: $reading.preferences.french) {
                    Label("Le nom reçu", systemImage: "character.book.closed")
                }
                .ontCarteDeLigne()
                // La langue du pont, à part de celle de l'interface : on peut
                // lire l'app en anglais et garder les ponts en français.
                // Demande de Gloire, 10 décembre 2026. Éteint, il n'y a pas de
                // pont, donc rien à choisir : la ligne disparaît.
                if reading.preferences.french {
                    Picker(selection: $reading.preferences.bridgeLanguage) {
                        Text("Comme l'interface").tag(String?.none)
                        ForEach(Registre.bridgeLanguages) { langue in
                            Text(verbatim: langue.name).tag(Optional(langue.code))
                        }
                    } label: {
                        Label("Langue du pont", systemImage: "globe")
                    }
                    .ontCarteDeLigne()
                }
                // Le nom court par défaut — « Titos » plutôt que « El Titos » —,
                // le nom complet du vault pour qui l'allume. Gloire, 16 décembre
                // 2026. Visible pont allumé aussi : le nom ONT passe alors
                // sous le pont, et c'est lui que ce réglage change.
                Toggle(isOn: $reading.preferences.fullBookNames) {
                    Label("Noms complets", systemImage: "textformat.abc")
                }
                .ontCarteDeLigne()
                Picker(selection: $reading.preferences.bookNumbering) {
                    // ne se traduit pas : les noms hébreux des numéros, tels que le vault les écrit
                    Text(verbatim: "Alef, Bet").tag(BookNumbering.hebrew)
                    // ne se traduit pas : des chiffres
                    Text(verbatim: "1, 2").tag(BookNumbering.digits)
                } label: {
                    Label("Numérotation des livres", systemImage: "number")
                }
                .ontCarteDeLigne()
            } header: {
                Text("Le Corpus")
                    .font(ONTUI.enteteDeListe)
            } footer: {
                Text(
                    """
                        Allumé, les livres portent le nom qu'on leur connaît — \
                        « Apocalypse », « la Loi », « Chapitre 7 ». Éteint, ils \
                        portent ce que leur nom hébreu veut dire : « le machazeh \
                        de Yohanan », « la Fondation », « Parashah 7 ».\n\n\
                        L'écart entre les deux n'est pas une nuance de traduction. \
                        La torah est l'instruction qui vise ; le grec l'a rendue par \
                        nomos, le code qui contraint, et le français en a hérité \
                        « la Loi ».\n\n\
                        Ce réglage est une béquille, et il est allumé pour qu'on \
                        puisse marcher avant de savoir. En l'éteignant, des mots \
                        apparaissent que vous n'avez peut-être jamais lus — parashah, \
                        la division que le scribe hébreu traçait en laissant un blanc, \
                        mille ans avant qu'on numérote des chapitres.
                        """
                )
                    .font(ONTUI.piedDeListe)
            }
            .ontLigneDeCarte()
            .ontApparition(3)

            // Ouvrir ailleurs ce que l'ONT ne porte pas encore — juste sous le
            // corpus, dont elle comble les livres manquants.
            ExternalBibleSection()
                .ontLigneDeCarte()
                .ontApparition(3)

            Section {
                LabeledContent("Slots rédigés") {
                    Text("\(model.writtenBooks) / \(model.allBooks)")
                        .monospacedDigit()
                        .font(ONTUI.ligneDeListe)
                }
                .ontCarteDeLigne()
                LabeledContent("Versets") {
                    Text("\(totalVerses)").monospacedDigit()
                        .font(ONTUI.ligneDeListe)
                }
                .ontCarteDeLigne()
                LabeledContent("Entrées de lexique") {
                    Text("\(model.glossaryCount)").monospacedDigit()
                        .font(ONTUI.ligneDeListe)
                }
                .ontCarteDeLigne()
            } footer: {
                Text(
                    """
                        La Bible ONT est une restitution en cours. Le corpus s'étend \
                        à mesure que les \(LibelleDUnite.noms(french: reading.preferences.french)) \
                        sont verrouillés.
                        """
                )
                    .font(ONTUI.piedDeListe)
            }
            .ontLigneDeCarte()
            .ontApparition(4)

            #if DEBUG
            Section {
                ONTLienDePile(RouteDeVous.catalogue) {
                    Label("Design system", systemImage: "paintpalette")
                        .ontCarteDeLigne()
                }
                // L'éditeur n'existe qu'une fois connecté, et une
                // connexion réelle demande un fournisseur, un compte et un
                // aller-retour réseau. Cette entrée le rend visible sans
                // rien simuler : le profil est **local**, il se remplit et
                // se relit à l'identique.
                ONTLienDePile(RouteDeVous.profil) {
                    Label("Profil", systemImage: "person.crop.circle")
                        .ontCarteDeLigne()
                }
                // `EntreeDesComptesLies` était ici, et seulement ici.
                // Elle vit désormais dans la section « Compte », visible
                // en production. La laisser aux deux endroits ferait deux
                // portes vers le même écran, dont une seule existe selon
                // la configuration — et personne ne saurait laquelle il
                // vient d'emprunter.
            } header: {
                Text("Développement")
                    .font(ONTUI.enteteDeListe)
            } footer: {
                Text(
                    "Le catalogue des jetons et composants. Un composant ajouté sans sa "
                        + "ligne de catalogue est un composant qu'on oubliera."
                )
                    .font(ONTUI.piedDeListe)
            }
            .ontLigneDeCarte()
            .ontApparition(5)
            #endif

            // La vue 3D est iOS seulement : le Mac n'a pas encore la sienne.
            #if canImport(UIKit)
                Section {
                    ONTLienDePile(RouteDeVous.printedBible) {
                        Label("La Bible imprimée", systemImage: "books.vertical")
                            .ontCarteDeLigne()
                    }
                }
                .ontLigneDeCarte()
                .ontApparition(5)
            #endif

            if let notes = ReleaseNotes.running {
                Section {
                    ONTLienDePile(RouteDeVous.whatsNew) {
                        LabeledContent("Nouveautés", value: notes.version)
                            .ontCarteDeLigne()
                    }
                }
                .ontLigneDeCarte()
                .ontApparition(6)
            }

            Section(header: Text("Crédits").font(ONTUI.enteteDeListe)) {
                // Le nom public, et jamais le nom fonctionnel.
                //
                // « Sha'eliel » est interne au vault : c'est le nom sous
                // lequel l'auteur travaille, pas celui sous lequel il
                // signe. Cet écran est la seule page de l'app où le crédit
                // paraît, donc le seul endroit où la confusion se voyait.
                LabeledContent("Traduction", value: "Gloire Bikouta").ontCarteDeLigne()  // ne se traduit pas : nom de l'auteur
                LabeledContent(
                    "Hébreu",
                    value: Self.fontesHebraiques.joined(separator: ", ") + " — OFL"  // ne se traduit pas : licence
                )
                .ontCarteDeLigne()
                LabeledContent("Slavon", value: Self.slavonicFont + " — OFL")  // ne se traduit pas : fonte et licence
                    .ontCarteDeLigne()
                // **Les crédits de fonte disent ce que l'app embarque,
                // pas ce qu'elle embarquait.**
                //
                // Cette ligne a annoncé « Titres — Frank Ruhl Libre »
                // jusqu'au 10 décembre 2026, alors que `ONTFonts.display`
                // vaut `Jost-SemiBold` depuis août. La fonte a changé, le
                // crédit non, et rien ne pouvait le dire : un crédit est
                // du texte, et aucun compilateur ne lit un texte.
                //
                // Ce n'est pas un détail de présentation. **L'OFL demande
                // que la licence accompagne la fonte distribuée** : une
                // fonte embarquée et non créditée est un manquement, et
                // une fonte créditée et non embarquée est une affirmation
                // fausse sur ce que le lecteur tient.
                //
                // Les six familles de corps sont nommées parce que c'est
                // **le lecteur qui choisit la sienne** — en nommer une
                // seule dirait de quoi est fait l'écran de celui qui a
                // écrit la ligne. Georgia n'y est pas : Apple la livre,
                // nous ne la distribuons pas.
                LabeledContent("Titres", value: ([Self.fonteDesTitres] + Self.fontesDerivees).joined(separator: ", ") + " — OFL")  // ne se traduit pas : fonte et licence
                    .ontCarteDeLigne()
                LabeledContent(
                    "Corps",
                    value: Self.fontesDuCorps.joined(separator: ", ") + " — OFL"  // ne se traduit pas : licence
                )
                .ontCarteDeLigne()
                // **La carte des personnes est sous CC BY 4.0** : qui est
                // derrière chaque nom, et la séparation des homonymes,
                // viennent de TIPNR. La licence exige l'attribution là où
                // l'œuvre est distribuée — le vault l'a demandé le
                // 24 décembre 2026, à l'arrivée des fiches de personnes.
                LabeledContent(
                    "Personnes",
                    value: "TIPNR — STEPBible.org, Tyndale House Cambridge — CC BY 4.0"  // ne se traduit pas : sources et licence
                )
                .ontCarteDeLigne()
                ONTLienDePile(RouteDeVous.sourceTexts) {
                    Text("Textes d'origine")
                        .ontCarteDeLigne()
                }
                ONTLienDePile(RouteDeVous.licences) {
                    Text("Licences open source")
                        .ontCarteDeLigne()
                }
            }
            .ontLigneDeCarte()
            .ontApparition(6)
        }
        .ontListeDeCartes()
        .ontScreen()
        // « Compte » et non plus « Vous » — l'auteur, le 10 décembre 2026,
        // avec la décision de traduire l'interface : « compte en FR,
        // account en EN ». Le libellé est une clé du catalogue
        // `Localizable.xcstrings`, qui porte les deux langues.
        //
        // **Pas de `navigationTitle` ici sur le Mac.** La pile le pose, et
        // un titre déclaré par la racine serait plus profond que le sien :
        // il l'emporterait, et la fenêtre garderait « Compte » pendant qu'on
        // lit « Surlignages ». Mesuré à l'écran, pas déduit.
        #if os(iOS)
            .navigationTitle("Compte")
        #endif
        // Demander à l'ouverture de l'onglet, pas au lancement de l'app :
        // c'est le seul écran qui s'en sert, et un lecteur qui n'y vient
        // jamais n'a pas à payer un appel réseau.
        //
        // `.task` et non `.onAppear` : il s'annule si le lecteur repart
        // avant la réponse, et il ne relance pas à chaque retour.
        .task { await account.negocier() }
        // ## Les droits se demandent ICI, et pas sur la section qu'ils ouvrent
        //
        // **Le défaut du 10 décembre 2026, sur l'iPhone de l'auteur.** Ce
        // `.task` était posé sur `AdministrationSection()` elle-même. Or
        // cette section ne rend **aucune ligne** tant que `canAdminister`
        // est faux — c'est-à-dire au départ. Dans une `List`, une vue sans
        // ligne n'apparaît jamais ; sa tâche ne part donc jamais ; les
        // droits restent vides ; et la section ne paraît jamais.
        //
        //   Une condition ne peut pas se charger depuis la vue qu'elle fait
        //   apparaître.
        //
        // Les cinq épreuves d'`AccountRightsTests` passaient pendant ce
        // temps : elles appellent `refreshRights()` directement, et aucune
        // ne demande si quelque chose l'appelle. Elles entrent **en aval**
        // du défaut. Seul l'appareil l'a montré.
        //
        // `id: account.state` : un compte qui vient de se connecter voit son
        // entrée sans relancer l'app, et un compte qui se déconnecte la perd
        // aussitôt — `signOut()` vide déjà les droits, ceci les redemande.
        .task(id: account.state) { await account.refreshRights() }
        .alert(
            "Retrouver vos annotations ?",
            isPresented: Binding(
                get: { account.pendingAnnotationOffer != nil },
                set: { if !$0 { account.declineAnnotationOffer() } }
            ),
            presenting: account.pendingAnnotationOffer
        ) { _ in
            Button("Les retrouver") { Task { await account.acceptAnnotationOffer() } }
            Button("Pas maintenant", role: .cancel) { account.declineAnnotationOffer() }
        } message: { count in
            Text("Votre compte a \(count) annotations sur le serveur. Les retrouver ici allume « Synchroniser mes annotations ».")
        }

        #if os(macOS)
            // La pile du Mac est à nous : SwiftUI n'anime pas une
            // `NavigationStack` logée dans un détail de `NavigationSplitView`.
            // `String(localized:)` et non le littéral : `titreRacine` est une
            // `String`, et `navigationTitle(String)` ne traduit pas. Même clé,
            // même catalogue que le `navigationTitle("Compte")` d'iOS.
            return ONTPileAnimee(
                chemin: $chemin, titreRacine: String(localized: "Compte"), titre: \.titre
            ) {
                contenu
            } destination: { route in
                destination(route)
            }
            // Les lignes poussent sans connaître la pile — y compris celles
            // que `ProfilDuLecteur` et `ComptesLies` posent de leur côté.
            .environment(
                \.ontPousser,
                ONTPoussee { valeur in
                    guard let route = valeur as? RouteDeVous else { return }
                    ONTMouvement.avec(reduireLeMouvement, ONTMouvement.navigation) {
                        chemin.append(route)
                    }
                })
            .ontColumn()
        #else
            // iOS pousse et glisse de lui-même : on ne lui reprend rien.
            return NavigationStack(path: $chemin) {
                contenu
                    .navigationDestination(for: RouteDeVous.self) { route in
                        destination(route)
                    }
            }
            .ontColumn()
        #endif
    }

    /// Ce que l'onglet a poussé. Il appartient à l'app, et c'est tout
    /// l'enjeu : une poussée devient un changement d'état, donc une chose
    /// qu'on peut animer — voir `RouteDeVous` et `ontNavigationAnimee()`.
    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    @State private var chemin: [RouteDeVous] = []

    /// L'écran que chaque route désigne — en un seul endroit, pour qu'on
    /// puisse lire d'un coup tout ce que cet onglet ouvre.
    @ViewBuilder
    private func destination(_ route: RouteDeVous) -> some View {
        switch route {
        case .versetDuJour: DailyVerseSettings(onChange: onDailyChange)
        case .parutions: ParutionsSettings(onParutions: onParutions)
        case .reglagesDeLecture: ReadingSettingsSheet(showsTheme: false)
        case .optionsDePartage: OptionsDePartage()
        case .surlignages: MesSurlignages()
        case .comptesLies: EcranDesComptesLies()
        case .profil: EditeurDuProfil()
        case .registreDesDroits: RightsRegistryScreen()
        case .whatsNew:
            if let notes = ReleaseNotes.running {
                WhatsNewScreen(notes: notes).navigationTitle(route.titre)
            }
        case .licences: LicencesOpenSource()
        case .sourceTexts: SourceTextCredits(witnesses: reading.sources.witnessesInUse())
        case .printedBible:
            #if canImport(UIKit)
                PrintedBibleView()
                    .ontScreen()
                    .navigationTitle(route.titre)
            #else
                EmptyView()
            #endif
        case .catalogue:
            // Le cas existe toujours ; seule la vue dépend de la
            // configuration. Sans la branche `#else`, le `switch` ne rendrait
            // rien en Release et ne compilerait pas.
            #if DEBUG
                DSCatalog()
            #else
                EmptyView()
            #endif
        }
    }

    private var totalVerses: Int { model.verses }
}

/// Le compte et la synchronisation.
///
/// L'ordre des fournisseurs n'est pas cosmétique : « Continuer avec Apple »
/// doit figurer en premier dès qu'un autre fournisseur tiers est proposé —
/// c'est une règle de la revue App Store.
private struct AccountSection: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.ontTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    var spacing = ONTSpacing()

    @State private var confirmingErasure = false
    /// A-t-on copié l'identifiant ? Le bouton le dit, une fois copié.
    ///
    /// Un retour est nécessaire : copier ne produit aucun effet visible, et
    /// sans lui on appuie trois fois en doutant que ça ait marché.

    private var signInLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: spacing.s))
            : AnyLayout(HStackLayout(spacing: spacing.m))
    }

    private var signInShape: AnyShape {
        typeSize.isAccessibilitySize
            ? AnyShape(RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous))
            : AnyShape(Capsule())
    }

    var body: some View {
        @Bindable var account = account

        switch account.state {
        case .signedOut, .failed:
            Section {
                VStack(spacing: spacing.s) {
                    // **Ce que le serveur sait faire**, et non tout ce
                    // qui existe. Un bouton qui ne peut pas aboutir n'a rien à
                    // faire là : le lecteur ne peut pas savoir que les
                    // identifiants manquent chez nous, et l'échec lui
                    // paraîtrait venir du fournisseur.
                    //
                    // Une offre inconnue — hors ligne, ou serveur d'avant la
                    // route — les rend tous : on ne refuse pas ce qu'on ignore.
                    ForEach(account.capacites.fournisseurs, id: \.self) { provider in
                        Button {
                            Task { await account.signIn(with: provider) }
                        } label: {
                            // La capsule est dessinée ici plutôt que laissée à
                            // `.borderedProminent`. Ce style ne colore que le
                            // **titre** du label ; l'icône, elle, garde la
                            // teinte d'accent du formulaire — qui était le
                            // bordeaux de la capsule. L'icône était donc peinte
                            // de la couleur de son propre fond.
                            //
                            // En la posant à la main, le fond et ce qui se pose
                            // dessus viennent de la même paire de rôles et ne
                            // peuvent plus se confondre.
                            // Le texte et l'icône sont en **or** sur le
                            // bordeaux, et non en encre claire : l'or est la
                            // couleur de marque du projet, et ces trois
                            // capsules sont le seul aplat de marque de l'app.
                            //
                            // `onBrandAccent` et non `gold` : sur les thèmes
                            // sombres la capsule **est** l'or, et demander l'or
                            // dessus donnerait un bouton vide.
                            // Une pile et non un `Label` : dans une liste, au
                            // plus grand texte, celui-ci repasse la seconde
                            // ligne sous l'icône, hors de la capsule (#1154).
                            // Et à ces tailles l'icône passe au-dessus : à
                            // côté, elle coupait « Conti-nuer », et la capsule
                            // devenait un ovale de quatre lignes.
                            signInLayout {
                                marqueDe(provider).accessibilityHidden(true)
                                Text("Continuer avec \(provider.label)")
                                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .center : .leading)
                                    // Sans quoi la ligne de liste rabote la
                                    // hauteur, et l'on lit « Continuer a… ».
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                                .foregroundStyle(ONTColors.onBrandAccent(theme.mode))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, spacing.m)
                                .padding(.horizontal, 16)
                                .background(signInShape.fill(ONTColors.brandInk(theme.mode)))
                                .ontSurvol(dans: signInShape, souleve: true)
                                .contentShape(signInShape)
                        }
                        .buttonStyle(.ontPresse)
                    }
                }
                .padding(.vertical, spacing.xs)
            } footer: {
                // L'échec **s'ajoute** à l'explication, il ne la remplace pas.
                //
                // Il la remplaçait : une connexion ratée effaçait donc la seule
                // phrase qui dit que le compte est facultatif, et laissait
                // croire l'app cassée. C'est précisément ce qu'a vu un
                // examinateur de l'App Store le 19 août 2026.
                VStack(alignment: .leading, spacing: spacing.xs) {
                    if case .failed(let message) = account.state {
                        // La braise de la gamme, dans sa pastille — le rouge
                        // du système n'a pas voix dans cette maison, et un
                        // échec se lit sans crier.
                        Text(message)
                            .font(ONTUI.piedDeListe)
                            .foregroundStyle(theme.danger)
                            .padding(.horizontal, spacing.m)
                            .padding(.vertical, spacing.s)
                            .background(theme.dangerSurface, in: .rect(cornerRadius: ONTRadius.refus))
                    }
                    Text(
                        """
                            La lecture, les surlignages et les notes fonctionnent entièrement \
                            sans compte. La connexion ne sert qu'à les retrouver sur un \
                            autre appareil.
                            """
                    )
                        .font(ONTUI.piedDeListe)
                }
            }
            .ontLigneDeCarte()

        // **Aucune section ne s'intitule « Compte »** : la feuille porte déjà ce
        // titre, et l'en-tête le redisait juste dessous (relevé par Android,
        // 24/12/26).
        case .working:
            Section {
                HStack(spacing: spacing.m) {
                    ProgressView()
                    Text("Connexion…").foregroundStyle(.secondary)
                        .font(ONTUI.ligneDeListe)
                }
            }
            .ontLigneDeCarte()

        case .signedIn:
            // **Le profil ouvre le compte, avant la synchronisation.**
            //
            // C'est ce que le lecteur vient voir : « je suis connecté, et
            // voilà qui je suis ». Le consentement et les échanges sont de
            // l'administration — vraie, nécessaire, mais qui ne répond pas à
            // la question qu'on se pose en ouvrant l'écran.
            //
            // **Et seulement connecté.** Un profil vide en tête d'un écran
            // sans compte ne dit rien, là où les trois boutons de connexion
            // disent quoi faire. L'auteur a d'ailleurs pris l'aperçu de
            // développement pour le vrai, ce qui est le signe qu'un profil
            // hors compte n'a pas de sens à cet endroit.
            Section {
                EnTeteDuProfil()
                    .ontCarteDeLigne()

                // ── Les comptes liés, sous le profil ────────────────────────
                //
                // **Une ligne qui mène à l'écran, et non l'écran déplié.**
                // Choix de l'auteur, le 9 décembre 2026, après avoir vu les
                // deux formes côte à côte sur sa capture.
                //
                // La liste dépliée — Apple, Google, GitHub en trois lignes —
                // occupait le milieu des réglages pour une chose qu'on fait
                // une fois. Repliée ici, elle dit *qui est ce compte* juste
                // sous le visage et le nom, c'est-à-dire au seul endroit où
                // l'on se pose la question.
                //
                // Je l'avais d'abord posée **en plus** de la liste, croyant
                // l'écran invisible en production : `EntreeDesComptesLies`
                // vivait derrière un `#if DEBUG`. C'était vrai de ce **lien**,
                // et faux de l'écran, qui était déplié vingt lignes plus bas.
                //
                // > ==J'ai mesuré la porte et conclu sur la pièce.== Puis j'ai
                // > retiré la mauvaise des deux : la forme que l'auteur
                // > voulait garder.
                EntreeDesComptesLies()
            }
            .ontLigneDeCarte()

            // ── L'administration, au-dessus du compte ───────────────────────
            //
            // Placée par l'auteur le 10 décembre 2026 : « juste en haut de la
            // section compte ». Elle ne rend **rien** pour un compte sans le
            // droit `administration` — ni titre ni marge. Voir
            // `AdministrationSection`.
            AdministrationSection()

            Section {
                // Le consentement est explicite et séparé : les annotations
                // d'un lecteur de Bible révèlent des convictions religieuses
                // (RGPD, article 9), et ne peuvent pas partir sur la foi
                // d'une case noyée dans des conditions générales.
                Toggle("Synchroniser mes annotations", isOn: $account.consent)
                    .ontCarteDeLigne()

                if account.consent {
                    Button {
                        Task { await account.synchronise() }
                    } label: {
                        LabeledContent("Synchroniser maintenant") {
                            if account.syncing {
                                ProgressView()
                            } else if let last = account.lastSync {
                                Text(last.formatted(date: .omitted, time: .shortened))
                                    .foregroundStyle(.secondary)
                                    .font(ONTUI.ligneDeListe)
                            }
                        }
                    }
                    .disabled(account.syncing)
                }
            } footer: {
                // **La phrase dit maintenant ce que l'interrupteur ne retient
                // pas**, et c'est la moitié qui manquait.
                //
                // Elle nommait les surlignages ; il retenait aussi le profil,
                // dans les deux sens. Un Mac connecté affichait « Ajouter
                // votre nom » devant un profil qui attendait sur le serveur.
                //
                // Dire ce qu'on garde ne suffit pas : il faut dire ce qu'on
                // laisse passer, sinon le lecteur suppose — et il suppose au
                // pire, parce que c'est ce qu'un réglage de confidentialité
                // lui apprend à faire.
                Text(
                    """
                        Vos surlignages et vos notes disent ce que vous lisez et ce qui vous \
                        arrête. Tant que cet interrupteur est éteint, ils ne quittent pas \
                        cet appareil. Votre nom et votre portrait, eux, suivent votre \
                        compte sur tous vos appareils.
                        """
                )
                    .font(ONTUI.piedDeListe)
            }
            .ontLigneDeCarte()

            // `ComptesLies()` était déplié ici, entre les réglages. Il vit
            // désormais derrière une ligne posée sous l'en-tête du profil —
            // voir plus haut. Son voisin d'alors, l'identifiant du compte, est
            // parti avec `@nom`.

            // ── Plus d'UUID à l'écran ───────────────────────────────────────
            //
            // Cette section montrait l'identifiant interne du compte, avec un
            // bouton « Copier ». Elle existait pour une raison réelle : un
            // droit s'accordait par `ONT_DROITS`, qui ne connaissait que cet
            // identifiant — et on ne peut pas s'accorder un droit sur un
            // nombre qu'on n'a aucun moyen de voir.
            //
            // **Depuis PRO-188, un droit s'accorde par le nom d'usage :**
            //
            //     ONT_DROITS="@gloiiire_=atelier"
            //
            // L'UUID n'a donc plus de raison de paraître. L'auteur l'a dit le
            // 9 décembre 2026 : « enlève aussi l'UUID qui est dans l'app, c'est
            // vraiment pas UX de faire ça — en plus maintenant ça marche avec
            // l'username ».
            //
            // > ==Une affordance posée pour contourner un manque doit partir
            // > avec le manque.== Sinon elle reste, et chacun suppose qu'elle
            // > sert encore à quelque chose — personne n'ose retirer ce qu'on
            // > ne comprend plus.
            //
            // Le nom d'usage est déjà à l'écran, en tête de ce même onglet,
            // dans l'en-tête du profil. Il n'y a rien à remettre à la place :
            // la fonctionnalité a cessé d'avoir besoin d'une ligne à elle.
            //
            // `IdentifiantDuCompte` reste dans ONTKit, avec ses épreuves : il
            // lit le `sub` d'un jeton, ce qui sert ailleurs et resservira. Ce
            // qui part est son affichage.

            Section {
                Button("Se déconnecter") { account.signOutVoluntarily() }
                    .ontCarteDeLigne()
                // La braise et non le rouge du système — même refus, même voix.
                Button("Supprimer mon compte", role: .destructive) {
                    confirmingErasure = true
                }
                .tint(theme.danger)
                .ontCarteDeLigne()
            } footer: {
                Text(
                    """
                        La suppression efface la copie sur le serveur. Vos annotations restent \
                        sur cet appareil.
                        """
                )
                    .font(ONTUI.piedDeListe)
            }
            .ontLigneDeCarte()
            .confirmDeletion($confirmingErasure) {
                Task { await account.eraseAccount() }
            }
        }
    }

    /// **La marque du fournisseur**, de la même main pour les trois.
    ///
    /// Les trois viennent d'Ionicons — voir `ONTLogoDeConnexion` pour ce que
    /// chacune remplace et ce que l'écart engage.
    @ViewBuilder
    private func marqueDe(_ provider: AuthProvider) -> some View {
        let teinte = ONTColors.onBrandAccent(theme.mode)
        if let nom = ONTLogoDeConnexion.Nom(provider) {
            ONTLogoDeConnexion.marque(nom, cote: ONTUI.points(20), teinte: teinte)
        } else {
            // Apple : le symbole du système, qui est ici le mark sanctionné.
            Image(systemName: "apple.logo").foregroundStyle(teinte)
        }
    }
}

extension View {
    fileprivate func confirmDeletion(
        _ presented: Binding<Bool>,
        action: @escaping () -> Void
    ) -> some View {
        confirmationDialog(
            "Supprimer le compte ?",
            isPresented: presented,
            titleVisibility: .visible
        ) {
            Button("Supprimer", role: .destructive, action: action)
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(
                """
                    La copie de vos annotations sur le serveur sera effacée définitivement, \
                    ainsi que votre profil sur cet appareil — photo, nom et bio. \
                    Vos surlignages, eux, restent sur l'appareil.
                    """
            )
                .font(ONTUI.ligneDeListe)
        }
    }
}
