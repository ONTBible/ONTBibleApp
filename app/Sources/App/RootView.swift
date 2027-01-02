import ChuqqotFeature
import LexiconFeature
import ONTData
import ONTDesignSystem
import ONTKit
import QahalFeature
import ReadingFeature
import SearchFeature
import SwiftUI
import WidgetKit
import YouFeature

/// La racine de l'app.
///
/// Quatre onglets. **Qahal** (קָהָל — l'assemblée) porte la part
/// communautaire ; **Bible** la lecture ; **Lexique** les intraduisibles ;
/// **Vous** le compte.
///
/// La `TabView` d'iOS 26 rend le Liquid Glass nativement — c'est ce qu'on ne
/// pouvait pas obtenir sans passer par SwiftUI.
///
/// ## Sur iPad, la barre se range sur le côté
///
/// `.sidebarAdaptable` — la même bascule que Music : sur iPhone, la barre
/// flottante ne bouge pas ; sur iPad, un bouton la change en barre latérale.
/// Et la barre latérale a de la place pour ce que quatre onglets ne peuvent
/// pas porter : les livres, directement.
struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(ReadingModel.self) private var reading
    @Environment(Composition.self) private var composition
    @Environment(RecentsModel.self) private var recents
    @Environment(\.horizontalSizeClass) private var largeur
    @State private var compteOuvert = false
    private var espace = ONTSpacing()
    @State private var isDrawerOpen = false
    /// Le champ de la barre d'onglets est-il actif ? Voir `SystemSearchField`.
    @State private var isSearchPresented = false
    /// Compte les ouvertures du panneau : Qahal y rejoue son arrivée, comme
    /// il la jouait quand il était un onglet.
    @State private var drawerOpenings = 0

    /// Les mots brefs après une action — « Copié », « Surligné · Annuler ».
    @State private var messages = BriefMessages()

    var body: some View {
        @Bindable var router = router

        #if DEBUG
            // ## Un écran seul, pour pouvoir le regarder
            //
            // `simctl` ne sait pas toucher l'écran : atteindre « Vous →
            // Développement → Comptes liés » demanderait trois gestes que rien
            // ne peut faire à notre place.
            //
            //     xcrun simctl launch <sim> com.labibleont.ONT -ecran comptes-lies
            //
            // Le patron des drapeaux de vitrine, et la même raison : ==ce qu'on
            // ne peut pas regarder sans tout monter ne se regarde jamais.==
            //
            // En DEBUG seulement. Un chemin qui remplace la racine de l'app n'a
            // rien à faire dans ce qui part chez un lecteur.
            if EcranSeul.nom() != nil {
                EcranSeul.demande()
            } else {
                pile
            }
        #else
            pile
        #endif
    }

    @ViewBuilder
    private var pile: some View {
        VStack(spacing: 0) {
            tabs
        }
        // ## L'atelier se synchronise depuis la racine, qui existe toujours
        //
        // (Le bandeau de l'atelier a laissé place à une notification d'iOS le
        // 10 décembre 2026 — voir `SystemNotifications`. L'histoire qui suit
        // reste vraie de la tâche.)
        //
        // Ce `.task` vivait sur le bandeau. Or le bandeau est un `Group` qui ne
        // contient rien tant qu'il n'y a rien à annoncer, et un `Group` pose
        // ses modificateurs sur ses enfants : sans enfant, la tâche ne partait
        // jamais. Il n'y avait donc jamais rien à annoncer, et l'atelier ne
        // descendait sur aucun iPhone. Mesuré le 10 décembre 2026 : aucun
        // dossier `atelier` dans le conteneur de l'app de Gloire, avec une
        // session valide et le droit. Les tests d'interface ne le voyaient
        // pas : ils forcent le bandeau, et la tâche partait alors. PRO-282.
        //
        // Au lancement, parce que c'est au lancement que le dossier du corpus
        // est choisi : un atelier descendu maintenant sera lu la prochaine
        // fois. Pas de tâche d'arrière-plan : le manifeste fait deux cents
        // octets, et le demander coûte moins que de décider quand le demander.
        .task { if composition.space == .mine { await composition.workshop.synchroniser() } }
    }

    /// **Sur l'iPhone, Qahal et le compte vivent sous la vue principale.**
    ///
    /// Décision de Gloire, le 11 décembre 2026, devant les apps Claude et
    /// ChatGPT : la barre d'onglets glisse comme une carte et découvre Qahal
    /// dessous — par le bouton ☰ de chaque onglet, ou d'un glissement vers la
    /// droite n'importe où sur l'écran, quand l'onglet est à sa racine. Le compte est le bouton rond en bas
    /// à droite du panneau, et sa feuille monte par le bas.
    ///
    /// La barre d'onglets y gagne une place, et Qahal devient joignable depuis
    /// n'importe quel onglet. En largeur régulière, rien ne change : Qahal reste
    /// une entrée de la barre latérale, le compte reste épinglé en bas.
    @ViewBuilder
    private var revealHost: some View {
        #if os(iOS)
            let compact = largeur == .compact
            ONTRevealDrawer(
                isOpen: $isDrawerOpen, isEnabled: compact,
                onReveal: { drawerOpenings += 1 }
            ) {
                tabView
                    .environment(\.ontOpenDrawer, drawerOpener)
            } panel: {
                if compact { qahalPanel }
            }
            // Un passage ouvert depuis Qahal — la carte du verset du jour —
            // ramène la carte principale : sans quoi le passage s'ouvrirait
            // sous le panneau, et le lecteur ne verrait rien se produire.
            .onChange(of: router.biblePath) {
                if isDrawerOpen { isDrawerOpen = false }
            }
        #else
            tabView
        #endif
    }

    /// Le geste du bouton ☰ — rien en largeur régulière, où il n'y a pas de
    /// panneau. Une propriété plutôt qu'un ternaire : `compact ? { … } : nil`,
    /// même typé, fait renoncer le vérificateur de types de Swift sur tout le
    /// `body` (« failed to produce diagnostic », mesuré le 11 décembre 2026).
    private var drawerOpener: (@MainActor () -> Void)? {
        guard largeur == .compact else { return nil }
        return { isDrawerOpen = true }
    }

    /// Qahal, avec le bouton du compte qui flotte en bas à gauche.
    private var qahalPanel: some View {
        QahalTab()
            .environment(\.ontArrivee, drawerOpenings)
            // Sa barre de défilement longeait le bord de la carte, comme une
            // couture entre les deux vues — retirée à la demande de Gloire.
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom) {
                // En bas à gauche — d'abord à droite, comme ChatGPT, puis
                // déplacé par Gloire le 11 décembre 2026 après essai.
                HStack {
                    AccountButton { compteOuvert = true }
                    Spacer()
                }
                // **Aligné sur le « Q » du titre Qahal**, à 16 pt du bord, et
                // 28 pt au-dessus de la zone sûre — réglé par Gloire le
                // 11 décembre 2026, téléphone en main, en partant de la place
                // du bouton « New » de ChatGPT.
                .padding(.leading, espace.l)
                .padding(.bottom, espace.xl + espace.xs)
            }
    }

    @ViewBuilder
    private var tabView: some View {
        @Bindable var router = router

        // **Éteindre le champ avant de changer d'onglet, pas après.** Éteint
        // après, le nouvel onglet recevait une image de champ actif : le
        // clavier s'ouvrait puis se refermait (relevé par Gloire).
        TabView(selection: Binding(
            get: { router.tab },
            set: { onglet in
                if onglet != .search { isSearchPresented = false }
                router.tab = onglet
            })) {
            OngletsFixes(
                enBarreLaterale: largeur == .regular,
                appliquer: appliquer,
                appliquerParutions: appliquerParutions)
            ForEach(corpusEnBarreLatérale) { corpus in
                RayonDeLivres(
                    titre: Registre.title(ont: corpus.title, french: corpus.french, receivedFrench: reading.preferences.french),
                    livres: livresRédigés(de: corpus),
                    receivedFrench: reading.preferences.french,
                    naming: reading.preferences.bookNaming)
            }
        }

        .tabViewStyle(.sidebarAdaptable)
        .modifier(SystemSearchField(isPresented: $isSearchPresented))
        // **Le compte en bas de la barre, comme Apple Music.**
        //
        // `tabViewSidebarBottomBar` est la seule façon d'épingler quelque chose
        // sous les onglets sans quitter la barre du système. Un `Tab` ne peut
        // pas y descendre : il prend sa place dans la liste, et c'est elle qui
        // l'ordonne — c'est ce qui a fait échouer les deux tentatives d'avant.
        //
        // Il ouvre une **feuille** plutôt que de désigner un onglet. Deux
        // raisons : « Vous » n'existe plus comme onglet en largeur régulière,
        // donc une sélection ne mènerait nulle part ; et un compte se consulte
        // puis se referme, il n'est pas un endroit où l'on reste. C'est aussi
        // ce que fait Music.
        .tabViewSidebarBottomBar {
            LigneDuCompte { compteOuvert = true }
        }
    }

    @ViewBuilder
    private var tabs: some View {
        @Bindable var router = router

        revealHost
        // **Pleine, et c'est écrit.** Un compte se consulte de bout en bout —
        // sessions, appareils, effacement — et il n'y a rien d'utile derrière
        // lui à garder en vue. C'est la seule feuille de l'app dans ce cas, et
        // c'est pour ça que la dérogation se lit au lieu de se deviner.
        .ontFeuille(presentee: $compteOuvert, titre: String(localized: "Compte"), paliers: .pleine) {
            NavigationStack {
                YouTab(onDailyChange: appliquer, onParutions: appliquerParutions)
            }
            .ontTheme(from: reading.preferences)
        }
        // Un onglet-livre peut cesser d'exister sous les pieds du lecteur :
        // l'app passe en Split View, ou le livre choisi hier n'est plus au
        // corpus. La `TabView` n'aurait alors plus rien à afficher pour la
        // sélection enregistrée. On le ramène dans l'onglet Bible, à l'endroit
        // où il était — plutôt qu'un écran vide.
        .onChange(of: largeur, initial: true) {
            rabattreLOngletLivre()
            routeToPanel(previous: .bible)
        }
        .onChange(of: router.tab) { previous, _ in routeToPanel(previous: previous) }
        // **La lecture alimente Récents.** L'arrivée d'un résultat de recherche
        // ouvre un nouvel onglet ; toute autre lecture fait suivre l'onglet
        // actif, comme dans Bible Strong — la Bible est l'un des onglets.
        // **Dès le lancement** (`initial`) : sans quoi rouvrir le passage où
        // l'on en était — la même position — ne déclenchait rien, et Récents
        // restait vide (relevé par Gloire au premier essai).
        // **Le widget suit le registre du lecteur** : au lancement et à chaque
        // bascule du pont, l'app compose les références du vivier et les
        // dépose dans le groupe d'apps, puis demande au widget de se
        // redessiner (voir `SharedDailyReferences`).
        // **Et le vivier suit le corpus** : à chaque parution reçue, l'app
        // recopie le sien pour le widget (`corpusRevision`).
        .onChange(of: reading.preferences.french, initial: true) { shareDailyVerseWithWidget() }
        .onChange(of: reading.corpusRevision) { shareDailyVerseWithWidget() }
        .onChange(of: reading.position, initial: true) { _, position in
            // Après un changement de groupe, seule la page attendue s'écrit
            // dans un onglet — voir `Router.admits(positionIn:)`.
            guard let position, router.admits(positionIn: position.chapterId) else { return }
            if router.opensInNewTab {
                router.opensInNewTab = false
                recents.open(
                    bookId: position.bookId, chapterId: position.chapterId, verse: position.verse, depth: position.depth)
            } else {
                recents.follow(
                    bookId: position.bookId, chapterId: position.chapterId, verse: position.verse, depth: position.depth)
            }
        }
        // Un onglet neuf porte déjà sa date : l'actif n'est pas encore lui.
        .onChange(of: router.chapterOnScreen, initial: true) { _, chapter in
            if chapter != nil, !router.opensInNewTab { recents.enterActiveTab() }
        }
        .ontBriefMessages(messages)
        // Le thème découle des réglages du lecteur, et suit Dynamic Type.
        .ontTheme(from: reading.preferences)
        // Le registre du lecteur, pour chaque nom de livre — voir `ONTBookName`.
        .environment(\.ontReceivedFrench, reading.preferences.french)
        .environment(\.ontBookNaming, reading.preferences.bookNaming)
        // Jost dans les barres de navigation, comme le site. Une seule fois, à
        // la racine : le proxy d'apparence d'UIKit est global, l'appliquer plus
        // bas le ferait poser autant de fois qu'il y a d'écrans.
        .ontNavigationChrome()
        // Le clavier se range au toucher à côté et au glissement vers le bas,
        // dans tout l'app — voir `ontKeyboardDismissal`.
        .ontKeyboardDismissal()
        // Toucher un intraduisible n'ouvre pas une page : ça soulève une fiche
        // par-dessus la lecture, qu'on referme sans perdre sa place.
        // **La fiche d'un mot source, posée ici et nulle part ailleurs.**
        //
        // `ReadingFeature` ne dépend d'aucune autre feature et ne lit pas les
        // fichiers du corpus : il reçoit une fonction et ne connaît qu'elle.
        // C'est la composition qui sait où vivent les fiches, et c'est son
        // rôle — elle existe pour ça.
        .environment(\.ontFicheDunMot, { [lexique = composition.lexiqueSurDisque,
                                          shemot = composition.shemotSurDisque] cible in
            switch cible {
            case .term(let lemma):
                guard let e = (try? lexique.entries())?.first(where: { $0.lemma == lemma })
                else { return nil }
                return FicheAffichee(
                    titre: e.title, hebreu: e.hebrew, definition: e.definition ?? [])
            case .shem(let lemma):
                guard let e = (try? shemot.entries())?.first(where: { $0.lemma == lemma })
                else { return nil }
                // Le corps ne voyage plus avec la liste : il se lit dans la
                // part de sa lettre. Illisible, la fiche s'affiche sans corps
                // plutôt que de disparaître — son titre reste juste.
                return FicheAffichee(
                    titre: e.title, hebreu: nil,
                    definition: (try? shemot.definition(of: lemma)) ?? [])
            }
        })
        .environment(\.openURL, OpenURLAction { url in
            router.open(url) ? .handled : .systemAction
        })
        .onOpenURL { router.open($0) }
        // **Les raccourcis de l'icône passent par ici**, faute de pouvoir
        // passer par `onOpenURL` : iOS n'ouvre pas une app par son propre
        // schéma. Voir `RaccourciEnAttente` pour le détail de l'échec muet.
        //
        // Relevé à l'apparition **et** au changement : le premier couvre le
        // démarrage à froid, où le delegate dépose avant que cette vue
        // existe ; le second, l'app déjà ouverte.
        .onAppear { if let u = RaccourciEnAttente.partage.relever() { _ = router.open(u) } }
        .onChange(of: RaccourciEnAttente.partage.url) { _, _ in
            if let u = RaccourciEnAttente.partage.relever() { _ = router.open(u) }
        }
        // ## Le thème est reposé **dans** la feuille, et il le faut
        //
        // Une feuille hérite de l'environnement de l'endroit où elle est
        // déclarée. Déclarée ici, au-dessus de `.ontTheme`, elle partait avec le
        // thème **par défaut** et le schéma **du système** : fond parchemin sous
        // des listes gris sombre, encre sombre sur fond sombre. Illisible, et
        // invisible à la relecture — le code disait bien `.ontTheme`, il le
        // disait juste à un rang que la feuille ne voyait pas.
        //
        // On a essayé de tout envelopper en remontant le thème au-dessus de la
        // feuille. Ça règle la feuille, et ça casse le reste : mesuré, le
        // parchemin sortait alors à (78,77,74) au lieu de (250,245,235), soit
        // trente pour cent de sa clarté. Un `preferredColorScheme` posé au
        // sommet ne se comporte pas comme un posé sous les onglets.
        //
        // On repose donc le thème là où il manque, plutôt que de déplacer celui
        // qui marche.
        // **Sur le Mac, une fiche est un panneau, pas une feuille.**
        //
        // Une feuille modale couvre le texte et interdit d'y revenir sans la
        // fermer. C'est le bon geste sur un téléphone, où il n'y a de place que
        // pour une chose à la fois. Sur un bureau, la place existe : on consulte
        // un nom **sans perdre sa ligne**, et l'on compare la fiche au verset
        // qui l'a fait ouvrir.
        //
        // Un `#if` et non une intention de `ONTPlateformes` : ce n'est pas la
        // même chose nommée deux fois, c'est un autre geste. Le code doit
        // montrer qu'on a décidé.
        .ontFeuille(objet: $router.openedLemma, titre: String(localized: "Terme")) { selection in
            TermSheet(lemma: selection.id)
                .ontEmpilerLesFiches(shemot: composition.shemotSurDisque)
                .ontTheme(from: reading.preferences)
        }
        // **Deux feuilles et non une.** Un nom propre et un intraduisible ne
        // vivent pas dans le même fichier, et une feuille commune devrait
        // deviner lequel des deux on vient de toucher — elle se tromperait pour
        // tout nom dont un concept porte le lemme.
        .ontFeuille(objet: $router.openedShem, titre: String(localized: "Shem")) { selection in
            ShemSheet(lemma: selection.id, shemot: composition.shemotSurDisque)
                .ontEmpilerLesFiches(shemot: composition.shemotSurDisque)
                .ontTheme(from: reading.preferences)
        }
        // **Une référence qui ne mène nulle part répond quand même.**
        //
        // Le pourquoi de l'alerte — et pourquoi elle n'est plus écrite ici —
        // vit avec elle, dans `AlerteDuLivreIndisponible.swift` : `RacineMac`
        // la doit aussi, et une règle écrite dans une seule des deux racines
        // est une règle qu'un écran finit par ne pas appliquer.
        .alerteDuLivreIndisponible(router)
        .sessionLossAlert(composition.account, router: router)
    }

    private func shareDailyVerseWithWidget() {
        guard composition.space == .mine else { return }
        Task {
            await composition.shareDailyPoolWithWidget()
            SharedDailyReferences.write(composition.upcomingDailyReferences)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Le seul endroit qui connaît `UserNotifications`.
    ///
    /// La feature ne fait que dire « le lecteur a changé d'avis ».
    private func appliquer(_ schedule: DailyVerseSchedule) async -> Bool {
        guard composition.space == .mine else { return true }
        guard schedule.enabled else {
            await DailyVerseNotifications.reschedule(schedule, pool: composition.dailyPool,
                references: composition.upcomingDailyReferences)
            return true
        }
        guard await DailyVerseNotifications.requestAuthorization() else { return false }
        await DailyVerseNotifications.reschedule(schedule, pool: composition.dailyPool,
                references: composition.upcomingDailyReferences)
        return true
    }

    /// Le lecteur a changé d'avis sur les parutions.
    ///
    /// Activer demande l'autorisation puis enregistre le jeton ; couper
    /// l'efface du serveur avant de se désabonner d'Apple. L'ordre compte : se
    /// désabonner d'abord laisserait un jeton mort dans la table jusqu'à ce
    /// qu'une diffusion le heurte.
    private func appliquerParutions(_ actif: Bool) async -> Bool {
        guard composition.space == .mine else { return true }
        // **iOS seulement.** Les notifications distantes passent par APNs et
        // un jeton d'appareil ; le Mac les gère autrement, et une liseuse de
        // bureau n'en a pas besoin pour rendre son service. On rend `false` :
        // le réglage ne s'allume pas, plutôt que de prétendre qu'il l'est.
        #if os(iOS)
            guard actif else {
                await PushDistant.desactiver()
                return true
            }
            return await PushDistant.activer()
        #else
            return false
        #endif
    }

    /// Les corpus à poser dans la barre latérale — aucun en largeur compacte.
    ///
    /// Seulement ceux qui ont un livre à proposer : un en-tête « Berit
    /// Hadashah » suivi de rien annoncerait un rayon vide. La table des
    /// matières, elle, garde ses soixante-dix slots — c'est là que la forme du
    /// corpus se lit, barre latérale ou pas.
    private var corpusEnBarreLatérale: [Corpus] {
        guard largeur == .regular else { return [] }
        return reading.corpora.filter { !livresRédigés(de: $0).isEmpty }
    }

    /// Les livres rédigés d'un corpus, dans l'ordre des slots.
    private func livresRédigés(de corpus: Corpus) -> [BookOutline] {
        corpus.modes
            .sorted { $0.order < $1.order }
            .flatMap(\.books)
            .filter { !$0.empty }
    }

    /// Ramène une sélection de livre dans l'onglet Bible quand la barre
    /// latérale n'est plus là pour la porter.
    /// **Viser Qahal ou le compte, sur l'iPhone, c'est ouvrir ce qui les porte.**
    ///
    /// Ce ne sont plus des onglets en largeur compacte, mais `ont://onglet/qahal`,
    /// `-ongletInitial you` et l'onglet enregistré hier peuvent encore les
    /// désigner. Plutôt qu'une sélection qui ne mène nulle part, on reste sur
    /// l'onglet d'avant et l'on ouvre le panneau, ou la feuille du compte.
    /// L'onglet « qahal » qu'un lecteur avait laissé ouvert avant la mise à jour
    /// lui ouvre donc le panneau une fois : c'est lui montrer où Qahal est allé.
    private func routeToPanel(previous: Router.TabID) {
        #if os(iOS)
            guard largeur == .compact else { return }
            let destination = router.tab
            guard destination == .qahal || destination == .you else { return }
            switch previous {
            case .qahal, .you, .reprendre, .book: router.tab = .bible
            default: router.tab = previous
            }
            if destination == .qahal {
                isDrawerOpen = true
            } else {
                compteOuvert = true
            }
        #endif
    }

    private func rabattreLOngletLivre() {
        // **« Reprendre » disparaît avec la barre latérale.**
        //
        // Passer d'un iPad à une Split View étroite retire l'onglet sous les
        // pieds du lecteur, et le réglage enregistré peut aussi la désigner en
        // venant du Mac. Dans les deux cas la `TabView` n'aurait rien à
        // afficher. On la ramène sur la Bible, où la carte l'attend.
        if router.tab == .reprendre, largeur == .compact {
            router.tab = .bible
            return
        }
        guard let livre = router.tab.bookId else { return }
        // `.compact` explicitement, jamais `!= .regular` : au premier passage
        // la classe de largeur est encore `nil`, et rabattre là-dessus, c'est
        // renvoyer sur la Bible un lecteur qui avait quitté l'app sur un livre.
        let disparu = largeur == .compact
            || !reading.writtenBooks.contains { $0.id == livre }
        guard disparu else { return }

        router.tab = .bible
        // Seulement si le livre existe encore : sinon on pousserait le lecteur
        // sur un « Livre introuvable » qu'il n'a pas demandé.
        if reading.outline(livre) != nil {
            router.biblePath = [.book(livre)]
        }
    }
}


/// **Le compte, en bas à gauche du panneau.**
///
/// Un rond qui flotte au-dessus de Qahal : le portrait du lecteur, ses
/// initiales, ou la silhouette s'il n'a pas de compte. Il ouvre la feuille du
/// compte, qui monte par le bas.
private struct AccountButton: View {
    @Environment(\.ontTheme) private var theme
    let action: () -> Void

    @Environment(AccountModel.self) private var compte
    /// 48 pt, qui suit la taille du texte mais plafonne à 56 : à 56 et sans
    /// plafond, le rond montait vers 70 pt avec un grand texte. Réglé par
    /// Gloire le 11 décembre 2026 : « trop gros », puis 44 « un tout petit peu
    /// plus gros ».
    @ScaledMetric(relativeTo: .body) private var scaledDiameter: CGFloat = 48
    private var diameter: CGFloat { min(scaledDiameter, 56) }

    var body: some View {
        Button(action: action) {
            // **Une roue dentée** (`gear`, choisie par Gloire), comme le bouton de réglages de ChatGPT —
            // choisie par Gloire le 11 décembre 2026, à la place du portrait
            // (`Portrait(profil:octets:taille: diameter - 14)`), puis agrandie.
            Image(systemName: "gear")
                .font(ONTUI.title2)
                .foregroundStyle(theme.ink)
                .frame(width: diameter, height: diameter)
                .contentShape(.circle)
        }
        .buttonStyle(.ontPresse)
        .modifier(FloatingGlass())
        .accessibilityLabel(Text("Compte"))
    }
}

/// Le verre du système là où il existe — iOS 26 —, sa matière avant.
private struct FloatingGlass: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
            if #available(iOS 26.0, *) {
                content.glassEffect(.regular.interactive(), in: .circle)
            } else {
                content.background(.regularMaterial, in: .circle)
            }
        #else
            content
        #endif
    }
}

/// **Le champ de recherche de la barre d'onglets, comme dans Téléphone.**
///
/// Sur iOS 26, c'est posé sur la `TabView` — et seulement là — que `.searchable`
/// loge le champ dans la barre et change le rond de l'onglet `.search` en
/// champ au toucher. `.tabViewSearchActivation` lui donne le focus dès que
/// l'onglet est choisi. Avant iOS 26, rien ici : la vue de recherche porte son
/// propre champ.
private struct SystemSearchField: ViewModifier {
    @Environment(SearchModel.self) private var model
    @Environment(Router.self) private var router
    /// Le filtre de chaque onglet — la Bible, les Chuqqot.
    @State private var filters: [Router.TabID: String] = [:]
    /// Le champ est-il actif ? Tenu par `RootView`, et non laissé au système :
    /// le champ est unique, et son état « actif » suivait le lecteur d'un
    /// onglet à l'autre — annuler la recherche puis changer d'onglet rouvrait
    /// le clavier dans l'onglet suivant (relevé par Gloire, 11 décembre 2026).
    @Binding var isPresented: Bool

    /// **Un texte par onglet.** Le champ est unique — c'est le système qui le
    /// pose —, mais il lit et écrit le texte de l'onglet affiché : la requête
    /// dans l'onglet de recherche, un filtre à part ailleurs. Partagé, le
    /// texte suivait le lecteur : un résultat ouvert depuis la recherche
    /// amenait « Lui » dans le filtre de la Bible, dont le sommaire se vidait
    /// pendant qu'on y empilait le passage — un écran noir, relevé par Gloire
    /// le 11 décembre 2026.
    private var text: Binding<String> {
        Binding(
            get: { router.tab == .search ? model.query : filters[router.tab, default: ""] },
            set: { nouveau in
                if router.tab == .search { model.query = nouveau } else { filters[router.tab] = nouveau }
            })
    }

    func body(content: Content) -> some View {
        #if os(iOS)
            if #available(iOS 26.0, *) {
                content
                    .searchable(
                        text: text, isPresented: $isPresented,
                        prompt: Text("Un mot, un intraduisible, ou de l'hébreu"))
                    .tabViewSearchActivation(.searchTabSelection)
                    // Filet : un changement d'onglet venu d'ailleurs qu'un
                    // toucher — un lien, un résultat — éteint aussi le champ.
                    .onChange(of: router.tab) { _, onglet in
                        if onglet != .search { isPresented = false }
                    }
                    .environment(\.ontTabFilter, filters[router.tab, default: ""])
            } else {
                content
            }
        #else
            content
        #endif
    }
}

/// Le compte, en bas de la barre latérale.
///
/// Le nom du lecteur quand il en a donné un, « Vous » sinon — voir
/// `Profil.nomDeBarre`. Ce n'est pas une coquetterie : une barre qui dit
/// « Vous » à quelqu'un dont on connaît le prénom lui demande de se rappeler
/// qu'il est connecté, alors qu'on avait l'information sous la main.
private struct LigneDuCompte: View {
    let action: () -> Void

    @Environment(AccountModel.self) private var compte
    @Environment(\.ontTheme) private var theme
    private var espace = ONTSpacing()

    init(action: @escaping () -> Void) { self.action = action }

    var body: some View {
        Button(action: action) {
            HStack(spacing: espace.s) {
                Portrait(profil: compte.profil, octets: compte.portrait(), taille: 26)
                Text(compte.profil.nomDeBarre).lineLimit(1)
                    .font(ONTUI.ligneDeListe)
                Spacer(minLength: 0)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, espace.m)
            .padding(.vertical, espace.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.ontLigne)
    }
}

/// Les quatre onglets de toujours.
///
/// Un type nommé, et pas un bloc dans le `body` : écrit d'un seul tenant, le
/// vérificateur de types renonçait — « unable to type-check this expression in
/// reasonable time », puis « failed to produce diagnostic ». Ça passait ici
/// sous Xcode 27 et échouait sous le 26.3 de l'intégration continue : la
/// limite est un budget de temps, donc elle dépend de la machine, et on ne
/// l'apprend que sur la plus lente.
///
/// Un `TabContent` avec son `body` déclaré ne laisse plus rien à deviner :
/// chaque morceau est résolu pour lui-même, jamais dans le même souffle que
/// les autres.
/// **L'atterrissage, compté par onglet.**
///
/// ## Pourquoi une vue intermédiaire, et pas une valeur posée sur le `Tab`
///
/// Le compteur était unique pour la barre entière. Mesuré sur l'iPhone de
/// l'auteur : ==47 vues réveillées à chaque atterrissage==, où qu'on aille —
/// y compris sur Chuqqot, qui n'en affiche que quatre. Quarante-trois vues
/// travaillaient pour rien, et le compte ne dépendait plus de l'onglet visé.
///
/// Une première correction posait `router.tab == id` directement sur le
/// contenu de chaque `Tab`. Elle a cassé trois onglets sur cinq, et la raison
/// vaut d'être retenue : ==le corps d'un `TabContent` n'est pas réévalué quand
/// la sélection change==. La valeur restait celle de la construction.
///
/// Une `View`, elle, l'est. Celle-ci lit le routeur elle-même, tient son
/// propre compteur, et ne l'incrémente que lorsque c'est **son** onglet qui
/// devient actif. Les autres ne sont pas prévenus.
///
/// > Poser une valeur dépendante là où le corps ne se relit pas, c'est la
/// > figer sans qu'aucune erreur le dise.
private struct AtterrissageDeLOnglet<Contenu: View>: View {
    let id: Router.TabID
    @ViewBuilder let contenu: Contenu

    @Environment(Router.self) private var router
    @State private var arrivees = 0

    var body: some View {
        contenu
            .environment(\.ontArrivee, arrivees)
            .onChange(of: router.tab) { _, nouveau in
                if nouveau == id { arrivees += 1 }
            }
    }
}

/// **Une ḥuqqah lue alimente Récents**, comme un chapitre — voir
/// `ReadingTabs.follow(chuqqah:block:)`.
private struct ChuqqotFeedRecents: ViewModifier {
    @Environment(ChuqqotModel.self) private var chuqqot
    @Environment(RecentsModel.self) private var recents

    func body(content: Content) -> some View {
        content.onChange(of: chuqqot.position) { _, position in
            guard let position else { return }
            recents.follow(chuqqah: position.id, block: position.block)
        }
    }
}

/// **Chaque onglet dit à son contenu s'il est celui qu'on regarde.**
///
/// Voir `ontOngletActif` : c'est ce qui fait qu'une arrivée ne réveille que
/// l'onglet concerné, au lieu de faire rejouer l'animation dans tous ceux
/// qu'on a déjà visités.
private struct OngletsFixes: TabContent {
    @Environment(Router.self) private var router
    /// Vrai quand la barre latérale est déployée — l'iPad, pas l'iPhone.
    let enBarreLaterale: Bool
    

    let appliquer: (DailyVerseSchedule) async -> Bool
    let appliquerParutions: (Bool) async -> Bool

    var body: some TabContent<Router.TabID> {
        // **« Reprendre » en tête — un `Tab` nu, jamais une `TabSection`.**
        //
        // Elle a été rendue **cinquième** une soirée durant, alors qu'elle était
        // déclarée la première. La cause n'était pas l'onglet : c'était la
        // `TabSection` sans titre qui l'enveloppait, pour poser un filet.
        // `.sidebarAdaptable` hisse les `Tab` isolés **au-dessus** des sections,
        // quel que soit l'ordre d'écriture — et la section dessinait en prime
        // son bouton de repli, un chevron nu flottant sous « Vous ».
        //
        // Sans elle, l'ordre déclaré est l'ordre rendu : les cinq onglets sont
        // alors du même rang. On perd le filet, et c'est le prix — cette barre
        // appartient au système, on ne lui dicte pas sa mise en ordre. On peut
        // seulement cesser de la contrarier.
        //
        // **En largeur régulière seulement.** Sur un iPhone, la barre flottante
        // n'a de place que pour quatre onglets ; un cinquième rétrécirait les
        // autres, et « Reprendre » y est déjà une carte en tête de la Bible.
        if enBarreLaterale {
            Tab(
                "Reprendre", systemImage: "bookmark.fill",
                value: Router.TabID.reprendre
            ) {
                ResumeReading()
            }
            // La barre du haut d'un iPad debout n'a la place que pour cinq
            // onglets : Reprendre y poussait le Lexique derrière la flèche.
            // Choix de Gloire, 30 décembre 2026.
            .tabPlacement(.sidebarOnly)
        }
        // **Qahal n'est un onglet qu'en barre latérale.** Sur l'iPhone, il vit
        // sous la vue principale — voir `RootView.revealHost`.
        if enBarreLaterale {
            Tab("Qahal", systemImage: "person.2.fill", value: Router.TabID.qahal) {
                AtterrissageDeLOnglet(id: .qahal) { QahalTab() }
            }
        }
        Tab("Bible", systemImage: "book.closed.fill", value: Router.TabID.bible) {
            AtterrissageDeLOnglet(id: .bible) { BibleTab { SearchView() } }
        }
        // Bible, Ḥuqqot, Récents, Lexique : l'ordre voulu par Gloire le
        // 30 décembre 2026 (#1181). Quatre onglets et la recherche : la barre de
        // l'iPhone n'en accepte pas un de plus, iOS replierait le reste
        // derrière « Plus ».
        //
        // **Ḥuqqot** — חֻקּוֹת, ce qui est *gravé* et qui demeure. Le féminin est
        // délibéré : voir `ChuqqotTab`.
        Tab("Ḥuqqot", systemImage: "books.vertical.fill", value: Router.TabID.chuqqot) {
            AtterrissageDeLOnglet(id: .chuqqot) { ChuqqotTab().modifier(ChuqqotFeedRecents()) }
        }
        // Les passages ouverts et leurs groupes. Voir `RecentsTab`.
        Tab("Lectures", systemImage: "book.pages.fill", value: Router.TabID.recents) {
            AtterrissageDeLOnglet(id: .recents) { RecentsTab() }
        }
        Tab("Lexique", systemImage: "character.book.closed.fill", value: Router.TabID.lexicon) {
            AtterrissageDeLOnglet(id: .lexicon) { LexiconTab() }
        }
        // **La recherche, l'onglet du système.** Sur iOS 26, un onglet de rôle
        // `.search` se détache à droite de la barre, en rond, et se change en
        // champ quand on le touche. Il remplace la loupe de l'écran Bible, qui
        // ouvrait une feuille — demandé par Gloire le 11 décembre 2026. Le Mac
        // garde la loupe : il n'a pas de barre d'onglets.
        #if os(iOS)
            Tab("Rechercher", systemImage: "magnifyingglass", value: Router.TabID.search, role: .search) {
                SearchView(isTab: true)
            }
        #endif
        // **Le compte n'est plus un onglet nulle part.** En barre latérale, il
        // est épinglé en bas — voir `tabViewSidebarBottomBar` ; sur l'iPhone,
        // c'est le bouton rond en bas du panneau de Qahal.
    }
}

/// Un corpus et ses livres, tels qu'ils paraissent dans la barre latérale.
private struct RayonDeLivres: TabContent {
    let titre: String
    let livres: [BookOutline]
    let receivedFrench: Bool
    var naming: BookNaming = .standard

    var body: some TabContent<Router.TabID> {
        TabSection(titre) {
            ForEach(livres) { livre in
                Tab(
                    Registre.title(ont: livre.ontName(naming), french: livre.french, receivedFrench: receivedFrench),
                    systemImage: "book.pages",
                    value: Router.TabID.book(livre.id)
                ) {
                    BookTab(bookId: livre.id)
                }
            }
        }
    }
}
