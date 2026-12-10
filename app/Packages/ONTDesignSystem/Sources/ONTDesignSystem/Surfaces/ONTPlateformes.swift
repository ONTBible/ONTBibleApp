import SwiftUI

/// Ce que les deux plateformes ne nomment pas pareil.
///
/// ## Pourquoi ici, et pas trente `#if` dans les vues
///
/// Le portage macOS bute sur une trentaine de points, et pas un seul n'est un
/// désaccord de conception : ce sont des modificateurs SwiftUI qu'iOS a et que
/// le Mac n'a pas, ou l'inverse. Semés dans les vues, ils feraient trente
/// endroits à retoucher le jour où une troisième plateforme arrive, et trente
/// occasions d'en oublier un.
///
/// Rassemblés ici, ils forment ce que le reste du code doit savoir de la
/// plateforme : **rien**. Une vue déclare son intention — « ce titre est
/// compact », « ce bouton est l'action principale » — et le design system la
/// traduit.
///
/// C'est la même règle que pour les couleurs : une vue ne demande jamais « le
/// thème est-il sombre ? », elle demande `ONTColors.ink(theme)`.
///
/// ## Ce qui n'est pas ici, délibérément
///
/// Les différences qui **sont** des choix — une barre d'onglets en bas contre
/// une barre latérale, une feuille contre une fenêtre — n'ont rien à faire dans
/// un adaptateur. Elles se décident, et le code doit montrer qu'on a décidé.
extension View {
    /// Un titre de barre compact — sans effet sur le Mac, qui n'a pas de
    /// grand titre à réduire.
    public func ontTitreCompact() -> some View {
        #if os(iOS)
            return navigationBarTitleDisplayMode(.inline)
        #else
            return self
        #endif
    }

    /// La taille d'une feuille de lecture.
    ///
    /// **Sur le Mac, ne rien faire ne suffit pas.** Une feuille macOS se
    /// dimensionne sur l'idéal de son contenu, et un `List` n'en propose aucun :
    /// la fiche d'un Shem s'affichait en bandeau — titre, sous-titre, un
    /// intertitre, et rien de ses vingt-six blocs.
    ///
    /// `presentationSizing(.page)` demande une feuille de la taille d'une page,
    /// ce qu'une fiche est. Borné par `available` et non par le plancher du
    /// paquet : celui-ci reste à macOS 14, que d'autres cibles emploient, et le
    /// monter entier pour une feuille exclurait des machines pour rien.
    ///
    /// ## Ce que ce défaut a coûté, et pourquoi c'est écrit ici
    ///
    /// Je l'ai cru corrigé, puis inexistant, puis réel — deux revirements.
    /// L'`osascript quit` n'aboutissait pas contre une feuille modale ouverte,
    /// donc `open` rattachait la fenêtre du processus déjà en place : quatre
    /// correctifs mesurés sur un binaire vieux de vingt minutes, tous jugés
    /// sans effet. Puis un lancement enfin propre a montré la fiche entière —
    /// et j'en ai conclu qu'il n'y avait rien à corriger, en oubliant que ce
    /// lancement-là portait **aussi** les correctifs.
    ///
    /// La leçon tient en une ligne : **une capture identique au pixel près à
    /// travers plusieurs changements de code n'est pas un défaut tenace, c'est
    /// un instrument mort** — et quand l'instrument revit, il faut refaire les
    /// mesures, pas relire les anciennes.
    ///
    /// Pour tuer l'app entre deux essais : `pkill -x ONTMac`, jamais
    /// `osascript quit`.
    public func ontHauteurDeFeuille(_ fractions: Set<PresentationDetent>) -> some View {
        #if os(iOS)
            return AnyView(presentationDetents(fractions))
        #else
            if #available(macOS 15.0, *) {
                return AnyView(presentationSizing(.page))
            }
            return AnyView(frame(minWidth: 560, minHeight: 460))
        #endif
    }

    /// Un formulaire de réglages, rendu comme sa plateforme l'entend.
    ///
    /// **Sans ça, un `Form` d'iOS ne rend pas sur le Mac** — et pas « moins
    /// bien » : il perd sa structure. Le style par défaut y aligne les libellés
    /// en colonnes, ce qui convient à un panneau d'inspecteur ; pour un écran
    /// de réglages écrit en sections, le résultat est celui-ci :
    ///
    /// - les en-têtes — « Disposition », « Corps », « Fonte » — deviennent du
    ///   **texte ordinaire**, indiscernables du contenu ;
    /// - les pieds explicatifs se collent sous la dernière ligne, sans marge,
    ///   et se lisent comme la suite du réglage plutôt que comme son
    ///   commentaire ;
    /// - les groupes perdent leur fond et leurs arrondis, donc l'écran n'a plus
    ///   de rythme : c'est une colonne de lignes.
    ///
    /// `.grouped` rend au Mac ce qu'`insetGrouped` donne à iOS — des groupes
    /// détachés, des en-têtes qui en sont, des pieds à leur place.
    ///
    /// Aucun effet sur iOS, dont les `Form` sont déjà groupés : l'appel est
    /// donc sûr partout, et c'est ce qui permet de le poser sur les six sans
    /// se demander à chaque fois.
    public func ontFormulaire() -> some View {
        #if os(macOS)
            return formStyle(.grouped)
        #else
            return self
        #endif
    }

    /// Cache la barre d'état, là où il y en a une.
    ///
    /// Le Mac n'en a pas : sa barre de menus appartient au système et une app
    /// ne la masque que si elle passe en plein écran, ce qu'une liseuse ne fait
    /// pas de sa propre initiative.
    public func ontSansBarreDEtat(_ cachee: Bool) -> some View {
        #if os(iOS)
            return statusBarHidden(cachee)
        #else
            return self
        #endif
    }

    /// Pas de capitale automatique — un clavier logiciel seulement.
    public func ontSansCapitaleAutomatique() -> some View {
        #if os(iOS)
            return textInputAutocapitalization(.never)
        #else
            return self
        #endif
    }

    /// **Un champ d'adresse courriel** — le rôle, pas ses trois réglages.
    ///
    /// Trois modificateurs vont ensemble pour ce champ, et **deux n'existent
    /// pas sur macOS** : `keyboardType` n'a pas de sens sans clavier logiciel,
    /// et `NSTextContentType` ne connaît ni `.emailAddress` ni la plupart des
    /// valeurs d'UIKit. Les poser directement compile chez soi et casse la
    /// compilation du Mac — mesuré le 22 septembre 2026, sur une CI où seul
    /// « Les tests du Mac » a rougi.
    ///
    /// Un adaptateur par **rôle** plutôt qu'un `#if` par réglage : l'appelant
    /// dit ce que le champ *est*, et n'a pas à savoir lesquels de ses réglages
    /// sont propres à une plateforme. `autocorrectionDisabled` reste dedans
    /// bien qu'il existe partout — le séparer obligerait à se souvenir de
    /// l'appeler à côté.
    public func ontChampDeCourriel() -> some View {
        #if os(iOS)
            return self
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        #else
            return autocorrectionDisabled()
        #endif
    }
}

/// Où va un bouton de barre d'outils.
///
/// `topBarLeading` et `topBarTrailing` n'existent pas sur le Mac. Les
/// placements **sémantiques** — action principale, annulation — existent
/// partout et disent en plus ce que le bouton *fait*, ce que « à droite » ne
/// dit pas.
public enum ONTPlacement {
    /// L'action que la barre sert — à droite sur iOS, à sa place sur le Mac.
    public static var principale: ToolbarItemPlacement {
        #if os(iOS)
            .topBarTrailing
        #else
            .primaryAction
        #endif
    }

    /// Le retour vers l'écran précédent — au début de la barre, des deux côtés.
    ///
    /// Il n'existait pas tant que SwiftUI dessinait le chevron lui-même. Depuis
    /// que la pile du Mac est à nous — `ONTPileAnimee`, parce qu'une
    /// `NavigationStack` logée dans un détail de `NavigationSplitView` refuse
    /// d'animer —, c'est l'app qui le pose, et elle doit le poser au même
    /// endroit que le système l'aurait fait.
    ///
    /// Ici plutôt que dans la pile : un placement est exactement ce que ce type
    /// rassemble, et le semer ailleurs rouvrirait le défaut qu'il a fermé.
    public static var retour: ToolbarItemPlacement {
        #if os(iOS)
            .topBarLeading
        #else
            .navigation
        #endif
    }

    /// Le style d'une liste de réglages ou de sommaire.
    ///
    /// `insetGrouped` est le style d'iOS — des groupes détachés, arrondis, sur
    /// un fond. Le Mac n'en dispose pas ; `inset` en est le plus proche et
    /// garde les marges qui séparent les groupes.
    public static var listeGroupee: some ListStyle {
        #if os(iOS)
            .insetGrouped
        #else
            .inset
        #endif
    }

    /// Où se pose le champ de recherche.
    ///
    /// iOS le veut **toujours visible** — sur un téléphone, une barre qui
    /// apparaît au défilement est une barre qu'on cherche. Le Mac n'a pas
    /// cette notion et place le champ dans sa barre d'outils.
    public static var recherche: SearchFieldPlacement {
        #if os(iOS)
            .navigationBarDrawer(displayMode: .always)
        #else
            .toolbar
        #endif
    }

    /// Fermer, annuler, revenir.
    public static var retrait: ToolbarItemPlacement {
        #if os(iOS)
            .topBarLeading
        #else
            .cancellationAction
        #endif
    }
}

extension View {
    /// Rend un champ de formulaire lisible **sur les deux plateformes**.
    ///
    /// # Le défaut que ça répare
    ///
    /// Dans un `Form`, macOS place l'invite d'un `TextField` **à gauche**, en
    /// étiquette, et pousse la valeur **à droite** sans cadre. C'est son style
    /// natif pour un réglage court — « Volume : 50 % » — et il est juste là.
    ///
    /// Il ne l'est plus dès que la valeur est du texte libre. Mesuré le
    /// 9 décembre 2026 sur l'écran de profil : « Prénom » à gauche, `Gloire`
    /// collé à droite, et une bio de trois lignes **alignée à droite**,
    /// illisible. L'auteur : *« l'UI est horrible par contre »*.
    ///
    /// > ==Un style natif n'est juste que pour ce qu'il a été pensé.== Celui-ci
    /// > suppose une valeur courte et un libellé qui la nomme ; une bio n'est
    /// > ni l'un ni l'autre.
    ///
    /// # Ce que ça fait
    ///
    /// Sur macOS, l'étiquette est **cachée** — elle passe au-dessus, posée par
    /// l'appelant — et le champ prend un cadre pour qu'on voie où écrire.
    /// L'écran retrouve alors la forme qu'il a sur iPhone, qui est celle que
    /// l'auteur a dessinée.
    ///
    /// Aucun effet sur iOS, dont les `TextField` de `Form` sont déjà en pleine
    /// largeur : l'appel est sûr partout.
    ///
    /// # Pourquoi pas `LabeledContent`
    ///
    /// Il garde le même partage gauche/droite, avec les mêmes conséquences sur
    /// un texte long. Il résout la sémantique, pas la mise en page.
    public func ontChampDeFormulaire() -> some View {
        #if os(macOS)
            return labelsHidden().textFieldStyle(.roundedBorder)
        #else
            return self
        #endif
    }

    /// L'étiquette d'un champ, posée **au-dessus** de lui.
    ///
    /// Le pendant d'`ontChampDeFormulaire` : ce que macOS mettait à gauche doit
    /// bien se lire quelque part, et c'est là — comme sur iOS, comme dans tous
    /// les formulaires web, et comme l'auteur l'a dessiné.
    ///
    /// Sur iOS elle ne paraît pas : l'invite du champ suffit, et une étiquette
    /// de plus ferait lire deux fois le même mot.
    @ViewBuilder
    public func ontEtiquetteDeChamp(_ texte: String) -> some View {
        #if os(macOS)
            VStack(alignment: .leading, spacing: 4) {
                Text(texte)
                    .font(ONTUI.piedDeListe)
                    .foregroundStyle(.secondary)
                self
            }
        #else
            self
        #endif
    }
}

extension View {
    /// Un menu qui ne dessine rien autour de ce qu'on lui confie.
    ///
    /// # Le défaut que ça répare
    ///
    /// Sur macOS, `Menu` rend un **bouton de menu** : un cadre, un fond, un
    /// chevron à droite, et un contenu contraint à la hauteur d'un contrôle.
    /// C'est juste pour un libellé — « Trier par ▾ » — et faux pour une vue.
    ///
    /// Mesuré le 9 décembre 2026 : le portrait de profil, 154 points de haut,
    /// s'y trouvait rogné par le haut dans une bande pleine largeur, avec un
    /// chevron posé à côté du visage.
    ///
    /// Sur iOS, `Menu` n'habille rien. ==Le défaut n'existait donc que là où
    /// personne ne regardait== — et c'est ce qui le rend durable : l'écran
    /// qu'on ouvre tous les jours est celui qui va bien.
    ///
    /// # Pourquoi `.borderlessButton` et non `.button`
    ///
    /// `.button` garde le cadre. `.borderlessButton` ne pose rien et laisse la
    /// vue parler — c'est le style d'un menu déclenché par une image, et c'est
    /// exactement ce cas.
    ///
    /// L'indicateur est caché à part : le style le garde, et un chevron à côté
    /// d'un portrait rond ne désigne rien.
    public func ontMenuSansHabillage() -> some View {
        #if os(macOS)
            return menuStyle(.borderlessButton).menuIndicator(.hidden)
        #else
            return self
        #endif
    }
}
