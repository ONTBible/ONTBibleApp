import ONTDesignSystem
import ONTKit
import SwiftUI

// MARK: - L'entrée, dans l'onglet Compte

/// La section « Administration » de l'onglet Compte — visible seulement pour un
/// compte qui porte le droit `administration`.
///
/// # Ce n'est pas une garde
///
/// Le registre est refusé en 403 par le serveur à qui n'a pas le droit, quoi
/// que l'app affiche. Cette section ne fait que **ne pas proposer** ce qui
/// serait refusé. D'où ses deux choix :
///
/// - **rien du tout** pour un compte sans le droit — ni titre, ni marge, ni
///   ligne grisée. Une entrée désactivée dirait à chaque lecteur qu'un écran
///   existe et lui est fermé ;
/// - **masquée sur panne** de `/droits`, plutôt qu'une erreur : un lecteur
///   ordinaire n'a rien à apprendre d'une panne d'un écran qui ne le concerne
///   pas.
///
/// Demandée par l'auteur le 10 décembre 2026 : « pour ceux qui ont le
/// entitlement admin je veux qu'un élément d'interface supplémentaire
/// apparaisse dans account […] juste en haut de la section compte ». Le site
/// porte la même entrée vers `/admin`.
struct AdministrationSection: View {
    @Environment(AccountModel.self) private var account

    var body: some View {
        if account.canAdminister {
            Section {
                // Une **valeur**, et non la vue : sur le Mac, la pile est
                // `ONTPileAnimee`, où un `NavigationLink` nu n'a aucune pile
                // à qui parler. Voir `RouteDeVous`.
                ONTLienDePile(RouteDeVous.registreDesDroits) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Registre des droits")
                            Text("Qui porte quel droit")
                                .font(ONTUI.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "person.badge.key")
                    }
                    .ontCarteDeLigne()
                }
            } header: {
                Text("Administration").font(ONTUI.enteteDeListe)
            }
            .ontLigneDeCarte()
        }
    }
}

// MARK: - L'écran du registre

/// Le registre des droits — *qui* porte *quoi* —, et l'endroit où on le change.
///
/// # Tout se fait dans cette vue
///
/// Demandé par Gloire le 10 décembre 2026 : « je veux pouvoir tout faire
/// directement dans cette view ». Les interrupteurs sont dans les lignes,
/// « Ajouter une personne » est une section de la même liste, et le journal
/// suit en bas ; seule la confirmation d'un retrait se pose par-dessus. Android
/// et le site reproduisent ces choix.
///
/// # Ce que l'écran affiche est ce que le serveur a rendu
///
/// Voir `RightsEditor`. Un droit du **socle** n'est jamais un interrupteur : la
/// route ne le retirerait pas, et l'écran mentirait. Une ligne qui ne dit pas
/// son socle reste en lecture seule.
///
/// # Le motif du design system, et pas une carte à soi
///
/// Le premier jet tassait les informations d'un sujet dans **une seule**
/// rangée, avec sa propre police et son propre espacement. Rien de faux, mais
/// rien de l'app — l'auteur l'a vu au premier coup d'œil, le 10 décembre 2026 :
/// « aligne l'UI de la page avec le reste des views, vérifie le design
/// système ». D'où le motif de `YouTab` et de `TermSheet` :
///
/// - **une information, une rangée**, chacune `.ontCarteDeLigne()` ;
/// - la valeur en `ONTUI.ligneDeListe` ;
/// - le sujet en **en-tête de section**, en `ONTUI.enteteDeListe`.
///
/// # La rangée qui justifie l'écran
///
/// « Désigne un compte : non » est la seule information qui révèle un sujet mal
/// orthographié dans `ONT_DROITS` — `@gloiiire` au lieu de `@gloiiire_` passe
/// tous les autres contrôles. Elle ne paraît que lorsqu'elle avertit : en
/// couleur du danger pour « non », de l'avertissement pour « non vérifié »,
/// parce que ce n'est pas une accusation : la table n'a pas répondu.
struct RightsRegistryScreen: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.ontTheme) private var theme
    private var spacing = ONTSpacing()

    @State private var editor = RightsEditor()
    @State private var pendingRemoval: PendingRemoval?
    @State private var newSubject = ""
    @State private var newRights: Set<String> = []
    @State private var reloading = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Le haut de la liste, où le bouton « Actualiser » ramène.
    private static let top = "haut-du-registre"

    private func reloadFromTop(_ proxy: ScrollViewProxy) async {
        // En mouvement réduit, la remontée se fait d'un coup.
        withAnimation(reduceMotion ? nil : .default) {
            proxy.scrollTo(Self.top, anchor: .top)
        }
        reloading = true
        await editor.reload(using: account)
        reloading = false
    }

    /// Un retrait qui attend sa confirmation.
    private struct PendingRemoval: Identifiable {
        let entry: RegistryEntry
        let right: String
        var id: String { "\(entry.id)|\(right)" }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                switch editor.load {
                case .loading:
                    Section {
                        HStack(spacing: spacing.m) {
                            ProgressView()
                            Text("Lecture du registre…")
                                .foregroundStyle(.secondary)
                                .font(ONTUI.ligneDeListe)
                        }
                        .ontCarteDeLigne()
                    }
                    .ontLigneDeCarte()

                case .loaded:
                    introduction
                    ForEach(editor.entries) { entry in
                        entrySection(entry)
                    }
                    designationNote
                    addSection
                    journalSection

                case .failed(let error):
                    Section {
                        Text(readMessage(for: error))
                            .font(ONTUI.ligneDeListe)
                            .ontCarteDeLigne()
                        // Réessayer ne changera rien à un refus de droit : le
                        // bouton n'est proposé que lorsqu'il peut servir.
                        if error != .forbidden {
                            Button("Réessayer") { Task { await editor.reload(using: account) } }
                                .ontCarteDeLigne()
                        }
                    }
                    .ontLigneDeCarte()
                }
            }
            .ontListeDeCartes()
            .ontScreen()
            .navigationTitle("Registre des droits")
            .ontTitreCompact()
            .ontRetourAuBalayage()
            // ## Recharger, d'où que l'on soit
            //
            // Demandé par Gloire le 10 décembre 2026, capture d'une autre app à
            // l'appui : un bouton en haut à droite, qui remonte en haut de la
            // liste **et** recharge. Tirer vers le bas demandait d'être déjà
            // en haut ; le bouton marche depuis le journal comme depuis le
            // premier sujet. Le geste de tirer reste.
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await reloadFromTop(proxy) }
                    } label: {
                        if reloading {
                            ProgressView()
                        } else {
                            Label("Actualiser", systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(reloading)
                }
            }
            .task { await editor.reload(using: account) }
            .refreshable { await editor.reload(using: account) }
            .confirmationDialog(
                removalTitle,
                isPresented: Binding(
                    get: { pendingRemoval != nil },
                    set: { if !$0 { pendingRemoval = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingRemoval
            ) { removal in
                Button("Retirer", role: .destructive) {
                    Task {
                        await editor.set(removal.right, to: false, for: removal.entry, using: account)
                    }
                }
                Button("Annuler", role: .cancel) {}
            } message: { _ in
                Text("Le changement sera inscrit au journal.")
                    .font(ONTUI.ligneDeListe)
            }
        }
    }

    // MARK: - Ce que le site dit aussi

    /// Mis à hauteur de la page d'administration du site, le 10 décembre 2026 :
    /// « y a plus de détail sur la webapp que sur l'app, règle ça ».
    private var introduction: some View {
        Section {
            Text("Ce que le serveur sait des droits, au moment où cette page a été demandée.")
                .id(Self.top)
                .font(ONTUI.piedDeListe)
                .foregroundStyle(.secondary)
                .listRowInsets(.init(top: 4, leading: 16, bottom: 4, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
    }

    private var designationNote: some View {
        Section {
            Text(
                "Un sujet qui ne désigne personne n'est pas une erreur de configuration visible : il entre dans le registre sans déclencher aucune alerte, et les journaux du serveur diront que tout va bien. Cet écran est le seul endroit où ça se voit."
            )
            .font(ONTUI.piedDeListe)
            .foregroundStyle(.secondary)
            .listRowInsets(.init(top: 4, leading: 16, bottom: 4, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Une personne du registre

    private func entrySection(_ entry: RegistryEntry) -> some View {
        Section {
            LabeledContent("Nature") {
                kindLabel(of: entry).font(ONTUI.ligneDeListe)
            }
            .ontCarteDeLigne()

            if let currentName = entry.currentNameAsWritten {
                LabeledContent("Nom actuel") {
                    Text(verbatim: currentName).font(ONTUI.ligneDeListe)
                }
                .ontCarteDeLigne()
            }

            LabeledContent("Désigne un compte") {
                designation(of: entry).font(ONTUI.ligneDeListe)
            }
            .ontCarteDeLigne()

            ForEach(displayedRights(of: entry), id: \.self) { right in
                rightRow(right, of: entry)
                    .ontCarteDeLigne()
            }
        } header: {
            // L'identifiant se lit au caractère près, et se copie : c'est lui
            // qu'on recopie dans `ONT_DROITS`.
            Text(entry.asWritten)
                .font(ONTUI.enteteDeListe)
                .monospaced(entry.kind == .identifier)
                .textSelection(.enabled)
        } footer: {
            if let failure = editor.failures[entry.id] {
                writeMessage(for: failure)
                    .font(ONTUI.piedDeListe)
                    .foregroundStyle(theme.danger)
            } else if !entry.isEditable {
                Text("Ce serveur ne dit pas d'où viennent ces droits : lecture seule.")
                    .font(ONTUI.piedDeListe)
            }
        }
        .ontLigneDeCarte()
    }

    /// Les droits connus, dans l'ordre de l'écran, puis ceux qu'un serveur plus
    /// récent connaîtrait et que l'app ne nomme pas encore.
    private func displayedRights(of entry: RegistryEntry) -> [String] {
        AccountRight.all + entry.rights.filter { !AccountRight.all.contains($0) }.sorted()
    }

    // ## Des rangées tracées à la main, et non un `LabeledContent`
    //
    // Le premier jet posait un `Label` (cadenas et « socle ») dans le contenu
    // d'un `LabeledContent`. Sur l'iPhone de Gloire, en grande taille de texte,
    // chaque rangée verrouillée prenait trois fois sa hauteur, le vide sous le
    // titre (capture du 10 décembre 2026). Une `HStack` explicite se dispose
    // pareil à toutes les tailles.
    @ViewBuilder
    private func rightRow(_ right: String, of entry: RegistryEntry) -> some View {
        if entry.baseRights?.contains(right) == true {
            HStack(alignment: .firstTextBaseline, spacing: spacing.m) {
                rightTitle(right)
                Spacer(minLength: spacing.m)
                HStack(spacing: spacing.xs) {
                    Image(systemName: "lock.fill").imageScale(.small)
                    Text("socle")
                }
                .font(ONTUI.ligneDeListe)
                .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint("Vient du serveur : ne se retire pas depuis l'app.")
        } else if entry.canToggle(right) {
            Toggle(isOn: Binding(
                get: { editor.isOn(right, for: entry) },
                set: { on in
                    if on {
                        Task { await editor.set(right, to: true, for: entry, using: account) }
                    } else {
                        pendingRemoval = PendingRemoval(entry: entry, right: right)
                    }
                }
            )) {
                HStack(spacing: spacing.s) {
                    rightTitle(right)
                    if editor.isInFlight(right, for: entry) {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .disabled(editor.isBusy(entry))
        } else {
            HStack(alignment: .firstTextBaseline, spacing: spacing.m) {
                rightTitle(right)
                Spacer(minLength: spacing.m)
                Image(systemName: entry.rights.contains(right) ? "checkmark" : "minus")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(entry.rights.contains(right) ? Text("oui") : Text("non"))
            }
        }
    }

    /// Le droit, et ce qu'il ouvre — comme le site l'écrit.
    private func rightTitle(_ right: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            rightName(right).font(ONTUI.ligneDeListe)
            if let description = rightDescription(right) {
                description
                    .font(ONTUI.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func rightDescription(_ right: String) -> Text? {
        switch right {
        case AccountRight.workshop: Text("le texte non relu")
        case AccountRight.administration: Text("cet écran")
        default: nil
        }
    }

    private func kindLabel(of entry: RegistryEntry) -> Text {
        switch entry.kind {
        case .name: Text("Nom d'usage")
        case .identifier: Text("Identifiant")
        case nil: Text(verbatim: entry.rawKind)
        }
    }

    @ViewBuilder
    private func designation(of entry: RegistryEntry) -> some View {
        switch entry.designates {
        case true?:
            Text("oui").foregroundStyle(theme.succes)
        case false?:
            Text("non").foregroundStyle(theme.danger).bold()
        case nil:
            Text("non vérifié").foregroundStyle(theme.avertissement)
        }
    }

    // MARK: - Ajouter une personne

    private var addSection: some View {
        Section {
            VStack(alignment: .leading, spacing: spacing.xs) {
                Text("Nom d'usage (avec @) ou identifiant complet")
                    .font(ONTUI.caption)
                    .foregroundStyle(.secondary)
                TextField("@nom", text: $newSubject)
                    .font(ONTUI.ligneDeListe)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
            }
            .ontCarteDeLigne()

            ForEach(AccountRight.all, id: \.self) { right in
                Toggle(isOn: Binding(
                    get: { newRights.contains(right) },
                    set: { on in
                        if on { newRights.insert(right) } else { newRights.remove(right) }
                    }
                )) {
                    rightTitle(right)
                }
                .ontCarteDeLigne()
            }

            Button {
                Task {
                    if await editor.add(subject: newSubject, rights: newRights, using: account) {
                        newSubject = ""
                        newRights = []
                    }
                }
            } label: {
                HStack(spacing: spacing.s) {
                    Text("Ajouter").font(ONTUI.ligneDeListe)
                    if editor.adding {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .disabled(!canAdd)
            .ontCarteDeLigne()
        } header: {
            Text("Ajouter une personne").font(ONTUI.enteteDeListe)
        } footer: {
            if let failure = editor.addFailure {
                writeMessage(for: failure)
                    .font(ONTUI.piedDeListe)
                    .foregroundStyle(theme.danger)
            }
        }
        .ontLigneDeCarte()
    }

    private var canAdd: Bool {
        !newSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !newRights.isEmpty
            && !editor.adding
    }

    // MARK: - Le journal

    private var journalSection: some View {
        Section {
            if editor.journal.isEmpty, editor.journalFailure == nil {
                Text("Aucun changement n'a encore été fait depuis un écran.")
                    .font(ONTUI.ligneDeListe)
                    .foregroundStyle(.secondary)
                    .ontCarteDeLigne()
            }
            ForEach(editor.journal) { line in
                journalRow(line).ontCarteDeLigne()
            }
        } header: {
            Text("Journal des changements").font(ONTUI.enteteDeListe)
        } footer: {
            if editor.journalFailure != nil {
                Text("Le journal n'a pas pu être lu.")
                    .font(ONTUI.piedDeListe)
                    .foregroundStyle(theme.avertissement)
            }
        }
        .ontLigneDeCarte()
    }

    private func journalRow(_ line: RightsJournalEntry) -> some View {
        VStack(alignment: .leading, spacing: spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(line.subjectAsWritten)
                    .font(ONTUI.ligneDeListe)
                    .monospaced(line.rawKind == RegistryEntry.Kind.identifier.rawValue)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: spacing.m)
                if let date = line.date {
                    Text(date, format: .dateTime.day().month(.abbreviated).hour().minute())
                        .font(ONTUI.caption)
                        .foregroundStyle(.secondary)
                }
            }
            // Côte à côte quand ça tient, l'un sous l'autre aux grandes tailles
            // de texte.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: spacing.m) { changes(of: line) }
                VStack(alignment: .leading, spacing: spacing.xs) { changes(of: line) }
            }
            .font(ONTUI.caption)
            Text("par \(editor.authorLabel(line.author))")
                .font(ONTUI.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func changes(of line: RightsJournalEntry) -> some View {
        ForEach(line.added, id: \.self) { right in
            Label { rightName(right) } icon: { Image(systemName: "plus.circle.fill") }
                .foregroundStyle(theme.succes)
                .accessibilityLabel(Text("Ajouté : \(rightName(right))"))
        }
        ForEach(line.removed, id: \.self) { right in
            Label { rightName(right) } icon: { Image(systemName: "minus.circle.fill") }
                .foregroundStyle(theme.danger)
                .accessibilityLabel(Text("Retiré : \(rightName(right))"))
        }
        if line.added.isEmpty, line.removed.isEmpty {
            Text("aucun changement").foregroundStyle(.secondary)
        }
    }

    // MARK: - Les mots

    private func rightName(_ right: String) -> Text {
        switch right {
        case AccountRight.workshop: Text("Atelier")
        case AccountRight.administration: Text("Administration")
        default: Text(verbatim: right)
        }
    }

    private var removalTitle: Text {
        guard let removal = pendingRemoval else { return Text(verbatim: "") }
        let subject = removal.entry.asWritten
        switch removal.right {
        case AccountRight.workshop:
            return Text("Retirer l'atelier à \(subject) ?")
        case AccountRight.administration:
            return Text("Retirer l'administration à \(subject) ?")
        default:
            return Text("Retirer « \(removal.right) » à \(subject) ?")
        }
    }

    private func readMessage(for error: RightsError) -> LocalizedStringKey {
        switch error {
        case .forbidden:
            "Ce compte n'a pas le droit de lire le registre."
        case .notSignedIn:
            "La session a expiré. Reconnectez-vous pour lire le registre."
        case .offline:
            "Le serveur n'a pas répondu."
        case .server, .refused:
            "Le serveur n'a pas pu rendre le registre."
        }
    }

    private func writeMessage(for error: RightsError) -> Text {
        switch error {
        case .forbidden:
            Text("Ce compte n'a pas le droit de modifier le registre.")
        case .notSignedIn:
            Text("La session a expiré. Reconnectez-vous pour modifier le registre.")
        case .offline:
            Text("Le serveur n'a pas répondu.")
        case .server:
            Text("Le serveur n'a pas pu enregistrer ce changement.")
        case .refused(let reason) where reason.isEmpty:
            Text("Le serveur a refusé cette demande.")
        case .refused(let reason):
            Text("Le serveur a refusé : \(reason)")
        }
    }
}
