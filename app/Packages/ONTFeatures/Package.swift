// swift-tools-version: 6.0
import PackageDescription

// ONTFeatures — une bibliothèque par feature.
//
// Chacune porte son `Application/` (le modèle observable qui orchestre les
// dépôts) et sa `Presentation/` (les vues). Le domaine et les données restent
// partagés : Bible, Lexique et Recherche lisent le même corpus, et le
// dupliquer créerait trois vérités.
let package = Package(
    name: "ONTFeatures",
    // Les deux plateformes. Ce qu'elles ne nomment pas pareil est traduit une
    // fois pour toutes dans `ONTPlateformes`, côté design system — les vues
    // déclarent une intention, jamais un système.
    // macOS **15** et non 14 : les vues emploient `textRenderer`,
    // `onScrollPhaseChange` et `onScrollVisibilityChange`, tous trois nés
    // avec macOS 15. Les rétroporter reviendrait à écrire une seconde liseuse.
    //
    // Les paquets du dessous restent à 14 — ils n'en ont pas besoin, et un
    // plancher qu'on monte sans raison exclut des machines pour rien.
    platforms: [.iOS("18.0"), .macOS("15.0")],
    products: [
        .library(name: "ReadingFeature", targets: ["ReadingFeature"]),
        .library(name: "LexiconFeature", targets: ["LexiconFeature"]),
        .library(name: "SearchFeature", targets: ["SearchFeature"]),
        .library(name: "QahalFeature", targets: ["QahalFeature"]),
        .library(name: "ChuqqotFeature", targets: ["ChuqqotFeature"]),
        .library(name: "YouFeature", targets: ["YouFeature"]),
        .library(name: "PrintedBibleFeature", targets: ["PrintedBibleFeature"]),
    ],
    dependencies: [
        .package(path: "../ONTKit"),
        .package(path: "../ONTDesignSystem"),
    ],
    targets: [
        .target(name: "ReadingFeature", dependencies: [
            .product(name: "ONTKit", package: "ONTKit"),
            .product(name: "ONTDesignSystem", package: "ONTDesignSystem"),
            // Récents montre aussi les ḥuqqot lues : leur titre et leur texte.
            "ChuqqotFeature",
        ]),
        .target(name: "LexiconFeature", dependencies: [
            .product(name: "ONTKit", package: "ONTKit"),
            .product(name: "ONTDesignSystem", package: "ONTDesignSystem"),
        ]),
        .target(name: "SearchFeature", dependencies: [
            .product(name: "ONTKit", package: "ONTKit"),
            .product(name: "ONTDesignSystem", package: "ONTDesignSystem"),
        ]),
        // Aucune dépendance de feature : un onglet qui ne sait rien des autres
        // reste un onglet qu'on peut déplacer, replier ou retirer sans les
        // toucher. Il en gagnera une le jour où un khuq renverra à un verset.
        .target(name: "ChuqqotFeature", dependencies: [
            .product(name: "ONTKit", package: "ONTKit"),
            .product(name: "ONTDesignSystem", package: "ONTDesignSystem"),
        ]),
        .target(name: "QahalFeature", dependencies: [
            .product(name: "ONTKit", package: "ONTKit"),
            .product(name: "ONTDesignSystem", package: "ONTDesignSystem"),
            "ReadingFeature",
        ]),
        .target(name: "YouFeature", dependencies: [
            .product(name: "ONTKit", package: "ONTKit"),
            .product(name: "ONTDesignSystem", package: "ONTDesignSystem"),
            "ReadingFeature",
            "PrintedBibleFeature",
        ]),
        // La Bible imprimée à venir, en 3D. Elle ne lit pas le corpus : son
        // modèle tient à part, et le script `render-printed-bible.sh` le
        // compile seul pour la dessiner sur le Mac.
        .target(name: "PrintedBibleFeature", dependencies: [
            .product(name: "ONTDesignSystem", package: "ONTDesignSystem"),
        ]),
    ]
)
