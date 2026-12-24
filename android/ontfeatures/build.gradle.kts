// Les écrans — lecture, lexique, recherche, vous.
//
// ## Ce module ne voit pas `ontdata`, et c'est le point
//
// Il n'y a pas de `project(":ontdata")` ci-dessous, et ce n'est pas un oubli.
// Un écran dépend de `CorpusRepository`, l'interface ; il ne sait pas si
// derrière il y a un fichier embarqué, un cache ou le réseau. C'est `app` qui
// tranche, au moment de câbler.
//
// Ce que ça achète : les modèles d'écran se testent sans émulateur, avec une
// doublure de trois lignes. C'est ce qui a donné 125 tests côté iOS, et il n'y
// a aucune raison d'en avoir moins ici.
//
// La discipline était tenue à la main en Swift — `ONTFeatures` n'importe que
// `ONTKit` et `ONTDesignSystem`, on l'a vérifié. Ici elle est tenue par le
// chemin de classes : `ontdata` n'y est pas, donc on ne peut pas l'appeler.

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "com.labibleont.ont.features"
    compileSdk {
        version = release(37) { minorApiLevel = 1 }
    }

    defaultConfig {
        minSdk = 26
        // Pour les épreuves instrumentées de l'écran (`src/androidTest`) — la
        // première est celle du registre des droits, le 10 décembre 2026.
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    buildFeatures { compose = true }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }
}

dependencies {
    api(project(":ontkit"))
    api(project(":ontdesignsystem"))

    implementation(libs.core.ktx)
    implementation(libs.lifecycle.runtime.ktx)
    implementation(libs.lifecycle.viewmodel.compose)
    implementation(libs.navigation.compose)
    implementation(libs.compose.material.icons)
    implementation(libs.aboutlibraries.compose.m3)
    implementation(libs.compose.ui.tooling.preview)
    debugImplementation(libs.compose.ui.tooling)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.junit)
    debugImplementation(libs.compose.ui.test.manifest)
}

// ## Les ressources sont une entrée des épreuves
//
// `NomDeLAppTest` lit les fichiers de `src/main/res` (et le `values/` de `app`)
// **à l'exécution**. Gradle ne le sait pas : sans cette déclaration, changer un
// nom laisserait la tâche `UP-TO-DATE`, et l'épreuve rendrait un vert sans avoir
// relu le fichier. C'est le défaut constaté le 9 décembre 2026 sur le manifeste
// (#420) — même remède.
tasks.withType<Test>().configureEach {
    inputs
        .dir("src/main/res")
        .withPropertyName("ressourcesDeOntfeatures")
        .withPathSensitivity(PathSensitivity.RELATIVE)
    inputs
        .dir("../app/src/main/res/values")
        .withPropertyName("valeursDeApp")
        .withPathSensitivity(PathSensitivity.RELATIVE)
}
