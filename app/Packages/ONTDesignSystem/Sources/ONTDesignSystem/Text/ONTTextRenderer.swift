import ONTKit
import SwiftUI

/// Le rendu du texte ONT — les trois niveaux en typographie.
///
/// Transforme un arbre `[Inline]` en `AttributedString`. Toutes les décisions
/// visuelles viennent de `ONTTypography` : ce fichier ne contient plus une
/// seule taille ni une seule couleur en dur, donc changer de fonte ou ajouter
/// un thème ne demande pas d'y revenir.
///
/// Les intraduisibles portent un lien `ont://term/<lemme>` : les toucher ouvre
/// leur fiche. On préfère le **toucher** à l'appui long de Bible Strong parce
/// qu'ici les cibles sont rares et identifiées — pas besoin de distinguer le
/// geste de la sélection de texte.
public enum ONTTextRenderer {
    public static let termScheme = "ont"

    public static func termURL(_ lemma: String) -> URL? {
        URL(string: "\(termScheme)://term/\(lemma)")
    }

    /// L'adresse d'un **Shem**.
    ///
    /// Un hôte distinct de `term` : les deux fiches vivent dans deux fichiers,
    /// et une seule adresse pour deux populations ferait chercher un nom propre
    /// dans le glossaire — où il n'est pas, et où la jointure échouerait sans
    /// rien dire.
    public static func shemURL(_ lemma: String) -> URL? {
        URL(string: "\(termScheme)://shem/\(lemma)")
    }

    /// L'adresse d'un **renvoi** vers une autre chuqqah.
    ///
    /// Un hôte à part — `chuqqah` et non `shem` — parce que la cible n'est pas
    /// du même genre : un Shem mène à un porteur, un renvoi mène à un énoncé.
    /// Partager l'hôte ferait résoudre les deux dans la même table, et le
    /// premier slug commun mènerait au mauvais écran.
    public static func renvoiURL(_ cible: String) -> URL? {
        URL(string: "\(termScheme)://chuqqah/\(cible)")
    }

    /// **L'adresse d'une référence biblique** — celle qui mène, ou celle qui
    /// explique pourquoi elle ne mène pas.
    ///
    /// Les deux existent, et c'est l'arbitrage de l'auteur : toutes les
    /// références portent l'ambre et le pointillé, résolues ou non. Scinder
    /// l'apparence aurait appris au lecteur à lire une marque de plus ; ici il
    /// touche, et le vide devient une réponse au lieu d'un silence.
    ///
    /// La forme résolue réemploie `read`, que le routeur sert déjà au widget :
    /// elle ouvre l'unité **et désigne** le verset, ce qui n'est pas la même
    /// chose que l'ouvrir — voir `Router.designer`.
    public static func referenceURL(
        cible: CibleDeLaReference?, livre: String, usfm: String? = nil, chapitre: Int? = nil,
        portee: PorteeDeLaReference = .chapitre
    ) -> URL? {
        var composants = URLComponents()
        composants.scheme = termScheme
        guard let cible else {
            // Le nom du livre voyage en paramètre et non dans le chemin : il
            // porte des espaces et des accents — « Shir Hashirim », « Ésaïe ».
            // Le code, le chapitre et les versets suivent quand il y a un
            // code : de quoi ouvrir le passage dans une Bible externe.
            composants.host = "indisponible"
            var items = [URLQueryItem(name: "livre", value: livre)]
            if let usfm, let chapitre {
                items.append(URLQueryItem(name: "usfm", value: usfm))
                items.append(URLQueryItem(name: "chapitre", value: String(chapitre)))
                if let verses = portee.verses {
                    items.append(URLQueryItem(name: "premier", value: String(verses.lowerBound)))
                    items.append(URLQueryItem(name: "dernier", value: String(verses.upperBound)))
                }
            }
            composants.queryItems = items
            return composants.url
        }
        // **`renvoi`, qui désigne ET empile** — et non `read`, qui remplace.
        //
        // Deux arbitrages de l'auteur, le 11 septembre 2026, l'écran sous les
        // yeux, et j'avais tranché à l'envers les deux fois.
        //
        // *« Quand je navigue vers le verset je veux qu'il soit selected. »*
        // J'avais choisi de viser sans désigner, au motif qu'un renvoi est un
        // détour et que la carte de surlignage répond à une question qu'on n'a
        // pas posée. Ce que le raisonnement manquait : arriver dans une unité
        // de trente versets sans que rien ne marque celui qu'on venait
        // chercher, c'est arriver nulle part. La désignation n'est pas le
        // préambule d'un partage, c'est la réponse à « lequel ».
        //
        // *« Le bouton de retour doit me ramener au bon chapitre et au bon
        // niveau de scroll. »* `read` **remplace** la pile de navigation, ce
        // qui est exact pour le widget — on entre dans le corpus, on n'en
        // venait pas. Un renvoi est l'inverse : une sortie depuis une lecture
        // en cours. Remplacer la pile faisait perdre au lecteur son chapitre
        // et sa hauteur de défilement, et le renvoyait à l'index du livre.
        //
        // Les deux fois, le raisonnement était cohérent et regardait la
        // mauvaise chose : ce que le geste *est*, au lieu de ce que le lecteur
        // a sous les yeux en le faisant.
        composants.host = "renvoi"
        composants.path = "/\(cible.livre)/\(cible.unite)"
        if let verset = cible.verset {
            composants.queryItems = [URLQueryItem(name: "v", value: String(verset))]
        }
        return composants.url
    }

    /// L'adresse qui désigne un verset — employée seulement en lecture continue.
    public static func verseURL(_ n: Int) -> URL? {
        URL(string: "\(termScheme)://verse/\(n)")
    }

    // MARK: - Composition

    /// Compose un fragment de texte ONT.
    /// - Parameter fond: le style **de fond** du bloc, quand ce n'est pas le
    ///   corps — l'intertitre d'un chapitre, l'en-tête d'une fiche.
    ///
    ///   ## Pourquoi ce paramètre existe
    ///
    ///   `run(_:_:)` pose la fonte et la couleur **sur chaque morceau**, et un
    ///   attribut porté par un morceau d'`AttributedString` passe devant le
    ///   `.font()` du `Text` qui l'entoure. Deux appelants enveloppaient donc
    ///   leur `compose` d'un `.font()` qui ne peignait rien :
    ///
    ///       ChapterView:1804    .font(theme.type.heading.font)
    ///       BlocDeFiche:86      .font(titresPleins ? … : …)
    ///
    ///   Le second portait cinq lignes de commentaire expliquant un arbitrage
    ///   à quatre branches, dont aucune n'a jamais été rendue.
    ///
    ///   > Un raisonnement soigné posé sur un modificateur mort est plus
    ///   > trompeur qu'un code sans commentaire : il atteste d'une intention,
    ///   > et le lecteur en déduit qu'elle s'applique.
    ///
    ///   ## Un défaut, jamais une peinture
    ///
    ///   Le fond descend **avant** la peinture, pendant que le composeur sait
    ///   encore quel morceau est quoi. Repeindre après coup aurait refait le
    ///   défaut à l'envers, et en pire : l'emphase, la glose, l'hébreu et les
    ///   termes perdraient ce qui les distingue, le texte s'afficherait —
    ///   simplement uniforme — et personne ne le verrait.
    ///
    ///       compose(nodes, theme:, fond:)      le fond sert de base, les
    ///                                          nœuds le raffinent
    ///       compose(nodes, theme:).peindre(…)  le fond écrase, et la
    ///                                          distinction meurt
    ///
    ///   Donc : le texte ordinaire prend le fond ; ce qui porte un rôle garde
    ///   **sa couleur** et ne prend que la **fonte** du fond — exactement ce
    ///   que fait déjà `inGloss`, et pour la même raison. L'hébreu garde la
    ///   sienne, qui n'est pas un choix de style mais une nécessité d'écriture.
    ///
    ///   Et une glose à l'intérieur d'un intertitre reste une glose : le fond
    ///   ne prime jamais sur elle.
    public static func compose(
        _ nodes: [Inline],
        theme: ONTTheme,
        fond: ONTTextStyle? = nil
    ) -> AttributedString {
        var output = AttributedString()
        let prepared = nodes.prepared(
            showGloss: theme.preferences.showGloss,
            showLevel3: theme.preferences.showLevel3
        )
        append(prepared, to: &output, type: theme.type, inGloss: false, fond: fond)
        // Posé ici plutôt que par un `.kerning()` sur la vue : la prose
        // continue et le mode blocs passent tous deux par cette fonction, et
        // un modificateur de vue aurait demandé de ne pas l'oublier deux fois.
        if theme.tracking != 0 { output.kern = theme.tracking }
        return output
    }

    /// Compose un verset, précédé de son numéro en exposant.
    ///
    /// `underlined` pose le pointillé de sélection — sous le texte, comme dans
    /// YouVersion et Bible Strong. Un soulignement suit les retours à la ligne
    /// et n'ajoute aucune surface colorée : il désigne sans se confondre avec
    /// le surlignage, qui, lui, est une marque que le lecteur a posée.
    /// - Parameter surligne: vrai quand le verset porte un surlignage. Le
    ///   numéro change alors d'or : le sien n'a pas de quoi tenir sous le
    ///   voile. Voir `ONTColors.accentSurSurlignage`.
    public static func compose(
        verse: Verse,
        theme: ONTTheme,
        underlined: Bool = false,
        surligne: Bool = false
    ) -> AttributedString {
        let type = theme.type

        var number = AttributedString("\(verse.n)\u{00A0}")
        number.font = type.verseNumber.font
        number.foregroundColor = surligne
            ? ONTColors.accentSurSurlignage(theme.mode)
            : type.verseNumber.color
        number.baselineOffset = type.verseBaselineOffset

        var body = compose(verse.nodes, theme: theme)
        if underlined {
            // Seulement le corps : le numéro est en exposant, et son
            // soulignement flotterait au-dessus de celui de la ligne.
            body.underlineStyle = Text.LineStyle(
                pattern: .dot,
                color: ONTColors.accent(theme.mode).opacity(0.8)
            )
        }
        return number + body
    }

    /// Compose un bloc de versets **à la suite**, en prose continue.
    ///
    /// ## Pourquoi un `Text` et non une `AttributedString`
    ///
    /// Chaque verset devient un `Text` marqué de son numéro
    /// (`ONTVerseAttribute`), et les marques ne survivent qu'à cette forme —
    /// une `AttributedString` ne sait pas les porter jusqu'au moteur de dessin.
    ///
    /// ## Ce qui n'est plus ici
    ///
    /// Ni estompage, ni soulignement. Le résultat ne dépend **pas** de la
    /// sélection, et c'est tout l'intérêt : il reste identique d'un appui à
    /// l'autre, donc la mise en page a lieu une fois pour le bloc.
    /// `ONTProseRenderer` fait le reste au dessin, où changer d'avis ne coûte
    /// qu'un repeint.
    ///
    /// Ce qui reste, en revanche, dépend du texte lui-même et n'a aucune raison
    /// de bouger quand un doigt se pose :
    ///
    /// * **le surlignage**, un fond posé sur la plage du verset ;
    /// * **la désignation**, un lien `ont://verse/<n>` sur cette même plage.
    ///   Les intraduisibles gardent le leur : le lien le plus intérieur
    ///   l'emporte, donc toucher un terme ouvre sa fiche et toucher ailleurs
    ///   désigne le verset.
    /// - Parameter designation: les versets désignés, **quand le moteur de
    ///   rendu ne peut pas s'en charger**.
    ///
    ///   `ONTProseRenderer` dessine d'ordinaire le voile et le pointillé, et
    ///   c'est mieux : il repeint sans remettre en page. Mais il oblige SwiftUI
    ///   à rasteriser le bloc hors écran, ce qu'un tampon ne peut pas faire
    ///   au-delà de 8192 px sur simulateur, 16384 sur l'appareil. Un bloc plus
    ///   haut perdait donc **les deux** — et d'autant plus vite que le lecteur
    ///   grossit son texte, c'est-à-dire exactement quand il a besoin de voir
    ///   ce qu'il a désigné.
    ///
    ///   Les attributs, eux, n'ont pas de tampon et pas de plafond. Ils coûtent
    ///   une remise en page à chaque changement de sélection — c'est pour ça
    ///   qu'on ne les emploie pas partout — mais désigner un verset est un
    ///   geste rare et délibéré. **Perdre un peu de vitesse vaut mieux que
    ///   perdre la désignation.**
    public static func flowingText(
        verses: [Verse],
        theme: ONTTheme,
        highlight: (Int) -> Color?,
        designation: Set<Int>? = nil
    ) -> Text {
        ONTBalises.instant("composition-debut")
        defer { ONTBalises.instant("composition-fin") }
        let type = theme.type
        var sortie = Text("")

        for verse in verses {
            // Le numéro **à part**, et c'est ce qui permet de l'épargner.
            //
            // Il est en exposant ; le pointillé de désignation, tracé sous la
            // ligne, ne le rejoint donc jamais et fait un décroché à chaque
            // début de verset. Le mode blocs l'évitait depuis toujours en ne
            // soulignant que le corps — la prose, elle, soulignait tout.
            //
            // Comme une marque ne se pose que sur un `Text` entier, il faut
            // que le numéro en soit un. `ONTProseRenderer` saute alors les
            // fragments qui la portent.
            var numero = AttributedString("\(verse.n)\u{00A0}")
            numero.font = type.verseNumber.font
            // Le sol sous le numéro n'est pas la page quand le verset est
            // marqué : `highlight` le dit déjà, il suffisait de l'écouter.
            numero.foregroundColor = highlight(verse.n) == nil
                ? type.verseNumber.color
                : ONTColors.accentSurSurlignage(theme.mode)
            numero.baselineOffset = type.verseBaselineOffset

            // Une espace pleine entre deux versets, jamais un retour à la
            // ligne : c'est toute la différence entre les deux modes.
            // Le corps seul reçoit la césure — jamais le numéro, qui est en
            // exposant et n'a rien à couper.
            var corps = compose(verse.nodes, theme: theme)
                .cesuree(theme.preferences.hyphenation)
            corps += run(" ", type.corpus)

            if let fond = highlight(verse.n) {
                numero.backgroundColor = fond
                corps.backgroundColor = fond
            }
            if let cible = verseURL(verse.n) {
                poserLeLien(cible, sur: &numero)
                poserLeLien(cible, sur: &corps)
            }
            // Le voile et le pointillé, posés en attributs faute de tampon.
            if let designation {
                if designation.contains(verse.n) {
                    // Le corps seul : le numéro est en exposant, et son
                    // soulignement flotterait au-dessus de celui de la ligne.
                    corps.underlineStyle = Text.LineStyle(
                        pattern: .dot,
                        color: ONTColors.accent(theme.mode).opacity(0.8)
                    )
                } else {
                    // Baisser l'encre, jamais le fond : un surlignage posé par
                    // le lecteur doit rester visible sous le voile.
                    let voile = ONTColors.dimmedOpacity
                    numero.foregroundColor = (numero.foregroundColor ?? type.corpus.color)
                        .opacity(voile)
                    corps.foregroundColor = (corps.foregroundColor ?? type.corpus.color)
                        .opacity(voile)
                }
            }

            sortie = sortie
                + Text(numero)
                    .customAttribute(ONTVerseAttribute(n: verse.n))
                    .customAttribute(ONTNumeroDeVerset())
                + Text(corps).customAttribute(ONTVerseAttribute(n: verse.n))
        }
        return sortie
    }

    /// Le corps d'un verset en prose continue, tel qu'il est réellement rendu.
    ///
    /// Ouvert aux épreuves parce que c'est **la seule** représentation où l'on
    /// peut vérifier ce que porte chaque caractère : `flowingText` rend un
    /// `Text`, qui ne s'inspecte pas. Un défaut de zone tactile ne se voit ni à
    /// la compilation ni dans le rendu — seulement ici.
    public static func corpsEnProse(_ verse: Verse, theme: ONTTheme) -> AttributedString {
        var corps = compose(verse.nodes, theme: theme)
        corps += run(" ", theme.type.corpus)
        if let cible = verseURL(verse.n) {
            poserLeLien(cible, sur: &corps)
        }
        return corps
    }

    /// Pose un lien partout où il n'y en a pas déjà.
    ///
    /// Les plages sont relevées **avant** d'écrire. Poser un lien fusionne des
    /// runs voisins, donc parcourir `runs` en modifiant la chaîne qu'on
    /// parcourt travaille sur des plages que l'écriture précédente a déjà
    /// invalidées — une faute qui ne se voit que sur certains versets, ceux
    /// dont le balisage produit assez de runs pour que la fusion décale tout.
    private static func poserLeLien(_ cible: URL, sur chaine: inout AttributedString) {
        let plages = chaine.runs.filter { $0.attributes.link == nil }.map(\.range)
        for plage in plages {
            chaine[plage].link = cible
        }
    }

    /// Ce qu'un lecteur d'écran doit prononcer pour une suite de versets.
    ///
    /// ## Pourquoi ça ne va pas de soi
    ///
    /// En lecture suivie, une section entière est un seul `Text` dont chaque
    /// fragment porte un lien — le renvoi qui rend le verset touchable. SwiftUI
    /// expose donc un **élément par fragment** : quatre-vingt-quinze pour un
    /// chapitre, relevés sur Bereshit 11, annoncés « lien » et coupés au milieu
    /// des phrases. « unifiés (devarim ahadim / … ) [ » est un énoncé complet
    /// pour VoiceOver, et ne veut rien dire pour personne.
    ///
    /// Le texte n'était donc pas muet, il était haché. On rend ici une phrase
    /// continue, où les numéros de verset sont **dits** plutôt que laissés en
    /// exposant que rien ne prononce.
    ///
    /// On compose avec le thème du lecteur, gloses et hébreu compris s'ils sont
    /// allumés : ce qui se lit à l'oreille doit être ce qui s'affiche à l'œil,
    /// sinon éteindre une glose ne l'éteindrait que pour les voyants.
    public static func aLireAVoixHaute(verses: [Verse], theme: ONTTheme) -> String {
        verses
            // Les **nœuds**, et non `compose(verse:)` : celui-là préfixe déjà
            // le numéro en exposant, et on l'entendrait deux fois.
            .map { String(localized: "Verset \($0.n). ") + String(compose($0.nodes, theme: theme).characters) }
            .joined(separator: " ")
    }

    /// Compose le corps seul — ce qu'on partage ou ce qu'on met en exergue.
    public static func composeBare(
        _ nodes: [Inline],
        theme: ONTTheme,
        ink: Color? = nil
    ) -> AttributedString {
        var bare = theme
        bare.preferences.showGloss = false
        bare.preferences.showLevel3 = false

        var output = compose(nodes, theme: bare)
        if let ink {
            output.foregroundColor = ink
        }
        return output
    }

    private static func run(_ text: String, _ style: ONTTextStyle) -> AttributedString {
        var run = AttributedString(DoubledConsonant.displayed(text))
        run.font = style.font
        run.foregroundColor = style.color
        return run
    }

    private static func append(
        _ nodes: [Inline],
        to output: inout AttributedString,
        type: ONTTypography,
        inGloss: Bool,
        fond: ONTTextStyle? = nil
    ) {
        // La fonte que prend ce qui porte un rôle — terme, Shem, renvoi. La
        // glose d'abord, parce qu'une glose dans un intertitre reste une
        // glose ; le fond ensuite ; sinon rien, et le rôle garde la sienne.
        let fonteDuContexte: Font? = inGloss ? type.gloss.font : fond?.font
        // Un mot hébreu ne prend ni la fonte de la glose ni celle du fond,
        // mais **la sienne à leur taille** : Literata italique, comme dans le
        // corps. Prendre la fonte de l'intertitre le rendait droit, dans la
        // coupe du titre ; celle de la glose, droit dans la fonte du corps
        // (Gloire, 23/12/26 : un intraduisible est toujours en Literata,
        // quel que soit le bloc). Dans une glose, la taille est celle de la
        // translittération, comme sur Android (#705). Un renvoi, lui, est un
        // mot français : il suit la glose ou le fond.
        let hebrewWordFont: Font? = inGloss ? type.translit.font : fond?.termFont
        for node in nodes {
            switch node {
            case .text(let value):
                output += run(value, inGloss ? type.gloss : (fond ?? type.corpus))

            case .term(let value, let lemma):
                var style = type.term
                if let fonte = hebrewWordFont { style.font = fonte }
                var piece = run(value, style)
                piece.link = termURL(lemma)
                // La marque que le rendu de survol lit — voir `MarqueDeTerme`.
                piece[MarqueDeTerme.self] = true
                output += piece

            case .shem(let value, let lemma):
                var style = type.shem
                if let fonte = hebrewWordFont { style.font = fonte }
                var piece = run(value, style)
                piece.link = shemURL(lemma)
                piece[MarqueDeTerme.self] = true
                output += piece

            case .renvoi(let value, let cible):
                var style = type.renvoi
                if let fonte = fonteDuContexte { style.font = fonte }
                var piece = run(value, style)
                piece.link = renvoiURL(cible)
                piece[MarqueDeTerme.self] = true
                output += piece

            case .reference(let value, let livre, _, let chapitre, let portee, let cible, let usfm):
                // **L'ambre du renvoi, et le pointillé de la désignation.**
                //
                // Arbitré à l'écran, les trois candidats côte à côte dans le
                // vrai thème et la vraie fonte.
                //
                // *L'ambre seule* confondait la référence avec le renvoi de
                // chuqqah, et le volume décidait : 1 182 références contre
                // aucun renvoi publié aujourd'hui — l'ambre serait devenue la
                // couleur de la référence, et le renvoi aurait été noyé dans
                // sa propre teinte en arrivant.
                //
                // *Le pointillé seul*, à l'encre du corps, passait sous les
                // jambages du « B » et du « 4 » et se lisait comme un défaut
                // de rendu. Et sans couleur, rien ne disait qu'il répond.
                //
                // *Une cinquième teinte* a été écartée par mesure, pas par
                // goût : il aurait fallu la tenir à ΔE 25 des quatre autres,
                // et l'auteur lit à moins d'un dixième d'acuité. Les petites
                // capitales aussi — les tables OpenType des vingt fontes du
                // projet disent que Newsreader et Jost n'ont pas de `smcp`, et
                // le lecteur choisit sa fonte : une distinction qui dépend de
                // son réglage n'est pas une distinction.
                //
                // Reste que les deux marques disent chacune une moitié :
                // l'ambre, « ceci mène ailleurs dans le corpus » ; le
                // pointillé, « et c'est une désignation de verset ». Ce second
                // signe existait déjà — c'est celui que le lecteur trace en
                // désignant un verset pour le partager. Même sens, autre agent.
                var style = type.renvoi
                if let fonte = fonteDuContexte { style.font = fonte }
                var piece = run(value, style)
                piece.underlineStyle = Text.LineStyle(pattern: .dot)
                piece.link = referenceURL(
                    cible: cible, livre: livre, usfm: usfm, chapitre: chapitre, portee: portee)
                piece[MarqueDeTerme.self] = true
                output += piece

            case .hebrew(let value):
                output += hebrewRun(value, style: inGloss ? type.hebrewSmall : type.hebrew)

            case .translit(let translit, let hebrew, let cible, let trailing):
                output += run("(", type.apparatus)
                var latine = run(translit, type.translit)
                // **Seule la part latine se touche, et seulement si elle
                // ouvre.** L'hébreu reste hors du lien : il se compose en RTL,
                // et un lien qui traverse la barre oblique donnerait une zone
                // tactile à cheval sur deux directions d'écriture.
                //
                // **Ce qui ouvre prend la couleur de sa destination** — l'or
                // d'un intraduisible, le bordeaux d'un Shem —, ce qui n'ouvre
                // pas garde le gris de l'apparat.
                //
                // Le premier jet laissait tout en gris, au motif que le niveau
                // 3 est une note du texte et non un intraduisible du corps :
                // le dorer ferait de la moitié des parenthèses un second
                // corps. Le raisonnement tenait sur la hiérarchie et ratait le
                // lecteur — 829 translittérations sur 2086 répondent, 1257 non,
                // et rien ne les distinguait. Un mot qui répond sans le dire
                // demande d'essayer sur chacun pour savoir sur lequel essayer.
                //
                // Arbitré à l'écran, les deux rendus côte à côte : c'est le
                // même code de couleur que le corps, et il dit la même chose —
                // « ceci ouvre, et voilà quoi ». Deux teintes de plus dans
                // l'apparat, pas une hiérarchie de plus.
                if let cible {
                    switch cible {
                    case .term(let lemma):
                        latine.link = termURL(lemma)
                        latine.foregroundColor = type.term.color
                    case .shem(let lemma):
                        latine.link = shemURL(lemma)
                        latine.foregroundColor = type.shem.color
                    }
                    latine[MarqueDeTerme.self] = true
                }
                output += latine
                output += run(" / ", type.apparatus)
                output += hebrewRun(hebrew, style: type.hebrewSmall)
                output += trailingPart(trailing, type: type)
                output += run(")", type.apparatus)

            case .gloss(let children):
                output += run("[", type.apparatus)
                append(children, to: &output, type: type, inGloss: true, fond: fond)
                output += run("]", type.apparatus)

            case .accentuation(let children):
                // Aucun lien, délibérément : une accentuation n'a pas de
                // fiche de lexique, et un mot qui répond au doigt sans rien
                // avoir à dire est pire qu'un mot qui ne répond pas.
                var marque = AttributedString()
                append(children, to: &marque, type: type, inGloss: inGloss, fond: fond)
                for piece in marque.runs where piece.attributes.link == nil {
                    marque[piece.range].foregroundColor = ONTColors.accentuation(type.theme)
                    if let font = marque[piece.range].font {
                        marque[piece.range].font = font.weight(.semibold)
                    }
                }
                output += marque

            case .emphasis(let children):
                var nested = AttributedString()
                append(children, to: &nested, type: type, inGloss: inGloss, fond: fond)
                // L'italique se pose par-dessus, sans écraser la fonte
                // hébraïque que les enfants ont pu poser.
                for piece in nested.runs where piece.attributes.link == nil {
                    if let font = nested[piece.range].font {
                        nested[piece.range].font = font.italic()
                    }
                }
                output += nested

            case .link(let children, let href):
                // **L'adresse était jetée ici**, et les renvois n'étaient donc
                // touchables nulle part. Une glose qui écrit « déjà posé en
                // *Bereshit* 9:27 » désigne une unité que le lecteur ne peut
                // pas trouver seul : la numérotation ONT repart de 1 à chaque
                // unité, et 9:27 est le dixième verset de la neuvième.
                //
                // Le pipeline a fait le calcul et l'a mis dans le lien. Il
                // suffit de le porter jusqu'à l'attribut, et `RootView` le
                // rattrape déjà : `openURL` passe par le routeur, qui
                // reconnaît le domaine du site et ouvre l'unité au verset —
                // sans jamais sortir vers Safari.
                var lie = AttributedString()
                append(children, to: &lie, type: type, inGloss: inGloss, fond: fond)
                if let url = URL(string: href) {
                    lie.link = url
                    // Le renvoi se distingue du corps sans crier : la couleur
                    // de l'accentuation, pas l'or — l'or promet une fiche, et
                    // un renvoi n'en est pas une.
                    lie.foregroundColor = ONTColors.accentuation(type.theme)
                    lie.underlineStyle = .single
                }
                output += lie

            case .lineBreak:
                output += AttributedString("\n")
            }
        }
    }

    /// Ce qui suit l'hébreu dans une parenthèse de niveau 3, à la voix de
    /// l'apparat : ni l'encre ni la taille du corps, qu'elle interrompt.
    private static func trailingPart(_ nodes: [Inline], type: ONTTypography) -> AttributedString {
        var output = AttributedString()
        for node in nodes {
            switch node {
            case .text(let value):
                output += run(value, type.apparatus)
            case .emphasis(let children):
                output += run(children.plainText(gloss: true, level3: true), type.translit)
            default:
                append([node], to: &output, type: type, inGloss: true)
            }
        }
        return output
    }

    /// Une séquence hébraïque, isolée du texte latin qui l'entoure.
    ///
    /// Les marques d'isolation Unicode (FSI … PDI) empêchent l'algorithme bidi
    /// d'emporter la ponctuation française voisine dans le sens
    /// droite-à-gauche — sans elles, une parenthèse fermante saute de l'autre
    /// côté du mot.
    private static func hebrewRun(_ value: String, style: ONTTextStyle) -> AttributedString {
        run("\u{2068}\(value)\u{2069}", style)
    }
}

// MARK: - Préparation de l'arbre

extension [Inline] {
    /// Retire les niveaux éteints, puis resserre les blancs qu'ils laissent.
    ///
    /// Sans ce nettoyage, éteindre les gloses laisse « se laissa voir    par
    /// lui ». Les données restent fidèles à la source ; c'est l'affichage qui
    /// recolle.
    func prepared(showGloss: Bool, showLevel3: Bool) -> [Inline] {
        var kept: [Inline] = []

        for node in self {
            switch node {
            case .gloss(let children):
                guard showGloss else { continue }
                kept.append(.gloss(children.prepared(showGloss: showGloss, showLevel3: showLevel3)))
            case .translit where !showLevel3:
                continue
            case .hebrew where !showLevel3:
                continue
            case .emphasis(let children):
                kept.append(
                    .emphasis(children.prepared(showGloss: showGloss, showLevel3: showLevel3))
                )
            case .accentuation(let children):
                // Une accentuation survit à l'extinction des niveaux : elle
                // appartient au corps, pas à l'appareil critique. Mais ses
                // enfants sont nettoyés — il peut contenir une glose.
                kept.append(
                    .accentuation(children.prepared(showGloss: showGloss, showLevel3: showLevel3))
                )
            case .link(let children, let href):
                kept.append(
                    .link(
                        children.prepared(showGloss: showGloss, showLevel3: showLevel3),
                        href: href
                    )
                )
            default:
                kept.append(node)
            }
        }

        // Seulement dans un texte annoté : celui qui ne l'est pas a ses
        // retours pour lui-même, et les garde.
        if !showGloss, contains(where: \.isAnnotation) { kept = kept.joiningInterruptedSentences() }

        let recolle = kept.mergingText()
        return (showLevel3 ? recolle : recolle.droppingEmptyParentheses()).tighteningWhitespace()
    }

    /// **Sans les gloses, on ne va à la ligne qu'entre deux phrases** (Gloire,
    /// 30/12/26, #1101).
    ///
    /// Une ligne du vault est une ligne à l'écran : avec les gloses, le retour
    /// aère un texte dense ; sans elles, il coupait 1:27 en trois. Une phrase
    /// finie garde ses retours, une parole s'ouvre à la ligne, l'hébreu tient
    /// la sienne ; partout ailleurs la phrase continue, et le retour devient
    /// une espace.
    func joiningInterruptedSentences() -> [Inline] {
        var output: [Inline] = []
        var index = startIndex
        while index < endIndex {
            let gap = self[index...].prefix { $0.isLineBreak || $0.isBlank }
            guard gap.contains(where: \.isLineBreak) else {
                output.append(self[index])
                index += 1
                continue
            }
            output += gap.standing(between: output.last?.edgeText, and: self[gap.endIndex...].first?.edgeText)
            index = gap.endIndex
        }
        return output
    }

    /// **Une parenthèse que le retrait a vidée part avec lui.**
    ///
    /// Le vault écrit « basar (בָּשָׂר) » : les parenthèses sont du texte, l'hébreu
    /// un nœud. Niveau 3 éteint, le nœud partait et les parenthèses restaient —
    /// « basar () », dans les ḥuqqot comme dans les introductions des livres
    /// (Gloire, 16/12/26). Le texte du vault est juste ; c'est l'affichage qui
    /// recolle. Seulement quand le niveau 3 est éteint : c'est le seul cas où un
    /// retrait peut vider une parenthèse.
    func droppingEmptyParentheses() -> [Inline] {
        map { node in
            guard case .text(let value) = node else { return node }
            return .text(
                value.replacingOccurrences(of: #"\s*\(\s*\)"#, with: "", options: .regularExpression))
        }
    }

    /// Fusionne les nœuds de texte devenus voisins après un retrait.
    func mergingText() -> [Inline] {
        reduce(into: [Inline]()) { output, node in
            if case .text(let value) = node, case .text(let previous) = output.last {
                output[output.count - 1] = .text(previous + value)
            } else {
                output.append(node)
            }
        }
    }

    /// Resserre les espaces, en respectant la typographie française.
    ///
    /// On rabat les blancs multiples et l'espace devant `, . …` — mais **pas**
    /// celui qui précède `: ; ! ?` ni le guillemet fermant, que le français
    /// exige et que le texte source porte déjà correctement.
    func tighteningWhitespace() -> [Inline] {
        var output = map { node -> Inline in
            guard case .text(let value) = node else { return node }
            var tightened = value.replacingOccurrences(
                of: " {2,}",
                with: " ",
                options: .regularExpression
            )
            tightened = tightened.replacingOccurrences(
                of: " +([,.\u{2026}])",
                with: "$1",
                options: .regularExpression
            )
            return .text(tightened)
        }

        // **Un texte ne commence ni ne finit par une ligne vide.**
        //
        // Une citation numérotée peut s'ouvrir sur sa ligne d'hébreu : « ⁶³ » + hébreu
        // + deux retours + la phrase française. Quand le niveau 3 est masqué,
        // `prepared` retire l'hébreu et laisse ses retours : le numéro restait
        // seul sur sa ligne, loin de la phrase. Gloire, le 10 décembre 2026 :
        // « je veux que le numéro de verset soit à côté, pas loin comme il
        // l'est ». Les retours de tête et de queue n'ont rien à séparer — les
        // blocs ont déjà leur espace entre eux.
        while case .lineBreak? = output.first { output.removeFirst() }
        while case .lineBreak? = output.last { output.removeLast() }
        if case .text(let first) = output.first {
            let trimmed = String(first.drop { $0 == " " })
            if trimmed.isEmpty { output.removeFirst() } else { output[0] = .text(trimmed) }
        }
        return output
    }
}

extension ArraySlice<Inline> {
    /// Ce qui reste de ces retours entre deux textes.
    fileprivate func standing(between before: String?, and after: String?) -> [Inline] {
        let closing: Set<Character> = ["»", "”", "’", ")", "]", "\""]
        guard let last = before?.last(where: { !$0.isWhitespace && !closing.contains($0) }),
              let first = after?.first(where: { !$0.isWhitespace }), !".!?…".contains(last)
        else { return Array(self) }
        return "«“".contains(first) ? [.lineBreak] : [.text(" ")]
    }
}

extension Inline {
    fileprivate var isAnnotation: Bool {
        switch self {
        case .gloss, .translit: true
        default: false
        }
    }

    fileprivate var isLineBreak: Bool { if case .lineBreak = self { true } else { false } }

    fileprivate var isBlank: Bool {
        if case .text(let value) = self { value.allSatisfy(\.isWhitespace) } else { false }
    }

    /// Le texte que ce nœud montre au bord d'un retour ; `nil` pour l'hébreu,
    /// qui tient sa ligne.
    fileprivate var edgeText: String? {
        switch self {
        case .lineBreak, .hebrew, .gloss: nil
        case .translit(let value, _, _, _): value
        default: [self].plainText()
        }
    }
}
