import Foundation
import os

/// Le choix entre les deux seconds noms — le pont français ou la glose.
///
/// Tout ce que le lecteur parcourt porte deux noms sous son nom ONT : un
/// **pont de navigation** vers le français reçu — *Gevurot ha-Neviim* →
/// « Actes des Apôtres » — et une **glose**, qui dit ce que le nom ONT veut
/// dire en gardant ses intraduisibles — « les gevurot de YHWH par ses neviim ».
/// L'écart entre les deux est ce que le projet montre ; l'interrupteur « Le
/// français reçu » décide lequel s'affiche.
///
/// **La règle vit ici et non dans une vue.** Elle était écrite trois fois :
/// une copie privée dans la liste de la Bible, aucune dans le sélecteur de
/// référence — qui affichait donc le français quel que soit le réglage. Une
/// règle recopiée est une règle qu'un écran finit par ne pas appliquer.
public enum Registre {
    /// **Le troisième état : les deux à la fois, la glose devant.**
    ///
    /// Décision de l'auteur, 28 novembre 2026 — « Parashiot (Chapitres) »,
    /// « les Réalités voilées (Écrits apocalyptiques) ». Le motif est le §2.6
    /// appliqué à l'écran : le nom de l'ONT est le vrai titre, le français est
    /// le pont vers ce que le lecteur connaît, comme « Bereshit (Genèse) » dans
    /// le corpus.
    ///
    /// **Il n'est pas accessible dans l'interface, et c'est délibéré.** Ses
    /// mots : « un troisième état qui n'est pas accessible dans l'UI,
    /// seulement pour cette fonction ». Le réglage du lecteur garde donc ses
    /// deux positions, et ne perd pas son objet.
    ///
    /// Il sert la **vitrine** : une affiche de l'App Store est lue par
    /// quelqu'un qui ne connaît encore ni l'un ni l'autre registre, et qui n'a
    /// aucun réglage à basculer pour voir le second.
    ///
    /// ## Pourquoi un argument de lancement et pas un réglage de plus
    ///
    /// `scripts/captures.sh` conduit déjà l'app par `-ouvrir`. Un réglage
    /// enregistré, lui, survivrait à la campagne et laisserait le simulateur
    /// dans un état que la suivante hériterait — c'est exactement ce que le
    /// `LISEZ-MOI.md` des captures interdit : *« une vitrine ne dépend d'aucun
    /// état de la machine »*.
    public static let argumentDeLaVitrine = "-les-deux-registres"

    /// Lu une fois, au lancement.
    ///
    /// `lesDeux` reste un **paramètre** de `second` plutôt qu'une lecture
    /// interne, pour que l'épreuve puisse poser les deux mondes sans toucher
    /// à l'environnement du processus.
    public static let vitrine = ProcessInfo.processInfo.arguments
        .contains(argumentDeLaVitrine)

    // MARK: - La langue du pont

    /// La langue dans laquelle le pont s'affiche — `nil` : celle de
    /// l'interface. Posée par l'app depuis `ReadingPreferences.bridgeLanguage`.
    ///
    /// **Le pont se traduit, la glose jamais.** Le pont est le nom que le
    /// lecteur connaît par sa tradition (« la Loi », *the Law*, 律法) ; la glose
    /// est la traduction ONT elle-même. Règle de Gloire, 10 décembre 2026.
    ///
    /// Un état partagé plutôt qu'un paramètre de plus : `title`, `subtitle` et
    /// `second` ont une vingtaine d'appelants, et un appelant oublié
    /// afficherait un pont dans la mauvaise langue sans que rien le dise —
    /// exactement le défaut que ce type existe pour empêcher (voir plus haut).
    public static var bridgeLanguage: String? {
        get { langueDuPont.withLock { $0 } }
        set { langueDuPont.withLock { $0 = newValue } }
    }

    private static let langueDuPont = OSAllocatedUnfairLock<String?>(initialState: nil)

    /// Les langues proposées pour le pont — celles de l'interface. Chacune
    /// porte son nom **dans sa propre langue** (endonyme), comme le
    /// sélecteur de langue du système : on cherche « 日本語 », pas « japonais ».
    public struct BridgeLanguage: Sendable, Hashable, Identifiable {
        public let code: String
        public let name: String
        public var id: String { code }
    }

    public static let bridgeLanguages: [BridgeLanguage] = [
        .init(code: "fr", name: "Français"),  // ne se traduit pas : endonyme
        .init(code: "en", name: "English"),  // ne se traduit pas : endonyme
        .init(code: "ja", name: "日本語"),
        .init(code: "de", name: "Deutsch"),  // ne se traduit pas : endonyme
        .init(code: "es", name: "Español"),  // ne se traduit pas : endonyme
        .init(code: "he", name: "עברית"),
        .init(code: "zh-Hans", name: "简体中文"),
    ]

    /// Le bundle de la langue du pont : celui de la langue choisie, ou le
    /// bundle principal, qui suit l'interface.
    ///
    /// Sert aussi aux libellés d'unité — « Chapitre 7 » est un pont.
    public static var bridgeBundle: Bundle { bundle(for: bridgeLanguage) }

    /// Le bundle d'une langue donnée — `nil` : le principal, qui suit
    /// l'interface. Une langue sans dossier `.lproj` retombe sur lui.
    public static func bundle(for language: String?, in main: Bundle = .main) -> Bundle {
        guard let language,
            let path = main.path(forResource: language, ofType: "lproj"),
            let bundle = Bundle(path: path)
        else { return main }
        return bundle
    }

    /// Le pont dans la langue choisie, depuis la table `Ponts` de l'app — la
    /// clé est le pont français du corpus. Sans traduction, le français.
    public static func bridge(_ french: String?) -> String? {
        bridge(french, in: bridgeLanguage)
    }

    /// La même chose pour une langue donnée, sans toucher à l'état partagé :
    /// c'est elle que les épreuves interrogent, en parallèle.
    ///
    /// **L'atelier d'abord.** Une section pas encore parue n'est pas — et ne doit jamais être — dans la table
    /// publique : le dépôt est public, l'atelier ne l'est pas. Ses ponts
    /// traduits voyagent donc dans le paquet privé de l'atelier
    /// (`ponts.json`), et passent avant la table. Décision de Gloire,
    /// 11 décembre 2026.
    public static func bridge(
        _ french: String?, in language: String?, main: Bundle = .main,
        workshop: [String: [String: String]]? = nil
    ) -> String? {
        guard let french = vide(french) else { return nil }
        let code = language ?? main.preferredLocalizations.first ?? "fr"  // ne se traduit pas : code de langue
        if code != "fr", let traduit = (workshop ?? workshopBridges)[french]?[code] {  // ne se traduit pas : code de langue
            return traduit
        }
        return bundle(for: language, in: main)
            .localizedString(forKey: french, value: french, table: "Ponts")  // ne se traduit pas : nom de table
    }

    /// **La glose dans la langue du pont** — décision de Gloire du 16 décembre
    /// 2026 (« mon UI est en EN et pourtant j'ai des sous-titres en FR, fais
    /// une trad »), qui lève la règle « la glose ne se traduit jamais ». Les
    /// intraduisibles y restent en hébreu translittéré : « those who carry the
    /// davar ». Même chemin que le pont : le paquet de l'atelier d'abord (ses
    /// gloses ne sont pas publiques), la table `Gloses` ensuite, le français à
    /// défaut.
    public static func gloss(_ french: String?, in language: String? = nil, main: Bundle = .main) -> String? {
        guard let french = vide(french) else { return nil }
        let langue = language ?? bridgeLanguage
        let code = langue ?? main.preferredLocalizations.first ?? "fr"  // ne se traduit pas : code de langue
        if code != "fr", let traduit = workshopBridges[french]?[code] {  // ne se traduit pas : code de langue
            return traduit
        }
        return bundle(for: langue, in: main)
            .localizedString(forKey: french, value: french, table: "Gloses")  // ne se traduit pas : nom de table
    }

    /// Les ponts traduits du paquet de l'atelier — `pont français` →
    /// `langue` → `nom reçu`. Vide hors de l'atelier.
    public static var workshopBridges: [String: [String: String]] {
        get { workshopBridgesLock.withLock { $0 } }
        set { workshopBridgesLock.withLock { $0 = newValue } }
    }

    private static let workshopBridgesLock = OSAllocatedUnfairLock<[String: [String: String]]>(
        initialState: [:])

    /// Lit `ponts.json` d'un paquet d'atelier. Absent ou illisible : aucun
    /// pont d'atelier, et la table publique répond — un fichier abîmé ne doit
    /// pas vider l'écran de ses noms.
    public static func workshopBridges(from file: URL) -> [String: [String: String]] {
        guard let data = try? Data(contentsOf: file),
            let table = try? JSONDecoder().decode([String: [String: String]].self, from: data)
        else { return [:] }
        return table
    }

    /// Le second nom à afficher, ou `nil` quand il n'y a rien à dire.
    ///
    /// **Le français par défaut** : un lecteur qui arrive doit pouvoir se
    /// repérer avec les mots qu'il connaît. En glose, il lit ce que le nom ONT
    /// veut dire. En vitrine, les deux — « glose (pont) ».
    ///
    /// Rend `nil` quand la ligne se répéterait : une section dont la glose
    /// redirait le pont — *Ketouvim* est « Écrits » des deux côtés — n'en
    /// porte pas, et la ligne disparaît plutôt que de se redoubler.
    ///
    /// ==Cette garde n'est pas théorique== : `Ketouvim` paraît dans les
    /// captures du Mac, et sans elle la vitrine afficherait « Écrits (Écrits) ».
    /// Relevé par la session macOS.
    ///
    /// Et en vitrine, un seul registre se rend **seul**, sans parenthèse vide :
    /// *Kenesset* n'a pas de glose, il reste « le Rassemblement ». Un mot qui
    /// n'a qu'un registre n'a pas de pont à faire.
    public static func second(
        french: String?, glose: String?, francaisRecu: Bool, lesDeux: Bool = vitrine
    ) -> String? {
        let pont = bridge(french)
        let dit = gloss(glose)

        guard lesDeux else {
            let choisi = francaisRecu ? pont : (dit ?? pont)
            return choisi
        }

        // Les deux noms, la glose devant — mais seulement s'ils disent deux
        // choses. Sinon on rend celui qui existe.
        guard let dit, let pont else { return dit ?? pont }
        guard !redit(dit, pont) else { return pont }
        return "\(dit) (\(pont))"
    }

    /// **Le titre d'un livre ou d'une section**, selon le registre du lecteur.
    ///
    /// « Le français reçu » allumé met le nom français **en titre**, et
    /// l'hébreu passe dessous. Décision de Gloire du 10 décembre 2026, prise au
    /// sélecteur : il trouvait que le réglage « ne met pas le nom des livres en
    /// fr ». C'est une **exception assumée** à la §2.6 de la charte du vault —
    /// « le nom hébreu translittéré est le vrai titre du livre » — pour qui
    /// allume le réglage. Éteint, rien ne change.
    ///
    /// Les sections suivent la même règle — « tu as oublié de faire la même
    /// chose pour les sections », le même soir —, avec les noms qu'il a donnés
    /// pour leur pont : « l'Ancienne Alliance », « la Nouvelle Alliance »…
    ///
    /// La vitrine garde l'hébreu en titre : ses captures montrent les deux
    /// registres dessous, et un titre français les ferait mentir.
    public static func title(
        ont: String, french: String?, receivedFrench: Bool, bothRegisters: Bool = vitrine
    ) -> String {
        guard frenchIsTitle(french: french, receivedFrench: receivedFrench, bothRegisters: bothRegisters),
            let french = bridge(french)
        else { return ont }
        return withCapitalInitial(french)
    }

    /// Le nom sous le titre : l'hébreu quand le français est en titre, sinon le
    /// second nom du registre choisi (`second`).
    ///
    /// Un pont qui redit le nom hébreu ne ponte rien : « Torah reste Torah »,
    /// a dit Gloire. Il est alors tenu pour absent — sinon on lirait « Torah »
    /// sous « Torah », et la vitrine « la Fondation (Torah) » sous « Torah ».
    public static func subtitle(
        ont: String, french: String?, gloss: String?, receivedFrench: Bool,
        bothRegisters: Bool = vitrine
    ) -> String? {
        let bridge = vide(french).flatMap { redit(withoutArticle($0), ont) ? nil : $0 }
        if frenchIsTitle(french: bridge, receivedFrench: receivedFrench, bothRegisters: bothRegisters) {
            return ont
        }
        return second(french: bridge, glose: gloss, francaisRecu: receivedFrench, lesDeux: bothRegisters)
    }

    /// Vrai quand le titre affiché est le nom français — qui ne prend donc pas
    /// l'italique de la translittération.
    public static func frenchIsTitle(
        french: String?, receivedFrench: Bool, bothRegisters: Bool = vitrine
    ) -> Bool {
        receivedFrench && !bothRegisters && vide(french) != nil
    }

    /// Un titre commence par une majuscule. Les ponts des sections s'écrivent
    /// « la Nouvelle Alliance », « les Écrits » : faits pour se lire *sous*
    /// l'hébreu, ils portent l'article en minuscule. En titre, « La Nouvelle
    /// Alliance ». Seule l'initiale change.
    private static func withCapitalInitial(_ text: String) -> String {
        guard let first = text.first, first.isLowercase else { return text }
        return first.uppercased() + text.dropFirst()
    }

    /// Le pont sans son article français : « la Torah » redit *Torah*. Gloire
    /// a voulu l'article (16/12/26 : « la Torah, comme les Évangiles ») ;
    /// sans ce retrait, on lirait « Torah » sous « La Torah ».
    private static func withoutArticle(_ text: String) -> String {
        let articles = ["la ", "le ", "les ", "l'", "l’"]  // ne se traduit pas : les articles du pont français, que l'on retire
        let lowered = text.lowercased()
        guard let article = articles.first(where: { lowered.hasPrefix($0) }) else { return text }
        return String(text.dropFirst(article.count))
    }

    private static func vide(_ texte: String?) -> String? {
        guard let texte, !texte.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return texte
    }

    /// La glose redit-elle le pont ?
    ///
    /// Comparaison **insensible à la casse et aux accents** : « Écrits » et
    /// « écrits » sont le même mot, et un redoublement qui ne diffère que par
    /// une majuscule est encore un redoublement.
    private static func redit(_ dit: String, _ pont: String) -> Bool {
        dit.compare(pont, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}
