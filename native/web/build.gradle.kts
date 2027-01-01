// The browser provider: the shared core in ../core compiled with Kotlin/JS into
// one script, which the web build loads from web/core (docs/WEB.md).
// Build with the Android wrapper:
//   ./android/gradlew -p native/web installWebCore
plugins {
    kotlin("multiplatform") version "2.5.0"
    kotlin("plugin.serialization") version "2.5.0"
}

repositories {
    mavenCentral()
    google()
    maven("https://jitpack.io")
}

// Same pinned revision as android/app/build.gradle.kts; keep them in step.
val innerTubeX = "1956379e0a4518760b667e673e5ab60460314842"

// InnerTubeX and its QuackJS cipher engine publish no browser target, but their
// common code has no platform dependencies. It is compiled here from the
// published sources of the same pin; the three `expect` declarations get their
// browser `actual`s in ../core/src/web/innertubex.
val upstream by configurations.creating { isTransitive = false }
dependencies {
    upstream("com.github.MetrolistGroup.innertubex:innertubex:$innerTubeX:sources@jar")
    upstream("com.github.MetrolistGroup.quackjs:quackjs:0.1.4:sources@jar")
}
val unpackUpstream by tasks.registering(Sync::class) {
    // InnerTubeX keeps its sources under commonMain/, QuackJS at the jar's root.
    from({ upstream.map { zipTree(it) } }) { include("commonMain/**/*.kt", "meow/**/*.kt") }
    includeEmptyDirs = false
    into(layout.buildDirectory.dir("upstream"))
}

kotlin {
    js {
        outputModuleName = "aria-core"
        browser {
            commonWebpackConfig { outputFileName = "aria-core.js" }
        }
        binaries.executable()
    }

    compilerOptions { freeCompilerArgs.add("-Xexpect-actual-classes") }

    sourceSets {
        all {
            languageSettings.optIn("kotlin.ExperimentalStdlibApi")
        }
        commonMain {
            kotlin.srcDir(unpackUpstream.map { it.destinationDir })
            dependencies {
                implementation("io.ktor:ktor-client-core:3.6.2")
                implementation("io.ktor:ktor-client-content-negotiation:3.6.2")
                implementation("io.ktor:ktor-client-encoding:3.6.2")
                implementation("io.ktor:ktor-serialization-kotlinx-json:3.6.2")
                implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
                implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
            }
        }
        jsMain {
            // The shared provider logic, without the JVM-only parts, as on iOS.
            kotlin.srcDir("../core/src/main/kotlin")
            kotlin.exclude("**/aria/sabr/**", "**/core/dsp/**")
            kotlin.srcDir("../core/src/web/kotlin")
            kotlin.srcDir("../core/src/web/innertubex/kotlin")
        }
    }
}

// Copies the production bundle where `flutter build web` picks it up.
val installWebCore by tasks.registering(Copy::class) {
    dependsOn("jsBrowserProductionWebpack")
    from(layout.buildDirectory.dir("kotlin-webpack/js/productionExecutable")) {
        include("aria-core.js")
    }
    into(rootDir.resolve("../../web/core"))
}
