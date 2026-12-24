// Les adaptateurs — tout ce qui parle au monde extérieur.
//
// Le corpus embarqué et téléchargé, le client du backend Rust, le stockage des
// jetons. C'est ici qu'atterrit `Schema.kt`, engendré depuis `schema.rs` par le
// pipeline : des DTO, la forme du JSON et rien d'autre.
//
// ## Le sens de la dépendance
//
// Ce module dépend d'`ontkit` pour **implémenter** ses ports. Jamais l'inverse.
// Le domaine ne sait pas qu'il existe un réseau, un fichier, un cache — il
// connaît `CorpusRepository`, et quelqu'un le lui fournit.
//
// La traduction DTO → domaine vit dans `SchemaMapping.kt`, et c'est le seul
// endroit du dépôt où les deux formes se croisent. Un champ renommé dans le
// vault s'arrête donc là, au lieu de se propager jusqu'au cœur de l'app —
// c'était précisément le défaut que le chantier `codegen` a défait côté iOS.

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "com.labibleont.ont.data"
    compileSdk {
        version = release(37) { minorApiLevel = 1 }
    }

    defaultConfig {
        minSdk = 26
        consumerProguardFiles("consumer-rules.pro")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }
}

dependencies {
    api(project(":ontkit"))

    implementation(libs.core.ktx)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.ktor.client.core)
    implementation(libs.ktor.client.okhttp)
    implementation(libs.ktor.client.content.negotiation)
    implementation(libs.ktor.serialization.kotlinx.json)
    implementation(libs.datastore.preferences)
    // Le pendant du Keychain, pour les jetons du compte.
    implementation(libs.security.crypto)

    testImplementation(libs.junit)
    // La réflexion sert à une seule chose ici : éprouver qu'aucun réglage
    // du domaine ne manque au DTO écrit à la main. Test seul, pas l'app.
    testImplementation(libs.kotlin.reflect)
    testImplementation(libs.kotlinx.coroutines.test)
}

// L'épreuve de la table des noms reçus lit le catalogue d'iOS sur le disque :
// déclaré, sinon une table changée laisserait l'épreuve `UP-TO-DATE`.
tasks.withType<Test>().configureEach {
    inputs
        .file("../../app/Resources/Ponts.xcstrings")
        .withPropertyName("catalogueDesPonts")
        .withPathSensitivity(PathSensitivity.RELATIVE)
    inputs
        .file("../../app/Resources/Gloses.xcstrings")
        .withPropertyName("catalogueDesGloses")
        .withPathSensitivity(PathSensitivity.RELATIVE)
    // Le corpus du pipeline aussi : `CollisionDesVersetsTest`,
    // `SourcesDuPaquetTest` et d'autres lisent `app/Resources/data` sur le
    // disque. Non déclaré, un corpus régénéré laissait l'épreuve `UP-TO-DATE`,
    // ou la faisait rendre `FROM-CACHE` des résultats calculés sur un autre
    // corpus — vu le 24 décembre 2026 : des épreuves vertes sur une graine
    // qu'elles auraient dû refuser.
    inputs
        .dir("../../app/Resources/data")
        .withPropertyName("corpusDuPipeline")
        .withPathSensitivity(PathSensitivity.RELATIVE)
    // Les fixtures des sources sont celles d'iOS (`SourcesUpdaterTest`) : une
    // fixture changée là-bas doit relancer l'épreuve ici.
    inputs
        .dir("../../app/Packages/ONTData/Tests/ONTDataTests/Fixtures/sources")
        .withPropertyName("fixturesDesSources")
        .withPathSensitivity(PathSensitivity.RELATIVE)
}
