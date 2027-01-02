import ONTDesignSystem
import ONTKit
import OSLog
import SwiftUI

/// L'identité d'un verset pour le défilement.
///
/// Un **type dédié**, et c'est tout l'intérêt : les blocs d'une unité sont
/// identifiés par leur rang, un entier. Un `.id(verse.n)` entier vivait donc
/// dans le même espace de noms, et `scrollTo(20)` atteignait le **bloc** n° 20
/// au lieu du **verset** 20 — soit, les intertitres s'intercalant, le verset
/// 14. Le défilement paraissait dérailler alors qu'il visait juste, mais autre
/// chose.
extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    /// La page entière, qui défile : un verset y garde sa place.
    fileprivate static var readingPage: NamedCoordinateSpace { .named("readingPage") }
}

/// Ce qu'une introduction a pour repères, faute de versets : ses paragraphes,
/// comptés depuis 1 (#1274).
private struct ParagraphAnchor: Hashable {
    let n: Int
}

private struct ParagraphTracking: ViewModifier {
    /// `nil` dans un chapitre, que ses versets repèrent déjà.
    let n: Int?
    let suivi: SuiviDeLecture

    func body(content: Content) -> some View {
        content
            .background { if let n { Color.clear.id(ParagraphAnchor(n: n)).accessibilityHidden(true) } }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .readingPage) } action: { frame in
                if let n { suivi.frames[n] = frame }
            }
            .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                guard let n else { return }
                if isVisible { suivi.entre(n) } else { suivi.sort(n) }
            }
    }
}

private struct VerseAnchor: Hashable {
    let n: Int
}

/// La fin du texte, avant la place tenue pour la carte.
private struct PageEndAnchor: Hashable {}

/// La lecture d'une unité ONT.
extension EnvironmentValues {
    /// Le verset mis en lumière à l'arrivée sur un passage visé — `nil` hors
    /// de ce moment. Voir `SpotlightDimming`.
    @Entry var readingSpotlight: Int? = nil
}

/// **Le focus d'arrivée, repris de Pinkha.**
///
/// On arrive d'un résultat de recherche, ou d'un lien qui vise un verset : le
/// verset visé reste net, tout le reste se floute et s'estompe, le temps que
/// l'œil le trouve. Gloire, le 11 décembre 2026 : « utilise le même système
/// que Pinkha » — flou de 3 pt, opacité 0,45, 0,35 s ; et, après un essai sans
/// flou : « je préférais le flou ».
///
/// **Jamais sur une vue plus haute qu'une texture.** Flouter ou estomper un
/// groupe, c'est le dessiner hors écran ; au-delà de la plus grande texture,
/// le dessin rend du **noir** — l'écran de lecture entier, une fois sur deux,
/// relevé par Gloire. D'où deux règles : on n'estompe jamais un bloc de
/// versets en entier, mais ses versets ou ses morceaux ; et chaque vue mesure
/// sa hauteur et renonce au-delà de `ONTTampon` — elle reste alors nette,
/// plutôt que noire. Même piège que `plafondDuTampon` dans `FlowingVerses`.
/// Reduce Motion retire le flou et le ressort : il reste un fondu court.
private struct SpotlightDimming: ViewModifier {
    let isDimmed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var height: CGFloat = 0

    private var fitsATexture: Bool {
        height > 0 && height <= ONTTampon.plafondEnPoints(echelle: displayScale)
    }

    func body(content: Content) -> some View {
        let dims = isDimmed && fitsATexture
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .blur(radius: dims && !reduceMotion ? 3 : 0)
            .opacity(dims ? 0.45 : 1)
            .animation(
                reduceMotion ? .easeOut(duration: 0.2) : .easeInOut(duration: 0.35),
                value: dims)
    }
}

struct ChapterView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(ReadingModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.ontTheme) private var theme
    @Environment(\.ontLectureFigee) private var lectureFigee

    var spacing = ONTSpacing()
    var echelle = ONTScaled()

    @State private var showingSettings = false
    @State private var showingPicker = false
    /// Le bloc que la vue doit atteindre, quand un lien ou une reprise en
    /// désigne un. Les blocs sont les enfants directs de la pile, donc les
    /// seules cibles que `scrollPosition` sait viser.
    /// Le journal de la lecture — voir `restore` : ce qu'on y écrit sert à
    /// distinguer une inaction juste d'une inaction fautive.
    private static let log = Logger(subsystem: "com.labibleont.ONT", category: "lecture")

    @State private var blocVise: Int?

    /// Où le verset choisi vient se poser, en fraction de la hauteur : 39 %
    /// mesuré sur la première capture de Gloire, puis « mets le verset plus
    /// bas » (17/12/26) — 47 %, puis « plus bas de peut-être 5 % » : 52 %,
    /// puis « baisse encore » : 57 %, juste au-dessus de la carte des actions,
    /// qui commence vers 64 %.
    private static let hauteurDuVersetChoisi: CGFloat = 0.57
    @State private var noteTarget: VerseSelection?
    /// **Le verset dont on a demandé la source, tenu ici et nulle part
    /// ailleurs.**
    ///
    /// La première version présentait la feuille depuis la ligne du verset,
    /// puis depuis le bloc de prose. Ni l'une ni l'autre ne s'ouvrait sur
    /// l'appareil : une feuille attachée à une vue profondément imbriquée dans
    /// une pile paresseuse est ignorée en silence — pas d'erreur, pas de
    /// journal, rien.
    ///
    /// Une seule présentation, au niveau du chapitre, et les deux modes de
    /// lecture y poussent leur demande.
    @State private var sourceDemandee: PositionDeVerset?

    /// **Laquelle des trois sensations de sélection, et seulement si elle est
    /// allumée.**
    ///
    /// Sortie du `sensoryFeedback` parce que le compilateur y renonçait : la
    /// fermeture mêlait un `switch` sur deux booléens, trois ternaires et une
    /// lecture de préférences, et Swift ne sait plus la vérifier en un temps
    /// raisonnable. C'est la seconde fois dans ce fichier aujourd'hui — un
    /// écran de réglages grossit par ajouts, et la limite se découvre en la
    /// franchissant.
    ///
    /// Le `Set` a changé sans franchir de frontière : un verset de plus ou de
    /// moins. Et s'il n'a pas changé du tout, SwiftUI ne nous appelle pas — le
    /// déclencheur est `Equatable`.
    private func sensation(de avant: Set<Int>, vers apres: Set<Int>) -> SensoryFeedback? {
        let allumees = model.preferences.haptiques
        switch (avant.isEmpty, apres.isEmpty) {
        case (true, false):
            return allumees.contains(.entree) ? .impact(weight: .medium, intensity: 0.5) : nil
        case (false, true):
            return allumees.contains(.sortie) ? .impact(weight: .light, intensity: 0.35) : nil
        default:
            return allumees.contains(.changement) ? .selection : nil
        }
    }

    /// Les versets sélectionnés au doigt. État éphémère de la vue : une
    /// sélection ne survit pas au chapitre qu'on quitte, et n'a rien à faire
    /// dans le modèle ni sur le disque.
    @State private var selection: Set<Int> = []
    /// La place tenue en bas de page pour la carte des actions.
    @State private var cardReserve: CGFloat = 0
    @State private var glideBack: Task<Void, Never>?
    /// Le verset en lumière à l'arrivée — voir `SpotlightDimming`.
    @State private var spotlight: Int?
    /// Ce que ses citations montrent : une introduction ne suit que ses
    /// paragraphes.
    @State private var ignoredVerses = SuiviDeLecture()
    /// La page se pose sous une carte qui grandit.
    @State private var isArrivingUnseen = false
    /// La largeur que demanderait la pastille entière — voir la pastille.
    @State private var largeurDePastille: CGFloat = 0
    /// Ce que la pastille ne dépasse jamais : elle tient à côté du retour et
    /// de « AA » sur le plus petit iPhone, sans que la barre se replie.
    static let plafondDePastille: CGFloat = 170
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Posé par la pastille « Partager » du widget : l'ouverture enchaîne sur
    /// la feuille de partage sans un geste de plus.
    @State private var autoShare = false
    /// L'ardoise du suivi : où l'on en est, sans passer par l'état de la vue.
    @State private var suivi = SuiviDeLecture()

    let chapter: Chapter

    /// Vraie pour l'unité **du dessus**, fausse pour celle qui entre ou sort
    /// pendant un glissement.
    ///
    /// Deux unités cohabitent le temps d'une transition, et une barre de
    /// navigation n'appartient qu'à une vue : sans ce drapeau, celle qui arrive
    /// poserait son titre et sa barre d'outils par-dessus celle qu'on regarde
    /// encore, et le résultat dépendrait de l'ordre de composition.
    var actif = true

    /// De combien le **texte** est translaté, sans que la vue bouge.
    ///
    /// Posé sur le contenu défilant seulement, jamais sur le fond. Déplacer la
    /// vue entière ferait voyager son fond avec elle, et l'on verrait le
    /// rectangle de la page — un bord droit à droite, une arête en haut. Or il
    /// n'y a pas de page à voir : le texte court jusqu'aux bords de l'écran, et
    /// c'est ce qui doit rester vrai pendant le geste.
    var decalage: CGFloat = 0

    private let photographed: (place: Int?, depth: Double?, arrival: CoveredArrival)?
    private var isIntroduction: Bool { chapter.n == 0 }

    /// Écrit à la main, et non laissé au compilateur.
    ///
    /// Il dit ce que la vue attend vraiment : une unité, et deux réglages que
    /// seul le feuilletage emploie. L'initialiseur synthétisé le dirait aussi,
    /// mais en y mêlant les jetons de mesure, qui ne regardent personne
    /// au-dehors.
    /// - Parameter photographed: la page ne se montre pas, elle pose pour la
    ///   photo de sa carte, à cette place, et n'a rien à retenir.
    init(
        chapter: Chapter, actif: Bool = true, decalage: CGFloat = 0,
        photographed: (place: Int?, depth: Double?, arrival: CoveredArrival)? = nil
    ) {
        self.photographed = photographed
        self.chapter = chapter
        self.actif = actif
        self.decalage = decalage
    }

    /// Ce que porte la pastille de renvoi — **le livre et le rang**.
    ///
    /// Elle est le seul repère de l'écran de lecture : il n'y a pas de barre de
    /// navigation qui rappelle où l'on est, ni de sommaire au-dessus. Le rang
    /// seul — « Chapitre 6 » — dirait donc *quelle* unité sans dire *de quoi*.
    ///
    /// Mais le rang suit le registre, et c'est ici que ça compte le plus : la
    /// pastille est le seul endroit où le lecteur croise le mot **pendant**
    /// qu'il lit. Le sommaire et le sélecteur se traversent ; celui-ci reste
    /// sous les yeux.
    ///
    /// Une introduction garde son titre : elle n'a pas de rang à traduire.
    /// La pastille en deux morceaux : le nom du livre, qui peut se couper, et
    /// la suite — le rang, puis la plage désignée —, qui ne se coupe jamais.
    ///
    /// **Ce que le lecteur a désigné passe devant le nom de la division** : la
    /// plage sélectionnée, qui change à chaque geste, prend la place d'un
    /// « Parashah » qu'il a lui-même réglé. `VerseRange.label` et non un second
    /// formatage : deux règles pour une même chose finissent par diverger.
    private var pastilleParts: (livre: String, suite: String) {
        // L'introduction porte le nom du livre, pas le titre brut de son
        // fichier (« CHANOKH ») — comme son en-tête (Gloire, 16/12/26).
        guard chapter.n > 0 else {
            let livre = model.outline(chapter.bookId).map {
                Registre.title(ont: $0.ontName(model.preferences.bookNaming), french: $0.french, receivedFrench: model.preferences.french)
            }
            return (livre ?? chapter.title, "")
        }
        // Le pont allumé : le pont. Éteint : le **nom court** du livre quand le
        // vault en déclare un (« Divrei » pour « Divrei Hayamim »), sinon le titre ONT — décision
        // de Gloire, 11 décembre 2026.
        let livre = model.outline(chapter.bookId).map { book in
            Registre.frenchIsTitle(french: book.french, receivedFrench: model.preferences.french)
                ? Registre.title(ont: book.title, french: book.french, receivedFrench: true)
                : book.ontName(model.preferences.bookNaming)
        } ?? chapter.bookId
        let rang = " · \(LibelleDUnite.rangCourt(chapter.n))"
        guard !selection.isEmpty else { return (livre, rang) }
        // « 13:5 », la notation qu'on lit partout — pas « 13 · 5 » (Gloire,
        // 11 décembre 2026).
        return (livre, rang + ReferenceStyle.chapterVerseSeparator + VerseRange.label(selection))
    }

    private var pastille: String { pastilleParts.livre + pastilleParts.suite }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                ParchmentPage {
                    // Paresseuse, après l'avoir été, ne plus l'être, et le
                    // redevenir. Le va-et-vient mérite d'être expliqué.
                    //
                    // On y avait renoncé parce que la page laissait des
                    // **trous** en défilant : un bloc est une section entière
                    // composée en un seul `Text`, et il n'apparaissait qu'après
                    // sa mise en page. `.scrollPosition` visait par ailleurs des
                    // rangs pas encore établis, ce qui cassait la reprise de
                    // lecture. Une pile pleine réglait les deux, au prix de
                    // l'unité entière mise en page à l'ouverture.
                    //
                    // Ce prix s'est révélé être un **gel**. Mesuré sur le
                    // simulateur avec une minuterie posée sur le fil principal
                    // — son retard est la durée du gel, et c'est ce que mesure
                    // le chien de garde du système. Huit chapitres ouverts à la
                    // suite, dont les plus lourds :
                    //
                    //     Release, pile pleine        3 gels, pic 540 ms
                    //     Release, pile paresseuse    1 gel,  pic 214 ms
                    //
                    //     Debug,   pile pleine        6 gels, pic 795 ms
                    //     Debug,   pile pleine        2 gels, pic 561 ms   (après #23)
                    //
                    // Les deux configurations sont séparées à dessein : une
                    // mesure Debug ne dit rien de ce que reçoit un testeur, et
                    // les mêler dans un seul tableau — ce que ce commentaire
                    // faisait — laisse croire à une progression qui n'a pas été
                    // relevée dans les mêmes conditions.
                    //
                    // Sur un téléphone, plus lent qu'un Mac, les 540 ms sont
                    // devenues les deux secondes qu'Apple sanctionne — Sentry
                    // l'a rapporté avant qu'on le cherche.
                    //
                    // Ce qui a changé depuis le renoncement : le moteur de
                    // dessin ne se pose plus pendant la lecture, et un bloc n'a
                    // donc plus à être rasterisé pour paraître. Il s'établit
                    // assez vite pour qu'on ne le voie plus arriver — c'est
                    // exactement la lenteur qui faisait les trous.
                    //
                    // Vérifié : un renvoi vers un verset lointain — Bereshit
                    // 19:30, 10:28, 1:30 — défile et trouve sa cible, sur une
                    // page pleine. C'est le cas qui avait cassé.
                    LazyVStack(alignment: .leading, spacing: spacing.xl) {
                        header
                            .modifier(SpotlightDimming(isDimmed: spotlight != nil))

                        ForEach(Array(blocs.enumerated()), id: \.offset) { index, block in
                            BlockView(
                                block: block,
                                chapter: chapter,
                                noteTarget: $noteTarget,
                                selection: $selection,
                                sourceDemandee: $sourceDemandee
                            )
                            // **Jamais un bloc de versets en entier** — il peut
                            // dépasser une texture. Ses versets (`VerseRow`) et
                            // ses morceaux (`FlowingVerses`) s'estompent seuls ;
                            // ici, seulement les titres, paragraphes et listes.
                            .modifier(SpotlightDimming(
                                isDimmed: spotlight != nil && !Self.isVerses(block)
                                    && !Self.block(block, holds: spotlight ?? 0)))
                            .modifier(ParagraphTracking(n: isIntroduction ? index + 1 : nil, suivi: suivi))
                        }

                        if let footer = chapter.footer {
                            FooterView(footer: footer).opacity(dim)
                                .modifier(SpotlightDimming(isDimmed: spotlight != nil))
                        }
                    }
                    .environment(\.readingSpotlight, spotlight)
                    .environment(\.ontSuivi, isIntroduction ? ignoredVerses : suivi)
                    // Une introduction n'est pas le corpus : gloses et niveau 3
                    // y restent visibles. Voir `ONTTheme.horsCorpus`.
                    .environment(\.ontTheme, chapter.n == 0 ? theme.horsCorpus : theme)
                    // Ce qui désigne les cibles que `.scrollPosition(id:)` peut
                    // viser : les enfants directs de cette pile, donc les blocs.
                    //
                    // **Ce commentaire était orphelin.** Il décrivait un
                    // modificateur qui n'a jamais existé dans ce fichier — le
                    // relevé de `git log -S` est sans appel. Le mécanisme qu'il
                    // annonçait manquait donc, et avec lui le seul moyen
                    // d'atteindre une ligne que la pile n'a pas encore montée.
                    .scrollTargetLayout()
                }
                // **La page garde sa mesure, même quand l'écran ne la borne plus.**
                //
                // Depuis que la liseuse prend toute la largeur de l'iPad — pour
                // que le pli du glissement parte du bord —, plus personne
                // au-dessus ne borne cette colonne. On la borne donc ici, à la
                // valeur exacte que la pile lui donnait : `pageWidth`.
                //
                // Le texte lui-même n'en dépend pas : `ParchmentPage` le tient
                // déjà à `readingWidth`, et une colonne centrée tombe au même
                // endroit dans 850 que dans 1032. Ce qui dépend de cette borne,
                // c'est le **fond plein** que `ParchmentPage` peint derrière
                // elle : sans elle il couvrirait l'écran entier et effacerait
                // le grain des marges, que `ontScreen()` pose plus bas.
                .frame(maxWidth: ONTLayout.pageWidth)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    Color.clear.frame(height: 1).id(PageEndAnchor()).accessibilityHidden(true)
                }
                .padding(.bottom, cardReserve)
                .coordinateSpace(.readingPage)
            }
            // **`scrollPosition` et non `scrollTo`, à cause de la paresse.**
            //
            // `proxy.scrollTo` ne peut atteindre qu'une ligne **déjà réalisée**.
            // Dans une `LazyVStack`, un verset profond ne l'est pas : l'appel
            // ne produit alors ni erreur ni mouvement. Mesuré au simulateur —
            // six passes sur le verset 20 de Bereshit 1, ancre trouvée, page
            // immobile.
            //
            // Ce qui rendait le défaut invisible, c'est qu'il **marche quand la
            // cible est haute** : un verset des premières lignes est déjà monté.
            // On croyait donc que le widget fonctionnait et que le Qahal non,
            // alors que les deux dépendent de la profondeur du verset visé.
            //
            // `.scrollPosition(id:)` vise par identité dans la pile de cibles,
            // et la pile paresseuse sait s'y rendre sans avoir tout monté.
            .scrollPosition(id: $blocVise, anchor: .top)
            .onScrollGeometryChange(for: VisiblePage.self) { page in
                // `containerSize` exclut déjà les barres ; `visibleRect`, non.
                VisiblePage(
                    height: page.containerSize.height,
                    topInset: page.contentInsets.top,
                    top: page.visibleRect.minY + page.contentInsets.top,
                    middle: (page.visibleRect.height - page.contentInsets.top) * Self.middleShare,
                    distanceToEnd: page.contentSize.height + page.contentInsets.bottom - page.visibleRect.maxY)
            } action: { _, page in
                suivi.page = page
            }
            // `.task(id:)` et non `.onAppear` : la tâche est **annulée** quand
            // la vue disparaît, donc un défilement en cours ne poursuit pas
            // une page qu'on vient de quitter.
            .task(id: chapter.id) { await restore(using: proxy) }
            // Le focus tombe au premier défilement **du doigt** — `.interacting`,
            // que le défilement programmé de l'arrivée ne produit pas. Pinkha
            // avait besoin d'une fenêtre de grâce de 0,6 s pour les distinguer.
            .onScrollPhaseChange { _, phase in
                if phase == .interacting, spotlight != nil { spotlight = nil }
            }
            .onChange(of: selection) { avant, choisis in
                if !choisis.isEmpty, spotlight != nil { spotlight = nil }
                glideBack?.cancel()
                if choisis.isEmpty { releaseCardReserve(using: proxy) }
                // **Le verset choisi vient se poser au-dessus de la carte.**
                // Sans ça, un verset touché en bas d'écran restait sous la
                // carte des actions (Gloire, 17/12/26 : « un scroll auto qui
                // mette le verset au milieu, à peu près au même endroit que
                // mon screenshot »). À la première sélection, et quand une
                // sélection de plusieurs versets revient à un seul (Gloire,
                // 25/12/26) : le verset qui reste se pose au même endroit.
                // Étendre une sélection ne fait pas sauter la page.
                // Une première sélection peut compter plusieurs versets : un
                // lien partagé en désigne parfois trois.
                let premiereSelection = avant.isEmpty
                let revenueAUn = avant.count > 1 && choisis.count == 1
                guard premiereSelection || revenueAUn, let premier = choisis.min() else { return }
                // **Le bloc d'arrivée est oublié d'abord.** `.scrollPosition`
                // le tient depuis l'ouverture, et `proxy.scrollTo` ne le met
                // pas à jour : à la fermeture de la carte, la page se remettait
                // en page et ce bloc périmé la ramenait à sa position d'avant
                // (vu dans une vidéo de Gloire, 17/12/26).
                blocVise = nil
                // **Après la carte, pas avec elle.** La carte agrandit la marge
                // du bas pendant son apparition ; pour les derniers versets, le
                // défilement bute sur la fin de la page, et cette butée bougeait
                // pendant qu'il roulait — un à-coup sur le dernier verset d'un
                // chapitre (Gloire, 17/12/26). On attend que la marge soit posée
                // (l'animation de la barre dure 0,14 s), puis on défile vers une
                // butée fixe.
                // La carte déjà posée, il n'y a rien à attendre.
                let attente: Duration = premiereSelection ? .milliseconds(180) : .zero
                Task { @MainActor in
                    try? await Task.sleep(for: attente)
                    // Toujours ce verset-là, et seul s'il était seul : une
                    // sélection qui a bougé entre-temps garde sa place.
                    guard selection.contains(premier), premiereSelection || selection.count == 1 else { return }
                    // 0,7 s : Gloire a demandé un défilement deux fois plus lent
                    // au moins que les 0,3 s du premier essai (17/12/26).
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.7)) {
                        proxy.scrollTo(VerseAnchor(n: premier), anchor: anchorAboveCard(verse: premier))
                    }
                }
            }
            // Le cas que `.onAppear` ne couvre pas : demander un autre verset
            // de l'unité **déjà ouverte**. La vue n'apparaît pas une seconde
            // fois, donc rien ne se déclencherait.
            .onChange(of: router.pendingVerse) { _, vise in
                // Seulement le nôtre : sans ce filtre, chaque vue de lecture
                // vivante relancerait sa restauration pour le verset d'une
                // autre unité.
                guard vise?.chapitre == chapter.id else { return }
                Task { await restore(using: proxy) }
            }
            // Le suivi s'éteint aussi en **partant**, et pas seulement le temps
            // d'arriver.
            //
            // `ONTTracking` documente le piège à l'apparition : les enfants
            // paraissent avant le parent, et les premières lignes répondent
            // « verset 1 » avant qu'on ait pu lire la position. La disparition
            // a le même défaut en miroir — pendant que la vue se retire, la
            // liste se défait et des lignes du haut se signalent visibles. La
            // position enregistrée redevenait le début du chapitre, ce qui ne
            // se voyait qu'à la **fois suivante** : « Reprendre » ramenait en
            // haut, alors que la première visite avait bien fonctionné.
            // Le doigt, et lui seul, ouvre le droit d'enregistrer.
            //
            // `.animating` en est **exclu**, et c'est tout l'enjeu : c'est la
            // phase des défilements que l'app se commande à elle-même — ceux de
            // la restauration. En l'acceptant, la restauration s'ouvrait à
            // elle-même le droit d'écrire, et notait les positions
            // intermédiaires de son propre trajet en quatre passes. La position
            // dérivait donc un peu à chaque aller-retour, jusqu'à ne plus
            // désigner grand-chose au bout de cinq ou six.
            .onScrollPhaseChange { _, phase in
                switch phase {
                case .tracking, .interacting, .decelerating:
                    suivi.defile()
                case .idle:
                    switch suivi.aRetenir() {
                    case .top: model.remember(chapter: chapter, verse: firstPlace)
                    case .verse(let verset, let depth):
                        model.remember(chapter: chapter, verse: verset, depth: depth)
                    case nil: return
                    }
                case .animating:
                    break
                @unknown default:
                    break
                }
            }
            // Le moteur de texte dit quel verset a été atteint ; c'est ici
            // qu'on en fait une sélection — **une seule fois pour l'unité**.
            //
            // C'était posé dans chaque bloc de prose, ce qui coûtait cher sans
            // que ça se voie : `Router` est `@Observable`, donc lire
            // `tappedVerse` dans un `onChange` crée une dépendance. Un appui
            // invalidait le corps de **tous** les blocs, et deux fois — à la
            // pose du verset touché, puis à sa remise à `nil`. Le bloc concerné
            // était le seul à faire quelque chose ; les autres refaisaient leur
            // travail pour rien.
            .onChange(of: router.tappedVerse) { _, touche in
                guard let touche else { return }
                ONTBalises.instant("selection-posee")
                router.tappedVerse = nil
                if selection.contains(touche.id) {
                    selection.remove(touche.id)
                } else {
                    selection.insert(touche.id)
                }
            }
        }
        // Éteint jusqu'à la restauration : sans ça, les premières lignes
        // écrasent la position avant qu'on ait pu la lire.
        // Le texte glisse ; le fond, posé plus bas par `.ontScreen()`, ne
        // bouge pas d'un pixel.
        .offset(x: decalage)
        .environment(\.ontSuivi, suivi)
        // Figé pendant qu'on soulève la page : sans ça, les deux gestes
        // s'exercent ensemble et on tourne la page en ayant descendu d'un
        // demi-écran sans l'avoir voulu.
        .scrollDisabled(lectureFigee)
        // `.ontScreen()` et non un fond posé à la main. La règle du design
        // system dit que tout écran de premier niveau l'applique ; la liseuse
        // ne le faisait pas, ce qui n'avait pas de conséquence tant que le fond
        // était un aplat — et en aurait eu une dès le grain, qui vit là.
        .ontReadingScreen()
        // **Par-dessus la page, jamais en la rétrécissant.** Posée par
        // `safeAreaInset`, la carte changeait la hauteur visible ; la page
        // retient où le verset choisi s'est posé **en fraction de cette
        // hauteur**, et le replaçait d'un coup au départ de la carte (Gloire,
        // 25/12/26, #1069). Sa place est une marge au bout du texte.
        .overlay(alignment: .bottom) {
            if !selection.isEmpty {
                VerseActionBar(
                    chapter: chapter,
                    selection: $selection,
                    noteTarget: $noteTarget,
                    autoShare: $autoShare,
                    sourceDemandee: $sourceDemandee
                )
                    // Bornée pour la même raison que la page : la liseuse prend
                    // toute la largeur de l'iPad depuis le pli, et sans cette
                    // ligne la carte des couleurs s'étirerait d'un bord à
                    // l'autre. Elle garde la mesure qu'elle avait.
                    .frame(maxWidth: ONTLayout.pageWidth)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        cardReserve = $0
                    }
                    // **Sur place, et non en glissant du bas.** Le glissement
                    // traversait la barre d'onglets ; tant que la carte était
                    // opaque, ça ne se voyait pas ; en verre, une carte
                    // fantôme passait par-dessus les onglets (vidéo de Gloire,
                    // 17/12/26). Un fondu et un léger grossissement, ancrés en
                    // bas, disent d'où elle vient sans rien traverser.
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
            }
        }
        // 0,14 s et non 0,22. Le travail derrière un appui est désormais un
        // dessin, pas une mise en page — ce qui restait de délai perçu était
        // en grande partie cette animation elle-même. Assez court pour suivre
        // le doigt, assez long pour qu'on voie d'où la barre vient.
        .animation(ONTMouvement.barreDActions, value: selection.isEmpty)
        // **Chaque verset se sent, et les trois moments ne se ressemblent pas.**
        //
        // On désigne un verset en regardant le texte, pas la barre qui monte du
        // bas de l'écran. Sans retour tactile, le seul signe que quelque chose
        // a changé est hors du regard — et il l'est d'autant plus quand le
        // corps est réglé grand et que la barre sort du champ.
        //
        // Le déclencheur est le **`Set` lui-même** et non son `isEmpty`. Un
        // booléen ne bascule qu'aux frontières du mode : ajouter un deuxième,
        // un troisième verset ne le changeait pas, donc rien ne se sentait
        // au-delà du premier. C'est l'écart que l'auteur a senti sur Android
        // avant de le demander ici.
        //
        // Trois sensations, pour savoir **sans regarder** ce qu'on vient de
        // faire :
        //
        // * **on entre** — un choc net, medium. C'est un mode qui s'ouvre, et
        //   c'est le seul des trois moments qui change ce que l'écran fait ;
        // * **on ajoute ou on retire** — `.selection`, le retour qu'iOS réserve
        //   au déplacement d'une poignée de sélection de texte. Étendre une
        //   sélection est exactement ça ;
        // * **on sort** — un choc léger, plus discret que l'entrée. La
        //   dissymétrie est voulue : entrer demande de l'attention, sortir
        //   rend la page.
        //
        // Android en a deux là où nous en avons trois — `LongPress` puis
        // `TextHandleMove`, sa sortie se confondant avec un retrait. C'est un
        // écart connu et assumé, pas un oubli.
        .sensoryFeedback(trigger: selection) { avant, apres in
            sensation(de: avant, vers: apres)
        }
        // Le titre central ne double plus la pastille : il ne sert qu'à
        // porter le renvoi pendant une sélection, comme dans Bible Strong.
        // Le renvoi part du titre de l'unité, qui est son nom ONT.
        .ontTitreDEcran(actif && !selection.isEmpty ? reference : "", isHebrewName: true)
        .ontTitreCompact()
        .toolbar {
            if actif {
            // La pastille de renvoi, en haut à gauche — le geste de YouVersion
            // et de Bible Strong. Elle dit où l'on est **et** sert de porte :
            // sans elle, aller de Bereshit 1 à Bereshit 18 demande de remonter
            // à la table, replier, déplier, redescendre.
            ToolbarItem(placement: ONTPlacement.retrait) {
                Button { showingPicker = true } label: {
                    HStack(spacing: 4) {
                        // **Une ligne, le seul nom du registre** — le pont
                        // quand il est allumé. Un second nom y a vécu une
                        // matinée : « il prend de la place pour rien », Gloire,
                        // 11 décembre 2026. Les deux noms sont dans l'en-tête.
                        // **Un plafond, et le nom du livre qui cède.** Sans
                        // lui, un nom long — « Apocalypse of Abraham · 2 » —
                        // rendait la pastille plus large que la barre, et
                        // iOS 26 repliait tout dans un menu « ••• » : plus de
                        // pastille, plus de « AA », sauf en paysage. Relevé
                        // par Gloire le 11 décembre 2026. Le rang et la
                        // sélection restent entiers ; seul le nom se coupe.
                        HStack(spacing: 0) {
                            Text(pastilleParts.livre)
                                // Le nom ONT du livre est de l'hébreu : le jeton,
                                // même dans la pastille (Gloire, « PARTOUT »).
                                .font(headerBookIsHebrew ? ONTUI.hebreu(.rappel) : ONTUI.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text(pastilleParts.suite)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .font(ONTUI.subheadline.weight(.semibold))
                        // **Une largeur explicite, mesurée.** Une barre d'outils
                        // demande la taille idéale de ses boutons, et un
                        // `maxWidth` ne la plafonne pas : le premier essai
                        // débordait encore. On mesure le texte entier sur une
                        // copie invisible, puis on pose min(mesure, plafond).
                        // Deux corrections, relevées sur l'iPhone de Gloire :
                        // avant la mesure, le **plafond** et jamais la longueur
                        // entière — la barre décide de se replier au premier
                        // passage et n'y revient pas ; et 2 pt de marge, car la
                        // mesure porte sur un texte et l'affichage sur deux
                        // (« Gene… · 1 » se coupait sans raison).
                        .frame(
                            width: largeurDePastille > 0
                                ? min(largeurDePastille + 2, Self.plafondDePastille)
                                : Self.plafondDePastille,
                            alignment: .leading)
                        // **La copie mesurée porte les polices de l'affichage.**
                        // Elle était écrite tout en Jost, alors que le nom du
                        // livre s'affiche en Literata italique (le jeton de
                        // l'hébreu), plus large : la mesure sous-estimait, et
                        // un nom court sortait tronqué (« Abc… · 1 ») avec la place
                        // de l'écrire (Gloire, 17/12/26). Le plafond reste
                        // pour les noms longs ; un nom court tient entier.
                        .background {
                            HStack(spacing: 0) {
                                Text(pastilleParts.livre)
                                    .font(headerBookIsHebrew ? ONTUI.hebreu(.rappel) : ONTUI.subheadline.weight(.semibold))
                                Text(pastilleParts.suite)
                            }
                            .font(ONTUI.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .hidden()
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: {
                                largeurDePastille = $0
                            }
                        }
                        Image(systemName: "chevron.down")
                            .font(.system(size: echelle(10), weight: .bold))
                    }
                    // **Sans ça, la pastille se vide.**
                    //
                    // Elle partage la place de tête avec le bouton de retour
                    // du système, et iOS lui accorde ce qui reste. Quand le
                    // libellé s'est allongé — « Bereshit 1 » devenu « Bereshit
                    // · Chapitre 1 », deux fois plus long —, ce reste est
                    // tombé à zéro : `lineLimit(1)` a tronqué le texte à
                    // **rien**, et il ne restait qu'une capsule avec un
                    // chevron. Le lecteur y voyait la disparition du
                    // sélecteur, pas un texte tronqué.
                    //
                    // `fixedSize` dit à la mise en page que ce texte ne se
                    // comprime pas. C'est ce que voulait déjà `lineLimit(1)`,
                    // qui ne dit que « une seule ligne » — pas « garde ta
                    // largeur ». Deux réglages voisins, un seul répond à la
                    // question posée.
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    // Le verre du système sous la pastille — elle flotte
                    // au-dessus du texte, c'est exactement sa place. Le voile
                    // d'encre reste par-dessus pour la teinte de la maison.
                    .ontVerre(dans: Capsule())
                    .background(Capsule().fill(theme.ink.opacity(0.05)))
                    .ontSurvol(dans: Capsule(), souleve: true)
                    .contentShape(.capsule)
                }
                .buttonStyle(.ontPresse)
                .accessibilityLabel("Aller à un autre passage — actuellement \(pastille)")
            }
            ToolbarItem(placement: ONTPlacement.principale) {
                Button("Lecture", systemImage: "textformat.size") { showingSettings = true }
            }
            }
        }
        // ## Chaque feuille repose le thème
        //
        // Une feuille hérite de l'environnement de l'endroit où elle est
        // **déclarée**, et le garde tel qu'il était à sa présentation. Celle
        // des réglages est justement celle où l'on change de thème : sans
        // cette pose, elle repeignait ses surfaces mais gardait le schéma de
        // couleurs du départ, et les commandes d'iOS devenaient illisibles —
        // « Thème » en noir sur l'aubergine. Il fallait relancer l'app.
        .ontFeuille(presentee: $showingPicker, titre: String(localized: "Aller au passage")) {
            ReferencePicker(current: chapter)
                .ontTheme(from: model.preferences)
        }
        .ontFeuille(presentee: $showingSettings, titre: String(localized: "Lecture")) {
            // Le thème est reposé **ici aussi**, au plus près du contenu.
            //
            // Posé seulement autour de la pile, il repeignait les surfaces
            // mais laissait la teinte d'origine : la valeur du sélecteur
            // restait bordeaux sur l'aubergine, soit 1,2:1. Les deux ne
            // voyagent pas par le même chemin — l'une par l'environnement,
            // l'autre par `tint`, que la présentation capture plus haut.
            ReadingSettingsSheet(chapter: chapter)
                .ontTheme(from: model.preferences)
                // La pile et le « OK » appartiennent à la **présentation**, pas
                // au contenu : depuis « Vous », la même vue est poussée dans une
                // pile qui existe déjà, et n'a ni l'une ni l'autre à fournir. Le
                // Mac n'en veut aucun des deux — sa carte a déjà sa croix.
                .ontChromeDeFeuille("OK") { showingSettings = false }
                // Les paliers ne s'écrivent plus ici : `ontFeuille` les pose
                // pour toutes les feuilles de l'app. Ils y étaient, et une
                // seule feuille sur sept les demandait — voir
                // `ONTPaliersDeFeuille`.
                .ontTheme(from: model.preferences)
        }
        // **Une dérogation, et elle s'écrit ici.** Une note tient en trois
        // lignes : lui donner le plein écran au glissement offrirait de la
        // hauteur à ce qui n'en demande pas.
        // **La quatrième sensation : le verset d'origine se lève.**
        //
        // Les trois autres disent ce qu'on fait à la **sélection** — entrer,
        // étendre, sortir. Celle-ci dit autre chose : une feuille arrive, et
        // elle arrive après un appui long, donc après une attente pendant
        // laquelle le doigt ne sait pas encore si le geste a pris.
        //
        // `.rigid` et non un poids : les trois autres se distinguent par leur
        // **force** (medium, léger, sélection), celle-ci par sa **texture**.
        // Un doigt sépare mieux deux matières que deux intensités, et c'est ce
        // qui permet de savoir sans regarder que c'est la feuille qui vient et
        // non un verset de plus.
        //
        // Posée sur `sourceDemandee` et non dans le geste : elle suit ce qui
        // **arrive**, pas ce qui a été reconnu. Un appui long qui n'aboutirait
        // pas ne doit rien faire sentir.
        .sensoryFeedback(trigger: sourceDemandee != nil) { avant, apres in
            apres && !avant && model.preferences.haptiques.contains(.feuille)
                ? .impact(flexibility: .rigid, intensity: 0.7)
                : nil
        }
        .ontFeuille(objet: $sourceDemandee, titre: String(localized: "Verset d'origine"), paliers: .pleine) { ou in
            SourceVerseSheet(unitTitle: chapter.title, position: ou, sources: model.sources)
            .ontTheme(from: theme.preferences)
        }
        .ontFeuille(objet: $noteTarget, titre: String(localized: "Note"), paliers: .mesures([.medium])) { selection in
            NoteEditor(chapter: chapter, verse: selection.id)
                .ontTheme(from: model.preferences)
        }
    }

    /// Rouvre à l'endroit voulu — le passage d'un lien reçu, un verset visé
    /// par la recherche, sinon là où la lecture s'était arrêtée.
    @MainActor
    private func restore(using proxy: ScrollViewProxy) async {
        // Revenir à la Bible sur une page déjà ouverte la restaure deux fois —
        // elle réapparaît, et un verset lui est demandé. La seconde passe
        // déplaçait la page que la première venait de poser.
        guard !isArrivingUnseen else { return }
        if let photographed {
            isArrivingUnseen = true
            return await arriveUnseen(
                at: photographed.place, depth: photographed.depth, under: photographed.arrival, using: proxy)
        }
        // Un lien partagé désigne un passage : on le sélectionne, sinon
        // l'expéditeur a choisi trois versets pour rien et le destinataire
        // doit deviner lesquels.
        //
        // **Seulement s'il nous est adressé**, comme `pendingVerse` plus bas :
        // la vue qu'on quitte, ou une voisine, se restaure aussi, et prenait la
        // sélection d'une autre unité. PRO-275.
        if let recue = router.takeSelection(for: chapter.id) {
            if !recue.verses.isEmpty { selection = recue.verses }
            if recue.share { autoShare = true }
        }

        // **Borné aux versets qui existent.**
        //
        // Rien ne le vérifiait, et un lien vers `?v=999` s'enregistrait tel
        // quel : « Reprendre » affichait alors « Bereshit 1:999 », et le
        // lancement suivant visait un verset absent. Un lien bricolé — ou un
        // lien vers une unité qui a raccourci depuis — empoisonnait l'état
        // persistant du lecteur.
        //
        // Le défilement, lui, ne s'en plaignait pas : viser une ancre inconnue
        // est une non-opération silencieuse. Le comportement souhaitable
        // arrivait donc par tolérance du moteur, et le défaut se logeait juste
        // à côté, dans ce qu'on **retient**.
        // **On ne consomme que ce qui nous est adressé.**
        //
        // `pendingVerse` porte son unité depuis qu'on a mesuré ceci : demander
        // `bereshit-2?v=25` alors que `bereshit-1` est à l'écran, et l'ancienne
        // vue l'efface avant que la nouvelle ne se monte. Elle ne trouvait pas
        // 25 chez elle, ne défilait pas — et le remettait quand même à `nil`.
        // La nouvelle arrivait sur la bonne unité, en haut, sans rien à viser.
        //
        // Effacer ce qui ne nous est pas destiné, c'est répondre à la place de
        // quelqu'un d'autre.
        let adresse = router.pendingVerse.flatMap { $0.chapitre == chapter.id ? $0 : nil }
        // Une citation visée dans une introduction : on rejoint son paragraphe.
        let pourNous = adresse.flatMap { vise in
            isIntroduction && !vise.isReadingPlace ? blocContenant(vise.n).map { $0 + 1 } : vise.n
        }
        let demande = pourNous
            ?? (model.position?.chapterId == chapter.id ? model.position?.verse : nil)
        let depth = pourNous != nil
            ? adresse?.depth : (model.position?.chapterId == chapter.id ? model.position?.depth : nil)
        let vise = demande.flatMap { n in
            if isIntroduction { return (1...max(1, blocs.count)).contains(n) ? n : nil }
            return chapter.versesWithQuotes.contains(where: { $0.n == n }) ? n : nil
        }
        // **Un verset hors bornes se dit, au lieu de s'évanouir.**
        //
        // Ne rien viser est ici le comportement **juste** — et c'est ce qui rend
        // le silence dangereux : il est indistinguable d'un défilement cassé,
        // d'un verset mangé par une autre unité, ou d'une ancre introuvable.
        // J'ai failli condamner une correction qui marchait sur cette base ;
        // il a fallu aller lire le `verseCount` du corpus pour le savoir.
        //
        // Le cas est réel et attend quiconque compose une adresse depuis un
        // **renvoi biblique** : « Bereshit 2:4-25 » nomme vingt-deux versets de
        // la Genèse, quand l'unité ONT qui les porte en compte vingt et un,
        // numérotés à partir de un. Une ligne de journal transforme une heure
        // d'enquête en une lecture.
        if let n = demande, vise == nil {
            Self.log.notice(
                "verset \(n, privacy: .public) demandé dans \(chapter.id, privacy: .public), qui en compte \(chapter.verses.count, privacy: .public) — rien à viser")
        }
        if adresse != nil { router.pendingVerse = nil }

        suivi.recommence()

        // **Arriver sur une unité, c'est déjà y être.**
        //
        // La position ne s'écrivait qu'après un défilement — la règle qui a
        // corrigé la corruption d'hier, où apparition et disparition
        // enregistraient à tort. Mais elle laissait un trou : ouvrir une unité
        // et la lire sans bouger d'un pouce n'y déplaçait pas la position.
        // « Reprendre » ramenait alors à la précédente.
        //
        // L'ordre est ce qui rend l'écriture sûre : la position d'avant vient
        // d'être **lue** juste au-dessus. On peut donc écrire sans risquer
        // d'effacer ce qu'on allait viser.
        model.remember(chapter: chapter, verse: vise ?? firstPlace, depth: vise == nil ? nil : depth)

        // Un passage **visé** — résultat de recherche, lien vers un verset —
        // s'allume ; une simple reprise de lecture, non. Ni quand l'arrivée
        // porte déjà une sélection, qui fait son propre estompage.
        let aAllumer = pourNous != nil && !isIntroduction && selection.isEmpty && router.spotlightRequested ? vise : nil
        if pourNous != nil { router.spotlightRequested = false }
        spotlight = nil

        if pourNous != nil, let cover = router.takeCoveredArrival() {
            isArrivingUnseen = true
            defer { isArrivingUnseen = false }
            await arriveUnseen(at: vise, depth: depth, under: cover, using: proxy)
            if !Task.isCancelled { spotlight = aAllumer }
            return
        }

        guard let vise, vise > 1 || depth != nil else {
            // Rien à faire défiler — mais le premier verset s'allume quand même.
            await allumer(aAllumer, at: depth, using: proxy)
            return
        }

        guard let bloc = bloc(at: vise) else { return }

        // Plusieurs passes, échelonnées au-delà de l'animation de navigation.
        //
        // Une poussée de pile dure environ un demi-seconde, et pendant ce
        // temps la vue de défilement n'a pas sa taille finale : un
        // `scrollTo` y est appliqué puis défait quand la transition se pose.
        //
        // Les passes après 0,6 s ne coûtent rien quand la première a visé
        // juste : viser une position déjà atteinte ne déplace rien.
        // Deux passes suffisent désormais, et la seconde ne sert qu'au cas où
        // la pile n'a pas encore ses cibles au premier instant. Les quatre
        // passes échelonnées d'avant compensaient l'échec de `scrollTo`, pas
        // une lenteur — elles ne réparaient rien, elles répétaient.
        // **Deux gestes, et il en faut deux.**
        //
        // `scrollPosition(id:)` ne vise que les **enfants directs** de la pile
        // de cibles, c'est-à-dire les blocs. En lecture suivie, les versets
        // consécutifs sont fondus en un seul bloc — viser le bloc peut donc
        // arriver plusieurs versets trop haut. Relevé sur le Mac par la session
        // qui le tient : « ça atterrit sur le bloc contenant le verset, pas
        // exactement sur le verset ».
        //
        // `scrollTo` vise le verset exactement, mais ne peut atteindre qu'une
        // ligne **déjà montée** — c'est tout le défaut qu'on vient de réparer.
        //
        // Les deux ensemble font ce qu'aucun ne fait seul : le premier amène la
        // pile paresseuse à monter la région voulue, le second ajuste au verset
        // maintenant qu'il existe. Ni l'un ni l'autre n'est un raccourci de
        // l'autre.
        blocVise = bloc
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        blocVise = bloc

        // L'ajustement, une fois la région montée. Sans effet quand le bloc
        // **est** le verset — le mode d'étude — puisqu'on y est déjà.
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        proxy.scrollTo(anchor(for: vise), anchor: restingAnchor(for: vise, depth: depth))
        await allumer(aAllumer, at: depth, using: proxy)
    }

    /// **Se poser sans être vu**, sous la carte qui grandit (#1272) : ni
    /// glissement ni attente échelonnée, la page vise à chaque image jusqu'à
    /// ne plus bouger, puis le dit. Aucune poussée de pile à laisser finir —
    /// Récents ouvre la lecture sans animation.
    private func arriveUnseen(
        at verse: Int?, depth: Double?, under cover: CoveredArrival, using proxy: ScrollViewProxy
    ) async {
        // La première place est le haut de la page, son titre compris.
        let verse = verse.flatMap { $0 > firstPlace || depth != nil ? $0 : nil }
        if let verse { blocVise = bloc(at: verse) }
        var steadyFrames = 0
        var lastEnd = CGFloat.infinity
        for _ in 0..<40 {
            guard steadyFrames < 2 else { break }
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { break }
            guard let verse else { break }
            let isMounted = suivi.frames[verse] != nil
            // Le bloc a monté la région ; le tenir ramènerait la page à lui.
            if isMounted { blocVise = nil }
            proxy.scrollTo(anchor(for: verse), anchor: restingAnchor(for: verse, depth: depth))
            let end = suivi.page.distanceToEnd
            steadyFrames = isMounted && abs(end - lastEnd) < 0.5 ? steadyFrames + 1 : 0
            lastEnd = end
        }
        let isAtTop = verse == nil || suivi.page.top <= 1
        cover.settled(focus: isAtTop ? nil : suivi.page.topInset + suivi.page.middle)
        await cover.untilRevealed()
    }

    /// L'ancre qui pose un verset à `hauteurDuVersetChoisi` de ce que la carte
    /// laisse voir.
    ///
    /// Une ancre aligne la même fraction du verset et de la page **entière**,
    /// d'où la hauteur du verset dans le calcul. Plus haut que la place libre,
    /// il montre son début.
    private func anchorAboveCard(verse: Int) -> UnitPoint {
        let height = suivi.frames[verse]?.height ?? 0
        let free = suivi.page.height - cardReserve - height
        let whole = suivi.page.height - height
        guard free > 0, whole > 0 else { return .top }
        return UnitPoint(x: 0.5, y: Self.hauteurDuVersetChoisi * free / whole)
    }

    /// Rend la place de la carte sans que la page saute.
    ///
    /// Au bas d'un chapitre, la sélection a fait monter la page au-delà de sa
    /// fin. Elle redescend comme elle est montée — « un scroll inversé »
    /// (Gloire, 25/12/26, #1069). Ailleurs, elle ne bouge pas.
    ///
    /// **Défiler d'abord, rendre la place ensuite.** Animer la marge ne suffit
    /// pas : la page est recalée sur sa fin dès la première image.
    private func releaseCardReserve(using proxy: ScrollViewProxy) {
        let beyondEnd = max(0, cardReserve - max(0, suivi.page.distanceToEnd))
        guard beyondEnd > 1, !reduceMotion else {
            cardReserve = 0
            return
        }
        cardReserve = beyondEnd
        glideBack = Task { @MainActor in
            withAnimation(.easeInOut(duration: 0.7)) {
                proxy.scrollTo(PageEndAnchor(), anchor: .bottom)
            }
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            cardReserve = 0
        }
    }

    /// Où se pose un verset mis en lumière : au tiers haut de la page.
    static let spotlightAnchor = UnitPoint(x: 0.5, y: 0.35)

    /// Amène le verset au tiers haut de l'écran, puis l'allume — comme
    /// Pinkha, 150 ms après.
    ///
    /// **Pas en haut.** Visé par `.top`, il se posait sous la pastille et le
    /// bouton retour, à moitié caché — relevé par Gloire au premier essai,
    /// capture à l'appui. Pinkha centre ; au tiers, l'œil le trouve là où il
    /// lit, et le texte qui suit reste en vue.
    private func allumer(_ verset: Int?, at depth: Double? = nil, using proxy: ScrollViewProxy) async {
        guard let verset else { return }
        // Plus haut que la page, le verset montre son début, pas son milieu.
        // Et la place qu'on retrouve se rend telle qu'on l'a laissée.
        let isTallerThanPage = (suivi.frames[verset]?.height ?? 0) > suivi.page.height
        let ancre = isTallerThanPage || depth != nil ? restingAnchor(for: verset, depth: depth) : Self.spotlightAnchor
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            proxy.scrollTo(VerseAnchor(n: verset), anchor: ancre)
        }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        spotlight = verset
        // **Une seconde visée, une fois la mise en page posée.** La pile est
        // paresseuse : les versets se mesurent en apparaissant, et la position
        // visée glisse pendant l'animation — le verset n'arrivait pas deux fois
        // au même endroit, relevé par Gloire. Sans animation, et seulement si
        // le lecteur n'a pas déjà repris la main.
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled, spotlight == verset else { return }
        proxy.scrollTo(VerseAnchor(n: verset), anchor: ancre)
    }

    /// Un bloc de versets — il s'estompe verset par verset, jamais en entier.
    static func isVerses(_ block: Block) -> Bool {
        if case .verses = block { return true }
        return false
    }

    /// Le bloc porte-t-il ce verset ?
    static func block(_ block: Block, holds verse: Int) -> Bool {
        if case .verses(let versets) = block { return versets.contains { $0.n == verse } }
        return block.quotedVerse?.n == verse
    }

    /// Les blocs tels qu'ils sont rendus.
    ///
    /// En lecture suivie, **les paragraphes du texte**, quand le vault les
    /// porte ; sinon les versets consécutifs n'en font qu'un, sans quoi le mode
    /// ne changeait rien là où le corpus découpe au verset. Fondre une unité
    /// découpée donnait un mur de texte par section — « c'est un peu
    /// indigeste », Gloire, 16/12/26 (#658). En mode d'étude, le découpage du
    /// corpus fait foi.
    private var blocs: [Block] {
        theme.preferences.continuous
            ? chapter.blocks.continuousReadingBlocks()
            : chapter.blocks
    }

    /// L'identité à viser pour atteindre un verset.
    ///
    /// Le verset lui-même, dans les deux modes. En prose il n'y a pas de vue
    /// par verset, mais il y a désormais une **ancre** par verset derrière le
    /// texte : la cible existe donc, et il n'y a plus lieu de rabattre le
    /// repère sur le début du bloc comme on le faisait.
    private func anchor(for place: Int) -> AnyHashable {
        isIntroduction ? AnyHashable(ParagraphAnchor(n: place)) : AnyHashable(VerseAnchor(n: place))
    }

    /// Le rang du bloc où se tient cette place.
    private func bloc(at place: Int) -> Int? { isIntroduction ? place - 1 : blocContenant(place) }

    private var firstPlace: Int { chapter.verses.first?.n ?? 1 }

    /// Le milieu de l'écran, entre la barre du haut et celle des onglets.
    private static let middleShare: CGFloat = 0.45
    /// Ce qu'on laisse entre la barre et le début d'un verset.
    private static let restingGap: CGFloat = 12

    /// Rend la page telle qu'on l'a laissée : `depth` du verset au milieu de
    /// l'écran. Sans lui, le verset entier s'y centre — ou montre son début,
    /// s'il ne tient pas.
    ///
    /// Une ancre aligne la même fraction du verset et de la page, d'où la
    /// division : elle vaut aussi pour un verset plus haut que la page.
    private func restingAnchor(for place: Int, depth: Double?) -> UnitPoint {
        let height = suivi.frames[place]?.height ?? 0
        let room = suivi.page.height - height
        guard abs(room) > 1 else { return .top }
        let start = depth.map { suivi.page.middle - CGFloat($0) * height }
            ?? max(Self.restingGap, suivi.page.middle - height / 2)
        return UnitPoint(x: 0.5, y: start / room)
    }

    /// Le rang du bloc qui porte ce verset, parmi ceux réellement rendus.
    ///
    /// **Parmi `blocs` et non `chapter.blocks`** : en lecture suivie les
    /// versets consécutifs sont fusionnés, et les rangs ne coïncident plus. Un
    /// rang pris sur la liste d'origine viserait un autre endroit du texte
    /// dès que le lecteur allume la prose continue — c'est-à-dire sans qu'il
    /// puisse relier les deux.
    private func blocContenant(_ verse: Int) -> Int? {
        blocs.firstIndex { bloc in
            if case .verses(let versets) = bloc {
                return versets.contains { $0.n == verse }
            }
            return bloc.quotedVerse?.n == verse
        }
    }

    /// L'opacité de ce qui n'est pas sélectionné.
    ///
    /// Le procédé vient de Bible Strong, et il est plus efficace qu'un fond
    /// coloré : au lieu d'ajouter une marque au verset désigné, on retire du
    /// poids à tout le reste. La page entière devient le contraste.
    private var dim: Double { selection.isEmpty ? 1 : ONTColors.dimmedOpacity }

    private var reference: String {
        VerseRange.reference(selection, chapterTitle: chapter.title)
    }

    /// **Les deux noms de l'en-tête, selon le registre** — et non le titre
    /// figé du `.md`. Allumé, le pont passe en titre (« Genesis 4 », traduit
    /// dans la langue du pont) et le nom ONT descend dessous ; éteint, c'est
    /// l'inverse. Demandé par Gloire le 11 décembre 2026 : le sommaire suivait
    /// le registre, l'en-tête du chapitre non. Une introduction n'a pas de
    /// rang : elle garde le titre que la presse lui donne.
    private var headerNames: (title: String, second: String?) {
        guard chapter.n > 0, let book = model.outline(chapter.bookId) else {
            return (chapter.title, chapter.subtitle?.french)
        }
        let recu = model.preferences.french
        return (
            "\(Registre.title(ont: book.ontName(model.preferences.bookNaming), french: book.french, receivedFrench: recu)) \(chapter.n)",
            Registre.subtitle(ont: book.ontName(model.preferences.bookNaming), french: book.french, gloss: book.glose, receivedFrench: recu)
                ?? chapter.subtitle?.french
        )
    }

    /// Le nom du livre en tête est-il son nom ONT, donc de l'hébreu ?
    private var headerBookIsHebrew: Bool {
        guard let book = model.outline(chapter.bookId) else { return false }
        return !Registre.frenchIsTitle(french: book.french, receivedFrench: model.preferences.french)
    }

    /// Le nom du livre seul, selon le registre — `nil` pour une introduction,
    /// qui n'a pas de numéro et garde son titre.
    private var headerBook: String? {
        guard chapter.n > 0, let book = model.outline(chapter.bookId) else { return nil }
        return Registre.title(ont: book.ontName(model.preferences.bookNaming), french: book.french, receivedFrench: model.preferences.french)
    }

    /// **Le haut d'une unité, centré** : le nom du livre, puis son numéro en
    /// grand — demandé par Gloire le 16 décembre 2026, image d'une Bible à
    /// l'appui (« je trouve ça trop beau »). Le second nom, l'hébreu et la
    /// référence suivent, centrés. Plus de filet doré : le modèle n'en a pas.
    @ViewBuilder
    private var header: some View {
        VStack(alignment: .center, spacing: spacing.s) {
            Group {
                if let book = headerBook {
                    VStack(spacing: 0) {
                        Text(book)
                            .font(headerBookIsHebrew ? theme.type.unitBookHebrew.font : theme.type.unitBook.font)
                            .foregroundStyle(theme.type.unitBook.color)
                        Text(verbatim: "\(chapter.n)")
                            .font(theme.type.unitNumber.font)
                            .foregroundStyle(theme.type.unitNumber.color)
                            .monospacedDigit()
                    }
                } else if chapter.n == 0, let book = model.outline(chapter.bookId) {
                    // **L'introduction porte le nom du livre**, et non le titre
                    // brut de son fichier (« CHANOKH », en capitales et dans
                    // l'ancienne graphie) : « Ḥanokh », en Literata italique
                    // et petites capitales. Gloire, 16 décembre 2026.
                    Text(Registre.title(ont: book.ontName(model.preferences.bookNaming), french: book.french, receivedFrench: model.preferences.french))
                        .font((headerBookIsHebrew ? theme.type.unitBookHebrew : theme.type.unitBook).font.lowercaseSmallCaps())
                        .foregroundStyle(theme.type.unitBook.color)
                } else {
                    Text(headerNames.title)
                        .font(theme.type.display.font)
                        .foregroundStyle(theme.type.display.color)
                }
            }
            .multilineTextAlignment(.center)
            // Le titre de l'unité : le premier repère du rotor, et celui qui
            // ramène en haut d'un chapitre parcouru au doigt. La voix lit
            // « Genèse 4 », pas « Genèse », puis « 4 ».
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(headerNames.title))
            .accessibilityAddTraits(.isHeader)

            if let subtitle = chapter.subtitle {
                // L'un sous l'autre aux tailles d'accessibilité : côte à côte,
                // les trois se coupaient en morceaux de deux lettres (#1154).
                let row = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: spacing.s))
                    : AnyLayout(HStackLayout(spacing: spacing.s))
                row {
                    // Le second nom selon le registre — le pont, ou le nom
                    // ONT quand le français est en titre —, puis l'hébreu et
                    // le renvoi biblique.
                    // Le second nom est l'hébreu quand le français est en titre.
                    Text(headerNames.second ?? subtitle.french)
                        .font(headerBookIsHebrew ? ONTUI.callout.italic() : ONTUI.hebreu(.rappel))
                    Text(subtitle.hebrew).font(theme.horsCorpus.type.hebrew.font)
                    if let reference = subtitle.reference {
                        Text(reference).font(ONTUI.callout.monospacedDigit())
                    }
                }
                .foregroundStyle(theme.ink.opacity(0.6))
                .multilineTextAlignment(.center)
            }

            // Le libellé vient du statut, et non d'une chaîne écrite ici.
            //
            // Écrit ici, il disait « Brouillon » pour **tout** ce qui n'est pas
            // verrouillé — ou, avec la comparaison d'avant, ne s'affichait pas
            // du tout. Une unité d'atelier passait donc sans rien, ou se
            // présentait comme un brouillon relu. Les deux sont faux.
            if let avertissement = chapter.status.avertissement {
                Label(avertissement, systemImage: "pencil.line")
                    .font(ONTUI.caption)
                    .foregroundStyle(ONTColors.accent(theme.mode))
                    .padding(.top, spacing.xs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, spacing.m)
        .opacity(dim)
    }
}

// MARK: - Le verset

/// L'unité que le lecteur surligne, note et partage.
private struct VerseRow: View {
    @Environment(\.readingSpotlight) private var spotlight
    @Environment(\.ontSuivi) private var suivi
    @Environment(ReadingModel.self) private var model
    @Environment(\.ontTheme) private var theme
    var spacing = ONTSpacing()

    let verse: Verse
    let chapter: Chapter
    @Binding var noteTarget: VerseSelection?
    @Binding var selection: Set<Int>

    /// Le verset dont on a demandé la source — sa **position** dans l'unité,
    /// jamais son numéro affiché. Tenu par le chapitre, voir son commentaire.
    @Binding var sourceDemandee: PositionDeVerset?


    private var highlight: Highlight? {
        model.highlight(chapterId: chapter.id, verse: verse.n)
    }

    private var selected: Bool { selection.contains(verse.n) }

    /// La position d'un verset dans son unité, tous blocs confondus.
    ///
    /// **Pas son numéro.** Une parashah qui couvre deux chapitres bibliques
    /// fait repartir la numérotation à ¹ au second : *Bereshit* 7 porte deux
    /// versets « 1 ». Chercher par numéro attraperait le premier des deux,
    /// silencieusement. C'est le piège que `sources.rs` documente pour
    /// l'apparat critique, et il vaut ici mot pour mot.
    private func position(de v: Verse, dans unite: Chapter) -> PositionDeVerset? {
        let tous = unite.blocks.flatMap { bloc -> [Verse] in
            if case .verses(let versets) = bloc { return versets }
            return []
        }
        guard let i = tous.firstIndex(of: v) else { return nil }
        return PositionDeVerset(livre: unite.bookId, unite: unite.id, position: i)
    }

    /// Estompé quand une sélection existe ailleurs. C'est le procédé de Bible
    /// Strong : on ne marque pas le verset désigné, on efface le reste.
    private var dim: Double { selection.isEmpty || selected ? 1 : ONTColors.dimmedOpacity }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing.xs) {
            // Le pointillé passe par le moteur de rendu, pas par un cadre
            // dessiné autour : la sélection épouse ainsi les retours à la
            // ligne, et le dernier mot d'un verset n'entraîne pas une bordure
            // sur toute la largeur.
            // Deux ajouts qui n'ont rien à voir l'un avec l'autre et qui
            // atterrissent sur la même ligne : la césure française vient de
            // cette branche, le sol du numéro de verset vient de `dev`. Les
            // deux sont nécessaires — garder l'un ferait taire l'autre sans
            // que rien ne le dise.
            // La chaîne est nommée parce que le survol en a besoin : les
            // plages de termes s'extraient de ce qui part réellement dans le
            // `Text`, césures comprises.
            let corps = ONTTextRenderer.compose(
                verse: verse, theme: theme, underlined: selected,
                surligne: highlight != nil
            )
            .cesuree(theme.preferences.hyphenation)
            Text(corps)
                // Le mot que le curseur touche s'éclaire — mode étude
                // seulement, voir `ontSurvolDesTermes` pour la prose continue.
                .ontSurvolDesTermes(corps)
                .lineSpacing(theme.lineSpacing)
                .font(ONTUI.ligneDeListe)

            if let note = highlight?.note {
                Label(note, systemImage: "text.quote")
                    .font(ONTUI.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.leading, spacing.xs)
            }
        }
        .padding(.horizontal, spacing.xs)
        .padding(.vertical, spacing.xs)
        .background {
            // Le surlignage seul pose une surface colorée : c'est une marque
            // durable que le lecteur a posée. La sélection, elle, n'est qu'un
            // état passager de son doigt — d'où le pointillé plutôt qu'un
            // fond, qui ferait croire qu'on vient de surligner.
            if let color = highlight?.color {
                RoundedRectangle(cornerRadius: ONTRadius.highlight)
                    .fill(ONTColors.highlight(color, theme.mode).opacity(ONTColors.highlightOpacity))
            }
        }
        // Toute la boîte répond, pas seulement les lettres : viser un mot pour
        // désigner un verset serait un jeu d'adresse.
        .opacity(dim)
        .modifier(SpotlightDimming(isDimmed: spotlight.map { $0 != verse.n } ?? false))
        .contentShape(.rect)
        .onTapGesture {
            if selected {
                selection.remove(verse.n)
            } else {
                selection.insert(verse.n)
            }
        }
        // **L'appui long ouvre le verset d'origine.**
        //
        // Un geste qui n'existait pas dans la lecture, donc qui n'en déplace
        // aucun : le toucher désigne, l'appui long montre la source. Demandé
        // ainsi par l'auteur.
        // **Simultané, et non exclusif.** Le corps du verset porte des liens —
        // intraduisibles, Shemot, renvois —, et un `onLongPressGesture` posé
        // sur la boîte perd la course contre le geste que le système attache
        // déjà à un lien. Le lecteur appuie longuement sur un mot doré et rien
        // n'arrive, ce qui se lit comme une panne.
        //
        // `simultaneousGesture` laisse les deux vivre : le lien garde son
        // toucher, et l'appui long ouvre la source où qu'il tombe dans le
        // verset.
        // **Le pont vers `UILongPressGestureRecognizer`** — voir
        // `ONTAppuiLong`. Un `LongPressGesture` de SwiftUI passait au
        // simulateur et jamais sur l'appareil : il abandonne dès que le doigt
        // s'écarte de dix points, et un pointeur ne bouge pas.
        .ontAppuiLong(sentirLeContact: model.preferences.haptiques.contains(.contact)) { _ in
            sourceDemandee = position(de: verse, dans: chapter)
        }
        .ontFeuille(objet: $sourceDemandee, titre: String(localized: "Verset d'origine"), paliers: .pleine) { ou in
            SourceVerseSheet(unitTitle: chapter.title, position: ou, sources: model.sources)
            .ontTheme(from: theme.preferences)
        }
        .id(VerseAnchor(n: verse.n))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .readingPage) } action: { suivi.frames[verse.n] = $0 }
        // La **visibilité**, pas l'apparition. Depuis que la pile n'est plus
        // paresseuse, toutes les lignes apparaissent d'un coup au chargement :
        // `onAppear` enregistrait donc le chapitre entier en une fois, et la
        // position ne bougeait plus jamais pendant la lecture. « Reprendre »
        // ramenait à une position vieille de plusieurs sessions.
        // **Une seule ligne suffit** : à 60 %, un verset plus haut que l'écran
        // n'était jamais « visible », et la place s'y perdait (#1277).
        .onScrollVisibilityChange(threshold: 0.01) { visible in
            if visible { suivi.entre(verse.n) } else { suivi.sort(verse.n) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(selected ? "Toucher pour désélectionner" : "Toucher pour sélectionner")
    }
}

// MARK: - La barre d'actions

/// Ce qu'on peut faire d'une sélection de versets.
///
/// Elle remplace le menu contextuel par appui long : un menu ne peut agir que
/// sur le verset qu'on tient, alors qu'on surligne souvent un passage. C'est
/// le geste de YouVersion et de Bible Strong — on désigne, puis on agit.
private struct VerseActionBar: View {
    @Environment(ReadingModel.self) private var model
    @Environment(BriefMessages.self) private var messages: BriefMessages?
    @Environment(\.ontTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement
    var spacing = ONTSpacing()
    var echelle = ONTScaled()

    let chapter: Chapter
    @Binding var selection: Set<Int>
    @Binding var noteTarget: VerseSelection?
    /// Vrai quand l'ouverture vient de la pastille du widget.
    @Binding var autoShare: Bool
    /// Le verset dont on demande la source — tenu par le chapitre.
    @Binding var sourceDemandee: PositionDeVerset?

    /// **La position d'un verset, depuis son numéro affiché.**
    ///
    /// La carte ne connaît qu'un numéro — c'est ce que la sélection porte. La
    /// feuille, elle, veut une position, parce qu'une parashah qui couvre deux
    /// chapitres bibliques fait repartir la numérotation à ¹ et porte alors
    /// deux versets « 1 ».
    ///
    /// **On prend le premier des deux**, faute de mieux : la sélection d'un
    /// verset ne dit pas lequel des homonymes. C'est l'écart assumé de ce
    /// chemin-ci, et il ne concerne qu'une poignée d'unités — l'appui long,
    /// lui, sait exactement où le doigt s'est posé.
    private func positionDuVerset(_ n: Int) -> PositionDeVerset? {
        let tous = chapter.blocks.flatMap { bloc -> [Verse] in
            if case .verses(let versets) = bloc { return versets }
            return []
        }
        guard let i = tous.firstIndex(where: { $0.n == n }) else { return nil }
        return PositionDeVerset(livre: chapter.bookId, unite: chapter.id, position: i)
    }

    /// Ce qui part dans la feuille de partage. Rempli à l'appui, pas avant :
    /// rendre une image de 1080 × 1080 à chaque verset touché serait du
    /// gaspillage pur.
    @State private var partage: ONTShareItem?

    /// De combien le doigt a fait descendre la carte.
    @State private var glissement: CGFloat = 0

    /// Au-delà, on lâche : la carte s'en va.
    ///
    /// 60 points, soit un peu plus que la hauteur d'une ligne — assez pour
    /// qu'un doigt qui ripe en visant une couleur ne referme pas tout, assez
    /// peu pour que le geste ne se travaille pas.
    private static let seuil: CGFloat = 60

    var body: some View {
        VStack(spacing: 18) {
            poignee
            couleurs
            actions
        }
        .padding(.top, 10)
        .padding(.bottom, 14)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        // Une fenêtre posée sur la page, détachée des quatre bords : le texte
        // continue de courir derrière elle — et, depuis iOS 26, se devine à
        // travers le verre. Voir `FondDeVerre`.
        .modifier(FondDeVerre(theme: theme, forme: RoundedRectangle(cornerRadius: ONTRadius.barreDActions, style: .continuous)))
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        // La poignée promettait un geste que la carte ne tenait pas : elle
        // dit « objet posé par-dessus, écartable », et il fallait pourtant
        // viser la croix. On tient la promesse.
        .offset(y: glissement)
        .gesture(
            // 10 points avant de prendre la main, sinon le glissement vole
            // les appuis destinés aux pastilles de couleur.
            DragGesture(minimumDistance: 10)
                .onChanged { geste in
                    let hauteur = geste.translation.height
                    // Vers le haut, la carte résiste au lieu de se bloquer net :
                    // un arrêt sec se lit comme un défaut, une retenue se lit
                    // comme une limite.
                    glissement = hauteur > 0 ? hauteur : hauteur / 4
                }
                .onEnded { geste in
                    // La vitesse compte autant que la distance : un geste vif
                    // et court veut fermer, et attendre 60 points le ferait
                    // rebondir alors que le doigt est déjà parti.
                    let lance = geste.predictedEndTranslation.height
                    if geste.translation.height > Self.seuil || lance > Self.seuil * 2.5 {
                        // Pas d'animation ici : vider la sélection déclenche
                        // la transition de sortie déjà posée sur la barre, qui
                        // reprend la carte là où le doigt l'a laissée.
                        selection.removeAll()
                    } else {
                        ONTMouvement.avec(reduireLeMouvement, ONTMouvement.retourDeCarte) {
                            glissement = 0
                        }
                    }
                }
        )
        .ontFeuille(objet: $partage, titre: String(localized: "Partager")) { item in
            ONTActivityView(items: item.items)
        }
        .task {
            // Le geste économisé : venir du widget par « Partager » ouvre le
            // passage **et** la feuille, au lieu d'obliger à retoucher un
            // bouton qu'on vient déjà de toucher.
            guard autoShare else { return }
            autoShare = false
            partage = ONTShareItem(lien.map { [shareText, $0] } ?? [shareText])
        }
    }

    /// La poignée, et la sortie.
    ///
    /// La poignée dit « ceci est une carte posée par-dessus », ce que le
    /// lecteur sait lire d'un coup d'œil — et depuis qu'un glissement referme
    /// la carte, elle ne le dit plus en vain. La croix reste : un geste de
    /// glissement demande de la dextérité, un bouton n'en demande pas. Le
    /// renvoi, lui, est monté dans la barre de navigation : une ligne de moins
    /// ici, et il reste visible quand la carte descend.
    private var poignee: some View {
        ZStack {
            Capsule()
                .fill(theme.ink.opacity(0.16))
                .frame(width: 40, height: 5)
            HStack {
                Spacer()
                Button {
                    selection.removeAll()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: echelle(12), weight: .bold))
                        .foregroundStyle(theme.ink.opacity(0.5))
                        .frame(width: echelle(28), height: echelle(28))
                        .background(Circle().fill(theme.ink.opacity(0.07)))
                        // Le disque fait 28 points, la cible en fait 44 : le
                        // minimum d'Apple, atteint sans grossir le dessin.
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.ontPresse)
                .accessibilityLabel("Désélectionner")
                .accessibilityIdentifier("deselect-verses")
            }
        }
    }

    /// Les cinq teintes, réparties sur la largeur.
    ///
    /// Des carrés arrondis plutôt que des ronds : à cette taille un carré
    /// montre plus de couleur, et la distingue mieux d'une pastille de statut.
    /// La gomme prend la place que Bible Strong donne à sa flèche, à droite —
    /// elle n'apparaît que s'il y a quelque chose à effacer.
    private var couleurs: some View {
        HStack(spacing: 0) {
            ForEach(HighlightColor.allCases, id: \.self) { color in
                Button {
                    confirm(model.apply(color, to: selection, in: chapter))
                } label: {
                    RoundedRectangle(cornerRadius: ONTRadius.pastilleDeCouleur, style: .continuous)
                        .fill(ONTColors.highlight(color, theme.mode))
                        .frame(width: 34, height: 34)
                        .overlay {
                            // La forme, pour qui ne separe pas les teintes.
                            // Voir `ONTColors.highlightSymbole` : cinq voiles
                            // qui ne different que par la couleur ne sont pas
                            // cinq marquages pour tout le monde.
                            Image(systemName: ONTColors.highlightSymbole(color))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(theme.ink.opacity(0.55))
                                .accessibilityHidden(true)
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: ONTRadius.pastilleDeCouleur, style: .continuous)
                                .strokeBorder(theme.ink.opacity(0.10))
                        }
                        // La cible s'arrêtait au carré dessiné — 34 points,
                        // sous le minimum d'Apple. Elle prend maintenant toute
                        // la colonne, sans que le carré change de taille.
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(.ontPresse)
                .accessibilityLabel(color.label)
            }

            Button {
                confirm(model.clearHighlights(selection, in: chapter))
            } label: {
                Image(systemName: "eraser")
                    .font(.system(size: echelle(15), weight: .medium))
                    .foregroundStyle(theme.ink.opacity(0.6))
                    .frame(width: echelle(34), height: echelle(34))
                    .background(Circle().strokeBorder(theme.ink.opacity(0.18)))
                    // Le cercle est **tracé** et non rempli : sans forme de
                    // contact, son centre était un trou et seul le contour
                    // répondait. La colonne entière devient la cible, ce qui
                    // vaut mieux qu'un disque de 34 points — Apple en demande
                    // 44 au minimum.
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.ontPresse)
            .accessibilityLabel("Retirer le surlignage")
            .opacity(model.hasHighlight(selection, in: chapter) ? 1 : 0)
            .disabled(!model.hasHighlight(selection, in: chapter))
            .opacity(model.hasHighlight(selection, in: chapter) ? 1 : 0.4)
        }
    }

    /// Dit ce qui vient de changer, et offre de le défaire — la gomme emporte
    /// aussi les notes, sans rien demander.
    private func confirm(_ change: HighlightChange?) {
        guard let change else { return }
        messages?.show(
            BriefMessage(
                change.isRemoval ? String(localized: "Surlignage retiré") : String(localized: "Surligné"),
                systemImage: change.isRemoval ? "eraser" : "highlighter"
            ) { [model] in model.undo(change) })
    }

    /// Les actions : tuile au-dessus, mot en dessous.
    ///
    /// Le mot sous la tuile plutôt que dedans — la cible reste carrée et
    /// franche, l'intitulé peut s'allonger sans la déformer.
    private var actions: some View {
        HStack(spacing: 0) {
            // Une note se rattache à un verset : le domaine ne sait pas en
            // porter une sur un intervalle, et faire semblant en écrivant le
            // même texte partout produirait cinq notes à corriger une à une.
            if selection.count == 1, let only = selection.first {
                ActionTile(title: String(localized: "Noter"), icon: "square.and.pencil") {
                    noteTarget = VerseSelection(only)
                }
                .frame(maxWidth: .infinity)

                // **Le chemin sûr vers le verset d'origine.**
                //
                // L'appui long existe et c'est le geste que l'auteur voulait,
                // mais il se dispute le doigt avec deux interactions que le
                // système attache au texte : la sélection, et l'aperçu d'un
                // lien. Sur l'appareil, le résultat dépend de ce qu'on touche —
                // un mot doré ne répond pas comme une espace.
                //
                // Cette tuile ne dépend de rien : le verset est **déjà**
                // désigné quand elle paraît, et c'est là que l'auteur l'avait
                // cherchée en premier — « à la sélection d'un verset la feature
                // prévue apparaît pas ».
                //
                // Deux chemins pour un geste, et c'est le patron d'iOS : un qui
                // s'apprend, un qui va vite.
                ActionTile(title: String(localized: "Origine"), icon: "character.book.closed") {
                    sourceDemandee = positionDuVerset(only)
                    selection.removeAll()
                }
                .frame(maxWidth: .infinity)
            }
            ActionTile(title: String(localized: "Copier"), icon: "doc.on.doc") {
                // **Le lien vient aussi.**
                //
                // Le partage l'emportait, le presse-papier non — et rien ne le
                // disait. Le lecteur qui allume la bascule du lien la croit
                // vraie partout ; il colle son verset dans un message, et le
                // lien manque sans qu'aucun écran ne lui ait annoncé
                // l'exception.
                //
                // Une seule chaîne ici, et non deux objets comme au partage :
                // un presse-papier n'a qu'un contenu, et la ligne à part fait
                // que le destinataire peut citer le texte sans traîner
                // l'adresse.
                ONTPressePapier.poser(texteACopier)
                messages?.show(.copied)
                selection.removeAll()
            }
            .frame(maxWidth: .infinity)

            ActionTile(title: String(localized: "Partager"), icon: "square.and.arrow.up") {
                // Le lien accompagne le texte quand il en existe un. Deux
                // objets dans la même feuille : la messagerie prend le texte,
                // et les applications qui savent lire une URL en tirent un
                // aperçu.
                partage = ONTShareItem(lien.map { [shareText, $0] } ?? [shareText])
            }
            .frame(maxWidth: .infinity)

            ActionTile(title: String(localized: "Image"), icon: "photo") {
                let choisis = chapterVerses.filter { selection.contains($0.n) }
                guard let image = ONTShareImage.render(
                    verses: choisis,
                    reference: reference,
                    theme: theme
                ) else { return }
                // L'image d'abord, le texte ensuite : une messagerie qui ne
                // sait pas afficher l'image garde au moins la citation, et
                // celle qui sait met le texte en légende.
                partage = ONTShareItem([image, shareText])
            }
            .frame(maxWidth: .infinity)

            ActionTile(title: String(localized: "Tout"), icon: "checklist") {
                selection = Set(chapterVerses.map(\.n))
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Les versets du chapitre, dans l'ordre.
    private var chapterVerses: [Verse] {
        chapter.blocks
            .compactMap { block -> [Verse]? in
                if case .verses(let group) = block { return group }
                if let quoted = block.quotedVerse { return [quoted] }
                return nil
            }
            .flatMap(\.self)
            .sorted { $0.n < $1.n }
    }

    /// Le renvoi, en intervalles : « Bereshit 1:1-3, 7 » plutôt que sept
    /// numéros à la file. Le calcul vit dans `VerseRange`, pas ici — voir le
    /// plantage qui l'y a envoyé.
    private var reference: String {
        VerseRange.reference(selection, chapterTitle: chapter.title)
    }

    /// Le corps de la traduction seul.
    ///
    /// Un passage qu'on partage se lit d'une traite : ni gloses, ni
    /// translittérations, ni hébreu. L'appareil critique appartient à la
    /// liseuse, pas à une capture qui part dans une conversation.
    private var shareText: String {
        // Le repli des espaces est fait par `plainText()` depuis qu'il écrit
        // au fil — et mieux : retours à la ligne préservés, ponctuation
        // française respectée. Le `{2,}` qui traînait ici écrasait tout.
        Partage.composer(
            chapterVerses
                .filter { selection.contains($0.n) }
                .map { Partage.Morceau(numero: $0.n, texte: $0.nodes.plainText()) },
            reference: reference,
            reglages: model.preferences.partage
        )
    }

    /// Ce que le bouton « Copier » met dans le presse-papier.
    ///
    /// Le même texte que le partage, plus le lien sur sa propre ligne quand la
    /// bascule l'allume. Séparé par une ligne blanche, comme la signature, et
    /// pour la même raison : ce qui se cite doit pouvoir se détacher de ce qui
    /// l'accompagne.
    private var texteACopier: String { Partage.avecLien(shareText, lien) }

    /// Le lien public du passage, s'il existe un domaine.
    ///
    /// `nil` tant que `ONTWebBaseURL` n'est pas renseigné : un lien `ont://`
    /// collé dans une conversation n'est pas cliquable, et ne mène nulle part
    /// pour qui n'a pas l'app. Mieux vaut partager sans lien que partager une
    /// adresse morte.
    private var lien: URL? {
        guard model.preferences.partage.lien else { return nil }
        return Router.webLink(
            book: chapter.bookId,
            chapter: chapter.id,
            verses: VerseRange.label(selection)
        )
    }
}

/// Une action de la barre — une tuile, pas un mot souligné.
///
/// La cible fait 60 × 46 : au-dessous, on rate le bouton en tenant le
/// téléphone d'une main, ce qui est exactement la posture de lecture.
private struct ActionTile: View {
    @Environment(\.ontTheme) private var theme
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ActionTileLabel(title: title, icon: icon, theme: theme)
        }
        .buttonStyle(.ontPresse)
    }
}

private struct ActionTileLabel: View {
    let title: String
    let icon: String
    /// Le thème passé en paramètre et non lu dans l'environnement : cette
    /// étiquette est aussi construite hors d'un contexte de vue.
    let theme: ONTTheme

    var body: some View {
        VStack(spacing: 6) {
            // La pastille est en points **fixes**, et c'est la seule chose de
            // l'app qui ne suit pas le curseur des réglages. Ce n'est pas un
            // oubli, c'est le seul arbitrage possible.
            //
            // Cinq tuiles se partagent une largeur qui, elle, ne grandit pas :
            // ce que la pastille prend, elle le prend à l'écart qui la sépare
            // de sa voisine. Mesuré sur deux captures, en rapport écart/tuile —
            // le seul chiffre que deux échelles rendent comparable :
            //
            //     pastille fixe          0,43   la rangée respire
            //     pastille à l'échelle   0,22   les tuiles se touchent
            //
            // Ce qui porte le sens, ce n'est pas le symbole mais le mot en
            // dessous — et lui suit le curseur. On perd donc une icône qui
            // grandit, pas une information qui se lit.
            Image(systemName: icon)
                .font(.system(size: ONTUI.points(18), weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 52, height: 44)
                .modifier(BoutonDeVerre(theme: theme))
            Text(title)
                .font(ONTUI.caption2)
                .foregroundStyle(theme.ink.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .contentShape(.rect)
    }
}

/// Pose le moteur de dessin, ou ne pose rien.
///
/// Un `if` dans un `ViewModifier` plutôt qu'à l'appel : la chaîne autour reste
/// écrite une seule fois. L'identité de la vue change quand on passe de l'un à
/// l'autre — c'est-à-dire au premier verset désigné et au dernier relâché,
/// deux fois par sélection, jamais pendant.
/// **La carte des actions en Liquid Glass**, comme la feuille de partage
/// d'iOS 26 (Gloire, 17/12/26, capture à l'appui : « ce magnifique menu avec
/// un fond flou, transparent, liquid glass ; je veux le même »). Le verre
/// floute la page dessous au lieu de la cacher sous un fond plein. Sans le
/// verre (avant iOS 26), le fond d'avant : surface, ombre, liseré.
private struct FondDeVerre<Forme: Shape>: ViewModifier {
    let theme: ONTTheme
    let forme: Forme

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            // **`.clear`, le verre le plus transparent.** Gloire, 17/12/26 :
            // « je veux le minimum, comme ce que j'ai mis dans mes réglages ».
            // Le curseur Clair ↔ Teinté d'iOS ne se lit par aucune API
            // publique (SDK 27.3, et rien de documenté ailleurs), et il ne
            // modulait pas la carte en `.regular` : la variante est posée ici.
            // « Réduire la transparence » reste respecté par le système.
            //
            // **Teinté de la surface à 40 %**, entre les deux : `.regular` était
            // trop opaque, `.clear` seul trop transparent (« rends plus
            // opaque », même soir). La teinte vient du thème, donc suit le
            // sombre.
            content.glassEffect(.clear.tint(theme.surface.opacity(0.4)), in: forme)
        } else {
            content
                .background {
                    forme
                        .fill(theme.surface)
                        .shadow(color: .black.opacity(theme.mode.isDark ? 0.6 : 0.18), radius: 22, y: 4)
                }
                .overlay { forme.stroke(theme.separator) }
        }
    }
}

/// La pastille d'une tuile en verre, qui réagit au toucher — les boutons de
/// la feuille de partage. Une capsule et non un cercle : la pastille garde ses
/// 52 × 44 points mesurés (voir `ActionTileLabel`). Sans le verre, la teinte
/// d'avant.
private struct BoutonDeVerre: ViewModifier {
    let theme: ONTTheme

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content.glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: ONTRadius.outil, style: .continuous))
        } else {
            content.background(
                RoundedRectangle(cornerRadius: ONTRadius.outil, style: .continuous)
                    .fill(theme.accent.opacity(0.12)))
        }
    }
}

private struct Estompage: ViewModifier {
    let moteur: ONTProseRenderer?

    func body(content: Content) -> some View {
        if let moteur {
            content.textRenderer(moteur)
        } else {
            content
        }
    }
}

/// Le texte d'un bloc en prose, et **rien d'autre**.
///
/// Séparée de `FlowingVerses` pour une seule raison : être `Equatable`, donc
/// pouvoir être sautée. Tout ce qui la rend est ici, sous forme de valeurs
/// comparables — pas d'environnement, pas de fermeture, pas de liaison.
///
/// ## Ce que ça corrige
///
/// La sélection était lente en prose continue, et la fusion des blocs en est la
/// cause indirecte : un bloc n'est plus un verset mais une section entière, et
/// chaque appui faisait recomposer **et remettre en page** tous les blocs de
/// l'unité, y compris ceux que la sélection ne touche pas. La composition
/// coûte 0,14 ms par verset — mesuré, linéaire — mais la mise en page d'un
/// `Text` de trente versets coûte bien plus, et elle avait lieu partout.
private struct Prose: View, Equatable {
    let verses: [Verse]
    let theme: ONTTheme
    let surlignages: [Int: Color]
    /// Les versets désignés, **et seulement quand le moteur ne peut pas les
    /// dessiner** — un bloc trop haut pour un tampon de rendu.
    ///
    /// `nil` est le cas courant : le moteur s'en charge, la composition reste
    /// stable, et cette vue se saute. Non-`nil`, elle entre dans la
    /// comparaison ci-dessous, donc la composition se refait — c'est le prix
    /// du repli, et il ne se paie que là où l'autre chemin ne marche pas.
    let designation: Set<Int>?

    /// Les versets ne sont **pas** comparés en profondeur.
    ///
    /// Un `Verse` porte son arbre d'inline ; comparer trente arbres à chaque
    /// appui coûterait ce que le saut cherche à économiser. Dans une unité
    /// ouverte, le contenu d'un bloc ne change pas — son premier numéro et sa
    /// longueur l'identifient donc suffisamment.
    /// `nonisolated` : la comparaison ne touche que des valeurs, et SwiftUI
    /// peut l'appeler hors de l'acteur principal. Sans cette annotation, la
    /// conformité franchit la frontière d'isolation et Swift 6 la refuse.
    nonisolated static func == (a: Prose, b: Prose) -> Bool {
        a.verses.first?.n == b.verses.first?.n
            && a.verses.count == b.verses.count
            && a.surlignages == b.surlignages
            && a.theme == b.theme
            // **Sans cette ligne, le repli ne s'afficherait jamais.** La vue
            // est sautée quand elle se compare égale, et changer de sélection
            // ne changerait alors rien à l'écran — le défaut même qu'on répare.
            && a.designation == b.designation
    }

    var body: some View {
        ONTBalises.durant("corps-evalue") {
            ONTTextRenderer.flowingText(
                verses: verses,
                theme: theme,
                highlight: { surlignages[$0] },
                designation: designation
            )
        }
        .lineSpacing(theme.lineSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Les versets à la suite, en prose continue.
///
/// Un seul `Text` pour tout un bloc. La découpe en versets reste lisible —
/// les numéros sont là, en exposant — mais elle ne coupe plus la phrase.
/// C'est la lecture suivie ; le bloc par verset reste le mode d'étude.
private struct FlowingVerses: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.readingSpotlight) private var spotlight
    @Environment(\.ontSuivi) private var suivi
    @Environment(ReadingModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.ontTheme) private var theme
    var spacing = ONTSpacing()

    let verses: [Verse]
    let chapter: Chapter
    @Binding var selection: Set<Int>

    @Binding var sourceDemandee: PositionDeVerset?
    /// La hauteur mesurée du bloc — nécessaire pour convertir un appui en
    /// verset.
    @State private var hauteurDuBloc: CGFloat = 0

    /// **Quel verset se trouve à cette hauteur.**
    ///
    /// La prose continue n'a pas de vue par verset : tout coule dans un seul
    /// paragraphe. On réemploie donc `parts`, la répartition au prorata des
    /// signes que le repérage du défilement emploie déjà — c'est ce qu'on a de
    /// plus proche de la hauteur réelle sans demander sa mise en page au
    /// moteur de texte.
    ///
    /// Approximatif, et assumé : un verset dense en gloses occupe plus de
    /// place que sa part de signes ne le dit. L'écart se paie d'un verset
    /// voisin, jamais d'un silence — et le lecteur corrige d'un glissement,
    /// puisque la feuille change de verset au doigt.
    /// La position d'un verset dans son unité — voir la note de `VerseRow`.
    private func positionDansLUnite(de v: Verse) -> PositionDeVerset? {
        let tous = chapter.blocks.flatMap { bloc -> [Verse] in
            if case .verses(let versets) = bloc { return versets }
            return []
        }
        guard let i = tous.firstIndex(of: v) else { return nil }
        return PositionDeVerset(livre: chapter.bookId, unite: chapter.id, position: i)
    }

    private func versetA(_ y: CGFloat) -> Verse? {
        guard hauteurDuBloc > 0 else { return verses.first }
        var haut: CGFloat = 0
        for part in parts {
            let bas = haut + hauteurDuBloc * part.part
            if y < bas { return verses.first { $0.n == part.verset } }
            haut = bas
        }
        return verses.last
    }

    /// La part de la sélection qui tombe dans ce bloc.
    private var selectionLocale: Set<Int> {
        selection.isEmpty ? [] : selection.intersection(verses.map(\.n))
    }

    /// La part de hauteur que chaque verset occupe dans le bloc.
    ///
    /// Au prorata des signes affichés — c'est ce qu'on a de plus proche de la
    /// hauteur réelle sans demander sa mise en page au moteur de texte. Un
    /// verset vide de tout signe recevrait une part nulle et deviendrait
    /// inatteignable : on lui en garantit une minime.
    private var parts: [(verset: Int, part: CGFloat)] {
        let signes = verses.map { verse in
            max(
                1,
                verse.nodes.plainText(
                    gloss: theme.preferences.showGloss,
                    level3: theme.preferences.showLevel3
                ).count
            )
        }
        let total = CGFloat(signes.reduce(0, +))
        return zip(verses, signes).map { verse, compte in
            (verset: verse.n, part: CGFloat(compte) / total)
        }
    }

    /// L'échelle de l'écran — deux ou trois pixels par point.
    ///
    /// Elle entre dans le plafond parce que le tampon se compte en **pixels**
    /// quand la vue se mesure en points : le même bloc tient sur un écran à
    /// deux, et déborde à trois.
    @Environment(\.displayScale) private var echelleDeLEcran

    /// La hauteur rendue du bloc, relevée à sa pose.
    ///
    /// Zéro avant la première mesure — et le moteur ne se pose donc pas au
    /// premier passage. C'est le bon sens de l'inégalité : on n'estompe qu'une
    /// fois qu'on sait que c'est sans danger.
    @State private var hauteur: CGFloat = 0

    /// Le plafond d'un tampon de rendu, en points.
    ///
    /// Demandé au GPU plutôt qu'écrit en dur. La première parade inscrivait
    /// 8192 px, relevé sur le simulateur — vrai là, et faux sur un téléphone,
    /// qui en accepte le double depuis l'A11. Le plafond prudent coûtait alors
    /// l'estompage sur presque toutes les sections : une section de Bereshit 19
    /// fait 13 695 px, sous ce que la machine sait faire et au-dessus de ce
    /// qu'on lui accordait. Voir `ONTTampon`.
    private var plafondDuTampon: CGFloat {
        ONTTampon.plafondEnPoints(echelle: echelleDeLEcran)
    }

    /// **Le moteur ne se pose que s'il tient dans un tampon**, et c'est
    /// presque jamais : mesuré à **13 960 pt** pour *Bereshit* 17 contre un
    /// plafond de 2 594 (simulateur) ou 5 188 (appareil).
    ///
    /// La lecture suivie ne fabrique pas un bloc par paragraphe : elle fabrique
    /// **un seul `Text` par unité**. Le commentaire d'origine parlait de blocs
    /// de 2 878 à 4 042 pt — c'était avant que les sections ne fusionnent.
    /// Depuis, la condition est fausse pour tout chapitre réel, et le voile
    /// comme le pointillé avaient disparu sans que rien ne le dise.
    ///
    /// On garde la condition : quand elle est vraie, le moteur repeint sans
    /// remettre en page, et c'est mieux. Quand elle est fausse, `Prose` pose
    /// les mêmes marques en attributs — voir son paramètre `designation`.
    private var peutEstomper: Bool {
        !selection.isEmpty && hauteur > 0 && hauteur <= plafondDuTampon
    }

    /// Le verset trouvé, s'il est dans ce bloc — voir `SpotlightDimming`.
    private var spotlightLocal: Set<Int> {
        guard let spotlight, verses.contains(where: { $0.n == spotlight }) else { return [] }
        return [spotlight]
    }

    /// **Le focus au verset près, dans le texte continu.** Un morceau porte
    /// plusieurs versets : l'estomper ou non laissait les voisins du verset
    /// trouvé aussi nets que lui — relevé par Gloire sur un premier verset. Le moteur
    /// qui estompe déjà les versets non sélectionnés le fait ici pour le seul
    /// verset trouvé, sans trait de sélection.
    private var peutAllumer: Bool {
        selection.isEmpty && !spotlightLocal.isEmpty && hauteur > 0 && hauteur <= plafondDuTampon
    }

    private var moteurDEstompage: ONTProseRenderer? {
        if peutEstomper {
            return ONTProseRenderer(
                selection: selectionLocale,
                uneSelectionExiste: true,
                estompe: ONTColors.dimmedOpacity,
                trait: ONTColors.accent(theme.mode).opacity(0.8),
                corps: theme.scaledTextSize)
        }
        if peutAllumer {
            return ONTProseRenderer(
                selection: spotlightLocal,
                uneSelectionExiste: true,
                estompe: 0.45,
                trait: .clear,
                corps: theme.scaledTextSize,
                flou: reduceMotion ? 0 : 3)
        }
        return nil
    }

    /// En combien de morceaux rendre ce bloc — calibré sur la hauteur mesurée.
    /// **La hauteur visée par morceau, et pourquoi ce n'est plus le tampon.**
    ///
    /// Le premier découpage se calait sur `plafondDuTampon` — la limite de
    /// rastérisation, 8192 px sur simulateur et **16384 sur un téléphone**. Le
    /// même chapitre était donc coupé en six chez moi et en **trois** chez
    /// l'auteur : il remettait en page deux fois plus de texte à chaque appui
    /// que ce que je mesurais. Mes chiffres étaient justes et ne décrivaient
    /// pas son app.
    ///
    /// Le tampon ne concerne que le moteur de rendu, et le moteur ne sert plus
    /// ici : au-dessus de sa limite il ne dessine rien, et c'est justement le
    /// cas de toute unité réelle. Ce qui décide de la taille d'un morceau est
    /// donc le **coût de sa mise en page**, qui ne dépend d'aucune plateforme.
    ///
    /// 1 800 points, soit trois à quatre versets. Mesuré sur `bereshit-17` :
    ///
    /// ```text
    /// une seule pièce     1 233 ms      aucune césure
    /// morceaux de 2 300     805 ms      5 césures sur 27 versets
    /// morceaux de   700     507 ms      ~20 césures — la prose suivie n'existe plus
    /// ```
    ///
    /// Le choix n'est pas technique : un morceau plus petit est plus rapide et
    /// coupe la prose plus souvent. 1 800 garde la lecture suivie lisible —
    /// une césure tous les trois ou quatre versets se lit comme un paragraphe.
    private static let hauteurVisee: CGFloat = 1_800

    private var morceaux: Int {
        guard hauteur > Self.hauteurVisee else { return 1 }
        return Int((hauteur / Self.hauteurVisee).rounded(.up))
    }

    /// Les versets répartis en morceaux d'égale hauteur, au prorata des signes.
    private var versetsParMorceau: [[Verse]] {
        let n = morceaux
        guard n > 1 else { return [verses] }
        let poids = parts.map(\.part)
        let total = poids.reduce(0, +)
        guard total > 0 else { return [verses] }
        let cible = total / CGFloat(n)
        var groupes: [[Verse]] = []
        var courant: [Verse] = []
        var cumul: CGFloat = 0
        for (i, verse) in verses.enumerated() {
            courant.append(verse)
            cumul += poids[i]
            if cumul >= cible, groupes.count < n - 1 {
                groupes.append(courant)
                courant = []
                cumul = 0
            }
        }
        if !courant.isEmpty { groupes.append(courant) }
        return groupes
    }

    /// Les surlignages de ce bloc, relevés une fois.
    ///
    /// En table plutôt qu'en fermeture : une fermeture n'est pas comparable,
    /// donc elle rendrait `Prose` toujours différente d'elle-même et le saut
    /// ne se produirait jamais.
    private var surlignages: [Int: Color] {
        verses.reduce(into: [:]) { table, verse in
            guard let marque = model.highlight(chapterId: chapter.id, verse: verse.n) else { return }
            table[verse.n] = ONTColors.highlight(marque.color, theme.mode)
                .opacity(ONTColors.highlightOpacity)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(versetsParMorceau.enumerated()), id: \.offset) { _, groupe in
                // **Seul le morceau qui porte la désignation touche au texte.**
                //
                // C'est ici que se jouait la lenteur. Avant ce chantier,
                // toucher un verset ne touchait **pas** le texte : `Prose` est
                // `.equatable()` et ignore la sélection, donc rien ne se
                // recomposait. Poser le voile en attributs partout a ajouté une
                // recomposition **et** une mise en page à un geste qui n'en
                // coûtait aucune — et le découpage n'en a réduit que la part.
                //
                // Un morceau sans verset désigné n'a pas besoin des attributs
                // pour être baissé : `.opacity` le fait au **dessin**, sans
                // toucher à la chaîne, donc sans remise en page. Seul celui qui
                // porte le verset en a besoin, pour le distinguer de ses
                // voisins immédiats et lui poser son pointillé.
                let designes = selection.intersection(groupe.map(\.n))
                Prose(
                    verses: groupe,
                    theme: theme,
                    surlignages: surlignages,
                    designation: peutEstomper || designes.isEmpty ? nil : designes
                )
                .equatable()
                .opacity(selection.isEmpty || !designes.isEmpty ? 1 : ONTColors.dimmedOpacity)
                // Le paragraphe continu est un seul texte, qu'on ne floute pas
                // en partie : le focus estompe les **morceaux** qui ne portent
                // pas le verset trouvé.
                .modifier(SpotlightDimming(
                    isDimmed: spotlight.map { verset in !groupe.contains { $0.n == verset } } ?? false))
            }
        }
        // **L'appui long, en prose continue.** Il n'y a pas de vue par verset
        // ici : on lit la hauteur du doigt et on la convertit avec la même
        // répartition que le repérage du défilement.
        .ontAppuiLong(sentirLeContact: model.preferences.haptiques.contains(.contact)) { ou in
            guard let v = versetA(ou.y) else { return }
            sourceDemandee = positionDansLUnite(de: v)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
            hauteurDuBloc = $0
        }
        // La sélection vit ici, dans le moteur de dessin. Il change à chaque
        // appui, et c'est voulu : SwiftUI **redessine** sans remettre en page.
        //
        // C'était la cause de la lenteur. Estompage et soulignement écrits dans
        // la chaîne composée la faisaient changer, donc SwiftUI refaisait la
        // mise en page de toute la section — 31,3 ms pour trente versets, quand
        // le mode blocs n'en refait que 0,9. Aucune des deux ne déplace un
        // glyphe, mais rien ne permettait de le lui dire.
        //
        // Et **seulement** quand une sélection existe. Sans elle, le moteur ne
        // fait rien : il recopie le contexte et redessine chaque fragment tel
        // quel. Il coûtait pourtant la moitié du livre.
        //
        // ## Ce qu'on a mesuré
        //
        // Dix chapitres de Bereshit sur dix-neuf ne s'affichaient pas — titre
        // de section visible, texte absent. Le corpus était sain, les blocs
        // construits, le texte composé (jusqu'à 1350 caractères par verset),
        // mis en page (blocs de 2878 à 4042 pt) et `draw` appelé avec ses
        // 95 lignes. Tout fonctionnait, et rien ne s'affichait.
        //
        // La frontière s'est révélée en comparant la hauteur du **premier**
        // bloc de chaque chapitre — un chapitre paraît vide quand c'est son
        // premier bloc qui se tait :
        //
        //     ch12  7250 px  s'affiche
        //     ch6   8634 px  muet
        //     ch14 13067 px  muet
        //
        // Soit 8192 px, la taille maximale d'un tampon de rendu. Poser un
        // `TextRenderer` oblige SwiftUI à rasteriser le `Text` hors écran pour
        // le donner au moteur ; au-delà de cette hauteur le tampon n'existe
        // pas, et le dessin est silencieusement perdu. Aucune erreur, aucune
        // trace — le texte est simplement absent.
        //
        // La lecture suivie fabrique exactement ces blocs-là : une section
        // entière en un seul `Text`. Plus le lecteur grossit le texte, plus il
        // en perd — l'inverse de ce que le réglage promet.
        //
        // Ne poser le moteur qu'avec une sélection rend la lecture — le cas de
        // très loin le plus fréquent — à un rendu natif, sans tampon et sans
        // limite. Il reste que sélectionner un verset dans une section très
        // haute retombe dans le même piège : c'est un chantier à part, qui
        // demande de renoncer au bloc unique.
        //
        // Le bloc est donc **mesuré**, et le moteur ne se pose que s'il tient
        // dans un tampon. Un bloc trop haut perd l'estompage — le verset
        // désigné ne se détache plus de ses voisins — mais il reste lisible.
        // Perdre une nuance vaut mieux que perdre le texte, et la carte
        // d'actions comme le renvoi du titre disent déjà ce qui est désigné.
        //
        // Mesuré plutôt que deviné à partir du nombre de caractères : la
        // hauteur dépend de la fonte, du corps choisi, du curseur système et de
        // la largeur de l'écran. Une estimation se tromperait exactement là où
        // le lecteur a le plus grossi son texte.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hauteur = $0 }
        .modifier(Estompage(moteur: moteurDEstompage))
        .padding(.horizontal, spacing.xs)
        // Des ancres invisibles, une par verset, **derrière** la prose.
        //
        // ## Ce qu'elles réparent
        //
        // En prose, un bloc est une section entière dans un seul `Text` : il
        // n'y a plus de vue par verset. La reprise de lecture retenait donc le
        // **premier verset du bloc**, et « Reprendre » ramenait au début de la
        // section au lieu de l'endroit qu'on lisait. Tant que les blocs
        // valaient un verset, ça ne se voyait pas ; la fusion l'a révélé.
        //
        // ## Pourquoi une superposition
        //
        // Elle ne participe pas à la mise en page — elle épouse la taille du
        // texte, sans rien lui imposer. Chaque ancre reçoit la part de hauteur
        // que son verset occupe dans le bloc, estimée sur le **nombre de
        // signes réellement affichés** : les gloses et l'hébreu comptent quand
        // ils sont allumés, et pas quand ils sont éteints.
        //
        // C'est une approximation — un verset serré et un verset aéré ne
        // tiennent pas la même place à nombre de signes égal. Elle vaut à un
        // verset près, là où l'ancien procédé se trompait d'une section
        // entière. Et surtout elle rend les deux sens : ces ancres sont à la
        // fois ce que `proxy.scrollTo` vise et ce qui dit où l'on est.
        .overlay {
            GeometryReader { cadre in
                VStack(spacing: 0) {
                    ForEach(parts, id: \.verset) { part in
                        Color.clear
                            .frame(height: cadre.size.height * part.part)
                            .id(VerseAnchor(n: part.verset))
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .readingPage) } action: {
                                suivi.frames[part.verset] = $0
                            }
                            .onScrollVisibilityChange(threshold: 0.01) { visible in
                                if visible { suivi.entre(part.verset) } else { suivi.sort(part.verset) }
                            }
                    }
                }
            }
            // Une matière de repérage, pas une cible : elle ne doit voler ni un
            // appui sur un intraduisible, ni le curseur de VoiceOver.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        // Une seule voix pour la section, au lieu de quatre-vingt-quinze.
        //
        // ## Ce qu'on a mesuré
        //
        // Chaque fragment de la prose porte un lien — le renvoi qui rend le
        // verset touchable — et SwiftUI en fait autant d'éléments
        // d'accessibilité. Relevé sur Bereshit 11 : sept textes, et
        // **quatre-vingt-quinze liens**. VoiceOver les annonce un à un, chacun
        // précédé de « lien », coupés là où le balisage change et non là où la
        // phrase finit :
        //
        //     lien »  unifiés (devarim ahadim / …) [
        //     lien » devarim
        //     lien »  — intraduisible, pluriel de
        //
        // Le texte n'était donc pas muet — il était haché, et illisible à
        // l'oreille pour cette raison.
        //
        // ## Ce qu'on perd, et pourquoi c'est le bon échange
        //
        // En ignorant les enfants, on prive VoiceOver du moyen de désigner un
        // verset par un appui. L'appui visuel, lui, ne bouge pas : la
        // détection tactile ne passe pas par l'arbre d'accessibilité.
        //
        // Pouvoir lire un chapitre d'une traite vaut mieux que pouvoir en
        // surligner un verset sans pouvoir le lire. Rendre les deux demande de
        // sortir la sélection des liens — un chantier, pas un réglage.
        // ## Pourquoi une **représentation** et non une étiquette
        //
        // `accessibilityElement(children: .ignore)` ne change rien ici, et on
        // s'en est assuré avant d'écrire ceci : quatre-vingt-quinze liens
        // avant, quatre-vingt-quinze après. Ce modificateur écarte les vues
        // **enfants** ; or ces liens ne sont pas des vues, ils naissent dans
        // l'`AttributedString` d'un seul `Text` et SwiftUI les expose depuis
        // l'intérieur.
        //
        // `accessibilityRepresentation` remplace l'arbre entier par celui d'une
        // autre vue. On lui donne un texte nu — même contenu, aucun lien — et
        // c'est lui que VoiceOver rencontre.
        .accessibilityRepresentation {
            Text(ONTTextRenderer.aLireAVoixHaute(verses: verses, theme: theme))
                // Du texte suivi : VoiceOver en change l'intonation et permet
                // d'y naviguer par phrase plutôt que d'un bloc à l'autre.
                .accessibilityTextContentType(.narrative)
        }
    }
}

// MARK: - Les blocs

private struct BlockView: View {
    @Environment(\.ontTheme) private var theme
    var spacing = ONTSpacing()

    let block: Block
    let chapter: Chapter
    @Binding var noteTarget: VerseSelection?
    @Binding var selection: Set<Int>
    /// Passe jusqu'aux versets — voir le commentaire du chapitre.
    @Binding var sourceDemandee: PositionDeVerset?

    /// Titres, paragraphes et listes reculent avec le reste : un intertitre
    /// resté noir au milieu d'une page estompée attirerait l'œil plus que la
    /// sélection elle-même.
    private var dim: Double { selection.isEmpty ? 1 : ONTColors.dimmedOpacity }

    var body: some View {
        content.opacity(isVerses ? 1 : dim)
    }

    /// Les versets gèrent leur propre opacité, verset par verset.
    private var isVerses: Bool {
        if case .verses = block { return true }
        // Une citation-verset s'estompe comme un verset, et non comme un bloc :
        // sinon, sélectionnée, elle serait atténuée par-dessus sa propre sélection.
        return block.quotedVerse != nil
    }

    @ViewBuilder
    private var content: some View {
        switch block {
        case .heading(let niveau, let nodes):
            // Les intertitres du corps — « Noach trouve grâce », « les fils
            // d'Elohim et les Nephilim ». Ce sont eux qui font d'un chapitre
            // une suite de scènes plutôt qu'un mur, et c'est par eux qu'on
            // navigue quand on ne voit pas la page.
            //
            // **Le style passe par `fond:` et non par `.font()`.** Les deux
            // modificateurs qui étaient ici ne peignaient rien : `compose`
            // pose la fonte sur chaque morceau, et un attribut de morceau
            // passe devant le modificateur du `Text`. L'intertitre s'est donc
            // affiché en Literata encre pendant des semaines, alors que le
            // jeton déclare Jost demi-gras en `brandInk`.
            Text(ONTTextRenderer.compose(nodes, theme: theme, fond: niveau <= 2 ? theme.type.heading : theme.type.subheading))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, spacing.s)

        case .verses(let verses):
            if theme.preferences.continuous {
                FlowingVerses(
                    verses: verses, chapter: chapter, selection: $selection,
                    sourceDemandee: $sourceDemandee
                )
            } else {
                VStack(alignment: .leading, spacing: theme.verseSpacing) {
                    ForEach(verses) { verse in
                        VerseRow(
                            verse: verse,
                            chapter: chapter,
                            noteTarget: $noteTarget,
                            selection: $selection,
                            sourceDemandee: $sourceDemandee
                        )
                    }
                }
            }

        case .paragraph(let nodes):
            Text(ONTTextRenderer.compose(nodes, theme: theme))
                .lineSpacing(theme.lineSpacing)
                .textSelection(.enabled)

        case .quote(let nodes):
            // ## Une citation, et non plus un encart
            //
            // La barre dorée est partie. Gloire, le 10 décembre 2026 : « je veux
            // que tu enlèves la barre jaune, juste une indentation c'est
            // suffisant et rends-la cliquable ». Le retrait suffit à dire
            // « ceci est cité ».
            //
            // Et une citation numérotée est un verset de l'unité : elle passe
            // par `VerseRow`, comme les autres — sélection, surlignage, partage,
            // numéro posé comme celui de ses voisins.
            Group {
                if let verse = block.quotedVerse {
                    VerseRow(
                        verse: verse,
                        chapter: chapter,
                        noteTarget: $noteTarget,
                        selection: $selection,
                        sourceDemandee: $sourceDemandee
                    )
                } else {
                    Text(ONTTextRenderer.compose(nodes, theme: theme))
                        .lineSpacing(theme.lineSpacing)
                }
            }
            .padding(.leading, spacing.l)

        case .list(let ordered, let items):
            VStack(alignment: .leading, spacing: spacing.s) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: spacing.s) {
                        Text(ordered ? "\(index + 1)." : "—")
                            .foregroundStyle(ONTColors.accent(theme.mode))
                            .font(ONTUI.ligneDeListe)
                        Text(ONTTextRenderer.compose(item, theme: theme))
                    }
                }
            }

        case .table(let headers, let rows):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: spacing.l, verticalSpacing: spacing.s) {
                    GridRow {
                        ForEach(Array(headers.enumerated()), id: \.offset) { _, cell in
                            Text(ONTTextRenderer.compose(cell, theme: theme)).fontWeight(.semibold)
                        }
                    }
                    Divider()
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                Text(ONTTextRenderer.compose(cell, theme: theme))
                            }
                        }
                    }
                }
            }

        case .rule:
            GoldRule(opacity: 0.6)
        }
    }
}

/// Le pied d'unité — version, verrouillage, décisions terminologiques propres.
private struct FooterView: View {
    @Environment(\.ontTheme) private var theme
    var spacing = ONTSpacing()

    let footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: spacing.m) {
            GoldRule()

            HStack(spacing: spacing.xs) {
                Image(systemName: footer.locked ? "lock.fill" : "pencil.line")
                Text(footer.locked ? "Verrouillée" : "À valider").font(ONTUI.caption)
                if let version = footer.version {
                    Text("· Version \(version)").font(ONTUI.caption)
                }
            }
            .font(ONTUI.caption)
            .foregroundStyle(ONTColors.accent(theme.mode))

            if !footer.notes.isEmpty {
                SectionCaption(String(localized: "Décisions terminologiques"))
                ForEach(Array(footer.notes.enumerated()), id: \.offset) { _, note in
                    Text(plain(note)).font(ONTUI.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.top, spacing.m)
    }

    private func plain(_ block: Block) -> AttributedString {
        switch block {
        case .paragraph(let nodes), .heading(_, let nodes), .quote(let nodes):
            ONTTextRenderer.compose(nodes, theme: theme)
        case .list(_, let items):
            items.reduce(into: AttributedString()) { output, item in
                output += ONTTextRenderer.compose(item, theme: theme) + AttributedString("\n")
            }
        default:
            AttributedString()
        }
    }
}

// MARK: - La note

private struct NoteEditor: View {
    @Environment(ReadingModel.self) private var model
    @Environment(BriefMessages.self) private var messages: BriefMessages?
    @Environment(\.ontTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let chapter: Chapter
    let verse: Int

    @State private var text = ""

    var body: some View {
        #if os(macOS)
            // **Pas de pile ni de barre d'outils ici : la carte est la chrome.**
            //
            // Dans la surimpression du Mac, un `NavigationStack` projette ses
            // boutons dans la barre de titre de la **fenêtre** — « Annuler »
            // et « Enregistrer » se sont retrouvés en haut à droite de l'écran,
            // à quatre cents points de la carte qu'ils commandent. Mesuré sur
            // capture, comme le lac de vide sous la note : le formulaire étant
            // avide de hauteur, la carte figée faisait 756 pt pour 250 de
            // contenu. Une pile compacte se blottit, la carte suit.
            VStack(alignment: .leading, spacing: espaceNote.m) {
                Text("\(chapter.title):\(verse)")
                    .font(ONTUI.enteteDeListe)
                    .foregroundStyle(theme.ink.opacity(0.55))
                TextEditor(text: $text)
                    .scrollContentBackground(.hidden)
                    .font(ONTUI.body)
                    .foregroundStyle(theme.ink)
                    .padding(espaceNote.s)
                    .frame(minHeight: 160, maxHeight: 320)
                    .background(theme.surface, in: .rect(cornerRadius: ONTRadius.block))
                HStack(spacing: espaceNote.s) {
                    Spacer(minLength: 0)
                    Button("Annuler") { fermerLaNote() }
                        .keyboardShortcut(.cancelAction)
                    Button("Enregistrer") {
                        saveNote()
                        fermerLaNote()
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(espaceNote.page)
            .ontScreen()
            .onAppear {
                text = model.highlight(chapterId: chapter.id, verse: verse)?.note ?? ""
            }
        #else
            NavigationStack {
                Form {
                    Section(header: Text("\(chapter.title):\(verse)").font(ONTUI.enteteDeListe)) {
                        // `TextEditor` porte son propre fond, et il ne vient pas
                        // de la ligne : il reste gris système au milieu d'une nuit
                        // aubergine, même quand la section qui l'entoure est
                        // habillée. On le cache pour laisser voir la surface du
                        // thème derrière, et l'encre suit le thème comme le reste.
                        TextEditor(text: $text)
                            .scrollContentBackground(.hidden)
                            .foregroundStyle(theme.ink)
                            .frame(minHeight: 140)
                    }
                    .ontRow()
                }
                .ontFormulaire()
                .navigationTitle("Note")
                .ontTitreCompact()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Annuler") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Enregistrer") {
                            saveNote()
                            dismiss()
                        }
                    }
                }
                .onAppear {
                    text = model.highlight(chapterId: chapter.id, verse: verse)?.note ?? ""
                }
                // Une feuille reste un écran, et suit donc le thème comme les
                // autres. Sans ces deux lignes, écrire une note faisait surgir un
                // formulaire gris système au milieu de la nuit aubergine.
                .ontRow()
                .ontScreen()
            }
        #endif
    }

    private func saveNote() {
        guard let change = model.setNote(text, verse: verse, in: chapter) else { return }
        messages?.show(.note(change) { [model] in model.undo(change) })
    }

    #if os(macOS)
        /// La marge de la carte — le jeton, pas un nombre local.
        private var espaceNote: ONTSpacing { ONTSpacing() }

        /// Comment la présentation veut être refermée — la carte du Mac le dit
        /// par `ontFermer` ; `dismiss` resterait muet dans une surimpression.
        @Environment(\.ontFermer) private var fermer

        private func fermerLaNote() {
            if let fermer { fermer() } else { dismiss() }
        }
    #endif
}


// MARK: - Réglages

/// Les réglages de lecture — les trois niveaux, la taille, la fonte, le thème.
public struct ReadingSettingsSheet: View {
    @Environment(ReadingModel.self) private var model

    /// Le chapitre ouvert, quand la feuille est appelée depuis la lecture.
    ///
    /// Facultatif : depuis l'onglet « Vous », il n'y a pas de chapitre
    /// courant, et l'aperçu retombe alors sur la dernière lecture.
    private let chapter: Chapter?

    /// Le thème se choisit ici quand on lit (« AA »). Depuis le Compte, il a sa
    /// propre section, « Interface » : le montrer aussi un écran plus loin
    /// donnerait deux portes au même réglage (#1099).
    private let showsTheme: Bool

    public init(chapter: Chapter? = nil, showsTheme: Bool = true) {
        self.chapter = chapter
        self.showsTheme = showsTheme
    }

    @State private var confirmeReset = false

    /// Le chapitre à montrer dans l'aperçu.
    private var previewed: Chapter? {
        if let chapter { return chapter }
        guard let position = model.position else { return nil }
        return model.chapter(book: position.bookId, id: position.chapterId)
    }

    /// Le contenu seul — **sans** pile de navigation.
    ///
    /// Elle en créait une, et c'était juste tant qu'un seul appelant existait.
    /// Depuis « Vous », la feuille est poussée par un `NavigationLink` : elle
    /// se retrouvait à empiler sa propre pile dans celle de l'onglet, ce qui
    /// donnait deux barres de navigation, un titre en double et un « OK » qui
    /// ne dépilait pas ce que le lecteur croyait.
    ///
    /// Une vue de destination ne décide pas de sa présentation. C'est
    /// l'appelant qui sait s'il pousse ou s'il présente, donc c'est à lui de
    /// fournir la pile et le bouton qui la referme.
    public var body: some View {
        // L'aperçu est **hors** du formulaire, donc épinglé : dedans, il
        // défilait avec les réglages et disparaissait au moment précis où
        // on tournait le bouton qui le fait changer. Un aperçu qu'il faut
        // remonter voir n'est pas un aperçu.
        VStack(spacing: 0) {
            if let previewed {
                SettingsPreview(chapter: previewed)
                Divider()
            }
            controls
        }
        .navigationTitle("Lecture")
        .ontTitreCompact()
    }

    /// Les réglages, qui défilent sous l'aperçu.
    @ViewBuilder
    private var controls: some View {
        @Bindable var model = model

        Form {
                Section {
                    Toggle("Versets à la suite", isOn: $model.preferences.continuous)
                    Toggle("Couper les mots", isOn: $model.preferences.hyphenation)
                } header: {
                    Text("Disposition")
                        .font(ONTUI.enteteDeListe)
                } footer: {
                    Text(
                        """
                            À la suite, les versets coulent en prose et leurs numéros \
                            passent en exposant — c'est la lecture suivie. En blocs, \
                            chaque verset se tient seul : c'est le mode d'étude.\
                            \n\nCouper les mots resserre la justification et \
                            supprime les lézardes blanches d'une colonne étroite. \
                            Éteint par défaut : la césure hache les mots, et qui \
                            grossit le texte pour le voir se retrouve avec plus de \
                            coupures, pas moins.\n\nAllumée, elle coupe **en \
                            français** — les motifs de coupure sont propres à \
                            chaque langue, et sans le déclarer un téléphone réglé \
                            en anglais couperait « pro-blème » au lieu de \
                            « pro-blè-me ».
                            """
                    )
                        .font(ONTUI.piedDeListe)
                }
                .ontRow()

                Section {
                    Toggle("Gloses", isOn: $model.preferences.showGloss)
                    Toggle("Translittération et hébreu", isOn: $model.preferences.showLevel3)
                } header: {
                    Text("Niveaux du texte")
                        .font(ONTUI.enteteDeListe)
                } footer: {
                    Text(
                        """
                            Le corps de la traduction reste toujours visible. \
                            Les gloses explicitent l'implicite hébreu ; \
                            le niveau 3 donne le mot original.
                            """
                    )
                        .font(ONTUI.piedDeListe)
                }
                .ontRow()

                Section {
                    LabeledContent("Taille") {
                        Slider(value: $model.preferences.textSize, in: 11...28, step: 1)
                    }
                    LabeledContent("Interligne") {
                        Slider(value: $model.preferences.lineSpacing, in: 0.2...1.0, step: 0.1)
                    }
                } header: {
                    Text("Corps")
                        .font(ONTUI.enteteDeListe)
                } footer: {
                    Text(
                        """
                            Cette taille s'ajoute au réglage système : agrandir le texte dans \
                            Réglages › Affichage agrandit aussi celui-ci.
                            """
                    )
                        .font(ONTUI.piedDeListe)
                }
                .ontRow()

                Section {
                    ForEach(ReadingFont.allCases, id: \.self) { font in
                        FontRow(font: font, selection: $model.preferences.bodyFont)
                    }
                } header: {
                    Text("Fonte")
                        .font(ONTUI.enteteDeListe)
                } footer: {
                    Text(
                        """
                            Chaque nom est composé dans sa propre fonte : \
                            ce que vous voyez est ce que vous lirez.
                            """
                    )
                        .font(ONTUI.piedDeListe)
                }
                .ontRow()

                // Deux réglages pour l'hébreu, et pas un (Gloire, 23/12/26) :
                // voir `HebrewFont`.
                Section {
                    ForEach(HebrewFont.forCorpus, id: \.self) { font in
                        HebrewFontRow(font: font, selection: $model.preferences.corpusHebrewFont)
                    }
                } header: {
                    Text("Hébreu du texte")
                        .font(ONTUI.enteteDeListe)
                } footer: {
                    Text(
                        """
                            Seules ces deux fontes posent la voyelle et l'accent \
                            de cantillation côte à côte sous une même lettre.
                            """
                    )
                        .font(ONTUI.piedDeListe)
                }
                .ontRow()

                Section {
                    ForEach(HebrewFont.forInterface, id: \.self) { font in
                        HebrewFontRow(font: font, selection: $model.preferences.interfaceHebrewFont)
                    }
                } header: {
                    Text("Hébreu de l'interface")
                        .font(ONTUI.enteteDeListe)
                } footer: {
                    Text("Le lexique, les fiches, les introductions et les titres.")
                        .font(ONTUI.piedDeListe)
                }
                .ontRow()

                if showsTheme {
                    Section {
                        ThemeRow(selection: $model.preferences.theme)
                    } header: {
                        Text("Thème")
                            .font(ONTUI.enteteDeListe)
                    } footer: {
                        Text("Mystique est la peau du site ontbible.com — nuit aubergine et or.")
                            .font(ONTUI.piedDeListe)
                    }
                    .ontRow()
                }

                SectionsHaptiques(haptiques: $model.preferences.haptiques)

                Section {
                    Button("Réinitialiser les réglages", role: .destructive) {
                        confirmeReset = true
                    }
                    // Éteint quand il n'y a rien à annuler : un bouton actif
                    // qui ne ferait rien laisse croire qu'on avait changé
                    // quelque chose.
                    .disabled(model.preferences.isDisplayDefault)
                } footer: {
                    Text(
                        """
                            Ramène disposition, niveaux, corps, fonte et thème à leur \
                            état de départ. Le rappel du verset du jour n'est pas touché.
                            """
                    )
                        .font(ONTUI.piedDeListe)
                }
                .ontRow()
        }
        .ontFormulaire()
        // Une confirmation, parce que le geste est court et la perte réelle :
        // qui a réglé sa taille de texte pour y voir ne veut pas la retrouver
        .ontRow()
        .ontScreen()
        // au départ pour avoir effleuré une ligne rouge.
        .confirmationDialog(
            "Revenir aux réglages de départ ?",
            isPresented: $confirmeReset,
            titleVisibility: .visible
        ) {
            Button("Réinitialiser", role: .destructive) {
                model.preferences = model.preferences.resettingDisplay()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Votre taille de texte, votre fonte et votre thème reviennent au départ.")
                .font(ONTUI.ligneDeListe)
        }
    }
}

/// **Les cinq sensations, et le droit de les éteindre.**
///
/// Une vue à part, et pas seulement pour la lisibilité : le corps des réglages
/// avait atteint la taille où le compilateur renonce à le vérifier en un temps
/// raisonnable. Un écran de réglages grossit par ajouts successifs, et c'est
/// le genre de limite qu'on découvre en la franchissant.
private struct SectionsHaptiques: View {
    @Environment(\.ontTheme) private var theme
    @Binding var haptiques: Set<RetourHaptique>

    /// **Le commutateur d'ensemble reflète les cinq, il ne fait pas que les
    /// commander.**
    ///
    /// Un interrupteur « tout » qui garderait son propre état mentirait dès
    /// qu'on éteint la dernière sensation à la main : il resterait allumé sur
    /// un silence complet. Celui-ci n'a pas d'état — il **lit** l'ensemble, et
    /// l'écrire le remplit ou le vide.
    private var toutes: Binding<Bool> {
        Binding(
            get: { !haptiques.isEmpty },
            set: { haptiques = $0 ? Set(RetourHaptique.allCases) : [] }
        )
    }

    private func une(_ sensation: RetourHaptique) -> Binding<Bool> {
        Binding(
            get: { haptiques.contains(sensation) },
            set: { allumee in
                if allumee { haptiques.insert(sensation) } else { haptiques.remove(sensation) }
            }
        )
    }

    var body: some View {
        Section {
            Toggle("Retour haptique", isOn: toutes)
                .font(ONTUI.ligneDeListe)
        } header: {
            Text("Retour haptique").font(ONTUI.enteteDeListe)
        } footer: {
            Text("""
                Les vibrations qui répondent à vos gestes sur le texte. \
                Chacune se coupe séparément ci-dessous.
                """)
                .font(ONTUI.piedDeListe)
        }
        .ontRow()

        Section {
            ForEach(RetourHaptique.allCases, id: \.self) { sensation in
                Toggle(isOn: une(sensation)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sensation.titre).font(ONTUI.ligneDeListe)
                        Text(sensation.explication)
                            .font(ONTUI.piedDeListe)
                            .foregroundStyle(theme.ink.opacity(0.6))
                    }
                }
            }
        } footer: {
            Text("""
                « Le doigt se pose » répond à chaque contact sur le texte, \
                défilement compris — c'est le prix d'une réponse immédiate.
                """)
                .font(ONTUI.piedDeListe)
        }
        .ontRow()
    }
}

/// L'aperçu vivant, en haut des réglages.
///
/// Il montre les premiers versets du chapitre ouvert, composés avec les
/// réglages **en cours de modification** : bouger la taille, changer de fonte
/// ou éteindre les gloses se voit ici, sur le texte réel, sans refermer la
/// feuille. Un échantillon inventé ne dirait rien — c'est la cohabitation des
/// trois niveaux qui décide si un réglage tient.
private struct SettingsPreview: View {
    @Environment(ReadingModel.self) private var model
    var spacing = ONTSpacing()

    let chapter: Chapter

    /// Les deux premiers versets, et rien de plus.
    ///
    /// Deux suffisent à faire apparaître les trois niveaux, et l'aperçu doit
    /// tenir dans une feuille à mi-hauteur sans avaler les réglages.
    private var verses: [Verse] {
        chapter.blocks
            .compactMap { block in
                if case .verses(let group) = block { return group }
                return nil
            }
            .flatMap(\.self)
            .prefix(2)
            .map(\.self)
    }

    var body: some View {
        // L'aperçu n'a plus à reposer le thème pour lui seul : la feuille
        // entière le fait désormais, et il en hérite comme le reste.
        PreviewBody(verses: verses, title: chapter.title)
    }

    private struct PreviewBody: View {
        @Environment(\.ontTheme) private var theme
        var spacing = ONTSpacing()

        let verses: [Verse]
        let title: String

        var body: some View {
            VStack(alignment: .leading, spacing: spacing.xs) {
                Text("Aperçu — \(title)")
                    .font(ONTUI.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .foregroundStyle(theme.ink.opacity(0.5))
                    .padding(.horizontal, spacing.xs)

                // L'aperçu défile en lui-même : borné en hauteur pour laisser
                // la place aux réglages, mais rien n'y devient inatteignable.
                // Sans ça, `.clipped()` coupait la fin du second verset — et
                // c'est souvent la fin d'une glose qui départage deux fontes.
                ScrollView {
                    // L'aperçu emprunte les **deux** chemins de rendu de la
                    // liseuse, et non le seul mode blocs comme il le faisait :
                    // « Versets à la suite » est le réglage qui change le plus
                    // la page, et c'était le seul que l'aperçu taisait. On
                    // basculait à l'aveugle, on refermait pour voir.
                    Group {
                        if theme.preferences.continuous {
                            // Rien de surligné : un aperçu montre la mise en
                            // page, pas l'état d'une lecture en cours.
                            ONTTextRenderer.flowingText(
                                verses: verses,
                                theme: theme,
                                highlight: { _ in nil }
                            )
                            .lineSpacing(theme.lineSpacing)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            // `theme.verseSpacing` et non un écart fixe : c'est
                            // ce que la liseuse emploie entre deux versets, et
                            // il dépend du curseur d'interligne. Avec un écart
                            // fixe, bouger ce curseur ne changeait ici que
                            // l'intérieur des versets, jamais ce qui les
                            // sépare — l'aperçu montrait la moitié du réglage.
                            VStack(alignment: .leading, spacing: theme.verseSpacing) {
                                ForEach(verses, id: \.n) { verse in
                                    Text(ONTTextRenderer.compose(verse: verse, theme: theme))
                                        .lineSpacing(theme.lineSpacing)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                    .padding(spacing.m)
                }
                // La prose continue pose un lien sur chaque verset, pour que la
                // liseuse sache lequel on touche. Ici il n'y a rien à
                // désigner : sans cette garde, effleurer l'aperçu naviguerait.
                .environment(\.openURL, OpenURLAction { _ in .handled })
                .frame(maxWidth: .infinity, maxHeight: 250, alignment: .leading)
                .background(theme.background)
                .clipShape(RoundedRectangle(cornerRadius: ONTRadius.card))
                .overlay {
                    RoundedRectangle(cornerRadius: ONTRadius.card)
                        .strokeBorder(theme.separator)
                }
                .accessibilityLabel("Aperçu de \(title) avec les réglages en cours")
            }
            .padding(.horizontal, spacing.m)
            .padding(.top, spacing.s)
            .padding(.bottom, spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface)
        }
    }
}

/// Une fonte proposée au lecteur, composée dans elle-même.
///
/// Un `Picker` ordinaire afficherait sept noms dans la fonte du système —
/// c'est-à-dire sept mots qui ne disent rien de ce qu'ils désignent. Ici le
/// nom est son propre échantillon.
/// La rangée du thème, peinte à la main.
///
/// ## Pourquoi elle ne se contente pas d'un `Picker`
///
/// Un `Picker` en menu tire ses couleurs de la **teinte**, et la teinte d'une
/// feuille est capturée au moment où on la présente. Or c'est ici qu'on change
/// de thème : la feuille est déjà ouverte, donc la teinte reste celle d'avant.
/// La valeur s'écrivait en bordeaux sur l'aubergine — 1,2:1 — et il fallait
/// refermer la feuille pour qu'elle redevienne or.
///
/// Reposer le thème n'y change rien : vérifié, y compris au plus près du
/// contenu. On ne compte donc plus sur la teinte, on peint. `FontRow` fait
/// pareil depuis toujours, et c'est pourquoi les fontes, elles, étaient justes.
///
/// ## Ce qu'on garde du `Picker`
///
/// Le menu, et lui seul. À quatre thèmes, un segmenté tronque « Parchemin » et
/// « Mystique » — d'autant plus vite que le lecteur a monté sa taille de texte,
/// c'est-à-dire exactement quand il a besoin de lire les libellés.
public struct ThemeRow: View {
    @Environment(\.ontTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding private var selection: ReadingTheme
    private let systemImage: String?

    /// `systemImage` accompagne le libellé là où les rangées voisines en
    /// portent une — la section « Interface » du Compte.
    public init(selection: Binding<ReadingTheme>, systemImage: String? = nil) {
        _selection = selection
        self.systemImage = systemImage
    }

    public var body: some View {
        Menu {
            // Des boutons, et non un `Picker` niché dans le menu.
            //
            // Imbriquer les deux fait cohabiter deux mécanismes de choix : le
            // menu marque alors sa **première** ligne d'un liseré gris, quelle
            // que soit la valeur retenue. On voyait « Parchemin » surligné
            // pendant que la coche était sur « Clair » — l'œil lit un choix,
            // la coche en dit un autre.
            //
            // La coche est posée à la main, sur celui qui la mérite.
            ForEach(ReadingTheme.allCases, id: \.self) { choix in
                Button {
                    selection = choix
                } label: {
                    if choix == selection {
                        Label(choix.label, systemImage: "checkmark")
                    } else {
                        Text(choix.label).font(ONTUI.body)
                    }
                }
            }
        } label: {
            // En gros texte, la valeur passe dessous : côte à côte, « Thème »
            // se coupait après sa première lettre.
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                title
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    Text(selection.label).font(ONTUI.body)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(ONTUI.footnote.weight(.semibold))
                }
                .foregroundStyle(ONTColors.brandInk(theme.mode))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.ontLigne)
    }

    @ViewBuilder
    private var title: some View {
        if let systemImage {
            Label("Thème", systemImage: systemImage)
        } else {
            Text("Thème")
                .foregroundStyle(theme.ink)
                .font(ONTUI.ligneDeListe)
        }
    }
}

/// Une fonte hébraïque, montrée sur un mot vocalisé : c'est le niqqud qu'on
/// choisit autant que la lettre.
private struct HebrewFontRow: View {
    @Environment(\.ontTheme) private var theme
    let font: HebrewFont
    @Binding var selection: HebrewFont

    private var chosen: Bool { selection == font }

    var body: some View {
        Button {
            selection = font
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(font.label)
                        .font(ONTUI.body)
                        .foregroundStyle(theme.ink)
                    Text(font.note)
                        .font(ONTUI.footnote)
                        .foregroundStyle(theme.ink.opacity(0.6))
                }
                Spacer(minLength: 8)
                Text(verbatim: "בְּרֵאשִׁית")
                    .font(ONTFonts.hebrew(font, size: ONTUI.points(24)))
                    .foregroundStyle(theme.ink)
                    .accessibilityHidden(true)
                Image(systemName: "checkmark")
                    .font(ONTUI.body.weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .opacity(chosen ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.ontLigne)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}

private struct FontRow: View {
    @Environment(\.ontTheme) private var theme
    let font: ReadingFont
    @Binding var selection: ReadingFont

    private var chosen: Bool { selection == font }

    var body: some View {
        Button {
            selection = font
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(font.label)
                        .font(.custom(ONTFonts.family(font), size: ONTUI.points(19)))
                        .foregroundStyle(theme.ink)
                    Text(font.note)
                        .font(ONTUI.footnote)
                        .foregroundStyle(theme.ink.opacity(0.6))
                }
                Spacer(minLength: 8)
                if chosen {
                    Image(systemName: "checkmark")
                        .font(ONTUI.body.weight(.semibold))
                        .foregroundStyle(theme.accent)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.ontLigne)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}
