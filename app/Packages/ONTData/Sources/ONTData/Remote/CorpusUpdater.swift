import CryptoKit
import Foundation
import ONTKit

/// La mise à jour du corpus par le réseau.
///
/// ## Pourquoi le corpus sort du bundle
///
/// Il y vit encore, et il y reste — mais il n'y est plus seul. Tant qu'il n'y
/// avait que lui, corriger un verset demandait une compilation, un envoi à
/// Apple, une revue, puis que chaque lecteur installe la mise à jour. Une faute
/// de frappe mettait des jours à disparaître, et davantage chez qui n'a pas
/// activé les mises à jour automatiques.
///
/// Publié sur `ontbible.com/corpus/`, il atteint les lecteurs en minutes.
///
/// ## Le bundle reste la base, et ce n'est pas de la prudence
///
/// Une installation neuve doit lire le corpus **avant** d'avoir vu le réseau —
/// dans un train, dans un avion, sur un forfait épuisé. Le bundle garantit ça.
/// Le disque ne fait que le recouvrir, fichier par fichier.
///
/// ## Ce qui est téléchargé est écrit sur l'appareil
///
/// Dans `Application Support`, et **pas** dans `Caches` : iOS purge le second
/// quand l'espace manque, et l'on perdrait le corpus au pire moment — hors
/// ligne, sans moyen de le reprendre.
///
/// Il en est exclu des sauvegardes : ces vingt méga sont retéléchargeables, ils
/// n'ont rien à faire dans l'iCloud du lecteur.
public actor CorpusUpdater {
    /// Le manifeste publié — le seul fichier à nom fixe, et le point d'entrée.
    struct Manifest: Decodable, Sendable {
        struct Entry: Decodable, Sendable, Equatable {
            let chemin: String
            let empreinte: String
            let octets: Int
        }

        /// Les fiches de Shem partagées — l'index sans corps, et une part de
        /// corps par lettre.
        ///
        /// **Une carte à part, et pas des clés de plus dans `fichiers`.** Une
        /// version installée avant elle décode le manifeste sans la voir —
        /// `JSONDecoder` ignore une clé que le type ne déclare pas — et continue
        /// de prendre `fichiers.shemot`, le fichier entier. Monter `schema`
        /// pour l'annoncer ferait refuser le manifeste **entier** à ces
        /// versions : plus aucune correction ne les atteindrait.
        struct Shemot: Decodable, Sendable, Equatable {
            let index: Entry
            let parts: [String: Entry]
            /// Les fiches traduites, une carte par langue — `languages.en`.
            ///
            /// **Facultative**, et c'est l'état d'aujourd'hui : le site ne la
            /// publie pas encore. Sans elle, les fiches s'ouvrent dans ce que
            /// le paquet embarque de la langue, en français sinon.
            let languages: [String: Language]?
        }

        /// Les titres traduits d'une langue et ses parts de corps.
        struct Language: Decodable, Sendable, Equatable {
            let index: Entry
            let parts: [String: Entry]
        }

        /// Les mots d'or traduits — `glossary.languages.en`.
        ///
        /// Le français n'y est pas : il reste `fichiers.glossaire`, entier.
        /// **Une carte à part et facultative**, pour la raison de `Shemot` :
        /// une version installée avant elle décode le manifeste sans la voir,
        /// et `schema` ne monte pas.
        struct Glossary: Decodable, Sendable, Equatable {
            let languages: [String: Language]?
        }

        let schema: Int
        let genere: String
        let fichiers: [String: Entry]
        let livres: [String: Entry]
        /// Absente d'un manifeste publié avant le partage des fiches.
        let shemot: Shemot?
        /// Absente tant que le site ne publie pas les mots d'or traduits.
        let glossary: Glossary?
        /// **Les lexiques des langues sources** — `lexiques.grc`, l'index et
        /// ses parts (#1063). Une carte à part et facultative, pour la raison
        /// de `Shemot` : une version installée avant elle ne la voit pas.
        ///
        /// Tout descend, quelle que soit la langue de l'interface : un mot grec
        /// est le même pour tous les lecteurs.
        let lexiques: [String: Language]?

        /// Tout ce qu'il désigne pour un lecteur de cette langue, sous la
        /// forme `nom local → entrée`.
        ///
        /// Les noms locaux sont ceux qu'attend le lecteur de disque, calqués
        /// sur ceux du bundle : `corpus.json`, `books/bereshit.json`. Le nom
        /// **publié**, lui, porte l'empreinte — c'est ce qui autorise un cache
        /// d'un an.
        ///
        /// **Seule la langue de l'interface descend** : chacune pèse autant
        /// que le français, et un lecteur n'en lit qu'une. Elle peut tenir en
        /// deux dossiers — une variante régionale, `en-GB`, et sa langue,
        /// `en` —, d'où la liste. Vide : le français seul.
        func tout(languages: [String]) -> [(local: String, entree: Entry)] {
            let noms = [
                "plan": "corpus.json",
                "quotidien": "daily.json",
                "glossaire": "glossary.json",
                "occurrences": "occurrences.json",
                // **Le nœud s'appelle `recherche`, le fichier `search.json`.**
                //
                // Le manifeste est écrit en français comme le reste du corpus ;
                // le nom du fichier vient du pipeline et date d'avant. Les
                // confondre ferait chercher un fichier qui n'existe pas, et le
                // bundle répondrait à sa place — sans que rien ne le dise.
                "recherche": "search.json",
                "shemot": "shemot.json",
            ]
            // **Le fichier entier ou les parts, jamais les deux.** Quand le
            // manifeste porte les parts, `fichiers.shemot` reste publié pour
            // les versions d'avant — le prendre aussi retéléchargerait
            // 2,25 Mo compressés à chaque fiche corrigée, le défaut même que
            // les parts réparent.
            let skipped: Set<String> = shemot == nil ? [] : ["shemot"]
            return fichiers.compactMap { cle, entree in
                skipped.contains(cle) ? nil : noms[cle].map { (local: $0, entree: entree) }
            } + livres.map { (local: "books/\($0.key).json", entree: $0.value) }  // ne se traduit pas : chemin de fichier
                + shemFiles + languages.flatMap(translationFiles)
                + languages.flatMap(glossaryTranslationFiles)
                + lexiconFiles
        }

        /// L'index et les parts de chaque lexique, sous leurs noms locaux —
        /// `lexiques/grc/index.json`, `lexiques/grc/ka_ke.json`. Un code de
        /// langue ou une clé de part qui sortiraient du dossier sont écartés.
        private var lexiconFiles: [(local: String, entree: Entry)] {
            (lexiques ?? [:]).sorted { $0.key < $1.key }.flatMap { language, published in
                guard ShemotShelf.isSafeLanguage(language) else { return [(local: String, entree: Entry)]() }
                return [(local: SourceLexiconShelf.indexPath(language), entree: published.index)]
                    + published.parts
                    .filter { ShemotShelf.isSafePartKey($0.key) }
                    .map { (local: SourceLexiconShelf.partPath(language, $0.key), entree: $0.value) }
            }
        }

        /// L'index et les parts des mots d'or d'une langue, sous leurs noms
        /// locaux — `glossary/en/index.json`, `glossary/en/b.json`. Rien si le
        /// manifeste ne la porte pas, ou si son code ou une clé de part
        /// sortiraient du dossier.
        private func glossaryTranslationFiles(_ language: String) -> [(local: String, entree: Entry)] {
            guard ShemotShelf.isSafeLanguage(language),
                  let published = glossary?.languages?[language]
            else { return [] }
            return [(local: GlossaryTranslationShelf.indexPath(language), entree: published.index)]
                + published.parts
                .filter { ShemotShelf.isSafePartKey($0.key) }
                .map { (local: GlossaryTranslationShelf.partPath(language, $0.key), entree: $0.value) }
        }

        /// L'index et les parts d'une langue, sous leurs noms locaux —
        /// `shemot/en/index.json`, `shemot/en/a.json`. Rien si le manifeste ne
        /// la porte pas, ou si son code ou une clé de part sortiraient du
        /// dossier.
        private func translationFiles(_ language: String) -> [(local: String, entree: Entry)] {
            guard ShemotShelf.isSafeLanguage(language),
                  let published = shemot?.languages?[language]
            else { return [] }
            return [(local: ShemotShelf.translationIndexPath(language), entree: published.index)]
                + published.parts
                .filter { ShemotShelf.isSafePartKey($0.key) }
                .map { (local: ShemotShelf.translationPartPath(language, $0.key), entree: $0.value) }
        }

        /// L'index et les parts, sous leurs noms locaux — `shemot/index.json`,
        /// `shemot/a.json`.
        ///
        /// Une clé de part qui ne nommerait pas un simple fichier — `../x`,
        /// `a/b` — est écartée : elle écrirait hors du dossier `shemot/`.
        private var shemFiles: [(local: String, entree: Entry)] {
            guard let shemot else { return [] }
            return [(local: ShemotShelf.indexPath, entree: shemot.index)]
                + shemot.parts
                .filter { ShemotShelf.isSafePartKey($0.key) }
                .map { (local: ShemotShelf.partPath($0.key), entree: $0.value) }
        }
    }

    public enum Failure: LocalizedError {
        case unsupportedSchema(Int)

        public var errorDescription: String? {
            switch self {
            case .unsupportedSchema(let version):
                // Un manifeste plus récent que cette version de l'app décrit
                // peut-être des fichiers qu'elle ne saurait pas lire. Mieux
                // vaut ne rien faire et continuer sur le bundle que d'écrire
                // sur le disque quelque chose d'illisible.
                "Manifeste de corpus non pris en charge, version \(version)"  // ne se traduit pas : diagnostic interne
            }
        }
    }

    /// La version du manifeste que ce code sait lire.
    ///
    /// **2 depuis 1.0.3**, où l'accentuation a changé de nom sur le fil. Ce
    /// numéro est ce qui protège les versions antérieures : elles refusent le
    /// manifeste entier et gardent leur corpus embarqué, au lieu de lever sur
    /// un nœud qu'elles ne connaissent pas.
    static let schema = 2

    private let origine: URL
    private let dossier: URL
    private let session: URLSession
    /// Les dossiers de fiches traduites à télécharger — voir
    /// `ShemotLanguage.chain` ; vide : le français seul.
    let languages: [String]
    /// Injectable : sans ça, l'épreuve de la garde dépendrait du bundle de
    /// l'hôte des tests, qui ne porte pas le corpus.
    let estampilleEmbarquee: Estampille?
    /// L'empreinte d'un fichier que le bundle embarque, par nom local —
    /// `books/bereshit.json` —, ou `nil` s'il ne le porte pas.
    ///
    /// Injectable pour la même raison que `estampilleEmbarquee` : le bundle de
    /// l'hôte des tests ne porte pas le corpus. Voir `synchroniser`, #1077.
    let empreinteDuSocle: @Sendable (String) -> String?

    public init(
        origine: URL = URL(string: "https://ontbible.com/corpus/")!,
        dossier: URL? = nil,
        session: URLSession = .shared,
        languages: [String] = ShemotLanguage.chain
    ) {
        self.init(origine: origine, dossier: dossier, session: session,
                  estampilleEmbarquee: Self.estampilleEmbarquee(), languages: languages,
                  empreinteDuSocle: { Self.empreinteEmbarquee($0) })
    }

    init(
        origine: URL,
        dossier: URL?,
        session: URLSession,
        estampilleEmbarquee: Estampille?,
        languages: [String] = [],
        empreinteDuSocle: @escaping @Sendable (String) -> String? = { _ in nil }
    ) {
        self.origine = origine
        self.dossier = dossier ?? Self.dossierParDefaut()
        self.session = session
        self.estampilleEmbarquee = estampilleEmbarquee
        self.languages = languages.filter(ShemotShelf.isSafeLanguage)
        self.empreinteDuSocle = empreinteDuSocle
    }

    /// L'empreinte d'un fichier du corpus embarqué ; `nil` s'il n'y est pas.
    static func empreinteEmbarquee(_ local: String, bundle: Foundation.Bundle = .main) -> String? {
        guard let url = bundledURL(local, in: bundle), let octets = try? Data(contentsOf: url)
        else { return nil }
        return empreinte(octets)
    }

    /// Où un fichier du corpus vit dans le paquet.
    ///
    /// `project.yml` aplatit le corpus — `books/bereshit.json` devient
    /// `bereshit.json` à la racine — sauf les références de dossier, qui
    /// gardent leur chemin : `shemot/a.json`. Un dossier à index ne se replie
    /// donc jamais à plat.
    private static func bundledURL(_ local: String, in bundle: Foundation.Bundle) -> URL? {
        let path = local as NSString
        let folder = path.deletingLastPathComponent
        let name = (path.lastPathComponent as NSString).deletingPathExtension
        if indexedFolder(of: local) != nil {
            return bundle.url(forResource: name, withExtension: "json", subdirectory: folder)
        }
        return bundle.url(forResource: name, withExtension: "json")
    }

    /// Le dossier à index d'un fichier — `shemot` pour `shemot/en/a.json` —,
    /// `nil` pour un fichier qui se lit seul, livres compris.
    private static func indexedFolder(of local: String) -> String? {
        let components = local.split(separator: "/")
        guard components.count > 1, let first = components.first, first != "books" else { return nil }
        return String(first)
    }

    /// Les empreintes du paquet qui dispensent d'un téléchargement.
    ///
    /// **Un dossier à index se tient en entier, ou pas du tout** (#1091). Le
    /// lecteur du disque trouve une part par l'index *du disque* : une part
    /// corrigée descendue sans son index, inchangé donc sauté, ne serait
    /// jamais lue. Dès qu'un fichier du dossier diffère, tout le dossier
    /// descend.
    private func bundledFingerprints(
        sparing files: [(local: String, entree: Manifest.Entry)], known: [String: String]
    ) -> [String: String] {
        let bundled = Dictionary(uniqueKeysWithValues: files.compactMap { file in
            known[file.local] == nil && !surLeDisque(file.local)
                ? empreinteDuSocle(file.local).map { (file.local, $0) }
                : nil
        })
        let changedFolders = Set(files.compactMap { file in
            bundled[file.local] == file.entree.empreinte ? nil : Self.indexedFolder(of: file.local)
        })
        return bundled.filter { local, _ in
            Self.indexedFolder(of: local).map { !changedFolders.contains($0) } ?? true
        }
    }

    /// `Application Support/corpus`.
    ///
    /// Publique parce que les lecteurs de disque s'en servent comme valeur par
    /// défaut, et qu'un argument par défaut ne peut pas appeler ce qui est plus
    /// fermé que lui : la valeur est écrite dans l'interface du module, donc
    /// visible de qui l'appelle.
    public static func dossierParDefaut() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("corpus", isDirectory: true)
    }

    /// L'estampille d'un corpus — **ce qu'il contient**, pas quand on l'a compilé.
    ///
    /// ## Pourquoi il en fallait une
    ///
    /// L'app lit le disque quand il existe, le bundle sinon. Le disque est
    /// rempli par ce qui est publié. Tant que le publié est le plus récent des
    /// deux, tout va bien — et c'est faux à chaque fois qu'un build part avant
    /// un déploiement du site, c'est-à-dire à chaque livraison TestFlight.
    ///
    /// Mesuré sur simulateur le 30 août 2026 : bundle à 1913 occurrences de
    /// `shem`, disque à 217. Le dossier effacé, l'app le recréait au lancement
    /// en retéléchargeant l'ancien. La couche des noms propres serait arrivée
    /// chez tous les testeurs **sans un seul nom affiché**, et aucun test ne
    /// pouvait l'attraper : ils mesurent tous le corpus du bundle, que
    /// personne ne lit.
    ///
    /// ## Pourquoi ce n'est pas l'heure du build
    ///
    /// `build.rs` laisse `generated_at` vide, et le commentaire dit pourquoi :
    /// deux exécutions sur le même vault doivent produire le même octet, donc
    /// la même empreinte, donc aucun retéléchargement. Un `now()` republierait
    /// tout le corpus à des lecteurs dont rien n'a changé.
    ///
    /// La date porte donc celle du **contenu source** — le dernier commit du
    /// vault. Déterministe pour un vault donné, et croissante quand il change :
    /// exactement l'ordre qui manquait, sans rien sacrifier.
    ///
    /// ## Pourquoi un format strict, et pas `ISO8601DateFormatter`
    ///
    /// Parce que la comparaison se fait sur des chaînes, et que deux écritures
    /// du **même instant** s'ordonnent alors à l'envers :
    ///
    ///     "2026-08-30T00:14:00Z" < "2026-08-30T02:14:00+02:00"
    ///
    /// Une date bien formée mais dans un autre fuseau ferait garder le plus
    /// vieux des deux corpus en croyant garder le plus neuf — le défaut
    /// d'aujourd'hui, sous une forme bien plus difficile à voir qu'un champ
    /// vide. La session du site l'a relevé avant que ça arrive.
    ///
    /// D'où : **UTC, à la seconde, et rien d'autre.** Ce qui ne s'écrit pas
    /// ainsi n'est pas une estampille, quelle que soit sa vraisemblance.
    struct Estampille: Comparable, Sendable {
        let texte: String

        /// `2026-08-30T00:14:00Z`, strictement.
        init?(_ brut: String) {
            let c = Array(brut)
            guard c.count == 20, c[4] == "-", c[7] == "-", c[10] == "T",
                  c[13] == ":", c[16] == ":", c[19] == "Z" else { return nil }
            for i in [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18]
            where !c[i].isNumber { return nil }
            texte = brut
        }

        /// Sûre, parce que le format est fixe : à longueur et champs égaux,
        /// l'ordre lexicographique **est** l'ordre chronologique.
        static func < (a: Self, b: Self) -> Bool { a.texte < b.texte }
    }

    /// L'estampille du corpus que l'app embarque, lue de son `manifest.json`.
    ///
    /// `nil` quand elle manque ou ne s'écrit pas comme il faut — et le refus
    /// qui s'ensuit est délibéré, voir `synchroniser`.
    static func estampilleEmbarquee(_ bundle: Foundation.Bundle = .main) -> Estampille? {
        guard let url = bundle.url(forResource: "manifest", withExtension: "json"),
              let octets = try? Data(contentsOf: url),
              let objet = try? JSONSerialization.jsonObject(with: octets) as? [String: Any],
              let brut = objet["generatedAt"] as? String
        else { return nil }
        return Estampille(brut)
    }

    /// Va chercher ce qui a changé, et l'écrit.
    ///
    /// Rend le nombre de fichiers remplacés. Zéro veut dire « rien de neuf »,
    /// ce qui est le cas le plus fréquent et ne coûte qu'une requête de 800
    /// octets.
    ///
    /// **Ne jette pas sur une panne de réseau.** Une mise à jour est un
    /// agrément, pas une condition : l'app lit ce qu'elle a. Seules les erreurs
    /// qui disent quelque chose — un manifeste d'une version inconnue —
    /// remontent.
    @discardableResult
    public func synchroniser() async throws -> Int {
        guard let manifeste = try await manifestePublie() else { return 0 }
        guard manifeste.schema == Self.schema else {
            throw Failure.unsupportedSchema(manifeste.schema)
        }

        // **On n'accepte que ce qu'on peut prouver plus récent.**
        //
        // Refuser plutôt qu'accepter, quand l'ordre est indécidable : un corpus
        // qui ne se met pas à jour se voit et se répare ; un corpus
        // silencieusement remplacé par du plus vieux ne se voit pas. C'est
        // précisément le défaut qu'on corrige, et l'accepter « au cas où »
        // serait le reproduire dans sa correction.
        //
        // Conséquence assumée : tant que le site publie un `genere` vide, les
        // builds qui portent cette garde restent sur leur bundle. C'est
        // l'ordre de livraison — pipeline, site, app —, et l'inverse gèlerait
        // les mises à jour sans que rien ne les dégèle.
        guard let publiee = Estampille(manifeste.genere),
              let embarquee = estampilleEmbarquee,
              publiee > embarquee
        else { return 0 }

        try preparerLeDossier()
        var connus = empreintesConnues()
        var remplaces = 0
        let fichiers = manifeste.tout(languages: languages)

        // **Ce que l'app lit déjà sans rien télécharger** (#1077).
        //
        // Le registre ne nomme que ce qui a été écrit sur le disque. Il part
        // donc vide, et le premier corpus publié plus neuf que le bundle
        // faisait tout retélécharger — y compris les fichiers identiques à
        // ceux que l'app embarque, et que le lecteur de disque lui rend déjà
        // (il recouvre le bundle fichier par fichier).
        //
        // On compte donc aussi le socle, mais **seulement là où le disque ne
        // le recouvre pas** : un fichier présent sur le disque sans entrée au
        // registre (une coupure entre l'écriture et le registre) est ce que
        // le lecteur montre, et ce n'est pas le bundle.
        //
        // Jamais écrit au registre : il dit « ce que j'ai écrit », et le
        // bundle change à chaque mise à jour de l'app. Recalculé à chaque
        // passe, pour les seuls fichiers qui en ont besoin.
        let socle = bundledFingerprints(sparing: fichiers, known: connus)

        for (local, entree) in fichiers where (connus[local] ?? socle[local]) != entree.empreinte {
            // Un fichier qui échoue n'emporte pas les autres : le corpus est
            // fait de morceaux indépendants, et sept livres sur huit valent
            // mieux que rien.
            guard let octets = try? await telecharger(entree) else { continue }
            guard (try? ecrire(octets, vers: local)) != nil else { continue }
            // L'empreinte n'est notée que pour ce qui vient réellement d'être
            // écrit. Le registre enregistrait tout le manifeste dès qu'un seul
            // fichier passait : un téléchargement raté était alors déclaré à
            // jour, et jamais retenté — la correction qu'il portait n'arrivait
            // qu'au prochain changement de ce livre-là, c'est-à-dire peut-être
            // jamais.
            connus[local] = entree.empreinte
            remplaces += 1
        }

        if remplaces > 0 {
            // **L'estampille n'est posée que si le manifeste est entier.**
            //
            // Un fichier qui échoue n'emporte pas les autres — c'est le choix
            // assumé juste au-dessus, et sept livres sur huit valent mieux que
            // rien. Mais l'estampille, elle, ne parle pas d'un fichier : elle
            // dit « le dossier porte la génération du tant ». L'écrire après un
            // téléchargement partiel la ferait mentir, et le mensonge durerait.
            //
            // Il durerait parce que c'est elle que `purgerSiLeBundleEstPlusNeuf`
            // compare : une estampille trop neuve empêche la purge, donc le
            // corpus mêlé survit jusqu'à la prochaine synchronisation complète.
            //
            // Ne rien écrire est exact : le dossier est alors traité comme
            // portant l'ancienne génération, ce qu'il porte en partie. Le
            // registre, lui, garde ce qui est réellement arrivé — la prochaine
            // passe ne retélécharge que ce qui manque.
            //
            // Relevé par un audit externe, le 8 septembre 2026.
            let tenus = connus.merging(socle) { disque, _ in disque }
            let entier = fichiers.allSatisfy { tenus[$0.local] == $0.entree.empreinte }
            if entier {
                try? publiee.texte.write(
                    to: estampilleDuDisque, atomically: true, encoding: .utf8)
                // **Le fichier entier d'avant les parts n'a plus de lecteur.**
                // L'index l'emporte sur lui dès qu'il est posé ; le garder
                // laisserait 16,8 Mo sur l'appareil pour rien. Seulement quand
                // le manifeste est entier : avec une part manquante, c'est
                // encore le socle qui répond pour elle, pas ce fichier.
                if manifeste.shemot != nil, connus[ShemotShelf.wholePath] != nil {
                    try? FileManager.default.removeItem(
                        at: dossier.appendingPathComponent(ShemotShelf.wholePath))
                    connus[ShemotShelf.wholePath] = nil
                }
            }
            // Écrit **après** les fichiers, et c'est tout le sujet — voir
            // ci-dessous.
            try? enregistrerLesEmpreintes(connus)
        }
        return remplaces
    }

    // MARK: - Le réseau

    /// L'empreinte d'un contenu, dans la forme que le site publie.
    ///
    /// `sha256` en hexadécimal minuscule, tronqué à douze signes — voir
    /// `corpus-publie.py`. Le tronquage vient de là et n'est pas discutable
    /// d'ici : c'est lui qui nomme les fichiers publiés.
    static func empreinte(_ octets: Data) -> String {
        String(SHA256.hash(data: octets).map { String(format: "%02x", $0) }.joined().prefix(12))
    }

    private func manifestePublie() async throws -> Manifest? {
        let url = origine.appendingPathComponent("manifeste.json")
        guard let (octets, reponse) = try? await session.data(from: url),
            (reponse as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return try? JSONDecoder().decode(Manifest.self, from: octets)
    }

    private func telecharger(_ entree: Manifest.Entry) async throws -> Data {
        let (octets, reponse) = try await session.data(
            from: origine.appendingPathComponent(entree.chemin)
        )
        guard (reponse as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        // La taille d'abord, **pour le diagnostic seulement**. L'empreinte
        // ci-dessous la subsume entièrement ; mais quand un serveur rend une
        // page d'erreur à la place d'un livre, « 1 204 octets au lieu de
        // 748 391 » dit quoi chercher, là où « empreinte fausse » ne dit rien.
        guard octets.count == entree.octets else { throw URLError(.dataLengthExceedsMaximum) }

        // **Et l'empreinte, qui elle prouve quelque chose.**
        //
        // Ce contrôle manquait, et son commentaire l'avouait — la taille était
        // appelée « somme de contrôle du pauvre ». Elle attrape une réponse
        // tronquée ; elle ne dit rien d'un fichier abîmé qui garde sa longueur,
        // ni d'un cache qui sert le mauvais livre sous le bon nom.
        //
        // Le manifeste porte l'empreinte **depuis le début** — elle nomme même
        // le fichier publié, `plan.4814dcb178e2.json`. On l'employait pour
        // savoir *si* un fichier avait changé, jamais pour savoir *si celui
        // qu'on vient de recevoir est le bon*. Deux questions, une seule
        // donnée, et une seule des deux était posée.
        //
        // `corpus-publie.py` la calcule ainsi : `sha256(octets)`, hexadécimal,
        // **tronqué à douze signes**. Le tronquage est leur choix et il tient
        // ici — quarante-huit bits contre une altération accidentelle, sur un
        // fichier qui arrive par HTTPS depuis notre propre origine. Ce n'est
        // pas une frontière de sécurité, c'est une garantie d'intégrité.
        guard Self.empreinte(octets) == entree.empreinte else {
            throw URLError(.badServerResponse)
        }
        return octets
    }

    // MARK: - Le disque

    private func preparerLeDossier() throws {
        var dossier = self.dossier
        var subfolders = ["books", "shemot"]  // ne se traduit pas : noms de dossiers
        subfolders += languages.map { "shemot/\($0)" }  // ne se traduit pas : nom de dossier
        subfolders += languages.map { "glossary/\($0)" }  // ne se traduit pas : nom de dossier
        for subfolder in subfolders {
            try FileManager.default.createDirectory(
                at: dossier.appendingPathComponent(subfolder, isDirectory: true),
                withIntermediateDirectories: true
            )
        }
        var valeurs = URLResourceValues()
        valeurs.isExcludedFromBackup = true
        try? dossier.setResourceValues(valeurs)
    }

    /// Écriture **atomique**.
    ///
    /// `.atomic` écrit à côté puis renomme. Sans ça, une application tuée au
    /// milieu d'une écriture — l'utilisateur qui balaie, iOS qui récupère de la
    /// mémoire — laisserait un demi-livre sur le disque. Le défaut ne se verrait
    /// qu'à la lecture, des semaines plus tard, sur un chapitre au hasard.
    private func surLeDisque(_ local: String) -> Bool {
        FileManager.default.fileExists(atPath: dossier.appendingPathComponent(local).path)
    }

    private func ecrire(_ octets: Data, vers local: String) throws {
        // Le dossier se crée d'après le chemin, pas d'après une liste tenue à
        // côté : `lexiques/grc` y manquait, et chaque écriture échouait en
        // silence (30 décembre 2026).
        let destination = dossier.appendingPathComponent(local)
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try octets.write(to: destination, options: .atomic)
    }

    private var registre: URL { dossier.appendingPathComponent("empreintes.json") }

    /// L'estampille du corpus **posé sur le disque**.
    ///
    /// Écrite à côté de lui, et pas dans le registre d'empreintes : celui-ci
    /// dit *quels fichiers* on tient, celle-là dit *de quand ils datent*. Deux
    /// questions, deux fichiers — mêler les deux ferait qu'une réponse
    /// partielle à l'une abîmerait l'autre.
    private var estampilleDuDisque: URL {
        dossier.appendingPathComponent("estampille.txt")
    }

    /// **Écarte le corpus du disque quand celui du bundle est plus récent.**
    ///
    /// ## Le trou que la garde de `synchroniser` laissait
    ///
    /// Refuser un corpus publié plus vieux empêche d'en *poser* un mauvais. Ça
    /// ne fait rien à celui qui est **déjà là**. Or le disque recouvre le
    /// bundle, fichier par fichier et sans condition : une copie téléchargée
    /// avant la garde continue donc de gagner sur un bundle plus neuf, et
    /// indéfiniment — jusqu'au jour où le site publie plus récent qu'elle.
    ///
    /// Constaté sur l'appareil de l'auteur : la 1.0.5 embarquait la couche des
    /// Shemot, et **aucun nom ne s'affichait**. Le disque portait le corpus de
    /// l'avant-veille, sans un seul nœud `shem`, et il répondait à sa place.
    ///
    /// La correction précédente avait donc arrêté la cause et laissé
    /// l'effet — c'est le même défaut que le corpus publié qui écrase le
    /// bundle, une couche plus loin.
    ///
    /// ## Ce que la purge coûte, et pourquoi ce n'est rien
    ///
    /// Le corpus est **entièrement retéléchargeable**, et le bundle répond en
    /// attendant : l'app n'est jamais sans texte, même une seconde. Rien de ce
    /// que le lecteur a écrit ne vit ici — surlignages, notes et position sont
    /// dans `lecteur.json`, ailleurs.
    ///
    /// ## Une estampille absente vaut « plus vieux »
    ///
    /// Toutes les installations d'aujourd'hui sont dans ce cas : elles ont un
    /// corpus sur le disque et aucune estampille, puisque personne n'en
    /// écrivait. Les traiter comme périmées est exact — il date forcément
    /// d'avant cette version — et c'est ce qui rend la réparation automatique
    /// au premier lancement.
    public static func purgerSiLeBundleEstPlusNeuf(
        dossier: URL = dossierParDefaut(),
        bundle: Foundation.Bundle = .main
    ) {
        guard let embarquee = estampilleEmbarquee(bundle) else { return }
        let fichier = dossier.appendingPathComponent("estampille.txt")
        let surDisque = (try? String(contentsOf: fichier, encoding: .utf8))
            .flatMap { Estampille($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let surDisque, !(surDisque < embarquee) { return }
        try? FileManager.default.removeItem(at: dossier)
    }

    private func empreintesConnues() -> [String: String] {
        guard let octets = try? Data(contentsOf: registre),
            let table = try? JSONDecoder().decode([String: String].self, from: octets)
        else { return [:] }
        return table
    }

    /// Le registre est écrit **après** les fichiers, et c'est tout le sujet.
    ///
    /// Il dit « voici ce que j'ai », pas « voici ce qui existe ». L'écrire
    /// avant reviendrait à le promettre : une coupure entre les deux laisserait
    /// l'app persuadée de posséder un livre qu'elle n'a pas, et elle ne le
    /// retéléchargerait jamais.
    ///
    /// C'est pourquoi il reçoit la table **construite au fil des écritures**,
    /// et non le manifeste. Recopier le manifeste revenait à la même promesse,
    /// une couche plus haut : un fichier dont le téléchargement avait échoué y
    /// figurait à jour.
    private func enregistrerLesEmpreintes(_ table: [String: String]) throws {
        try JSONEncoder().encode(table).write(to: registre, options: .atomic)
    }
}
