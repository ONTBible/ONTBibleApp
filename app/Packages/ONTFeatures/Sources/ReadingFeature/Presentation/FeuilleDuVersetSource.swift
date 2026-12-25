import ONTDesignSystem
import ONTKit
import SwiftUI

// MARK: - Ce que la feuille affiche

/// Un mot du texte source, tel que la feuille le rend.
///
/// **Un type de présentation, distinct du domaine**, et c'est délibéré : la
/// feuille a besoin d'un *index stable* pour se paginer, ce dont le domaine n'a
/// aucune raison de s'encombrer. L'adaptation se fait au point d'entrée, une
/// fois.
public struct MotAffiche: Identifiable, Hashable, Sendable {
    /// La **position** dans le verset. Pas le numéro de Strong : deux mots d'un
    /// même verset peuvent porter le même lemme, et la pagination les
    /// confondrait.
    public let id: Int
    /// La forme telle qu'elle s'écrit — voyelles et cantillation comprises.
    public let forme: String
    /// Le numéro de Strong, tel que le témoin l'écrit.
    public let strong: String?
    /// Le code morphologique du témoin — « HVqp3ms ».
    public let morphologie: String?
    /// **La translittération, quand le vault l'a écrite quelque part.**
    ///
    /// Récoltée, jamais inventée : il n'existe aucun translittérateur dans ce
    /// dépôt, et en écrire un produirait des formes que l'auteur — qui lit
    /// l'hébreu ancien — verrait fausses immédiatement. Le pipeline prend donc
    /// les couples que les niveaux 3 du corpus portent déjà,
    /// `(bereshit / בְּרֵאשִׁית)`, et refuse ceux dont une même forme en porte
    /// deux différentes.
    ///
    /// Absente pour les deux tiers des mots aujourd'hui. C'est l'état du
    /// vault, pas un défaut du pont.
    public let translitteration: String?
    /// La fiche ONT que ce mot ouvre, quand il en ouvre une.
    public let fiche: CibleDuNiveauTrois?

    public init(
        id: Int,
        forme: String,
        strong: String? = nil,
        morphologie: String? = nil,
        translitteration: String? = nil,
        fiche: CibleDuNiveauTrois? = nil
    ) {
        self.id = id
        self.forme = forme
        self.strong = strong
        self.morphologie = morphologie
        self.translitteration = translitteration
        self.fiche = fiche
    }
}

/// Un verset du texte source.
public struct VersetAffiche: Identifiable, Hashable, Sendable {
    /// La **position** dans l'unité, et jamais le numéro affiché.
    ///
    /// Le numéro n'est pas unique : quand une parashah couvre deux chapitres
    /// bibliques, la numérotation repart à ¹ au second, et *Bereshit* 7 porte
    /// ainsi deux versets « 1 ». C'est le piège que `sources.rs` documente pour
    /// l'apparat critique, et il vaut ici mot pour mot.
    public let id: Int
    /// Le numéro à afficher.
    public let numero: Int
    /// Le verset entier, joint — il garde la ponctuation que les mots perdent.
    public let texte: String
    public let mots: [MotAffiche]
    /// Le bloc du témoin que `texte` reproduit — un chapitre entier, « 12 » —
    /// quand le témoin n'a pas de verset à mettre en face.
    public let bloc: String?

    public init(id: Int, numero: Int, texte: String, mots: [MotAffiche], bloc: String? = nil) {
        self.id = id
        self.numero = numero
        self.texte = texte
        self.mots = mots
        self.bloc = bloc
    }

    /// Le témoin n'a rien en face de ce verset.
    public var isWithoutCounterpart: Bool {
        bloc == nil && texte.isEmpty && mots.isEmpty
    }

    /// **Ce qu'il faut dire au-dessus d'un texte plus large que le verset.**
    ///
    /// Un chapitre entier rendu sans cette ligne passerait pour le grec exact
    /// du verset. Elle nomme donc le bloc **et l'œuvre**, par le nom que le
    /// manifeste donne au témoin — jamais par un texte écrit ici.
    ///
    /// `nil` pour un verset ordinaire : il n'y a rien à annoncer.
    public func blockAnnouncement(witness: TemoinAffiche?) -> String? {
        guard let bloc else { return nil }
        guard let name = witness?.nom, !name.isEmpty else {
            return String(localized: "Chapitre \(bloc)")
        }
        return String(localized: "Chapitre \(bloc) · \(name)")
    }
}

/// Un témoin disponible pour cette unité.
public struct TemoinAffiche: Identifiable, Hashable, Sendable {
    public let id: String
    /// « Hébreu · WLC ».
    public let nom: String
    /// Le code de langue — `he`, `grc`, `gez`.
    public let langue: String

    public init(id: String, nom: String, langue: String) {
        self.id = id
        self.nom = nom
        self.langue = langue
    }
}

/// **Comment l'écriture d'un témoin se pose à l'écran.**
///
/// La feuille est née avec un seul témoin, l'hébreu, et imposait sa direction
/// et sa police à tout ce qu'elle montrait. Un témoin grec, latin ou guèze
/// s'y serait affiché à l'envers : mots inversés, alignement à droite.
///
/// La direction se **lit** dans `Langue.versLaGauche` — la liste des écritures
/// qui courent vers la gauche vit dans le domaine, et n'est pas recopiée ici.
public struct SourceScript: Hashable, Sendable {
    public let direction: LayoutDirection
    /// Vrai pour l'hébreu et l'araméen, que la police hébraïque du lecteur
    /// porte. Les autres écritures prennent la police de lecture, et le
    /// système supplée les signes qu'elle n'a pas.
    public let usesHebrewFace: Bool

    public init(languageCode: String) {
        direction = Langue(code: languageCode).versLaGauche ? .rightToLeft : .leftToRight
        usesHebrewFace = Self.hebrewFaceLanguages.contains(languageCode)
    }

    private static let hebrewFaceLanguages: Set<String> = ["he", "hbo", "arc"]

    /// L'écriture de la feuille d'origine, quand aucun témoin n'est connu.
    public static let hebrew = SourceScript(languageCode: "he")

    func font(_ theme: ONTTheme) -> Font {
        usesHebrewFace ? theme.type.hebrew.font : theme.type.corpus.font
    }

    /// Le bord où commence une ligne, dans un conteneur qui court vers la droite.
    var leadingEdge: Alignment { direction == .rightToLeft ? .trailing : .leading }
}

private struct SourceScriptKey: EnvironmentKey {
    static let defaultValue = SourceScript.hebrew
}

extension EnvironmentValues {
    fileprivate var sourceScript: SourceScript {
        get { self[SourceScriptKey.self] }
        set { self[SourceScriptKey.self] = newValue }
    }
}

extension TemoinAffiche {
    public var script: SourceScript { SourceScript(languageCode: langue) }
}

// MARK: - La feuille

/// **Le verset d'origine, mot à mot.**
///
/// ## Ce que l'auteur a demandé, et la forme qu'il a montrée
///
/// « Au long press tu ouvres une sheet : en haut le texte, en bas sa
/// signification, et chaque mot cliquable. Possible de switcher de verset en
/// swipant le verset à droite comme à gauche, et aussi de switcher de mot en
/// swipant les définitions. Et on garde notre DA. »
///
/// Deux axes de glissement, donc, et ils ne disent pas la même chose : le haut
/// change **de verset**, le bas change **de mot**. C'est ce qui permet de
/// parcourir un verset sans le quitter, puis de passer au suivant sans revenir
/// en arrière.
///
/// ## Ce qui est tranché ici, et pourquoi
///
/// **En haut, c'est l'hébreu — pas le français.** On ne possède aucun
/// alignement mot à mot entre la traduction ONT et sa source ; l'inventer
/// reviendrait à deviner, et le lecteur ne pourrait pas voir l'erreur. C'est
/// aussi la fonctionnalité demandée : *faire apparaître le verset d'origine*.
///
/// **Tout mot s'ouvre, même sans fiche.** Arbitré par l'auteur : 92 % des mots
/// n'ont pas encore de fiche ONT, et un mot inerte se lit comme une panne
/// tandis qu'un mot qui dit « je n'ai pas encore de fiche » enseigne l'état du
/// lexique. C'est le même arbitrage que pour les renvois bibliques, le même
/// jour.
public struct FeuilleDuVersetSource: View {
    @Environment(\.ontTheme) private var theme
    private let spacing = ONTSpacing()
    @Environment(\.openURL) private var openURL

    let titreDeLUnite: String
    let temoins: [TemoinAffiche]
    let versets: [VersetAffiche]
    /// Ce que le vault dit de la transmission du livre, mot pour mot.
    let transmission: String?

    @Environment(\.ontFicheDunMot) private var ficheDunMot

    @Binding var temoinChoisi: String
    @State private var position: Int
    @State private var mot: Int = 0
    /// **La carte agrandie est une surface posée par-dessus, pas le carrousel
    /// qui change de forme.**
    ///
    /// Le premier jet élargissait les cartes du carrousel et repliait le
    /// verset. Filmé à 60 images par seconde, le 23 décembre 2026, ça donnait
    /// trois mouvements au lieu d'un : la carte montait, *puis* s'élargissait,
    /// le carrousel recalait son défilement en route, et le verset revenait
    /// par-dessus le titre. Gloire voulait la fluidité de Récents, où une
    /// surface naît sur la carte et grandit d'un seul ressort — c'est ce
    /// patron-ci.
    ///
    /// Deux états, parce qu'il faut deux temps : `agrandie` pose la surface
    /// **sur** la carte, `couvre` la fait grandir. Sans le premier temps, elle
    /// naîtrait déjà grande.
    @State private var agrandie = false
    @State private var couvre = false
    @State private var cadres = CadresDesCartes()
    /// De combien on tire le carrousel au-delà de ses bords : négatif avant la
    /// première carte, positif après la dernière, zéro entre les deux.
    @State private var depassement: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var tailleDuTexte

    public init(
        titreDeLUnite: String,
        temoins: [TemoinAffiche],
        versets: [VersetAffiche],
        transmission: String? = nil,
        temoinChoisi: Binding<String>,
        positionInitiale: Int
    ) {
        self.titreDeLUnite = titreDeLUnite
        self.temoins = temoins
        self.versets = versets
        self.transmission = transmission
        self._temoinChoisi = temoinChoisi
        self._position = State(initialValue: positionInitiale)
    }

    private var verset: VersetAffiche? {
        versets.indices.contains(position) ? versets[position] : nil
    }

    private var temoinAffiche: TemoinAffiche? {
        temoins.first { $0.id == temoinChoisi } ?? temoins.first
    }

    private var script: SourceScript { temoinAffiche?.script ?? .hebrew }

    public var body: some View {
        VStack(spacing: 0) {
            entete
            Divider().overlay(theme.separator)
            if let verset {
                // Le verset et le carrousel ne bougent jamais : ils s'effacent
                // sous la surface qui grandit. Rien ne change de place, donc
                // rien ne peut passer par-dessus le titre.
                VStack(spacing: 0) {
                    corpsDuVerset(verset)
                    Divider().overlay(theme.separator)
                    cartesDesMots(verset)
                }
                .opacity(couvre ? 0 : 1)
                .allowsHitTesting(!agrandie)
                .overlay { surfaceAgrandie(verset) }
                .coordinateSpace(.named(Self.espace))
            } else {
                indisponible
            }
        }
        .background(theme.background)
        .environment(\.sourceScript, script)
    }

    // MARK: - L'en-tête

    private var entete: some View {
        VStack(alignment: .leading, spacing: spacing.xs) {
            // Le titre de l'unité est son nom ONT : Literata italique.
            Text(titreDeLUnite)
                .font(ONTUI.hebreu(.titre))
                .foregroundStyle(theme.ink)
            // **Le sélecteur ne paraît qu'à partir de deux témoins.** Un
            // segment unique n'offre aucun choix : il occupe la hauteur d'une
            // décision pour n'en présenter aucune.
            if temoins.count > 1 {
                ONTSegments(
                    selection: $temoinChoisi,
                    segments: temoins.map { ($0.id, $0.nom) }
                )
            } else if let seul = temoins.first {
                Text(seul.nom)
                    .font(ONTUI.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, spacing.page)
        .padding(.vertical, spacing.m)
    }

    // MARK: - Le verset

    /// Le verset en bloc, de droite à gauche, chaque mot touchable.
    ///
    /// **Le glissement horizontal change de verset**, et il est posé sur la
    /// zone entière plutôt que sur le texte : viser les lettres pour feuilleter
    /// serait un jeu d'adresse, exactement ce que la lecture évite déjà pour la
    /// désignation d'un verset.
    private func corpsDuVerset(_ v: VersetAffiche) -> some View {
        VStack(alignment: .leading, spacing: spacing.s) {
            // **La phrase du vault reste au-dessus du texte qu'elle nuance.**
            // Un témoin tardif montré seul passerait pour la source.
            if let transmission {
                Text(verbatim: transmission)
                    .font(ONTUI.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, spacing.s)
            }
            Text("verset \(v.numero)")
                .font(ONTUI.caption)
                .foregroundStyle(.secondary)
            if let annonce = v.blockAnnouncement(witness: temoinAffiche) {
                Text(verbatim: annonce)
                    .font(ONTUI.footnote.weight(.semibold))
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // **Le verset prend la hauteur qu'il lui faut, et pas davantage.**
            //
            // Une zone défilante sans borne réclame toute la place disponible :
            // à l'écran, un verset de sept mots laissait un trou vertical de
            // trois cents points entre lui et sa pagination. Le défilement ne
            // sert qu'aux versets longs — il ne doit pas se payer sur les
            // courts.
            // **Le verset prend ce qu'il lui faut, et la fiche prend le
            // reste.**
            //
            // Le premier jet lui donnait 260 points fixes, et le contenu s'y
            // centrait : un verset de sept mots laissait deux bandes vides
            // au-dessus et au-dessous pendant que la carte de définition, en
            // bas, était à l'étroit. L'auteur, capture à l'appui : « le verset
            // a pas besoin d'autant de place, donne plus de place à la fiche…
            // et dans le pire des cas on scroll ».
            //
            // `maxHeight` sans `fixedSize` : la zone ne réclame plus rien, elle
            // se contente de ce que son contenu occupe, et le plafond ne sert
            // qu'aux versets longs — qui défilent alors, ce qui est le bon prix.
            ScrollView(.vertical) {
                motsEnFlot(v)
                    .frame(maxWidth: .infinity, alignment: script.leadingEdge)
                    // **De l'air autour du verset, et pas une hauteur fixe.**
                    //
                    // La correction précédente avait supprimé les 260 points
                    // fixes — et avec eux, tout l'espace : le dernier mot
                    // venait toucher « Verset précédent ». L'auteur : « mets
                    // juste un petit peu plus d'espace, là tu l'as totalement
                    // supprimé. »
                    //
                    // Une marge appartient au contenu ; une hauteur appartient
                    // au conteneur. La première suit le verset qu'il soit long
                    // ou court, la seconde imposait la même bande à tous.
                    .padding(.vertical, spacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 240, alignment: .top)

            pagination
        }
        .padding(.horizontal, spacing.page)
        .padding(.bottom, spacing.m)
        .frame(maxWidth: .infinity, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(.rect)
        .gesture(glissementDesVersets)
    }

    /// Les mots, posés en flot et alignés à droite.
    ///
    /// `layoutDirection` plutôt qu'un `HStack` inversé à la main : l'hébreu
    /// n'est pas du latin qu'on renverse, et le système sait déjà couper les
    /// lignes dans le bon sens. Le flot suit alors le texte réel — un verset
    /// long se replie comme il se replierait sur une page.
    @ViewBuilder private func motsEnFlot(_ v: VersetAffiche) -> some View {
        if v.isWithoutCounterpart {
            // Le rang est tenu, le texte est vide : on le dit, plutôt que de
            // laisser un blanc qui se lirait comme une panne.
            Text("Pas de vis-à-vis pour ce verset.")
                .font(ONTUI.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if v.mots.isEmpty {
            // **Un témoin qui n'étiquette pas ses mots montre quand même son
            // verset.** La feuille restait vide au-dessus de la pagination ;
            // Android montrait le texte entier, et c'est lui qui avait raison
            // (#957, 24/12/26).
            Text(v.texte)
                .font(script.font(theme))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, script.direction)
        } else {
            flotEtiquete(v)
        }
    }

    private func flotEtiquete(_ v: VersetAffiche) -> some View {
        FlotDeMots(
            mots: v.mots,
            choisi: mot,
            theme: theme,
            spacing: spacing
        ) { index in
            // Une animation courte : le lecteur suit son doigt du haut vers le
            // bas, et une transition lente lui ferait perdre le lien entre le
            // mot qu'il touche et la carte qui répond.
            ONTMouvement.avec(reduceMotion, ONTMouvement.ressortVif) { mot = index }
        }
        .environment(\.layoutDirection, script.direction)
    }

    private var pagination: some View {
        HStack {
            bouton(String(localized: "Verset précédent"), "chevron.left", actif: position > 0) {
                changerDeVerset(-1)
            }
            Spacer()
            bouton(
                String(localized: "Verset suivant"), "chevron.right",
                actif: position + 1 < versets.count
            ) {
                changerDeVerset(+1)
            }
        }
        .font(ONTUI.footnote)
    }

    private func bouton(
        _ titre: String, _ symbole: String, actif: Bool, _ action: @escaping () -> Void
    ) -> some View {
        // **En tailles d'accessibilité, le chevron seul.** Mesuré en AX3 :
        // « Verset précédent » se coupait syllabe par syllabe sur cinq lignes
        // et repoussait les cartes hors de l'écran. Le titre reste celui que
        // VoiceOver lit.
        Button(action: action) {
            if tailleDuTexte.isAccessibilitySize {
                Label(titre, systemImage: symbole).labelStyle(.iconOnly)
            } else {
                Label(titre, systemImage: symbole).labelStyle(.titleAndIcon)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(actif ? theme.accent : Color.secondary)
        .disabled(!actif)
        .accessibilityHidden(!actif)
    }

    /// **Le sens du glissement est celui de l'écriture.**
    ///
    /// L'hébreu se lit de droite à gauche : glisser **vers la droite** ramène
    /// donc au verset précédent, comme on tourne une page vers l'arrière dans
    /// un livre hébreu. L'inverse — calquer le geste latin — mettrait le
    /// lecteur à contresens du texte qu'il est en train de lire.
    private var glissementDesVersets: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { valeur in
                guard abs(valeur.translation.width) > abs(valeur.translation.height) else {
                    return
                }
                changerDeVerset(valeur.translation.width > 0 ? -1 : +1)
            }
    }

    /// Change de verset, et pose le mot **du côté d'où l'on vient**.
    ///
    /// `parDerriere` sert le débordement des cartes : en sortant par la fin
    /// d'un verset on entre au **premier** mot du suivant ; en sortant par le
    /// début on entre au **dernier** du précédent. Le parcours devient continu,
    /// et c'est précisément ce qu'on attend d'un carrousel qu'on pousse — la
    /// rupture entre « je change de mot » et « je change de verset » n'existe
    /// que dans le code, jamais sous le doigt.
    private func changerDeVerset(_ pas: Int, parDerriere: Bool = false) {
        let vise = position + pas
        guard versets.indices.contains(vise) else { return }
        ONTMouvement.avec(reduceMotion, ONTMouvement.arrivee) {
            position = vise
            // **Le mot ne se conserve jamais d'un verset à l'autre** : garder
            // l'index désignerait un mot sans rapport, au hasard de deux
            // longueurs qui ne coïncident pas.
            mot = parDerriere ? max(versets[vise].mots.count - 1, 0) : 0
        }
    }

    private var indisponible: some View {
        VStack(spacing: spacing.s) {
            Text("Pas de texte source pour cette unité")
                .font(ONTUI.headline)
            Text("Le témoin ne couvre pas encore ce passage.")
                .font(ONTUI.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(spacing.page)
    }
}

// MARK: - Les cartes des mots

extension FeuilleDuVersetSource {
    /// Les définitions, une carte par mot, feuilletées à l'horizontale.
    ///
    /// **La carte voisine dépasse volontairement**, et c'est la seule chose qui
    /// dit qu'il y en a une. Un carrousel qui remplit exactement la largeur ne
    /// s'annonce pas : le lecteur ne glisse que s'il devine qu'il y a quelque
    /// chose à atteindre.
    ///
    /// Les deux sens sont liés : toucher un mot en haut fait défiler les cartes,
    /// et faire défiler les cartes désigne le mot en haut. Un seul état — `mot`
    /// — tient les deux, sinon ils divergent au premier geste rapide.
    /// Les définitions, une carte par mot, feuilletées à l'horizontale.
    ///
    /// **La carte voisine dépasse volontairement**, et c'est la seule chose qui
    /// dit qu'il y en a une. Un carrousel qui remplit exactement la largeur ne
    /// s'annonce pas : le lecteur ne glisse que s'il devine qu'il y a quelque
    /// chose à atteindre.
    ///
    /// Les deux sens sont liés : toucher un mot en haut fait défiler les cartes,
    /// et faire défiler les cartes désigne le mot en haut. Un seul état — `mot`
    /// — tient les deux, sinon ils divergent au premier geste rapide.
    ///
    /// ## Le carrousel ne change jamais de forme
    ///
    /// Deux jets l'ont précédé. Le premier échangeait un carrousel et une carte
    /// seule : agrandir détruisait le carrousel, et revenir le reconstruisait à
    /// l'offset zéro. Le second gardait la zone et élargissait les cartes —
    /// mais changer leur largeur décale le défilement, que SwiftUI n'interpole
    /// pas : il fallait le recaler par un second `scrollTo`, et l'œil voyait
    /// deux mouvements. Agrandir passe désormais par une surface au-dessus
    /// (`surfaceAgrandie`), et le carrousel reste tel quel dessous.
    ///
    /// La marge est sur la **zone** et non sur son contenu : c'est elle que
    /// `containerRelativeFrame` mesure, et une carte pleine largeur débordait
    /// de la marge quand celle-ci était au-dedans.
    fileprivate func cartesDesMots(_ v: VersetAffiche) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: spacing.m) {
                    ForEach(v.mots) { m in
                        CarteDuMot(
                            mot: m,
                            fiche: m.fiche.flatMap(ficheDunMot),
                            agrandie: false
                        ) { agrandir(m.id) }
                        // Trois quarts de largeur laissent voir la suivante ;
                        // en tailles d'accessibilité, ce quart volé à une
                        // carte qui ne tient déjà plus rien coûte trop.
                        .containerRelativeFrame(
                            .horizontal, count: tailleDuTexte.isAccessibilitySize ? 1 : 4,
                            span: tailleDuTexte.isAccessibilitySize ? 1 : 3, spacing: spacing.m)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .named(Self.espace))
                        } action: { cadres.parMot[m.id] = $0 }
                        // La surface la recouvre exactement : visible dessous,
                        // elle déborderait d'un liseré pendant le ressort.
                        .opacity(agrandie && m.id == mot ? 0 : 1)
                        .id(m.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollPosition(
                id: Binding(
                    get: { Optional(mot) },
                    set: { if let n = $0 { mot = n } }
                )
            )
            .onChange(of: mot) { _, n in
                ONTMouvement.avec(reduceMotion, ONTMouvement.ressortVif) { proxy.scrollTo(n, anchor: .leading) }
            }
            // **Un verset neuf s'ouvre sur son mot choisi.** Le carrousel est
            // recréé à chaque verset (`.id` plus bas), et il partait toujours de
            // la première carte : revenir au verset précédent par son dernier
            // mot montait la pastille sur le dernier mot et la carte du premier.
            // Un tour d'attente, que les cartes soient posées avant d'y aller.
            .onAppear {
                guard mot > 0 else { return }
                Task { @MainActor in proxy.scrollTo(mot, anchor: .leading) }
            }
            // **Tirer au-delà du bord change de verset.**
            //
            // Gloire, le 23 décembre 2026 : arrivé au dernier mot, glisser
            // encore mène au verset suivant ; au premier, au précédent — et
            // l'on y arrive par son **dernier** mot, pour que le geste continue
            // la lecture au lieu de la recommencer. On mesure le dépassement
            // pendant le geste, et l'on décide quand le doigt se lève : décider
            // en route changerait de verset sous le doigt.
            .onScrollGeometryChange(for: CGFloat.self) { g in
                let avant = -(g.contentOffset.x + g.contentInsets.leading)
                let apres = g.contentOffset.x + g.containerSize.width
                    - g.contentSize.width - g.contentInsets.trailing
                return avant > 0 ? -avant : max(apres, 0)
            } action: { _, d in
                depassement = d
            }
            .onScrollPhaseChange { ancienne, nouvelle in
                guard ancienne == .interacting, nouvelle != .interacting else { return }
                if depassement > Self.seuilDuBord {
                    changerDeVerset(1)
                } else if depassement < -Self.seuilDuBord {
                    changerDeVerset(-1, parDerriere: true)
                }
            }
            // Un petit choc quand le seuil est franchi : le doigt sait, avant
            // de lâcher, que lâcher changera de verset.
            .sensoryFeedback(.impact(weight: .light), trigger: abs(depassement) > Self.seuilDuBord) { _, franchi in
                franchi
            }
            .id(v.id)
        }
        .padding(.horizontal, spacing.page)
        .padding(.vertical, spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - La carte agrandie

    fileprivate static let espace = "feuille-du-verset-source"
    /// Assez pour qu'un rebond ordinaire sur le bord ne change rien.
    private static let seuilDuBord: CGFloat = 56

    /// **La surface part du cadre de la carte et grandit jusqu'à la zone sous
    /// l'en-tête**, d'un seul ressort — le patron de l'ouverture d'une carte
    /// dans Récents (`RecentsTab.enter`).
    ///
    /// Le cadre de départ est relu à chaque bascule : si le carrousel a défilé
    /// entre-temps, la carte revient se poser là où elle est *maintenant*.
    @ViewBuilder
    private func surfaceAgrandie(_ v: VersetAffiche) -> some View {
        if agrandie, let m = v.mots.first(where: { $0.id == mot }), let depart = cadres.parMot[m.id] {
            GeometryReader { zone in
                let pleine = CGRect(origin: .zero, size: zone.size)
                    .insetBy(dx: spacing.page, dy: spacing.m)
                let cadre = couvre ? pleine : depart
                let fiche = m.fiche.flatMap(ficheDunMot)
                // **Le cadre grandit, le contenu se fond.** Chaque version de
                // la carte garde sa propre largeur : interpolé, le texte se
                // recoupait à chaque image, et deux morceaux de la même phrase
                // se chevauchaient en route. La petite s'efface vite, la grande
                // vient un peu après — elles ne se superposent presque pas.
                ZStack(alignment: .topLeading) {
                    // Chaque bloc se dévoile lui-même — voir `Devoilement`.
                    CarteDuMot(mot: m, fiche: fiche, agrandie: false, habillee: false, devoilee: !couvre) {}
                        .frame(width: depart.width, height: depart.height)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    CarteDuMot(mot: m, fiche: fiche, agrandie: true, habillee: false, devoilee: couvre) { reduire() }
                        .frame(width: pleine.width, height: pleine.height)
                        .allowsHitTesting(couvre)
                        .accessibilityHidden(!couvre)
                }
                .frame(width: cadre.width, height: cadre.height, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: ONTRadius.card))
                .modifier(HabitDeCarte())
                .position(x: cadre.midX, y: cadre.midY)
            }
        }
    }

    private func agrandir(_ n: Int) {
        if mot != n { mot = n }
        guard !reduceMotion else {
            agrandie = true
            couvre = true
            return
        }
        agrandie = true
        Task { @MainActor in
            // Un tour pour que la surface soit posée sur la carte avant de
            // grandir — même raison que dans Récents.
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(ONTMouvement.arrivee) { couvre = true }
        }
    }

    private func reduire() {
        guard !reduceMotion else {
            couvre = false
            agrandie = false
            return
        }
        // `.removed` et non le défaut : le ressort rebondit, et retirer la
        // surface avant qu'il soit posé ferait sauter la carte d'un point.
        withAnimation(ONTMouvement.arrivee, completionCriteria: .removed) {
            couvre = false
        } completion: {
            agrandie = false
        }
    }

    /// Ouvre la fiche ONT du mot, quand il en a une.
    ///
    /// On réemploie les adresses `ont://term/` et `ont://shem/` que le routeur
    /// sert déjà : la fiche qui se soulève est **exactement la même** que celle
    /// qu'on obtient en touchant un intraduisible dans le corps du texte. Une
    /// seconde présentation pour le même contenu finirait par diverger.
    fileprivate func ouvrir(_ m: MotAffiche) {
        guard let fiche = m.fiche else { return }
        let url: URL? =
            switch fiche {
            case .term(let lemma): ONTTextRenderer.termURL(lemma)
            case .shem(let lemma): ONTTextRenderer.shemURL(lemma)
            }
        if let url { openURL(url) }
    }
}

/// Une carte : le mot, sa morphologie, et **ce que l'ONT en dit**.
/// Les cadres des cartes, relus au moment d'agrandir ou de réduire.
///
/// **Une classe sans observation, exprès.** Les cadres changent à chaque
/// image d'un défilement : dans un `@State` de valeur, chacun réévaluerait la
/// feuille entière pour une donnée qu'on ne lit qu'au toucher.
/// **Un bloc de la carte qui se dévoile** : flou, un peu plus bas et
/// transparent, il se précise en remontant à sa place, un rang après l'autre.
///
/// Gloire, le 23 décembre 2026, après la surface agrandie : « je veux une
/// animation pour le texte ». Le simple fondu entre les deux versions de la
/// carte était juste mais muet ; le dévoilement dit l'ordre de lecture — le
/// mot, puis ce que l'ONT en dit.
///
/// **Se voiler est bref et d'un bloc**, sans échelonnement : ce qui part ne
/// doit pas retenir l'œil pendant que la surface bouge. Sous Reduce Motion, ni
/// flou ni glissement — un fondu seul.
///
/// La courbe ne vise que ces trois effets (`animation(_:body:)`) : posée en
/// `.animation(_:value:)`, elle emporterait aussi la place du bloc, qui
/// filerait devant le cadre de la carte.
private struct Devoilement: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let visible: Bool
    let rang: Int

    func body(content: Content) -> some View {
        let bouge = !reduceMotion
        content.animation(courbe) {
            $0.opacity(visible ? 1 : 0)
                .blur(radius: visible || !bouge ? 0 : 6)
                .offset(y: visible || !bouge ? 0 : 10)
        }
    }

    private var courbe: Animation {
        guard visible else { return .easeOut(duration: 0.1) }
        // Au-delà de huit rangs, on n'attend plus : une longue fiche ne doit
        // pas faire patienter son dernier paragraphe, que l'œil n'atteint pas
        // avant d'avoir lu les premiers.
        return .spring(duration: 0.42, bounce: 0.08).delay(0.08 + 0.04 * Double(min(rang, 8)))
    }
}

/// Le fond et le liseré d'une carte, posés sur le cadre qu'on leur donne.
private struct HabitDeCarte: ViewModifier {
    @Environment(\.ontTheme) private var theme

    func body(content: Content) -> some View {
        content
            .background(theme.surface, in: RoundedRectangle(cornerRadius: ONTRadius.card))
            .overlay {
                RoundedRectangle(cornerRadius: ONTRadius.card)
                    .strokeBorder(theme.accent.opacity(0.5))
            }
    }
}

private final class CadresDesCartes {
    var parMot: [Int: CGRect] = [:]
}

private struct CarteDuMot: View {
    @Environment(\.ontTheme) private var theme
    @Environment(\.sourceScript) private var script
    @Environment(\.dynamicTypeSize) private var tailleDuTexte
    private let spacing = ONTSpacing()

    let mot: MotAffiche
    let fiche: FicheAffichee?
    let agrandie: Bool
    /// Faux quand la surface agrandie porte elle-même le fond et le liseré :
    /// elle les fait grandir d'un seul tenant, et la carte n'apporte que son
    /// contenu.
    var habillee = true
    /// Faux pendant que la carte s'efface sous la surface agrandie : ses blocs
    /// se voilent. Toujours vrai dans le carrousel, où rien ne se dévoile.
    var devoilee = true
    let basculer: () -> Void

    var body: some View {
        if habillee {
            interieur.modifier(HabitDeCarte())
        } else {
            interieur
        }
    }

    private var interieur: some View {
        VStack(alignment: .leading, spacing: spacing.s) {
            entete
                .modifier(Devoilement(visible: devoilee, rang: 0))
            Rectangle()
                .fill(theme.accent)
                .frame(width: 44, height: 2)
                .modifier(Devoilement(visible: devoilee, rang: 1))
            contenu
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(spacing.m)
    }

    /// En tailles d'accessibilité, le bouton passe sous le mot : à côté, il
    /// lui volait le tiers d'une carte déjà étroite, et l'hébreu sortait
    /// tronqué (« …בְּרֵ ») — mesuré en AX3.
    private var dispositionDeLEntete: AnyLayout {
        tailleDuTexte.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
    }

    private var entete: some View {
        dispositionDeLEntete {
            VStack(alignment: .leading, spacing: 2) {
                Text(isole(mot.forme))
                    .font(script.font(theme))
                    // Un mot hébreu ne se coupe pas : trop large pour la
                    // carte, il se réduit au lieu d'être rogné.
                    .lineLimit(1)
                    .minimumScaleFactor(0.25)
                    .foregroundStyle(theme.ink)
                    .environment(\.layoutDirection, script.direction)
                if let titre = fiche?.titre ?? mot.translitteration {
                    // La Literata est plus large que le sans-serif, et la
                    // carte a une largeur fixe : au réglage AX3, « bə-réshīth »
                    // ne tenait plus et sortait « bə-… ». Deux lignes d'abord,
                    // une taille réduite seulement en dernier recours.
                    Text(titre)
                        .font(ONTUI.hebreu(.rappel))
                        .foregroundStyle(theme.accent)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let morphologie = mot.morphologie {
                    Text(morphologie)
                        .font(ONTUI.caption)
                        .foregroundStyle(.secondary)
                        .monospaced()
                }
            }
            if !tailleDuTexte.isAccessibilitySize { Spacer(minLength: spacing.s) }
            // Le mouvement appartient à la feuille, qui seule connaît les deux
            // cadres : la carte ne fait que le demander.
            Button(action: basculer) {
                Image(
                    systemName: agrandie
                        ? "arrow.down.right.and.arrow.up.left"
                        : "arrow.up.left.and.arrow.down.right"
                )
                .font(ONTUI.callout.weight(.semibold))
                .foregroundStyle(theme.accent)
                .padding(spacing.xs)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(agrandie ? "Réduire la fiche" : "Agrandir la fiche")
        }
    }

    @ViewBuilder private var contenu: some View {
        if let fiche, !fiche.definition.isEmpty {
            // **Le texte de la fiche est ici, pas derrière un bouton.**
            //
            // Le premier jet offrait « Ouvrir la fiche », qui soulevait une
            // seconde feuille par-dessus celle-ci. L'auteur : « je veux que le
            // texte soit directement dedans, même pour les intras ». La feuille
            // existe pour comprendre un mot sans quitter son verset, et un
            // second étage reconduisait ce qu'elle venait supprimer.
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: spacing.s) {
                    ForEach(Array(fiche.definition.enumerated()), id: \.offset) { rang, bloc in
                        BlocDeFiche(block: bloc)
                            .modifier(Devoilement(visible: devoilee, rang: 2 + rang))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        } else if fiche != nil {
            // La fiche existe, sa définition est vide. Une cible qui ne trouve
            // pas sa fiche tombe dans le cas suivant : dire « cette fiche »
            // d'une fiche introuvable affirmait ce qui n'est pas.
            Text("Cette fiche n'a pas encore de définition.")
                .font(ONTUI.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(Devoilement(visible: devoilee, rang: 2))
        } else {
            // **Le message plutôt que le vide**, arbitré par l'auteur : il dit
            // l'état du lexique au lieu de laisser croire à une panne.
            Text("Ce mot n'a pas encore de fiche ONT.")
                .font(ONTUI.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(Devoilement(visible: devoilee, rang: 2))
            if let strong = mot.strong {
                Text("Strong \(strong)")
                    .font(ONTUI.caption)
                    .foregroundStyle(.tertiary)
                    .modifier(Devoilement(visible: devoilee, rang: 3))
            }
        }
    }

    /// Isole la séquence hébraïque de son voisinage — voir `hebrewRun`.
    private func isole(_ v: String) -> String { "\u{2068}\(v)\u{2069}" }
}

// MARK: - Le flot des mots

/// Les mots du verset, posés comme du texte qui se replie.
///
/// **Pourquoi un `Layout` et non un `HStack` dans un `ScrollView`.** Un verset
/// hébreu tient rarement sur une ligne, et une bande qui défile à l'horizontale
/// n'est pas une phrase : le lecteur perd le retour à la ligne, donc le rythme.
/// SwiftUI n'offre pas de flot, alors on l'écrit — une soixantaine de lignes,
/// et le reste du système fait le travail, coupures et direction comprises.
private struct FlotDeMots: View {
    let mots: [MotAffiche]
    let choisi: Int
    let theme: ONTTheme
    let spacing: ONTSpacing
    let toucher: (Int) -> Void

    /// **Une seule pastille, qui voyage d'un mot à l'autre.**
    ///
    /// Elle naissait sur le nouveau mot et mourait sur l'ancien, sans rien
    /// entre les deux. Gloire, le 23 décembre 2026 : qu'elle se déplace, avec
    /// le rebond, en prenant la taille du mot. `matchedGeometryEffect` fait de
    /// toutes les pastilles possibles une seule surface pour SwiftUI, qui
    /// interpole alors sa place et sa largeur d'un cadre à l'autre — même d'une
    /// ligne à la suivante.
    @Namespace private var pastille
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sourceScript) private var script

    /// Les couches du verset — voir `body`.
    private enum Couche {
        /// Les mots dans leurs couleurs, et sous chacun un repère invisible
        /// que la pastille peut suivre.
        case base
        /// Les mêmes mots, tous à l'encre de la pastille.
        case inverse
    }

    /// **L'encre inversée n'existe que sous la pastille.**
    ///
    /// Le premier jet changeait la couleur du mot choisi d'un coup : filmé, le
    /// mot d'arrivée prenait l'encre claire avant que la pastille l'atteigne,
    /// et s'effaçait sur le parchemin pendant quatre images. Désormais une
    /// copie du verset, entièrement à l'encre claire, est découpée par une
    /// seconde pastille qui suit le même ressort : chaque lettre s'inverse à
    /// l'instant exact où la pastille la recouvre — à mi-chemin, un mot est
    /// clair d'un côté et sombre de l'autre, comme dans un sélecteur segmenté
    /// du système.
    ///
    /// La pastille sert trois fois : visible, puis pour **creuser** l'encre
    /// ordinaire — sans quoi ses lettres débordaient d'un liseré sombre sous
    /// les claires —, puis pour **découper** l'encre claire.
    ///
    /// ## Une pastille qui ne naît jamais
    ///
    /// La pastille vivait dans le fond du mot choisi : changer de mot la
    /// retirait d'un endroit et l'insérait ailleurs. Filmé, ça donnait soit un
    /// fondu croisé de deux pastilles à demi-teinte, soit — transition coupée —
    /// un saut. Désormais chaque mot pose un repère invisible, et une pastille
    /// unique, toujours présente, **suit** le repère du mot choisi
    /// (`isSource: false`) : SwiftUI n'a plus qu'un cadre à interpoler.
    var body: some View {
        ZStack {
            pastilleSuivie
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            flot(.base)
                .mask {
                    Rectangle()
                        .overlay { pastilleSuivie.blendMode(.destinationOut) }
                        .compositingGroup()
                }
            flot(.inverse)
                .mask { pastilleSuivie }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
            // **Sur le changement de mot, quelle qu'en soit l'origine** — un
            // toucher en haut, ou les cartes qu'on fait défiler en bas, qui
            // désignent le mot sans passer par `withAnimation`. Le ressort
            // `pop` est celui de l'app qui rebondit le plus.
            .animation(reduceMotion ? nil : ONTMouvement.pop, value: choisi)
    }

    /// **L'ambre à pleine force, et l'encre inversée.** À 22 % d'opacité la
    /// surface sortait presque noire sur le thème sombre — mesuré à l'écran.
    /// L'auteur lit à moins d'un dixième d'acuité : une marque qu'il faut
    /// chercher n'est pas une marque.
    private var pastilleSuivie: some View {
        RoundedRectangle(cornerRadius: ONTRadius.highlight)
            .fill(theme.accent)
            .matchedGeometryEffect(id: choisi, in: pastille, isSource: false)
    }

    private func flot(_ couche: Couche) -> some View {
        FlotLayout(espace: spacing.xs, interligne: spacing.s) {
            ForEach(mots) { m in
                VStack(spacing: 1) {
                    Text("\u{2068}\(m.forme)\u{2069}")
                        .font(script.font(theme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.25)
                    // **La translittération sous le mot**, demandée par
                    // l'auteur. Plus petite et plus pâle : elle aide à
                    // prononcer, elle ne concurrence pas le texte.
                    //
                    // Rien quand on ne sait pas — pas un tiret, pas une
                    // parenthèse vide. Une ligne absente se lit comme une
                    // absence ; un signe de remplacement se lit comme une
                    // donnée.
                    if let t = m.translitteration {
                        Text(t)
                            .font(ONTUI.hebreu(.legende))
                            .opacity(0.75)
                    }
                }
                .foregroundStyle(encre(de: m, dans: couche))
                .padding(.horizontal, spacing.xs)
                .padding(.vertical, 2)
                .background {
                    // Le repère que la pastille suit. Une surface dit « c'est
                    // celui-ci », jamais « il s'est passé quelque chose » —
                    // la même grammaire que le surlignage d'un verset.
                    if couche == .base {
                        Color.clear.matchedGeometryEffect(id: m.id, in: pastille)
                    }
                }
                .contentShape(.rect)
                .onTapGesture { toucher(m.id) }
                .accessibilityLabel(m.forme)
                .accessibilityAddTraits(m.id == choisi ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    private func encre(de m: MotAffiche, dans couche: Couche) -> Color {
        switch couche {
        case .inverse: theme.background
        case .base: m.fiche == nil ? theme.ink : theme.accent
        }
    }
}

/// Un flot : on pose côte à côte tant qu'il y a la place, puis on descend.
private struct FlotLayout: Layout {
    let espace: CGFloat
    let interligne: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let largeur = proposal.width ?? .infinity
        let lignes = decouper(subviews, largeur: largeur)
        let hauteur = lignes.reduce(CGFloat.zero) { total, ligne in
            total + ligne.hauteur + (total > 0 ? interligne : 0)
        }
        return CGSize(width: largeur == .infinity ? lignes.map(\.largeur).max() ?? 0 : largeur,
                      height: hauteur)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let lignes = decouper(subviews, largeur: bounds.width)
        var y = bounds.minY
        for ligne in lignes {
            var x = bounds.minX
            for i in ligne.indices {
                let taille = mesure(subviews[i], largeur: bounds.width)
                subviews[i].place(
                    at: CGPoint(x: x, y: y + (ligne.hauteur - taille.height) / 2),
                    proposal: ProposedViewSize(taille)
                )
                x += taille.width + espace
            }
            y += ligne.hauteur + interligne
        }
    }

    /// **Un mot n'est jamais plus large que la ligne.** À sa taille idéale
    /// tant qu'il tient ; au-delà, on lui propose la ligne entière et il se
    /// réduit (`minimumScaleFactor`). En AX3, un seul mot dépassait l'écran
    /// et la pastille sortait du cadre.
    private func mesure(_ vue: LayoutSubview, largeur: CGFloat) -> CGSize {
        let ideale = vue.sizeThatFits(.unspecified)
        guard ideale.width > largeur, largeur.isFinite else { return ideale }
        return vue.sizeThatFits(ProposedViewSize(width: largeur, height: nil))
    }

    private struct Ligne {
        var indices: [Int] = []
        var largeur: CGFloat = 0
        var hauteur: CGFloat = 0
    }

    private func decouper(_ subviews: Subviews, largeur: CGFloat) -> [Ligne] {
        var lignes: [Ligne] = []
        var courante = Ligne()
        for i in subviews.indices {
            let taille = mesure(subviews[i], largeur: largeur)
            let ajout = courante.indices.isEmpty ? taille.width : taille.width + espace
            // **Une ligne au moins un mot**, même trop large : sinon un mot plus
            // long que la colonne ferait boucler sans jamais être posé.
            if !courante.indices.isEmpty, courante.largeur + ajout > largeur {
                lignes.append(courante)
                courante = Ligne()
            }
            courante.indices.append(i)
            courante.largeur += courante.indices.count == 1 ? taille.width : ajout
            courante.hauteur = max(courante.hauteur, taille.height)
        }
        if !courante.indices.isEmpty { lignes.append(courante) }
        return lignes
    }
}

// MARK: - Le point d'entrée depuis la lecture

extension FeuilleDuVersetSource {
    /// Ouvre la feuille sur un verset désigné par sa position.
    ///
    /// **La traduction se fait ici et non au point d'appel** : la vue de
    /// lecture n'a pas à savoir ce qu'`ONTKit` appelle un témoin, elle n'a qu'à
    /// tendre le dépôt que la composition lui a donné.
    ///
    /// Le dépôt arrive en paramètre plutôt que par l'environnement — voir
    /// `FicheDunMotKey`, qui dit pourquoi les deux ne voyagent pas de la même
    /// façon. Ici, rien n'est chargé qui ne soit déjà en cache : le manifeste
    /// fait deux kilo-octets, et le fichier du témoin est gardé par le dépôt
    /// d'une ouverture à l'autre.
    ///
    /// `temoinChoisi` reste `.constant` : le sélecteur ne paraît qu'à partir de
    /// deux témoins, et l'app n'en embarque qu'un. Le jour où le grec arrive,
    /// c'est ici qu'il faudra un `@State` — le rendre maintenant serait tenir
    /// un état que rien ne peut encore faire changer.
    init(titreDeLUnite: String, position: PositionDeVerset, sources: any SourcesRepository) {
        let duLivre = sources.sources(livre: position.livre)
        let temoins = duLivre.temoinsDisponibles.map(TemoinAffiche.init)
        let premier = temoins.first?.id ?? ""
        let versets =
            sources.unite(livre: position.livre, temoin: premier, unite: position.unite)?
            .versets.map(VersetAffiche.init) ?? []
        self.init(
            titreDeLUnite: titreDeLUnite,
            temoins: temoins,
            versets: versets,
            transmission: duLivre.transmission?.explication,
            temoinChoisi: .constant(premier),
            positionInitiale: position.position
        )
    }
}
