import ONTDesignSystem
import ONTKit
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

        return NavigationStack {
            List {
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
                    NavigationLink {
                        DailyVerseSettings(onChange: onDailyChange)
                    } label: {
                        Label("Verset du jour", systemImage: "sun.horizon")
                            .ontCarteDeLigne()
                    }
                    NavigationLink {
                        ParutionsSettings(onParutions: onParutions)
                    } label: {
                        Label("Parutions", systemImage: "book.closed")
                            .ontCarteDeLigne()
                    }
                }
                .ontLigneDeCarte()
                .ontApparition(1)

                Section(header: Text("Lecture").font(ONTUI.enteteDeListe)) {
                    NavigationLink {
                        ReadingSettingsSheet()
                    } label: {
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
                    NavigationLink {
                        OptionsDePartage()
                    } label: {
                        Label("Options de partage", systemImage: "square.and.arrow.up")
                            .ontCarteDeLigne()
                    }
                    NavigationLink {
                        MesSurlignages()
                    } label: {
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
                        Label("Le français reçu", systemImage: "character.book.closed")
                    }
                    .ontCarteDeLigne()
                } header: {
                    Text("Le Corpus")
                        .font(ONTUI.enteteDeListe)
                } footer: {
                    Text(
                        "Allumé, les livres portent le nom qu'on leur connaît — "
                            + "« Apocalypse », « la Loi », « Chapitre 7 ». Éteint, ils "
                            + "portent ce que leur nom hébreu veut dire : « le machazeh "
                            + "de Yohanan », « la Fondation », « Parashah 7 ».\n\n"
                            + "L'écart entre les deux n'est pas une nuance de traduction. "
                            + "La torah est l'instruction qui vise ; le grec l'a rendue par "
                            + "nomos, le code qui contraint, et le français en a hérité "
                            + "« la Loi ».\n\n"
                            + "Ce réglage est une béquille, et il est allumé pour qu'on "
                            + "puisse marcher avant de savoir. En l'éteignant, des mots "
                            + "apparaissent que vous n'avez peut-être jamais lus — parashah, "
                            + "la division que le scribe hébreu traçait en laissant un blanc, "
                            + "mille ans avant qu'on numérote des chapitres."
                    )
                        .font(ONTUI.piedDeListe)
                }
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
                        "La Bible ONT est une restitution en cours. Le corpus s'étend "
                            + "à mesure que les "
                            + LibelleDUnite.noms(french: reading.preferences.french)
                            + " sont verrouillés."
                    )
                        .font(ONTUI.piedDeListe)
                }
                .ontLigneDeCarte()
                .ontApparition(4)

                #if DEBUG
                Section {
                    NavigationLink {
                        DSCatalog()
                    } label: {
                        Label("Design system", systemImage: "paintpalette")
                            .ontCarteDeLigne()
                    }
                    // L'éditeur n'existe qu'une fois connecté, et une
                    // connexion réelle demande un fournisseur, un compte et un
                    // aller-retour réseau. Cette entrée le rend visible sans
                    // rien simuler : le profil est **local**, il se remplit et
                    // se relit à l'identique.
                    NavigationLink {
                        EditeurDuProfil()
                    } label: {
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

                Section(header: Text("Crédits").font(ONTUI.enteteDeListe)) {
                    // Le nom public, et jamais le nom fonctionnel.
                    //
                    // « Sha'eliel » est interne au vault : c'est le nom sous
                    // lequel l'auteur travaille, pas celui sous lequel il
                    // signe. Cet écran est la seule page de l'app où le crédit
                    // paraît, donc le seul endroit où la confusion se voyait.
                    LabeledContent("Traduction", value: "Gloire Bikouta").ontCarteDeLigne()
                    LabeledContent("Hébreu", value: "Ezra SIL — SIL Open Font License")
                        .ontCarteDeLigne()
                    LabeledContent("Titres", value: "Frank Ruhl Libre — OFL").ontCarteDeLigne()
                }
                .ontLigneDeCarte()
                .ontApparition(6)
            }
            .ontListeDeCartes()
            .ontScreen()
            .navigationTitle("Vous")
            // Demander à l'ouverture de l'onglet, pas au lancement de l'app :
            // c'est le seul écran qui s'en sert, et un lecteur qui n'y vient
            // jamais n'a pas à payer un appel réseau.
            //
            // `.task` et non `.onAppear` : il s'annule si le lecteur repart
            // avant la réponse, et il ne relance pas à chaque retour.
            .task { await account.negocier() }
        }
        .ontColumn()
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
    var spacing = ONTSpacing()

    @State private var confirmingErasure = false
    /// A-t-on copié l'identifiant ? Le bouton le dit, une fois copié.
    ///
    /// Un retour est nécessaire : copier ne produit aucun effet visible, et
    /// sans lui on appuie trois fois en doutant que ça ait marché.
    @State private var identifiantCopie = false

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
                            Label {
                                Text("Continuer avec \(provider.label)")
                            } icon: {
                                marqueDe(provider)
                            }
                                .foregroundStyle(ONTColors.onBrandAccent(theme.mode))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, spacing.m)
                                .background(
                                    Capsule().fill(ONTColors.brandInk(theme.mode))
                                )
                                .ontSurvol(dans: Capsule(), souleve: true)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.ontPresse)
                    }
                }
                .padding(.vertical, spacing.xs)
            } header: {
                Text("Compte")
                    .font(ONTUI.enteteDeListe)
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
                        "La lecture, les surlignages et les notes fonctionnent entièrement "
                            + "sans compte. La connexion ne sert qu'à les retrouver sur un "
                            + "autre appareil."
                    )
                        .font(ONTUI.piedDeListe)
                }
            }
            .ontLigneDeCarte()

        case .working:
            Section(header: Text("Compte").font(ONTUI.enteteDeListe)) {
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

                // ── Les comptes liés, hors du `#if DEBUG` ───────────────────
                //
                // L'entrée vivait dans la section « Développement », donc
                // **n'existait pas dans un build de production**. Le backend
                // sait rattacher une identité depuis le matin du 9 décembre
                // 2026 (#411), et aucune porte n'y menait.
                //
                // Le défaut s'est vu par son effet : la session du site a
                // mesuré un compte web **vide** pendant que l'iPhone avait
                // tout — deux `sub` Apple pour un seul lecteur. Le remède
                // existait, hors d'atteinte.
                //
                // > ==Une fonctionnalité qu'aucun écran n'ouvre n'est pas une
                // > fonctionnalité, c'est une intention.== Le code la rend
                // > vraie pour le serveur, pas pour le lecteur.
                //
                // **Et seulement connecté** : rattacher suppose un compte à
                // qui rattacher. Hors session, les trois boutons de connexion
                // disent déjà quoi faire, et une seconde entrée vers la même
                // chose ferait hésiter.
                EntreeDesComptesLies()
            }
            .ontLigneDeCarte()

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
            } header: {
                Text("Compte")
                    .font(ONTUI.enteteDeListe)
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
                    "Vos surlignages et vos notes disent ce que vous lisez et ce qui vous "
                        + "arrête. Tant que cet interrupteur est éteint, ils ne quittent pas "
                        + "cet appareil. Votre nom et votre portrait, eux, suivent votre "
                        + "compte sur tous vos appareils."
                )
                    .font(ONTUI.piedDeListe)
            }
            .ontLigneDeCarte()

            // Les comptes rattachés — Apple, Google, GitHub.
            //
            // Posé juste avant l'identifiant : les deux disent « qui est ce
            // compte », l'un par ses portes d'entrée, l'autre par son nom
            // interne. Les séparer par le reste des réglages ferait chercher.
            ComptesLies()

            // ── L'identifiant du compte, pour s'accorder un droit ────────────
            //
            // Un droit s'accorde sur le déploiement par `ONT_DROITS`, qui
            // désigne un compte par son identifiant interne — un UUID engendré
            // par le backend, et non le `sub` du fournisseur.
            //
            // **Sans cette ligne, le mécanisme serait inutilisable** : on ne
            // peut pas s'accorder un droit sur un identifiant qu'on n'a aucun
            // moyen de voir. C'est le dernier maillon de la chaîne des droits,
            // et le plus facile à oublier — tout le reste compile sans lui.
            //
            // Lu dans le jeton, sans réseau : un JWT est signé et non chiffré,
            // et son porteur peut lire sa propre charge utile. Voir
            // `IdentifiantDuCompte` — ceci lit une donnée, ça ne vérifie rien.
            if let jeton = account.session?.accessToken,
                let identifiant = IdentifiantDuCompte.depuis(jeton)
            {
                Section {
                    // Copiable d'un geste : un UUID se recopie mal à la main,
                    // et une faute de frappe rend un `403` que rien ne
                    // distingue d'un droit non accordé.
                    Button {
                        #if canImport(UIKit)
                            UIPasteboard.general.string = identifiant
                        #endif
                        identifiantCopie = true
                    } label: {
                        LabeledContent("Identifiant du compte") {
                            Text(identifiantCopie ? "Copié" : "Copier")
                                .font(ONTUI.ligneDeListe)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .ontCarteDeLigne()

                    // L'identifiant lui-même, en chiffres à largeur fixe.
                    //
                    // `monospaced` parce qu'un UUID se relit caractère par
                    // caractère pour le vérifier, et qu'une police
                    // proportionnelle fait se ressembler `l`, `1` et `I`.
                    Text(identifiant)
                        .font(ONTUI.ligneDeListe)
                        .monospaced()
                        .textSelection(.enabled)
                        .foregroundStyle(.secondary)
                        .ontCarteDeLigne()
                } header: {
                    Text("Atelier")
                        .font(ONTUI.enteteDeListe)
                } footer: {
                    Text(
                        "Cet identifiant désigne ce compte sur le serveur. "
                            + "Il sert à lui accorder l'accès aux textes en cours "
                            + "d'écriture, qui ne sont pas publiés."
                    )
                    .font(ONTUI.piedDeListe)
                }
                .ontLigneDeCarte()
            }

            Section {
                Button("Se déconnecter") { account.signOut() }
                    .ontCarteDeLigne()
                // La braise et non le rouge du système — même refus, même voix.
                Button("Supprimer mon compte", role: .destructive) {
                    confirmingErasure = true
                }
                .tint(theme.danger)
                .ontCarteDeLigne()
            } footer: {
                Text(
                    "La suppression efface la copie sur le serveur. Vos annotations restent "
                        + "sur cet appareil."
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
                "La copie de vos annotations sur le serveur sera effacée définitivement, "
                    + "ainsi que votre profil sur cet appareil — photo, nom et bio. "
                    + "Vos surlignages, eux, restent sur l'appareil."
            )
                .font(ONTUI.ligneDeListe)
        }
    }
}
