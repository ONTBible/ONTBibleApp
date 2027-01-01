import ONTDesignSystem
import ONTKit
import SwiftUI

/// L'onglet **Chuqqot** — חֻקּוֹת, ce qui est *gravé* et qui demeure.
///
/// ## Le nom, et pourquoi ce n'est pas « Khuqqim »
///
/// Les deux pluriels existent et ne disent pas la même chose. חֹק → חֻקִּים,
/// masculin, tire vers la **prescription** — ce qu'on ordonne de faire. חֻקָּה
/// → חֻקּוֹת, féminin, tire vers la **disposition permanente** — ce qui est
/// établi et tient.
///
/// Ce que cet onglet porte n'oblige personne à agir : ce sont des régularités
/// reconnues, énoncées comme des **nécessités** — « on ne peut pas inventer un
/// engin si l'on est soi-même dans l'engin ». La racine ח-ק-ק dit *graver,
/// inciser, tailler dans* : un chuq tient parce qu'il ne peut pas ne pas tenir.
///
/// Et la formule qui tranche : **חֻקַּת עוֹלָם**, *chuqqat ʿolam*, « statut
/// perpétuel ». Tout le vocabulaire du corpus repose sur `ʿolam` — la durée
/// indéterminée, le mode d'être dans le temps. C'est de cette famille-là.
///
/// ## Et l'initiale : `ch`, jamais `kh`
///
/// Le §2.9 du vault fixe que **ח** (*het*) se rend `ch`, et que `kh` est
/// réservé à **כ** (*khaf*). חֻקָּה commence par un het. Le `kh` de la première
/// écriture venait de l'habitude française — la même divergence que
/// `Khanokh → Chanokh`, corrigée le 29 août.
///
/// Le mot qui le démontre est *chokhmah* : un het au début, un khaf au milieu.
/// Tout écrire en `kh` donnerait `khokhmah`, **deux `kh` pour deux lettres
/// différentes** — et rien ne dirait que l'information a été effacée.
///
/// **Ne « corriger » ni en masculin, ni en `kh`.** Les deux écarts sont
/// délibérés : le féminin arbitré le 7 septembre 2026, l'initiale le 8.
///
/// ## Ce que l'onglet est devenu, le 11 septembre 2026
///
/// Il a été un squelette — la place dans la barre, la pile de navigation, le
/// grand titre, et un état vide qui disait « Ils ne sont pas encore écrits ».
/// C'était vrai le jour où il a été écrit ; ça ne l'était plus depuis que sept
/// chuqqot vivent dans le vault et que le pipeline émet `chuqqot.json`.
///
/// **Le défaut n'était pas l'écran vide, c'était l'écran qui mentait.** Un état
/// vide est un état légitime ; un état vide qui se trompe de raison envoie le
/// lecteur chercher ailleurs ce qui l'attend ici. Le contrôle des émissions l'a
/// nommé le jour même, et c'est sa première trouvaille.
///
/// ## Une pile, et non une feuille
///
/// Une chuqqah est un texte **long, dense, qui se lit d'un bout à l'autre** —
/// pas une fiche qu'on consulte. C'est ce qui décide de sa présentation : on la
/// pousse dans la pile de navigation, plein écran, avec un retour nommé.
///
/// Une feuille aurait été le geste d'imitation — c'est ce que fait le Lexique.
/// Elle aurait été un contresens : une feuille s'ouvre par-dessus ce qu'on
/// faisait et se referme d'un glissement du pouce, ce qui est exactement ce
/// qu'on veut d'une définition et exactement ce qu'on ne veut pas d'une lecture
/// de dix minutes. En prime, l'onglet ne présente aucune feuille — donc rien à
/// habiller, et rien que `eprouver-les-feuilles.sh` ait à dire.
public struct ChuqqotTab: View {
    @Environment(\.ontTabFilter) private var tabFilter
    @Environment(ChuqqotModel.self) private var model
    @Environment(Router.self) private var router

    public init() {}

    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    /// Ce que cet onglet a poussé.
    ///
    /// Il n'en avait pas : `NavigationStack` tenait le chemin pour lui. Le Mac
    /// exige qu'on le tienne — une pile logée dans un détail de
    /// `NavigationSplitView` n'anime rien. Voir `ONTPileAnimee`.
    @State private var chemin: [Chuqqah] = []
    /// **Où reprendre la ḥuqqah ouverte depuis Récents**, tant qu'elle est à
    /// l'écran. Le routeur oublie sa destination dès qu'une page l'a lue ; au
    /// premier affichage de l'onglet, une page rebâtie s'ouvrait alors au titre.
    @State private var resuming: Router.ChuqqahDestination?

    public var body: some View {
        let racine = Group {
            if model.chuqqot.isEmpty {
                EnAttenteDeValidation()
            } else {
                // Le champ de la barre d'onglets filtre par titre — voir
                // `ONTTabFilter`.
                let visibles = model.chuqqot.filter { ONTTabFilter.matches(tabFilter, $0.titre) }
                // Le numéro gravé est la place dans la série **entière** :
                // filtrer ne renumérote pas. `rang` est une clé de tri du
                // vault (429…), pas un numéro qu'on lit.
                let numeros = Dictionary(
                    uniqueKeysWithValues: model.chuqqot.enumerated().map { ($1.id, $0) })
                ListeDesChuqqot(chuqqot: visibles, numeros: numeros)
                    .overlay {
                        if visibles.isEmpty { ContentUnavailableView.search(text: tabFilter) }
                    }
            }
        }
        .ontScreen()
        // **Le grand titre des autres onglets**, et non le titre compact d'un
        // écran poussé (Gloire, 16/12/26 : « la tab Ḥuqqot n'a pas Ḥuqqot en
        // grand comme dans les autres tabs »). La racine d'un onglet s'annonce
        // en grand ; seule la page d'une ḥuqqah, plus bas, reste compacte.
        .ontTitreDEcran(String(localized: "Ḥuqqot"))
        .ontDrawerButton()
        .onChange(of: router.chuqqahDestination, initial: true) { _, destination in
            guard let destination else { return }
            guard let id = destination.id else {
                chemin = []
                return router.chuqqahOpened()
            }
            guard let chuqqah = model.chuqqah(id) else { return router.chuqqahOpened() }
            resuming = destination
            if chemin.last != chuqqah { chemin = [chuqqah] }
        }
        // Rouverte depuis la liste, elle commence par son titre.
        .onChange(of: chemin) { _, path in
            if path.isEmpty { resuming = nil }
        }

        #if os(macOS)
            return ONTPileAnimee(
                chemin: $chemin, titreRacine: String(localized: "Ḥuqqot"), titre: { TitreDeChuqqah.brut($0.titre) }
            ) {
                racine
            } destination: { chuqqah in
                PageDeChuqqah(chuqqah: chuqqah, resumingAt: resumedBlock(of: chuqqah))
            }
            .environment(
                \.ontPousser,
                ONTPoussee { valeur in
                    guard let chuqqah = valeur as? Chuqqah else { return }
                    ONTMouvement.avec(reduireLeMouvement, ONTMouvement.navigation) {
                        chemin.append(chuqqah)
                    }
                })
        #else
            // **La destination est déclarée ici, une fois.**
            //
            // La poser sur la rangée la redéclarerait à chaque ligne : SwiftUI
            // n'en retient qu'une par type et par pile, et le doublon se paie
            // en reconstructions sans rien changer à l'écran.
            return NavigationStack(path: $chemin) {
                racine
                    .navigationDestination(for: Chuqqah.self) { chuqqah in
                        PageDeChuqqah(chuqqah: chuqqah, resumingAt: resumedBlock(of: chuqqah))
                    }
            }
        #endif
    }

    private func resumedBlock(of chuqqah: Chuqqah) -> Int? {
        resuming.flatMap { $0.id == chuqqah.id ? $0.block : nil }
    }
}

/// **Les ḥuqqot en cartes qui s'empilent** (Gloire, 16/12/26, d'après une
/// vidéo d'app de lecture qu'il a montrée : « je veux vraiment la même anim »).
///
/// Chaque carte se colle sous la barre de titre ; la suivante monte et la
/// recouvre, et pendant qu'elle la recouvre, la carte collée recule — elle
/// rétrécit et s'assombrit un peu. Les trois nombres viennent de la vidéo,
/// mesurés image par image à 60 i/s :
///
/// | | mesuré | ici |
/// |---|---|---|
/// | échelle au palier | 339 / 365 pt de large | `0,929` |
/// | distance du recul | 171 pt pour une carte de 278 | `0,615 ×` sa hauteur |
/// | assombrissement | luminance 108,9 → 103,4 | `−2,2 %` |
///
/// Le recul est **linéaire** en fonction de ce que la suivante a recouvert,
/// et il suit le doigt : aucune animation lancée, rien qui continue après
/// qu'on a lâché. L'échelle part du centre, d'où le bord haut qui descend
/// d'une dizaine de points dans la vidéo.
///
/// **Toutes les cartes ont la même hauteur.** Collées au même endroit, une
/// carte plus haute que celle qui la couvre dépasserait par-dessous.
private struct ListeDesChuqqot: View {
    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement
    @Environment(ChuqqotModel.self) private var model
    private var spacing = ONTSpacing()

    let chuqqot: [Chuqqah]
    let numeros: [String: Int]

    init(chuqqot: [Chuqqah], numeros: [String: Int]) {
        self.chuqqot = chuqqot
        self.numeros = numeros
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: Pile.ecart) {
                Text("ce qui est gravé")
                    .font(ONTUI.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                ForEach(chuqqot) { chuqqah in
                    ONTLienDePile(chuqqah) {
                        CarteDeChuqqah(
                            chuqqah: chuqqah, numero: numeros[chuqqah.id] ?? 0,
                            isNew: model.isNew(chuqqah.id))
                    }
                    .buttonStyle(.ontPresse)
                    .modifier(Pile(collageA: spacing.s, actif: !reduireLeMouvement))
                }
            }
            .padding(.horizontal, spacing.l)
            .padding(.bottom, spacing.xl)
        }
    }
}

/// Le collage et le recul d'une carte de la pile. Voir `ListeDesChuqqot`.
private struct Pile: ViewModifier {
    static let ecart: CGFloat = 9
    static let echelleAuPalier: CGFloat = 0.929
    static let distanceDuRecul: CGFloat = 0.615
    static let assombrissement: Double = 0.022

    /// Où la carte se colle, dans le repère de la zone de défilement.
    ///
    /// **Ce repère commence déjà sous la barre de titre.** Y ajouter la
    /// hauteur de la barre (`contentInsets.top`) la comptait deux fois : au
    /// repos, la première carte se croyait passée au-dessus de son point de
    /// collage et descendait d'autant, déjà rétrécie (vu sur simulateur le
    /// 16/12/26).
    let collageA: CGFloat
    let actif: Bool

    func body(content: Content) -> some View {
        content.visualEffect { [collageA, actif] effet, geometrie in
            let haut = geometrie.frame(in: .scrollView(axis: .vertical)).minY
            // Ce que la carte a dépassé de son point de collage : c'est
            // exactement ce que la suivante a recouvert d'elle.
            let depasse = actif ? max(0, collageA - haut) : 0
            let recul = min(1, depasse / max(1, geometrie.size.height * Self.distanceDuRecul))
            return effet
                .scaleEffect(1 - (1 - Self.echelleAuPalier) * recul, anchor: .center)
                .brightness(-Self.assombrissement * recul)
                .offset(y: depasse)
        }
    }
}

/// Une carte de la pile : le numéro gravé en grand, le titre, et l'attaque du
/// texte.
private struct CarteDeChuqqah: View {
    @Environment(\.ontTheme) private var theme
    @ScaledMetric(relativeTo: .title2) private var hauteur: CGFloat = 236
    private var spacing = ONTSpacing()

    let chuqqah: Chuqqah
    /// La place dans la série ; 0 pour l'introduction, qui n'en porte pas.
    let numero: Int
    let isNew: Bool

    init(chuqqah: Chuqqah, numero: Int, isNew: Bool) {
        self.chuqqah = chuqqah
        self.numero = numero
        self.isNew = isNew
    }

    /// Le premier paragraphe **sous un intertitre**, pour donner le ton de la
    /// carte. Celui d'avant le premier intertitre est une note sur la
    /// ḥuqqah elle-même, à l'adresse de qui écrit, pas son propos.
    private var attaque: String? {
        var apresUnIntertitre = false
        for bloc in chuqqah.blocs {
            switch bloc {
            case .heading:
                apresUnIntertitre = true
            case .paragraph(let noeuds) where apresUnIntertitre:
                // Hors du corpus, gloses et hébreu restent : `plainText()` seul
                // omettait l'hébreu et laissait « mot () » (relevé par Android,
                // 17/12/26). Voir `ONTTheme.horsCorpus`.
                let texte = noeuds.plainText(gloss: true, level3: true)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !texte.isEmpty { return texte }
            default:
                continue
            }
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing.s) {
            HStack(spacing: spacing.s) {
                Text(verbatim: "Ḥuqqah")
                    .font(ONTUI.nom(.etiquette, hebreu: true).lowercaseSmallCaps())
                    .foregroundStyle(theme.accent)
                Spacer(minLength: 0)
                if isNew {
                    StatusPill(String(localized: "Nouvelle"))
                        .foregroundStyle(theme.ink)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            Text(TitreDeChuqqah.compose(chuqqah.titre, taille: 24))
                .foregroundStyle(theme.ink)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let attaque {
                Text(attaque)
                    .font(ONTUI.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(spacing.l)
        .frame(maxWidth: .infinity, minHeight: hauteur, maxHeight: hauteur, alignment: .topLeading)
        // Le numéro, gravé dans l'angle : « ce qui est gravé ».
        // L'introduction n'en porte pas : elle ouvre la série, elle n'en fait
        // pas partie.
        .background(alignment: .bottomTrailing) {
            Text(verbatim: numero > 0 ? "\(numero)" : "")
                .lineLimit(1)
                .fixedSize()
                .font(.custom(ONTFonts.names, size: 120, relativeTo: .largeTitle))
                .foregroundStyle(theme.accent.opacity(0.12))
                .padding(.trailing, spacing.l)
                .offset(y: 18)
                .accessibilityHidden(true)
        }
        .background(
            RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous)
                .fill(theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous)
                .strokeBorder(theme.separator)
        )
        .clipShape(.rect(cornerRadius: ONTRadius.card, style: .continuous))
        .contentShape(.rect(cornerRadius: ONTRadius.card, style: .continuous))
    }
}

/// Le titre d'une ḥuqqah, lu du vault en Markdown : les mots hébreux y sont
/// entre `**`, l'emphase entre `*` (« ce qui *est* dit »). Les
/// deux passent en Literata italique — le jeton de l'hébreu et l'italique
/// d'un livre sont la même coupe —, le reste en Literata droite. Seul `**`
/// était lu : l'emphase sortait avec ses astérisques (Gloire, 16/12/26).
@MainActor
enum TitreDeChuqqah {
    static func compose(_ titre: String, taille: CGFloat) -> AttributedString {
        var sortie = AttributedString()
        for (morceau, italique) in morceaux(titre) {
            var partie = AttributedString(morceau)
            partie.font = italique
                ? ONTUI.hebreu(.ecran(taille))
                : .custom(ONTFonts.names, size: ONTUI.points(taille), relativeTo: .title)
            sortie += partie
        }
        return sortie
    }

    /// Le titre sans ses marques, pour une barre de titre ou VoiceOver.
    static func brut(_ titre: String) -> String {
        morceaux(titre).map(\.0).joined()
    }

    /// Découpe aux astérisques : un morceau sur deux est en italique, que la
    /// marque soit simple ou double. Une marque orpheline reste du texte.
    nonisolated static func morceaux(_ titre: String) -> [(String, Bool)] {
        var sortie: [(String, Bool)] = []
        var courant = ""
        var italique = false
        var reste = Substring(titre)
        while let etoile = reste.firstIndex(of: "*") {
            courant += reste[..<etoile]
            var apres = reste[etoile...].dropFirst()
            if apres.first == "*" { apres = apres.dropFirst() }
            // Une marque qui ne se referme pas n'en est pas une.
            if !italique, !apres.contains("*") {
                courant += reste[etoile..<apres.startIndex]
                reste = apres
                continue
            }
            if !courant.isEmpty { sortie.append((courant, italique)) }
            courant = ""
            italique.toggle()
            reste = apres
        }
        courant += reste
        if !courant.isEmpty { sortie.append((courant, italique)) }
        return sortie
    }
}

/// La page d'une ḥuqqah à sa place, pour la photo de sa carte (#1274).
public struct PhotographedChuqqahPage: View {
    @Environment(ChuqqotModel.self) private var model
    private let id: String
    private let block: Int?
    private let arrival: CoveredArrival

    public init(id: String, block: Int?, arrival: CoveredArrival) {
        self.id = id
        self.block = block
        self.arrival = arrival
    }

    public var body: some View {
        if let chuqqah = model.chuqqah(id) {
            PageDeChuqqah(chuqqah: chuqqah, resumingAt: block, photographed: arrival)
        }
    }
}

/// **Une ḥuqqah se lit comme un livre** (Gloire, 16/12/26 : « un plein écran
/// comme quand on est dans les livres ONT, à la différence qu'il n'y a pas
/// de verset »). Même page que `ChapterView` — le parchemin, un en-tête
/// centré, le texte à la largeur de lecture — et non plus une liste de
/// cartes.
struct PageDeChuqqah: View {
    @Environment(\.ontTheme) private var theme
    private var spacing = ONTSpacing()

    let chuqqah: Chuqqah

    @Environment(ChuqqotModel.self) private var model
    @Environment(Router.self) private var router
    /// Le bloc en haut de la page. Donné dès la création : la page s'ouvre à
    /// sa place, sans défiler sous les yeux du lecteur.
    @State private var topBlock: Int?
    /// Le bloc qu'on rejoint ; `nil` une fois la page posée.
    @State private var arrival: Int?

    /// La page ne se montre pas : elle pose pour la photo de sa carte, et n'a
    /// rien à retenir.
    private let photographed: CoveredArrival?

    init(chuqqah: Chuqqah, resumingAt block: Int?, photographed: CoveredArrival? = nil) {
        self.chuqqah = chuqqah
        self.photographed = photographed
        _topBlock = State(initialValue: block)
        _arrival = State(initialValue: block)
    }

    /// Rejoint `arrival` en deux passes, comme `ChapterView` : pendant la
    /// poussée de la pile, la page n'a pas sa taille finale, et une position
    /// posée trop tôt est défaite quand la transition finit. `nil` entre les
    /// deux : redonner la même valeur ne déplacerait rien.
    ///
    /// Sous la carte de Récents qui grandit, rien n'est poussé : quelques
    /// images suffisent, et la page le dit (`CoveredArrival`).
    private func settleAtArrival() async {
        let cover = photographed ?? router.takeCoveredArrival()
        defer {
            if let cover {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(32))
                    cover.settled()
                }
            }
        }
        guard let block = arrival else { return }
        topBlock = block
        try? await Task.sleep(for: .milliseconds(cover == nil ? 350 : 60))
        guard !Task.isCancelled else { return }
        topBlock = nil
        try? await Task.sleep(for: .milliseconds(20))
        guard !Task.isCancelled else { return }
        topBlock = block
        if photographed == nil { model.reading(chuqqah.id, block: block) }
        arrival = nil
    }

    @ViewBuilder
    private var text: some View {
        VStack(spacing: spacing.s) {
            Text(verbatim: "Ḥuqqah")
                .font(theme.type.unitBookHebrew.font.lowercaseSmallCaps())
                .foregroundStyle(theme.type.unitBook.color)
            Text(TitreDeChuqqah.compose(chuqqah.titre, taille: 30))
                .foregroundStyle(theme.type.display.color)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, spacing.l)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(TitreDeChuqqah.brut(chuqqah.titre)))
        .accessibilityAddTraits(.isHeader)

        ForEach(Array(chuqqah.blocs.enumerated()), id: \.offset) { _, bloc in
            BlocDeFiche(block: bloc, titresPleins: true)
        }
    }

    var body: some View {
        ScrollView {
            ParchmentPage {
                LazyVStack(alignment: .leading, spacing: spacing.xl) { text }
                    .scrollTargetLayout()
            }
            .frame(maxWidth: ONTLayout.pageWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition(id: $topBlock, anchor: .top)
        .onAppear { if photographed == nil { model.reading(chuqqah.id, block: nil) } }
        .onDisappear { if photographed == nil { model.stoppedReading(chuqqah.id) } }
        .task(id: arrival) { await settleAtArrival() }
        .onChange(of: topBlock) { _, block in
            // En chemin, ce qui passe à l'écran n'est pas ce qu'on lit : le
            // retenir effacerait l'endroit qu'on rejoint.
            if arrival == nil, photographed == nil, let block { model.reading(chuqqah.id, block: block) }
        }
        .onChange(of: router.chuqqahDestination, initial: true) { _, destination in
            guard let destination, destination.id == chuqqah.id else { return }
            if let block = destination.block { arrival = block }
            router.chuqqahOpened()
        }
        .ontFullPageScreenshot {
            ParchmentPage {
                VStack(alignment: .leading, spacing: spacing.xl) { text }
            }
            .foregroundStyle(theme.ink)
            .background(theme.background.overlay(theme.screenVeil))
        }
        // Une ḥuqqah n'est pas le corpus : gloses et niveau 3 y restent
        // visibles. Voir `ONTTheme.horsCorpus`.
        .environment(\.ontTheme, theme.horsCorpus)
        .ontScreen()
        // Comme un chapitre : le titre est dans la page, pas dans la barre.
        .ontTitreDEcran("")
        .ontTitreCompact()
    }
}


/// L'état vide — et il doit dire la **vérité**.
///
/// ## Le texte d'avant était faux, pas seulement vide
///
/// Il disait « Cet onglet portera les chuqqot. Ils ne sont pas encore écrits. »
/// Sept l'étaient, dans `brouillons/chuqqot/` du vault, et le pipeline en
/// produisait déjà le fichier. Un lecteur qui les avait vues passer ailleurs
/// n'avait aucune raison de revenir ici.
///
/// C'est l'état le plus fréquent de cet écran pour l'instant, et c'est
/// justement pour ça qu'il doit être juste : un écran qu'on ne voit jamais peut
/// se permettre d'être approximatif, celui-ci non.
///
/// ## Pourquoi il ne compte pas les chuqqot en attente
///
/// « Sept sont écrites » se périmerait à la première validation, et personne ne
/// penserait à venir corriger un état vide — c'est l'écran qu'on regarde le
/// moins. Le compte exact, lui, vit là où il se recalcule tout seul :
/// `dist/report.md`, que le pipeline réécrit à chaque construction.
///
/// ## Et pourquoi il reste un état vide plutôt qu'un aperçu des brouillons
///
/// La tentation était réelle : les textes existent, on pourrait les montrer
/// marqués « brouillon », comme le fait un chapitre de traduction en cours.
///
/// La décision de l'auteur, le 9 septembre 2026, dit l'inverse, et sa raison
/// tient en une phrase : **un énoncé permanent « en attente de validation » se
/// contredit lui-même.** Un chapitre qui s'améliore sous les yeux du lecteur
/// reste honnête ; une chuqqah, non. La garde vit dans le pipeline — l'app n'a
/// donc rien à filtrer, et surtout rien à contourner en allant chercher les
/// brouillons par un autre chemin.
private struct EnAttenteDeValidation: View {
    @Environment(\.ontTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var spacing = ONTSpacing()

    // **Un écran vide arrive, lui aussi.**
    //
    // L'onglet paraissait sans mouvement alors que les cinq autres en avaient
    // un, et la cause n'était pas dans le mécanisme : ==aucune chuqqah n'est
    // publiée==, donc la liste — qui porte bien l'apparition sur chaque
    // rangée — n'est jamais montée. C'est cet écran-ci qu'on voit, et il
    // n'avait rien.
    //
    // Relevé par l'auteur le 22 septembre 2026, avec la bonne intuition :
    // « c'est peut-être parce qu'il n'y a pas grand-chose dessus ». Mesuré :
    // `chuqqot.json` porte **zéro** entrée.
    //
    // Les quatre éléments se suivent comme des rangées le feraient — l'onglet
    // ne dit pas « il n'y a rien » d'une autre voix que les autres.
    var body: some View {
        #if os(macOS)
            // **Dans une ScrollView, sur le Mac seulement.** Posée nue sous
            // `ONTPileAnimee`, avec `.frame(maxHeight: .infinity)`, la page vide
            // remontait une hauteur idéale démesurée jusqu'à la
            // `NavigationSplitView` : toute la fenêtre glissait hors champ,
            // barre latérale comprise, et l'onglet paraissait blanc (#1012,
            // mesuré le 24/12/26 dans une VM). Une ScrollView propose une
            // hauteur finie et range le contenu en haut.
            //
            // Pas sur iPhone : le champ de recherche de l'onglet s'y range sous
            // le titre tant qu'aucune vue ne défile, et une ScrollView le
            // replierait — mesuré sur un simulateur, il disparaissait.
            ScrollView { contenu }
        #else
            if dynamicTypeSize.isAccessibilitySize {
                // Plus haut que l'écran, le texte remontait sous le titre et
                // le champ, illisible (#1154). Il défile donc, quitte à
                // replier le champ de recherche.
                ScrollView { contenu }
            } else {
                contenu
                    // L'état vide se range **en haut** de la page. Centré
                    // verticalement, il se lirait comme une alerte au milieu d'un
                    // écran, alors qu'il décrit une situation parfaitement normale.
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        #endif
    }

    private var contenu: some View {
        VStack(alignment: .leading, spacing: spacing.s) {
            Image(systemName: "books.vertical.fill")
                .font(.system(size: ONTUI.points(28), weight: .light))
                .foregroundStyle(ONTColors.brandInk(theme.mode))
                .ontApparition(0)
            Text("Rien à lire pour l'instant")
                .font(ONTUI.headline)
                .foregroundStyle(theme.ink)
                .ontApparition(1)
            Text(
                """
                    Les ḥuqqot sont écrites et attendent leur validation. \
                    Elles paraîtront ici une à une, dès qu'elles seront arrêtées.
                    """
            )
            .font(ONTUI.body)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .ontApparition(2)
            Text(
                "Un énoncé permanent ne se publie pas « en attente » : il se contredirait lui-même."
            )
            .font(ONTUI.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, spacing.xs)
            .ontApparition(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, spacing.page)
        .padding(.top, spacing.xl)
        // Les trois textes se lisent d'un seul tenant à VoiceOver. Séparés, le
        // lecteur entend « Rien à lire pour l'instant » et balaie avant la
        // raison — c'est-à-dire avant la seule chose que cet écran a à dire.
        .accessibilityElement(children: .combine)
    }
}
