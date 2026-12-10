import Foundation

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
        let pont = vide(french)
        let dit = vide(glose)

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
            let french = vide(french)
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
        let bridge = vide(french).flatMap { redit($0, ont) ? nil : $0 }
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
