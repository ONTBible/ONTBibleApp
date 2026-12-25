import Foundation

/// Une entrée de l'index de recherche, telle que le pipeline l'émet.
public struct SearchRecord: Sendable, Hashable {
    public enum Kind: String, Sendable {
        case verse, heading, prose
    }

    public let b: String
    public let c: String
    public let v: Int
    public let k: Kind
    /// Le corps de la traduction, plié.
    public let t: String
    /// Les gloses seules, pliées.
    public let g: String
    /// L'hébreu dénudé de son niqqud et de ses te'amim.
    public let h: String
    /// Les lemmes d'intraduisibles présents.
    public let l: [String]
    /// Le corps tel qu'il s'affiche, pour l'extrait.
    public let x: String

    /// Initialiseur public — l'init mémberwise synthétisé reste interne, et
    /// les tests comme les doublures ont besoin de fabriquer des entrées.
    public init(
        b: String, c: String, v: Int, k: Kind,
        t: String, g: String, h: String, l: [String], x: String
    ) {
        self.b = b; self.c = c; self.v = v; self.k = k
        // **Les contractions s'appliquent ici, à la lecture, et pas dans le
        // pipeline.** L'index arrive aux apps déjà installées par le corpus
        // publié : plié avec les contractions, il ne répondrait plus à leur
        // requête, pliée sans (« theologie » contre « teologie », zéro
        // résultat, sans message). Le pipeline garde donc l'ancien repli, et
        // l'app qui connaît les contractions les pose sur ce qu'elle lit.
        // Elles sont idempotentes : un index déjà contracté ne bouge pas.
        self.t = SearchEngine.contracted(t); self.g = SearchEngine.contracted(g)
        self.h = h; self.l = l; self.x = x
    }

    public var bookId: String { b }
    public var chapterId: String { c }
    public var verse: Int? { v == 0 ? nil : v }
}

// `SearchFile` vivait ici — une enveloppe de fichier, pas un concept de l'ONT.

/// Où chercher — les niveaux du texte, en question de recherche.
///
/// « Où le texte dit-il **chesed** » et « où l'explique-t-on » sont deux
/// questions distinctes (§2.1), et l'une ne doit pas noyer l'autre.
public enum SearchScope: String, CaseIterable, Sendable {
    case body = "Dans le texte"  // ne se traduit pas : identifiant, le libellé est `label`
    case gloss = "Dans les gloses"  // ne se traduit pas : identifiant, le libellé est `label`
    case all = "Partout"  // ne se traduit pas : identifiant, le libellé est `label`

    /// Le libellé affiché, dans la langue du lecteur.
    public var label: String {
        switch self {
        case .body: String(localized: "Dans le texte")
        case .gloss: String(localized: "Dans les gloses")
        case .all: String(localized: "Partout")
        }
    }
}

public struct SearchHit: Identifiable, Hashable, Sendable {
    public let record: SearchRecord
    /// Là où la correspondance a été trouvée.
    public let level: Occurrence.Level
    public let score: Int
    /// L'extrait, avec la plage à mettre en évidence.
    public let snippet: String
    public let range: Range<String.Index>?

    /// L'identité d'un résultat.
    ///
    /// **Le rang du verset ne suffit pas à distinguer deux enregistrements.**
    /// Les intertitres portent tous `v = 0` : `bereshit-15` en compte quatre,
    /// dont deux contiennent « alliance ». Sans le texte, deux résultats bien
    /// distincts partageaient le même identifiant.
    ///
    /// Ce que ça produisait diffère selon la plateforme, et c'est ce qui l'a
    /// rendu invisible ici : **Compose lève** — `Key was already used` —, là où
    /// SwiftUI écrit un avertissement en console et continue. Un `ForEach` aux
    /// identifiants doublés peut alors réutiliser la mauvaise vue ou garder
    /// l'état d'une ligne sur une autre : ça ne ressemble pas à une panne, ça
    /// ressemble à un résultat qui clignote.
    ///
    /// Le texte plié plutôt qu'un rang d'itération : il est **stable d'une
    /// recherche à l'autre**, là où un compteur dépendrait de l'ordre de
    /// parcours. Un identifiant qui change entre deux rendus de la même
    /// requête défait les animations qu'il sert à tenir.
    public var id: String {
        "\(record.c)-\(record.v)-\(level.rawValue)-\(record.t)"
    }
}

/// Le moteur de recherche.
///
/// Volontairement sans index inversé : à l'échelle du corpus — quelques
/// dizaines de milliers d'entrées une fois les 70 slots rédigés — un balayage
/// de sous-chaînes sur des chaînes déjà pliées prend quelques millisecondes.
/// Un index inversé ajouterait de la complexité sans gain mesurable, et
/// interdirait la recherche par sous-chaîne au milieu d'un mot, qui est
/// précisément ce qu'on veut pour l'hébreu et les formes construites.
public enum SearchEngine {
    /// Plie une chaîne latine pour la comparaison.
    ///
    /// Doit rester **identique** au `fold` du pipeline, sinon l'index et la
    /// requête ne se rencontrent jamais.
    public static func fold(_ input: String) -> String {
        let base = input
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            // Les demi-anneaux tombent, comme dans le pipeline : ʾ et ʿ sont
            // des caractères, que le repli des accents laisse — « malakhi » ne
            // trouvait pas *Malʾakhi* (Gloire, 16/12/26). L'apostrophe reste :
            // le français élide.
            .replacingOccurrences(of: "\u{02BE}", with: "")
            .replacingOccurrences(of: "\u{02BF}", with: "")
            // Le schwa est une lettre, pas un accent : le repli des accents le
            // laisse. La translittération du 21/12/26 l'écrit (*bə-řéʾshīth*),
            // et taper « bereshith » doit la trouver. ə vaut e.
            .replacingOccurrences(of: "ə", with: "e")
            // Le sigma final est un sigma : « λογος » doit trouver *λόγος*
            // tapé avec ς ou σ. Même règle chez Android et sur le site (#1063).
            .replacingOccurrences(of: "ς", with: "σ")
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "ʼ", with: "'")
            .replacingOccurrences(
                of: "\\s+",
                with: " ",
                options: .regularExpression
            )
            .trimmingCharacters(in: .whitespaces)
        return contracted(base)
    }

    /// Le texte, après les deux contractions de `contractions`.
    public static func contracted(_ input: String) -> String {
        let characters = Array(input)
        return String(contractions(characters).map { kept in
            let character = characters[kept.source]
            // Le sigma final est un sigma : « λογοσ » trouve *λόγος*. Ici et
            // non dans `fold`, comme les contractions : le texte lu passe
            // aussi par `contracted` (`SearchRecord.init`). Même règle que
            // `contracter` en Rust et que son jumeau Kotlin (#1063).
            return character == "ς" ? "σ" : character
        })
    }

    /// **Les contractions de la graphie du 21/12/26** : le tiret entre deux
    /// lettres tombe, « th » vaut « t », et « ch » vaut « h ».
    ///
    /// La translittération écrit désormais *bə-řéʾshīth* : sans elles,
    /// « bereshit » ne trouvait plus le texte (Vault, 23/12/26 : 360
    /// « be-reshith », 0 « bereshit »). Le pipeline ne les applique pas : voir
    /// `SearchRecord.init`. Le français y passe aussi
    /// (« peut-être » → « peutetre », « théologie » → « teologie ») sans rien
    /// perdre : texte et requête se plient de la même façon.
    ///
    /// Rend, pour chaque caractère gardé, la première et la dernière position
    /// d'origine qu'il couvre, pour que `rangeOfMatch` reporte le surlignage
    /// sur le « th » entier et non sur son seul « t ».
    static func contractions(_ characters: [Character]) -> [Contraction] {
        var kept: [Contraction] = []
        for (position, character) in characters.enumerated() {
            let isJoiningHyphen = character == "-"
                && position > 0 && characters[position - 1].isLetter
                && position + 1 < characters.count && characters[position + 1].isLetter
            if isJoiningHyphen { continue }
            if character == "h" {
                // Le h se fond dans ce qui le précède, de proche en proche :
                // « ch » vaut « h » (c'est ainsi qu'on tape ḥ, qui se plie en
                // h : « ruach » pour *ruaḥ*, Webapp, 23/12/26), et « th » vaut
                // « t ». En un seul passage, pour que la contraction soit
                // idempotente : « tch » donne « t », jamais « th ».
                var entry = Contraction(source: position, first: position, last: position)
                var absorbed = false
                while let previous = kept.last {
                    let before = characters[previous.source]
                    if before == "c" {
                        entry.first = previous.first
                        kept.removeLast()
                        continue
                    }
                    if before == "t" {
                        kept[kept.count - 1].last = entry.last
                        absorbed = true
                    }
                    break
                }
                if !absorbed { kept.append(entry) }
                continue
            }
            kept.append(Contraction(source: position, first: position, last: position))
        }
        return kept
    }

    /// Un caractère gardé par les contractions : d'où il vient, et l'étendue
    /// d'origine qu'il couvre.
    struct Contraction {
        var source: Int
        var first: Int
        var last: Int
    }

    /// **Le repli d'une requête** : celui du texte, plus le retrait des
    /// apostrophes qui ne sont pas une élision française.
    ///
    /// Le clavier tape une apostrophe devant un mot hébreu (« 'Ĕlohīm ») là où
    /// le texte porte un demi-anneau (*ʾĔlōhīm*), que le repli retire : la
    /// requête gardait son apostrophe, le texte l'avait perdue, et rien ne se
    /// rencontrait (Gloire, capture du 21/12/26). Le texte, lui, ne change
    /// pas — `rangeOfMatch` le replie caractère par caractère, et une règle
    /// qui dépend du mot précédent ne s'y applique pas.
    ///
    /// Une apostrophe reste quand elle suit une élision au début du mot
    /// (« l'arbre », « qu'il », « aujourd'hui ») ; partout ailleurs elle tombe
    /// (« 'elohim » → « elohim », « mal'akhi » → « malakhi »).
    public static func foldQuery(_ input: String) -> String {
        let plie = fold(input)
        var sortie = ""
        var debutDuMot = sortie.startIndex
        for caractere in plie {
            if caractere == " " {
                sortie.append(caractere)
                debutDuMot = sortie.endIndex
                continue
            }
            if caractere == "'" {
                let prefixe = String(sortie[debutDuMot...])
                if elisions.contains(prefixe) { sortie.append(caractere) }
                continue
            }
            sortie.append(caractere)
        }
        return sortie.trimmingCharacters(in: .whitespaces)
    }

    /// Ce qui s'élide en français devant une voyelle, en début de mot.
    static let elisions: Set<String> = [
        "l", "d", "j", "m", "n", "s", "t", "c", "qu",
        "jusqu", "lorsqu", "puisqu", "quoiqu", "presqu", "quelqu", "aujourd",
    ]

    /// Où la requête paraît dans un texte **non plié** — pour le surligner.
    ///
    /// Le repli change le nombre de caractères (ʾ disparaît), donc une
    /// position dans le texte plié ne vaut rien dans l'original. On plie
    /// caractère par caractère en gardant, pour chaque caractère plié, le
    /// caractère d'origine d'où il vient : la plage trouvée dans le plié se
    /// reporte exactement. Sans ça, « malakhi » trouvait *Malʾakhi* sans le
    /// surligner.
    public static func rangeOfMatch(_ query: String, in text: String) -> Range<String.Index>? {
        let needle = foldQuery(query)
        guard !needle.isEmpty else { return nil }
        var folded: [Character] = []
        var origins: [Range<String.Index>] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            let character = text[index]
            let piece = character.isWhitespace ? " " : fold(String(character))
            for foldedCharacter in piece {
                folded.append(foldedCharacter)
                origins.append(index..<next)
            }
            index = next
        }
        let kept = contractions(folded)
        origins = kept.map { origins[$0.first].lowerBound..<origins[$0.last].upperBound }
        folded = kept.map { folded[$0.source] }
        let target = Array(needle)
        guard target.count <= folded.count else { return nil }
        for start in 0...(folded.count - target.count)
        where Array(folded[start..<(start + target.count)]) == target {
            return origins[start].lowerBound..<origins[start + target.count - 1].upperBound
        }
        return nil
    }

    /// Dénude l'hébreu : consonnes seules, sans niqqud ni te'amim.
    ///
    /// C'est ce qui permet à une saisie au clavier hébreu ordinaire — sans
    /// voyelles, comme on écrit l'hébreu tous les jours — de rencontrer un
    /// texte biblique intégralement vocalisé. Sans ça, taper חסד ne trouverait
    /// jamais חֶסֶד.
    public static func stripHebrew(_ input: String) -> String {
        let punctuation: Set<Character> = ["־", "׀", "׃", "׆", "׳", "״"]
        let stripped = input.unicodeScalars.filter { scalar in
            !scalar.properties.isDiacritic
                && scalar.properties.generalCategory != .nonspacingMark
        }
        return String(String.UnicodeScalarView(stripped))
            .filter { !punctuation.contains($0) }
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    public static func isHebrew(_ input: String) -> Bool {
        input.unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) }
    }

    /// Cherche dans l'index.
    ///
    /// - Parameters:
    ///   - lemmas: les lemmes du glossaire, pour que taper « chesed » trouve
    ///     aussi les passages où le terme ne paraît qu'en hébreu.
    public static func search(
        _ query: String,
        in records: [SearchRecord],
        scope: SearchScope,
        lemmas: Set<String> = [],
        limit: Int = 300
    ) -> [SearchHit] {
        let raw = query.trimmingCharacters(in: .whitespaces)
        guard raw.count >= 2 else { return [] }

        // Une requête en écriture hébraïque se compare à la forme dénudée.
        let hebrewNeedle = isHebrew(raw) ? stripHebrew(raw) : nil
        let needle = foldQuery(raw)
        // Les identifiants de lemme s'écrivent sans contraction (« chesed »),
        // la requête en porte (« hesed ») : on compare par la contraction, et
        // l'on garde l'identifiant brut pour le chercher dans `record.l`.
        let lemmaNeedle = lemmas.contains(needle)
            ? needle
            : lemmas.first { contracted($0) == needle }

        var hits: [SearchHit] = []

        for record in records {
            if let hebrewNeedle {
                guard record.h.contains(hebrewNeedle) else { continue }
                hits.append(hit(record, level: .body, score: 500))
                continue
            }

            var matched = false

            if scope != .gloss, let found = record.t.range(of: needle) {
                // Un mot entier vaut mieux qu'un fragment, et un début de
                // verset mieux qu'un milieu.
                var score = 300
                if record.t.hasPrefix(needle) { score += 60 }
                if isWordBoundary(record.t, at: found) { score += 40 }
                if record.k == .heading { score += 30 }
                hits.append(hit(record, level: .body, score: score))
                matched = true
            }

            if scope != .body, record.g.contains(needle) {
                hits.append(hit(record, level: .gloss, score: 150))
                matched = true
            }

            // Le lemme rattrape les passages où le terme n'est qu'en hébreu.
            if !matched, let lemmaNeedle, record.l.contains(lemmaNeedle) {
                hits.append(hit(record, level: .body, score: 100))
            }
        }

        return Array(
            hits
                .sorted { left, right in
                    left.score == right.score
                        ? left.record.c < right.record.c
                        : left.score > right.score
                }
                .prefix(limit)
        )
    }

    private static func hit(
        _ record: SearchRecord,
        level: Occurrence.Level,
        score: Int
    ) -> SearchHit {
        SearchHit(record: record, level: level, score: score, snippet: record.x, range: nil)
    }

    /// Vrai si la correspondance commence et finit sur une frontière de mot.
    private static func isWordBoundary(_ text: String, at range: Range<String.Index>) -> Bool {
        let before = range.lowerBound == text.startIndex
            ? true
            : !text[text.index(before: range.lowerBound)].isLetter
        let after = range.upperBound == text.endIndex
            ? true
            : !text[range.upperBound].isLetter
        return before && after
    }
}
